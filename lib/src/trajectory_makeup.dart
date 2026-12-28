import 'package:checked_json/checked_json.dart';
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show ProgramName;
import 'package:is_tool_definition_vocabulary/is_tool_definition_vocabulary.dart'
    show OneActionTool, ProposalCheck, ToolName;

import 'read_strictly.dart';

/// What a trajectory is made of, fixed when it is admitted: whether its
/// programs have a network, the programs it may run and needs, and the
/// tools it is given. What may leave the machine is not here: that is the
/// live rules table's, decided at every action, so a grant taken away
/// reaches trajectories already open.
///
/// Every program in [programsItNeeds] is one in [programsItMayRun], so a
/// trajectory never needs a program it could not run; every program a
/// tool in [givenTools] runs is one in [programsItMayRun], so no tool is
/// offered that could never run; and no two of [givenTools] share a name,
/// so a model's call by name reaches exactly one.
final class TrajectoryMakeup {
  const TrajectoryMakeup._(
    this.programsNetwork,
    this.programsItMayRun,
    this.programsItNeeds,
    this.givenTools,
  );

  /// The makeup, or null when a program in [programsItNeeds], or one a
  /// tool in [givenTools] runs, is not in [programsItMayRun], or two of
  /// [givenTools] share a name.
  static TrajectoryMakeup? of({
    required ProgramsNetwork programsNetwork,
    required Iterable<ProgramName> programsItMayRun,
    required Iterable<ProgramName> programsItNeeds,
    required Iterable<OneActionTool> givenTools,
  }) => _of(
    programsNetwork,
    ListedPrograms._(Set.unmodifiable(programsItMayRun)),
    programsItNeeds,
    givenTools,
  );

  /// A makeup that may run any program, for one person's own box where they
  /// trust the agent with everything; null when two of [givenTools] share a
  /// name.
  static TrajectoryMakeup? runningAnyProgram({
    required ProgramsNetwork programsNetwork,
    required Iterable<ProgramName> programsItNeeds,
    required Iterable<OneActionTool> givenTools,
  }) => _of(programsNetwork, const AnyProgram(), programsItNeeds, givenTools);

  static TrajectoryMakeup? _of(
    ProgramsNetwork programsNetwork,
    ProgramsItMayRun mayRun,
    Iterable<ProgramName> programsItNeeds,
    Iterable<OneActionTool> givenTools,
  ) {
    final needs = Set<ProgramName>.unmodifiable(programsItNeeds);
    final (tools, toolsBreak) = _toolsByName(givenTools);
    return toolsBreak == null &&
            _whyNot(mayRun, needs) == null &&
            _toolRunningUnlisted(mayRun, tools.values) == null
        ? TrajectoryMakeup._(programsNetwork, mayRun, needs, tools)
        : null;
  }

  /// Which part breaks the rules [of] holds the makeup to, by its name
  /// relative to the makeup, and how; null when none does. It names no
  /// program, since a refusal never repeats what it read.
  static ({String part, String what})? _whyNot(
    ProgramsItMayRun mayRun,
    Set<ProgramName> needs,
  ) => needs.every(mayRun.allows)
      ? null
      : (
          part: 'programsItNeeds',
          what: 'names a program not in programsItMayRun',
        );

  /// The place in [tools] of the first that runs a program [mayRun] does
  /// not allow, or null when none does.
  static int? _toolRunningUnlisted(
    ProgramsItMayRun mayRun,
    Iterable<OneActionTool> tools,
  ) {
    for (final (i, tool) in tools.indexed) {
      if (tool.program case final program? when !mayRun.allows(program)) {
        return i;
      }
    }
    return null;
  }

  /// [tools] by name, in the order given, and why they break the rules [of]
  /// holds them to, as [_whyNot] says it, or null when no two share a name.
  static (Map<ToolName, OneActionTool>, ({String part, String what})?)
  _toolsByName(Iterable<OneActionTool> tools) {
    final byName = <ToolName, OneActionTool>{};
    for (final tool in tools) {
      if (byName.containsKey(tool.name)) {
        return (const {}, (part: 'givenTools', what: 'two tools share a name'));
      }
      byName[tool.name] = tool;
    }
    return (Map.unmodifiable(byName), null);
  }

