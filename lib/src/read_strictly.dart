import 'package:checked_json/checked_json.dart';

/// The one way this package refuses what it reads: [field], the path to the
/// part, and [what] is wrong with it. It is never given the value or key it
/// refused, since a message reaches logs and either could be a token.
/// [field] is built only from this package's own key names and list
/// positions.
FormatException refused(String field, String what) =>
    FormatException('$field: $what');

/// The value of [values] named [name], or a refusal naming [field] and every
/// name it could have been.
T oneOf<T extends Enum>(List<T> values, String name, String field) =>
    values.asNameMap()[name] ??
    (throw refused(
      field,
      'not one of ${values.map((v) => v.name).join(', ')}',
    ));

/// [json], refused naming [field] unless every key is one of [keys]. For a
/// reader whose object must never be skimmed: a key it skipped could be one
/// that restricts.
JsonObject exactly(String field, JsonObject json, Set<String> keys) {
  if (json.keys.any((key) => !keys.contains(key))) {
    throw refused(
      field,
      'a key it does not know; it takes only ${keys.join(', ')}',
    );
  }
  return json;
}
