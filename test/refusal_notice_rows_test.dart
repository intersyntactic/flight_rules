// Rows that let a conversation be told something was refused.
import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, EntryId, PersonAccounts, PersonName, RuleName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'post_shapes.dart';

void main() {
  final entry = EntryId.parse('5' * 64)!;
  final bot = GoesAsAccount(Account.parse('hart-bot')!);
  final other = GoesAsAccount(Account.parse('other-bot')!);
  PostShapeName named(String s) => PostShapeName.parse(s)!;
  final notice = named('notice');
  final shapes = {
    notice: slackNoticeShape,
    named('post'): slackShape,
    named('card'): slackCardShape,
    named('answered'): slackAnsweredCardShape,
    named('live'): shapeOf(xflowShapeJson('live')),
  };
  final channel = AddressInExternalSystem.parse('slack:C123')!;
  final elsewhere = AddressInExternalSystem.parse('slack:C456')!;
  final TrajectoryAddress at = (
    address: channel,
    containingAddress: null,
    postEndpoint: slackEndpoint,
  );

  MayPostRefusalNotice notices({
    String name = 'notices',
    Where where = const Anywhere(),
    GoesAs? goesAs,
    PostShapeName? shape,
  }) => MayPostRefusalNotice.of(
    name: RuleName.parse(name)!,
    where: where,
    goesAs: goesAs ?? bot,
    shape: shape ?? notice,
  )!;
  MayPost posts({
    PostShapeName? shape,
    NeedsFirst needsFirst = const NeedsNothingFirst(),
  }) => MayPost.of(
    name: RuleName.parse('posts')!,
    where: const Anywhere(),
    goesAs: bot,
    shape: shape ?? named('post'),
    needsFirst: needsFirst,
  )!;
  RulesTable? tableOf(
    Iterable<Rule> rows, {
    Map<PostShapeName, PostShape> also = const {},
  }) => RulesTable.of(
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
    people: PersonAccounts.of({
      PersonName.parse('hart')!: {ActorId.parse('slack:T01/HART')!},
    }),
    postShapes: {...shapes, ...also},
    rules: rows,
  );
  RulesVersion version(Iterable<Rule> rows) =>
      RulesVersion(entry, tableOf(rows)!);

  test('grants its notice shape, though the posts there need an okay', () {
    final gated = posts(
      needsFirst: NeedsOkayFrom(
        const Anyone(),
        answerWithin: AnswerWithin.ofSeconds(60)!,
      ),
    );
    final grant = version([gated, notices()]).refusalNoticeGrantFor(at: at)!;
    expect(grant.shape, slackNoticeShape);
    expect(grant.to, slackEndpoint);
    expect(grant.goesAs, bot);
    expect(grant.row, RuleName.parse('notices'));
    expect(grant.version, entry);
  });

  test('is granted by no other row, and grants nothing else', () {
    expect(version([posts()]).refusalNoticeGrantFor(at: at), isNull);
    final rules = version([notices()]);
    expect(rules.postGrantFor(at: at), isNull);
    expect(rules.approvalCardGrantFor(at: at), isNull);
    expect(rules.streamGrantFor(at: at), isNull);
  });

  test('is confined to its place and to an endpoint its shape fits', () {
    expect(
      version([notices(where: InMission(elsewhere))])
          .refusalNoticeGrantFor(at: at),
      isNull,
    );
    final rules = version([notices()]);
    expect(rules.refusalNoticeGrantFor(at: null), isNull);
    expect(
      rules.refusalNoticeGrantFor(
        at: (address: channel, containingAddress: null, postEndpoint: null),
      ),
      isNull,
    );
  });

  test('names only a notice shape, which no other row may name', () {
    for (final shape in [...shapes.keys, named('not_held')]) {
      expect(
        tableOf([notices(shape: shape)]),
        shape == notice ? isNotNull : isNull,
        reason: shape.value,
      );
    }
    expect(tableOf([posts(shape: notice)]), isNull);
    for (final row in [
      MayPostApprovalCard.of(
        name: RuleName.parse('cards')!,
        where: const Anywhere(),
        goesAs: bot,
        shape: notice,
        answeredShape: named('answered'),
      )!,
      MayStream.of(
        name: RuleName.parse('streams')!,
        where: const Anywhere(),
        goesAs: bot,
        shape: notice,
      )!,
    ]) {
      expect(tableOf([row]), isNull);
    }
  });

  test('two that could cover one trajectory are refused', () {
    expect(tableOf([notices(), notices(name: 'again', goesAs: other)]), isNull);
    expect(
      tableOf([
        notices(where: InMission(channel)),
        notices(name: 'again', where: InMission(elsewhere)),
      ]),
      isNotNull,
    );
  });

  test('raw requests may not reach where it posts, as its account', () {
    Rule requests(GoesAs goesAs) => MayMakeWebRequests(
      name: RuleName.parse('requests')!,
      where: const Anywhere(),
      grant: GrantToMakeWebRequests(
        ToAddressesUnder(
          AddressPrefix.of(
            Origin.parse('https://slack.com')!,
            PathPrefix.parse('/api/')!,
          ),
        ),
        goesAs,
        keeps: const KeepsWholeBody(),
      ),
      needsFirst: const NeedsNothingFirst(),
    );
    expect(tableOf([requests(bot), notices()]), isNull);
    expect(tableOf([notices(), requests(bot)]), isNull);
    expect(tableOf([requests(other), notices()]), isNotNull);
  });

  test('goes as an account, never as nobody', () {
    expect(
      MayPostRefusalNotice.of(
        name: RuleName.parse('notices')!,
        where: const Anywhere(),
        goesAs: const GoesAsNobody(),
        shape: notice,
      ),
      isNull,
    );
  });

  test('is written as named and read back, with no other key', () {
    final json = notices().toJson();
    expect(json, {
      'name': 'notices',
      'where': 'anywhere',
      'allows': {
        'kind': 'postRefusalNotice',
        'goesAs': {'kind': 'account', 'account': 'hart-bot'},
        'shape': 'notice',
      },
    });
    expect(Rule.fromJson(json).toJson(), json);
    expect(
      () => Rule.fromJson(JsonObject.of({...json, 'needsFirst': 'nothing'})),
      throwsFormatException,
    );
  });

  test('a fixed field tells every notice from streamed words', () {
    final said = named('said');
    Map<String, Object?> saying(
      Object? kind, {
      String driver = 'xflow-driver',
    }) => {
      ...xflowShapeJson('live')..remove('liveText'),
      'driver': driver,
      'notice': {
        'body': {
          'object': {
            'kind': ?kind,
            'text': {
              'sentence': {'escape': <String, Object?>{}, 'maxLength': 200},
            },
          },
        },
      },
    };
    final streams = MayStream.of(
      name: RuleName.parse('streams')!,
      where: InMission(elsewhere),
      goesAs: bot,
      shape: named('live'),
    )!;
    for (final (why, shape, taken) in [
      ('its own kind', saying({'fixed': 'notice'}), true),
      ('the kind of streamed words', saying({'fixed': 'live'}), false),
      ('no kind', saying(null), false),
      (
        'another driver',
        saying({'fixed': 'live'}, driver: 'other-driver'),
        true,
      ),
    ]) {
      final also = {said: shapeOf(shape)};
      final row = notices(shape: said);
      expect(tableOf([row], also: also), isNotNull, reason: why);
      for (final rows in [
        [streams, row],
        [row, streams],
      ]) {
        expect(
          tableOf(rows, also: also),
          taken ? isNotNull : isNull,
          reason: why,
        );
      }
    }
  });

  test('a rules file with one is read as written', () {
    final json = tableOf([posts(), notices()])!.toJson();
    expect(RulesTable.fromJson(json).toJson(), json);
    // A shape no row names does nothing, so it may be there.
    RulesTable.fromJson(tableOf([posts()])!.toJson());
  });
}
