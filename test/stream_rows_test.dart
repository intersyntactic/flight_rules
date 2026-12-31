// Rows that let a model call's text stream out while the call runs.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, EntryId, PersonAccounts, PersonName, RuleName;
import 'package:test/test.dart';

import 'post_shapes.dart';

void main() {
  final entry = EntryId.parse('4'.padLeft(64, '0'))!;
  final bot = Account.parse('xflow-bot')!;
  final hart = PersonName.parse('hart')!;
  PostShapeName shapeNamed(String s) => PostShapeName.parse(s)!;
  final live = shapeNamed('live');
  final posted = shapeNamed('posted');
  final slack = shapeNamed('slack');
  final shapes = {
    for (final kind in ['live', 'posted'])
      shapeNamed(kind): shapeOf(xflowShapeJson(kind)),
    slack: slackShape,
    shapeNamed('card'): slackCardShape,
    shapeNamed('answered'): slackAnsweredCardShape,
  };
  final margin = AddressInExternalSystem.parse('xflow:margin-1')!;
  final otherMargin = AddressInExternalSystem.parse('xflow:margin-2')!;
  final xflow = PostEndpoint.of(PlatformName.parse('xflow')!, {
    pin('conversation'): 'margin-1',
  })!;
  final TrajectoryAddress at = (
    address: margin,
    containingAddress: null,
    postEndpoint: xflow,
  );
  final needsHart = NeedsOkayFrom(
    Person(hart),
    answerWithin: AnswerWithin.ofSeconds(60)!,
  );

  MayStream streams({
    String name = 'streams',
    Where where = const Anywhere(),
    GoesAs? goesAs,
    PostShapeName? shape,
  }) => MayStream.of(
    name: RuleName.parse(name)!,
    where: where,
    goesAs: goesAs ?? GoesAsAccount(bot),
    shape: shape ?? live,
  )!;
  MayPost posts(
    PostShapeName shape, {
    NeedsFirst needsFirst = const NeedsNothingFirst(),
    Where where = const Anywhere(),
  }) => MayPost.of(
    name: RuleName.parse('posts')!,
    where: where,
    goesAs: GoesAsAccount(bot),
    shape: shape,
    needsFirst: needsFirst,
  )!;
  RulesTable? tableOf(
    Iterable<Rule> rows, {
    Map<PostShapeName, PostShape> also = const {},
  }) => RulesTable.of(
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
    people: PersonAccounts.of({
      hart: {ActorId.parse('slack:T01/HART')!},
    }),
    postShapes: {...shapes, ...also},
    rules: rows,
  );
  PostGrant<LiveTextShape>? grantFor(
    Iterable<Rule> rows, {
    TrajectoryAddress? from,
  }) => RulesVersion(entry, tableOf(rows)!).streamGrantFor(at: from ?? at);

  test('grants its shape, beside a free post row', () {
    final grant = grantFor([posts(posted), streams()])!;
    expect(grant.shape, shapes[live]);
    expect(grant.to, xflow);
    expect(grant.account, bot);
    expect(grant.goesAs, GoesAsAccount(bot));
    expect(grant.row, RuleName.parse('streams'));
    expect(grant.version, entry);
  });

  test('is not granted by a post row, nor a post by a stream row', () {
    expect(grantFor([posts(posted)]), isNull);
    expect(
      RulesVersion(entry, tableOf([streams()])!).postGrantFor(at: at),
      isNull,
    );
  });

  test('is confined to the trajectory, its platform and its account', () {
    final rows = [streams()];
    expect(grantFor([streams(where: InMission(otherMargin))]), isNull);
    expect(
      grantFor(
        rows,
        from: (address: margin, containingAddress: null, postEndpoint: null),
      ),
      isNull,
    );
    expect(
      grantFor(
        rows,
        from: (
          address: AddressInExternalSystem.parse('slack:C123')!,
          containingAddress: null,
          postEndpoint: xflow,
        ),
      ),
      isNull,
    );
    expect(
      MayStream.of(
        name: RuleName.parse('streams')!,
        where: const Anywhere(),
        goesAs: const GoesAsNobody(),
        shape: live,
      ),
      isNull,
    );
  });

  group('beside a post row that needs an okay', () {
    test('is refused, whichever comes first', () {
      final gated = posts(posted, needsFirst: needsHart);
      expect(tableOf([streams(), gated]), isNull);
      expect(tableOf([gated, streams()]), isNull);
    });

    test('is allowed where no trajectory has both, or on another platform', () {
      expect(
        tableOf([
          streams(where: InMission(margin)),
          posts(posted, needsFirst: needsHart, where: InMission(otherMargin)),
        ]),
        isNotNull,
      );
      expect(
        tableOf([streams(), posts(slack, needsFirst: needsHart)]),
        isNotNull,
      );
    });
  });

  test('two stream rows that fit one endpoint are refused', () {
    expect(tableOf([streams(), streams(name: 'streams-too')]), isNull);
    expect(
      tableOf([
        streams(where: InMission(margin)),
        streams(name: 'streams-too', where: InMission(otherMargin)),
      ]),
      isNotNull,
    );
  });

  test('each kind of row names only its own kind of shape', () {
    final cards = MayPostApprovalCard.of;
    Rule row(String kind, PostShapeName shape) => switch (kind) {
      'post' => posts(shape),
      'card' => cards(
        name: RuleName.parse('cards')!,
        where: const Anywhere(),
        goesAs: GoesAsAccount(bot),
        shape: shape,
        answeredShape: shapeNamed('answered'),
      )!,
      _ => streams(shape: shape),
    };
    final own = {
      'post': [posted, slack],
      'card': [shapeNamed('card')],
      'stream': [live],
    };
    for (final MapEntry(key: kind, value: taken) in own.entries) {
      for (final shape in [...shapes.keys, shapeNamed('not_held')]) {
        expect(
          tableOf([row(kind, shape)]),
          taken.contains(shape) ? isNotNull : isNull,
          reason: '$kind: ${shape.value}',
        );
      }
    }
  });

  test("a fixed field tells every post from a stream row's words", () {
    final live = xflowShapeJson('live');
    Map<String, Object?> asPost(Map<String, Object?> json, Object? body) => {
      ...json,
      'post': {'body': body, 'maxRequestsPerPost': 1},
    }..remove('liveText');
    final liveBody =
        (live['liveText']! as Map<String, Object?>)['body']; // cast-ok: ours
    final twin = shapeNamed('twin');
    Map<String, Object?> place(
      String name, {
      String takes = 'text',
      bool mayBeLeftOut = false,
    }) => {
      'place': {'name': name, 'takes': takes, 'mayBeLeftOut': mayBeLeftOut},
    };
    Map<String, Object?> having(Map<String, Object?> fields) =>
        asPost(live, {'object': fields});
    const kind = {'fixed': 'live'};
    for (final (why, shape, taken) in [
      (
        'the same message, its place renamed',
        having({'kind': kind, 'text': place('words')}),
        false,
      ),
      (
        'the same message, when a connector writes text',
        having({'kind': kind, 'text': place('text', takes: 'json')}),
        false,
      ),
      (
        'the same message, when its place is filled',
        having({'kind': kind, 'text': place('text', mayBeLeftOut: true)}),
        false,
      ),
      (
        'the same message, but for the last',
        having({
          'kind': kind,
          'text': place('text'),
          'end': {
            'onLastMessageOnly': {'fixed': true},
          },
        }),
        false,
      ),
      (
        'a kind only the last message has',
        having({
          'kind': {
            'onLastMessageOnly': {'fixed': 'posted'},
          },
          'text': place('text'),
        }),
        false,
      ),
      (
        'a kind the connector writes',
        having({'kind': place('kind'), 'text': place('text')}),
        false,
      ),
      ('no kind', having({'text': place('text')}), false),
      (
        'its own kind, and all else the same',
        having({
          'kind': {'fixed': 'posted'},
          'text': place('text'),
        }),
        true,
      ),
      ('the same message', asPost(live, liveBody), false),
      ('a message of another kind', xflowShapeJson('posted'), true),
      (
        'another driver',
        asPost({...live, 'driver': 'other-driver'}, liveBody),
        true,
      ),
    ]) {
      final also = {twin: shapeOf(shape)};
      for (final rows in [
        [streams(), posts(twin)],
        [posts(twin), streams()],
      ]) {
        expect(
          tableOf(rows, also: also),
          taken ? isNotNull : isNull,
          reason: why,
        );
      }
      expect(tableOf([posts(twin)], also: also), isNotNull, reason: why);
    }
  });

  group('as a rules file', () {
    Map<String, Object?> written() =>
        jsonDecode(jsonEncode(tableOf([streams()])!.toJson()))
            as Map<String, Object?>; // cast-ok: a table is a JSON object
    Map<String, Object?> withRow(Map<String, Object?> changes) {
      final json = written();
      final rows = json['rules']! as List<Object?>; // cast-ok: written above
      rows[0] = {
        ...rows[0]! as Map<String, Object?>, // cast-ok: a row
        ...changes,
      };
      return json;
    }

    RulesTable read(Map<String, Object?> json) =>
        RulesTable.fromJson(JsonObject.decode(jsonEncode(json)));
    Matcher refusedAt(String part) => throwsA(
      isA<FormatException>().having(
        (e) => e.message,
        'message',
        contains(part),
      ),
    );
    final allows = {
      'kind': 'stream',
      'goesAs': {'kind': 'account', 'account': 'xflow-bot'},
      'shape': 'live',
    };

    test('is written as named, and reads back whole', () {
      expect((written()['rules']! as List<Object?>).single, {
        // cast-ok: written above
        'name': 'streams',
        'where': 'anywhere',
        'allows': allows,
      });
      expect(jsonEncode(read(written()).toJson()), jsonEncode(written()));
    });

    test('is refused at the part at fault', () {
      read(withRow({'allows': allows}));
      for (final (changes, part) in <(Map<String, Object?>, String)>[
        ({'needsFirst': 'nothing'}, '`rules[0]{2}` is not one of'),
        (
          {
            'allows': {...allows}..remove('shape'),
          },
          'shape',
        ),
        (
          {
            'allows': {...allows, 'shape': 'posted'},
          },
          '`rules[0].allows.shape` is not the name of a live text shape',
        ),
        (
          {
            'allows': {...allows, 'shape': 'card'},
          },
          '`rules[0].allows.shape` is not the name of a live text shape',
        ),
        (
          {
            'allows': {
              ...allows,
              'goesAs': {'kind': 'nobody'},
            },
          },
          'rules[0].allows.goesAs',
        ),
        (
          {
            'allows': {...allows, 'piece': 'live'},
          },
          '`rules[0].allows{',
        ),
      ]) {
        expect(() => read(withRow(changes)), refusedAt(part), reason: part);
      }
    });
  });
}
