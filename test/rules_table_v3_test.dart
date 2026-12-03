import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show AddressInExternalSystem;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart'
    show ModelAndSignIn, ModelName, ModelSignInName;
import 'package:is_shapes/is_shapes.dart'
    show EntryId, PersonAccounts, RuleName;
import 'package:is_sign_in_vocabulary/is_sign_in_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show FollowsNoRedirect, RedirectRule, RedirectsStayUnder, RedirectsTo;
import 'package:test/test.dart';

void main() {
  final graph = Origin.parse('https://graph.microsoft.com')!;
  final teamSite = Origin.parse('https://contoso.sharepoint.com')!;
  final oneDrive = Origin.parse('https://contoso-my.sharepoint.com')!;
  final anySite = Origin.parse('https://news.example')!;
  final bot = SignIn.parse('graph-reader')!;
  final entry = EntryId.parse('3'.padLeft(64, '0'))!;
  final startingModel = ModelAndSignIn(
    signIn: ModelSignInName.parse('claude-team')!,
    model: ModelName.parse('claude-opus-5-5')!,
  );
  final finance = AddressInExternalSystem.parse('teams:19:finance@thread.v2')!;
  final legal = AddressInExternalSystem.parse('teams:19:legal@thread.v2')!;
  RuleName row(String s) => RuleName.parse(s)!;
  WebPath path(String raw) => WebPath.parse(raw)!;

  GrantToFetch driveGrant(String drive) => GrantToFetch(
    FromPathsMatching.of(graph, [
      PathPattern.parse('/v1.0/drives/$drive/items/01F:/{name}:/content')!,
    ])!,
    GoesAsSignIn(bot),
  );
  final teamDrive = MayFetch(
    name: row('reads-team-drive'),
    where: const Anywhere(),
    grant: driveGrant('b!team'),
  );
  final myDrive = MayFetch(
    name: row('reads-my-drive'),
    where: const Anywhere(),
    grant: driveGrant('b!mine'),
  );
  MayFollowRedirect redirect(
    String name,
    String extendsRow,
    Origin to, {
    Where where = const Anywhere(),
  }) => MayFollowRedirect(
    name: row(name),
    where: where,
    extendsRow: row(extendsRow),
    to: RedirectsTo.of(to)!,
  );
  RulesTable? tableOf(Iterable<Rule> rules) => RulesTable.of(
    startingModel: startingModel,
    people: PersonAccounts.of({}),
    rules: rules,
  );
  RulesVersion versionOf(Iterable<Rule> rules) =>
      RulesVersion(entry, tableOf(rules)!);
  RulesTable readBack(RulesTable table) =>
      RulesTable.fromJson(JsonObject.decode(jsonEncode(table.toJson())));
  JsonObject tableJson(String format, List<Object?> rules) => JsonObject.decode(
    jsonEncode({
      'format': format,
      'startingModel': startingModel.toJson(),
      'people': <String, Object?>{},
      'rules': rules,
    }),
  );
  Matcher refusedNaming(String text) => throwsA(
    isA<FormatException>().having((e) => e.message, 'message', contains(text)),
  );

  group('a follow-redirect row', () {
    final rules = versionOf([
      teamDrive,
      myDrive,
      redirect('team-drive-to-site', 'reads-team-drive', teamSite),
      redirect('my-drive-to-onedrive', 'reads-my-drive', oneDrive),
    ]);
    RedirectRule? fetch(String drive, {TrajectoryAddress? at}) => rules
        .fetchGrantFor(
          graph,
          path('/v1.0/drives/$drive/items/01F:/report.pdf:/content'),
          bot,
          leasedNow: const {},
          pooled: const {},
          at: at,
        )
        ?.redirects;

    test("gives each drive's fetch the one site its own row names", () {
      expect(fetch('b!team'), RedirectsTo.of(teamSite));
      expect(fetch('b!mine'), RedirectsTo.of(oneDrive));
    });

    test('leaves a pattern grant following no redirect without one', () {
      final plain = versionOf([teamDrive]);
      expect(
        plain
            .fetchGrantFor(
              graph,
              path('/v1.0/drives/b!team/items/01F:/a.pdf:/content'),
              bot,
              leasedNow: const {},
              pooled: const {},
              at: null,
            )
            ?.redirects,
        const FollowsNoRedirect(),
      );
    });

    test("adds its redirect only where its own where covers", () {
      final inFinance = versionOf([
        teamDrive,
        redirect(
          'team-drive-to-site',
          'reads-team-drive',
          teamSite,
          where: InMission(finance),
        ),
      ]);
      RedirectRule? at(AddressInExternalSystem mission) => inFinance
          .fetchGrantFor(
            graph,
            path('/v1.0/drives/b!team/items/01F:/a.pdf:/content'),
            bot,
            leasedNow: const {},
            pooled: const {},
            at: (address: mission, containingAddress: null),
          )
          ?.redirects;
      expect(at(finance), RedirectsTo.of(teamSite));
      expect(at(legal), const FollowsNoRedirect());
    });

    test('names the fetch row as what allowed the fetch', () {
      expect(
        rules
            .fetchGrantFor(
              graph,
              path('/v1.0/drives/b!team/items/01F:/a.pdf:/content'),
              bot,
              leasedNow: const {},
              pooled: const {},
              at: null,
            )
            ?.row,
        row('reads-team-drive'),
      );
    });

    test('is not taken away by another row granting the same fetch', () {
      final plainTeam = MayFetch(
        name: row('also-reads-team-drive'),
        where: const Anywhere(),
        grant: driveGrant('b!team'),
      );
      final link = redirect('team-drive-to-site', 'reads-team-drive', teamSite);
      for (final order in [
        [plainTeam, teamDrive, link],
        [teamDrive, plainTeam, link],
      ]) {
        final granted = versionOf(order).fetchGrantFor(
          graph,
          path('/v1.0/drives/b!team/items/01F:/a.pdf:/content'),
          bot,
          leasedNow: const {},
          pooled: const {},
          at: null,
        );
        expect(granted?.redirects, RedirectsTo.of(teamSite));
        expect(granted?.row, row('reads-team-drive'));
      }
    });

    test('reads back as it was written', () {
      final back = readBack(rules.rules);
      expect(back.rules.whereType<MayFollowRedirect>().map((r) => r.to), [
        RedirectsTo.of(teamSite),
        RedirectsTo.of(oneDrive),
      ]);
      expect(jsonEncode(back.toJson()), jsonEncode(rules.rules.toJson()));
      expect(rules.rules.oldestFormatHolding, RulesTableFormat.v3);
      expect(rules.rules.toJsonAs(RulesTableFormat.v2), isNull);
    });

    group('is refused when it', () {
      final prefixGrant = MayFetch(
        name: row('reads-under-prefix'),
        where: const Anywhere(),
        grant: GrantToFetch(
          FromAddressesUnder(
            AddressPrefix.of(graph, PathPrefix.parse('/v1.0/')!),
          ),
          GoesAsSignIn(bot),
        ),
      );
      final bad = <String, List<Rule>>{
        'names no row': [redirect('r', 'missing', teamSite)],
        'names a prefix grant, which has its own redirects': [
          prefixGrant,
          redirect('r', 'reads-under-prefix', teamSite),
        ],
        'names a row of another kind': [
          MayFetchFromAnyAddress(name: row('any'), where: const Anywhere()),
          redirect('r', 'any', teamSite),
        ],
        'extends a row another redirect row already extends': [
          teamDrive,
          redirect('r1', 'reads-team-drive', teamSite),
          redirect('r2', 'reads-team-drive', oneDrive),
        ],
        'names itself': [redirect('r', 'r', teamSite)],
        // RedirectsTo binds only the origin, so a hop back to Graph would
        // reach any path there, unsigned; GrantedRequest.under refuses it.
        "sends the fetch to the grant's own site": [
          teamDrive,
          redirect('r', 'reads-team-drive', graph),
        ],
      };
      for (final MapEntry(key: why, value: rows) in bad.entries) {
        test(why, () {
          expect(tableOf(rows), isNull);
          final json = tableJson('v3', [for (final r in rows) r.toJson()]);
          expect(
            () => RulesTable.fromJson(json),
            refusedNaming('.allows.extends'),
          );
        });
      }

      test('sends a fetch to a site not on https', () {
        final json = tableJson('v3', [
          teamDrive.toJson(),
          {
            'name': 'r',
            'where': 'anywhere',
            'allows': {
              'kind': 'followRedirect',
              'extends': 'reads-team-drive',
              'to': 'http://contoso.sharepoint.com',
            },
          },
        ]);
        expect(
          () => RulesTable.fromJson(json),
          refusedNaming('rulesTable.rules[1].allows.to'),
        );
      });

      test('is written in a format before v3', () {
        final json = tableJson('v2', [
          teamDrive.toJson(),
          redirect('r', 'reads-team-drive', teamSite).toJson(),
        ]);
        expect(
          () => RulesTable.fromJson(json),
          refusedNaming('followRedirect is not in format v2'),
        );
      });
    });
  });

  group('an any-address row', () {
    final rules = versionOf([
      MayFetchFromAnyAddress(
        name: row('fetch-anything'),
        where: InMission(finance),
      ),
      MayMakeWebRequestsToAnyAddress(
        name: row('request-anything'),
        where: InMission(finance),
      ),
    ]);
    final inFinance = (address: finance, containingAddress: null);
    final inLegal = (address: legal, containingAddress: null);
    final anyPath = path('/today');

    test(
      'lets a fetch under no sign-in go anywhere, following no redirect',
      () {
        final granted = rules.fetchGrantFor(
          anySite,
          anyPath,
          null,
          leasedNow: const {},
          pooled: const {},
          at: inFinance,
        );
        expect(granted?.row, row('fetch-anything'));
        expect(granted?.redirects, const FollowsNoRedirect());
        expect(
          rules.couldEverFetch(
            anySite,
            anyPath,
            null,
            pooled: const {},
            at: inFinance,
          ),
          isTrue,
        );
      },
    );

    test('lets a web request under no sign-in go anywhere', () {
      final granted = rules.webRequestsGrantFor(
        anySite,
        anyPath,
        null,
        leasedNow: const {},
        pooled: const {},
        replyEndpoint: null,
        at: inFinance,
      );
      expect(granted?.row, row('request-anything'));
      expect(granted?.redirects, const FollowsNoRedirect());
    });

    test('never lets a request go as a sign-in', () {
      expect(
        rules.fetchGrantFor(
          anySite,
          anyPath,
          bot,
          leasedNow: const {},
          pooled: const {},
          at: inFinance,
        ),
        isNull,
      );
      expect(
        rules.couldEverFetch(
          anySite,
          anyPath,
          bot,
          pooled: const {},
          at: inFinance,
        ),
        isFalse,
      );
      expect(
        rules.webRequestsGrantFor(
          anySite,
          anyPath,
          bot,
          leasedNow: const {},
          pooled: const {},
          replyEndpoint: null,
          at: inFinance,
        ),
        isNull,
      );
    });

    test("covers only where its own where says", () {
      expect(
        rules.fetchGrantFor(
          anySite,
          anyPath,
          null,
          leasedNow: const {},
          pooled: const {},
          at: inLegal,
        ),
        isNull,
      );
      expect(
        rules.webRequestsGrantFor(
          anySite,
          anyPath,
          null,
          leasedNow: const {},
          pooled: const {},
          replyEndpoint: null,
          at: inLegal,
        ),
        isNull,
      );
    });

    test("leaves a named site's grant to answer first, with its redirects", () {
      final prefix = AddressPrefix.of(anySite, PathPrefix.parse('/')!);
      final both = versionOf([
        MayFetchFromAnyAddress(
          name: row('fetch-anything'),
          where: const Anywhere(),
        ),
        MayFetch(
          name: row('reads-news'),
          where: const Anywhere(),
          grant: GrantToFetch(FromAddressesUnder(prefix), const GoesAsNobody()),
        ),
      ]);
      final granted = both.fetchGrantFor(
        anySite,
        anyPath,
        null,
        leasedNow: const {},
        pooled: const {},
        at: null,
      );
      expect(granted?.row, row('reads-news'));
      expect(granted?.redirects, RedirectsStayUnder(prefix));
    });

    test('reads back as written, needs v3, and has no other column', () {
      expect(
        jsonEncode(readBack(rules.rules).toJson()),
        jsonEncode(rules.rules.toJson()),
      );
      expect(rules.rules.oldestFormatHolding, RulesTableFormat.v3);
      for (final kind in [
        'fetchFromAnyAddress',
        'makeWebRequestsToAnyAddress',
      ]) {
        expect(
          () => RulesTable.fromJson(
            tableJson('v3', [
              {
                'name': 'r',
                'where': 'anywhere',
                'allows': {
                  'kind': kind,
                  'goesAs': {'kind': 'signIn', 'signIn': 'graph-reader'},
                },
              },
            ]),
          ),
          refusedNaming('rulesTable.rules[0].allows'),
          reason: kind,
        );
        expect(
          () => RulesTable.fromJson(
            tableJson('v2', [
              {
                'name': 'r',
                'where': 'anywhere',
                'allows': {'kind': kind},
              },
            ]),
          ),
          refusedNaming('is not in format v2'),
          reason: kind,
        );
      }
    });
  });
}
