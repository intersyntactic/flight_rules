import 'package:checked_json/checked_json.dart';

/// One case of a sealed type as the logbook names it: its [name] is the wire
/// key. A case with a [bareWord] carries nothing, so it is written as that
/// word alone.
abstract interface class WireCase implements Enum {
  /// This case's [name], for a case that carries nothing; null otherwise.
  VouchedText? get bareWord;
}

/// The one case of [cases] that [json] names, a bare word or an object with
/// exactly one key, beside that object, empty for a bare word. A refusal
/// never repeats what was read.
(C, JsonObject) wireCase<C extends WireCase>(JsonValue json, List<C> cases) {
  final byName = cases.asNameMap();
  Never refuse(WantedPhrase wanted) =>
      throw JsonFieldException.at(json.path, wanted);

  if (json is JsonString) {
    return switch (byName[json.value]) {
      final C named when named.bareWord != null => (named, JsonObject.empty),
      _ => refuse(const WantedPhrase('a case that is a word alone')),
    };
  }
  final object = json.asObject();
  if (object.length != 1) {
    refuse(const WantedPhrase('an object with one key, naming its case'));
  }
  final named =
      byName[object.keys.single] ??
      refuse(const WantedPhrase('a case this code knows'));
  // A bare case carries nothing, so as an object its value would be dropped
  // on reading.
  if (named.bareWord case final word?) {
    throw JsonFieldException.at(
      json.path.vouched(word),
      const WantedPhrase('written as a word alone, though it carries no value'),
    );
  }
  return (named, object);
}
