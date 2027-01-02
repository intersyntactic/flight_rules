// A tool's raw requests may not reach where a row posts as the same account.
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, PersonAccounts, PersonName, RuleName;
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

  /// Slack's shape with its base pinned within [prefix].
  PostShape pinnedWithin(String prefix) => shapeOf({
    ...slackShapeJson(),
    'webRequests': {
      ...slackShapeJson()['webRequests']!
          as Map<String, Object?>, // cast-ok: a shape's own JSON
      'address': {
        'base': {
          'pinned': 'serviceUrl',
          'within': [prefix],
        },
        'segments': [
          {'literal': 'chat.postMessage'},
        ],
      },
    },
  });
  final shapes = {
    shapeNamed('slack'): slackShape,
    shapeNamed('pinned'): pinnedWithin('https://slack.com/api/'),
    shapeNamed('deeper'): pinnedWithin('https://slack.com/api/v2/'),
    shapeNamed('card'): slackCardShape,
    shapeNamed('answered'): shapeOf(
      slackAnsweredCardShapeJson(base: 'https://slack.com/slack/changes/'),
    ),
    shapeNamed('whatsapp'): whatsAppShape,
    for (final kind in ['live', 'posted'])
      shapeNamed(kind): shapeOf(xflowShapeJson(kind)),
  };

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
  Rule fetches(WhereFetchesReadFrom from, {GoesAs? goesAs}) => MayFetch(
    name: named('fetches'),
    where: const Anywhere(),
    grant: GrantToFetch(from, goesAs ?? bot, keeps: const KeepsWholeBody()),
    needsFirst: const NeedsNothingFirst(),
  );
  Rule posts(
    String shape, {
    Where where = const Anywhere(),
    NeedsFirst needsFirst = const NeedsNothingFirst(),
  }) => MayPost.of(
    name: named('posts'),
    where: where,
    goesAs: bot,
    shape: shapeNamed(shape),
    needsFirst: needsFirst,
  )!;
  final cards = MayPostApprovalCard.of(
    name: named('cards'),
    where: const Anywhere(),
    goesAs: bot,
    shape: shapeNamed('card'),
    answeredShape: shapeNamed('answered'),
  )!;
  final streams = MayStream.of(
    name: named('streams'),
    where: const Anywhere(),
    goesAs: bot,
    shape: shapeNamed('live'),
  )!;
  final slackApi = under('https://slack.com', '/api/');

  void refusedEitherWay(Rule a, Rule b, String why) {
    expect(tableOf([a]), isNotNull, reason: why);
    expect(tableOf([b]), isNotNull, reason: why);
    expect(tableOf([a, b]), isNull, reason: why);
    expect(tableOf([b, a]), isNull, reason: why);
  }

  test('refused beside a post or card row as the same account', () {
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
  });

  test('refused where it could change a card, as any account', () {
    final changes = under('https://slack.com', '/slack/changes/');
    for (final goesAs in [bot, other]) {
      refusedEitherWay(requests(changes, goesAs: goesAs), cards, '$goesAs');
    }
    refusedEitherWay(fetches(FromAddressesUnder(changes)), cards, 'a fetch');
    expect(tableOf([requests(changes), posts('slack')]), isNotNull);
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

  final gated = posts(
    'slack',
    needsFirst: NeedsOkayFrom(
      const Anyone(),
      answerWithin: AnswerWithin.ofSeconds(60)!,
    ),
  );

  test('refused as any account beside a gated post or a card', () {
    for (final (why, row) in [('a gated post', gated), ('a card', cards)]) {
      refusedEitherWay(requests(slackApi, goesAs: other), row, why);
    }
  });

  test('refused under the same path in another case', () {
    refusedEitherWay(
      requests(under('https://slack.com', '/API/')),
      posts('slack'),
      'upper case',
    );
  });

  test('refused under the same path with a doubled slash', () {
    refusedEitherWay(
      requests(under('https://slack.com', '/api//v2/')),
      posts('deeper'),
      'doubled slash',
    );
  });

  Rule creates(String pattern, {String account = 'hart-bot'}) =>
      MayCreateFromBuiltFile(
        name: named('creates'),
        where: const Anywhere(),
        grant: GrantToCreateFromBuiltFile.of(
          origin: Origin.parse('https://slack.com')!,
          patterns: [PathPattern.parse(pattern)!],
          account: Account.parse(account)!,
          sendsBuiltFile: SendsBuiltFile.upTo(1000)!,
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
        needsFirst: const NeedsNothingFirst(),
      );

  test('a creation counts, since some sites send a message by PUT', () {
    refusedEitherWay(creates('/api/rooms/{name}'), posts('slack'), 'one bot');
    refusedEitherWay(
      creates('/api/rooms/{name}', account: 'other-bot'),
      gated,
      'another bot, past an okay',
    );
    expect(tableOf([creates('/files/{name}'), gated]), isNotNull);
  });

  test('a creation counts under the same path in another case', () {
    for (final pattern in ['/API/rooms/{name}', '/API/{folders}/{name}']) {
      refusedEitherWay(creates(pattern), posts('slack'), pattern);
      refusedEitherWay(
        creates(pattern, account: 'other-bot'),
        gated,
        '$pattern, past an okay',
      );
    }
  });

  Rule fetchesMatching(
    List<String> patterns, {
    String site = 'https://slack.com',
    GoesAs? goesAs,
  }) => fetches(
    FromPathsMatching.of(Origin.parse(site)!, [
      for (final pattern in patterns) PathPattern.parse(pattern)!,
    ])!,
    goesAs: goesAs,
  );

  test('a fetch by a pattern with a blank counts, as a prefix does', () {
    for (final pattern in [
      '/api/{name}',
      '/api/{name}/history',
      '/api/{name}.json',
      '/api/{folders}/{name}',
      '/API/rooms/{name}',
    ]) {
      for (final (why, row) in [
        ('a post', posts('slack')),
        ('a card', cards),
        ('a gated post', gated),
      ]) {
        refusedEitherWay(fetchesMatching([pattern]), row, '$pattern, $why');
        refusedEitherWay(
          fetchesMatching(['/files/{name}', pattern]),
          row,
          '$pattern, $why, one pattern of two',
        );
      }
      for (final (why, row) in [('a card', cards), ('a gated post', gated)]) {
        refusedEitherWay(
          fetchesMatching([pattern], goesAs: other),
          row,
          '$pattern, another account beside $why',
        );
      }
      for (final (why, row) in [
        ('another account', fetchesMatching([pattern], goesAs: other)),
        (
          'another site',
          fetchesMatching([pattern], site: 'https://graph.example'),
        ),
      ]) {
        expect(tableOf([row, posts('slack')]), isNotNull, reason: why);
      }
    }
    for (final path in ['/files/{name}', '/files/{folders}/{name}']) {
      expect(
        tableOf([
          fetchesMatching([path]),
          gated,
        ]),
        isNotNull,
        reason: path,
      );
    }
  });

  test('beside a card row a fetch by a pattern with no blank counts too, since '
      'it may return the card with its secrets', () {
    for (final goesAs in [bot, other]) {
      for (final path in [
        '/api/rooms/C1/history',
        '/slack/changes/C1',
        '/slack/changes',
      ]) {
        refusedEitherWay(
          fetchesMatching([path], goesAs: goesAs),
          cards,
          '$path as $goesAs',
        );
      }
    }
    refusedEitherWay(
      fetchesMatching(['/files/a', '/api/rooms/C1/history']),
      cards,
      'one pattern of two',
    );
  });

  test("beside a card row the card's whole site counts, since its base may be "
      'narrower than the API', () {
    final narrow = {
      shapeNamed('card'): shapeOf({
        ...slackCardShapeJson(),
        'webRequests': {
          ...slackCardShapeJson()['webRequests']!
              as Map<String, Object?>, // cast-ok: a shape's own JSON
          'address': {
            'base': {
              'pinned': 'serviceUrl',
              'within': ['https://slack.com/au/'],
            },
            'segments': [
              {'literal': 'activities'},
            ],
          },
        },
      }),
      shapeNamed('answered'): shapeOf({
        ...slackAnsweredCardShapeJson(),
        'webRequests': {
          ...slackAnsweredCardShapeJson()['webRequests']!
              as Map<String, Object?>, // cast-ok: a shape's own JSON
          'address': {
            'base': {
              'pinned': 'serviceUrl',
              'within': ['https://slack.com/au/'],
            },
            'segments': [
              {'literal': 'activities'},
              {'changedMessage': <String, Object?>{}},
            ],
          },
        },
      }),
    };
    expect(tableOf([cards], also: narrow), isNotNull);
    for (final goesAs in [bot, other]) {
      for (final (why, row) in [
        (
          'requests by another path',
          requests(under('https://slack.com', '/teams/'), goesAs: goesAs),
        ),
        ('one exact address', fetchesMatching(['/files/a'], goesAs: goesAs)),
        ('a blank', fetchesMatching(['/files/{name}'], goesAs: goesAs)),
      ]) {
        for (final rows in [
          [row, cards],
          [cards, row],
        ]) {
          expect(tableOf(rows, also: narrow), isNull, reason: '$why, $goesAs');
        }
      }
    }
    for (final account in ['hart-bot', 'other-bot']) {
      expect(
        tableOf([
          creates('/files/{name}', account: account),
          cards,
        ], also: narrow),
        isNull,
        reason: 'a creation as $account',
      );
    }
    for (final (why, row) in [
      (
        'another site',
        fetchesMatching(['/files/a'], site: 'https://graph.example'),
      ),
      (
        'no account, so nothing of the bot to read',
        fetchesMatching(['/files/a'], goesAs: const GoesAsNobody()),
      ),
    ]) {
      expect(tableOf([row, cards], also: narrow), isNotNull, reason: why);
    }
  });

  test('a raw request to the very address a shape is sent under counts, since '
      'some sites take it as the same without its last slash', () {
    final rooms = shapeNamed('rooms');
    final shape = shapeOf({
      ...slackShapeJson(),
      'webRequests': {
        ...slackShapeJson()['webRequests']!
            as Map<String, Object?>, // cast-ok: a shape's own JSON
        'address': {
          'base': {'literal': 'https://slack.com/v1/rooms/'},
          'segments': <Object?>[],
        },
      },
    });
    RulesTable? beside(Rule row) =>
        tableOf([row, posts('rooms')], also: {rooms: shape});
    expect(beside(fetchesMatching(['/v2/{name}'])), isNotNull);
    expect(beside(fetchesMatching(['/v1/{name}'])), isNull);
    expect(beside(creates('/v1/{name}')), isNull);
  });

  test('a raw request that a site could cut short counts', () {
    for (final cut in ['/api%3Fx/', '/api%23x/', '/api%3F/y/']) {
      refusedEitherWay(
        requests(under('https://slack.com', cut)),
        posts('slack'),
        cut,
      );
    }
  });

  test(
    'beside a post row it is allowed: it reads one address the row spells',
    () {
      for (final row in [posts('slack'), gated]) {
        expect(
          tableOf([
            fetchesMatching(['/api/rooms/C1/history']),
            row,
          ]),
          isNotNull,
        );
      }
      refusedEitherWay(
        fetchesMatching(['/api/rooms/C1/history', '/api/{name}']),
        gated,
        'beside a pattern with one',
      );
    },
  );

  test('allowed as another account beside an ungated post, or elsewhere', () {
    for (final (why, rows) in [
      ('another account', [requests(slackApi, goesAs: other), posts('slack')]),
      (
        'going as nobody',
        [requests(slackApi, goesAs: const GoesAsNobody()), gated],
      ),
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
        [requests(slackApi), posts('posted'), streams],
      ),
    ]) {
      expect(tableOf(rows), isNotNull, reason: why);
    }
  });
}
