import 'dart:convert';
import 'dart:io';

import 'package:checked_json/checked_json.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart'
    show ModelAndSignIn, ModelName, ModelSignInName;
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show ProgramName;
import 'package:is_shapes/is_shapes.dart'
    show ActorId, PersonAccounts, PersonName, RuleName;
import 'package:is_sign_in_vocabulary/is_sign_in_vocabulary.dart';
import 'package:is_tool_definition_vocabulary/is_tool_definition_vocabulary.dart'
    show Fetch, Input, OneActionTool, ToolName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

/// A word that is a valid name, key or value wherever it is planted, and
/// that no refusal may repeat.
const secret = 'plantedsecret';

void main() {
  final table = RulesTable.of(
    startingModel: ModelAndSignIn(
      signIn: ModelSignInName.parse('claude-team')!,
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
        signIn: ModelSignInName.parse('claude-team')!,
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
            'startingModel': {'signIn': '$secret!', 'model': secret},
          }),
        ),
        refusedWithoutTheSecret,
      );
    });
  });

  group('a makeup refusal never repeats what it refused', () {
    final graph = Origin.parse('https://graph.microsoft.com')!;
    OneActionTool tool(String name) => OneActionTool.of(
      name: ToolName.of(name),
      description: 'Lists the case folder.',
      input: Input.none,
      action: Fetch(
        graph,
        WebPath.parse('/v1.0/drives/d/items/F/children')!,
        SignIn.parse('teams-bot')!,
      ),
    );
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
          makeupJson.withFields({
            'programsItNeeds': [secret],
          }),
        ),
        refusedWithoutTheSecret,
      );
    });

    test('a program name it cannot read', () {
      for (final name in ['/bin/$secret', 7]) {
        expect(
          () => TrajectoryMakeup.fromJson(
            makeupJson.withFields({
              'programsItMayRun': [name],
            }),
          ),
          refusedWithoutTheSecret,
        );
      }
    });

    test('two tools with one name', () {
      final given = makeupJson.list('givenTools').single;
      expect(
        () => TrajectoryMakeup.fromJson(
          makeupJson.withFields({
            'givenTools': [given, given],
          }),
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
