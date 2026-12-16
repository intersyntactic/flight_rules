import 'package:checked_json/checked_json.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';

import 'read_strictly.dart';

/// What [read] reads from an object at [field], a field of the wrong shape
/// named by its dotted path from [field]: checked_json names it by its key
/// alone.
T atField<T>(String field, T Function() read) {
  try {
    return read();
  } on JsonFieldException catch (e) {
    throw refused(
      e.path.isEmpty ? field : '$field.${e.path}',
      'not ${e.wanted}',
    );
  }
}

/// [json] as an object at [field], for a value a codec hands over
/// undecoded.
JsonObject objectAt(String field, Object? json) =>
    JsonObject.parse(json) ?? (throw refused(field, 'not an object'));

/// Throws when one of [keys] is written as null in [json]: a reader can't
/// tell it from an absent key, so the writer never writes one. Only [keys]
/// are looked at, so a refusal only ever names a key this package wrote.
void noNulls(String field, JsonObject json, Set<String> keys) {
  for (final key in keys) {
    if (json.has(key) && json.raw(key) == null) {
      throw refused('$field.$key', 'null');
    }
  }
}

/// Throws unless every key of [json] is one of [keys].
void exactlyKeys(String field, JsonObject json, Set<String> keys) {
  final unexpected = json.keys.where((k) => !keys.contains(k));
  if (unexpected.isNotEmpty) {
    throw refused(field, 'carries a key not expected here');
  }
}

/// [fromJson] as a reader whose refusals name the field it read, as a plain
/// [FormatException]. A value that carries its route is refused on that
/// route, which already names [field].
T Function(Object? json, String field) namingField<T>(
  T Function(Object? json) fromJson,
) => (json, field) {
  try {
    return fromJson(json);
  } on JsonFieldException catch (e) {
    final routed = json is JsonValue && !json.path.isEmpty;
    throw refused(
      routed
          ? '${e.path}'
          : e.path.isEmpty
          ? field
          : '$field.${e.path}',
      'not ${e.wanted}',
    );
  } on FormatException catch (e) {
    throw refused(field, e.message);
  }
};

/// [json] as an origin, refused under [field].
Origin decodeOriginAt(Object? json, String field) =>
    namingField((j) => decodeOrigin(JsonValue.parse(j)))(json, field);

/// [fromJson], which reads a [JsonValue], as a reader of a plain decoded
/// value; one that is not JSON is a [JsonFieldException] at its root.
T Function(Object? json) fromPlain<T>(T Function(JsonValue json) fromJson) =>
    (json) => fromJson(JsonValue.parse(json));

/// One case of a sealed type as the logbook names it: its [name] is the
/// wire key, and a [bare] case is written as that word alone, carrying
/// nothing.
abstract interface class WireCase implements Enum {
  bool get bare;
}

/// The one case of [cases] that [raw] names, a bare word or an object with
/// exactly one key, and that key's value; a [FormatException] naming
/// [field] otherwise. A path is only ever built from a case in [cases], so
/// no refusal repeats what was read.
(C, Object?) soleCase<C extends WireCase>(
  Object? raw,
  String field,
  List<C> cases,
) {
  final byName = cases.asNameMap();
  if (raw is String) {
    return switch (byName[raw]) {
      final C c when c.bare => (c, null),
      _ => throw refused(field, 'not a case'),
    };
  }
  final object = objectAt(field, raw);
  if (object.keys.length != 1) {
    throw refused(field, 'not one case');
  }
  return switch (byName[object.keys.single]) {
    null => throw refused(field, 'not a case'),
    // A bare case carries nothing, so as an object its value would be
    // dropped on reading.
    final C c when c.bare => throw refused(
      '$field.${c.name}',
      'carries no value, so is a bare word',
    ),
    final C c => (c, object.raw(c.name)),
  };
}
