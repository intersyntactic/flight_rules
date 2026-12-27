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

import 'granted_now.dart';

void main() {
  final graph = Origin.parse('https://graph.microsoft.com')!;
  final tenant = Origin.parse('https://enspyr.sharepoint.com')!;
  final reader = Account.parse('ens-cam-docx-reader')!;
  final entry = EntryId.parse('1'.padLeft(64, '0'))!;
  final saves = SavesBodyToFile.upTo(8 * 1024 * 1024)!;
  WebPath path(String raw) => WebPath.parse(raw)!;
  RuleName named(String name) => RuleName.parse(name)!;

  GrantToFetch fileIn(String folder, {SavesBodyToFile? savesToFile}) =>
      GrantToFetch(
        FromPathsMatching.of(graph, [
          PathPattern.parse(
            '/v1.0/drives/b!d_1/items/$folder:/{name}:/content',
          )!,
        ])!,
        GoesAsAccount(reader),
        keeps: const KeepsWholeBody(),
        savesToFile: savesToFile,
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
        name: named('saves-docx'),
        where: const Anywhere(),
        grant: fileIn('01R', savesToFile: saves),
        needsFirst: const NeedsNothingFirst(),
      ),
      MayFetch(
        name: named('plain-file'),
        where: const Anywhere(),
        grant: fileIn('01P'),
        needsFirst: const NeedsNothingFirst(),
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
        needsFirst: const NeedsNothingFirst(),
      ),
    ]),
  );

  ({
    RuleName row,
    EntryId version,
    RedirectRule redirects,
    Set<RuleName> redirectRows,
    SavesBodyToFile saves,
  })?
  read(Origin site, String raw, GoesAs goesAs) => rules
      .savingToFileGrantFor(site, path(raw), goesAs, pooled: const {}, at: null)
      .now;

  group('a fetch that saves to a file', () {
    test('of the bare address is refused, never thrown', () {
      expect(read(graph, '', GoesAsAccount(reader)), isNull);
      expect(
        rules
            .fetchGrantFor(
              graph,
              WebPath.root,
              GoesAsAccount(reader),
              pooled: const {},
              at: null,
            )
            .now,
        isNull,
      );
    });

    test("is granted by a row that opted in, with that row's rule", () {
      final granted = read(
        graph,
        '/v1.0/drives/b!d_1/items/01R:/a.docx:/content',
        GoesAsAccount(reader),
      );
      expect(granted?.row, named('saves-docx'));
      expect(granted?.version, entry);
      expect(granted?.saves, saves);
      // The tempauth redirect to the tenant comes from the redirect row,
      // as for any fetch whose own grant follows none.
      expect(granted?.redirects, RedirectsTo.of([HttpsOrigin.of(tenant)!]));
      expect(granted?.redirectRows, {named('tenant-download')});
    });

    test("leaves no plain fetch to the row's keeps", () {
      // Only savingToFileGrantFor answers from a row that saves
      // to a file, so a fetch keeping the body, whatever it proposes to keep, is
      // refused rather than handed the row's keeps.
      expect(
        rules
            .fetchGrantFor(
              graph,
              path('/v1.0/drives/b!d_1/items/01R:/a.docx:/content'),
              GoesAsAccount(reader),
              pooled: const {},
              at: null,
            )
            .now,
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
            .now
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
            .now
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

  group('a fetch row that saves to a file, on the wire', () {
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

    /// The saving row, its `savesToFile` replaced by [savesToFile].
    Map<String, Object?> savingRow(Object? savesToFile) {
      final row = plain(rules.rules.rules.first.toJson());
      final grant = object(object(row['allows'])['grant']);
      grant['savesToFile'] = savesToFile;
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
      expect(grants(back).first.savesToFile, saves);
      expect(
        withRow(savingRow({'mostBytes': 8 * 1024 * 1024})).rules.single,
        isA<MayFetch>().having(
          (row) => row.grant.savesToFile,
          'savesToFile',
          saves,
        ),
      );
    });

    test('is absent when the row did not opt in', () {
      expect(plain(fileIn('01P').toJson()).containsKey('savesToFile'), isFalse);
      expect(plain(fileIn('01R', savesToFile: saves).toJson())['savesToFile'], {
        'mostBytes': 8 * 1024 * 1024,
      });
    });

    test('is read strictly, by the vocabulary', () {
      for (final bad in <Object?>[
        null,
        {'mostBytes': 0},
        {'mostBytes': 16 * 1024 * 1024 + 1},
        <String, Object?>{},
        {'mostBytes': 1, 'other': 1},
      ]) {
        expect(
          () => withRow(savingRow(bad)),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('savesToFile'),
            ),
          ),
          reason: '$bad',
        );
      }
    });

    test("refuses a 0.32.2 table's readsText and createFromBuiltBody rows", () {
      final reading = plain(rules.rules.rules.elementAt(1).toJson());
      object(object(reading['allows'])['grant'])['readsText'] = {
        'mostChars': 20000,
        'reader': {'name': 'docx_to_text', 'version': '0.1.0'},
      };
      final readingWord = plain(rules.rules.rules.elementAt(1).toJson());
      object(object(readingWord['allows'])['grant'])['readsWordText'] = {
        'mostChars': 20000,
      };
      final building = plain(rules.rules.rules.elementAt(1).toJson());
      object(building['allows'])['kind'] = 'createFromBuiltBody';
      for (final (row, names) in [
        (
          reading,
          'rules[0].allows.grant.readsText: readsText was removed in 0.33.0',
        ),
        (
          readingWord,
          'rules[0].allows.grant.readsWordText: readsWordText was removed',
        ),
        (
          building,
          'rules[0].allows.kind: createFromBuiltBody was removed in 0.33.0: '
              'use createFromBuiltFile',
        ),
      ]) {
        expect(
          () => withRow(row),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(names),
            ),
          ),
          reason: names,
        );
      }
    });

    test('is refused on an any-address row', () {
      final row = plain(rules.rules.rules.last.toJson());
      object(row['allows'])['savesToFile'] = {'mostBytes': 1};
      expect(() => withRow(row), throwsFormatException);
    });
  });
}
