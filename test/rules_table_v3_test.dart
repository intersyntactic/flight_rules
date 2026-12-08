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
    show
        FollowsNoRedirect,
        KeepsWholeBody,
        RedirectRule,
        RedirectsStayUnder,
        RedirectsTo,
        ResponseBodyRule;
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
    keeps: const KeepsWholeBody(),
  );
  final teamDrive = MayFetch(
    name: row('reads-team-drive'),
    where: const Anywhere(),
    grant: driveGrant('b!team'),
  );

  /// Redirects to [sites], each an https origin.
  RedirectsTo redirectsTo(List<Origin> sites) =>
      RedirectsTo.of([for (final site in sites) HttpsOrigin.of(site)!])!;
  MayFollowRedirect redirect(
    String name,
    List<Origin> sites, {
    Where where = const Anywhere(),
  }) =>
      MayFollowRedirect(name: row(name), where: where, to: redirectsTo(sites));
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
    final drivePath = path(
      '/v1.0/drives/b!team/items/01F:/report.pdf:/content',
    );
    final inFinance = (address: finance, containingAddress: null);
    final inLegal = (address: legal, containingAddress: null);
    ({
      RuleName row,
      EntryId version,
      RedirectRule redirects,
      Set<RuleName> redirectRows,
      ResponseBodyRule keeps,
    })?
    fetch(
      RulesVersion rules, {
      Origin? site,
      WebPath? at,
      SignIn? signIn,
      TrajectoryAddress? where,
    }) => rules.fetchGrantFor(
      site ?? graph,
      at ?? drivePath,
      signIn,
      leasedNow: const {},
      pooled: const {},
      at: where,
    );

    test("sends a pattern grant's fetch on to the site it names", () {
      final granted = fetch(
        versionOf([
          teamDrive,
          redirect('to-team-site', [teamSite]),
        ]),
        signIn: bot,
      );
      expect(granted?.row, row('reads-team-drive'));
      expect(granted?.redirects, redirectsTo([teamSite]));
      expect(granted?.redirectRows, {row('to-team-site')});
    });

    test('is the only way a pattern grant follows a redirect', () {
      final granted = fetch(versionOf([teamDrive]), signIn: bot);
      expect(granted?.redirects, const FollowsNoRedirect());
      expect(granted?.redirectRows, isEmpty);
    });

    test('covers only where its own where says', () {
      final rules = versionOf([
        teamDrive,
        redirect('to-team-site', [teamSite], where: InMission(finance)),
      ]);
      expect(
        fetch(rules, signIn: bot, where: inFinance)?.redirects,
        redirectsTo([teamSite]),
      );
      final inLegalGrant = fetch(rules, signIn: bot, where: inLegal);
      expect(inLegalGrant?.redirects, const FollowsNoRedirect());
      expect(inLegalGrant?.redirectRows, isEmpty);
    });

    test('leaves a prefix grant its own redirects', () {
      final prefix = AddressPrefix.of(graph, PathPrefix.parse('/v1.0/')!);
      final granted = fetch(
        versionOf([
          MayFetch(
            name: row('reads-under-prefix'),
            where: const Anywhere(),
            grant: GrantToFetch(
              FromAddressesUnder(prefix),
              GoesAsSignIn(bot),
              keeps: const KeepsWholeBody(),
            ),
          ),
          redirect('to-team-site', [teamSite]),
        ]),
        signIn: bot,
      );
      expect(granted?.redirects, RedirectsStayUnder(prefix));
      expect(granted?.redirectRows, isEmpty);
    });

    test('sends an any-address fetch on too', () {
      final granted = fetch(
        versionOf([
          MayFetchFromAnyAddress(
            name: row('fetch-anything'),
            where: const Anywhere(),
            keeps: const KeepsWholeBody(),
          ),
          redirect('to-team-site', [teamSite]),
        ]),
        site: anySite,
        at: path('/today'),
      );
      expect(granted?.row, row('fetch-anything'));
      expect(granted?.redirects, redirectsTo([teamSite]));
      expect(granted?.redirectRows, {row('to-team-site')});
    });

    group("never sends a fetch on to the fetch's own site", () {
      final anything = MayFetchFromAnyAddress(
        name: row('fetch-anything'),
        where: const Anywhere(),
        keeps: const KeepsWholeBody(),
      );
      final teamSitePages = MayFetch(
        name: row('reads-team-site'),
        where: const Anywhere(),
        grant: GrantToFetch(
          FromPathsMatching.of(teamSite, [
            PathPattern.parse('/sites/finance/{name}')!,
          ])!,
          GoesAsSignIn(bot),
          keeps: const KeepsWholeBody(),
        ),
      );

      test('so a row listing only that site gives it nothing', () {
        final granted = fetch(
          versionOf([
            teamSitePages,
            redirect('to-team-site', [teamSite]),
          ]),
          site: teamSite,
          at: path('/sites/finance/budget'),
          signIn: bot,
        );
        expect(granted?.row, row('reads-team-site'));
        expect(granted?.redirects, const FollowsNoRedirect());
        expect(granted?.redirectRows, isEmpty);
      });

      test("so a row's other sites still apply", () {
        final granted = fetch(
          versionOf([
            anything,
            redirect('to-sites', [teamSite, oneDrive]),
          ]),
          site: teamSite,
          at: path('/today'),
        );
        expect(granted?.redirects, redirectsTo([oneDrive]));
        expect(granted?.redirectRows, {row('to-sites')});
      });
    });

    test(
      'adds its sites to those of every other row covering the trajectory',
      () {
        final rules = versionOf([
          teamDrive,
          redirect('to-team-site', [teamSite]),
          redirect('to-onedrive', [oneDrive], where: InMission(finance)),
        ]);
        final inFinanceGrant = fetch(rules, signIn: bot, where: inFinance);
        expect(inFinanceGrant?.redirects, redirectsTo([teamSite, oneDrive]));
        expect(inFinanceGrant?.redirectRows, {
          row('to-team-site'),
          row('to-onedrive'),
        });
        final inLegalGrant = fetch(rules, signIn: bot, where: inLegal);
        expect(inLegalGrant?.redirects, redirectsTo([teamSite]));
        expect(inLegalGrant?.redirectRows, {row('to-team-site')});
      },
    );

    test('reads back as it was written', () {
      final rules = versionOf([
        teamDrive,
        redirect('to-sites', [teamSite, oneDrive]),
      ]);
      final back = readBack(rules.rules);
      expect(
        back.rules.whereType<MayFollowRedirect>().single.to.sites,
        redirectsTo([teamSite, oneDrive]).sites,
      );
      expect(jsonEncode(back.toJson()), jsonEncode(rules.rules.toJson()));
      // The table also holds a fetch row, which only v4 holds.
      expect(rules.rules.oldestFormatHolding, RulesTableFormat.v4);
      expect(rules.rules.toJsonAs(RulesTableFormat.v3), isNull);
      final redirectOnly = versionOf([
        redirect('to-sites', [teamSite, oneDrive]),
      ]);
      expect(redirectOnly.rules.oldestFormatHolding, RulesTableFormat.v3);
      expect(redirectOnly.rules.toJsonAs(RulesTableFormat.v2), isNull);
    });

    group('is refused when it', () {
      JsonObject withTo(Object? to, {String format = 'v3'}) =>
          tableJson(format, [
            {
              'name': 'r',
              'where': 'anywhere',
              'allows': {'kind': 'followRedirect', 'to': to},
            },
          ]);

      test('names no site', () {
        expect(
          () => RulesTable.fromJson(withTo(<Object?>[])),
          refusedNaming('rules[0].allows.to'),
        );
      });

      test('names a site twice, in any spelling', () {
        expect(
          () => RulesTable.fromJson(
            withTo([
              'https://contoso.sharepoint.com',
              'https://CONTOSO.sharepoint.com',
            ]),
          ),
          refusedNaming('names a site twice'),
        );
      });

      test('names a site not on https', () {
        expect(
          () => RulesTable.fromJson(
            withTo([
              'https://contoso.sharepoint.com',
              'http://contoso.sharepoint.com',
            ]),
          ),
          refusedNaming('rules[0].allows.to'),
        );
      });

      test('gives one site, not a list', () {
        expect(
          () => RulesTable.fromJson(withTo('https://contoso.sharepoint.com')),
          refusedNaming('rules[0].allows.to'),
        );
      });

      test('is written in a format before v3', () {
        expect(
          () => RulesTable.fromJson(
            withTo(['https://contoso.sharepoint.com'], format: 'v2'),
          ),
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
        keeps: const KeepsWholeBody(),
      ),
      MayMakeWebRequestsToAnyAddress(
        name: row('request-anything'),
        where: InMission(finance),
        keeps: const KeepsWholeBody(),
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
          keeps: const KeepsWholeBody(),
        ),
        MayFetch(
          name: row('reads-news'),
          where: const Anywhere(),
          grant: GrantToFetch(
            FromAddressesUnder(prefix),
            const GoesAsNobody(),
            keeps: const KeepsWholeBody(),
          ),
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

    test('reads back as written, needs v4, and has only kind and keeps', () {
      expect(
        jsonEncode(readBack(rules.rules).toJson()),
        jsonEncode(rules.rules.toJson()),
      );
      expect(rules.rules.oldestFormatHolding, RulesTableFormat.v4);
      const wholeBody = {'rule': 'wholeBody'};
      for (final kind in [
        'fetchFromAnyAddress',
        'makeWebRequestsToAnyAddress',
      ]) {
        expect(
          () => RulesTable.fromJson(
            tableJson('v4', [
              {
                'name': 'r',
                'where': 'anywhere',
                'allows': {
                  'kind': kind,
                  'keeps': wholeBody,
                  'goesAs': {'kind': 'signIn', 'signIn': 'graph-reader'},
                },
              },
            ]),
          ),
          refusedNaming('rulesTable.rules[0].allows: a key it does not know'),
          reason: kind,
        );
        expect(
          () => RulesTable.fromJson(
            tableJson('v4', [
              {
                'name': 'r',
                'where': 'anywhere',
                'allows': {'kind': kind},
              },
            ]),
          ),
          refusedNaming('keeps'),
          reason: '$kind with no keeps',
        );
        for (final older in ['v2', 'v3']) {
          expect(
            () => RulesTable.fromJson(
              tableJson(older, [
                {
                  'name': 'r',
                  'where': 'anywhere',
                  'allows': {'kind': kind, 'keeps': wholeBody},
                },
              ]),
            ),
            refusedNaming('is not in format $older'),
            reason: '$kind in $older',
          );
        }
      }
    });
  });
}
