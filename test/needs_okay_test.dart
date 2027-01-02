// Rows whose actions need a person's okay first, and the approval cards that
// ask for one.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, EntryId, PersonAccounts, PersonName, RuleName;
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'post_shapes.dart';

void main() {
  final entry = EntryId.parse('3'.padLeft(64, '0'))!;
  final bot = Account.parse('hart-bot')!;
  final hart = PersonName.parse('hart')!;
  final maya = PersonName.parse('maya')!;
  final lee = PersonName.parse('lee')!;
  final hartSlack = ActorId.parse('slack:T01/HART')!;
  final mayaSlack = ActorId.parse('slack:T01/MAYA')!;
  final leeSlack = ActorId.parse('slack:T01/LEE')!;
  final stranger = ActorId.parse('slack:T01/STRANGER')!;
  final threePeople = PersonAccounts.of({
    hart: {hartSlack},
    maya: {mayaSlack},
    lee: {leeSlack},
  });
  final slack = PostShapeName.parse('slack')!;
  final card = PostShapeName.parse('slack_card')!;
  final answeredCard = PostShapeName.parse('answered_card')!;
  final graph = Origin.parse('https://graph.example')!;
  final underApi = AddressPrefix.of(graph, PathPrefix.parse('/api/')!);
  final inApi = WebPath.parse('/api/x')!;
  final elsewhere = Origin.parse('https://elsewhere.example')!;
  final git = ProgramName.parse('git')!;
  const nobody = GoesAsNobody();
  const whole = KeepsWholeBody();
  RuleName named(String name) => RuleName.parse(name)!;
  AnswerWithin seconds(int n) => AnswerWithin.ofSeconds(n)!;

  final hartOrMaya = NeedsOkayFrom(
    AnyOfPeople.of([hart, maya])!,
    answerWithin: seconds(600),
  );
  final TrajectoryAddress at = (
    address: AddressInExternalSystem.parse('slack:C123')!,
    containingAddress: null,
    postEndpoint: slackEndpoint,
  );

  MayPost posts(NeedsFirst needs) => MayPost.of(
    name: named('posts'),
    where: const Anywhere(),
    goesAs: GoesAsAccount(bot),
    shape: slack,
    needsFirst: needs,
  )!;
  MayPostApprovalCard cards({
    String name = 'cards',
    PostShapeName? shape,
    PostShapeName? answeredShape,
    Where where = const Anywhere(),
  }) => MayPostApprovalCard.of(
    name: named(name),
    where: where,
    goesAs: GoesAsAccount(bot),
    shape: shape ?? card,
    answeredShape: answeredShape ?? answeredCard,
  )!;

  /// One row of each kind that may need an okay, needing [needs], and the
  /// lookup that answers from it.
  final kinds =
      <
        String,
        (
          Rule Function(NeedsFirst),
          GrantUnderRules<Object?>? Function(RulesVersion),
        )
      >{
        'fetch': (
          (needs) => MayFetch(
            name: named('fetch'),
            where: const Anywhere(),
            grant: GrantToFetch(
              FromAddressesUnder(underApi),
              nobody,
              keeps: whole,
            ),
            needsFirst: needs,
          ),
          (v) => v.fetchGrantFor(graph, inApi, nobody, at: at),
        ),
        'fetch saved to a file': (
          (needs) => MayFetch(
            name: named('saves'),
            where: const Anywhere(),
            grant: GrantToFetch(
              FromAddressesUnder(underApi),
              nobody,
              keeps: whole,
              savesToFile: SavesBodyToFile.upTo(1000)!,
            ),
            needsFirst: needs,
          ),
          (v) => v.savingToFileGrantFor(graph, inApi, nobody, at: at),
        ),
        'fetch from any address': (
          (needs) => MayFetchFromAnyAddress(
            name: named('fetch-any'),
            where: const Anywhere(),
            keeps: whole,
            needsFirst: needs,
          ),
          (v) => v.fetchGrantFor(elsewhere, inApi, nobody, at: at),
        ),
        'web request': (
          (needs) => MayMakeWebRequests(
            name: named('requests'),
            where: const Anywhere(),
            grant: GrantToMakeWebRequests(
              ToAddressesUnder(underApi),
              nobody,
              keeps: whole,
            ),
            needsFirst: needs,
          ),
          (v) => v.webRequestsGrantForMethod(
            graph,
            inApi,
            nobody,
            method: ChangingMethod.post,
            at: at,
          ),
        ),
        'web request to any address': (
          (needs) => MayMakeWebRequestsToAnyAddress(
            name: named('requests-any'),
            where: const Anywhere(),
            keeps: whole,
            needsFirst: needs,
          ),
          (v) => v.webRequestsGrantForMethod(
            elsewhere,
            inApi,
            nobody,
            method: ChangingMethod.post,
            at: at,
          ),
        ),
        'post': (posts, (v) => v.postGrantFor(at: at)),
        'creation from a built file': (
          (needs) => MayCreateFromBuiltFile(
            name: named('creates'),
            where: const Anywhere(),
            grant: GrantToCreateFromBuiltFile.of(
              origin: graph,
              patterns: [PathPattern.parse('/items/{name}:/content')!],
              account: bot,
              sendsBuiltFile: SendsBuiltFile.upTo(
                1000,
                method: ChangingMethod.put,
              )!,
              keeps: KeepsJsonFields(
                JsonFieldsToKeep.of({
                  JsonFieldName.parse('id')!: const KeptScalar(),
                })!,
              ),
              refusesOverwriteBy: RefusesOverwriteBy(
                QueryOptionName.parse('conflict')!,
                QueryOptionWord.parse('fail')!,
              ),
            )!,
            needsFirst: needs,
          ),
          (v) => v.createFromBuiltFileGrantFor(
            graph,
            WebPath.parse('/items/a.docx:/content?conflict=fail')!,
            method: ChangingMethod.put,
            at: at,
          ),
        ),
        'run': (
          (needs) => MayRunProgram(
            name: named('runs'),
            where: const Anywhere(),
            grant: GrantToRunProgram.of(
              program: git,
              stdin: const TakesNoStdin(),
              flags: const [],
              stdout: StdoutToTextWindow.upTo(1000)!,
            )!,
            needsFirst: needs,
          ),
          (v) => v.runGrantFor(git, Args.parse(const [])!, at: at),
        ),
      };

  RulesTable? tableOf(
    Iterable<Rule> rows, {
    PersonAccounts? people,
    Map<PostShapeName, PostShape> also = const {},
  }) => RulesTable.of(
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
    people: people ?? threePeople,
    postShapes: {
      slack: slackShape,
      card: slackCardShape,
      answeredCard: slackAnsweredCardShape,
      ...also,
    },
    rules: rows,
  );
  RulesTable read(Map<String, Object?> json) =>
      RulesTable.fromJson(JsonObject.decode(jsonEncode(json)));
  Map<String, Object?> plain(RulesTable table) =>
      jsonDecode(jsonEncode(table.toJson()))
          as Map<String, Object?>; // cast-ok: a table is a JSON object
  Matcher refusedAt(String part) => throwsA(
    isA<FormatException>().having((e) => e.message, 'message', contains(part)),
  );

  /// The table of [rule] alone, its row changed by [change].
  Map<String, Object?> changed(
    Rule rule,
    void Function(Map<String, Object?> row) change,
  ) {
    final json = plain(tableOf([rule])!);
    final rows = json['rules']! as List<Object?>; // cast-ok: written above
    change(rows.single! as Map<String, Object?>); // cast-ok: a row
    return json;
  }

  for (final MapEntry(key: kind, value: (rowNeeding, lookUp))
      in kinds.entries) {
    group('a $kind', () {
      test('goes now under a row needing nothing', () {
        final rules = RulesVersion(
          entry,
          tableOf([rowNeeding(const NeedsNothingFirst())])!,
        );
        expect(lookUp(rules), isA<GrantedNow<Object?>>());
      });

      test('waits for an okay under a row needing one, naming who', () {
        final answer = lookUp(
          RulesVersion(entry, tableOf([rowNeeding(hartOrMaya)])!),
        );
        expect(
          answer,
          isA<GrantedOnceOkayed<Object?>>()
              .having((a) => a.needs, 'needs', hartOrMaya)
              .having((a) => a.people, 'people', {hart, maya}),
        );
      });

      test('row reads back with its need, and is refused without one', () {
        final row = rowNeeding(hartOrMaya);
        final back = read(plain(tableOf([row])!)).rules.single;
        expect(
          back,
          isA<RuleThatMayNeedOkay>().having(
            (r) => r.needsFirst,
            'needsFirst',
            hartOrMaya,
          ),
        );
        expect(
          () => read(changed(row, (json) => json.remove('needsFirst'))),
          refusedAt('needsFirst'),
        );
      });
    });
  }

  group('a row that can never need an okay', () {
    for (final (kind, rule) in <(String, Rule)>[
      (
        'choosing what model calls go as',
        MayChooseCallSettings(
          name: named('settings'),
          who: const Anyone(),
          where: const Anywhere(),
          account: bot,
          models: const AnyModel(),
          effort: const AnyEffort(),
        ),
      ),
      (
        'following a redirect',
        MayFollowRedirect(
          name: named('redirects'),
          where: const Anywhere(),
          to: RedirectsTo.of([HttpsOrigin.of(graph)!])!,
        ),
      ),
      ('posting an approval card', cards()),
    ]) {
      test('$kind: refused with needsFirst, read without', () {
        expect(rule, isNot(isA<RuleThatMayNeedOkay>()));
        final json = rule.toJson();
        expect(Rule.fromJson(json).toJson(), json);
        for (final needs in [const NeedsNothingFirst(), hartOrMaya]) {
          expect(
            () => Rule.fromJson(
              JsonObject.of({...json, 'needsFirst': needs.toJson()}),
            ),
            refusedAt('is not one of "name"'),
          );
        }
      });
    }
  });

  group('whose okay counts', () {
    final rules = tableOf(const [])!;
    PersonName? okay(ActorId actor, Who who) => rules.personWhoMayOkay(
      actor,
      NeedsOkayFrom(who, answerWithin: seconds(1)),
    );

    test('a person the row names, by their account', () {
      expect(okay(hartSlack, Person(hart)), hart);
      expect(okay(mayaSlack, Person(hart)), isNull);
      expect(okay(mayaSlack, AnyOfPeople.of([hart, maya])!), maya);
      expect(okay(leeSlack, AnyOfPeople.of([hart, maya])!), isNull);
      expect(okay(leeSlack, const Anyone()), lee);
    });

    test("never one from an account on no one's list", () {
      expect(okay(stranger, const Anyone()), isNull);
      expect(okay(stranger, Person(hart)), isNull);
    });

    test('a table is refused when no one could give the okay it needs', () {
      const anyone = Anyone();
      final needs = NeedsOkayFrom(anyone, answerWithin: seconds(60));
      expect(tableOf([posts(needs)]), isNotNull);
      expect(
        tableOf([posts(needs)], people: PersonAccounts.of(const {})),
        isNull,
      );
      final ghost = NeedsOkayFrom(
        AnyOfPeople.of([hart, PersonName.parse('ghost')!])!,
        answerWithin: seconds(60),
      );
      expect(tableOf([posts(ghost)]), isNull);
    });
  });

  group('what an okay needs', () {
    test('is one to thirty days of whole seconds to answer in', () {
      expect(AnswerWithin.ofSeconds(0), isNull);
      expect(AnswerWithin.ofSeconds(1)?.duration, const Duration(seconds: 1));
      final most = AnswerWithin.longest.inSeconds;
      expect(AnswerWithin.ofSeconds(most), isNotNull);
      expect(AnswerWithin.ofSeconds(most + 1), isNull);
    });

    test('names two people or more, or is one person', () {
      expect(AnyOfPeople.of([hart]), isNull);
      expect(AnyOfPeople.of([hart, hart]), isNull);
      expect(AnyOfPeople.of([hart, maya]), AnyOfPeople.of([maya, hart]));
    });

    test('is read strictly', () {
      Map<String, Object?> withNeed(Object? needs) =>
          changed(posts(hartOrMaya), (json) => json['needsFirst'] = needs);
      Map<String, Object?> okayFrom(Object? who, Object? within) => {
        'okayFrom': {'who': who, 'answerWithinSeconds': within},
      };
      read(withNeed(okayFrom('anyone', 60)));
      for (final (needs, part) in <(Object?, String)>[
        (okayFrom('anyone', 0), 'answerWithinSeconds'),
        (okayFrom('anyone', 1.5), 'answerWithinSeconds'),
        (
          okayFrom('anyone', AnswerWithin.longest.inSeconds + 1),
          'answerWithin',
        ),
        (okayFrom({'people': <Object?>[]}, 60), 'okayFrom.who.people'),
        (
          okayFrom({
            'people': ['hart'],
          }, 60),
          'okayFrom.who.people',
        ),
        (
          okayFrom({
            'people': ['hart', 'hart'],
          }, 60),
          'okayFrom.who.people',
        ),
        (
          okayFrom({
            'people': ['hart', 1],
          }, 60),
          'okayFrom.who.people',
        ),
        (okayFrom({'people': 'hart'}, 60), 'okayFrom.who.people'),
        ({'okayFrom': 'anyone'}, 'needsFirst.okayFrom'),
        (
          {
            'okayFrom': {'who': 'anyone'},
          },
          'answerWithinSeconds',
        ),
        (
          {
            'okayFrom': {'who': 'anyone', 'answerWithinSeconds': 60, 'x': 1},
          },
          '`rules[0].needsFirst.okayFrom{2}` is not one of',
        ),
      ]) {
        expect(() => read(withNeed(needs)), refusedAt(part), reason: '$needs');
      }
    });
  });

  group('an approval card', () {
    PostGrant<ApprovalCardShape>? cardFor(
      Iterable<Rule> rows, {
      TrajectoryAddress? from,
    }) => RulesVersion(
      entry,
      tableOf(rows)!,
    ).approvalCardGrantFor(at: from ?? at)?.card;

    test('comes with the shape that replaces it once it is answered', () {
      final answer = RulesVersion(
        entry,
        tableOf([cards()])!,
      ).approvalCardGrantFor(at: at)!;
      expect(answer.answered, slackAnsweredCardShape);
    });

    test('is refused beside any shape but an answered card of its own '
        'conversation', () {
      final odd = PostShapeName.parse('odd')!;
      RulesTable? having(PostShape shape) =>
          tableOf([cards(answeredShape: odd)], also: {odd: shape});
      final json = slackAnsweredCardShapeJson();
      expect(having(shapeOf(json)), isNotNull);
      for (final (why, shape) in [
        ('a post', slackShape),
        ('the card itself', slackCardShape),
        ('a notice', slackNoticeShape),
        ('live text', shapeOf(xflowShapeJson('live'))),
        ('another platform', shapeOf({...json, 'platform': 'teams'})),
        ('another driver', shapeOf({...json, 'driver': 'other-driver'})),
        (
          'another site',
          shapeOf(
            slackAnsweredCardShapeJson(base: 'https://eu.slack.com/api/'),
          ),
        ),
        (
          'a pin it forgets',
          shapeOf(slackAnsweredCardShapeJson(pinsNotUsed: const [])),
        ),
        (
          'a pin the card has none of',
          shapeOf(
            slackAnsweredCardShapeJson(
              pinsNotUsed: const ['thread_ts', 'team'],
            ),
          ),
        ),
      ]) {
        expect(having(shape), isNull, reason: why);
      }
      expect(tableOf([cards(answeredShape: odd)]), isNull, reason: 'not held');
      expect(
        having(
          shapeOf(
            slackAnsweredCardShapeJson(
              pins: const ['channel', 'thread_ts'],
              pinsNotUsed: const [],
            ),
          ),
        ),
        isNotNull,
        reason: 'uses every pin',
      );
    });

    test('names its answered shape in the file, which no other row may', () {
      final json = cards().toJson();
      expect(json.object('allows'), {
        'kind': 'postApprovalCard',
        'goesAs': {'kind': 'account', 'account': bot.name},
        'shape': card.value,
        'answeredShape': answeredCard.value,
      });
      expect(
        () => Rule.fromJson(
          JsonObject.of({
            ...json,
            'allows': {...json.object('allows')}..remove('answeredShape'),
          }),
        ),
        refusedAt('answeredShape'),
      );
      expect(tableOf([cards(shape: answeredCard)]), isNull);
      expect(
        tableOf([
          MayPost.of(
            name: named('posts'),
            where: const Anywhere(),
            goesAs: GoesAsAccount(bot),
            shape: answeredCard,
            needsFirst: const NeedsNothingFirst(),
          )!,
        ]),
        isNull,
      );
    });

    test('is refused when only one of its shapes goes to a pinned site, or '
        'they pin it by other names', () {
      final wide = PostShapeName.parse('wide')!;
      final odd = PostShapeName.parse('odd')!;
      Map<String, Object?> pinnedAt(Map<String, Object?> json, String name) {
        final web =
            json['webRequests']!
                as Map<String, Object?>; // cast-ok: a shape's own JSON
        final address =
            web['address']! as Map<String, Object?>; // cast-ok: as above
        return {
          ...json,
          'webRequests': {
            ...web,
            'address': {
              ...address,
              'base': {
                'pinned': name,
                'within': ['https://slack.com/'],
              },
            },
          },
        };
      }

      RulesTable? having(PostShape cardShape, PostShape answered) => tableOf(
        [cards(shape: wide, answeredShape: odd)],
        also: {wide: cardShape, odd: answered},
      );
      final pinnedCard = shapeOf(pinnedAt(slackCardShapeJson(), 'serviceUrl'));
      expect(
        having(
          pinnedCard,
          shapeOf(pinnedAt(slackAnsweredCardShapeJson(), 'serviceUrl')),
        ),
        isNotNull,
      );
      expect(
        having(
          pinnedCard,
          shapeOf(
            slackAnsweredCardShapeJson(
              pinsNotUsed: const ['thread_ts', 'serviceUrl'],
            ),
          ),
        ),
        isNull,
        reason: 'a fixed site for a card that went to a pinned one',
      );
      // The card pins both names, one of them as its site.
      final json = pinnedAt(slackCardShapeJson(), 'serviceUrl');
      final kind =
          json['approvalCard']!
              as Map<String, Object?>; // cast-ok: a shape's own JSON
      final body = kind['body']! as Map<String, Object?>; // cast-ok: as above
      final cardOfBoth = shapeOf({
        ...json,
        'approvalCard': {
          ...kind,
          'body': {
            'object': {
              ...body['object']! as Map<String, Object?>, // cast-ok: as above
              'other': {'pinned': 'otherUrl'},
            },
          },
        },
      });
      for (final (site, unused, taken) in [
        ('serviceUrl', 'otherUrl', true),
        ('otherUrl', 'serviceUrl', false),
      ]) {
        expect(
          having(
            cardOfBoth,
            shapeOf(
              pinnedAt(
                slackAnsweredCardShapeJson(pinsNotUsed: ['thread_ts', unused]),
                site,
              ),
            ),
          ),
          taken ? isNotNull : isNull,
          reason: 'its site is $site',
        );
      }
    });

    test('is refused beside a post row that posts where cards are changed', () {
      final odd = PostShapeName.parse('odd')!;
      PostShape posting(Object base, List<String> segments) => shapeOf({
        ...slackShapeJson(),
        'webRequests': {
          ...slackShapeJson()['webRequests']!
              as Map<String, Object?>, // cast-ok: a shape's own JSON
          'address': {
            'base': base is String ? {'literal': base} : base,
            'segments': [
              for (final segment in segments) {'literal': segment},
            ],
          },
        },
      });
      final post = MayPost.of(
        name: named('posts'),
        where: const Anywhere(),
        goesAs: GoesAsAccount(Account.parse('another-bot')!),
        shape: odd,
        needsFirst: const NeedsNothingFirst(),
      )!;
      for (final (base, segments, taken) in [
        ('https://slack.com/api/', ['chat.update'], false),
        ('https://slack.com/', ['api', 'chat.update'], false),
        ('https://slack.com/API/', ['Chat.Update'], false),
        ('https://slack.com/api/', ['chat.update?x'], false),
        ('https://slack.com/api/', ['chat.update#x'], false),
        ('https://slack.com/api/chat.update%3Fx/', ['y'], false),
        ('https://slack.com/api/', ['chat.postMessage'], true),
        ('https://slack.com/api/', ['chat.update', 'x'], true),
        ('https://slack.example/api/', ['chat.update'], true),
        (
          {
            'pinned': 'serviceUrl',
            'within': ['https://slack.com/'],
          },
          ['chat.update'],
          false,
        ),
        (
          {
            'pinned': 'serviceUrl',
            'within': ['https://slack.example/'],
          },
          ['chat.update'],
          true,
        ),
      ]) {
        for (final rows in [
          [cards(), post],
          [post, cards()],
        ]) {
          expect(
            tableOf(rows, also: {odd: posting(base, segments)}),
            taken ? isNotNull : isNull,
            reason: '$base $segments',
          );
        }
      }
    });

    test('a post reaches where cards are changed however its address is '
        'split', () {
      final post = PostShapeName.parse('odd_post')!;
      final wide = PostShapeName.parse('wide')!;
      final odd = PostShapeName.parse('odd')!;
      Map<String, Object?> literal(String base) => {'literal': base};
      Map<String, Object?> pinned(String within) => {
        'pinned': 'serviceUrl',
        'within': [within],
      };
      const changed = {'changedMessage': <String, Object?>{}};
      Map<String, Object?> sentTo(
        Map<String, Object?> json,
        Map<String, Object?> base,
        List<Object> segments,
      ) => {
        ...json,
        'webRequests': {
          ...json['webRequests']!
              as Map<String, Object?>, // cast-ok: a shape's own JSON
          'address': {
            'base': base,
            'segments': [
              for (final segment in segments)
                segment is String ? {'literal': segment} : segment,
            ],
          },
        },
      };
      const channel = {'pinned': 'channel'};
      for (final (why, postTo, changeAt, taken) in [
        (
          'a pinned base that holds less',
          (pinned('https://slack.com/'), <Object>['api', 'chat.update']),
          (literal('https://slack.com/api/'), <Object>['chat.update']),
          false,
        ),
        (
          'a pinned base that holds more',
          (literal('https://slack.com/'), <Object>['api', 'chat.update']),
          (pinned('https://slack.com/'), <Object>['chat.update']),
          false,
        ),
        (
          'both pinned, one holding more',
          (pinned('https://slack.com/'), <Object>['api', 'chat.update']),
          (pinned('https://slack.com/api/'), <Object>['chat.update']),
          false,
        ),
        (
          'both pinned, under places that never meet',
          (pinned('https://slack.com/v1/'), <Object>['chat.update']),
          (pinned('https://slack.com/v2/'), <Object>['chat.update']),
          true,
        ),
        (
          'a slash inside one segment',
          (literal('https://slack.com/'), <Object>['api/chat.update']),
          (literal('https://slack.com/api/'), <Object>['chat.update']),
          false,
        ),
        (
          'a byte-order mark before a segment',
          (literal('https://slack.com/api/'), <Object>['\u{FEFF}chat.update']),
          (literal('https://slack.com/api/'), <Object>['chat.update']),
          false,
        ),
        (
          'a slash that a pinned value could hold too',
          (literal('https://slack.com/x/'), <Object>['a/b', 'm']),
          (literal('https://slack.com/x/'), <Object>[channel, 'm']),
          false,
        ),
        (
          'an escaped slash in a base',
          (literal('https://slack.com/api%2Fv1/'), <Object>['chat.update']),
          (literal('https://slack.com/api/v1/'), <Object>['chat.update']),
          false,
        ),
        (
          'an escaped backslash in a base',
          (literal('https://slack.com/api%5Cv1/'), <Object>['chat.update']),
          (literal('https://slack.com/api/v1/'), <Object>['chat.update']),
          false,
        ),
        (
          'letters outside ASCII, which sites fold in more than one way',
          (literal('https://slack.com/'), <Object>['\u{17F}end']),
          (literal('https://slack.com/'), <Object>['chat.update']),
          false,
        ),
        (
          'more segments than any address needs',
          (
            literal('https://slack.com/'),
            <Object>[for (var i = 0; i < 17; i++) 'a'],
          ),
          (literal('https://slack.com/'), <Object>['chat.update']),
          false,
        ),
        (
          "Teams' own two addresses",
          (
            pinned('https://slack.com/'),
            <Object>['v3', 'conversations', channel, 'activities'],
          ),
          (
            pinned('https://slack.com/'),
            <Object>['v3', 'conversations', channel, 'activities', changed],
          ),
          true,
        ),
        (
          'a fixed word where the changed message is named',
          (
            literal('https://slack.com/'),
            <Object>['issues', channel, 'comments'],
          ),
          (
            literal('https://slack.com/'),
            <Object>['issues', 'comments', changed],
          ),
          true,
        ),
        (
          'a pinned value where the changed message is named',
          (literal('https://slack.com/'), <Object>['comments', channel]),
          (literal('https://slack.com/'), <Object>['comments', changed]),
          false,
        ),
      ]) {
        final also = {
          post: shapeOf(sentTo(slackShapeJson(), postTo.$1, postTo.$2)),
          // The card's own site, as its replacement's.
          wide: shapeOf(
            sentTo(slackCardShapeJson(), changeAt.$1, ['chat.postMessage']),
          ),
          odd: shapeOf(
            sentTo(slackAnsweredCardShapeJson(), changeAt.$1, changeAt.$2),
          ),
        };
        final card = cards(shape: wide, answeredShape: odd);
        final posting = MayPost.of(
          name: named('posts'),
          where: const Anywhere(),
          goesAs: GoesAsAccount(bot),
          shape: post,
          needsFirst: const NeedsNothingFirst(),
        )!;
        expect(tableOf([card], also: also), isNotNull, reason: why);
        for (final rows in [
          [card, posting],
          [posting, card],
        ]) {
          expect(
            tableOf(rows, also: also),
            taken ? isNotNull : isNull,
            reason: why,
          );
        }
      }
    });

    test('no value holding a slash fills a segment of an address', () {
      final odd = PostShapeName.parse('odd')!;
      final json = slackShapeJson();
      final shape = shapeOf({
        ...json,
        'webRequests': {
          ...json['webRequests']!
              as Map<String, Object?>, // cast-ok: a shape's own JSON
          'address': {
            'base': {'literal': 'https://slack.com/api/'},
            'segments': [
              {'pinned': 'channel'},
              {'literal': 'messages'},
            ],
          },
        },
      });
      final rules = RulesVersion(
        entry,
        tableOf(
          [
            MayPost.of(
              name: named('posts'),
              where: const Anywhere(),
              goesAs: GoesAsAccount(bot),
              shape: odd,
              needsFirst: const NeedsNothingFirst(),
            )!,
          ],
          also: {odd: shape},
        )!,
      );
      for (final (channel, granted) in [
        ('19:x@thread.tacv2;messageid=1', true),
        ('a/b', false),
        ('a\\b', false),
        ('\u{FEFF}a', false),
        ('a?b', false),
        ('a#b', false),
      ]) {
        expect(
          rules.postGrantFor(
            at: (
              address: at.address,
              containingAddress: null,
              postEndpoint: PostEndpoint.of(slackEndpoint.platform, {
                ...slackEndpoint.pinMap,
                pin('channel'): channel,
              }),
            ),
          ),
          granted ? isNotNull : isNull,
          reason: channel,
        );
      }
    });

    test('is not granted where its answered shape can not follow', () {
      // Both pin a service address; the answered shape takes only one of the
      // two places the card may go.
      Map<String, Object?> within(
        Map<String, Object?> json,
        List<String> prefixes,
      ) {
        final web =
            json['webRequests']!
                as Map<String, Object?>; // cast-ok: a shape's own JSON
        final address =
            web['address']! as Map<String, Object?>; // cast-ok: as above
        return {
          ...json,
          'webRequests': {
            ...web,
            'address': {
              ...address,
              'base': {'pinned': 'serviceUrl', 'within': prefixes},
            },
          },
        };
      }

      final wide = PostShapeName.parse('wide')!;
      final narrow = PostShapeName.parse('narrow')!;
      final rules = RulesVersion(
        entry,
        tableOf(
          [cards(shape: wide, answeredShape: narrow)],
          also: {
            wide: shapeOf(within(slackCardShapeJson(), ['https://slack.com/'])),
            narrow: shapeOf(
              within(slackAnsweredCardShapeJson(), ['https://slack.com/a/']),
            ),
          },
        )!,
      );
      Object? granted(String serviceUrl) => rules.approvalCardGrantFor(
        at: (
          address: at.address,
          containingAddress: null,
          postEndpoint: PostEndpoint.of(slackEndpoint.platform, {
            ...slackEndpoint.pinMap,
            pin('serviceUrl'): serviceUrl,
          }),
        ),
      );
      expect(granted('https://slack.com/a/'), isNotNull);
      expect(granted('https://slack.com/b/'), isNull);
      expect(granted('https://slack.com/a/b/'), isNotNull);
      for (final cut in ['%3F', '%23']) {
        expect(granted('https://slack.com/a/b${cut}x/'), isNull, reason: cut);
      }
    });

    test('may be posted beside a post row that needs an okay', () {
      final grant = cardFor([posts(hartOrMaya), cards()])!;
      expect(grant.shape.id, slackCardShape.id);
      expect(grant.to, slackEndpoint);
      expect(grant.account, bot);
      expect(grant.row, named('cards'));
      expect(grant.version, entry);
    });

    test('is not granted by a post row, nor a post by a card row', () {
      expect(cardFor([posts(const NeedsNothingFirst())]), isNull);
      expect(
        RulesVersion(entry, tableOf([cards()])!).postGrantFor(at: at),
        isNull,
      );
    });

    test('is confined as a post is', () {
      final rows = [cards()];
      expect(
        cardFor(
          rows,
          from: (
            address: at.address,
            containingAddress: null,
            postEndpoint: null,
          ),
        ),
        isNull,
      );
      expect(
        cardFor(
          rows,
          from: (
            address: AddressInExternalSystem.parse('teams:19:x')!,
            containingAddress: null,
            postEndpoint: slackEndpoint,
          ),
        ),
        isNull,
      );
      expect(
        cardFor([
          cards(where: InMission(AddressInExternalSystem.parse('slack:C999')!)),
        ]),
        isNull,
      );
      expect(
        RulesVersion(entry, tableOf(rows)!).approvalCardGrantFor(at: null),
        isNull,
      );
    });

    test('is drawn in a card shape, by one row, as someone', () {
      expect(tableOf([cards(shape: slack)]), isNull);
      expect(tableOf([cards(), cards(name: 'cards-too')]), isNull);
      expect(
        MayPostApprovalCard.of(
          name: named('cards'),
          where: const Anywhere(),
          goesAs: nobody,
          shape: card,
          answeredShape: answeredCard,
        ),
        isNull,
      );
    });

    test('row in a rules file is read, and answers as the one written', () {
      final written = tableOf([posts(hartOrMaya), cards()])!;
      final grant = RulesVersion(
        entry,
        read(plain(written)),
      ).approvalCardGrantFor(at: at)!;
      expect(grant.card.row, named('cards'));
      expect(grant.card.shape, written.postShapes[card]);
      expect(grant.answered, written.postShapes[answeredCard]);
    });

    test('row in a rules file is refused beside a row that could read the card '
        'back', () {
      final json = plain(tableOf([cards()])!);
      final fetch = MayFetch(
        name: named('reads-back'),
        where: const Anywhere(),
        grant: GrantToFetch(
          FromAddressesUnder(
            AddressPrefix.of(
              Origin.parse('https://slack.com')!,
              PathPrefix.parse('/api/')!,
            ),
          ),
          GoesAsAccount(Account.parse('another-bot')!),
          keeps: whole,
        ),
        needsFirst: const NeedsNothingFirst(),
      );
      final both = plain(tableOf([fetch])!)['rules']! as List<Object?>;
      json['rules'] = [...json['rules']! as List<Object?>, ...both];
      expect(
        () => read(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains("would let raw requests past a post's shape"),
          ),
        ),
      );
    });
  });

  test('waiting on a person names at least one', () {
    expect(WaitsOnPerson.of(const []), isNull);
    expect(WaitsOnPerson.of([hart])!.people, {hart});
  });
}
