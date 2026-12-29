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

/// How many messages one reply may be split into: [NoReplyLimit] or
/// [AtMostMessages].
sealed class ReplyLength {
  const ReplyLength();

  /// [json] as a rules file writes it: the bare word `noLimit`, or a whole
  /// number of messages.
  static ReplyLength fromJson(JsonValue json) {
    const wanted = WantedPhrase('"noLimit", nor a whole number from 1');
    return switch (wordOrNull(json, _LengthWord.values, wanted)) {
      _LengthWord.noLimit => const NoReplyLimit(),
      null when json is JsonNumber =>
        AtMostMessages.of(json.asInteger()) ??
            (throw JsonFieldException.at(json.path, wanted)),
      null => throw JsonFieldException.at(json.path, wanted),
    };
  }

  Object toJson();
}

enum _LengthWord { noLimit }

/// The rules set no limit. A shape's own `maxRequestsPerPost` still holds.
final class NoReplyLimit extends ReplyLength {
  const NoReplyLimit();

  @override
  bool operator ==(Object other) => other is NoReplyLimit;

  @override
  int get hashCode => (NoReplyLimit).hashCode;

  @override
  Object toJson() => _LengthWord.noLimit.name;
}

/// At most [messages]. A shape's own `maxRequestsPerPost` holds as well.
final class AtMostMessages extends ReplyLength {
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
