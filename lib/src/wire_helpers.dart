import 'package:checked_json/checked_json.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';

/// What [read] reads from an object at [field], a field of the wrong shape
/// named by its dotted path from [field]: checked_json names it by its key
/// alone.
T at<T>(String field, T Function() read) {
  try {
    return read();
  } on JsonFieldException catch (e) {
    throw FormatException(
      '${e.path.isEmpty ? field : '$field.${e.path}'}: not ${e.wanted}',
    );
  }
}

/// [json] as an object at [field], for a value a codec hands over
/// undecoded.
JsonObject objectAt(String field, Object? json) =>
    JsonObject.parse(json) ?? (throw FormatException('$field: not an object'));

/// Throws when one of [keys] is written as null in [json]: a reader can't
/// tell it from an absent key, so the writer never writes one. Only [keys]
/// are looked at, so a refusal only ever names a key this package wrote.
void noNulls(String field, JsonObject json, Set<String> keys) {
  for (final key in keys) {
    if (json.has(key) && json.raw(key) == null) {
      throw FormatException('$field.$key: null');
    }
  }
}

/// Throws unless every key of [json] is one of [keys].
void exactlyKeys(String field, JsonObject json, Set<String> keys) {
  final unexpected = json.keys.where((k) => !keys.contains(k));
  if (unexpected.isNotEmpty) {
    throw FormatException('$field: carries a key not expected here');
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
    throw FormatException(
      '${routed
          ? e.path
          : e.path.isEmpty
          ? field
          : '$field.${e.path}'}: not ${e.wanted}',
    );
  } on FormatException catch (e) {
    throw FormatException('$field: ${e.message}');
  }
};

/// [json] as an origin, refused under [field].
Origin decodeOriginAt(Object? json, String field) =>
    namingField((j) => decodeOrigin(JsonValue.parse(j)))(json, field);

/// [fromJson], which reads a [JsonValue], as a reader of a plain decoded
/// value; one that is not JSON is a [JsonFieldException] at its root.
T Function(Object? json) fromPlain<T>(T Function(JsonValue json) fromJson) =>
    (json) => fromJson(JsonValue.parse(json));
