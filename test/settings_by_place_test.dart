// The three settings a rules table holds by place.
import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show AddressInExternalSystem;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, PersonAccounts;
import 'package:test/test.dart';

void main() {
  AddressInExternalSystem address(String s) =>
      AddressInExternalSystem.parse(s)!;
  final mission = address('teams:19:finance@thread.v2');
  final thread = address('teams:19:finance@thread.v2;messageid=7');
  final TrajectoryAddress inThread = (
    address: thread,
    containingAddress: mission,
    postEndpoint: null,
  );
  final TrajectoryAddress inAnotherThread = (
    address: address('teams:19:finance@thread.v2;messageid=8'),
    containingAddress: mission,
    postEndpoint: null,
  );
  final TrajectoryAddress elsewhere = (
    address: address('teams:19:legal@thread.v2;messageid=1'),
    containingAddress: address('teams:19:legal@thread.v2'),
    postEndpoint: null,
  );

  RulesTable table({
    Map<Where, RefusalsTold> refusalNotices = const {},
    Map<Where, MessageLimit> noticeLimits = const {},
    Map<Where, MessageLimit> replyLengths = const {},
  }) => RulesTable.of(
    startingModel: ModelAndAccount(
      account: Account.parse('claude-team')!,
      model: ModelName.parse('claude-opus-5-5')!,
    ),
    askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
    people: PersonAccounts.of(const {}),
    rules: const [],
    refusalNotices: refusalNotices,
    noticeLimits: noticeLimits,
    replyLengths: replyLengths,
  )!;
  RulesVersion version(RulesTable rules) =>
      RulesVersion(EntryId.parse('0' * 64)!, rules);

  /// An empty table's JSON with [key] holding [entries].
  RulesTable readWith(String key, List<Object?> entries) =>
      RulesTable.fromJson(JsonObject.of({...table().toJson(), key: entries}));
  Matcher refused(String message) => throwsA(
    isA<FormatException>().having((e) => e.message, 'message', message),
  );

  const lists = {
    'refusalNotices': 'tell',
    'noticeLimits': 'mostNotices',
    'replyLengths': 'mostMessages',
  };
  const setting = {
    'refusalNotices': 'nothing',
    'noticeLimits': 5,
    'replyLengths': 5,
  };

  test('the narrowest place wins, whatever the order', () {
    final entries = [
      (const Anywhere(), RefusalsTold.nothing, AtMostMessages.of(20)!),
      (InMission(mission), RefusalsTold.replies, AtMostMessages.of(5)!),
      (
        AtTrajectoryAddress(thread),
        RefusalsTold.everything,
        const NoMessageLimit(),
      ),
    ];
    for (final ordered in [entries, entries.reversed]) {
      final rules = version(
        table(
          refusalNotices: {for (final (where, told, _) in ordered) where: told},
          noticeLimits: {
            for (final (where, _, length) in ordered) where: length,
          },
          replyLengths: {
            for (final (where, _, length) in ordered) where: length,
          },
        ),
      );
      for (final (at, (_, told, length)) in [
        (inThread, entries[2]),
        (inAnotherThread, entries[1]),
        (elsewhere, entries[0]),
        (null, entries[0]),
      ]) {
        expect(rules.refusalsToldAt(at), told);
        expect(rules.replyLengthAt(at), length);
        expect(rules.noticeLimitAt(at), length);
      }
    }
  });

  test('unset is replies, and no limit', () {
    final rules = version(
      table(
        refusalNotices: {InMission(mission): RefusalsTold.nothing},
        replyLengths: {InMission(mission): AtMostMessages.of(1)!},
      ),
    );
    expect(rules.refusalsToldAt(elsewhere), RefusalsTold.replies);
    expect(rules.replyLengthAt(elsewhere), const NoMessageLimit());
    expect(rules.noticeLimitAt(elsewhere), const NoMessageLimit());
  });

  test('one setting never changes the other', () {
    final rules = version(
      table(
        refusalNotices: {InMission(mission): RefusalsTold.everything},
        replyLengths: {const Anywhere(): AtMostMessages.of(20)!},
      ),
    );
    expect(rules.replyLengthAt(inThread), AtMostMessages.of(20));
    expect(rules.noticeLimitAt(inThread), const NoMessageLimit());
  });

  test('every list is required, and empty ones are read', () {
    final json = table().toJson();
    expect(RulesTable.fromJson(json).toJson(), json);
    for (final key in lists.keys) {
      expect(
        () => RulesTable.fromJson(
          JsonObject.of({
            for (final MapEntry(key: name, :value) in json.entries)
              if (name != key) name: value,
          }),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains(key),
          ),
        ),
      );
    }
  });

  test('a setting nothing acts on yet is refused, saying so', () {
    final everything = table(
      refusalNotices: {
        const Anywhere(): RefusalsTold.replies,
        InMission(mission): RefusalsTold.everything,
      },
    ).toJson();
    expect(
      () => RulesTable.fromJson(everything),
      refused(
        '`refusalNotices[1].tell` is not "replies" or "nothing", and nothing '
        'acts on "everything" yet',
      ),
    );
    final limited = table(
      replyLengths: {
        InMission(mission): const NoMessageLimit(),
        const Anywhere(): AtMostMessages.of(5)!,
      },
    ).toJson();
    expect(
      () => RulesTable.fromJson(limited),
      refused(
        '`replyLengths` is not an empty list, and nothing acts on this '
        'setting yet',
      ),
    );
  });

  test('which refusals are told of, and how many, are read from a file', () {
    final json = table(
      refusalNotices: {
        const Anywhere(): RefusalsTold.nothing,
        InMission(mission): RefusalsTold.replies,
      },
      noticeLimits: {
        const Anywhere(): const NoMessageLimit(),
        InMission(mission): AtMostMessages.of(5)!,
      },
    ).toJson();
    final read = RulesTable.fromJson(json);
    expect(read.toJson(), json);
    final rules = version(read);
    expect(rules.refusalsToldAt(inThread), RefusalsTold.replies);
    expect(rules.refusalsToldAt(elsewhere), RefusalsTold.nothing);
    expect(rules.noticeLimitAt(inThread), AtMostMessages.of(5));
    expect(rules.noticeLimitAt(elsewhere), const NoMessageLimit());
  });

  test('a malformed entry is refused where it is wrong', () {
    for (final MapEntry(key: list, value: key) in lists.entries) {
      final good = {'where': 'anywhere', key: setting[list]};
      for (final (entries, at) in [
        ([good, good], '`$list[1].where` is not a place no earlier entry has'),
        (
          [
            {...good, 'plantedsecret': 1},
          ],
          '`$list[0]{',
        ),
        (
          [
            {...good, key: 'plantedsecret'},
          ],
          '`$list[0].$key` is not',
        ),
        (
          [
            {...good, 'where': 'plantedsecret'},
          ],
          '`$list[0].where` is not',
        ),
      ]) {
        expect(
          () => readWith(list, entries),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(startsWith(at), isNot(contains('plantedsecret'))),
            ),
          ),
          reason: '$list: $entries',
        );
      }
    }
  });

  test('each value is read as it is written', () {
    JsonValue value(Object? raw) => JsonObject.of({'v': raw}).value('v');
    for (final told in RefusalsTold.values) {
      expect(RefusalsTold.fromJson(value(told.name)), told);
    }
    for (final length in [const NoMessageLimit(), AtMostMessages.of(1)!]) {
      expect(MessageLimit.fromJson(value(length.toJson())), length);
    }
    for (final wrong in [0, -1, 1.5, '5', 'nolimit', null, true]) {
      expect(
        () => MessageLimit.fromJson(value(wrong)),
        throwsFormatException,
        reason: '$wrong',
      );
    }
    expect(AtMostMessages.of(0), isNull);
  });
}
