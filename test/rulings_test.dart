import 'package:checked_json/checked_json.dart';

import 'dart:convert';

import 'package:is_action_vocabulary/is_action_vocabulary.dart'
    show ChangeClosedApprovalCardAction, RunAction;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show PostShapeId;
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show Args, ProgramName;
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart'
    show RelativePath;
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show DecidedBy, EntryId, PersonName, RuleName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  EntryId id(String c) => EntryId.parse(c * 64)!;
  final rule = RuleName.parse('reads-news')!;
  final hart = PersonName.parse('hart')!;
  final origin = Origin.parse('https://graph.microsoft.com')!;
  Object? wire(Object? json) => jsonDecode(jsonEncode(json));

  final targets = <WhatAnActionChanges>[
    const ChangesAtAnyOrigin(),
    const ChangesAnything(),
    ChangesAtOrigin(origin),
    ChangesThroughProgram(ProgramName.parse('git')!),
    ChangesFileAt(RelativePath.parse('notes/a.md')!),
  ];

  final reasons = <DenialReason>[
    NoRowCovers(rules: id('a')),
    GrantWithdrawn(rule, allowedBefore: id('b'), rules: id('c')),
    const NoRulesEntry(),
    UnreadableRules(entry: id('d')),
    const RefusedByRules('outside the rules'),
    MayHaveRunBefore(ChangesAtOrigin(origin), previous: id('e')),
    WaitsOn(const ChangesAnything(), allow: id('f')),
    HopsSpent(spentAt: id('a')),
    NoModelDriverForAccount(Account.parse('claude-team')!),
    const RedirectRuleDoesNotFit(),
    const KeepRuleDoesNotFit(),
    const DrawingDoesNotFitShape(),
    PostTakesTooManyMessages.of(wouldTake: 140, limit: 20)!,
    PostTooLong.of(length: 100001, limit: 100000)!,
    PostDrawingTookTooLong.of(const Duration(seconds: 5))!,
    ShapeNotDrawnByConnector(PostShapeId.parse('ab' * 32)!),
    ModelRequestEntryMissing(id('b')),
    ModelRequestEntryOfWrongKind(id('c')),
    ModelRequestEntryUnreadable(id('d')),
    ModelRequestTextDoesNotMatchHash(id('e'), TextOfModelRequest.request),
    RefusedByPerson(hart, approval: id('f'), why: 'not now'),
    WaitsOnPerson.of([hart, PersonName.parse('maya')!])!,
  ];

  test('every denial reason reads back as written', () {
    for (final reason in reasons) {
      final json = wire(reason.toJson());
      final back = DenialReason.fromJson(JsonValue.parse(json).under('why'));
      expect(back.runtimeType, reason.runtimeType);
      expect(jsonEncode(back.toJson()), jsonEncode(json));
      expect(back.why, reason.why);
    }
    expect(
      RefusedByPerson(hart, approval: id('f'), why: 'no').by,
      DecidedBy.person,
    );
    expect(const NoRulesEntry().by, DecidedBy.rules);
  });

  test('a post is too long only over its limit, and says both numbers', () {
    expect(PostTakesTooManyMessages.of(wouldTake: 2, limit: 1), isNotNull);
    expect(PostTakesTooManyMessages.of(wouldTake: 20, limit: 20), isNull);
    expect(PostTakesTooManyMessages.of(wouldTake: 1, limit: 0), isNull);
    expect(PostTooLong.of(length: 1, limit: 0), isNotNull);
    expect(PostTooLong.of(length: 20, limit: 20), isNull);
    expect(PostTooLong.of(length: 1, limit: -1), isNull);
    expect(
      PostTakesTooManyMessages.of(wouldTake: 140, limit: 20)!.why,
      'the post is too long: it would take 140 messages, and the limit is 20',
    );
    for (final wrong in [
      {
        'postTakesTooManyMessages': {'wouldTake': 20, 'limit': 20},
      },
      {
        'postTooLong': {'length': 20, 'limit': 20},
      },
    ]) {
      expect(
        () => DenialReason.fromJson(JsonValue.parse(wrong)),
        throwsFormatException,
        reason: '$wrong',
      );
    }
  });

  test('a drawing that took too long blames the program, not the post', () {
    final slow = PostDrawingTookTooLong.of(const Duration(seconds: 5))!;
    expect(
      slow.why,
      'the program that lays out the post was too slow and was stopped, by its '
      'own account after 5000 milliseconds; this does not mean the post is too '
      'long',
    );
    expect(slow.toJson(), {
      'postDrawingTookTooLong': {'limitInMilliseconds': 5000},
    });
    expect(
      PostDrawingTookTooLong.of(const Duration(microseconds: 1999)),
      PostDrawingTookTooLong.of(const Duration(milliseconds: 1)),
    );
    for (final none in [
      Duration.zero,
      const Duration(microseconds: 999),
      const Duration(seconds: -5),
    ]) {
      expect(PostDrawingTookTooLong.of(none), isNull, reason: '$none');
    }
    for (final wrong in [
      {'limitInMilliseconds': 0},
      {'limitInMilliseconds': -1},
      {'limitInMilliseconds': 1.5},
      {'limitInMilliseconds': '5000'},
      {'limitInMilliseconds': 5000, 'length': 1},
      <String, Object?>{},
    ]) {
      expect(
        () => DenialReason.fromJson(
          JsonValue.parse({'postDrawingTookTooLong': wrong}),
        ),
        throwsFormatException,
        reason: '$wrong',
      );
    }
  });

  test('a case that is a word alone is refused as an object, by its name', () {
    final words = [
      for (final reason in reasons)
        if (wire(reason.toJson()) case final String word) word,
    ];
    expect(words, isNotEmpty);
    for (final word in words) {
      expect(
        () => DenialReason.fromJson(JsonValue.parse({word: true}).under('why')),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => '${e.path}',
            'path',
            'why.$word',
          ),
        ),
      );
    }
    expect(
      () => ChoiceRefusal.fromJson(JsonValue.parse({'noRulesEntry': true})),
      throwsA(
        isA<JsonFieldException>().having(
          (e) => '${e.path}',
          'path',
          'noRulesEntry',
        ),
      ),
    );
    for (final word in ['anyOrigin', 'anything']) {
      expect(
        () => WhatAnActionChanges.fromJson(JsonValue.parse({word: true})),
        throwsA(
          isA<JsonFieldException>().having((e) => '${e.path}', 'path', word),
        ),
      );
    }
  });

  test('every allowed-by reads back as written, and equal', () {
    for (final by in <AllowedBy>[
      AllowedByPerson(hart, approval: id('d'), rule: rule, rules: id('a')),
      AllowedByRow(rule, rules: id('a')),
      AllowedByStartingModel(rules: id('b')),
      AllowedByMakeup(admission: id('c')),
    ]) {
      expect(
        AllowedBy.fromJson(JsonValue.parse(wire(by.toJson())).under('by')),
        by,
      );
    }
  });

  test('every target reads back as written, and equal', () {
    for (final target in targets) {
      expect(
        WhatAnActionChanges.fromJson(
          JsonValue.parse(wire(target.toJson())).under('t'),
        ),
        target,
      );
    }
  });

  test('every choice refusal reads back as written', () {
    for (final reason in <ChoiceRefusal>[
      ChooserIsOnNoList(rules: id('a')),
      NoRowLetsPersonChoose(PersonName.parse('hart')!, rules: id('b')),
      const NoRulesEntry(),
      UnreadableRules(entry: id('c')),
    ]) {
      final json = wire(reason.toJson());
      expect(
        jsonEncode(
          ChoiceRefusal.fromJson(JsonValue.parse(json).under('reason'))
              .toJson(),
        ),
        jsonEncode(json),
      );
    }
  });

  test('changing an answered card blocks nothing, since repeating it changes '
      'nothing more', () {
    expect(
      WhatAnActionChanges.of(
        ChangeClosedApprovalCardAction(cardProposal: id('a')),
      ),
      isEmpty,
    );
  });

  test('a run changes its program and anything', () {
    expect(
      WhatAnActionChanges.of(
        RunAction(ProgramName.parse('git')!, Args.parse(const [])!),
      ),
      {
        ChangesThroughProgram(ProgramName.parse('git')!),
        const ChangesAnything(),
      },
    );
  });

  group('a reason is refused, naming only its own field', () {
    for (final (name, raw) in [
      ('an unknown case', 'tooLate'),
      ('a bare case given a value', {'noRulesEntry': 1}),
      (
        'two cases',
        {'noRowCovers': <String, Object?>{}, 'hopsSpent': <String, Object?>{}},
      ),
      ('words not a string', {'refusedByRules': 3}),
      ('a refusal with no person', {'refusedByPerson': 'secret-token'}),
      (
        'waiting on no one',
        {
          'waitsOnPerson': {'people': <Object?>[]},
        },
      ),
      (
        'waiting on one person twice',
        {
          'waitsOnPerson': {
            'people': ['hart', 'hart'],
          },
        },
      ),
      (
        'a key it does not know',
        {
          'noRowCovers': {'rules': 'a' * 64, 'extra': 'secret-token'},
        },
      ),
    ]) {
      test(name, () {
        expect(
          () => DenialReason.fromJson(JsonValue.parse(raw).under('why')),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(startsWith('`why'), isNot(contains('secret-token'))),
            ),
          ),
        );
      });
    }
  });
}
