import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_media_type/is_media_type.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, PersonAccounts, RuleName;
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart';
import 'package:test/test.dart';

import 'granted_now.dart';

void main() {
  final entry = EntryId.parse('1'.padLeft(64, '0'))!;
  final docxToText = ProgramName.parse('docx_to_text')!;
  final markdownToDocx = ProgramName.parse('markdown_to_docx')!;
  RuleName named(String name) => RuleName.parse(name)!;
  final docx = MediaType.parse(
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  )!;
  FlagName flagNamed(String name) => FlagName.parse(name)!;

  final readGrant = GrantToRunProgram.of(
    program: docxToText,
    stdin: const TakesFetchedFile(),
    flags: [
      WholeNumberFlag.of(flagNamed('--offset'), from: 0, to: 100000000)!,
      WholeNumberFlag.of(flagNamed('--max-chars'), from: 1, to: 20000)!,
    ],
    stdout: StdoutToTextWindow.upTo(20000)!,
    timeLimit: RunTimeLimit.of(const Duration(seconds: 30)),
  )!;
  final writeGrant = GrantToRunProgram.of(
    program: markdownToDocx,
    stdin: TakesText.upTo(64 * 1024)!,
    flags: const [],
    stdout: StdoutToBuiltFile.upTo(4 * 1024 * 1024, docx)!,
  )!;

  Rule row(String name, GrantToRunProgram grant) => MayRunProgram(
    name: named(name),
    where: const Anywhere(),
    grant: grant,
    needsFirst: const NeedsNothingFirst(),
  );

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
    table([row('reads-docx', readGrant), row('writes-docx', writeGrant)])!,
  );

  final fetched = {'kind': 'fetchedFile', 'sha256': 'ab${'0' * 62}'};

  /// [args] and [stdin] as the flight director reads them off a proposal.
  Args args(List<String> args, {Object? stdin, String? inFolder}) =>
      Args.fromJson(
        JsonValue.decode(
          jsonEncode({
            'args': args,
            'stdin': stdin ?? fetched,
            'inFolder': ?inFolder,
          }),
        ),
      );

  group('runGrantFor', () {
    test("answers a run within the row with its stdout and time limit", () {
      final found = rules
          .runGrantFor(
            docxToText,
            args(['--offset', '0', '--max-chars', '20000']),
            at: null,
          )
          .now!;
      expect(found.row, named('reads-docx'));
      expect(found.version, entry);
      expect(found.timeLimit?.seconds, 30);
      expect(found.stdout, isA<StdoutToTextWindow>());
      expect((found.stdout as StdoutToTextWindow).mostChars, 20000);
      expect(found.stdin, const TakesFetchedFile());
    });

    test('takes the flags in either order', () {
      expect(
        rules
            .runGrantFor(
              docxToText,
              args(['--max-chars', '1', '--offset', '100000000']),
              at: null,
            )
            .now,
        isNotNull,
      );
    });

    test('refuses arguments the row does not spell exactly', () {
      for (final given in [
        <String>[],
        ['--offset', '0'],
        ['--offset', '0', '--max-chars', '20001'],
        ['--offset', '0', '--max-chars', '0'],
        ['--offset', '0', '--offset', '1'],
        ['--offset', '0', '--max-chars', '1', '--extra', '1'],
        ['--offset', '0', '--max-chars', '01'],
        ['--offset', '-1', '--max-chars', '1'],
        ['--offset', '+1', '--max-chars', '1'],
        ['--offset', '1e3', '--max-chars', '1'],
        ['--offset', ' 1', '--max-chars', '1'],
        ['--offset', '0x10', '--max-chars', '1'],
        ['--offset', '99999999999', '--max-chars', '1'],
        ['--offset=0', '--max-chars=1'],
        ['--offset', '0', '--max-chars', '1', '/etc/passwd'],
        ['0', '--offset', '1', '--max-chars'],
      ]) {
        expect(
          rules.runGrantFor(docxToText, args(given), at: null).now,
          isNull,
          reason: '$given',
        );
      }
    });

    test('refuses stdin the row does not allow', () {
      final flags = ['--offset', '0', '--max-chars', '1'];
      expect(
        rules
            .runGrantFor(
              docxToText,
              args(flags, stdin: {'kind': 'text', 'text': 'hi'}),
              at: null,
            )
            .now,
        isNull,
      );
      expect(
        rules
            .runGrantFor(
              docxToText,
              args(flags, stdin: {'kind': 'none'}),
              at: null,
            )
            .now,
        isNull,
      );
      expect(
        rules
            .runGrantFor(
              markdownToDocx,
              args(const [], stdin: {'kind': 'text', 'text': 'é' * 32768}),
              at: null,
            )
            .now,
        isNotNull,
        reason: 'exactly 64 KiB in UTF-8',
      );
      expect(
        rules
            .runGrantFor(
              markdownToDocx,
              args(
                const [],
                stdin: {'kind': 'text', 'text': '${'é' * 32768}a'},
              ),
              at: null,
            )
            .now,
        isNull,
        reason: 'one byte over',
      );
      expect(
        rules.runGrantFor(markdownToDocx, args(const []), at: null).now,
        isNull,
        reason: 'a fetched file where text is allowed',
      );
    });

    test('refuses a run outside the driver root', () {
      expect(
        rules
            .runGrantFor(
              docxToText,
              args(['--offset', '0', '--max-chars', '1'], inFolder: 'sub'),
              at: null,
            )
            .now,
        isNull,
      );
    });

    test('refuses a program no row names', () {
      expect(
        rules
            .runGrantFor(
              ProgramName.parse('sh')!,
              args(const [], stdin: {'kind': 'none'}),
              at: null,
            )
            .now,
        isNull,
      );
    });

    test('has no time limit when the row sets none', () {
      final found = rules
          .runGrantFor(
            markdownToDocx,
            args(const [], stdin: {'kind': 'text', 'text': '# Q3'}),
            at: null,
          )
          .now!;
      expect(found.timeLimit, isNull);
      expect((found.stdout as StdoutToBuiltFile).mostBytes, 4 * 1024 * 1024);
    });
  });

  group('two program rows', () {
    test('naming one program are refused', () {
      expect(table([row('a', readGrant), row('b', readGrant)]), isNull);
    });

    test('naming different programs are allowed', () {
      expect(table([row('a', readGrant), row('b', writeGrant)]), isNotNull);
    });
  });

  group('GrantToRunProgram.of and WholeNumberFlag.of', () {
    test('refuse a flag named twice', () {
      expect(
        GrantToRunProgram.of(
          program: docxToText,
          stdin: const TakesNoStdin(),
          flags: [
            WholeNumberFlag.of(flagNamed('--a'), from: 0, to: 1)!,
            WholeNumberFlag.of(flagNamed('--a'), from: 0, to: 2)!,
          ],
          stdout: const StdoutToOutcome(),
        ),
        isNull,
      );
    });

    test('refuse a flag name that is not --words', () {
      for (final raw in ['-a', 'a', '--', '--A', '--a_b', '--a=b', '--a-']) {
        expect(FlagName.parse(raw), isNull, reason: raw);
      }
      expect(FlagName.parse('--max-chars')?.value, '--max-chars');
    });

    test('refuse bounds out of order or past the largest', () {
      for (final (from, to) in [
        (-1, 1),
        (2, 1),
        (0, WholeNumberFlag.largestBound + 1),
      ]) {
        expect(
          WholeNumberFlag.of(flagNamed('--a'), from: from, to: to),
          isNull,
          reason: '$from $to',
        );
      }
      expect(
        WholeNumberFlag.of(flagNamed('--max-chars'), from: 1, to: 1),
        isNotNull,
      );
    });

    test('refuse a fetched file sent raw to the outcome', () {
      GrantToRunProgram? to(StdoutRoute stdout) => GrantToRunProgram.of(
        program: docxToText,
        stdin: const TakesFetchedFile(),
        flags: const [],
        stdout: stdout,
      );
      expect(to(const StdoutToOutcome()), isNull);
      expect(to(StdoutToTextWindow.upTo(20000)!), isNotNull);
      expect(to(StdoutToBuiltFile.upTo(1024, docx)!), isNotNull);
    });

    test('tell apart built files of different content types', () {
      GrantToRunProgram as(MediaType type) => GrantToRunProgram.of(
        program: markdownToDocx,
        stdin: TakesText.upTo(64 * 1024)!,
        flags: const [],
        stdout: StdoutToBuiltFile.upTo(4 * 1024 * 1024, type)!,
      )!;
      final pdf = MediaType.parse('application/pdf')!;
      expect(as(docx), as(docx));
      expect(as(docx).hashCode, as(docx).hashCode);
      expect(as(docx) == as(pdf), isFalse);
    });

    test('refuse stdout past the largest window or built file', () {
      GrantToRunProgram? to(StdoutRoute stdout) => GrantToRunProgram.of(
        program: docxToText,
        stdin: const TakesNoStdin(),
        flags: const [],
        stdout: stdout,
      );
      final largestWindow = GrantToRunProgram.largestTextWindow;
      expect(to(StdoutToTextWindow.upTo(largestWindow + 1)!), isNull);
      expect(to(StdoutToTextWindow.upTo(largestWindow)!), isNotNull);
      expect(to(StdoutToBuiltFile.upTo(16 * 1024 * 1024 + 1, docx)!), isNull);
      expect(to(StdoutToBuiltFile.upTo(16 * 1024 * 1024, docx)!), isNotNull);
    });
  });

  group('a program row on the wire', () {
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

    Map<String, Object?> readRowJson() =>
        plain(rules.rules.rules.first.toJson());

    Map<String, Object?> grantOf(Map<String, Object?> row) =>
        object(object(row['allows'])['grant']);

    test('reads back as it was written', () {
      for (final rule in rules.rules.rules) {
        final back = withRow(plain(rule.toJson()));
        expect(
          (back.rules.single as MayRunProgram).grant,
          (rule as MayRunProgram).grant,
        );
      }
    });

    test('is written as the README shows', () {
      final grant = grantOf(readRowJson());
      expect(grant['program'], 'docx_to_text');
      expect(grant['stdin'], {'kind': 'fetchedFile'});
      expect(grant['flags'], [
        {
          'flag': '--offset',
          'wholeNumber': {'from': 0, 'to': 100000000},
        },
        {
          'flag': '--max-chars',
          'wholeNumber': {'from': 1, 'to': 20000},
        },
      ]);
      expect(grant['timeLimit'], 30);
      expect(grantOf(plain(rules.rules.rules.last.toJson()))['stdout'], {
        'kind': 'builtFile',
        'mostBytes': 4 * 1024 * 1024,
        'contentType': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      });
      expect(
        grantOf(plain(rules.rules.rules.last.toJson()))
            .containsKey('timeLimit'),
        isFalse,
      );
    });

    test('refuses two rows naming one program, saying so', () {
      final second = {...readRowJson(), 'name': 'reads-docx-again'};
      expect(
        () => RulesTable.fromJson(
          JsonObject.decode(
            jsonEncode({
              ...plain(table(const [])!.toJson()),
              'rules': [readRowJson(), second],
            }),
          ),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('`rules[1]` names the same program as row reads-docx'),
          ),
        ),
      );
    });

    test('refuses each way a grant could be wrong', () {
      final bad = <String, (void Function(Map<String, Object?>), String)>{
        'not a program name': (
          (g) => g['program'] = '',
          'grant.program` is not a program name',
        ),
        'a flag named twice': (
          (g) => g['flags'] = [
            {
              'flag': '--a',
              'wholeNumber': {'from': 0, 'to': 1},
            },
            {
              'flag': '--a',
              'wholeNumber': {'from': 0, 'to': 1},
            },
          ],
          'grant.flags` is not a list naming each flag once',
        ),
        'a flag that is not --words': (
          (g) => g['flags'] = [
            {
              'flag': '-a',
              'wholeNumber': {'from': 0, 'to': 1},
            },
          ],
          'grant.flags[0].flag` is not a --flag',
        ),
        'bounds out of order': (
          (g) => g['flags'] = [
            {
              'flag': '--a',
              'wholeNumber': {'from': 2, 'to': 1},
            },
          ],
          'grant.flags[0].wholeNumber` is not 0 <= from <= to',
        ),
        'a bound that is not a whole number': (
          (g) => g['flags'] = [
            {
              'flag': '--a',
              'wholeNumber': {'from': '0', 'to': 1},
            },
          ],
          'wholeNumber.from` is not an integer',
        ),
        'a free-text argument': (
          (g) => g['flags'] = [
            {'flag': '--path', 'text': true},
          ],
          'grant.flags[0]{1}` is not one of "flag", "wholeNumber"',
        ),
        'a stdin kind it does not know': (
          (g) => g['stdin'] = {'kind': 'path'},
          'grant.stdin.kind',
        ),
        'text stdin with no cap': (
          (g) => g['stdin'] = {'kind': 'text'},
          'grant.stdin.mostBytes` is not an integer',
        ),
        'text stdin over the largest cap': (
          (g) => g['stdin'] = {'kind': 'text', 'mostBytes': 1024 * 1024 + 1},
          'grant.stdin.mostBytes` is not a whole number from 1 to 1048576',
        ),
        'a stdout window over the largest cap': (
          (g) => g['stdout'] = {'kind': 'textWindow', 'mostChars': 1000001},
          'grant.stdout` is not at most 1000000 characters',
        ),
        'a built-file stdout over the largest cap': (
          (g) => g['stdout'] = {
            'kind': 'builtFile',
            'mostBytes': 16 * 1024 * 1024 + 1,
            'contentType': 'text/markdown',
          },
          'grant.stdout` is not at most 1000000 characters',
        ),
        'a built-file stdout naming no content type': (
          (g) => g['stdout'] = {'kind': 'builtFile', 'mostBytes': 1024},
          'contentType',
        ),
        'a built-file stdout naming no media type': (
          (g) => g['stdout'] = {
            'kind': 'builtFile',
            'mostBytes': 1024,
            'contentType': 'docx',
          },
          'contentType',
        ),
        'a fetched file sent to the outcome': (
          (g) => g['stdout'] = {'kind': 'outcome'},
          'grant.stdout` is not a textWindow or builtFile',
        ),
        'a stdout route it does not know': (
          (g) => g['stdout'] = {'kind': 'socket'},
          'stdout',
        ),
        'a time limit of nothing': ((g) => g['timeLimit'] = 0, 'timeLimit'),
        'a key it does not know': (
          (g) => g['inFolder'] = 'sub',
          'grant{1}` is not one of "program"',
        ),
      };
      for (final MapEntry(key: why, value: (change, names)) in bad.entries) {
        final row = readRowJson();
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
