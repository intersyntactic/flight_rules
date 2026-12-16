import 'dart:convert';

import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_shapes/is_shapes.dart' show EntryId;
import 'package:is_sign_in_vocabulary/is_sign_in_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  final graph = Origin.parse('https://graph.microsoft.com')!;
  Object? roundTrip(Object? json) => jsonDecode(jsonEncode(json));

  group('a web fetch', () {
    final fetch = WebFetch(
      graph,
      path: WebPath.parse('/v1.0/me')!,
      signIn: SignIn.parse('graph-reader')!,
      keep: BodyToKeep.text,
    );

    test('reads back as written', () {
      final json = roundTrip(fetch.toJson());
      expect(jsonEncode(WebFetch.fromJson(json).toJson()), jsonEncode(json));
    });

    test('is refused with a key it does not know, naming the field', () {
      final json = {
        ...(roundTrip(fetch.toJson())! as Map<String, Object?>),
        'body': 'x',
      }; // cast-ok: a map literal just encoded
      expect(
        () => WebFetch.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('fetch'),
          ),
        ),
      );
    });
  });

  group('changing requests', () {
    test('are none and never a GET', () {
      expect(ChangingRequests.of([]), isNull);
      expect(
        ChangingRequests.of([
          ProposedRequest.get(graph, keep: BodyToKeep.text),
        ]),
        isNull,
      );
      expect(
        () => ChangingRequests.fromJson(<Object?>[]),
        throwsFormatException,
      );
    });
  });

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
