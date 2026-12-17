import 'dart:convert';

import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;
import 'package:test/test.dart';

void main() {
  Object? roundTrip(Object? json) => jsonDecode(jsonEncode(json));

  group('a model request entry id', () {
    final id = ModelRequestEntryId(request: EntryId.parse('a' * 64)!);

    test('reads back as written', () {
      final back = ModelRequestEntryId.fromJson(roundTrip(id.toJson()), 'call');
      expect(back.request, id.request);
    });

    test('is refused when its entry is not an entry id', () {
      expect(
        () => ModelRequestEntryId.fromJson({'request': 'nope'}, 'call'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'call.request: not an entry id',
          ),
        ),
      );
    });
  });
}
