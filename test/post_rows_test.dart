import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/bot_pool.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show AddressInExternalSystem, PostEndpoint, PostShape;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, PersonAccounts, RuleName;
import 'package:test/test.dart';

import 'granted_now.dart';

import 'post_shapes.dart';

void main() {
  final entry = EntryId.parse('2'.padLeft(64, '0'))!;
  final hart = Account.parse('hart-bot')!;
  final cartCoach = Account.parse('cart-coach')!;
  final agents = BotPool.parse('slack-agents')!;
  final leased = Account.parse('agent-7')!;
  final finance = AddressInExternalSystem.parse('slack:C123')!;
  final legal = AddressInExternalSystem.parse('slack:C456')!;
  final cartChat = AddressInExternalSystem.parse(
    'whatsapp-business:61400000001',
  )!;
  final slack = PostShapeName.parse('slack')!;
  final slackUnfurling = PostShapeName.parse('slack_unfurling')!;
  final whatsApp = PostShapeName.parse('whatsapp')!;
  final shapes = {
    slack: slackShape,
    slackUnfurling: slackUnfurlingShape,
    whatsApp: whatsAppShape,
  };

  MayPost row(
    String name,
    PostShapeName shape, {
    GoesAs? goesAs,
    Where where = const Anywhere(),
  }) => MayPost.of(
    name: RuleName.parse(name)!,
    where: where,
    goesAs: goesAs ?? GoesAsAccount(hart),
    shape: shape,
    needsFirst: const NeedsNothingFirst(),
  )!;

  RulesTable? tableOf(
    Iterable<Rule> rows, {
    Map<PostShapeName, PostShape>? postShapes,
  }) => RulesTable.of(
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
    people: PersonAccounts.of(const {}),
    postShapes: postShapes ?? shapes,
    rules: rows,
  );

  /// The grant for a post to [endpoint] from a trajectory in [address]
  /// (`finance` unless given), the two as one start entry names them.
  PostGrant? grantFor(
    RulesTable table,
    PostEndpoint endpoint, {
    AddressInExternalSystem? address,
    Map<BotPool, Account> leasedNow = const {},
    Set<Account> pooled = const {},
  }) => RulesVersion(entry, table)
      .postGrantFor(
        leasedNow: leasedNow,
        pooled: pooled,
        at: (
          address: address ?? finance,
          containingAddress: null,
          postEndpoint: endpoint,
        ),
      )
      .now;

  group('a post', () {
    final both = tableOf([
      row('posts-on-slack', slack),
      row('posts-on-whatsapp', whatsApp, goesAs: GoesAsAccount(cartCoach)),
    ])!;

    test("is granted in the shape of its platform's row, naming row and "
        'version', () {
      final onSlack = grantFor(both, slackEndpoint)!;
      expect(onSlack.shape, slackShape);
      expect(onSlack.shape.id, slackShape.id);
      expect(onSlack.to, slackEndpoint);
      expect(onSlack.account, hart);
      expect(onSlack.goesAs, GoesAsAccount(hart));
      expect(onSlack.row, RuleName.parse('posts-on-slack'));
      expect(onSlack.version, entry);

      final onWhatsApp = grantFor(both, whatsAppEndpoint, address: cartChat)!;
      expect(onWhatsApp.shape, whatsAppShape);
      expect(onWhatsApp.account, cartCoach);
      expect(onWhatsApp.row, RuleName.parse('posts-on-whatsapp'));
    });

    test('is not granted on a platform no row has a shape for', () {
      final slackOnly = tableOf([row('posts-on-slack', slack)])!;
      expect(grantFor(slackOnly, whatsAppEndpoint, address: cartChat), isNull);
    });

    test('is not granted for no trajectory, or one naming no endpoint, '
        'whatever row fits', () {
      final rules = RulesVersion(entry, both);
      expect(
        rules.postGrantFor(leasedNow: const {}, pooled: const {}, at: null).now,
        isNull,
      );
      expect(
        rules
            .postGrantFor(
              leasedNow: const {},
              pooled: const {},
              at: (
                address: finance,
                containingAddress: null,
                postEndpoint: null,
              ),
            )
            .now,
        isNull,
      );
    });

    test("is not granted to an endpoint on another platform than the "
        "trajectory's address", () {
      // A row fits the WhatsApp endpoint, but the trajectory is in Slack.
      expect(grantFor(both, whatsAppEndpoint), isNull);
      expect(grantFor(both, slackEndpoint, address: cartChat), isNull);
    });

    test('is not granted when the endpoint pins other values than the '
        'shape', () {
      final channelOnly = PostEndpoint.of(slackEndpoint.platform, {
        pin('channel'): 'C123',
      })!;
      expect(grantFor(both, channelOnly), isNull);
    });

    test('is not granted where its row does not cover', () {
      final inFinance = tableOf([
        row('posts-in-finance', slack, where: InMission(finance)),
      ])!;
      expect(grantFor(inFinance, slackEndpoint), isNotNull);
      expect(grantFor(inFinance, slackEndpoint, address: legal), isNull);
    });

    test('goes as a pooled bot only by lease, never by name', () {
      final byName = tableOf([
        row('posts-on-slack', slack, goesAs: GoesAsAccount(leased)),
      ])!;
      expect(grantFor(byName, slackEndpoint, pooled: {leased}), isNull);

      final byLease = tableOf([
        row('posts-on-slack', slack, goesAs: GoesAsBotLeasedFrom(agents)),
      ])!;
      expect(
        grantFor(byLease, slackEndpoint, leasedNow: {agents: leased})?.account,
        leased,
      );
      expect(grantFor(byLease, slackEndpoint), isNull);
    });

    test('row is never one that goes as no one', () {
      expect(
        MayPost.of(
          name: RuleName.parse('posts')!,
          where: const Anywhere(),
          goesAs: const GoesAsNobody(),
          shape: slack,
          needsFirst: const NeedsNothingFirst(),
        ),
        isNull,
      );
    });
  });

  group('a rules table', () {
    test('takes post rows for different platforms side by side', () {
      expect(
        tableOf([row('on-slack', slack), row('on-whatsapp', whatsApp)]),
        isNotNull,
      );
    });

    test('refuses two post rows for one platform that could cover one '
        'trajectory, whatever shape or account', () {
      for (final (a, b) in [
        (row('first', slack), row('second', slack)),
        (row('first', slack), row('second', slackUnfurling)),
        (
          row('first', slack),
          row('second', slack, goesAs: GoesAsAccount(cartCoach)),
        ),
        (
          row('first', slack, where: InMission(finance)),
          row('second', slackUnfurling),
        ),
      ]) {
        expect(tableOf([a, b]), isNull);
        expect(tableOf([b, a]), isNull);
      }
    });

    test('takes one variant per platform in each mission', () {
      expect(
        tableOf([
          row('in-finance', slack, where: InMission(finance)),
          row('in-legal', slackUnfurling, where: InMission(legal)),
        ]),
        isNotNull,
      );
    });

    test('holds a card shape, but refuses a post row naming one', () {
      final card = PostShapeName.parse('slack_card')!;
      final withCard = {...shapes, card: slackCardShape};
      expect(
        tableOf([row('on-slack', slack)], postShapes: withCard),
        isNotNull,
      );
      expect(tableOf([row('as-card', card)], postShapes: withCard), isNull);
    });

    test('refuses a post row naming a shape it does not hold', () {
      expect(tableOf([row('posts', slack)], postShapes: const {}), isNull);
    });

    group('for a direct message and a thread on one platform', () {
      final dm = PostShapeName.parse('slack_dm')!;
      final dmShape = shapeOf(slackShapeJson(pins: const ['channel']));
      final dmEndpoint = PostEndpoint.of(slackEndpoint.platform, {
        pin('channel'): 'D123',
      })!;
      final both = tableOf(
        [row('in-threads', slack), row('in-dms', dm)],
        postShapes: {...shapes, dm: dmShape},
      );

      test('takes a row for each, since they pin different names', () {
        expect(both, isNotNull);
      });

      test('grants each endpoint the shape that pins its names', () {
        expect(
          grantFor(both!, slackEndpoint)?.row,
          RuleName.parse('in-threads'),
        );
        expect(grantFor(both, dmEndpoint)?.row, RuleName.parse('in-dms'));
        expect(grantFor(both, dmEndpoint)?.shape.id, dmShape.id);
      });

      test('refuses two rows whose shapes pin the same names', () {
        final dmUnfurling = PostShapeName.parse('slack_dm_unfurling')!;
        expect(
          tableOf(
            [row('in-dms', dm), row('in-dms-too', dmUnfurling)],
            postShapes: {
              ...shapes,
              dm: dmShape,
              dmUnfurling: shapeOf(
                slackShapeJson(pins: const ['channel'], unfurlLinks: true),
              ),
            },
          ),
          isNull,
        );
      });
    });

    group('as a rules file', () {
      final table = tableOf([
        row('on-slack', slackUnfurling, goesAs: GoesAsBotLeasedFrom(agents)),
        row('on-whatsapp', whatsApp, goesAs: GoesAsAccount(cartCoach)),
      ])!;
      Map<String, Object?> written() =>
          jsonDecode(jsonEncode(table.toJson()))
              as Map<String, Object?>; // cast-ok: a table is a JSON object
      RulesTable read(Map<String, Object?> json) =>
          RulesTable.fromJson(JsonObject.decode(jsonEncode(json)));
      Matcher refusedAt(String part) => throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains(part),
        ),
      );

      test('is format v6, holds its shapes, and reads back whole', () {
        final json = written();
        expect(json['format'], 'v6');
        final back = read(json);
        expect(back.postShapes.keys, unorderedEquals(shapes.keys));
        expect(back.postShapes[slackUnfurling]!.id, slackUnfurlingShape.id);
        expect(jsonEncode(back.toJson()), jsonEncode(table.toJson()));
        final post = RulesVersion(entry, back)
            .postGrantFor(
              leasedNow: const {},
              pooled: const {},
              at: (
                address: cartChat,
                containingAddress: null,
                postEndpoint: whatsAppEndpoint,
              ),
            )
            .now;
        expect(post?.shape.id, whatsAppShape.id);
      });

      test('names the post row in its wire form', () {
        final rules =
            written()['rules']! as List<Object?>; // cast-ok: written above
        expect(rules.first, {
          'name': 'on-slack',
          'where': 'anywhere',
          'allows': {
            'kind': 'post',
            'goesAs': {'kind': 'botLeasedFrom', 'pool': 'slack-agents'},
            'shape': 'slack_unfurling',
          },
          'needsFirst': 'nothing',
        });
      });

      test('refuses a shape name outside the alphabet', () {
        final json = written();
        json['postShapes'] = {'not a name': slackShapeJson()};
        expect(() => read(json), refusedAt('postShapes'));
      });

      test('refuses a post row naming a shape it does not hold', () {
        final json = written();
        json['postShapes'] = {'whatsapp': whatsAppShapeJson()};
        expect(() => read(json), refusedAt('rules[0].allows.shape'));
      });

      test('refuses a post row going as no one', () {
        final json = written();
        final rules = json['rules']! as List<Object?>; // cast-ok: written above
        rules[0] = {
          'name': 'on-slack',
          'where': 'anywhere',
          'allows': {
            'kind': 'post',
            'goesAs': {'kind': 'nobody'},
            'shape': 'slack',
          },
          'needsFirst': 'nothing',
        };
        expect(() => read(json), refusedAt('rules[0].allows.goesAs'));
      });

      test('refuses two post rows whose shapes fit the same endpoints', () {
        final json = written();
        (json['rules']! as List<Object?>).add({
          // cast-ok: written above
          'name': 'on-slack-too',
          'where': 'anywhere',
          'allows': {
            'kind': 'post',
            'goesAs': {'kind': 'account', 'account': 'hart-bot'},
            'shape': 'slack',
          },
          'needsFirst': 'nothing',
        });
        expect(() => read(json), refusedAt('could grant the same post'));
      });

      test('refuses a table with no postShapes section', () {
        final json = written()..remove('postShapes');
        expect(() => read(json), throwsFormatException);
      });

      test('refuses the format before', () {
        final json = written()..['format'] = 'v5';
        expect(() => read(json), throwsFormatException);
      });
    });
  });
}
