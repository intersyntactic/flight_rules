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
  final piece = shapeNamed('piece');
  final retraction = shapeNamed('retraction');
  final end = shapeNamed('end');
  final posted = shapeNamed('posted');
  final slack = shapeNamed('slack');
  final shapes = {
    for (final kind in ['piece', 'retraction', 'end', 'posted'])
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
    PostShapeName? pieceIn,
    PostShapeName? retractionIn,
    PostShapeName? endIn,
  }) => MayStream.of(
    name: RuleName.parse(name)!,
    where: where,
    goesAs: goesAs ?? GoesAsAccount(bot),
    piece: pieceIn ?? piece,
    retraction: retractionIn ?? retraction,
    end: endIn ?? end,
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
  StreamGrant? grantFor(
    Iterable<Rule> rows, {
    TrajectoryAddress? from,
    Set<Account> pooled = const {},
  }) => RulesVersion(
    entry,
    tableOf(rows)!,
  ).streamGrantFor(leasedNow: const {}, pooled: pooled, at: from ?? at);

  /// xflow's [kind] shape with [changes] made to its JSON.
  PostShape changed(String kind, Map<String, Object?> changes) =>
      shapeOf({...xflowShapeJson(kind), ...changes});

  test('grants all three shapes from one row, beside a free post row', () {
    final grant = grantFor([posts(posted), streams()])!;
    expect(grant.piece, shapes[piece]);
    expect(grant.retraction, shapes[retraction]);
    expect(grant.end, shapes[end]);
    expect(grant.to, xflow);
    expect(grant.account, bot);
    expect(grant.row, RuleName.parse('streams'));
    expect(grant.version, entry);
  });

  test('is not granted by a post row, nor a post by a stream row', () {
    expect(grantFor([posts(posted)]), isNull);
    expect(
      RulesVersion(
        entry,
        tableOf([streams()])!,
      ).postGrantFor(leasedNow: const {}, pooled: const {}, at: at),
      isNull,
    );
  });

  test('is confined to the trajectory, its platform and its account', () {
    final rows = [streams()];
    expect(grantFor(rows, pooled: {bot}), isNull);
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
        piece: piece,
        retraction: retraction,
        end: end,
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

  test('is refused unless its shapes draw one stream', () {
    final odd = shapeNamed('odd');
    expect(tableOf([streams()]), isNotNull);
    for (final (why, row, shape) in <(String, MayStream, PostShape)>[
      ('a piece with no position', streams(pieceIn: posted), slackShape),
      ('a piece with no text', streams(pieceIn: end), slackShape),
      ('a retraction with text', streams(retractionIn: piece), slackShape),
      ('an end with text', streams(endIn: piece), slackShape),
      (
        'another driver',
        streams(endIn: odd),
        changed('end', {'driver': 'other-driver'}),
      ),
      (
        'another platform',
        streams(endIn: odd),
        changed('end', {'platform': 'slack'}),
      ),
      (
        'other pins',
        streams(retractionIn: odd),
        changed('retraction', {
          'toConversation': {'pinned': 'thread'},
        }),
      ),
    ]) {
      expect(tableOf([row], also: {odd: shape}), isNull, reason: why);
    }
    expect(tableOf([streams(endIn: odd)]), isNull, reason: 'no such shape');
    expect(tableOf([streams(pieceIn: odd)]), isNull, reason: 'no such piece');
  });

  test('every body of its shapes holds the position', () {
    final odd = shapeNamed('odd');
    PostShape endWith(Map<String, Object?> items) => changed('end', {
      'templates': {
        'event': {
          'object': {'items': items},
        },
        'at': {
          'object': {
            'position': {'streamPosition': <String, Object?>{}},
          },
        },
        'bare': {
          'object': {
            'kind': {'literal': 'end'},
          },
        },
      },
    });
    PostShape endHolding(List<String> of, {required int min}) => endWith({
      'list': {'of': of, 'min': min, 'max': 2},
    });
    for (final (why, shape, taken) in [
      (
        'in one item of a list that always holds each',
        endWith({
          'listInOrder': ['bare', 'at'],
        }),
        true,
      ),
      (
        'in no item of one',
        endWith({
          'listInOrder': ['bare', 'bare'],
        }),
        false,
      ),
      ('in every item of a list never empty', endHolding(['at'], min: 1), true),
      ('in a list that may be empty', endHolding(['at'], min: 0), false),
      ('in one kind of item only', endHolding(['at', 'bare'], min: 1), false),
    ]) {
      expect(
        tableOf([streams(endIn: odd)], also: {odd: shape}),
        taken ? isNotNull : isNull,
        reason: why,
      );
    }
  });

  test('a post row may not name a stream shape, however deep its position', () {
    for (final shape in [piece, retraction, end]) {
      expect(tableOf([posts(shape)]), isNull);
    }
    final nested = shapeNamed('nested');
    final deep = changed('piece', {
      'templates': {
        'event': {
          'object': {
            'items': {
              'list': {
                'of': ['inner'],
                'min': 0,
                'max': 1,
              },
            },
          },
        },
        'inner': {
          'object': {
            'at': {'streamPosition': <String, Object?>{}},
          },
        },
      },
    });
    expect(tableOf([posts(nested)], also: {nested: deep}), isNull);
    final inOrder = changed('piece', {
      'templates': {
        'event': {
          'object': {
            'items': {
              'listInOrder': ['bare', 'inner'],
            },
          },
        },
        'bare': {'literal': 'x'},
        'inner': {'streamPosition': <String, Object?>{}},
      },
    });
    expect(tableOf([posts(nested)], also: {nested: inOrder}), isNull);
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
      'piece': 'piece',
      'retraction': 'retraction',
      'end': 'end',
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
        ({'needsFirst': 'nothing'}, 'rules[0]: a key it does not know'),
        (
          {
            'allows': {...allows}..remove('end'),
          },
          'end',
        ),
        (
          {
            'allows': {...allows, 'end': 'posted'},
          },
          'rules[0].allows.end: names a shape whose bodies may hold no stream',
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
            'allows': {...allows, 'shape': 'piece'},
          },
          'rules[0].allows: a key it does not know',
        ),
      ]) {
        expect(() => read(withRow(changes)), refusedAt(part), reason: part);
      }
    });
  });
}
