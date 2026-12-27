// Rows whose actions need a person's okay first, and the approval cards that
// ask for one.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, EntryId, PersonAccounts, PersonName, RuleName;
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'post_shapes.dart';

void main() {
  final entry = EntryId.parse('3'.padLeft(64, '0'))!;
  final bot = Account.parse('hart-bot')!;
  final hart = PersonName.parse('hart')!;
  final maya = PersonName.parse('maya')!;
  final lee = PersonName.parse('lee')!;
  final hartSlack = ActorId.parse('slack:T01/HART')!;
  final mayaSlack = ActorId.parse('slack:T01/MAYA')!;
  final leeSlack = ActorId.parse('slack:T01/LEE')!;
  final stranger = ActorId.parse('slack:T01/STRANGER')!;
  final threePeople = PersonAccounts.of({
    hart: {hartSlack},
    maya: {mayaSlack},
    lee: {leeSlack},
  });
  final slack = PostShapeName.parse('slack')!;
  final card = PostShapeName.parse('slack_card')!;
  final graph = Origin.parse('https://graph.example')!;
  final underApi = AddressPrefix.of(graph, PathPrefix.parse('/api/')!);
  final inApi = WebPath.parse('/api/x')!;
  final elsewhere = Origin.parse('https://elsewhere.example')!;
  final git = ProgramName.parse('git')!;
  const nobody = GoesAsNobody();
  const whole = KeepsWholeBody();
  RuleName named(String name) => RuleName.parse(name)!;
  AnswerWithin seconds(int n) => AnswerWithin.ofSeconds(n)!;

  final hartOrMaya = NeedsOkayFrom(
    AnyOfPeople.of([hart, maya])!,
    answerWithin: seconds(600),
  );
  final TrajectoryAddress at = (
    address: AddressInExternalSystem.parse('slack:C123')!,
    containingAddress: null,
    postEndpoint: slackEndpoint,
  );

  MayPost posts(NeedsFirst needs) => MayPost.of(
    name: named('posts'),
    where: const Anywhere(),
    goesAs: GoesAsAccount(bot),
    shape: slack,
    needsFirst: needs,
  )!;
  MayPostApprovalCard cards({
    String name = 'cards',
    PostShapeName? shape,
    Where where = const Anywhere(),
  }) => MayPostApprovalCard.of(
    name: named(name),
    where: where,
    goesAs: GoesAsAccount(bot),
    shape: shape ?? card,
  )!;

  /// One row of each kind that may need an okay, needing [needs], and the
  /// lookup that answers from it.
  final kinds =
      <
        String,
        (
          Rule Function(NeedsFirst),
          GrantUnderRules<Object?>? Function(RulesVersion),
        )
      >{
        'fetch': (
          (needs) => MayFetch(
            name: named('fetch'),
            where: const Anywhere(),
            grant: GrantToFetch(
              FromAddressesUnder(underApi),
              nobody,
              keeps: whole,
            ),
            needsFirst: needs,
          ),
          (v) =>
              v.fetchGrantFor(graph, inApi, nobody, pooled: const {}, at: at),
        ),
        'fetch saved to a file': (
          (needs) => MayFetch(
            name: named('saves'),
            where: const Anywhere(),
            grant: GrantToFetch(
              FromAddressesUnder(underApi),
              nobody,
              keeps: whole,
              savesToFile: SavesBodyToFile.upTo(1000)!,
            ),
            needsFirst: needs,
          ),
          (v) => v.savingToFileGrantFor(
            graph,
            inApi,
            nobody,
            pooled: const {},
            at: at,
          ),
        ),
        'fetch from any address': (
          (needs) => MayFetchFromAnyAddress(
            name: named('fetch-any'),
            where: const Anywhere(),
            keeps: whole,
            needsFirst: needs,
          ),
          (v) => v.fetchGrantFor(
            elsewhere,
            inApi,
            nobody,
            pooled: const {},
            at: at,
          ),
        ),
        'web request': (
          (needs) => MayMakeWebRequests(
            name: named('requests'),
            where: const Anywhere(),
            grant: GrantToMakeWebRequests(
              ToAddressesUnder(underApi),
              nobody,
              keeps: whole,
            ),
            needsFirst: needs,
          ),
          (v) => v.webRequestsGrantForMethod(
            graph,
            inApi,
            nobody,
            method: ChangingMethod.post,
            pooled: const {},
            at: at,
          ),
        ),
        'web request to any address': (
          (needs) => MayMakeWebRequestsToAnyAddress(
            name: named('requests-any'),
            where: const Anywhere(),
            keeps: whole,
            needsFirst: needs,
          ),
          (v) => v.webRequestsGrantForMethod(
            elsewhere,
            inApi,
            nobody,
            method: ChangingMethod.post,
            pooled: const {},
            at: at,
          ),
        ),
        'post': (
          posts,
          (v) => v.postGrantFor(leasedNow: const {}, pooled: const {}, at: at),
        ),
        'creation from a built file': (
          (needs) => MayCreateFromBuiltFile(
            name: named('creates'),
            where: const Anywhere(),
            grant: GrantToCreateFromBuiltFile.of(
              origin: graph,
              patterns: [PathPattern.parse('/items/{name}:/content')!],
              account: bot,
              sendsBuiltFile: SendsBuiltFile.upTo(1000)!,
              keeps: KeepsJsonFields(
                JsonFieldsToKeep.of({
                  JsonFieldName.parse('id')!: const KeptScalar(),
                })!,
              ),
              refusesOverwriteBy: RefusesOverwriteBy.of(
                QueryOptionName.parse('conflict')!,
                'fail',
              )!,
            )!,
            needsFirst: needs,
          ),
          (v) => v.createFromBuiltFileGrantFor(
            graph,
            WebPath.parse('/items/a.docx:/content?conflict=fail')!,
            method: ChangingMethod.put,
            pooled: const {},
            at: at,
          ),
        ),
        'run': (
          (needs) => MayRunProgram(
            name: named('runs'),
            where: const Anywhere(),
            grant: GrantToRunProgram.of(
              program: git,
              stdin: const TakesNoStdin(),
              flags: const [],
              stdout: StdoutToTextWindow.upTo(1000)!,
            )!,
            needsFirst: needs,
          ),
          (v) => v.runGrantFor(git, Args.parse(const [])!, at: at),
        ),
      };

  RulesTable? tableOf(Iterable<Rule> rows, {PersonAccounts? people}) =>
      RulesTable.of(
        startingModel: ModelAndAccount(
          account: Account.parse('claude-team')!,
          model: ModelName.parse('claude-opus-5-5')!,
        ),
        askWhetherToGoOn: AskWhetherToGoOnText.parse('Go on? {rounds}')!,
        people: people ?? threePeople,
        postShapes: {slack: slackShape, card: slackCardShape},
        rules: rows,
      );
  RulesTable read(Map<String, Object?> json) =>
      RulesTable.fromJson(JsonObject.decode(jsonEncode(json)));
  Map<String, Object?> plain(RulesTable table) =>
      jsonDecode(jsonEncode(table.toJson()))
          as Map<String, Object?>; // cast-ok: a table is a JSON object
  Matcher refusedAt(String part) => throwsA(
    isA<FormatException>().having((e) => e.message, 'message', contains(part)),
  );

  /// The table of [rule] alone, its row changed by [change].
  Map<String, Object?> changed(
    Rule rule,
    void Function(Map<String, Object?> row) change,
  ) {
    final json = plain(tableOf([rule])!);
    final rows = json['rules']! as List<Object?>; // cast-ok: written above
    change(rows.single! as Map<String, Object?>); // cast-ok: a row
    return json;
  }

  for (final MapEntry(key: kind, value: (rowNeeding, lookUp))
      in kinds.entries) {
    group('a $kind', () {
      test('goes now under a row needing nothing', () {
        final rules = RulesVersion(
          entry,
          tableOf([rowNeeding(const NeedsNothingFirst())])!,
        );
        expect(lookUp(rules), isA<GrantedNow<Object?>>());
      });

      test('waits for an okay under a row needing one, naming who', () {
        final answer = lookUp(
          RulesVersion(entry, tableOf([rowNeeding(hartOrMaya)])!),
        );
        expect(
          answer,
          isA<GrantedOnceOkayed<Object?>>()
              .having((a) => a.needs, 'needs', hartOrMaya)
              .having((a) => a.people, 'people', {hart, maya}),
        );
      });

      test('row reads back with its need, and is refused without one', () {
        final row = rowNeeding(hartOrMaya);
        final back = read(plain(tableOf([row])!)).rules.single;
        expect(
          back,
          isA<RuleThatMayNeedOkay>().having(
            (r) => r.needsFirst,
            'needsFirst',
            hartOrMaya,
          ),
        );
        expect(
          () => read(changed(row, (json) => json.remove('needsFirst'))),
          refusedAt('needsFirst'),
        );
      });
    });
  }

  group('a row that can never need an okay', () {
    for (final (kind, rule) in <(String, Rule)>[
      (
        'choosing what model calls go as',
        MayChooseCallSettings(
          name: named('settings'),
          who: const Anyone(),
          where: const Anywhere(),
          account: bot,
          models: const AnyModel(),
          effort: const AnyEffort(),
        ),
      ),
      (
        'following a redirect',
        MayFollowRedirect(
          name: named('redirects'),
          where: const Anywhere(),
          to: RedirectsTo.of([HttpsOrigin.of(graph)!])!,
        ),
      ),
      ('posting an approval card', cards()),
    ]) {
      test('$kind: refused with needsFirst, read without', () {
        expect(rule, isNot(isA<RuleThatMayNeedOkay>()));
        expect(read(changed(rule, (_) {})).rules, hasLength(1));
        for (final needs in [const NeedsNothingFirst(), hartOrMaya]) {
          expect(
            () => read(
              changed(rule, (json) => json['needsFirst'] = needs.toJson()),
            ),
            refusedAt('rules[0]: a key it does not know'),
          );
        }
      });
    }
  });

  group('whose okay counts', () {
    final rules = tableOf(const [])!;
    PersonName? okay(ActorId actor, Who who) => rules.personWhoMayOkay(
      actor,
      NeedsOkayFrom(who, answerWithin: seconds(1)),
    );

    test('a person the row names, by their account', () {
      expect(okay(hartSlack, Person(hart)), hart);
      expect(okay(mayaSlack, Person(hart)), isNull);
      expect(okay(mayaSlack, AnyOfPeople.of([hart, maya])!), maya);
      expect(okay(leeSlack, AnyOfPeople.of([hart, maya])!), isNull);
      expect(okay(leeSlack, const Anyone()), lee);
    });

    test("never one from an account on no one's list", () {
      expect(okay(stranger, const Anyone()), isNull);
      expect(okay(stranger, Person(hart)), isNull);
    });

    test('a table is refused when no one could give the okay it needs', () {
      const anyone = Anyone();
      final needs = NeedsOkayFrom(anyone, answerWithin: seconds(60));
      expect(tableOf([posts(needs)]), isNotNull);
      expect(
        tableOf([posts(needs)], people: PersonAccounts.of(const {})),
        isNull,
      );
      final ghost = NeedsOkayFrom(
        AnyOfPeople.of([hart, PersonName.parse('ghost')!])!,
        answerWithin: seconds(60),
      );
      expect(tableOf([posts(ghost)]), isNull);
    });
  });

  group('what an okay needs', () {
    test('is one to thirty days of whole seconds to answer in', () {
      expect(AnswerWithin.ofSeconds(0), isNull);
      expect(AnswerWithin.ofSeconds(1)?.duration, const Duration(seconds: 1));
      final most = AnswerWithin.longest.inSeconds;
      expect(AnswerWithin.ofSeconds(most), isNotNull);
      expect(AnswerWithin.ofSeconds(most + 1), isNull);
    });

    test('names two people or more, or is one person', () {
      expect(AnyOfPeople.of([hart]), isNull);
      expect(AnyOfPeople.of([hart, hart]), isNull);
      expect(AnyOfPeople.of([hart, maya]), AnyOfPeople.of([maya, hart]));
    });

    test('is read strictly', () {
      Map<String, Object?> withNeed(Object? needs) =>
          changed(posts(hartOrMaya), (json) => json['needsFirst'] = needs);
      Map<String, Object?> okayFrom(Object? who, Object? within) => {
        'okayFrom': {'who': who, 'answerWithinSeconds': within},
      };
      read(withNeed(okayFrom('anyone', 60)));
      for (final (needs, part) in <(Object?, String)>[
        (okayFrom('anyone', 0), 'answerWithinSeconds'),
        (okayFrom('anyone', 1.5), 'answerWithinSeconds'),
        (
          okayFrom('anyone', AnswerWithin.longest.inSeconds + 1),
          'answerWithin',
        ),
        (okayFrom({'people': <Object?>[]}, 60), 'okayFrom.who.people'),
        (
          okayFrom({
            'people': ['hart'],
          }, 60),
          'okayFrom.who.people',
        ),
        (
          okayFrom({
            'people': ['hart', 'hart'],
          }, 60),
          'okayFrom.who.people',
        ),
        (
          okayFrom({
            'people': ['hart', 1],
          }, 60),
          'okayFrom.who.people',
        ),
        (okayFrom({'people': 'hart'}, 60), 'okayFrom.who.people'),
        ({'okayFrom': 'anyone'}, 'needsFirst.okayFrom'),
        (
          {
            'okayFrom': {'who': 'anyone'},
          },
          'answerWithinSeconds',
        ),
        (
          {
            'okayFrom': {'who': 'anyone', 'answerWithinSeconds': 60, 'x': 1},
          },
          'needsFirst.okayFrom: a key it does not know',
        ),
      ]) {
        expect(() => read(withNeed(needs)), refusedAt(part), reason: '$needs');
      }
    });
  });

  group('an approval card', () {
    PostGrant? cardFor(
      Iterable<Rule> rows, {
      TrajectoryAddress? from,
      Set<Account> pooled = const {},
    }) => RulesVersion(
      entry,
      tableOf(rows)!,
    ).approvalCardGrantFor(leasedNow: const {}, pooled: pooled, at: from ?? at);

    test('may be posted beside a post row that needs an okay', () {
      final grant = cardFor([posts(hartOrMaya), cards()])!;
      expect(grant.shape.id, slackCardShape.id);
      expect(grant.to, slackEndpoint);
      expect(grant.account, bot);
      expect(grant.row, named('cards'));
      expect(grant.version, entry);
    });

    test('is not granted by a post row, nor a post by a card row', () {
      expect(cardFor([posts(const NeedsNothingFirst())]), isNull);
      expect(
        RulesVersion(
          entry,
          tableOf([cards()])!,
        ).postGrantFor(leasedNow: const {}, pooled: const {}, at: at),
        isNull,
      );
    });

    test('is confined as a post is', () {
      final rows = [cards()];
      expect(cardFor(rows, pooled: {bot}), isNull);
      expect(
        cardFor(
          rows,
          from: (
            address: at.address,
            containingAddress: null,
            postEndpoint: null,
          ),
        ),
        isNull,
      );
      expect(
        cardFor(
          rows,
          from: (
            address: AddressInExternalSystem.parse('teams:19:x')!,
            containingAddress: null,
            postEndpoint: slackEndpoint,
          ),
        ),
        isNull,
      );
      expect(
        cardFor([
          cards(where: InMission(AddressInExternalSystem.parse('slack:C999')!)),
        ]),
        isNull,
      );
      expect(
        RulesVersion(
          entry,
          tableOf(rows)!,
        ).approvalCardGrantFor(leasedNow: const {}, pooled: const {}, at: null),
        isNull,
      );
    });

    test('is drawn in a card shape, by one row, as someone', () {
      expect(tableOf([cards(shape: slack)]), isNull);
      expect(tableOf([cards(), cards(name: 'cards-too')]), isNull);
      expect(
        MayPostApprovalCard.of(
          name: named('cards'),
          where: const Anywhere(),
          goesAs: nobody,
          shape: card,
        ),
        isNull,
      );
      final back = read(plain(tableOf([cards()])!)).rules.single;
      expect(jsonEncode(back.toJson()), jsonEncode(cards().toJson()));
    });
  });

  test('waiting on a person names at least one', () {
    expect(WaitsOnPerson.of(const []), isNull);
    expect(WaitsOnPerson.of([hart])!.people, {hart});
  });
}
