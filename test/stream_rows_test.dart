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
  PostGrant? grantFor(Iterable<Rule> rows, {TrajectoryAddress? from}) =>
      RulesVersion(entry, tableOf(rows)!).streamGrantFor(at: from ?? at);

  /// xflow's live shape with [changes] made to its JSON.
  PostShape changed(Map<String, Object?> changes) =>
      shapeOf({...xflowShapeJson('live'), ...changes});

  /// xflow's live shape, its body's fields [fields] and with [templates]
  /// beside it.
  PostShape liveWith(
    Map<String, Object?> fields, {
    Map<String, Object?> templates = const {},
  }) => changed({
    'templates': {
      'event': {'object': fields},
      ...templates,
    },
  });
  Map<String, Object?> text({String source = 'post', bool nonEmpty = false}) =>
      {
        'text': {
          'source': source,
          'escape': 'plain',
          'maxLength': 100,
          'nonEmpty': nonEmpty,
        },
      };
  const position = {'streamPosition': <String, Object?>{}};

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

  test('is refused unless its shape takes the whole text, empty or not', () {
    final odd = shapeNamed('odd');
    for (final (why, shape, taken) in [
      ('a text that may be empty', liveWith({'text': text()}), true),
      (
        'a text that may not be empty',
        liveWith({'text': text(nonEmpty: true)}),
        false,
      ),
      (
        'one of two that may not be empty',
        liveWith({'text': text(), 'more': text(nonEmpty: true)}),
        false,
      ),
      (
        'no text',
        liveWith({
          'kind': {'literal': 'live'},
        }),
        false,
      ),
      ('a card', slackCardShape, false),
      (
        'two texts, either of which may be empty',
        liveWith({'text': text(), 'more': text()}),
        false,
      ),
      (
        'one text its body uses twice',
        liveWith(
          {
            'text': {'template': 'prose'},
            'more': {'template': 'prose'},
          },
          templates: {'prose': text()},
        ),
        false,
      ),
      (
        'one text twice in a list in order',
        liveWith(
          {
            'items': {
              'listInOrder': ['prose', 'prose'],
            },
          },
          templates: {'prose': text()},
        ),
        false,
      ),
      (
        'a text in a template used once, beside one used twice',
        liveWith(
          {
            'text': {'template': 'prose'},
            'a': {'template': 'bare'},
            'b': {'template': 'bare'},
          },
          templates: {
            'prose': text(),
            'bare': {'literal': 'x'},
          },
        ),
        true,
      ),
      (
        'a body that is a list, not an object',
        changed({
          'templates': {
            'event': {
              'listInOrder': ['prose', 'to'],
            },
            'prose': text(),
            'to': {'pinned': 'conversation'},
          },
        }),
        false,
      ),
      ('several bodies', changed({'maxRequestsPerPost': 2}), false),
      (
        'web requests, each creating a message',
        shapeOf(
          {
            ...xflowShapeJson('live'),
            'webRequests': whatsAppShapeJson()['webRequests'],
          }..remove('toConversation'),
        ),
        false,
      ),
      (
        'a list, whose items a connector chooses',
        liveWith(
          {
            'items': {
              'list': {
                'of': ['prose'],
                'min': 1,
                'max': 1,
              },
            },
          },
          templates: {'prose': text()},
        ),
        false,
      ),
      (
        'a template that holds itself',
        liveWith({
          'text': text(),
          'again': {'template': 'event'},
        }),
        false,
      ),
    ]) {
      expect(
        tableOf([streams(shape: odd)], also: {odd: shape}),
        taken ? isNotNull : isNull,
        reason: why,
      );
    }
    expect(tableOf([streams(shape: odd)]), isNull, reason: 'no such shape');
  });

  test('a stream position is refused by name', () {
    final written = jsonDecode(
      jsonEncode(tableOf([streams()])!.toJson()),
    ) as Map<String, Object?>; // cast-ok: a table is a JSON object
    written['postShapes'] = {
      'live': {
        ...xflowShapeJson('live'),
        'templates': {
          'event': {
            'object': {'text': text(), 'at': position},
          },
        },
      },
    };
    expect(
      () => RulesTable.fromJson(JsonObject.decode(jsonEncode(written))),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains(
            '`rules[0].allows.shape` is not the name of a shape with no '
            'stream position',
          ),
        ),
      ),
    );
  });

  test('a shape whose templates double is read once, not drawn out', () {
    const steps = 200;
    final doubling = liveWith(
      {
        'text': text(),
        'more': {'template': 't0'},
      },
      templates: {
        for (var i = 0; i < steps; i++)
          't$i': {
            'listInOrder': ['t${i + 1}', 't${i + 1}'],
          },
        't$steps': {'literal': 'x'},
      },
    );
    final odd = shapeNamed('odd');
    expect(
      tableOf(
        [
          for (var i = 0; i < 100; i++)
            streams(
              name: 'streams-$i',
              shape: odd,
              where: InMission(AddressInExternalSystem.parse('xflow:m-$i')!),
            ),
        ],
        also: {odd: doubling},
      ),
      isNotNull,
    );
  }, timeout: const Timeout(Duration(seconds: 10)));

  test('no post row may post in the shape words stream in', () {
    final again = shapeNamed('again');
    for (final shape in [live, again]) {
      for (final rows in [
        [streams(), posts(shape)],
        [posts(shape), streams()],
      ]) {
        expect(
          tableOf(rows, also: {again: shapes[live]!}),
          isNull,
          reason: '$rows, $shape',
        );
      }
    }
    expect(tableOf([streams(), posts(posted)]), isNotNull);
  });

  test('no row may name a shape with a stream position, however deep', () {
    final odd = shapeNamed('odd');
    const inner = {
      'inner': {
        'object': {'at': position},
      },
    };
    for (final (why, items, templates, taken) in [
      ('none', {'literal': 'x'}, <String, Object?>{}, true),
      ('in the body', position, <String, Object?>{}, false),
      (
        'in a list that may be empty',
        {
          'list': {
            'of': ['inner'],
            'min': 0,
            'max': 1,
          },
        },
        inner,
        false,
      ),
      (
        'in one item of a list in order',
        {
          'listInOrder': ['bare', 'inner'],
        },
        {
          'bare': {'literal': 'x'},
          ...inner,
        },
        false,
      ),
    ]) {
      final shape = liveWith({
        'text': text(),
        'items': items,
      }, templates: templates);
      for (final row in [streams(shape: odd), posts(odd)]) {
        expect(
          tableOf([row], also: {odd: shape}),
          taken ? isNotNull : isNull,
          reason: '${row.runtimeType}: $why',
        );
      }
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
          '`rules[0].allows.shape` is not the name of a shape that takes an '
              'empty text',
        ),
        (
          {
            'allows': {...allows, 'shape': 'card'},
          },
          "`rules[0].allows.shape` is not the name of a shape that takes the "
              "model's text",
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
