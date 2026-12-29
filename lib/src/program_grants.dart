import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show
        Args,
        FetchedFileStdin,
        NoStdin,
        ProgramName,
        RunTimeLimit,
        StdinSource,
        StdoutRoute,
        StdoutToBuiltFile,
        StdoutToOutcome,
        StdoutToTextWindow,
        TextStdin;
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart'
    show RelativePath;
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show SendsBuiltFile;

import 'read_strictly.dart';

/// A grant to run [program]: with stdin as [stdin] allows, with arguments
/// only [flags], every one of them given once with a whole number in its
/// bounds, in the driver's root folder; its stdout sent as [stdout] says,
/// within [timeLimit] when there is one.
///
/// No argument is free text, so no row can let a program be handed a
/// path: what a program reads comes in on stdin, as a fetched file the
/// rules name by kind, never by place.
final class GrantToRunProgram {
  const GrantToRunProgram._(
    this.program,
    this.stdin,
    this.flags,
    this.stdout,
    this.timeLimit,
  );

  /// The most characters a row may let a run's stdout window hold.
  static const largestTextWindow = 1000000;

  /// The grant, or null when two of [flags] share a name, [stdout] is a
  /// window over [largestTextWindow] characters or a built file over
  /// [SendsBuiltFile.largestCap] bytes, the most any row may send, or
  /// [stdin] is a fetched file and [stdout] the outcome, which would hand
  /// the file's bytes back raw.
  static GrantToRunProgram? of({
    required ProgramName program,
    required StdinRule stdin,
    required Iterable<WholeNumberFlag> flags,
    required StdoutRoute stdout,
    RunTimeLimit? timeLimit,
  }) {
    if (!_withinCaps(stdout) || _returnsFetchedBytes(stdin, stdout)) {
      return null;
    }
    final byName = <FlagName, WholeNumberFlag>{};
    for (final flag in flags) {
      if (byName.containsKey(flag.flag)) return null;
      byName[flag.flag] = flag;
    }
    return GrantToRunProgram._(
      program,
      stdin,
      Map.unmodifiable(byName),
      stdout,
      timeLimit,
    );
  }

  /// [json] read back, strictly, as [GrantToFetch.fromJson] reads its
  /// parts.
  static GrantToRunProgram fromJson(JsonObject json) {
    exactly(json, const [
      .constant('program'),
      .constant('stdin'),
      .constant('flags'),
      .constant('stdout'),
      .constant('timeLimit'),
    ]);
    final program = json.parsed(
      'program',
      ProgramName.parse,
      const WantedPhrase('a program name'),
    );
    final flags = json.decodedList('flags', WholeNumberFlag._fromJson);
    final stdout = StdoutRoute.fromJson(json.value('stdout'));
    if (!_withinCaps(stdout)) {
      throw JsonFieldException.at(
        json.path.named('stdout'),
        const WantedPhrase(
          'at most $largestTextWindow characters, or '
          '${SendsBuiltFile.largestCap} bytes for a built file',
        ),
      );
    }
    final stdin = StdinRule._fromJson(json.object('stdin'));
    if (_returnsFetchedBytes(stdin, stdout)) {
      throw JsonFieldException.at(
        json.path.named('stdout'),
        const WantedPhrase(
          'a textWindow or builtFile, as it must be for a fetched file',
        ),
      );
    }
    return of(
          program: program,
          stdin: stdin,
          flags: flags,
          stdout: stdout,
          timeLimit: json.has('timeLimit')
              ? RunTimeLimit.fromJson(json.value('timeLimit'))
              : null,
        ) ??
        (throw JsonFieldException.at(
          json.path.named('flags'),
          const WantedPhrase('a list naming each flag once'),
        ));
  }

  final ProgramName program;

  /// What the program may be given on stdin.
  final StdinRule stdin;

  /// The flags the program must be given, by name: a run gives every one.
  final Map<FlagName, WholeNumberFlag> flags;

  /// Where the program's stdout goes: the row's to choose, never the
  /// model's.
  final StdoutRoute stdout;

  /// How long the run may take, or null for the driver's own limit. The
  /// driver never lets a run go past its own, so a row can only shorten it.
  final RunTimeLimit? timeLimit;

