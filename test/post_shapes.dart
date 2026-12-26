// Post shapes like the ones Slack and WhatsApp declare, read from their JSON
// as a rules table reads them.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';

JsonPath _pathOf(List<Object> steps) => JsonPath([
  for (final step in steps)
    switch (step) {
      final int index => JsonIndex.of(index)!,
      final String key => JsonKey(JsonFieldName.parse(key)!),
      _ => throw ArgumentError.value(step),
    },
]);

/// Slack's shape, with link previews on or off as [unfurlLinks] says, and
/// pinning [pins] (a channel and a thread unless given).
Map<String, Object?> slackShapeJson({
  bool unfurlLinks = false,
  List<String> pins = const ['channel', 'thread_ts'],
}) => {
  'platform': 'slack',
  'address': {
    'base': {'literal': 'https://slack.com/api/'},
    'segments': [
      {'literal': 'chat.postMessage'},
    ],
  },
  'escapeTables': {
    'slack': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
  },
  'templates': {
    'message': {
      'object': {
        for (final pin in pins) pin: {'pinned': pin},
        'text': {
          'text': {'escape': 'slack', 'maxLength': 4000, 'nonEmpty': true},
        },
        'unfurl_links': {'literal': unfurlLinks},
      },
    },
  },
  'body': 'message',
  'maxRequestsPerPost': 3,
  'response': CreationReadingRule.of(
    refusingStatuses: [RefusingStatus.parse(429)!],
    createdAt: _pathOf(['ts']),
  )!.toJson(),
};

/// The WhatsApp Cloud shape whatsapp_business_connector declares, copied
/// from its `whatsAppCloudShapeJson` with link previews off.
Map<String, Object?> whatsAppShapeJson() => {
  'platform': 'whatsapp-business',
  'address': {
    'base': {'literal': 'https://graph.facebook.com/'},
    'segments': [
      {'literal': 'v27.0'},
      {'pinned': 'phone_number_id'},
      {'literal': 'messages'},
    ],
  },
  'escapeTables': {'none': <String, Object?>{}},
  'templates': {
    'message': {
      'object': {
        'messaging_product': {'literal': 'whatsapp'},
        'recipient_type': {'pinned': 'recipient_type'},
        'to': {'pinned': 'to'},
        'type': {'literal': 'text'},
        'text': {
          'object': {
            'body': {
              'text': {'escape': 'none', 'maxLength': 4096, 'nonEmpty': true},
            },
            'preview_url': {'literal': false},
          },
        },
      },
    },
  },
  'body': 'message',
  'maxRequestsPerPost': 10,
  'response': CreationReadingRule.of(
    refusingStatuses: [
      for (final code in const [400, 401, 403, 404, 429])
        RefusingStatus.parse(code)!,
    ],
    createdAt: _pathOf(['messages', 0, 'id']),
  )!.toJson(),
  'footerJoin': '\n\n',
};

PostShape shapeOf(Map<String, Object?> json) =>
    PostShape.fromJson(JsonValue.parse(json));

final slackShape = shapeOf(slackShapeJson());
final slackUnfurlingShape = shapeOf(slackShapeJson(unfurlLinks: true));
final whatsAppShape = shapeOf(whatsAppShapeJson());

PinName pin(String name) => PinName.parse(name)!;

final slackEndpoint = PostEndpoint.of(PlatformName.parse('slack')!, {
  pin('channel'): 'C123',
  pin('thread_ts'): '1700000000.000100',
})!;

final whatsAppEndpoint = PostEndpoint.of(
  PlatformName.parse('whatsapp-business')!,
  {
    pin('phone_number_id'): '106540352242922',
    pin('recipient_type'): 'individual',
    pin('to'): '61400000001',
  },
)!;
