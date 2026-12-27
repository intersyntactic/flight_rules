import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, PersonAccounts, RuleName;
import 'package:is_account_vocabulary/bot_pool.dart';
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
        ResponseBodyRule;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:test/test.dart';

import 'granted_now.dart';

const askWhetherToGoOnWords =
    "We've gone {rounds} rounds without a person. Should we keep going?";
final askWhetherToGoOn = AskWhetherToGoOnText.parse(askWhetherToGoOnWords)!;

void main() {
  final graph = Origin.parse('https://graph.microsoft.com')!;
  final docs = Origin.parse('https://docs.example.com')!;
  final teams = Origin.parse('https://smba.trafficmanager.net')!;
  final bot = Account.parse('teams-bot')!;
  final startingModel = ModelAndAccount(
    account: Account.parse('claude-team')!,
    model: ModelName.parse('claude-opus-5-5')!,
  );
  final entry = EntryId.parse('1'.padLeft(64, '0'))!;

  /// A rules version whose rows grant [fetches] and [webRequests] anywhere,
  /// in that order.
  RulesVersion version({
    Iterable<GrantToFetch> fetches = const [],
    Iterable<GrantToMakeWebRequests> webRequests = const [],
  }) => RulesVersion(
    entry,
    RulesTable.of(
      askWhetherToGoOn: askWhetherToGoOn,
      startingModel: startingModel,
      people: PersonAccounts.of({}),
      rules: [
        for (final (i, grant) in fetches.indexed)
          MayFetch(
            name: RuleName.parse('fetch-$i')!,
            where: const Anywhere(),
            grant: grant,
            needsFirst: const NeedsNothingFirst(),
          ),
        for (final (i, grant) in webRequests.indexed)
          MayMakeWebRequests(
            name: RuleName.parse('request-$i')!,
            where: const Anywhere(),
            grant: grant,
            needsFirst: const NeedsNothingFirst(),
          ),
      ],
    )!,
  );

  /// The grant of the fetch row [granted] names in [rules], or null when
  /// nothing was granted. Fails the test when [granted] names a row that is
  /// not a fetch row in [rules], so a broken grant never reads as a refusal.
  GrantToFetch? fetchGrantOf(
    RulesVersion rules,
    ({
      RuleName row,
      EntryId version,
      RedirectRule redirects,
      Set<RuleName> redirectRows,
      ResponseBodyRule keeps,
    })?
    granted,
  ) => switch (granted) {
    null => null,
    (:final row, version: _, redirects: _, redirectRows: _, keeps: _) =>
      switch (rules.rules.rowNamed(row)) {
        MayFetch(:final grant) => grant,
        final other => fail(
          'granted by $row, which is $other, not a fetch row',
        ),
      },
  };

  /// The grant of the web-request row [granted] names in [rules], or null
  /// when nothing was granted. Fails the test when [granted] names a row
  /// that is not a web-request row in [rules].
  GrantToMakeWebRequests? webRequestGrantOf(
    RulesVersion rules,
    ({
      RuleName row,
      EntryId version,
      RedirectRule redirects,
      ResponseBodyRule keeps,
    })?
    granted,
  ) => switch (granted) {
    null => null,
    (:final row, version: _, redirects: _, keeps: _) => switch (rules.rules
        .rowNamed(row)) {
      MayMakeWebRequests(:final grant) => grant,
      final other => fail(
        'granted by $row, which is $other, not a web-request row',
      ),
    },
  };

  /// [version] read back from its JSON.
  RulesTable readBack(RulesVersion version) => RulesTable.fromJson(
    JsonObject.decode(jsonEncode(version.rules.toJson())),
  );

  List<GrantToFetch> fetchGrantsIn(RulesTable table) => [
    for (final rule in table.rules)
      if (rule case MayFetch(:final grant)) grant,
  ];
  List<GrantToMakeWebRequests> requestGrantsIn(RulesTable table) => [
    for (final rule in table.rules)
      if (rule case MayMakeWebRequests(:final grant)) grant,
  ];
  WebPath path(String raw) => WebPath.parse(raw)!;
  AddressPrefix under(Origin origin, String prefix) =>
      AddressPrefix.of(origin, PathPrefix.parse(prefix)!);

  final driveAbc = under(graph, '/v1.0/drives/abc/');
  final fetchDrive = GrantToFetch(
    FromAddressesUnder(driveAbc),
    GoesAsAccount(bot),
    keeps: const KeepsWholeBody(),
  );
  final fetchDocs = GrantToFetch(
    FromAddressesUnder(under(docs, '/')),
    const GoesAsNobody(),
    keeps: const KeepsWholeBody(),
  );
  // What of a listing reaches the model: each item's name, size, time and
  // folder, never the pre-signed download link Graph adds when $select is
  // left off.
  JsonFieldName name(String n) => JsonFieldName.parse(n)!;
  final listingFields = KeepsJsonFields(
    JsonFieldsToKeep.of({
      name('value'): JsonFieldsToKeep.of({
        name('name'): const KeptScalar(),
        name('size'): const KeptScalar(),
        name('lastModifiedDateTime'): const KeptScalar(),
        name('folder'): JsonFieldsToKeep.of({
          name('childCount'): const KeptScalar(),
        })!,
      })!,
    })!,
  );
  // One folder of a Graph drive, as documents_module reads it: the folder's
  // listing, and a file in it by name.
  final listingGrant = GrantToFetch(
    FromPathsMatching.of(graph, [
      PathPattern.parse(
        '/v1.0/drives/b!d_1/items/01F/children',
        queryOptions: {
          QueryOptionName.parse(r'$select')!: QueryOptionRule.of(
            QueryOptionPresence.mustCarry,
            ['name', 'size', 'lastModifiedDateTime', 'folder'],
          )!,
        },
      )!,
    ])!,
    GoesAsAccount(bot),
    keeps: listingFields,
  );
  final fileGrant = GrantToFetch(
    FromPathsMatching.of(graph, [
      PathPattern.parse('/v1.0/drives/b!d_1/items/01F:/{name}:/content')!,
    ])!,
    GoesAsAccount(bot),
    keeps: const KeepsWholeBody(),
  );
  final requestsToTeams = GrantToMakeWebRequests(
    ToAddressesUnder(under(teams, '/v3/conversations/')),
    GoesAsAccount(bot),
    keeps: const KeepsWholeBody(),
  );
  final rules = version(
    fetches: [fetchDrive, fetchDocs, listingGrant, fileGrant],
    webRequests: [requestsToTeams],
  );

  GrantToFetch? fetch(Origin site, String raw, GoesAs goesAs) => fetchGrantOf(
    rules,
    rules
        .fetchGrantFor(site, path(raw), goesAs, pooled: const {}, at: null)
        .now,
  );

  test('a grant naming the wrong kind of row fails the test, not refuses', () {
    final fetchRow = RuleName.parse('fetch-0')!;
    final requestRow = RuleName.parse('request-0')!;
    expect(
      () => fetchGrantOf(rules, (
        row: requestRow,
        version: entry,
        redirects: const FollowsNoRedirect(),
        redirectRows: const {},
        keeps: const KeepsWholeBody(),
      )),
      throwsA(isA<TestFailure>()),
    );
    expect(
      () => webRequestGrantOf(rules, (
        row: fetchRow,
        version: entry,
        redirects: const FollowsNoRedirect(),
        keeps: const KeepsWholeBody(),
      )),
      throwsA(isA<TestFailure>()),
    );
    expect(fetchGrantOf(rules, null), isNull);
    expect(webRequestGrantOf(rules, null), isNull);
  });

  test('the grant rows read back as they were written', () {
    final back = readBack(rules);
    expect(fetchGrantsIn(back), [
      fetchDrive,
      fetchDocs,
      listingGrant,
      fileGrant,
    ]);
    expect(requestGrantsIn(back), [requestsToTeams]);
    expect(
      [for (final rule in back.rules) rule.name.value],
      ['fetch-0', 'fetch-1', 'fetch-2', 'fetch-3', 'request-0'],
    );
  });

  test('a fetch says the row that granted it, and the version', () {
    final granted = rules
        .fetchGrantFor(
          docs,
          path('/guide'),
          const GoesAsNobody(),
          pooled: const {},
          at: null,
        )
        .now;
    expect(granted?.row, RuleName.parse('fetch-1'));
    expect(granted?.version, entry);
  });

  test('an address is granted with its account, never alone', () {
    expect(
      fetch(graph, '/v1.0/drives/abc/items', GoesAsAccount(bot)),
      fetchDrive,
    );
    expect(fetch(docs, '/guide', const GoesAsNobody()), fetchDocs);
    // No account is not any account, and an account is not no account.
    expect(fetch(docs, '/guide', GoesAsAccount(bot)), isNull);
    expect(
      fetch(graph, '/v1.0/drives/abc/items', const GoesAsNobody()),
      isNull,
    );
    expect(
      fetch(
        graph,
        '/v1.0/drives/abc/items',
        GoesAsAccount(Account.parse('other-bot')!),
      ),
      isNull,
    );
    expect(
      fetch(Origin.parse('https://evil.example')!, '/', const GoesAsNobody()),
      isNull,
    );
  });

  group('a fetch grant reaches only under its path prefix', () {
    test('everything below the prefix', () {
      expect(fetch(graph, '/v1.0/drives/abc/', GoesAsAccount(bot)), fetchDrive);
      expect(
        fetch(
          graph,
          '/v1.0/drives/abc/root:/plan.docx:/content',
          GoesAsAccount(bot),
        ),
        fetchDrive,
      );
      expect(
        fetch(
          graph,
          r'/v1.0/drives/abc/children?$select=name',
          GoesAsAccount(bot),
        ),
        fetchDrive,
      );
    });

    test('never the node itself, a sibling, or another drive', () {
      expect(fetch(graph, '/v1.0/drives/abc', GoesAsAccount(bot)), isNull);
      expect(
        fetch(graph, '/v1.0/drives/abcdef/items', GoesAsAccount(bot)),
        isNull,
      );
      expect(
        fetch(graph, '/v1.0/drives/xyz/items', GoesAsAccount(bot)),
        isNull,
      );
      expect(fetch(graph, '/v1.0/me/drive/items', GoesAsAccount(bot)), isNull);
    });

    test('a / prefix reaches the whole site', () {
      expect(fetch(docs, '/', const GoesAsNobody()), fetchDocs);
      expect(fetch(docs, '/a/b/c', const GoesAsNobody()), fetchDocs);
    });
  });

  test('a fetch grant never lets a web request through, nor the reverse', () {
    final fetchOnly = version(
      fetches: [
        GrantToFetch(
          FromAddressesUnder(under(teams, '/')),
          GoesAsAccount(bot),
          keeps: const KeepsWholeBody(),
        ),
      ],
    );
    expect(
      fetchOnly
          .webRequestsGrantFor(
            teams,
            path('/v3/conversations/x/activities'),
            GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now,
      isNull,
    );
    final requestsOnly = version(
      webRequests: [
        GrantToMakeWebRequests(
          ToAddressesUnder(under(teams, '/')),
          GoesAsAccount(bot),
          keeps: const KeepsWholeBody(),
        ),
      ],
    );
    expect(
      requestsOnly
          .fetchGrantFor(
            teams,
            path('/v3/conversations/x/activities'),
            GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now,
      isNull,
    );
  });

  test('each grant carries its own limit on redirects, whole', () {
    expect(
      rules
          .fetchGrantFor(
            graph,
            path('/v1.0/drives/abc/items'),
            GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now
          ?.redirects,
      RedirectsStayUnder(driveAbc),
    );
    final fixed = under(teams, '/v3/conversations/x/');
    final toFixed = version(
      webRequests: [
        GrantToMakeWebRequests(
          ToAddressesUnder(fixed),
          GoesAsAccount(bot),
          keeps: const KeepsWholeBody(),
        ),
      ],
    );
    expect(
      toFixed
          .webRequestsGrantFor(
            teams,
            path('/v3/conversations/x/activities'),
            GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now
          ?.redirects,
      RedirectsStayUnder(fixed),
    );
    // A deeper path is under the same limit, never one cut from the path.
    expect(
      toFixed
          .webRequestsGrantFor(
            teams,
            path('/v3/conversations/x/activities/7/replies'),
            GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now
          ?.redirects,
      RedirectsStayUnder(fixed),
    );
  });

  group('a grant to the bot leased from a pool', () {
    final agents = BotPool.parse('teams-agents')!;
    final github = BotPool.parse('github-agents')!;
    final researcher1 = Account.parse('researcher1')!;
    final reviewer2 = Account.parse('reviewer2')!;
    final pool = {researcher1, reviewer2};
    final everywhere = under(teams, '/');
    final leasedGrant = GrantToMakeWebRequests(
      ToAddressesUnder(everywhere),
      GoesAsBotLeasedFrom(agents),
      keeps: const KeepsWholeBody(),
    );
    RulesVersion allowing(List<GrantToMakeWebRequests> grants) =>
        version(webRequests: grants);
    final leasing = allowing([leasedGrant]);
    GrantToMakeWebRequests? post(
      RulesVersion rules,
      Origin site,
      GoesAs goesAs, {
      Set<Account> pooled = const {},
    }) => webRequestGrantOf(
      rules,
      rules
          .webRequestsGrantFor(
            site,
            path('/v3/conversations/x/activities'),
            goesAs,
            pooled: pooled,
            at: null,
          )
          .now,
    );

    test("matches a request going as that pool's leased bot, and only it", () {
      expect(
        post(leasing, teams, GoesAsBotLeasedFrom(agents), pooled: pool),
        leasedGrant,
      );
      expect(
        post(leasing, teams, GoesAsBotLeasedFrom(github), pooled: pool),
        isNull,
      );
      expect(
        post(leasing, docs, GoesAsBotLeasedFrom(agents), pooled: pool),
        isNull,
      );
    });

    test('never matches a request going as a bot by name', () {
      expect(post(leasing, teams, GoesAsAccount(researcher1)), isNull);
    });

    test('never matches a request going as nobody', () {
      expect(post(leasing, teams, const GoesAsNobody()), isNull);
    });

    test('a pooled bot is never granted by name', () {
      final byNameGrant = GrantToMakeWebRequests(
        ToAddressesUnder(everywhere),
        GoesAsAccount(researcher1),
        keeps: const KeepsWholeBody(),
      );
      final byName = allowing([byNameGrant]);
      // researcher1 may be leased to another trajectory: the grant by name
      // must not let this one post as it.
      expect(
        post(byName, teams, GoesAsAccount(researcher1), pooled: pool),
        isNull,
      );
      // Out of every pool, the same grant holds.
      expect(post(byName, teams, GoesAsAccount(researcher1)), byNameGrant);
    });

    test('a grant by name and a grant by lease each answer only their own '
        'requests', () {
      final byNameGrant = GrantToMakeWebRequests(
        ToAddressesUnder(everywhere),
        GoesAsAccount(researcher1),
        keeps: const KeepsWholeBody(),
      );
      final both = allowing([leasedGrant, byNameGrant]);
      expect(post(both, teams, GoesAsBotLeasedFrom(agents)), leasedGrant);
      expect(post(both, teams, GoesAsAccount(researcher1)), byNameGrant);
    });

    test('reads back as it was written', () {
      expect(requestGrantsIn(readBack(leasing)), [leasedGrant]);
    });
  });

  group("a Graph folder's patterns", () {
    const folderAt = '/v1.0/drives/b!d_1/items/01F';
    RedirectRule? redirects(Origin site, String raw, [GoesAs? goesAs]) {
      final granted = rules
          .fetchGrantFor(
            site,
            path(raw),
            goesAs ?? GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now;
      if (granted == null) return null;
      expect(fetchGrantOf(rules, granted), anyOf(listingGrant, fileGrant));
      return granted.redirects;
    }

    test('keeps only the listing fields of a listing, and all of a file', () {
      ResponseBodyRule? keeps(String raw) => rules
          .fetchGrantFor(
            graph,
            path(raw),
            GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now
          ?.keeps;
      expect(keeps('$folderAt/children?\$select=name,size'), listingFields);
      expect(keeps('$folderAt:/a.docx:/content'), const KeepsWholeBody());
    });

    test(
      "reads the folder's listing only with a \$select of chosen fields",
      () {
        expect(
          redirects(
            graph,
            '$folderAt/children?\$select=name,size,lastModifiedDateTime,folder',
          ),
          const FollowsNoRedirect(),
        );
        expect(
          redirects(graph, '$folderAt/children?%24select=name'),
          const FollowsNoRedirect(),
        );
        // Each of these lists files with a downloadUrl, which downloads the
        // file signed in as nobody: measured against Graph, or a field the
        // rules didn't choose to show.
        for (final listing in [
          '$folderAt/children',
          '$folderAt/children?\$select=*',
          '$folderAt/children?\$select=name,content.downloadUrl',
          '$folderAt/children?\$select=name,downloadUrl',
          '$folderAt/children?\$select=name,%40microsoft.graph.downloadUrl',
        ]) {
          expect(redirects(graph, listing), isNull, reason: listing);
        }
      },
    );

    test('reads a file in the folder by name, following no redirect', () {
      const name = 'Incident%20report%202.docx';
      expect(
        redirects(graph, '$folderAt:/$name:/content'),
        const FollowsNoRedirect(),
      );
      // A `#` or `?` in a name would begin a fragment or query for a server
      // that decodes before reading the path, so neither names a file.
      for (final named in ['Incident%20report%20%232.docx', 'a%3Fb.docx']) {
        expect(redirects(graph, '$folderAt:/$named:/content'), isNull);
      }
      // `%3A` is `:`, as Graph and PathPrefix both read it.
      expect(
        redirects(graph, '/v1.0/drives/b!d_1/items/01F%3A/a.docx%3A/content'),
        isNotNull,
      );
    });

    test('refuses every other route to a file', () {
      for (final raw in [
        // A file by its own id, which names no folder.
        '/v1.0/drives/b!d_1/items/01FILE',
        '/v1.0/drives/b!d_1/items/01FILE/content',
        // By path from the root, or the same drive named another way.
        '/v1.0/drives/b!d_1/root:/a.docx:/content',
        '/v1.0/me/drive/items/01F/children',
        '/v1.0/sites/s1/drive/items/01F/children',
        '/beta/drives/b!d_1/items/01F/children',
        // Another folder, another drive.
        '/v1.0/drives/b!d_1/items/01G/children',
        '/v1.0/drives/b!d_2/items/01F/children',
        '/v1.0/drives/b!d_2/items/01F:/a.docx:/content',
        // The folder itself, or more than its listing.
        folderAt,
        '$folderAt/children/01X',
        '$folderAt/children?\$expand=children',
        '$folderAt/children?\$select=name&\$expand=children',
        '$folderAt/children?\$select=name,folder(\$expand)',
        '$folderAt/children?\$filter=size%20gt%200',
        // A file's metadata, or its content with a query.
        '$folderAt:/a.docx:',
        '$folderAt:/a.docx:/content?format=pdf',
        // Names that could reach past the folder, which no OneDrive name
        // has.
        '$folderAt:/a%2Fb.docx:/content',
        '$folderAt:/sub/a.docx:/content',
        '$folderAt:/a%5Cb.docx:/content',
        '$folderAt:/a%3Ab.docx:/content',
        '$folderAt:/.:/content',
        '$folderAt:/:/content',
        '$folderAt:/a.docx/content',
      ]) {
        expect(redirects(graph, raw), isNull, reason: raw);
      }
      // These never become a path for a grant to see.
      for (final raw in [
        '$folderAt:/..:/content',
        '$folderAt:/...:/content',
        '$folderAt:/a%2fb.docx:/content',
      ]) {
        expect(WebPath.parse(raw), isNull, reason: raw);
      }
    });

    test('reads only on Graph, and only as its account', () {
      expect(redirects(docs, '$folderAt/children'), isNull);
      expect(
        rules
            .fetchGrantFor(
              graph,
              path('$folderAt/children'),
              const GoesAsNobody(),
              pooled: const {},
              at: null,
            )
            .now,
        isNull,
      );
      expect(
        redirects(
          graph,
          '$folderAt/children',
          GoesAsAccount(Account.parse('other-bot')!),
        ),
        isNull,
      );
    });
  });

  group('a path pattern', () {
    test('spells its segments exactly, with no wildcard or any depth', () {
      for (final raw in [
        '/a/{name}',
        '/a/{name}:',
        '/a/{name}%3A/b',
        '/v1.0/drives/b!d/items/01F:/{name}:/content',
      ]) {
        expect(PathPattern.parse(raw)?.path, raw);
      }
      for (final raw in [
        '',
        'a/b',
        // One segment would grant its reads under the whole site.
        '/a',
        '/{name}/a',
        '/a/',
        '/a//b',
        '/a/.',
        '/a/..',
        '/a/b?x=1',
        '/a/x{name}',
        '/a/{nam}',
        '/a/{name}{name}',
        '/a/*',
        '/a/b%2Fc',
        '/a/b%2fc',
      ]) {
        expect(PathPattern.parse(raw), isNull, reason: raw);
      }
    });

    test('compares literals decoded, and options as a set', () {
      expect(PathPattern.parse('/a/b:'), PathPattern.parse('/a/b%3A'));
      expect(PathPattern.parse('/a/b'), isNot(PathPattern.parse('/a/{name}')));
      final select = QueryOptionName.parse(r'$select')!;
      PathPattern selecting(QueryOptionPresence presence, List<String> words) =>
          PathPattern.parse(
            '/a/b',
            queryOptions: {select: QueryOptionRule.of(presence, words)!},
          )!;
      final may = QueryOptionPresence.mayCarry;
      expect(selecting(may, ['a']), isNot(PathPattern.parse('/a/b')));
      expect(selecting(may, ['a', 'b']), selecting(may, ['b', 'a']));
      expect(selecting(may, ['a']), isNot(selecting(may, ['a', 'b'])));
      expect(selecting(may, ['a']), isNot(selecting(may, ['b'])));
      expect(
        selecting(may, ['a']),
        isNot(selecting(QueryOptionPresence.mustCarry, ['a'])),
      );
    });

    test('a query option carries chosen words, once each', () {
      final pattern = PathPattern.parse(
        '/a/b',
        queryOptions: {
          QueryOptionName.parse(r'$select')!: QueryOptionRule.of(
            QueryOptionPresence.mayCarry,
            ['name', 'size'],
          )!,
          QueryOptionName.parse('fields')!: QueryOptionRule.of(
            QueryOptionPresence.mayCarry,
            ['x', 'y'],
          )!,
        },
      )!;
      bool matches(String raw) => pattern.matches(path(raw));
      expect(matches('/a/b'), isTrue);
      expect(matches(r'/a/b?$select=name&fields=x,y'), isTrue);
      expect(matches(r'/a/b?$select=size,name'), isTrue);
      for (final raw in [
        '/a/b?',
        r'/a/b?$select',
        r'/a/b?$select=',
        r'/a/b?$select=name&$select=size',
        r'/a/b?$select=name,',
        r'/a/b?$select=name%20size',
        r'/a/b?$select=name,other',
        r'/a/b?$select=Name',
        '/a/b?other=a',
      ]) {
        expect(matches(raw), isFalse, reason: raw);
      }
      for (final raw in [
        '',
        'select\$',
        r'$$a',
        'a-b',
        r'$',
        '@',
        '@@a',
        '@a.',
        '.a',
        'a..b',
        r'$a.b',
        r'@$a',
        'a.b@',
      ]) {
        expect(QueryOptionName.parse(raw), isNull, reason: raw);
      }
      for (final raw in ['@microsoft.graph.conflictBehavior', 'a.b', '@a']) {
        expect(QueryOptionName.parse(raw)?.value, raw, reason: raw);
      }
    });

    test('a create-only PUT can be made to carry conflictBehavior=fail', () {
      final pattern = PathPattern.parse(
        '/drives/b!D/items/01F:/{name}.docx:/content',
        queryOptions: {
          QueryOptionName.parse('@microsoft.graph.conflictBehavior')!:
              QueryOptionRule.of(QueryOptionPresence.mustCarry, ['fail'])!,
        },
      )!;
      // WebPath takes `@` in a query only escaped, and a pattern compares
      // option names decoded.
      bool matches(String raw) => pattern.matches(path(raw));
      const at = '/drives/b!D/items/01F:';
      expect(
        matches('$at/a.docx:/content?%40microsoft.graph.conflictBehavior=fail'),
        isTrue,
      );
      // A letter has one spelling: WebPath refuses an escaped unreserved
      // character, so no second spelling of the name or value is a path.
      // `%40` itself has no letter to spell in another case.
      for (final query in [
        '%40%6Dicrosoft.graph.conflictBehavior=fail',
        '%40microsoft%2Egraph.conflictBehavior=fail',
        '%40microsoft.graph.conflictBehavior=f%61il',
        '%40microsoft.graph.conflictBehavior=%46ail',
        // Nor an escape in lower case: each byte has one spelling.
        '%40microsoft.graph.conflictBehavior=fail%2creplace',
      ]) {
        expect(WebPath.parse('$at/a.docx:/content?$query'), isNull);
      }
      // What other spellings remain are decoded before comparing, so they
      // name the same option and value or are refused.
      for (final raw in [
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=fail%2Creplace',
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=fail+',
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=fail%20',
      ]) {
        expect(matches(raw), isFalse, reason: raw);
      }
      for (final raw in [
        // Graph's PUT replaces an existing file when the option is absent.
        '$at/a.docx:/content',
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=replace',
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=rename',
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=fail,replace',
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=Fail',
        '$at/a.docx:/content?%40Microsoft.Graph.ConflictBehavior=fail',
        '$at/a.docx:/content'
            '?%40microsoft.graph.conflictBehavior=fail'
            '&%40microsoft.graph.conflictBehavior=replace',
        '$at/a.docx:/content?%40microsoft.graph.conflictBehavior=fail&x=y',
        // Names that could reach past the folder, or carry a control
        // character once decoded.
        '$at/a%2Fb.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%5Cb.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%00.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%0Ab.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%7F.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%C2%85.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        // A query or fragment begun inside the name, which a server that
        // decodes before reading the path would leave conflictBehavior out
        // of.
        '$at/a%3Fb.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%23b.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        // Look-alikes of a separator, and a byte order mark.
        '$at/a%EF%BC%8Fb.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%E2%88%95b.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a%EF%BC%9Ab.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/%EF%BB%BF.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        '$at/a.pdf:/content?%40microsoft.graph.conflictBehavior=fail',
      ]) {
        expect(matches(raw), isFalse, reason: raw);
      }
      // Graph reads an escaped slash in a name as a folder, so neither it
      // nor its doubly escaped spelling may name a file.
      for (final name in [
        'a%252Fb',
        'a%255Cb',
        'a%253Ab',
        'a%253ab',
        '%252E%252E',
      ]) {
        final raw =
            '$at/$name.docx:/content?%40microsoft.graph.conflictBehavior=fail';
        expect(
          WebPath.parse(raw) == null || !pattern.matches(WebPath.parse(raw)!),
          isTrue,
          reason: raw,
        );
      }
      // Characters Unicode 16's NFKC folds to `/`, `\`, `:`, `.`, `%`, `?`
      // or `#`, which a server that normalises names would read as
      // structure.
      final folding = [
        for (final (from, to) in [
          (0x2024, 0x2026),
          (0x2047, 0x2049),
          (0x2100, 0x2101),
          (0x2105, 0x2106),
          (0x2488, 0x249B),
          (0x2A74, 0x2A74),
          (0x33C2, 0x33C2),
          (0x33C7, 0x33C7),
          (0x33D8, 0x33D8),
          (0xFE13, 0xFE13),
          (0xFE16, 0xFE16),
          (0xFE19, 0xFE19),
          (0xFE30, 0xFE30),
          (0xFE52, 0xFE52),
          (0xFE55, 0xFE56),
          (0xFE5F, 0xFE5F),
          (0xFE68, 0xFE68),
          (0xFE6A, 0xFE6A),
          (0xFF03, 0xFF03),
          (0xFF05, 0xFF05),
          (0xFF0E, 0xFF0F),
          (0xFF1A, 0xFF1A),
          (0xFF1F, 0xFF1F),
          (0xFF3C, 0xFF3C),
          (0x1F100, 0x1F100),
        ])
          for (var code = from; code <= to; code++) code,
      ];
      expect(folding, hasLength(52));
      for (final code in folding) {
        final name = Uri.encodeComponent('a${String.fromCharCode(code)}b');
        final raw =
            '$at/$name.docx:/content?%40microsoft.graph.conflictBehavior=fail';
        expect(
          WebPath.parse(raw) == null || !pattern.matches(WebPath.parse(raw)!),
          isTrue,
          reason: 'U+${code.toRadixString(16)}',
        );
      }
      // A name of dots never becomes a path for a pattern to see.
      expect(
        WebPath.parse(
          '$at/%2E%2E.docx:/content?%40microsoft.graph.conflictBehavior=fail',
        ),
        isNull,
      );
    });

    test('a query option a pattern must carry is never left off', () {
      final pattern = PathPattern.parse(
        '/a/b',
        queryOptions: {
          QueryOptionName.parse(r'$select')!: QueryOptionRule.of(
            QueryOptionPresence.mustCarry,
            ['name'],
          )!,
          QueryOptionName.parse('fields')!: QueryOptionRule.of(
            QueryOptionPresence.mayCarry,
            ['x'],
          )!,
        },
      )!;
      bool matches(String raw) => pattern.matches(path(raw));
      expect(matches(r'/a/b?$select=name'), isTrue);
      expect(matches(r'/a/b?fields=x&$select=name'), isTrue);
      expect(matches('/a/b'), isFalse);
      expect(matches('/a/b?fields=x'), isFalse);
    });

    test('an option names at least one word, each letters only', () {
      final may = QueryOptionPresence.mayCarry;
      expect(QueryOptionRule.of(may, const []), isNull);
      for (final word in ['', 'a,b', 'a.b', '*', '@a', 'a b']) {
        expect(QueryOptionRule.of(may, [word]), isNull, reason: word);
      }
    });

    test('a grant names at least one pattern', () {
      expect(FromPathsMatching.of(graph, []), isNull);
    });
  });

  test('a fetch no grant could let go is refused whatever the leases', () {
    final agents = BotPool.parse('teams-agents')!;
    final other = Account.parse('other-bot')!;
    final withPool = version(
      fetches: [
        ...fetchGrantsIn(rules.rules),
        GrantToFetch(
          FromAddressesUnder(under(docs, '/leased/')),
          GoesAsBotLeasedFrom(agents),
          keeps: const KeepsWholeBody(),
        ),
      ],
    );
    final cases = [
      (graph, '/v1.0/drives/abc/items/x'),
      (graph, '/v1.0/drives/b!d_1/items/01F/children'),
      (graph, '/v1.0/drives/b!d_1/items/01F:/a%20b.docx:/content'),
      (docs, '/guides/a'),
      (docs, '/leased/a'),
      (graph, '/v1.0/drives/other/items/x'),
      (graph, '/v1.0/drives/b!d_1/items/01X'),
      (teams, '/v3/conversations/x'),
      (docs, '/v1.0/drives/abc/items/x'),
    ];
    // With bot in a pool too, since a pooled bot is never granted by name.
    for (final pooled in [
      const <Account>{},
      {bot},
    ]) {
      for (final (site, raw) in cases) {
        for (final account in [null, bot, other]) {
          // Granted as account by name, or as nobody, or as the bot
          // leased from the pool, which account may be.
          final grantedSomehow =
              [
                switch (account) {
                  null => const GoesAsNobody(),
                  final named => GoesAsAccount(named),
                },
                if (account != null) GoesAsBotLeasedFrom(agents),
              ].any(
                (goesAs) =>
                    withPool
                        .fetchGrantFor(
                          site,
                          path(raw),
                          goesAs,
                          pooled: pooled,
                          at: null,
                        )
                        .now !=
                    null,
              );
          expect(
            withPool.couldEverFetch(
              site,
              path(raw),
              account,
              pooled: pooled,
              at: null,
            ),
            grantedSomehow,
            reason: '$site$raw as $account, pooled $pooled',
          );
        }
      }
    }
    final driveItem = path('/v1.0/drives/abc/items/x');
    bool could(RulesVersion v, WebPath p, Account? s, {Set<Account>? pooled}) =>
        v.couldEverFetch(graph, p, s, pooled: pooled ?? const {}, at: null);
    expect(could(rules, driveItem, null), isFalse);
    expect(could(rules, driveItem, bot), isTrue);
    expect(could(rules, driveItem, bot, pooled: {bot}), isFalse);
    expect(could(rules, driveItem, other), isFalse);
    expect(
      withPool.couldEverFetch(
        docs,
        path('/leased/a'),
        other,
        pooled: const {},
        at: null,
      ),
      isTrue,
    );
  });

  test('a grant under no account is not a grant under an account', () {
    // By ==, not only by hash, so a set that compared grants by address
    // alone would still be caught.
    expect(const GoesAsNobody() == GoesAsAccount(bot), isFalse);
    expect(GoesAsAccount(bot) == const GoesAsNobody(), isFalse);
    final docsRoot = FromAddressesUnder(under(docs, '/'));
    const whole = KeepsWholeBody();
    expect(
      GrantToFetch(docsRoot, const GoesAsNobody(), keeps: whole) ==
          GrantToFetch(docsRoot, GoesAsAccount(bot), keeps: whole),
      isFalse,
    );
    expect(
      GrantToFetch(docsRoot, GoesAsAccount(bot), keeps: whole) ==
          GrantToFetch(
            docsRoot,
            GoesAsAccount(Account.parse('other-bot')!),
            keeps: whole,
          ),
      isFalse,
    );
  });

  test('grants differing only in what they keep are different grants', () {
    final docsRoot = FromAddressesUnder(under(docs, '/'));
    GrantToFetch keeping(ResponseBodyRule keeps) =>
        GrantToFetch(docsRoot, GoesAsAccount(bot), keeps: keeps);
    expect(keeping(const KeepsWholeBody()) == keeping(listingFields), isFalse);
    expect(keeping(listingFields) == keeping(const KeepsWholeBody()), isFalse);
    final namesOnly = KeepsJsonFields(
      JsonFieldsToKeep.of({name('name'): const KeptScalar()})!,
    );
    expect(keeping(listingFields) == keeping(namesOnly), isFalse);
    // Built twice, one rule: equal, and equal hashes.
    final again = KeepsJsonFields(
      JsonFieldsToKeep.of({name('name'): const KeptScalar()})!,
    );
    expect(keeping(namesOnly), keeping(again));
    expect(keeping(namesOnly).hashCode, keeping(again).hashCode);
  });

  test("the lookups answer the granting row's keep rule", () {
    expect(
      fetch(
        graph,
        '/v1.0/drives/b!d_1/items/01F/children'
        r'?$select=name,size,lastModifiedDateTime,folder',
        GoesAsAccount(bot),
      )?.keeps,
      isA<KeepsJsonFields>(),
    );
    expect(
      rules
          .fetchGrantFor(
            graph,
            path(
              r'/v1.0/drives/b!d_1/items/01F/children'
              r'?$select=name,size,lastModifiedDateTime,folder',
            ),
            GoesAsAccount(bot),
            pooled: const {},
            at: null,
          )
          .now
          ?.keeps,
      same(listingFields),
    );
    expect(
      rules
          .fetchGrantFor(
            docs,
            path('/a'),
            const GoesAsNobody(),
            pooled: const {},
            at: null,
          )
          .now
          ?.keeps,
      isA<KeepsWholeBody>(),
    );
  });

  test('the grant rows are read strictly', () {
    final good = rules.rules.toJson().asUncheckedMap();
    Map<String, Object?> withRow(String kind, Object? grant) => {
      ...good,
      'rules': [
        {
          'name': 'bad',
          'where': 'anywhere',
          'allows': {'kind': kind, 'grant': grant},
          'needsFirst': 'nothing',
        },
      ],
    };
    final from = {'origin': 'https://docs.example.com', 'pathPrefix': '/'};
    final nobody = {'kind': 'nobody'};
    Map<String, Object?> fromUnder(Object? prefix) => {
      'kind': 'addressesUnder',
      'prefix': prefix,
    };
    final pattern = {'path': '/a/{name}', 'queryOptions': <Object?>[]};
    final option = {
      'name': r'$select',
      'presence': 'mustCarry',
      'wordsFrom': ['name'],
    };
    final matching = {
      'kind': 'pathsMatching',
      'origin': 'https://docs.example.com',
      'patterns': [pattern],
    };
    final keeps = {'rule': 'wholeBody'};
    final fetchGrant = {
      'from': fromUnder(from),
      'goesAs': nobody,
      'keeps': keeps,
    };
    final requestGrant = {
      'to': {'kind': 'addressesUnder', 'prefix': from},
      'goesAs': nobody,
      'keeps': keeps,
    };
    // Each row the bad ones below are made from reads, so each is refused
    // for what is changed in it.
    for (final json in [
      good,
      withRow('fetch', fetchGrant),
      withRow('makeWebRequests', requestGrant),
      withRow('fetch', {
        ...fetchGrant,
        'from': {
          ...matching,
          'patterns': [
            {
              ...pattern,
              'queryOptions': [option],
            },
          ],
        },
      }),
    ]) {
      RulesTable.fromJson(JsonObject.decode(jsonEncode(json)));
    }
    for (final json in [
      null,
      <String, Object?>{},
      {...good, 'mayWrite': true},
      // The lists rows replaced, never read as rows.
      {...good, 'fetchesMayReach': const <Object?>[]},
      {...good, 'webRequestsMayReach': const <Object?>[]},
      // A grant row names no person, and always says what it needs first.
      {
        ...good,
        'rules': [
          {
            ...rules.rules.rules.first.toJson().asUncheckedMap(),
            'who': 'anyone',
          },
        ],
      },
      {
        ...good,
        'rules': [
          {...rules.rules.rules.first.toJson().asUncheckedMap()}
            ..remove('needsFirst'),
        ],
      },
      for (final bad in <Object?>[
        {...fetchGrant, 'goesAs': null},
        {...fetchGrant, 'goesAs': 'nobody'},
        {
          ...fetchGrant,
          'goesAs': {'kind': 'anyone'},
        },
        {
          ...fetchGrant,
          'goesAs': {'kind': 'nobody', 'account': 'teams-bot'},
        },
        {
          ...fetchGrant,
          'goesAs': {'kind': 'account'},
        },
        {
          ...fetchGrant,
          'goesAs': {'kind': 'account', 'account': 'teams-bot', 'as': 'x'},
        },
        {
          ...fetchGrant,
          'goesAs': {'kind': 'botLeasedFrom'},
        },
        {
          ...fetchGrant,
          'goesAs': {'kind': 'botLeasedFrom', 'pool': 'Teams Agents'},
        },
        {
          ...fetchGrant,
          'goesAs': {
            'kind': 'botLeasedFrom',
            'pool': 'teams-agents',
            'account': 'researcher1',
          },
        },
        {...fetchGrant, 'from': 'https://docs.example.com'},
        {...fetchGrant, 'from': null},
        // 0.4.0's bare prefix, with no kind.
        {...fetchGrant, 'from': from},
        {
          ...fetchGrant,
          'from': {...fromUnder(from), 'kind': 'anywhere'},
        },
        {
          ...fetchGrant,
          'from': {...fromUnder(from), 'folder': '01F'},
        },
        {...fetchGrant, 'from': fromUnder('https://docs.example.com')},
        {
          ...fetchGrant,
          'from': fromUnder({...from, 'pathPrefix': '/guide'}),
        },
        {
          ...fetchGrant,
          'from': fromUnder({...from, 'pathPrefix': '/guide?x=1/'}),
        },
        {
          ...fetchGrant,
          'from': fromUnder({...from, 'pathPrefix': '/a/%2e%2e/'}),
        },
        {
          ...fetchGrant,
          'from': fromUnder({'origin': 'https://docs.example.com'}),
        },
        {
          ...fetchGrant,
          'from': fromUnder({...from, 'method': 'GET'}),
        },
        {
          ...fetchGrant,
          'from': fromUnder({
            ...from,
            'origin': 'https://docs.example.com/path',
          }),
        },
        {...fetchGrant, 'path': '/'},
        for (final from in <Object?>[
          {'kind': 'pathsMatching', 'origin': 'https://docs.example.com'},
          {...matching, 'prefix': from},
          {...matching, 'origin': 'https://docs.example.com/a'},
          {...matching, 'patterns': const <Object?>[]},
          {...matching, 'patterns': '/a/{name}'},
          {
            ...matching,
            'patterns': [
              {'path': '/a/{name}'},
            ],
          },
          {
            ...matching,
            'patterns': [
              {...pattern, 'any': true},
            ],
          },
          for (final path in <Object?>['/a', '/{name}/a', '/a/*', 1, null])
            {
              ...matching,
              'patterns': [
                {...pattern, 'path': path},
              ],
            },
          for (final options in <Object?>[
            r'$select',
            [r'$select'],
            [1],
            [null],
            [<String, Object?>{}],
            [
              {...option, 'name': r'$select=a'},
            ],
            [
              {...option, 'presence': 'always'},
            ],
            [
              {...option, 'wordsFrom': <Object?>[]},
            ],
            [
              {
                ...option,
                'wordsFrom': ['name', null],
              },
            ],
            [
              {
                ...option,
                'wordsFrom': ['name', 'content.downloadUrl'],
              },
            ],
            [
              {...option, 'match': 'prefix'},
            ],
            [option, option],
            [
              {...option}..remove('presence'),
            ],
          ])
            {
              ...matching,
              'patterns': [
                {...pattern, 'queryOptions': options},
              ],
            },
        ])
          {...fetchGrant, 'from': from},
      ])
        withRow('fetch', bad),
      for (final bad in <Object?>[
        {...requestGrant, 'to': null},
        {
          ...requestGrant,
          'to': {'kind': 'anywhere'},
        },
        {
          ...requestGrant,
          'to': {'kind': 'addressesUnder'},
        },
        {
          ...requestGrant,
          'to': {
            'kind': 'addressesUnder',
            'prefix': from,
            'onOneOf': const <Object?>[],
          },
        },
        {
          ...requestGrant,
          'to': {'kind': 'trajectoryConversation'},
        },
        {
          ...requestGrant,
          'to': {
            'kind': 'trajectoryConversation',
            'onOneOf': const <Object?>[],
          },
        },
        {
          ...requestGrant,
          'to': {
            'kind': 'trajectoryConversation',
            'onOneOf': ['not an origin'],
          },
        },
        {
          ...requestGrant,
          'to': {
            'kind': 'trajectoryConversation',
            'onOneOf': ['https://smba.trafficmanager.net'],
            'prefix': from,
          },
        },
        // A fetch grant's shape is not a web-request grant.
        fetchGrant,
      ])
        withRow('makeWebRequests', bad),
    ]) {
      expect(
        () => RulesTable.fromJson(JsonObject.decode(jsonEncode(json))),
        throwsFormatException,
        reason: '$json',
      );
    }
  });
}
