import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show AddressInExternalSystem;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, PersonAccounts, RuleName;
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show
        FollowsNoRedirect,
        JsonFieldName,
        JsonFieldsToKeep,
        KeepsJsonFields,
        KeepsWholeBody,
        KeptScalar,
        RedirectRule,
        RedirectsStayUnder,
        RedirectsTo,
        ResponseBodyRule;
import 'package:test/test.dart';

import 'granted_now.dart';

const askWhetherToGoOnWords =
    "We've gone {rounds} rounds without a person. Should we keep going?";
final askWhetherToGoOn = AskWhetherToGoOnText.parse(askWhetherToGoOnWords)!;

void main() {
  final graph = Origin.parse('https://graph.microsoft.com')!;
  final teamSite = Origin.parse('https://contoso.sharepoint.com')!;
  final oneDrive = Origin.parse('https://contoso-my.sharepoint.com')!;
  final anySite = Origin.parse('https://news.example')!;
  final bot = Account.parse('graph-reader')!;
  final entry = EntryId.parse('3'.padLeft(64, '0'))!;
  final startingModel = ModelAndAccount(
    account: Account.parse('claude-team')!,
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
    GoesAsAccount(bot),
    keeps: const KeepsWholeBody(),
  );
  final teamDrive = MayFetch(
    name: row('reads-team-drive'),
    where: const Anywhere(),
    grant: driveGrant('b!team'),
    needsFirst: const NeedsNothingFirst(),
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
    askWhetherToGoOn: askWhetherToGoOn,
    startingModel: startingModel,
    people: PersonAccounts.of({}),
    rules: rules,
  );
  RulesVersion versionOf(Iterable<Rule> rules) =>
      RulesVersion(entry, tableOf(rules)!);
  RulesTable readBack(RulesTable table) =>
      RulesTable.fromJson(JsonObject.decode(jsonEncode(table.toJson())));
  JsonObject tableJson(List<Object?> rules) => JsonObject.decode(
    jsonEncode({
      'format': 'v6',
      'askWhetherToGoOn': askWhetherToGoOnWords,
      'startingModel': startingModel.toJson(),
      'people': <String, Object?>{},
      'postShapes': <String, Object?>{},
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
    final inFinance = (
      address: finance,
      containingAddress: null,
      postEndpoint: null,
    );
    final inLegal = (
      address: legal,
      containingAddress: null,
      postEndpoint: null,
    );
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
      GoesAs goesAs = const GoesAsNobody(),
      TrajectoryAddress? where,
    }) => rules
        .fetchGrantFor(
          site ?? graph,
          at ?? drivePath,
          goesAs,
          pooled: const {},
          at: where,
        )
        .now;

    test("sends a pattern grant's fetch on to the site it names", () {
      final granted = fetch(
        versionOf([
          teamDrive,
          redirect('to-team-site', [teamSite]),
        ]),
        goesAs: GoesAsAccount(bot),
      );
      expect(granted?.row, row('reads-team-drive'));
      expect(granted?.redirects, redirectsTo([teamSite]));
      expect(granted?.redirectRows, {row('to-team-site')});
    });

    test('is the only way a pattern grant follows a redirect', () {
      final granted = fetch(versionOf([teamDrive]), goesAs: GoesAsAccount(bot));
      expect(granted?.redirects, const FollowsNoRedirect());
      expect(granted?.redirectRows, isEmpty);
    });

    test('covers only where its own where says', () {
      final rules = versionOf([
        teamDrive,
        redirect('to-team-site', [teamSite], where: InMission(finance)),
      ]);
      expect(
        fetch(rules, goesAs: GoesAsAccount(bot), where: inFinance)?.redirects,
        redirectsTo([teamSite]),
      );
      final inLegalGrant = fetch(
        rules,
        goesAs: GoesAsAccount(bot),
        where: inLegal,
      );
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
              GoesAsAccount(bot),
              keeps: const KeepsWholeBody(),
            ),
            needsFirst: const NeedsNothingFirst(),
          ),
          redirect('to-team-site', [teamSite]),
        ]),
        goesAs: GoesAsAccount(bot),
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
            needsFirst: const NeedsNothingFirst(),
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
        needsFirst: const NeedsNothingFirst(),
      );
      final teamSitePages = MayFetch(
        name: row('reads-team-site'),
        where: const Anywhere(),
        grant: GrantToFetch(
          FromPathsMatching.of(teamSite, [
            PathPattern.parse('/sites/finance/{name}')!,
          ])!,
          GoesAsAccount(bot),
          keeps: const KeepsWholeBody(),
        ),
        needsFirst: const NeedsNothingFirst(),
      );

      test('so a row listing only that site gives it nothing', () {
        final granted = fetch(
          versionOf([
            teamSitePages,
            redirect('to-team-site', [teamSite]),
          ]),
          site: teamSite,
          at: path('/sites/finance/budget'),
          goesAs: GoesAsAccount(bot),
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
        final inFinanceGrant = fetch(
          rules,
          goesAs: GoesAsAccount(bot),
          where: inFinance,
        );
        expect(inFinanceGrant?.redirects, redirectsTo([teamSite, oneDrive]));
        expect(inFinanceGrant?.redirectRows, {
          row('to-team-site'),
          row('to-onedrive'),
        });
        final inLegalGrant = fetch(
          rules,
          goesAs: GoesAsAccount(bot),
          where: inLegal,
        );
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
    });

    group('is refused when it', () {
      JsonObject withTo(Object? to) => tableJson([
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
    });
  });

  group('an any-address row', () {
    final namesOnly = KeepsJsonFields(
      JsonFieldsToKeep.of({JsonFieldName.parse('name')!: const KeptScalar()})!,
    );
    final rules = versionOf([
      MayFetchFromAnyAddress(
        name: row('fetch-anything'),
        where: InMission(finance),
        keeps: namesOnly,
        needsFirst: const NeedsNothingFirst(),
      ),
      MayMakeWebRequestsToAnyAddress(
        name: row('request-anything'),
        where: InMission(finance),
        keeps: namesOnly,
        needsFirst: const NeedsNothingFirst(),
      ),
    ]);
    final inFinance = (
      address: finance,
      containingAddress: null,
      postEndpoint: null,
    );
    final inLegal = (
      address: legal,
      containingAddress: null,
      postEndpoint: null,
    );
    final anyPath = path('/today');

    test(
      'lets a fetch under no account go anywhere, following no redirect',
      () {
        final granted = rules
            .fetchGrantFor(
              anySite,
              anyPath,
              const GoesAsNobody(),
              pooled: const {},
              at: inFinance,
            )
            .now;
        expect(granted?.row, row('fetch-anything'));
        expect(granted?.redirects, const FollowsNoRedirect());
        expect(granted?.keeps, namesOnly);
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

    test('lets a web request under no account go anywhere', () {
      final granted = rules
          .webRequestsGrantFor(
            anySite,
            anyPath,
            const GoesAsNobody(),
            pooled: const {},
            at: inFinance,
          )
          .now;
      expect(granted?.row, row('request-anything'));
      expect(granted?.redirects, const FollowsNoRedirect());
      expect(granted?.keeps, namesOnly);
    });

    test('never lets a request go as an account', () {
      expect(
        rules
            .fetchGrantFor(
              anySite,
              anyPath,
              GoesAsAccount(bot),
              pooled: const {},
              at: inFinance,
            )
            .now,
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
        rules
            .webRequestsGrantFor(
              anySite,
              anyPath,
              GoesAsAccount(bot),
              pooled: const {},
              at: inFinance,
            )
            .now,
        isNull,
      );
    });

    test("covers only where its own where says", () {
      expect(
        rules
            .fetchGrantFor(
              anySite,
              anyPath,
              const GoesAsNobody(),
              pooled: const {},
              at: inLegal,
            )
            .now,
        isNull,
      );
      expect(
        rules
            .webRequestsGrantFor(
              anySite,
              anyPath,
              const GoesAsNobody(),
              pooled: const {},
              at: inLegal,
            )
            .now,
        isNull,
      );
    });

    group('beside a row of its own kind under no account', () {
      final prefix = AddressPrefix.of(anySite, PathPrefix.parse('/news/')!);
      final pairs = {
        'fetch': [
          MayFetchFromAnyAddress(
            name: row('fetch-anything'),
            where: const Anywhere(),
            keeps: const KeepsWholeBody(),
            needsFirst: const NeedsNothingFirst(),
          ),
          MayFetch(
            name: row('reads-news'),
            where: InMission(finance),
            grant: GrantToFetch(
              FromAddressesUnder(prefix),
              const GoesAsNobody(),
              keeps: namesOnly,
            ),
            needsFirst: const NeedsNothingFirst(),
          ),
        ],
        'web request': [
          MayMakeWebRequestsToAnyAddress(
            name: row('request-anything'),
            where: const Anywhere(),
            keeps: const KeepsWholeBody(),
            needsFirst: const NeedsNothingFirst(),
          ),
          MayMakeWebRequests(
            name: row('posts-news'),
            where: InMission(finance),
            grant: GrantToMakeWebRequests(
              ToAddressesUnder(prefix),
              const GoesAsNobody(),
              keeps: namesOnly,
            ),
            needsFirst: const NeedsNothingFirst(),
          ),
        ],
      };

      for (final MapEntry(key: kind, value: both) in pairs.entries) {
        test('is refused for a $kind, whichever row comes first', () {
          expect(tableOf(both), isNull);
          expect(tableOf(both.reversed), isNull);
          final json = tableJson([for (final rule in both) rule.toJson()]);
          expect(() => RulesTable.fromJson(json), refusedNaming('rules[1]'));
          expect(
            () => RulesTable.fromJson(json),
            refusedNaming(both.first.name.value),
          );
        });
      }

      test('is not refused when the other row goes as someone', () {
        expect(
          tableOf([
            pairs['fetch']!.first,
            MayFetch(
              name: row('reads-news-as-bot'),
              where: const Anywhere(),
              grant: GrantToFetch(
                FromAddressesUnder(prefix),
                GoesAsAccount(bot),
                keeps: namesOnly,
              ),
              needsFirst: const NeedsNothingFirst(),
            ),
          ]),
          isNotNull,
        );
      });

      test('is not refused when the rows cover no trajectory in common', () {
        expect(
          tableOf([
            MayFetchFromAnyAddress(
              name: row('fetch-anything'),
              where: InMission(legal),
              keeps: const KeepsWholeBody(),
              needsFirst: const NeedsNothingFirst(),
            ),
            pairs['fetch']![1],
          ]),
          isNotNull,
        );
      });
    });

    test('reads back as written, and has only kind and keeps', () {
      expect(
        jsonEncode(readBack(rules.rules).toJson()),
        jsonEncode(rules.rules.toJson()),
      );
      const wholeBody = {'rule': 'wholeBody'};
      for (final kind in [
        'fetchFromAnyAddress',
        'makeWebRequestsToAnyAddress',
      ]) {
        expect(
          () => RulesTable.fromJson(
            tableJson([
              {
                'name': 'r',
                'where': 'anywhere',
                'allows': {
                  'kind': kind,
                  'keeps': wholeBody,
                  'goesAs': {'kind': 'account', 'account': 'graph-reader'},
                },
                'needsFirst': 'nothing',
              },
            ]),
          ),
          refusedNaming('rulesTable.rules[0].allows: a key it does not know'),
          reason: kind,
        );
        expect(
          () => RulesTable.fromJson(
            tableJson([
              {
                'name': 'r',
                'where': 'anywhere',
                'allows': {'kind': kind},
                'needsFirst': 'nothing',
              },
            ]),
          ),
          refusedNaming('keeps'),
          reason: '$kind with no keeps',
        );
      }
    });
  });
}
