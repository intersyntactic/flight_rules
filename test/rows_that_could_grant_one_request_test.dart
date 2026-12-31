import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show AddressInExternalSystem;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show PersonAccounts, RuleName;
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show KeepsWholeBody, RedirectsTo;
import 'package:test/test.dart';

import 'post_shapes.dart';

void main() {
  final slack = PostShapeName.parse('slack')!;
  final graph = Origin.parse('https://graph.microsoft.com')!;
  final teams = Origin.parse('https://smba.trafficmanager.net')!;
  final bot = Account.parse('graph-reader')!;
  final otherBot = Account.parse('graph-writer')!;
  final finance = AddressInExternalSystem.parse('teams:19:finance@thread.v2')!;
  final legal = AddressInExternalSystem.parse('teams:19:legal@thread.v2')!;

  PathPattern pattern(
    String path, {
    Map<String, (QueryOptionPresence, List<String>)> query = const {},
  }) => PathPattern.parse(
    path,
    queryOptions: {
      for (final MapEntry(key: name, value: (presence, words)) in query.entries)
        QueryOptionName.parse(name)!: QueryOptionRule.of(presence, [
          for (final word in words) QueryOptionWord.parse(word)!,
        ])!,
    },
  )!;
  PathPrefix prefix(String raw) => PathPrefix.parse(raw)!;

  group('two path patterns share a path', () {
    void shares(String a, String b, Matcher expected) {
      expect(pattern(a).sharesAPathWith(pattern(b)), expected, reason: a);
      expect(pattern(b).sharesAPathWith(pattern(a)), expected, reason: b);
    }

    test('when they spell one path', () {
      shares('/v1.0/drives/d/items/f', '/v1.0/drives/d/items/f', isTrue);
    });

    test('never with different numbers of segments', () {
      shares(
        '/v1.0/drives/d/items/F/children',
        '/v1.0/drives/d/items/F:/{name}:/content',
        isFalse,
      );
    });

    test('when a name accepts the literal opposite it', () {
      shares('/items/{name}/content', '/items/a.docx/content', isTrue);
    });

    test('never when a name refuses the literal opposite it', () {
      shares('/items/{name}', '/items/a:b', isFalse);
    });

    test('comparing literals decoded', () {
      shares('/items/01F%3A/x', '/items/01F:/x', isTrue);
    });

    test('never when one name must end with a colon and the other bars it', () {
      shares('/items/F:/{name}:/content', '/items/F:/{name}/content', isFalse);
    });

    test('when one suffix ends the other', () {
      shares('/files/{name}.docx', '/files/{name}x', isTrue);
      shares('/files/{name}.docx', '/files/{name}', isTrue);
    });

    test('never when neither suffix ends the other', () {
      shares('/files/{name}.docx', '/files/{name}.pdf', isFalse);
    });

    group('by query', () {
      const must = QueryOptionPresence.mustCarry;
      const may = QueryOptionPresence.mayCarry;
      bool sharesWith(
        Map<String, (QueryOptionPresence, List<String>)> a,
        Map<String, (QueryOptionPresence, List<String>)> b,
      ) {
        final x = pattern('/items/children', query: a);
        final y = pattern('/items/children', query: b);
        final answer = x.sharesAPathWith(y);
        expect(y.sharesAPathWith(x), answer);
        return answer;
      }

      test('when what one must carry the other allows', () {
        expect(
          sharesWith(
            {
              r'$select': (must, ['name', 'size']),
            },
            {
              r'$select': (may, ['size']),
            },
          ),
          isTrue,
        );
      });

      test('never when they allow no word in common for it', () {
        expect(
          sharesWith(
            {
              r'$select': (must, ['name']),
            },
            {
              r'$select': (must, ['folder']),
            },
          ),
          isFalse,
        );
      });

      test('never when the other may not carry it', () {
        expect(
          sharesWith({
            r'$select': (must, ['name']),
          }, {}),
          isFalse,
        );
      });

      test('when neither must carry anything', () {
        expect(
          sharesWith(
            {
              r'$select': (may, ['name']),
            },
            {
              r'$top': (may, ['ten']),
            },
          ),
          isTrue,
        );
      });
    });
  });

  group('a path pattern reaches under a prefix', () {
    test('when it goes past the prefix along its segments', () {
      expect(
        pattern('/v1.0/drives/{name}/children').reachesUnder(prefix('/v1.0/')),
        isTrue,
      );
      expect(
        pattern('/items/01F:/{name}').reachesUnder(prefix('/items/01F%3A/')),
        isTrue,
      );
    });

    test('when the prefix has a doubled slash', () {
      expect(pattern('/a/b/{name}').reachesUnder(prefix('/a//b/')), isTrue);
    });

    test('never when it ends at or before the prefix', () {
      expect(
        pattern('/v1.0/drives/{name}').reachesUnder(prefix('/v1.0/drives/d/')),
        isFalse,
      );
    });

    test('never when a segment differs', () {
      expect(
        pattern('/v1.0/sites/{name}/x').reachesUnder(prefix('/v1.0/drives/')),
        isFalse,
      );
    });
  });

  group('two fetch sources share an address', () {
    FromAddressesUnder under(Origin origin, String raw) =>
        FromAddressesUnder(AddressPrefix.of(origin, prefix(raw)));
    FromPathsMatching matching(Origin origin, String path) =>
        FromPathsMatching.of(origin, [pattern(path)])!;

    test('when one prefix starts the other', () {
      expect(
        under(graph, '/v1.0/').sharesAnAddressWith(under(graph, '/v1.0/d/')),
        isTrue,
      );
      expect(
        under(graph, '/').sharesAnAddressWith(under(graph, '/v1.0/')),
        isTrue,
      );
    });

    test('never when the prefixes part', () {
      expect(
        under(graph, '/v1.0/a/').sharesAnAddressWith(under(graph, '/v1.0/b/')),
        isFalse,
      );
    });

    test('never on different origins', () {
      expect(under(graph, '/').sharesAnAddressWith(under(teams, '/')), isFalse);
      expect(
        matching(
          graph,
          '/a/{name}',
        ).sharesAnAddressWith(matching(teams, '/a/{name}')),
        isFalse,
      );
    });

    test('when a pattern reaches under a prefix, either way round', () {
      final a = under(graph, '/v1.0/');
      final b = matching(graph, '/v1.0/drives/{name}');
      expect(a.sharesAnAddressWith(b), isTrue);
      expect(b.sharesAnAddressWith(a), isTrue);
    });

    test('when they differ only by a leading byte-order mark', () {
      const mark = '%EF%BB%BF';
      final marked = under(graph, '/r/${mark}a/');
      final plain = under(graph, '/r/a/');
      for (final (a, b) in [
        (marked, plain),
        (marked, matching(graph, '/r/a/{name}')),
        (plain, matching(graph, '/r/${mark}a/{name}')),
        (matching(graph, '/r/${mark}a/{name}'), matching(graph, '/r/a/{name}')),
      ]) {
        expect(a.sharesAnAddressWith(b), isTrue);
        expect(b.sharesAnAddressWith(a), isTrue);
      }
    });

    test(
      'and no pattern holds what a prefix is split or cut at, or a dot segment',
      () {
        for (final raw in [
          '/r/a%5Cb/{name}',
          '/r/{name}%5Cb/{name}',
          '/r/%EF%BB%BF./{name}',
          '/r/%EF%BB%BF../{name}',
          '/r/a%23b/{name}',
        ]) {
          expect(PathPattern.parse(raw), isNull, reason: raw);
        }
      },
    );

    test('when one escapes a slash the other writes', () {
      for (final escaped in ['/r/a%2Fb/', '/r/a%5Cb/', '/r/a%5C.%5Cb/']) {
        expect(
          under(graph, escaped).sharesAnAddressWith(under(graph, '/r/a/b/c/')),
          isTrue,
          reason: escaped,
        );
        expect(
          under(
            graph,
            escaped,
          ).sharesAnAddressWith(matching(graph, '/r/a/b/{name}')),
          isTrue,
          reason: escaped,
        );
      }
    });

    test('however many byte-order marks start a segment', () {
      const mark = '%EF%BB%BF';
      for (final a in ['', mark, '$mark$mark', '$mark$mark$mark']) {
        for (final b in ['', mark, '$mark$mark', '$mark$mark$mark']) {
          final prefixed = under(graph, '/r/${a}a/');
          for (final other in [
            under(graph, '/r/${b}a/'),
            matching(graph, '/r/${b}a/{name}'),
          ]) {
            expect(prefixed.sharesAnAddressWith(other), isTrue);
            expect(other.sharesAnAddressWith(prefixed), isTrue);
          }
        }
      }
    });

    test('when a segment of one prefix is only a byte-order mark', () {
      expect(
        under(
          graph,
          '/r/%EF%BB%BF/a/',
        ).sharesAnAddressWith(under(graph, '/r/a/')),
        isTrue,
      );
      expect(PathPattern.parse('/r/%EF%BB%BF/{name}'), isNull);
    });

    test('when they differ only in case', () {
      final a = under(graph, '/r/Clients/');
      expect(a.sharesAnAddressWith(under(graph, '/r/clients/')), isTrue);
      expect(
        a.sharesAnAddressWith(matching(graph, '/r/clients/{name}')),
        isTrue,
      );
    });
  });

  group('two web-request targets share an address', () {
    ToAddressesUnder under(Origin origin, String raw) =>
        ToAddressesUnder(AddressPrefix.of(origin, prefix(raw)));

    test('when they differ only in case', () {
      expect(
        under(graph, '/V1.0/').sharesAnAddressWith(under(graph, '/v1.0/d/')),
        isTrue,
      );
    });

    test('when two prefixes on one origin meet', () {
      expect(
        under(teams, '/v3/').sharesAnAddressWith(under(teams, '/')),
        isTrue,
      );
      expect(
        under(teams, '/v3/').sharesAnAddressWith(under(graph, '/')),
        isFalse,
      );
    });
  });

  group('a rules table', () {
    final startingModel = ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-sonnet')!,
    );
    RulesTable? tableOf(Iterable<Rule> rules) => RulesTable.of(
      askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
      startingModel: startingModel,
      people: PersonAccounts.of(const {}),
      postShapes: {slack: slackShape},
      rules: rules,
    );
    MayFetch fetchRow(
      String name,
      String path, {
      Where where = const Anywhere(),
      GoesAs? goesAs,
    }) => MayFetch(
      name: RuleName.parse(name)!,
      where: where,
      grant: GrantToFetch(
        FromPathsMatching.of(graph, [pattern(path)])!,
        goesAs ?? GoesAsAccount(bot),
        keeps: const KeepsWholeBody(),
      ),
      needsFirst: const NeedsNothingFirst(),
    );

    test('takes a listing row and a file row, which never share a path', () {
      expect(
        tableOf([
          fetchRow('lists-folder', '/v1.0/drives/d/items/F/children'),
          fetchRow('reads-file', '/v1.0/drives/d/items/F:/{name}:/content'),
        ]),
        isNotNull,
      );
    });

    test('refuses two rows that share a path, even when they agree', () {
      final rows = [
        fetchRow('reads-file', '/v1.0/drives/d/items/F:/{name}:/content'),
        fetchRow(
          'reads-report',
          '/v1.0/drives/d/items/F:/report.docx:/content',
        ),
      ];
      expect(tableOf(rows), isNull);
      expect(tableOf(rows.reversed), isNull);
    });

    test('takes them going as different accounts', () {
      expect(
        tableOf([
          fetchRow('reads-file', '/v1.0/d/{name}'),
          fetchRow(
            'writes-file',
            '/v1.0/d/{name}',
            goesAs: GoesAsAccount(otherBot),
          ),
        ]),
        isNotNull,
      );
    });

    test('takes them for different missions, or different trajectories', () {
      expect(
        tableOf([
          fetchRow('in-finance', '/v1.0/d/{name}', where: InMission(finance)),
          fetchRow('in-legal', '/v1.0/d/{name}', where: InMission(legal)),
        ]),
        isNotNull,
      );
      expect(
        tableOf([
          fetchRow(
            'at-finance',
            '/v1.0/d/{name}',
            where: AtTrajectoryAddress(finance),
          ),
          fetchRow(
            'at-legal',
            '/v1.0/d/{name}',
            where: AtTrajectoryAddress(legal),
          ),
        ]),
        isNotNull,
      );
    });

    test('refuses a mission row beside a trajectory row', () {
      expect(
        tableOf([
          fetchRow('in-finance', '/v1.0/d/{name}', where: InMission(finance)),
          fetchRow(
            'at-legal',
            '/v1.0/d/{name}',
            where: AtTrajectoryAddress(legal),
          ),
        ]),
        isNull,
      );
    });

    group('row kinds', () {
      final everywhere = AddressPrefix.of(graph, prefix('/'));
      RuleName named(String name) => RuleName.parse(name)!;
      // One maker for each kind of row, every row as broad as its kind
      // allows: anywhere, going as nobody where a row says, reaching all of
      // graph. Two rows can overlap only when they grant the same kind of
      // request.
      final kinds = <(String, String?, Rule Function(String))>[
        (
          'fetch',
          'fetch',
          (name) => MayFetch(
            name: named(name),
            where: const Anywhere(),
            grant: GrantToFetch(
              FromAddressesUnder(everywhere),
              const GoesAsNobody(),
              keeps: const KeepsWholeBody(),
            ),
            needsFirst: const NeedsNothingFirst(),
          ),
        ),
        (
          'fetchFromAnyAddress',
          'fetch',
          (name) => MayFetchFromAnyAddress(
            name: named(name),
            where: const Anywhere(),
            keeps: const KeepsWholeBody(),
            needsFirst: const NeedsNothingFirst(),
          ),
        ),
        (
          'makeWebRequests',
          'webRequest',
          (name) => MayMakeWebRequests(
            name: named(name),
            where: const Anywhere(),
            grant: GrantToMakeWebRequests(
              ToAddressesUnder(everywhere),
              const GoesAsNobody(),
              keeps: const KeepsWholeBody(),
            ),
            needsFirst: const NeedsNothingFirst(),
          ),
        ),
        (
          'makeWebRequestsToAnyAddress',
          'webRequest',
          (name) => MayMakeWebRequestsToAnyAddress(
            name: named(name),
            where: const Anywhere(),
            keeps: const KeepsWholeBody(),
            needsFirst: const NeedsNothingFirst(),
          ),
        ),
        (
          'followRedirect',
          null,
          (name) => MayFollowRedirect(
            name: named(name),
            where: const Anywhere(),
            to: RedirectsTo.of([HttpsOrigin.of(graph)!])!,
          ),
        ),
        (
          'post',
          'post',
          (name) => MayPost.of(
            name: named(name),
            where: const Anywhere(),
            goesAs: GoesAsAccount(bot),
            shape: slack,
            needsFirst: const NeedsNothingFirst(),
          )!,
        ),
        (
          'sendToMission',
          null,
          (name) => MaySendToMission(
            name: named(name),
            who: const Anyone(),
            where: const Anywhere(),
            to: const ToAnyMission(),
            needsFirst: const NeedsNothingFirst(),
          ),
        ),
        (
          'chooseCallSettings',
          null,
          (name) => MayChooseCallSettings(
            name: named(name),
            who: const Anyone(),
            where: const Anywhere(),
            account: startingModel.account,
            models: const AnyModel(),
            effort: const AnyEffort(),
          ),
        ),
      ];

      for (final (a, aGrants, makeA) in kinds) {
        for (final (b, bGrants, makeB) in kinds) {
          final overlap = aGrants != null && aGrants == bGrants;
          test('$a beside $b is ${overlap ? 'refused' : 'taken'}', () {
            final table = tableOf([makeA('first'), makeB('second')]);
            expect(table, overlap ? isNull : isNotNull);
          });
        }
      }
    });
  });
}