  /// Whether [args] is a run this grant allows: in the driver's root, with
  /// stdin as [stdin] allows, and each of [flags] given exactly once, as a
  /// flag then its value, in any order, and nothing else.
  ///
  /// A value is read from its text, so a caller that could only give text
  /// is checked the same: digits only, no sign or leading zero, and within
  /// the flag's bounds.
  bool allows(Args args) {
    if (args.inFolder != RelativePath.root) return false;
    if (!stdin.allows(args.stdin)) return false;
    final given = args.args;
    if (given.length != flags.length * 2) return false;
    final seen = <FlagName>{};
    for (var i = 0; i < given.length; i += 2) {
      final flag = switch (FlagName.parse(given[i])) {
        final name? => flags[name],
        null => null,
      };
      if (flag == null || !seen.add(flag.flag)) return false;
      if (!flag.allowsValue(given[i + 1])) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is GrantToRunProgram &&
      other.program == program &&
      other.stdin == stdin &&
      other.flags.length == flags.length &&
      flags.entries.every((e) => other.flags[e.key] == e.value) &&
      _sameRoute(other.stdout, stdout) &&
      other.timeLimit?.seconds == timeLimit?.seconds;

  @override
  int get hashCode => Object.hash(
    program,
    stdin,
    Object.hashAllUnordered(flags.values),
    _routeHash(stdout),
    timeLimit?.seconds,
  );

  JsonObject toJson() => JsonObject.of({
    'program': program.value,
    'stdin': stdin._toJson(),
    'flags': [for (final flag in flags.values) flag._toJson()],
    'stdout': stdout.toJson(),
    if (timeLimit case final limit?) 'timeLimit': limit.toJson(),
  });
}

/// Whether [a] and [b] send stdout the same way, to the same cap, and a
/// built file as the same content type.
/// is_program_request_vocabulary's routes compare by identity.
bool _sameRoute(StdoutRoute a, StdoutRoute b) => switch ((a, b)) {
  (StdoutToOutcome(), StdoutToOutcome()) => true,
  (
    StdoutToBuiltFile(mostBytes: final x, contentType: final xType),
    StdoutToBuiltFile(mostBytes: final y, contentType: final yType),
  ) =>
    x == y && xType == yType,
  (
    StdoutToTextWindow(mostChars: final x),
    StdoutToTextWindow(mostChars: final y),
  ) =>
    x == y,
  (StdoutToOutcome() || StdoutToBuiltFile() || StdoutToTextWindow(), _) =>
    false,
};

/// Whether a run would send a fetched file's bytes to the outcome raw: a
/// fetched file is read back only through a capped window or into a built
/// file, never as a body in the logbook.
bool _returnsFetchedBytes(StdinRule stdin, StdoutRoute stdout) =>
    stdin is TakesFetchedFile && stdout is StdoutToOutcome;

bool _withinCaps(StdoutRoute route) => switch (route) {
  StdoutToOutcome() => true,
  StdoutToBuiltFile(:final mostBytes) => mostBytes <= SendsBuiltFile.largestCap,
  StdoutToTextWindow(:final mostChars) =>
    mostChars <= GrantToRunProgram.largestTextWindow,
};

int _routeHash(StdoutRoute route) => switch (route) {
  StdoutToOutcome() => 0,
  StdoutToBuiltFile(:final mostBytes, :final contentType) => Object.hash(
    1,
    mostBytes,
    contentType,
  ),
  StdoutToTextWindow(:final mostChars) => Object.hash(2, mostChars),
};

/// A flag's name: `--` then lower-case words of letters and digits joined
/// by `-`, such as `--max-chars`.
final class FlagName {
  const FlagName._(this.value);

  /// [raw] as a flag name, or null unless it is one.
  static FlagName? parse(String raw) =>
      _flagName.hasMatch(raw) ? FlagName._(raw) : null;

  final String value;

  @override
  bool operator ==(Object other) => other is FlagName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// A flag a program is given, followed by a whole number from [from] to
/// [to], such as `--max-chars 20000`.
final class WholeNumberFlag {
  const WholeNumberFlag._(this.flag, this.from, this.to);

  /// The largest bound any flag may name.
  static const largestBound = 0x7fffffff;

  /// The flag, or null unless 0 <= [from] <= [to] <= [largestBound].
  static WholeNumberFlag? of(
    FlagName flag, {
    required int from,
    required int to,
  }) => from >= 0 && from <= to && to <= largestBound
      ? WholeNumberFlag._(flag, from, to)
      : null;

  static WholeNumberFlag _fromJson(JsonObject json) {
    exactly(json, const [.constant('flag'), .constant('wholeNumber')]);
    final bounds = json.object('wholeNumber');
    exactly(bounds, const [.constant('from'), .constant('to')]);
    final flag = json.parsed(
      'flag',
      FlagName.parse,
      const WantedPhrase('a --flag'),
    );
    return of(flag, from: bounds.integer('from'), to: bounds.integer('to')) ??
        (throw JsonFieldException.at(
          bounds.path,
          const WantedPhrase('0 <= from <= to <= $largestBound'),
        ));
  }

  final FlagName flag;
  final int from;
  final int to;

  /// Whether [value] is a whole number in bounds, written as digits with no
  /// sign or leading zero.
  bool allowsValue(String value) {
    if (!_wholeNumber.hasMatch(value)) return false;
    final number = int.tryParse(value);
    return number != null && number >= from && number <= to;
  }

  @override
  bool operator ==(Object other) =>
      other is WholeNumberFlag &&
      other.flag == flag &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(flag, from, to);

  JsonObject _toJson() => JsonObject.of({
    'flag': flag.value,
    'wholeNumber': {'from': from, 'to': to},
  });
}

final _flagName = RegExp(r'^--[a-z][a-z0-9]*(-[a-z0-9]+)*$');

/// At most ten digits, so no value parses past what an int holds.
final _wholeNumber = RegExp(r'^(0|[1-9][0-9]{0,9})$');

/// What a program run may be given on stdin: [TakesNoStdin], [TakesText] up
/// to a size, or [TakesFetchedFile], a file the web driver fetched.
sealed class StdinRule {
  const StdinRule();

  static StdinRule _fromJson(JsonObject json) {
    switch (json.oneOf('kind', _StdinRuleKind.values, (kind) => kind.name)) {
      case _StdinRuleKind.none:
        exactly(json, const [.constant('kind')]);
        return const TakesNoStdin();
      case _StdinRuleKind.text:
        exactly(json, const [.constant('kind'), .constant('mostBytes')]);
        return TakesText.upTo(json.integer('mostBytes')) ??
            (throw JsonFieldException.at(
              json.path.named('mostBytes'),
              const WantedPhrase(
                'a whole number from 1 to ${TakesText.largestCap}',
              ),
            ));
      case _StdinRuleKind.fetchedFile:
        exactly(json, const [.constant('kind')]);
        return const TakesFetchedFile();
    }
  }

  /// Whether [source] is stdin this rule allows.
  bool allows(StdinSource source);

  JsonObject _toJson();
}

/// Stdin is closed at once.
final class TakesNoStdin extends StdinRule {
  const TakesNoStdin();

  @override
  bool allows(StdinSource source) => source is NoStdin;

  @override
  bool operator ==(Object other) => other is TakesNoStdin;

  @override
  int get hashCode => (TakesNoStdin).hashCode;

  @override
  JsonObject _toJson() => JsonObject.of({'kind': _StdinRuleKind.none.name});
}

/// Text of at most [mostBytes] in UTF-8.
final class TakesText extends StdinRule {
  const TakesText._(this.mostBytes);

  /// The most bytes any row may let a program be given as text.
  static const largestCap = 1024 * 1024;

  /// The rule, or null unless [mostBytes] is 1 to [largestCap].
  static TakesText? upTo(int mostBytes) =>
      mostBytes >= 1 && mostBytes <= largestCap ? TakesText._(mostBytes) : null;

  final int mostBytes;

  @override
  bool allows(StdinSource source) => switch (source) {
    TextStdin(:final text) => utf8.encode(text).length <= mostBytes,
    NoStdin() || FetchedFileStdin() => false,
  };

  @override
  bool operator ==(Object other) =>
      other is TakesText && other.mostBytes == mostBytes;

  @override
  int get hashCode => mostBytes.hashCode;

  @override
  JsonObject _toJson() =>
      JsonObject.of({'kind': _StdinRuleKind.text.name, 'mostBytes': mostBytes});
}

/// A file the web driver fetched for this trajectory, named by its sha256.
/// The program driver reads it, never the trajectory.
final class TakesFetchedFile extends StdinRule {
  const TakesFetchedFile();

  @override
  bool allows(StdinSource source) => source is FetchedFileStdin;

  @override
  bool operator ==(Object other) => other is TakesFetchedFile;

  @override
  int get hashCode => (TakesFetchedFile).hashCode;

  @override
  JsonObject _toJson() =>
      JsonObject.of({'kind': _StdinRuleKind.fetchedFile.name});
}

/// The tag a [StdinRule] carries on the wire.
enum _StdinRuleKind { none, text, fetchedFile }
