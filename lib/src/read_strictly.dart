import 'package:checked_json/checked_json.dart';

/// Refuses [json] unless every key of it is one of [keys]. For a reader whose
/// object must never be skimmed: a key it skipped could be one that restricts.
/// An unknown key is named by its position, never by its text.
void exactly(JsonObject json, List<VouchedText> keys) {
  for (final (i, key) in json.keys.indexed) {
    if (!keys.any((known) => known.text == key)) {
      throw JsonFieldException.at(
        json.path.position(i),
        WantedPhrase.oneOf(keys),
      );
    }
  }
}

/// The one of [words] that [json] is, or null when [json] is no string. A
/// string that is none of them is refused as not [wanted].
W? wordOrNull<W extends Enum>(
  JsonValue json,
  List<W> words,
  WantedPhrase wanted,
) => json is JsonString
    ? words.asNameMap()[json.value] ??
          (throw JsonFieldException.at(json.path, wanted))
    : null;

/// The one case of [cases] that [json] names, an object with exactly one key,
/// beside that object, or a refusal saying it is not [wanted].
(K, JsonObject) soleCase<K extends Enum>(
  JsonValue json,
  List<K> cases,
  WantedPhrase wanted,
) {
  if (json case final JsonObject object when object.length == 1) {
    if (cases.asNameMap()[object.keys.single] case final named?) {
      return (named, object);
    }
  }
  throw JsonFieldException.at(json.path, wanted);
}
