// A tool's raw requests may not reach where a row posts as the same account.
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show PersonAccounts, RuleName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'post_shapes.dart';

void main() {
  final bot = GoesAsAccount(Account.parse('hart-bot')!);
  final other = GoesAsAccount(Account.parse('other-bot')!);
  RuleName named(String s) => RuleName.parse(s)!;
  PostShapeName shapeNamed(String s) => PostShapeName.parse(s)!;
  final channel = AddressInExternalSystem.parse('slack:C1')!;
  final otherChannel = AddressInExternalSystem.parse('slack:C2')!;

  /// Slack's shape with its base pinned within `https://slack.com/api/`.
  final pinnedBase = shapeOf({
    ...slackShapeJson(),
    'webRequests': {
      ...slackShapeJson()['webRequests']!
          as Map<String, Object?>, // cast-ok: a shape's own JSON
      'address': {
        'base': {
          'pinned': 'serviceUrl',
          'within': ['https://slack.com/api/'],
        },
        'segments': [
          {'literal': 'chat.postMessage'},
        ],
      },
    },
  });
  final shapes = {
    shapeNamed('slack'): slackShape,
    shapeNamed('pinned'): pinnedBase,
    shapeNamed('card'): slackCardShape,
    shapeNamed('whatsapp'): whatsAppShape,
    for (final kind in ['piece', 'retraction', 'end', 'posted'])
      shapeNamed(kind): shapeOf(xflowShapeJson(kind)),
    // The same stream, sent as web requests to xflow's server.
    for (final kind in ['piece', 'retraction', 'end'])
      shapeNamed('web_$kind'): shapeOf(
        {
          ...xflowShapeJson(kind),
          'webRequests': {
            'address': {
              'base': {'literal': 'https://xflow.example/$kind/'},
              'segments': [
                {'pinned': 'conversation'},
              ],
            },
            'response':
                (slackShapeJson()['webRequests']!
                    as Map<String, Object?>)['response'], // cast-ok: as above
          },
        }..remove('toConversation'),
      ),
  };

  RulesTable? tableOf(Iterable<Rule> rows) => RulesTable.of(
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
    people: PersonAccounts.of(const {}),
    postShapes: shapes,
    rules: rows,
  );

  AddressPrefix under(String origin, String path) =>
      AddressPrefix.of(Origin.parse(origin)!, PathPrefix.parse(path)!);
  Rule requests(
    AddressPrefix prefix, {
    GoesAs? goesAs,
    Where where = const Anywhere(),
  }) => MayMakeWebRequests(
    name: named('requests'),
    where: where,
    grant: GrantToMakeWebRequests(
      ToAddressesUnder(prefix),
      goesAs ?? bot,
      keeps: const KeepsWholeBody(),
    ),
    needsFirst: const NeedsNothingFirst(),
  );
  Rule fetches(WhereFetchesReadFrom from) => MayFetch(
    name: named('fetches'),
    where: const Anywhere(),
    grant: GrantToFetch(from, bot, keeps: const KeepsWholeBody()),
    needsFirst: const NeedsNothingFirst(),
  );
  Rule posts(String shape, {Where where = const Anywhere()}) => MayPost.of(
    name: named('posts'),
    where: where,
    goesAs: bot,
    shape: shapeNamed(shape),
    needsFirst: const NeedsNothingFirst(),
  )!;
  final cards = MayPostApprovalCard.of(
    name: named('cards'),
    where: const Anywhere(),
    goesAs: bot,
    shape: shapeNamed('card'),
  )!;
  Rule streams(String prefix) => MayStream.of(
    name: named('streams'),
    where: const Anywhere(),
    goesAs: bot,
    piece: shapeNamed('${prefix}piece'),
    retraction: shapeNamed('${prefix}retraction'),
    end: shapeNamed('${prefix}end'),
  )!;
  final slackApi = under('https://slack.com', '/api/');

  void refusedEitherWay(Rule a, Rule b, String why) {
    expect(tableOf([a]), isNotNull, reason: why);
    expect(tableOf([b]), isNotNull, reason: why);
    expect(tableOf([a, b]), isNull, reason: why);
    expect(tableOf([b, a]), isNull, reason: why);
  }

  test('refused beside a post, card or stream row as the same account', () {
    for (final (why, row) in [
      ('a post', posts('slack')),
      ('a post at a pinned base', posts('pinned')),
      ('a card', cards),
    ]) {
      refusedEitherWay(requests(slackApi), row, why);
      refusedEitherWay(
        requests(under('https://slack.com', '/')),
        row,
        '$why, from above',
      );
      refusedEitherWay(fetches(FromAddressesUnder(slackApi)), row, '$why, GET');
    }
    for (final kind in ['piece', 'retraction', 'end']) {
      refusedEitherWay(
        requests(under('https://xflow.example', '/$kind/margin-1/')),
        streams('web_'),
        "a stream's $kind, from below",
      );
    }
  });

  test('refused whichever mission each covers, since a raw request picks '
      'where it lands', () {
    refusedEitherWay(
      requests(slackApi, where: InMission(channel)),
      posts('slack', where: InMission(otherChannel)),
      'another mission',
    );
  });

  test("refused under a shape's base, not only at its own address", () {
    // An older version of the call WhatsApp's shape names sends messages too.
    refusedEitherWay(
      requests(under('https://graph.facebook.com', '/v26.0/')),
      posts('whatsapp'),
      'an older version of the call',
    );
  });

  test('allowed as another account, or elsewhere', () {
    for (final (why, rows) in [
      ('another account', [requests(slackApi, goesAs: other), posts('slack')]),
      (
        'another path',
        [requests(under('https://slack.com', '/files/')), posts('slack')],
      ),
      (
        'another site',
        [requests(under('https://graph.example', '/api/')), posts('slack')],
      ),
      (
        'posts that make no web request',
        [requests(slackApi), posts('posted'), streams('')],
      ),
      (
        'a fetch by pattern, which fixes its path and words',
        [
          fetches(
            FromPathsMatching.of(Origin.parse('https://slack.com')!, [
              PathPattern.parse('/api/{name}')!,
            ])!,
          ),
          posts('slack'),
        ],
      ),
    ]) {
      expect(tableOf(rows), isNotNull, reason: why);
    }
  });
}
