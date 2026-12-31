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
  'driver': 'web-driver',
  'webRequests': {
    'address': {
      'base': {'literal': 'https://slack.com/api/'},
      'segments': [
        {'literal': 'chat.postMessage'},
      ],
    },
    'response': CreationReadingRule.of(
      refusingStatuses: [RefusingStatus.parse(429)!],
      createdAt: _pathOf(['ts']),
    )!.toJson(),
  },
  'post': {
    'body': {
      'object': {
        for (final pin in pins) pin: {'pinned': pin},
        'text': _textPlace,
        'unfurl_links': {'fixed': unfurlLinks},
      },
    },
    'maxRequestsPerPost': 3,
  },
};

const _textPlace = {
  'place': {'name': 'text', 'takes': 'text', 'mayBeLeftOut': false},
};

/// The WhatsApp Cloud shape whatsapp_business_connector declares (its
/// `whatsAppCloudShapeJson`, link previews off), in conversation 0.17.0's
/// form.
Map<String, Object?> whatsAppShapeJson() => {
  'platform': 'whatsapp-business',
  'driver': 'web-driver',
  'webRequests': {
    'address': {
      'base': {'literal': 'https://graph.facebook.com/'},
      'segments': [
        {'literal': 'v27.0'},
        {'pinned': 'phone_number_id'},
        {'literal': 'messages'},
      ],
    },
    'response': CreationReadingRule.of(
      refusingStatuses: [
        for (final code in const [400, 401, 403, 404, 429])
          RefusingStatus.parse(code)!,
      ],
      createdAt: _pathOf(['messages', 0, 'id']),
    )!.toJson(),
  },
  'post': {
    'body': {
      'object': {
        'messaging_product': {'fixed': 'whatsapp'},
        'recipient_type': {'pinned': 'recipient_type'},
        'to': {'pinned': 'to'},
        'type': {'fixed': 'text'},
        'text': {
          'object': {
            'body': _textPlace,
            'preview_url': {'fixed': false},
          },
        },
      },
    },
    'maxRequestsPerPost': 10,
  },
};

/// An approval card for Slack, as conversation_vocabulary's tests write one:
/// each field of what the action does and of the change, the agent's reason,
/// and a secret in each button.
Map<String, Object?> slackCardShapeJson() {
  const style = {'escape': 'slack', 'maxLength': 4000};
  Map<String, Object?> eachField(String of) => {
    'eachField': {
      'of': of,
      'show': [
        {'fieldLabel': <String, Object?>{}},
        {'fieldValue': style},
      ],
    },
  };
  return {
    ...slackShapeJson()..remove('post'),
    'approvalCard': {
      'escapeTables': {
        'slack': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
      },
      'body': {
        'object': {
          'channel': {'pinned': 'channel'},
          'thread_ts': {'pinned': 'thread_ts'},
          'blocks': {
            'list': [
              eachField('whatItDoes'),
              eachField('change'),
              {'why': style},
            ],
          },
          'approve': {'cardSecret': 'approve'},
          'refuse': {'cardSecret': 'refuse'},
        },
      },
    },
  };
}

/// What replaces [slackCardShapeJson]'s card once it is answered, as
/// conversation_vocabulary's tests write one: under [base], filling [pins] and
/// naming [pinsNotUsed] as the ones it has no use for.
Map<String, Object?> slackAnsweredCardShapeJson({
  String base = 'https://slack.com/api/',
  List<String> pins = const ['channel'],
  List<String> pinsNotUsed = const ['thread_ts'],
}) {
  const style = {'escape': 'slack', 'maxLength': 4000};
  Map<String, Object?> eachField(String of) => {
    'eachField': {
      'of': of,
      'show': [
        {'fieldLabel': <String, Object?>{}},
        {'fieldValue': style},
      ],
    },
  };
  return {
    ...slackShapeJson()..remove('post'),
    'webRequests': {
      ...slackShapeJson()['webRequests']!
          as Map<String, Object?>, // cast-ok: a shape's own JSON
      'address': {
        'base': {'literal': base},
        'segments': [
          {'literal': 'chat.update'},
        ],
      },
    },
    'answeredCard': {
      'escapeTables': {
        'slack': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
      },
      'body': {
        'object': {
          for (final pin in pins) pin: {'pinned': pin},
          'ts': {'changedMessage': <String, Object?>{}},
          'blocks': {
            'list': [
              {'result': style},
              eachField('whatItDoes'),
              eachField('change'),
              {'why': style},
            ],
          },
        },
      },
      if (pinsNotUsed.isNotEmpty) 'pinsNotUsed': pinsNotUsed,
    },
  };
}

/// A shape like the ones xflow_connector declares: `live`, which takes the
/// whole text of a model call so far, or `posted`.
Map<String, Object?> xflowShapeJson(String kind) {
  final body = {
    'object': {
      'kind': {'fixed': kind},
      if (kind == 'posted') 'trajectory': {'trajectory': <String, Object?>{}},
      'text': _textPlace,
    },
  };
  return {
    'platform': 'xflow',
    'driver': 'xflow-driver',
    'toConversation': {'pinned': 'conversation'},
    if (kind == 'live')
      'liveText': {'body': body}
    else
      'post': {'body': body, 'maxRequestsPerPost': 1},
  };
}

/// Slack's address, a notice in place of a post.
Map<String, Object?> slackNoticeShapeJson() => {
  ...slackShapeJson()..remove('post'),
  'notice': {
    'body': {
      'object': {
        'channel': {'pinned': 'channel'},
        'thread_ts': {'pinned': 'thread_ts'},
        'text': {
          'sentence': {
            'escape': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
            'maxLength': 200,
          },
        },
      },
    },
  },
};

PostShape shapeOf(Map<String, Object?> json) =>
    PostShape.fromJson(JsonValue.parse(json));

final slackShape = shapeOf(slackShapeJson());
final slackUnfurlingShape = shapeOf(slackShapeJson(unfurlLinks: true));
final whatsAppShape = shapeOf(whatsAppShapeJson());
final slackCardShape = shapeOf(slackCardShapeJson());
final slackAnsweredCardShape = shapeOf(slackAnsweredCardShapeJson());
final slackNoticeShape = shapeOf(slackNoticeShapeJson());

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
