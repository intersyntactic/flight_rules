import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, PersonAccounts, RuleName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  final graph = Origin.parse('https://graph.microsoft.com')!;
  final tenant = Origin.parse('https://enspyr.sharepoint.com')!;
  final reader = Account.parse('ens-cam-docx-reader')!;
  final entry = EntryId.parse('1'.padLeft(64, '0'))!;
  final textReader = ProgramRelease.parse(
    name: 'is_docx_module.docx_to_text',
    version: '0.3.0',
  )!;
  final reads = ReadsText.upTo(20000, reader: textReader)!;
  WebPath path(String raw) => WebPath.parse(raw)!;
  RuleName named(String name) => RuleName.parse(name)!;

  GrantToFetch fileIn(String folder, {ReadsText? readsText}) => GrantToFetch(
    FromPathsMatching.of(graph, [
      PathPattern.parse('/v1.0/drives/b!d_1/items/$folder:/{name}:/content')!,
    ])!,
    GoesAsAccount(reader),
    keeps: const KeepsWholeBody(),
    readsText: readsText,
  );

  RulesTable table(List<Rule> rules) => RulesTable.of(
    askWhetherToGoOn: AskWhetherToGoOnText.parse(
      "We've gone {rounds} rounds without a person. Should we keep going?",
    )!,
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    people: PersonAccounts.of(const {}),
    rules: rules,
  )!;

  final rules = RulesVersion(
    entry,
    table([
      MayFetch(
        name: named('reads-docx'),
        where: const Anywhere(),
        grant: fileIn('01R', readsText: reads),
      ),
      MayFetch(
        name: named('plain-file'),
        where: const Anywhere(),
        grant: fileIn('01P'),
      ),
      MayFollowRedirect(
        name: named('tenant-download'),
        where: const Anywhere(),
        to: RedirectsTo.of([HttpsOrigin.of(tenant)!])!,
      ),
      MayFetchFromAnyAddress(
        name: named('anywhere'),
        where: const Anywhere(),
        keeps: const KeepsWholeBody(),
      ),
    ]),
  );

  ({
    RuleName row,
    EntryId version,
    RedirectRule redirects,
    Set<RuleName> redirectRows,
    ReadsText reads,
  })?
  read(Origin site, String raw, GoesAs goesAs) => rules.readingTextGrantFor(
    site,
    path(raw),
    goesAs,
    pooled: const {},
    at: null,
  );

  group('a fetch that reads Word text', () {
    test("is granted by a row that opted in, with that row's rule", () {
      final granted = read(
        graph,
        '/v1.0/drives/b!d_1/items/01R:/a.docx:/content',
        GoesAsAccount(reader),
      );
      expect(granted?.row, named('reads-docx'));
      expect(granted?.version, entry);
      expect(granted?.reads, reads);
      // The tempauth redirect to the tenant comes from the redirect row,
      // as for any fetch whose own grant follows none.
      expect(granted?.redirects, RedirectsTo.of([HttpsOrigin.of(tenant)!]));
      expect(granted?.redirectRows, {named('tenant-download')});
    });

    test("leaves no plain fetch to the row's keeps", () {
      // Only readingTextGrantFor answers from a row that reads Word
      // text, so a fetch keeping the body, whatever it proposes to keep, is
      // refused rather than handed the row's keeps.
      expect(
        rules.fetchGrantFor(
          graph,
          path('/v1.0/drives/b!d_1/items/01R:/a.docx:/content'),
          GoesAsAccount(reader),
          pooled: const {},
          at: null,
        ),
        isNull,
      );
    });

    test('leaves no plain fetch a written version could count on', () {
      expect(
        rules.couldEverFetch(
          graph,
          path('/v1.0/drives/b!d_1/items/01R:/a.docx:/content'),
          reader,
          pooled: const {},
          at: null,
        ),
        isFalse,
      );
      expect(
        rules.couldEverFetch(
          graph,
          path('/v1.0/drives/b!d_1/items/01P:/a.docx:/content'),
          reader,
          pooled: const {},
          at: null,
        ),
        isTrue,
      );
    });

    test('is never granted by a row that did not opt in', () {
      const plain = '/v1.0/drives/b!d_1/items/01P:/a.docx:/content';
      expect(read(graph, plain, GoesAsAccount(reader)), isNull);
      // The same fetch, not reading, is still granted.
      expect(
        rules
            .fetchGrantFor(
              graph,
              path(plain),
              GoesAsAccount(reader),
              pooled: const {},
              at: null,
            )
            ?.row,
        named('plain-file'),
      );
    });

    test('is never granted by an any-address row', () {
      expect(
        read(Origin.parse('https://evil.example')!, '/a', const GoesAsNobody()),
        isNull,
      );
      expect(
        rules
            .fetchGrantFor(
              Origin.parse('https://evil.example')!,
              path('/a'),
              const GoesAsNobody(),
              pooled: const {},
              at: null,
            )
            ?.row,
        named('anywhere'),
      );
    });

    test('goes only as the account the row names', () {
      const reading = '/v1.0/drives/b!d_1/items/01R:/a.docx:/content';
      expect(read(graph, reading, const GoesAsNobody()), isNull);
      expect(
        read(graph, reading, GoesAsAccount(Account.parse('other')!)),
        isNull,
      );
    });

    test('is never granted past the pattern', () {
      for (final raw in [
        '/v1.0/drives/b!d_1/items/01R:/a%2Fb.docx:/content',
        '/v1.0/drives/b!d_1/items/01R/children',
        '/v1.0/drives/b!d_1/items/01X:/a.docx:/content',
      ]) {
        expect(read(graph, raw, GoesAsAccount(reader)), isNull, reason: raw);
      }
    });
  });

  group('a fetch row that reads Word text, on the wire', () {
    /// [value], a JSON object, as a plain map to edit; fails the test when
    /// it is anything else.
    Map<String, Object?> object(Object? value) => switch (value) {
      final Map<String, Object?> map => map,
      _ => fail('$value is not a JSON object'),
    };

    /// [value] as plain JSON, to edit before reading it back.
    Map<String, Object?> plain(Object value) =>
        object(jsonDecode(jsonEncode(value)));

    /// A table holding only [row], read back strictly.
    RulesTable withRow(Map<String, Object?> row) => RulesTable.fromJson(
      JsonObject.decode(
        jsonEncode({
          ...plain(table(const []).toJson()),
          'rules': [row],
        }),
      ),
    );

    /// The reading row, its `readsText` replaced by [readsText].
    Map<String, Object?> readingRow(Object? readsText) {
      final row = plain(rules.rules.rules.first.toJson());
      final grant = object(object(row['allows'])['grant']);
      grant['readsText'] = readsText;
      return row;
    }

    test('reads back as it was written', () {
      final back = RulesTable.fromJson(
        JsonObject.decode(jsonEncode(rules.rules.toJson())),
      );
      List<GrantToFetch> grants(RulesTable table) => [
        for (final rule in table.rules)
          if (rule case MayFetch(:final grant)) grant,
      ];
      expect(grants(back), grants(rules.rules));
      expect(grants(back).first.readsText, reads);
      expect(
        withRow(
          readingRow({
            'mostChars': 20000,
            'reader': {
              'name': 'is_docx_module.docx_to_text',
              'version': '0.3.0',
            },
          }),
        ).rules.single,
        isA<MayFetch>().having(
          (row) => row.grant.readsText,
          'readsText',
          reads,
        ),
      );
    });

    test('is absent when the row did not opt in', () {
      expect(plain(fileIn('01P').toJson()).containsKey('readsText'), isFalse);
      expect(plain(fileIn('01R', readsText: reads).toJson())['readsText'], {
        'mostChars': 20000,
        'reader': {'name': 'is_docx_module.docx_to_text', 'version': '0.3.0'},
      });
    });

    test('is read strictly, by the vocabulary', () {
      for (final bad in <Object?>[
        null,
        {
          'mostChars': 0,
          'reader': {'name': 'is_docx_module.docx_to_text', 'version': '0.3.0'},
        },
        {
          'mostChars': 1000001,
          'reader': {'name': 'is_docx_module.docx_to_text', 'version': '0.3.0'},
        },
        {'mostChars': 20000},
        {
          'mostChars': 20000,
          'reader': {'name': 'is_docx_module.docx_to_text', 'version': '0.3'},
        },
        {
          'mostChars': 20000,
          'reader': {'name': 'is_docx_module.docx_to_text', 'version': '0.3.0'},
          'other': 1,
        },
      ]) {
        expect(
          () => withRow(readingRow(bad)),
          throwsFormatException,
          reason: '$bad',
        );
      }
    });

    test('is refused on an any-address row', () {
      final row = plain(rules.rules.rules.last.toJson());
      object(row['allows'])['readsText'] = {
        'mostChars': 1,
        'reader': {'name': 'is_docx_module.docx_to_text', 'version': '0.3.0'},
      };
      expect(() => withRow(row), throwsFormatException);
    });
  });
}
