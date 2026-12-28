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
        ChangingMethod,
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
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show
        AddressInExternalSystem,
        BodyFieldName,
        PinnedBodyFields,
        PostEndpoint,
        PostsThroughDriverToAddress,
        PostsUnderWebAddress,
        PostsWithPinnedBodyFields;
import 'package:test/test.dart';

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
          ),
        for (final (i, grant) in webRequests.indexed)
          MayMakeWebRequests(
            name: RuleName.parse('request-$i')!,
            where: const Anywhere(),
            grant: grant,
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
  final postsToOwnConversation = GrantToMakeWebRequests(
    ToTrajectoryConversation.of([teams])!,
    GoesAsAccount(bot),
    keeps: const KeepsWholeBody(),
  );
  final rules = version(
    fetches: [fetchDrive, fetchDocs, listingGrant, fileGrant],
    webRequests: [postsToOwnConversation],
  );

  GrantToFetch? fetch(Origin site, String raw, GoesAs goesAs) => fetchGrantOf(
    rules,
    rules.fetchGrantFor(site, path(raw), goesAs, pooled: const {}, at: null),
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
    expect(requestGrantsIn(back), [postsToOwnConversation]);
    expect(
      [for (final rule in back.rules) rule.name.value],
      ['fetch-0', 'fetch-1', 'fetch-2', 'fetch-3', 'request-0'],
    );
  });

  test('a fetch says the row that granted it, and the version', () {
    final granted = rules.fetchGrantFor(
      docs,
      path('/guide'),
      const GoesAsNobody(),
      pooled: const {},
      at: null,
    );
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
      fetchOnly.webRequestsGrantFor(
        teams,
        path('/v3/conversations/x/activities'),
        GoesAsAccount(bot),
        pooled: const {},
        postEndpoint: null,
        at: null,
      ),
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
      requestsOnly.fetchGrantFor(
        teams,
        path('/v3/conversations/x/activities'),
        GoesAsAccount(bot),
        pooled: const {},
        at: null,
      ),
      isNull,
    );
  });

  group("a grant to the trajectory's own post endpoint", () {
    final endpoint = under(
      teams,
      '/amer/v3/conversations/19%3Aabc%40thread.tacv2%3Bmessageid%3D123/',
    );
    GrantToMakeWebRequests? post(
      Origin site,
      String raw, {
      required AddressPrefix? postEndpoint,
    }) => webRequestGrantOf(
      rules,
      rules.webRequestsGrantFor(
        site,
        path(raw),
        GoesAsAccount(bot),
        pooled: const {},
        postEndpoint: switch (postEndpoint) {
          final prefix? => PostsUnderWebAddress(prefix),
          null => null,
        },
        at: null,
      ),
    );

    test('reaches under that endpoint, in either spelling', () {
      expect(
        post(
          teams,
          '/amer/v3/conversations/19%3Aabc%40thread.tacv2%3Bmessageid%3D123/activities',
          postEndpoint: endpoint,
        ),
        postsToOwnConversation,
      );
      expect(
        post(
          teams,
          '/amer/v3/conversations/19:abc%40thread.tacv2;messageid=123/activities',
          postEndpoint: endpoint,
        ),
        postsToOwnConversation,
      );
    });

    test('answers a new message and a replaced one, never a delete', () {
      const activities =
          '/amer/v3/conversations/19%3Aabc%40thread.tacv2%3Bmessageid%3D123/activities';
      GrantToMakeWebRequests? sent(ChangingMethod method, String raw) =>
          webRequestGrantOf(
            rules,
            rules.webRequestsGrantForMethod(
              teams,
              path(raw),
              GoesAsAccount(bot),
              method: method,
              pooled: const {},
              postEndpoint: PostsUnderWebAddress(endpoint),
              at: null,
            ),
          );
      expect(sent(ChangingMethod.post, activities), postsToOwnConversation);
      expect(sent(ChangingMethod.put, '$activities/1'), postsToOwnConversation);
      expect(sent(ChangingMethod.delete, '$activities/1'), isNull);
      expect(sent(ChangingMethod.patch, '$activities/1'), isNull);
      // A grant under a prefix names no method yet, so answers every one.
      final fetchAndRequests = version(
        webRequests: [
          GrantToMakeWebRequests(
            ToAddressesUnder(driveAbc),
            GoesAsAccount(bot),
            keeps: const KeepsWholeBody(),
          ),
        ],
      );
      for (final method in ChangingMethod.values) {
        expect(
          webRequestGrantOf(
            fetchAndRequests,
            fetchAndRequests.webRequestsGrantForMethod(
              graph,
              path('/v1.0/drives/abc/items/x'),
              GoesAsAccount(bot),
              method: method,
              pooled: const {},
              postEndpoint: null,
              at: null,
            ),
          ),
          isNotNull,
          reason: '$method',
        );
      }
    });

    test('never another conversation', () {
      expect(
        post(
          teams,
          '/amer/v3/conversations/19%3Aother%40thread.tacv2/activities',
          postEndpoint: endpoint,
        ),
        isNull,
      );
    });

    test('matches nothing for a trajectory no event started', () {
      expect(
        post(
          teams,
          '/amer/v3/conversations/19%3Aabc%40thread.tacv2%3Bmessageid%3D123/activities',
          postEndpoint: null,
        ),
        isNull,
      );
    });

    test('matches nothing when the endpoint is on an origin the rules '
        'do not name', () {
      final elsewhere = Origin.parse('https://evil.example')!;
      expect(
        post(
          elsewhere,
          '/amer/v3/conversations/x/activities',
          postEndpoint: under(elsewhere, '/amer/v3/conversations/x/'),
        ),
        isNull,
      );
    });

    test('needs at least one origin', () {
      expect(ToTrajectoryConversation.of(const []), isNull);
    });
  });

  group('the account a post goes as', () {
    final agents = BotPool.parse('teams-agents')!;
    final researcher1 = Account.parse('researcher1')!;
    final endpoint = under(teams, '/amer/v3/conversations/19%3Aabc/');
    RulesVersion postingAs(List<GoesAs> goesAs) => version(
      webRequests: [
        for (final as in goesAs)
          GrantToMakeWebRequests(
            ToTrajectoryConversation.of([teams])!,
            as,
            keeps: const KeepsWholeBody(),
          ),
      ],
    );

    /// The chosen account, after checking the airlock grants a post as it.
    Account? chosen(
      RulesVersion rules, {
      AddressPrefix? at,
      Map<BotPool, Account> leasedNow = const {},
      Set<Account> pooled = const {},
    }) {
      final postEndpoint = at ?? endpoint;
      final post = rules.postGrantFor(
        postEndpoint: PostsUnderWebAddress(postEndpoint),
        leasedNow: leasedNow,
        pooled: pooled,
        at: null,
      );
      if (post != null) {
        expect(post.version, rules.entry);
        expect(post.to, PostsUnderWebAddress(postEndpoint));
        expect(
          rules
              .webRequestsGrantFor(
                postEndpoint.origin,
                WebPath.parse('${postEndpoint.pathPrefix}activities')!,
                post.goesAs,
                pooled: pooled,
                postEndpoint: PostsUnderWebAddress(postEndpoint),
                at: null,
              )
              ?.row,
          post.row,
          reason:
              'the airlock must grant a post as the account chosen, '
              'under the row that chose it',
        );
      }
      return post?.account;
    }

    test('is the named account of the post grant', () {
      expect(chosen(postingAs([GoesAsAccount(bot)])), bot);
    });

    test('is the bot leased now, for a grant to the leased bot', () {
      final leased = postingAs([GoesAsBotLeasedFrom(agents)]);
      expect(chosen(leased, leasedNow: {agents: researcher1}), researcher1);
      expect(chosen(leased), isNull);
    });

    test('prefers the named account, as the airlock does', () {
      final both = postingAs([GoesAsBotLeasedFrom(agents), GoesAsAccount(bot)]);
      expect(chosen(both, leasedNow: {agents: researcher1}), bot);
    });

    test('never a pooled bot by name', () {
      final byName = postingAs([GoesAsAccount(researcher1)]);
      expect(chosen(byName, pooled: {researcher1}), isNull);
      final orLeased = postingAs([
        GoesAsAccount(researcher1),
        GoesAsBotLeasedFrom(agents),
      ]);
      expect(
        chosen(
          orLeased,
          leasedNow: {agents: researcher1},
          pooled: {researcher1},
        ),
        researcher1,
      );
    });

    test('is none for a grant under no account', () {
      expect(chosen(postingAs(const [GoesAsNobody()])), isNull);
    });

    test('is none for an endpoint on an origin no post grant names', () {
      final elsewhere = Origin.parse('https://evil.example')!;
      expect(
        chosen(
          postingAs([GoesAsAccount(bot)]),
          at: under(elsewhere, '/amer/v3/conversations/19%3Aabc/'),
        ),
        isNull,
      );
    });

    test('is none without a post grant', () {
      expect(chosen(postingAs(const [])), isNull);
    });
  });

  group('a post that names its conversation in the body', () {
    final slack = Origin.parse('https://slack.com')!;
    final inChannel = PostsWithPinnedBodyFields.at(
      origin: slack,
      path: path('/api/chat.postMessage'),
      pinned: PinnedBodyFields.pinning({
        BodyFieldName.parse('channel')!: 'C0123ABC',
      }, textField: BodyFieldName.parse('text')!)!,
    )!;
    final postingOnSlack = version(
      webRequests: [
        GrantToMakeWebRequests(
          ToTrajectoryConversation.of([slack])!,
          GoesAsAccount(bot),
          keeps: const KeepsWholeBody(),
        ),
      ],
    );

    test('goes as the post grant on its origin, naming its row', () {
      // The only lookup that allows this post, so it alone can say why.
      final post = postingOnSlack.postGrantFor(
        postEndpoint: inChannel,
        leasedNow: const {},
        pooled: const {},
        at: null,
      );
      expect(post?.account, bot);
      expect(post?.row, isNotNull);
      expect(
        postingOnSlack.rules.rowNamed(post!.row),
        isA<MayMakeWebRequests>(),
      );
      expect(post.version, postingOnSlack.entry);
      // The conversation lives only in the pinned fields, so `to` must be
      // this endpoint and no other.
      expect(post.to, inChannel);
    });

    test('goes as no one when no post grant names its origin', () {
      expect(
        rules.postGrantFor(
          postEndpoint: inChannel,
          leasedNow: const {},
          pooled: const {},
          at: null,
        ),
        isNull,
      );
    });

    test('lets no raw web request through, even to its own address, since '
        'these rules never read the body', () {
      for (final raw in ['/api/chat.postMessage', '/']) {
        expect(
          postingOnSlack.webRequestsGrantFor(
            slack,
            path(raw),
            GoesAsAccount(bot),
            pooled: const {},
            postEndpoint: inChannel,
            at: null,
          ),
          isNull,
          reason: raw,
        );
      }
    });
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
            postEndpoint: null,
            at: null,
          )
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
            postEndpoint: null,
            at: null,
          )
          ?.redirects,
      RedirectsStayUnder(fixed),
    );
    // A post grant has no prefix of its own: redirects stay under the
    // endpoint's.
    final endpoint = under(teams, '/amer/v3/conversations/19%3Aabc/');
    expect(
      rules
          .webRequestsGrantFor(
            teams,
            path('/amer/v3/conversations/19:abc/activities'),
            GoesAsAccount(bot),
            pooled: const {},
            postEndpoint: PostsUnderWebAddress(endpoint),
            at: null,
          )
          ?.redirects,
      RedirectsStayUnder(endpoint),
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
      rules.webRequestsGrantFor(
        site,
        path('/v3/conversations/x/activities'),
        goesAs,
        pooled: pooled,
        postEndpoint: null,
        at: null,
      ),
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

  group('a post through a driver', () {
    AddressInExternalSystem address(String s) =>
        AddressInExternalSystem.parse(s)!;
    final family = address('whatsapp-linked:120363@g.us');
    final work = address('whatsapp-linked:120999@g.us');
    final camWhatsapp = Account.parse('cam-whatsapp')!;
    final inFamily = (address: family, containingAddress: null);

    RulesVersion posting(List<MayPostThroughDriver> rows) => RulesVersion(
      entry,
      RulesTable.of(
        askWhetherToGoOn: askWhetherToGoOn,
        startingModel: startingModel,
        people: PersonAccounts.of({}),
        rules: rows,
      )!,
    );
    MayPostThroughDriver row(
      String name, {
      Where where = const Anywhere(),
      Account? goesAs,
    }) => MayPostThroughDriver(
      name: RuleName.parse(name)!,
      where: where,
      goesAs: goesAs ?? camWhatsapp,
    );
    final anywhere = posting([row('family-posts')]);

    PostGrant? post(
      RulesVersion rules,
      AddressInExternalSystem to, {
      TrajectoryAddress? at,
      Set<Account> pooled = const {},
    }) => rules.postGrantFor(
      postEndpoint: PostsThroughDriverToAddress(to),
      leasedNow: const {},
      pooled: pooled,
      at: at,
    );

    test("goes as the row's account, to the trajectory's own address", () {
      expect(post(anywhere, family, at: inFamily), (
        to: PostsThroughDriverToAddress(family),
        account: camWhatsapp,
        goesAs: GoesAsAccount(camWhatsapp),
        row: RuleName.parse('family-posts')!,
        version: entry,
      ));
    });

    test("builds the destination from the trajectory's address, never "
        'echoing the endpoint', () {
      // The check makes the two addresses equal, so only identity shows
      // which side the destination came from.
      final inbound = PostsThroughDriverToAddress(family);
      final grant = anywhere.postGrantFor(
        postEndpoint: inbound,
        leasedNow: const {},
        pooled: const {},
        at: inFamily,
      );
      expect(grant?.to, inbound);
      expect(identical(grant?.to, inbound), isFalse);
    });

    test('never to an address that is not the trajectory\'s own', () {
      expect(post(anywhere, work, at: inFamily), isNull);
    });

    test('never from a trajectory with no conversation', () {
      expect(post(anywhere, family), isNull);
    });

    test("only where the row's where covers", () {
      final onlyWork = posting([row('work', where: InMission(work))]);
      expect(post(onlyWork, family, at: inFamily), isNull);
      final onlyFamily = posting([row('family', where: InMission(family))]);
      expect(post(onlyFamily, family, at: inFamily)?.account, camWhatsapp);
    });

    test('never as a pooled account, which is granted only by lease', () {
      expect(
        post(anywhere, family, at: inFamily, pooled: {camWhatsapp}),
        isNull,
      );
    });

    test('is covered by no web post row, and covers no web post', () {
      final webOnly = version(
        webRequests: [
          GrantToMakeWebRequests(
            ToTrajectoryConversation.of([teams])!,
            GoesAsAccount(bot),
            keeps: const KeepsWholeBody(),
          ),
        ],
      );
      expect(post(webOnly, family, at: inFamily), isNull);
      // Both kinds in one table, so each endpoint has a wrong row to pick.
      final both = RulesVersion(
        entry,
        RulesTable.of(
          askWhetherToGoOn: askWhetherToGoOn,
          startingModel: startingModel,
          people: PersonAccounts.of({}),
          rules: [row('family-posts'), ...webOnly.rules.rules],
        )!,
      );
      final webEndpoint = PostsUnderWebAddress(
        under(teams, '/amer/v3/conversations/19%3Aabc/'),
      );
      final webGrant = both.postGrantFor(
        postEndpoint: webEndpoint,
        leasedNow: const {},
        pooled: const {},
        at: inFamily,
      );
      expect((webGrant?.account, webGrant?.to), (bot, webEndpoint));
      final driverGrant = post(both, family, at: inFamily);
      expect(
        (driverGrant?.account, driverGrant?.to),
        (camWhatsapp, PostsThroughDriverToAddress(family)),
      );
    });

    test('lets no raw web request through an trajectory-conversation row', () {
      final ownPost = version(
        webRequests: [
          GrantToMakeWebRequests(
            ToTrajectoryConversation.of([teams])!,
            GoesAsAccount(bot),
            keeps: const KeepsWholeBody(),
          ),
        ],
      );
      ({
        RuleName row,
        EntryId version,
        RedirectRule redirects,
        ResponseBodyRule keeps,
      })?
      requestUnder(PostEndpoint endpoint) => ownPost.webRequestsGrantFor(
        teams,
        path('/amer/v3/conversations/19%3Aabc/activities'),
        GoesAsAccount(bot),
        postEndpoint: endpoint,
        pooled: const {},
        at: inFamily,
      );
      // The same row and request are granted under a web endpoint, so the
      // null below is the driver endpoint's doing, not a row that matches
      // nothing.
      expect(
        requestUnder(
          PostsUnderWebAddress(
            under(teams, '/amer/v3/conversations/19%3Aabc/'),
          ),
        )?.row,
        RuleName.parse('request-0')!,
      );
      expect(requestUnder(PostsThroughDriverToAddress(family)), isNull);
    });

    test('reads back as it was written, and strictly', () {
      final back = readBack(anywhere);
      expect(back.rules.single, isA<MayPostThroughDriver>());
      expect(jsonEncode(back.toJson()), jsonEncode(anywhere.rules.toJson()));
      JsonObject rowJson(Map<String, Object?> allows) => JsonObject.decode(
        jsonEncode({
          'format': 'v5',
          'askWhetherToGoOn': askWhetherToGoOnWords,
          'startingModel': startingModel.toJson(),
          'people': <String, Object?>{},
          'rules': [
            {'name': 'r', 'where': 'anywhere', 'allows': allows},
          ],
        }),
      );
      expect(
        () => RulesTable.fromJson(
          rowJson({'kind': 'postThroughDriver', 'goesAs': 'Not An Account'}),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('rulesTable.rules[0].allows.goesAs'),
          ),
        ),
      );
      expect(
        () => RulesTable.fromJson(rowJson({'kind': 'postThroughDriver'})),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => RulesTable.fromJson(
          rowJson({
            'kind': 'postThroughDriver',
            'goesAs': 'cam-whatsapp',
            'to': 'anywhere',
          }),
        ),
        throwsA(isA<FormatException>()),
      );
    });

    group('and the format a table is written in', () {
      test('every table is written as v4, with no row or with any', () {
        expect(anywhere.rules.toJson().string('format'), 'v5');
        expect(version().rules.toJson().string('format'), 'v5');
      });

      test('a table in any other format is refused, whatever its rows', () {
        for (final other in ['v1', 'v2', 'v3', 'v4', 'v6']) {
          final asOther = JsonObject.decode(jsonEncode(anywhere.rules.toJson()))
              .withFields({'format': other});
          expect(
            () => RulesTable.fromJson(asOther),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                contains('rulesTable.format'),
              ),
            ),
            reason: other,
          );
        }
      });
    });
  });

  group("a Graph folder's patterns", () {
    const folderAt = '/v1.0/drives/b!d_1/items/01F';
    RedirectRule? redirects(Origin site, String raw, [GoesAs? goesAs]) {
      final granted = rules.fetchGrantFor(
        site,
        path(raw),
        goesAs ?? GoesAsAccount(bot),
        pooled: const {},
        at: null,
      );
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
        rules.fetchGrantFor(
          graph,
          path('$folderAt/children'),
          const GoesAsNobody(),
          pooled: const {},
          at: null,
        ),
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
    test('keeps an invisible mark that starts a part of a request', () {
      final select = QueryOptionName.parse(r'$select')!;
      final pattern = PathPattern.parse(
        '/a/b',
        queryOptions: {
          select: QueryOptionRule.of(QueryOptionPresence.mustCarry, ['name'])!,
        },
      )!;
      bool matches(String raw) => pattern.matches(WebPath.parse(raw)!);
      expect(matches(r'/a/b?$select=name'), isTrue);
      for (final raw in [
        r'/a/b?%EF%BB%BF$select=name',
        r'/a/b?$select=%EF%BB%BFname',
        r'/a/%EF%BB%BFb?$select=name',
        r'/%EF%BB%BFa/b?$select=name',
      ]) {
        expect(matches(raw), isFalse, reason: raw);
      }
    });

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
                    withPool.fetchGrantFor(
                      site,
                      path(raw),
                      goesAs,
                      pooled: pooled,
                      at: null,
                    ) !=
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
    final fetchGrant = {'from': fromUnder(from), 'goesAs': nobody};
    final requestGrant = {
      'to': {'kind': 'addressesUnder', 'prefix': from},
      'goesAs': nobody,
    };
    for (final json in [
      null,
      <String, Object?>{},
      {...good, 'mayWrite': true},
      // The lists rows replaced, never read as rows.
      {...good, 'fetchesMayReach': const <Object?>[]},
      {...good, 'webRequestsMayReach': const <Object?>[]},
      // A grant row names no person and needs nothing first.
      for (final (key, value) in [('who', 'anyone'), ('needsFirst', 'nothing')])
        {
          ...good,
          'rules': [
            {...rules.rules.rules.first.toJson().asUncheckedMap(), key: value},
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
