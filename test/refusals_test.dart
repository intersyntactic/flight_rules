import 'dart:convert';
import 'dart:io';

import 'package:checked_json/checked_json.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show ProgramName;
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, PersonAccounts, PersonName, RuleName;
import 'package:is_tool_definition_vocabulary/is_tool_definition_vocabulary.dart'
    show OneActionTool, ProposalCheck;
import 'package:test/test.dart';

import 'one_action_tools.dart';

/// A word that is a valid name, key or value wherever it is planted, and
/// that no refusal may repeat.
const secret = 'plantedsecret';

const askWhetherToGoOnWords =
    "We've gone {rounds} rounds without a person. Should we keep going?";
final askWhetherToGoOn = AskWhetherToGoOnText.parse(askWhetherToGoOnWords)!;

VouchedJsonValue vouched(JsonObject json) =>
    VouchedJsonValue.notWrittenBySender(json);

void main() {
  final table = RulesTable.of(
    askWhetherToGoOn: askWhetherToGoOn,
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-sonnet-5-5')!,
    ),
    people: PersonAccounts.of({
      PersonName.parse('hart')!: {ActorId.parse('slack:T01/U9')!},
    }),
    rules: [
      MayChooseCallSettings(
        name: RuleName.parse('anyone-settings')!,
        who: const Anyone(),
        where: const Anywhere(),
        account: Account.parse('claude-team')!,
        models: const AnyModel(),
        effort: const AnyEffort(),
      ),
    ],
  )!;
  final tableJson = table.toJson();
  final row = tableJson.objects('rules').single;

  JsonObject withRows(List<JsonObject> rows) =>
      tableJson.withFields({'rules': rows});

  Matcher refusedWithoutTheSecret = throwsA(
    isA<FormatException>()
        .having((e) => e.message, 'message', isNot(contains(secret)))
        .having((e) => e.source, 'source', isNull),
  );

  group('a rules table refusal never repeats what it refused', () {
    test('an unknown key', () {
      expect(
        () => RulesTable.fromJson(tableJson.withFields({secret: 1})),
        refusedWithoutTheSecret,
      );
      expect(
        () => RulesTable.fromJson(
          withRows([
            row.withFields({secret: 1}),
          ]),
        ),
        refusedWithoutTheSecret,
      );
    });

    test('a word that is none of the words it could be', () {
      expect(
        () => RulesTable.fromJson(tableJson.withFields({'format': secret})),
        refusedWithoutTheSecret,
      );
      expect(
        () => RulesTable.fromJson(
          withRows([
            row.withFields({'where': secret}),
          ]),
        ),
        refusedWithoutTheSecret,
      );
    });

    test('an effort limit it does not know', () {
      final allows = row.object('allows').withFields({
        'effort': {'upTo': secret},
      });
      expect(
        () => RulesTable.fromJson(
          withRows([
            row.withFields({'allows': allows}),
          ]),
        ),
        refusedWithoutTheSecret,
      );
    });

    test('two rows with one name', () {
      final named = row.withFields({'name': secret});
      expect(
        () => RulesTable.fromJson(withRows([named, named])),
        refusedWithoutTheSecret,
      );
    });

    test('a row naming someone not on the list', () {
      expect(
        () => RulesTable.fromJson(
          withRows([
            row.withFields({
              'who': {'person': secret},
            }),
          ]),
        ),
        refusedWithoutTheSecret,
      );
    });

    test('a starting model it cannot read', () {
      expect(
        () => RulesTable.fromJson(
          tableJson.withFields({
            'askWhetherToGoOn': askWhetherToGoOnWords,
            'startingModel': {'account': '$secret!', 'model': secret},
          }),
        ),
        refusedWithoutTheSecret,
      );
    });
  });

  group('a makeup refusal never repeats what it refused', () {
    OneActionTool tool(String name) => graphFetchTool(name);
    final makeup = TrajectoryMakeup.of(
      programsNetwork: ProgramsNetwork.noNetworkOfTheirOwn,
      programsItMayRun: [ProgramName.parse('git')!],
      programsItNeeds: const [],
      givenTools: [tool(secret)],
    )!;
    final makeupJson = JsonObject.decode(jsonEncode(makeup.toJson()));

    test('a program it needs but may not run', () {
      expect(
        () => TrajectoryMakeup.fromJson(
          check: ProposalCheck.none,
          vouched(
            makeupJson.withFields({
              'programsItNeeds': [secret],
            }),
          ),
        ),
        refusedWithoutTheSecret,
      );
    });

    test('a program name it cannot read', () {
      for (final name in ['/bin/$secret', 7]) {
        expect(
          () => TrajectoryMakeup.fromJson(
            check: ProposalCheck.none,
            vouched(
              makeupJson.withFields({
                'programsItMayRun': [name],
              }),
            ),
          ),
          refusedWithoutTheSecret,
        );
      }
    });

    test('two tools with one name', () {
      final given = makeupJson.list('givenTools').single;
      expect(
        () => TrajectoryMakeup.fromJson(
          check: ProposalCheck.none,
          vouched(
            makeupJson.withFields({
              'givenTools': [given, given],
            }),
          ),
        ),
        refusedWithoutTheSecret,
      );
    });
  });

  test('only read_strictly.dart builds a FormatException', () {
    final builders = {
      for (final file in Directory('lib/src').listSync().whereType<File>())
        if (file.path.endsWith('.dart'))
          file.path.split('/').last: 'FormatException('
              .allMatches(file.readAsStringSync())
              .length,
    }..removeWhere((_, count) => count == 0);
    expect(builders, {'read_strictly.dart': 1});
  });
}