  /// [makeup] read back, strictly: a key it does not know, or a part that
  /// is not what it names, throws a [FormatException] naming the part.
  /// Every key is required.
  ///
  /// [makeup] is the caller's claim that no model wrote any of it, made
  /// where its author is known, such as the verified admission that
  /// carried it: a refusal of a tool's call may then name the fields its
  /// schema declares. This package never makes that claim itself.
  ///
  /// Each given tool's proposal goes to [check], and a tool it refuses is
  /// refused as not a one-action tool; [ProposalCheck.none] is for a
  /// reader that checks each tool itself.
  static TrajectoryMakeup fromJson(
    VouchedJsonValue makeup, {
    required ProposalCheck check,
    String field = 'trajectoryMakeup',
  }) {
    final json = switch (makeup.value) {
      final JsonObject object => object,
      JsonString() ||
      JsonNumber() ||
      JsonBoolean() ||
      JsonNull() ||
      JsonList() => throw refused(field, 'not an object'),
    };
    exactly(field, json, const {
      'programsNetwork',
      'programsItMayRun',
      'programsItNeeds',
      'givenTools',
    });
    final programsNetwork = oneOf(
      ProgramsNetwork.values,
      json.string('programsNetwork'),
      '$field.programsNetwork',
    );
    List<ProgramName> programs(List<Object?> names, String key) => [
      for (final (i, name) in names.indexed)
        (name is String ? ProgramName.parse(name) : null) ??
            (throw refused('$field.$key[$i]', 'not a program name')),
    ];
    final ProgramsItMayRun mayRun = switch (json.raw('programsItMayRun')) {
      final String word
          when oneOf(_ProgramsWord.values, word, '$field.programsItMayRun') ==
              _ProgramsWord.anyProgram =>
        const AnyProgram(),
      _ => ListedPrograms._(
        Set.unmodifiable(
          programs(json.list('programsItMayRun'), 'programsItMayRun'),
        ),
      ),
    };
    final needs = Set<ProgramName>.unmodifiable(
      programs(json.list('programsItNeeds'), 'programsItNeeds'),
    );
    if (_whyNot(mayRun, needs) case (:final part, :final what)?) {
      throw refused('$field.$part', what);
    }
    final (tools, toolsBreak) = _toolsByName([
      for (final (i, tool) in makeup.field('givenTools').elements().indexed)
        OneActionTool.parse(tool, check: check) ??
            (throw refused('$field.givenTools[$i]', 'not a one-action tool')),
    ]);
    if (toolsBreak case (:final part, :final what)?) {
      throw refused('$field.$part', what);
    }
    if (_toolRunningUnlisted(mayRun, tools.values) case final i?) {
      throw refused(
        '$field.givenTools[$i]',
        'runs a program not in programsItMayRun',
      );
    }
    return TrajectoryMakeup._(programsNetwork, mayRun, needs, tools);
  }

  final ProgramsNetwork programsNetwork;

  /// The programs the trajectory may run: [ListedPrograms] by name, or
  /// [AnyProgram].
  final ProgramsItMayRun programsItMayRun;

  /// The programs the trajectory needs: a machine lacking one of them can't
  /// start it.
  final Set<ProgramName> programsItNeeds;

  /// The tools the trajectory is given, by name, in the order listed. A
  /// tool grants nothing: the flight director decides each action it proposes
  /// against the newest rules table, so a tool whose grant is taken away is
  /// still given, and every request it makes is refused.
  final Map<ToolName, OneActionTool> givenTools;

  /// Whether the trajectory may run [program].
  bool allowsProgram(ProgramName program) => programsItMayRun.allows(program);

  JsonObject toJson() => JsonObject.of({
    'programsNetwork': programsNetwork.name,
    'programsItMayRun': switch (programsItMayRun) {
      ListedPrograms(:final names) => [
        for (final program in names) program.toJson(),
      ],
      AnyProgram() => _ProgramsWord.anyProgram.name,
    },
    'programsItNeeds': [
      for (final program in programsItNeeds) program.toJson(),
    ],
    'givenTools': [for (final tool in givenTools.values) tool.toJson()],
  });
}

/// The programs a trajectory may run: [ListedPrograms] or [AnyProgram].
sealed class ProgramsItMayRun {
  const ProgramsItMayRun();

  /// Whether [program] is one of them.
  bool allows(ProgramName program);
}

/// The programs [names] lists. A program the machine lacks may still be
/// listed.
final class ListedPrograms extends ProgramsItMayRun {
  const ListedPrograms._(this.names);

  final Set<ProgramName> names;

  @override
  bool allows(ProgramName program) => names.contains(program);

  @override
  bool operator ==(Object other) =>
      other is ListedPrograms &&
      other.names.length == names.length &&
      other.names.containsAll(names);

  @override
  int get hashCode => Object.hashAllUnordered(names);
}

/// Any program at all: for one person's own box, where they trust the
/// agent with everything. Written as the word `anyProgram`, which a reader
/// that knows only lists refuses rather than reading as none.
final class AnyProgram extends ProgramsItMayRun {
  const AnyProgram();

  @override
  bool allows(ProgramName program) => true;

  @override
  bool operator ==(Object other) => other is AnyProgram;

  @override
  int get hashCode => (AnyProgram).hashCode;
}

/// The words `programsItMayRun` may be written as instead of a list.
enum _ProgramsWord { anyProgram }

/// Whether a trajectory's programs can reach a network themselves. Reading,
/// writing and running a program carry nothing off the machine by
/// themselves; a program leaves only through its own network.
enum ProgramsNetwork {
  /// The suit has no network of its own: a program reaches nothing off
  /// this machine, and only the web driver can.
  noNetworkOfTheirOwn,

  /// The suit shares this machine's network: a program can reach any site
  /// itself. The web grants then limit only the web driver, not the
  /// trajectory.
  sharesThisMachinesNetwork,
}
