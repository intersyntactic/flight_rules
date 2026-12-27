import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show ProgramName;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_tool_definition_vocabulary/is_tool_definition_vocabulary.dart'
    show ActionName, Input, OneActionTool, ProposalCheck, ToolName;
import 'package:is_tool_expression_vocabulary/is_tool_expression_vocabulary.dart'
    show Literal, Text;
import 'package:test/test.dart';

import 'one_action_tools.dart';

const askWhetherToGoOnWords =
    "We've gone {rounds} rounds without a person. Should we keep going?";
final askWhetherToGoOn = AskWhetherToGoOnText.parse(askWhetherToGoOnWords)!;

VouchedJsonValue vouched(JsonObject json) =>
    VouchedJsonValue.notWrittenBySender(json);

void main() {
  final git = ProgramName.parse('git')!;
  final pandoc = ProgramName.parse('pandoc')!;
  OneActionTool tool(
    String name, {
    String path = '/v1.0/drives/d/items/F/children',
  }) => graphFetchTool(name, path: path);
  final readReport = tool('read_report', path: '/v1.0/drives/d/items/F/report');
  final listFolder = tool('list_folder');
  TrajectoryMakeup? makeup({
    Iterable<ProgramName> mayRun = const [],
    Iterable<ProgramName> needs = const [],
    Iterable<OneActionTool> tools = const [],
  }) => TrajectoryMakeup.of(
    programsNetwork: ProgramsNetwork.noNetworkOfTheirOwn,
    programsItMayRun: mayRun,
    programsItNeeds: needs,
    givenTools: tools,
  );
  final rules = makeup(
    mayRun: [git, pandoc],
    needs: [git],
    tools: [readReport, listFolder],
  )!;

  test('a makeup reads back as it was written', () {
    final back = TrajectoryMakeup.fromJson(
      check: ProposalCheck.none,
      vouched(JsonObject.decode(jsonEncode(rules.toJson()))),
    );
    expect(back.programsNetwork, ProgramsNetwork.noNetworkOfTheirOwn);
    expect(back.programsItMayRun, rules.programsItMayRun);
    expect(back.programsItMayRun, isA<ListedPrograms>());
    expect([git, pandoc].every(back.allowsProgram), isTrue);
    expect(back.programsItNeeds, {git});
    expect(back.givenTools.keys, [
      ToolName.of('read_report'),
      ToolName.of('list_folder'),
    ]);
    expect(
      jsonEncode(back.givenTools[ToolName.of('read_report')]!.toJson()),
      jsonEncode(readReport.toJson()),
    );
  });

  final markdownToDocx = ProgramName.parse('markdown_to_docx')!;
  final writeDocx = OneActionTool.run(
    name: ToolName.of('write_docx'),
    description: 'Writes a Word document from Markdown.',
    input: Input.none,
    program: markdownToDocx,
    actionInput: Literal(Text('# Q3')),
  );

  group('a run tool whose program the makeup may not run', () {
    test('is refused when the makeup is made', () {
      expect(makeup(mayRun: [git], tools: [listFolder, writeDocx]), isNull);
    });

    test('is allowed when the makeup may run any program', () {
      expect(
        TrajectoryMakeup.runningAnyProgram(
          programsNetwork: ProgramsNetwork.noNetworkOfTheirOwn,
          programsItNeeds: const [],
          givenTools: [writeDocx],
        ),
        isNotNull,
      );
    });

    test('is refused when read, naming the tool', () {
      final wire = makeup(
        mayRun: [git, markdownToDocx],
        tools: [listFolder, writeDocx],
      )!.toJson().asUncheckedMap();
      final json = {
        ...wire,
        'programsItMayRun': ['git'],
      };
      expect(
        () => TrajectoryMakeup.fromJson(
          check: ProposalCheck.none,
          vouched(JsonObject.decode(jsonEncode(json))),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'trajectoryMakeup.givenTools[1]: '
                'runs a program not in programsItMayRun',
          ),
        ),
      );
    });
  });

  test('a makeup giving a run tool reads back, program and all', () {
    final written = makeup(mayRun: [markdownToDocx], tools: [writeDocx])!;
    final back = TrajectoryMakeup.fromJson(
      check: ProposalCheck.none,
      vouched(JsonObject.decode(jsonEncode(written.toJson()))),
    );
    final tool = back.givenTools[ToolName.of('write_docx')]!;
    expect(tool.action, ActionName.parse('run'));
    expect(tool.program, markdownToDocx);
    expect(jsonEncode(tool.toJson()), jsonEncode(writeDocx.toJson()));
  });

  group("each given tool's proposal goes to the check", () {
    final json = JsonObject.decode(jsonEncode(rules.toJson()));

    test('and a tool it refuses refuses the makeup', () {
      expect(
        () => TrajectoryMakeup.fromJson(
          vouched(json),
          check: ProposalCheck((program, input) => false),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'trajectoryMakeup.givenTools[0]: not a one-action tool',
          ),
        ),
      );
    });

    test('which sees each program the tools propose', () {
      final seen = <String>[];
      TrajectoryMakeup.fromJson(
        vouched(json),
        check: ProposalCheck((program, input) {
          seen.add(program.value);
          return true;
        }),
      );
      expect(seen, ['fetch', 'fetch']);
    });
  });

  test(
    'a tool read from a vouched makeup refuses a call by its field name',
    () {
      final noInput =
          '{"additionalProperties":false,"properties":{},"required":[],'
          '"type":"object"}';
      final written = jsonEncode(makeup(tools: [listFolder])!.toJson());
      expect(written, contains(noInput));
      final back = TrajectoryMakeup.fromJson(
        check: ProposalCheck.none,
        vouched(
          JsonObject.decode(
            written.replaceFirst(
              noInput,
              '{"additionalProperties":false,'
              '"properties":{"folder":{"type":"string"}},'
              '"required":["folder"],"type":"object"}',
            ),
          ),
        ),
      );
      expect(
        () => back.givenTools.values.single.argumentsFor(
          JsonObject.decode('{"folder": 3}'),
        ),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.message,
            'message',
            startsWith('`folder`'),
          ),
        ),
      );
    },
  );

  test('the given tools keep the order they are listed in', () {
    final reversed = makeup(tools: [listFolder, readReport])!;
    expect(reversed.givenTools.keys, [
      ToolName.of('list_folder'),
      ToolName.of('read_report'),
    ]);
    expect(
      TrajectoryMakeup.fromJson(
        check: ProposalCheck.none,
        vouched(JsonObject.decode(jsonEncode(reversed.toJson()))),
      ).givenTools.keys,
      [ToolName.of('list_folder'), ToolName.of('read_report')],
    );
  });

  test('no two given tools share a name', () {
    expect(makeup(tools: [readReport, tool('read_report')]), isNull);
    expect(
      () => rules.givenTools[ToolName.of('other')] = readReport,
      throwsA(anything),
    );
  });

  test('a makeup naming a given tool outside a tool name is not read', () {
    final written = jsonEncode(rules.toJson());
    expect(written, contains('"read_report"'));
    expect(
      () => TrajectoryMakeup.fromJson(
        check: ProposalCheck.none,
        vouched(
          JsonObject.decode(
            written.replaceFirst('"read_report"', '"read report"'),
          ),
        ),
      ),
      throwsFormatException,
    );
  });

  test('a trajectory runs only the programs its makeup names', () {
    expect(rules.allowsProgram(git), isTrue);
    expect(rules.allowsProgram(pandoc), isTrue);
    expect(rules.allowsProgram(ProgramName.parse('curl')!), isFalse);
  });

  test('a trajectory never needs a program it may not run', () {
    expect(makeup(mayRun: [git], needs: [git, pandoc]), isNull);
    // Allowing a program it doesn't need is fine.
    expect(makeup(mayRun: [git, pandoc]), isNotNull);
  });

  group('a makeup running any program', () {
    final anything = TrajectoryMakeup.runningAnyProgram(
      programsNetwork: ProgramsNetwork.sharesThisMachinesNetwork,
      programsItNeeds: [git],
      givenTools: [listFolder],
    )!;

    test('runs a program no list names, and may need any', () {
      expect(anything.allowsProgram(ProgramName.parse('curl')!), isTrue);
      expect(anything.programsItNeeds, {git});
    });

    test('is written as the word anyProgram, and reads back', () {
      final json = anything.toJson();
      expect(json.string('programsItMayRun'), 'anyProgram');
      final back = TrajectoryMakeup.fromJson(
        check: ProposalCheck.none,
        vouched(JsonObject.decode(jsonEncode(json))),
      );
      expect(back.programsItMayRun, const AnyProgram());
      expect(jsonEncode(back.toJson()), jsonEncode(json));
    });

    test('is never read from another word', () {
      final good = anything.toJson().asUncheckedMap();
      for (final word in ['any', 'all', 'AnyProgram', '']) {
        expect(
          () => TrajectoryMakeup.fromJson(
            check: ProposalCheck.none,
            vouched(
              JsonObject.decode(
                jsonEncode({...good, 'programsItMayRun': word}),
              ),
            ),
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('trajectoryMakeup.programsItMayRun'),
            ),
          ),
          reason: word,
        );
      }
    });

    test('still has no two given tools of one name', () {
      expect(
        TrajectoryMakeup.runningAnyProgram(
          programsNetwork: ProgramsNetwork.noNetworkOfTheirOwn,
          programsItNeeds: const [],
          givenTools: [listFolder, listFolder],
        ),
        isNull,
      );
    });
  });

  test('a makeup is read strictly', () {
    final good = rules.toJson().asUncheckedMap();
    for (final json in [
      null,
      <String, Object?>{},
      {...good, 'effort': 'high'},
      // What may leave the machine is the live table's, never the makeup's.
      {...good, 'whatMayLeaveThisMachine': <String, Object?>{}},
      {
        ...good,
        'askWhetherToGoOn': askWhetherToGoOnWords,
        'startingModel': {'account': 'claude-team', 'model': 'claude-opus-5-5'},
      },
      {...good}..remove('programsNetwork'),
      {...good, 'programsNetwork': 'visorUp'},
      {...good}..remove('programsItMayRun'),
      {...good}..remove('programsItNeeds'),
      {...good, 'programsItMayRun': 'git'},
      {
        ...good,
        'programsItMayRun': ['git', 'not a program'],
      },
      {
        ...good,
        'programsItNeeds': [null],
      },
      {
        ...good,
        'programsItNeeds': ['git', 'curl'],
      },
      {...good}..remove('givenTools'),
      {...good, 'givenTools': null},
      {
        ...good,
        'givenTools': [null],
      },
      {
        ...good,
        'givenTools': [
          {...readReport.toJson().asUncheckedMap(), 'steps': <Object?>[]},
        ],
      },
      {
        ...good,
        'givenTools': [
          {...readReport.toJson().asUncheckedMap(), 'level': 0},
        ],
      },
      {
        ...good,
        'givenTools': [readReport.toJson(), readReport.toJson()],
      },
    ]) {
      expect(
        () => TrajectoryMakeup.fromJson(
          check: ProposalCheck.none,
          vouched(JsonObject.decode(jsonEncode(json))),
        ),
        throwsFormatException,
        reason: '$json',
      );
    }
  });
}
