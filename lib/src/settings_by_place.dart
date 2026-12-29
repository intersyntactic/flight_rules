import 'package:checked_json/checked_json.dart';

import 'read_strictly.dart';
import 'rules_table.dart'
    show Anywhere, AtTrajectoryAddress, InMission, TrajectoryAddress, Where;

/// Which refusals a conversation is told about.
enum RefusalsTold {
  /// Every refused action.
  everything,

  /// Refused posts and model calls: those after which no reply comes.
  replies,

  /// None.
  nothing;

  /// [json] as a rules file writes it: one of the names.
  static RefusalsTold fromJson(JsonValue json) => json.asParsed(
    (word) => values.asNameMap()[word],
    const WantedPhrase('"everything", "replies" or "nothing"'),
  );
}

/// How many messages of one kind may go out: [NoMessageLimit] or
/// [AtMostMessages].
sealed class MessageLimit {
  const MessageLimit();

  /// [json] as a rules file writes it: the bare word `noLimit`, or a whole
  /// number of messages.
  static MessageLimit fromJson(JsonValue json) {
    const wanted = WantedPhrase('"noLimit", nor a whole number from 1');
    return switch (wordOrNull(json, _LimitWord.values, wanted)) {
      _LimitWord.noLimit => const NoMessageLimit(),
      null when json is JsonNumber =>
        AtMostMessages.of(json.asInteger()) ??
            (throw JsonFieldException.at(json.path, wanted)),
      null => throw JsonFieldException.at(json.path, wanted),
    };
  }

  Object toJson();
}

enum _LimitWord { noLimit }

/// The rules set no limit.
final class NoMessageLimit extends MessageLimit {
  const NoMessageLimit();

  @override
  bool operator ==(Object other) => other is NoMessageLimit;

  @override
  int get hashCode => (NoMessageLimit).hashCode;

  @override
  Object toJson() => _LimitWord.noLimit.name;
}

/// At most [messages].
final class AtMostMessages extends MessageLimit {
  const AtMostMessages._(this.messages);

  /// [messages] as a limit, or null below 1.
  static AtMostMessages? of(int messages) =>
      messages < 1 ? null : AtMostMessages._(messages);

  final int messages;

  @override
  bool operator ==(Object other) =>
      other is AtMostMessages && other.messages == messages;

  @override
  int get hashCode => messages.hashCode;

  @override
  Object toJson() => messages;
}

/// The setting [byPlace] gives a trajectory at [at], or null when no place in
/// it covers one there. The narrowest place wins: the trajectory's own
/// address, then its mission, then anywhere. At most one place of each kind
/// covers a trajectory, so nothing else decides.
S? settingAt<S extends Object>(Map<Where, S> byPlace, TrajectoryAddress? at) {
  S? narrowest;
  var narrowness = -1;
  for (final MapEntry(key: where, value: setting) in byPlace.entries) {
    final its = switch (where) {
      Anywhere() => 0,
      InMission() => 1,
      AtTrajectoryAddress() => 2,
    };
    if (its > narrowness && where.covers(at)) {
      (narrowest, narrowness) = (setting, its);
    }
  }
  return narrowest;
}

/// [entries] read as one setting for each place, each a `where` and [key]. A
/// place listed twice is refused.
Map<Where, S> settingsByPlace<S extends Object>(
  List<JsonObject> entries, {
  required VouchedText key,
  required S Function(JsonObject entry) read,
}) {
  final byPlace = <Where, S>{};
  for (final entry in entries) {
    exactly(entry, [const .constant('where'), key]);
    final where = Where.fromJson(entry.value('where'));
    if (byPlace.containsKey(where)) {
      throw JsonFieldException.at(
        entry.path.named('where'),
        const WantedPhrase('a place no earlier entry has'),
      );
    }
    byPlace[where] = read(entry);
  }
  return byPlace;
}
