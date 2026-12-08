import 'package:is_tool_definition_vocabulary/is_tool_definition_vocabulary.dart'
    show AirlockProgramName, Input, OneActionTool, ToolName;
import 'package:is_tool_expression_vocabulary/is_tool_expression_vocabulary.dart'
    show Expression, Literal, RecordKey, RecordOf, Text;

Expression _text(String s) => Literal(Text(s));

/// A tool [name] that takes no input and fetches [path] from Microsoft Graph
/// as the Teams bot.
OneActionTool graphFetchTool(
  String name, {
  String path = '/v1.0/drives/d/items/F/children',
}) => OneActionTool.of(
  name: ToolName.of(name),
  description: 'Lists the case folder.',
  input: Input.none,
  program: AirlockProgramName.parse('fetch')!,
  programInput: RecordOf(
    entries: {
      RecordKey.of('origin'): _text('https://graph.microsoft.com'),
      RecordKey.of('path'): _text(path),
      RecordKey.of('signIn'): _text('teams-bot'),
      RecordKey.of('keep'): _text('text'),
    },
  ),
);
