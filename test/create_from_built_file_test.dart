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
  final other = Origin.parse('https://graph.example.com')!;
  final writer = Account.parse('ens-cam-docx-writer')!;
  final otherWriter = Account.parse('ens-cam-other-writer')!;
  final entry = EntryId.parse('1'.padLeft(64, '0'))!;
  final sends = SendsBuiltFile.upTo(
    4 * 1024 * 1024,
    method: ChangingMethod.put,
  )!;
  final keeps = KeepsJsonFields(
    JsonFieldsToKeep.of({
      for (final name in ['name', 'size', 'webUrl'])
        JsonFieldName.parse(name)!: const KeptScalar(),
    })!,
  );
  final conflict = QueryOptionName.parse('@microsoft.graph.conflictBehavior')!;
  final refuses = RefusesOverwriteBy(conflict, QueryOptionWord.parse('fail')!);
  PathPattern pattern(String folder) =>
      PathPattern.parse('/v1.0/drives/b!d_1/items/$folder:/{name}:/content')!;
  RuleName named(String name) => RuleName.parse(name)!;
  WebPath path(String raw) => WebPath.parse(raw)!;
  const refusesToReplace = '%40microsoft.graph.conflictBehavior=fail';

  GrantToCreateFromBuiltFile grantIn(
    String folder, {
    Origin? origin,
    Account? account,
    RefusesOverwriteBy? refusesOverwriteBy,
  }) => GrantToCreateFromBuiltFile.of(
    origin: origin ?? graph,
    patterns: [pattern(folder)],
    account: account ?? writer,
    sendsBuiltFile: sends,
    keeps: keeps,
    refusesOverwriteBy: refusesOverwriteBy ?? refuses,
  )!;

  Rule createRow(String name, GrantToCreateFromBuiltFile grant) =>
      MayCreateFromBuiltFile(
        name: named(name),
        where: const Anywhere(),
        grant: grant,
        needsFirst: const NeedsNothingFirst(),
      );

  test("a pinned option's name is spelled one way only", () {
    final grant = grantIn(
      '01W',
      refusesOverwriteBy: RefusesOverwriteBy(
        QueryOptionName.parse(r'$conflict')!,
        QueryOptionWord.parse('fail')!,
      ),
    );
    const at = '/v1.0/drives/b!d_1/items/01W:/Q3.docx:/content';
    expect(grant.covers(graph, path('$at?\$conflict=fail')), isTrue);
    expect(grant.covers(graph, path('$at?%24conflict=fail')), isFalse);
  });

  RulesTable? table(List<Rule> rules) => RulesTable.of(
    askWhetherToGoOn: AskWhetherToGoOnText.parse(
      "We've gone {rounds} rounds without a person. Should we keep going?",
    )!,
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    people: PersonAccounts.of(const {}),
    rules: rules,
  );

  final rules = RulesVersion(
    entry,
    table([
      createRow('writes-reports', grantIn('01W')),
      MayMakeWebRequests(
        name: named('any-graph-request'),
        where: const Anywhere(),
        grant: GrantToMakeWebRequests(
          ToAddressesUnder(
            AddressPrefix.of(graph, PathPrefix.parse('/v1.0/drives/')!),
          ),
          GoesAsAccount(writer),
          keeps: const KeepsWholeBody(),
        ),
        needsFirst: const NeedsNothingFirst(),
      ),
    ])!,
  );

  const report = '/v1.0/drives/b!d_1/items/01W:/Q3.docx:/content';

  group('createFromBuiltFileGrantFor', () {
    ({
      RuleName row,
      EntryId version,
      Account account,
      SendsBuiltFile sendsBuiltFile,
      KeepsJsonFields keeps,
    })?
    lookUp(
      String raw, {
      Origin? site,
      ChangingMethod method = ChangingMethod.put,
    }) => rules
        .createFromBuiltFileGrantFor(
          site ?? graph,
          path(raw),
          method: method,
          at: null,
        )
        .now;

    test("answers with the row's account, cap and keeps", () {
      final found = lookUp('$report?$refusesToReplace')!;
      expect(found.row, named('writes-reports'));
      expect(found.version, entry);
      expect(found.account, writer);
      expect(found.sendsBuiltFile, sends);
      expect(found.keeps, keeps);
    });

    test('refuses a path that does not refuse to overwrite', () {
      expect(lookUp(report), isNull);
      expect(
        lookUp('$report?%40microsoft.graph.conflictBehavior=replace'),
        isNull,
      );
      expect(
        lookUp(
          '$report?$refusesToReplace&%40microsoft.graph.conflictBehavior=replace',
        ),
        isNull,
      );
    });

    test('refuses an invisible mark before the option or its word', () {
      const mark = '%EF%BB%BF';
      const option = '%40microsoft.graph.conflictBehavior';
      expect(lookUp('$report?$option=fail'), isNotNull);
      for (final query in [
        '$mark$option=fail',
        '$option=${mark}fail',
        '$option=fail$mark',
        '$mark$mark$option=fail',
      ]) {
        final raw = '$report?$query';
        expect(WebPath.parse(raw), isNotNull, reason: 'it can be sent: $raw');
        expect(lookUp(raw), isNull, reason: raw);
      }
    });

    test('refuses another site, folder or depth', () {
      expect(lookUp('$report?$refusesToReplace', site: other), isNull);
      expect(
        lookUp(
          '/v1.0/drives/b!d_1/items/01X:/Q3.docx:/content?$refusesToReplace',
        ),
        isNull,
      );
      expect(
        lookUp(
          '/v1.0/drives/b!d_1/items/01W:/a/Q3.docx:/content?$refusesToReplace',
        ),
        isNull,
      );
    });

    test('refuses a colon the pattern writes, spelled escaped', () {
      for (final raw in [
        '/v1.0/drives/b!d_1/items/01W%3A/Q3.docx%3A/content',
        '/v1.0/drives/b!d_1/items/01W:/Q3.docx%3A/content',
        '/v1.0/drives/b!d_1/items/01W%3A/Q3.docx:/content',
      ]) {
        expect(lookUp('$raw?$refusesToReplace'), isNull, reason: raw);
      }
    });

    test('never takes the pinned word spelled any other way', () {
      const option = '%40microsoft.graph.conflictBehavior';
      // An escaped letter is no path at all, so no site sees it.
      for (final escaped in ['%66ail', 'f%61il']) {
        expect(WebPath.parse('$report?$option=$escaped'), isNull);
      }
      for (final other in ['FAIL', 'fail%20', 'fail,replace']) {
        expect(lookUp('$report?$option=$other'), isNull, reason: other);
      }
    });

    test('is the only lookup that answers from the row', () {
      expect(
        rules
            .fetchGrantFor(
              graph,
              path('$report?$refusesToReplace'),
              GoesAsAccount(writer),
              at: null,
            )
            .now,
        isNull,
      );
      // A web-request row reaching the same path answers a plain PUT, never
      // from the create row, and web_request refuses it a built body.
      final plain = rules
          .webRequestsGrantForMethod(
            graph,
            path('$report?$refusesToReplace'),
            GoesAsAccount(writer),
            method: ChangingMethod.put,
            at: null,
          )
          .now!;
      expect(plain.row, named('any-graph-request'));
    });

    test('answers only a PUT', () {
      for (final method in [
        ChangingMethod.post,
        ChangingMethod.patch,
        ChangingMethod.delete,
      ]) {
        expect(
          lookUp('$report?$refusesToReplace', method: method),
          isNull,
          reason: method.name,
        );
      }
    });
  });

  group('two create rows', () {
    test('sharing a path are refused, whoever they go as', () {
      expect(
        table([
          createRow('a', grantIn('01W')),
          createRow('b', grantIn('01W', account: otherWriter)),
        ]),
        isNull,
      );
    });

    test('on different folders or sites are allowed', () {
      expect(
        table([
          createRow('a', grantIn('01W')),
          createRow('b', grantIn('01X')),
          createRow('c', grantIn('01W', origin: other)),
        ]),
        isNotNull,
      );
    });

    test('pinning different options share no path', () {
      final elsewhere = RefusesOverwriteBy(
        QueryOptionName.parse('@example.ifNoneMatch')!,
        QueryOptionWord.parse('star')!,
      );
      expect(
        table([
          createRow('a', grantIn('01W')),
          createRow('b', grantIn('01W', refusesOverwriteBy: elsewhere)),
        ]),
        isNotNull,
      );
    });
  });

  group('GrantToCreateFromBuiltFile.of', () {
    GrantToCreateFromBuiltFile? build({
      List<PathPattern>? patterns,
      KeepsJsonFields? keepsFields,
      SendsBuiltFile? sending,
    }) => GrantToCreateFromBuiltFile.of(
      origin: graph,
      patterns: patterns ?? [pattern('01W')],
      account: writer,
      sendsBuiltFile: sending ?? sends,
      keeps: keepsFields ?? keeps,
      refusesOverwriteBy: refuses,
    );

    test('refuses every method but PUT', () {
      for (final method in ChangingMethod.values) {
        expect(
          build(sending: SendsBuiltFile.upTo(1000, method: method)),
          method == ChangingMethod.put ? isNotNull : isNull,
          reason: method.name,
        );
      }
    });

    test('refuses keeping whether there are more pages', () {
      expect(
        build(
          keepsFields: KeepsJsonFields(
            keeps.fields,
            keepsWhetherMorePages: true,
          ),
        ),
        isNull,
      );
    });

    test('refuses no pattern, or one naming the pinned option', () {
      expect(build(patterns: const []), isNull);
      expect(
        build(
          patterns: [
            PathPattern.parse(
              '/v1.0/drives/b!d_1/items/01W:/{name}:/content',
              queryOptions: {
                conflict: QueryOptionRule.of(QueryOptionPresence.mayCarry, [
                  QueryOptionWord.parse('replace')!,
                ])!,
              },
            )!,
          ],
        ),
        isNull,
      );
    });
  });

  group('a create row on the wire', () {
    Map<String, Object?> object(Object? value) => switch (value) {
      final Map<String, Object?> map => map,
      _ => fail('$value is not a JSON object'),
    };

    Map<String, Object?> plain(Object value) =>
        object(jsonDecode(jsonEncode(value)));

    RulesTable withRow(Map<String, Object?> row) => RulesTable.fromJson(
      JsonObject.decode(
        jsonEncode({
          ...plain(table(const [])!.toJson()),
          'rules': [row],
        }),
      ),
    );

    Map<String, Object?> createRowJson() =>
        plain(rules.rules.rules.first.toJson());

    Map<String, Object?> grantOf(Map<String, Object?> row) =>
        object(object(row['allows'])['grant']);

    test('reads back as it was written', () {
      final back = withRow(createRowJson());
      expect(back.rules.single, isA<MayCreateFromBuiltFile>());
      expect(
        (back.rules.single as MayCreateFromBuiltFile).grant,
        grantIn('01W'),
      );
    });

    test('writes the patterns as written, without the pinned option', () {
      final grant = grantOf(createRowJson());
      expect(grant['refusesOverwriteBy'], {
        'option': '@microsoft.graph.conflictBehavior',
        'word': 'fail',
      });
      expect(grant['patterns'], [
        {
          'path': '/v1.0/drives/b!d_1/items/01W:/{name}:/content',
          'queryOptions': <Object?>[],
        },
      ]);
      expect(grant['sendsBuiltFile'], {
        'mostBytes': 4 * 1024 * 1024,
        'method': 'put',
      });
    });

    test('refuses each way a grant could be wrong', () {
      // Each change, and what its refusal must name, so none passes for a
      // reason other than the one it is about.
      final bad = <String, (void Function(Map<String, Object?>), String)>{
        'no refusesOverwriteBy': (
          (g) => g.remove('refusesOverwriteBy'),
          'grant.refusesOverwriteBy',
        ),
        'a word that is not letters': (
          (g) => g['refusesOverwriteBy'] = {'option': '@a.b', 'word': 'f l'},
          'refusesOverwriteBy.word` is not a word',
        ),
        'an option that is no option name': (
          (g) => g['refusesOverwriteBy'] = {'option': 'a b', 'word': 'fail'},
          'refusesOverwriteBy.option` is not a query option name',
        ),
        'a pattern naming the pinned option': (
          (g) => g['patterns'] = [
            {
              'path': '/v1.0/drives/b!d_1/items/01W:/{name}:/content',
              'queryOptions': [
                {
                  'name': '@microsoft.graph.conflictBehavior',
                  'presence': 'mustCarry',
                  'wordsFrom': ['fail'],
                },
              ],
            },
          ],
          'patterns[0].queryOptions` is not free of the option '
              'refusesOverwriteBy pins, in every case',
        ),
        'a pattern naming the pinned option in another case': (
          (g) => g['patterns'] = [
            {
              'path': '/v1.0/drives/b!d_1/items/01W:/{name}:/content',
              'queryOptions': [
                {
                  'name': '@Microsoft.Graph.CONFLICTBEHAVIOR',
                  'presence': 'mayCarry',
                  'wordsFrom': ['replace'],
                },
              ],
            },
          ],
          'patterns[0].queryOptions` is not free of the option '
              'refusesOverwriteBy pins, in every case',
        ),
        'a pattern spelled with an escape': (
          (g) => g['patterns'] = [
            {
              'path': '/v1.0/drives/b!d_1/items/01W%3A/{name}:/content',
              'queryOptions': <Object?>[],
            },
          ],
          'patterns[0].path` is not spelled with no literal or suffix escaped',
        ),
        'no pattern': (
          (g) => g['patterns'] = <Object?>[],
          'patterns` is not a list of at least one pattern',
        ),
        'no cap on the built file': (
          (g) => g.remove('sendsBuiltFile'),
          'grant.sendsBuiltFile',
        ),
        'a cap of nothing': (
          (g) => g['sendsBuiltFile'] = {'mostBytes': 0, 'method': 'put'},
          'sendsBuiltFile.mostBytes` is not a whole number from 1',
        ),
        'a cap past the largest': (
          (g) => g['sendsBuiltFile'] = {
            'mostBytes': 16 * 1024 * 1024 + 1,
            'method': 'put',
          },
          'sendsBuiltFile.mostBytes` is not a whole number from 1',
        ),
        'no method': (
          (g) => g['sendsBuiltFile'] = {'mostBytes': 1000},
          'sendsBuiltFile.method',
        ),
        for (final method in ['post', 'patch', 'delete'])
          'a file sent by $method': (
            (g) => g['sendsBuiltFile'] = {'mostBytes': 1000, 'method': method},
            'sendsBuiltFile.method` is not "put", the only method a site '
                'creates by yet',
          ),
        'a method that changes nothing': (
          (g) => g['sendsBuiltFile'] = {'mostBytes': 1000, 'method': 'get'},
          'sendsBuiltFile.method',
        ),
        'a builder, which a create row no longer names': (
          (g) => g['buildsBody'] = <String, Object?>{},
          'grant{',
        ),
        'the whole answer kept': (
          (g) => g['keeps'] = {'rule': 'wholeBody'},
          'keeps` is not jsonFields without morePages',
        ),
        'whether more pages kept': (
          (g) => object(g['keeps'])['morePages'] = true,
          'keeps` is not jsonFields without morePages',
        ),
        'a goesAs in place of an account': (
          (g) => g
            ..remove('account')
            ..['goesAs'] = {'kind': 'nobody'},
          'grant{',
        ),
        'a key it does not know': ((g) => g['redirects'] = true, 'grant{'),
      };
      for (final MapEntry(key: why, value: (change, names)) in bad.entries) {
        final row = createRowJson();
        change(grantOf(row));
        expect(
          () => withRow(row),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(names),
            ),
          ),
          reason: why,
        );
      }
    });
  });
}
