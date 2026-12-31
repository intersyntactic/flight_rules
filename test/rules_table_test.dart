import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show AddressInExternalSystem;
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, EntryId, PersonAccounts, PersonName, RuleName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show KeepsWholeBody;
import 'package:test/test.dart';

import 'granted_now.dart';

const askWhetherToGoOnWords =
    "We've gone {rounds} rounds without a person. Should we keep going?";
final askWhetherToGoOn = AskWhetherToGoOnText.parse(askWhetherToGoOnWords)!;

void main() {
  AddressInExternalSystem address(String s) =>
      AddressInExternalSystem.parse(s)!;
  PersonName person(String s) => PersonName.parse(s)!;
  RuleName row(String s) => RuleName.parse(s)!;
  ActorId actor(String s) => ActorId.parse(s)!;
  Account account(String s) => Account.parse(s)!;
  ModelName model(String s) => ModelName.parse(s)!;
  EntryId entry(int n) => EntryId.parse(n.toRadixString(16).padLeft(64, '0'))!;

  final finance = address('teams:19:finance@thread.v2');
  final legal = address('teams:19:legal@thread.v2');
  final financeThread = address('teams:19:finance@thread.v2;messageid=7');
  final hartSlack = actor('slack:T01/U9');
  final hartTeams = actor('teams:acme/4f2');
  final leeSlack = actor('slack:T01/U4');
  final claudeTeam = account('claude-team');
  final opus = model('claude-opus-5-5');
  final sonnet = model('claude-sonnet-5-5');
  final starting = ModelAndAccount(account: claudeTeam, model: sonnet);

  final people = PersonAccounts.of({
    person('hart'): {hartSlack, hartTeams},
    person('lee'): {leeSlack},
  });

  TrajectoryAddress trajectoryAt(
    AddressInExternalSystem thread,
    AddressInExternalSystem? channel,
  ) => (address: thread, containingAddress: channel, postEndpoint: null);

  MayChooseCallSettings choose(
    String name, {
    Who who = const Anyone(),
    Where where = const Anywhere(),
    ModelsAllowed models = const AnyModel(),
    EffortAllowed effort = const AnyEffort(),
    Account? under,
  }) => MayChooseCallSettings(
    name: row(name),
    who: who,
    where: where,
    account: under ?? claudeTeam,
    models: models,
    effort: effort,
  );

  RulesTable table(Iterable<Rule> rules, {PersonAccounts? on}) => RulesTable.of(
    askWhetherToGoOn: askWhetherToGoOn,
    startingModel: starting,
    people: on ?? people,
    rules: rules,
  )!;

  RulesTable readBack(RulesTable t) =>
      RulesTable.fromJson(JsonObject.decode(jsonEncode(t.toJson())));

  JsonObject tableJson(List<Object?> rules, {Object? people}) =>
      JsonObject.decode(
        jsonEncode({
          'format': 'v6',
          'askWhetherToGoOn': askWhetherToGoOnWords,
          'startingModel': starting.toJson(),
          'people': people ?? {},
          'postShapes': <String, Object?>{},
          'refusalNotices': <Object?>[],
          'noticeLimits': <Object?>[],
          'replyLengths': <Object?>[],
          'rules': rules,
        }),
      );

  Matcher refusedNaming(String field) => throwsA(
    isA<FormatException>().having((e) => e.message, 'message', contains(field)),
  );

  group('the words posted when hops run out', () {
    test('read back as written, filled with the rounds', () {
      final back = readBack(table([]));
      expect(back.askWhetherToGoOn, askWhetherToGoOn);
      expect(
        back.askWhetherToGoOn.fill(10),
        "We've gone 10 rounds without a person. Should we keep going?",
      );
      expect(back.toJson().string('askWhetherToGoOn'), askWhetherToGoOnWords);
    });

    test('are required', () {
      final without = JsonObject.decode(
        jsonEncode({
          'format': 'v6',
          'startingModel': starting.toJson(),
          'people': <String, Object?>{},
          'postShapes': <String, Object?>{},
          'refusalNotices': <Object?>[],
          'noticeLimits': <Object?>[],
          'replyLengths': <Object?>[],
          'rules': <Object?>[],
        }),
      );
      expect(
        () => RulesTable.fromJson(without),
        refusedNaming('askWhetherToGoOn'),
      );
    });

    test(
      'are refused without {rounds} exactly once, naming only the field',
      () {
        for (final words in [
          'Should we keep going?',
          '{rounds} or {rounds}?',
          'Gone {rounds} {rounds}',
          '  {rounds}  ',
        ]) {
          final json = tableJson([]).withFields({'askWhetherToGoOn': words});
          expect(
            () => RulesTable.fromJson(json),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                allOf(contains('`askWhetherToGoOn`'), isNot(contains(words))),
              ),
            ),
            reason: words,
          );
        }
      },
    );
  });

  group('who', () {
    test('anyone is any person on the list, never an unlisted account', () {
      expect(const Anyone().covers(person('lee')), isTrue);
      expect(const Anyone().covers(null), isFalse);
    });

    test('a person named anyone does not collide with the keyword', () {
      final anyoneThePersonOnly = table(
        [choose('anyone-the-person', who: Person(person('anyone')))],
        on: PersonAccounts.of({
          person('anyone'): {hartSlack},
          person('lee'): {leeSlack},
        }),
      );
      final back = readBack(anyoneThePersonOnly);
      final rule = back.rowNamed(row('anyone-the-person'))!;
      expect(rule, isA<MayChooseCallSettings>());
      final who = (rule as MayChooseCallSettings).who; // cast-ok: just checked
      expect(who, Person(person('anyone')));
      expect(who.covers(person('lee')), isFalse);
      expect(jsonEncode(rule.toJson().raw('who')), '{"person":"anyone"}');
    });

    test('is the bare word anyone, or an object naming a person', () {
      expect(
        Who.fromJson(JsonValue.parse('anyone').under('who')),
        const Anyone(),
      );
      expect(
        Who.fromJson(JsonValue.parse({'person': 'hart'}).under('who')),
        Person(person('hart')),
      );
      expect(
        () => Who.fromJson(JsonValue.parse('hart').under('who')),
        refusedNaming('who'),
      );
      expect(
        () => Who.fromJson(JsonValue.parse({'person': 'Hart'}).under('who')),
        refusedNaming('who.person'),
      );
      expect(
        () => Who.fromJson(
          JsonValue.parse({'person': 'hart', 'also': 'lee'}).under('who'),
        ),
        refusedNaming('who'),
      );
    });
  });

  group('where', () {
    test('a mission covers each of its threads, through missionAddress', () {
      final row = InMission(finance);
      expect(row.covers(trajectoryAt(financeThread, finance)), isTrue);
      expect(row.covers(trajectoryAt(financeThread, legal)), isFalse);
      expect(row.covers(null), isFalse);
    });

    test('a mission is its own address for a chat with no threads', () {
      expect(InMission(finance).covers(trajectoryAt(finance, null)), isTrue);
    });

    test('a trajectory-address row covers that trajectory only', () {
      final row = AtTrajectoryAddress(financeThread);
      expect(row.covers(trajectoryAt(financeThread, finance)), isTrue);
      expect(row.covers(trajectoryAt(finance, null)), isFalse);
    });

    test('a trajectory-address row is written atTrajectoryAddress', () {
      final row = AtTrajectoryAddress(financeThread);
      expect(row.toJson(), {'atTrajectoryAddress': financeThread.value});
      expect(Where.fromJson(JsonValue.parse(row.toJson()).under('where')), row);
    });

    test('anywhere covers a trajectory with no conversation too', () {
      expect(const Anywhere().covers(null), isTrue);
    });
  });

  group('effort', () {
    final upToHigh = EffortUpTo.of(Effort.high)!;

    test('a limit covers levels up to it, by rank', () {
      expect(upToHigh.covers(Effort.medium), isTrue);
      expect(upToHigh.covers(Effort.high), isTrue);
      expect(upToHigh.covers(Effort.max), isFalse);
    });

    test('a level this code does not know is never under a limit', () {
      expect(upToHigh.covers(Effort.parse('stratospheric')!), isFalse);
      expect(EffortUpTo.of(Effort.parse('stratospheric')!), isNull);
    });

    test('a limit is always an object, so no level is read as any', () {
      expect(
        EffortAllowed.fromJson(JsonValue.parse('any').under('effort')),
        const AnyEffort(),
      );
      expect(
        EffortAllowed.fromJson(
          JsonValue.parse({'upTo': 'high'}).under('effort'),
        ),
        upToHigh,
      );
      expect(
        () => EffortAllowed.fromJson(JsonValue.parse('high').under('effort')),
        refusedNaming('effort'),
      );
    });
  });

  test('a call-settings row names at least one model, or any', () {
    expect(OneOfModels.of([]), isNull);
    expect(
      () =>
          ModelsAllowed.fromJson(JsonValue.parse(<Object?>[]).under('models')),
      refusedNaming('models'),
    );
    expect(
      ModelsAllowed.fromJson(JsonValue.parse('any').under('models')),
      const AnyModel(),
    );
  });

  group('a table', () {
    final crossing = MaySendToMission(
      name: row('legal-to-finance'),
      who: const Anyone(),
      where: InMission(legal),
      to: ToMission(finance),
      needsFirst: NeedsOkayFrom(
        Person(person('hart')),
        answerWithin: AnswerWithin.ofSeconds(3600)!,
      ),
    );
    // The design doc's examples, as rows.
    final examples = table([
      choose(
        'everyone-sonnet',
        models: OneOfModels.of([sonnet])!,
        effort: EffortUpTo.of(Effort.high)!,
      ),
      choose('hart-claude-anything', who: Person(person('hart'))),
      MayFetch(
        name: row('finance-reads-ledger'),
        where: InMission(finance),
        grant: GrantToFetch(
          FromAddressesUnder(
            AddressPrefix.of(
              Origin.parse('https://ledger.example')!,
              PathPrefix.parse('/api/')!,
            ),
          ),
          const GoesAsNobody(),
          keeps: const KeepsWholeBody(),
        ),
        needsFirst: const NeedsNothingFirst(),
      ),
    ]);

    test('reads back as it was written, rows in order', () {
      final back = readBack(examples);
      expect(back.startingModel, starting);
      expect(back.people, people);
      expect(
        [for (final r in back.rules) r.name],
        [for (final r in examples.rules) r.name],
      );
      expect(jsonEncode(back.toJson()), jsonEncode(examples.toJson()));
    });

    test('read from a file has no crossing row, since nothing acts on one '
        'yet', () {
      expect(Rule.fromJson(crossing.toJson()).toJson(), crossing.toJson());
      expect(
        () => readBack(table([crossing])),
        refusedNaming(
          '`rules[0].allows.kind` is not a kind of row anything acts on yet',
        ),
      );
    });

    test("holds no person's name longer than a layout must have room for", () {
      for (final (length, taken) in [(64, true), (65, false)]) {
        final long = person('m' * length);
        RulesTable? built() => RulesTable.of(
          askWhetherToGoOn: askWhetherToGoOn,
          startingModel: starting,
          people: PersonAccounts.of({
            person('hart'): {hartSlack},
            long: {leeSlack},
          }),
          rules: const [],
        );
        expect(built(), taken ? isNotNull : isNull, reason: '$length');
        RulesTable read() => RulesTable.fromJson(
          tableJson(
            const [],
            people: {
              'hart': [hartSlack.value],
              long.value: [leeSlack.value],
            },
          ),
        );
        if (taken) {
          expect(read().people.people, contains(long));
        } else {
          expect(
            read,
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                allOf(
                  "`people{1}` is not a person's name of at most 64 characters",
                  isNot(contains('mm')),
                ),
              ),
            ),
          );
        }
      }
    });

    test('never has two rows of one name', () {
      expect(
        RulesTable.of(
          askWhetherToGoOn: askWhetherToGoOn,
          startingModel: starting,
          people: people,
          rules: [choose('same'), choose('same')],
        ),
        isNull,
      );
      expect(
        () => RulesTable.fromJson(
          tableJson([choose('same').toJson(), choose('same').toJson()]),
        ),
        refusedNaming('`rules[1].name`'),
      );
    });

    test('names no person who is not on the list, even one who must okay', () {
      expect(
        RulesTable.of(
          askWhetherToGoOn: askWhetherToGoOn,
          startingModel: starting,
          people: people,
          rules: [choose('ghost', who: Person(person('ghost')))],
        ),
        isNull,
      );
      expect(
        RulesTable.of(
          askWhetherToGoOn: askWhetherToGoOn,
          startingModel: starting,
          people: people,
          rules: [
            MaySendToMission(
              name: row('okayed-by-ghost'),
              who: const Anyone(),
              where: const Anywhere(),
              to: const ToAnyMission(),
              needsFirst: NeedsOkayFrom(
                Person(person('ghost')),
                answerWithin: AnswerWithin.ofSeconds(3600)!,
              ),
            ),
          ],
        ),
        isNull,
      );
    });

    test("names a faulty part of the people list under people.", () {
      expect(
        () => RulesTable.fromJson(
          tableJson(
            [],
            people: {
              'hart': ['slack:T01/U9'],
              'lee': ['slack:T01/U9'],
            },
          ),
        ),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.path.toString(),
            'field',
            'people{1}[0]',
          ),
        ),
      );
    });

    group('names the faulty part by its whole path', () {
      Matcher fieldIs(String field) => throwsA(
        isA<JsonFieldException>().having(
          (e) => e.path.toString(),
          'field',
          field,
        ),
      );
      final fetchRow = examples.rowNamed(row('finance-reads-ledger'))!.toJson();

      test('a missing people list, not people.people', () {
        expect(
          () => RulesTable.fromJson(tableJson([]).without(['people'])),
          fieldIs('people'),
        );
      });

      test("a row's missing name, with the row's place", () {
        expect(
          () => RulesTable.fromJson(
            tableJson([
              choose('x').toJson().without(['name']),
            ]),
          ),
          fieldIs('rules[0].name'),
        );
      });

      test("a row's missing kind, under allows", () {
        expect(
          () => RulesTable.fromJson(
            tableJson([
              fetchRow.withFields({'allows': <String, Object?>{}}),
            ]),
          ),
          fieldIs('rules[0].allows.kind'),
        );
      });

      test('a missing grant, not grant.grant', () {
        expect(
          () => RulesTable.fromJson(
            tableJson([
              fetchRow.withFields({
                'allows': {'kind': 'fetch'},
              }),
            ]),
          ),
          fieldIs('rules[0].allows.grant'),
        );
      });

      test("a part missing inside the grant, under the grant", () {
        expect(
          () => RulesTable.fromJson(
            tableJson([
              fetchRow.withFields({
                'allows': {
                  'kind': 'fetch',
                  'grant': {
                    'goesAs': {'kind': 'nobody'},
                  },
                },
              }),
            ]),
          ),
          fieldIs('rules[0].allows.grant.from'),
        );
      });
    });

    test('is refused in a format this code does not know', () {
      final json = tableJson([]).withFields({'format': 'v9'});
      expect(() => RulesTable.fromJson(json), refusedNaming('`format`'));
    });

    test('a row carries only the columns its kind uses', () {
      final fetchRow = examples.rowNamed(row('finance-reads-ledger'))!.toJson();
      expect(
        () => RulesTable.fromJson(
          tableJson([
            fetchRow.withFields({'who': 'anyone'}),
          ]),
        ),
        refusedNaming('`rules[0]{'),
      );
      expect(
        () => RulesTable.fromJson(
          tableJson([
            choose('needs').toJson().withFields({'needsFirst': 'nothing'}),
          ]),
        ),
        refusedNaming('`rules[0]{'),
      );
    });
  });

  group('choosing call settings', () {
    final rules = RulesVersion(
      entry(1),
      table([
        choose(
          'everyone-sonnet',
          models: OneOfModels.of([sonnet])!,
          effort: EffortUpTo.of(Effort.high)!,
        ),
        choose('hart-claude-anything', who: Person(person('hart'))),
        choose(
          'lee-opus-in-finance',
          who: Person(person('lee')),
          where: InMission(finance),
          models: OneOfModels.of([opus])!,
        ),
      ]),
    );
    final opusUnderClaude = ModelAndAccount(account: claudeTeam, model: opus);
    final sonnetUnderClaude = ModelAndAccount(
      account: claudeTeam,
      model: sonnet,
    );
    final inFinance = trajectoryAt(financeThread, finance);

    test('names every row covering the choice, under any account', () {
      for (final account in [hartSlack, hartTeams]) {
        expect(
          rules.choiceUnderRules(
            chooser: account,
            at: null,
            settings: opusUnderClaude,
            effortChosen: Effort.max,
          ),
          isA<ChoiceAllowed>()
              .having((c) => c.rows, 'rows', {row('hart-claude-anything')})
              .having((c) => c.person, 'person', person('hart'))
              .having((c) => c.version, 'version', entry(1)),
        );
      }
    });

    test('covers a choice only where the row says, and names who was '
        'refused', () {
      ChoiceUnderRules leeOpus(TrajectoryAddress? at) => rules.choiceUnderRules(
        chooser: leeSlack,
        at: at,
        settings: opusUnderClaude,
        effortChosen: Effort.medium,
      );
      expect(
        leeOpus(inFinance),
        isA<ChoiceAllowed>().having((c) => c.rows, 'rows', {
          row('lee-opus-in-finance'),
        }),
      );
      expect(
        leeOpus(trajectoryAt(legal, null)),
        isA<NoRowCoversChoice>()
            .having((c) => c.person, 'person', person('lee'))
            .having((c) => c.version, 'version', entry(1)),
      );
    });

    test('refuses an account on no one\'s list as such, not as uncovered', () {
      expect(
        rules.choiceUnderRules(
          chooser: actor('slack:T01/U0'),
          at: null,
          settings: sonnetUnderClaude,
          effortChosen: Effort.low,
        ),
        isA<ChooserOnNoList>().having((c) => c.version, 'version', entry(1)),
      );
    });

    group('at each call', () {
      ({
        String decision,
        Set<RuleName> rows,
        PersonName person,
        ActorId chooser,
        ModelAndAccount settings,
        Effort effortChosen,
      })
      leeChoseOpus() => (
        decision: 'decision-1',
        rows: {row('lee-opus-in-finance')},
        person: person('lee'),
        chooser: leeSlack,
        settings: opusUnderClaude,
        effortChosen: Effort.medium,
      );

      CallSettingsGrant<String> grantUnder(RulesTable newest) =>
          RulesVersion(entry(2), newest).callSettingsGrantFor(
            newestAllowedChoice: leeChoseOpus(),
            at: inFinance,
          );

      test('goes as the starting model when no one chose', () {
        final grant = rules.callSettingsGrantFor<String>(
          newestAllowedChoice: null,
          at: inFinance,
        );
        expect(
          grant,
          isA<FromStartingModel<String>>()
              .having((g) => g.version, 'version', entry(1))
              .having((g) => g.startingModel, 'startingModel', starting),
        );
      });

      test('goes as the choice while its row still covers it', () {
        expect(
          grantUnder(rules.rules),
          isA<ChosenUnderRow<String>>()
              .having((g) => g.decision, 'decision', 'decision-1')
              .having((g) => g.version, 'version', entry(2)),
        );
      });

      test('looks the rows up by name, never searching again', () {
        // A wider row covering the same choice doesn't stand in for the
        // decision's row once that is gone.
        final grant = grantUnder(
          table([choose('lee-anything', who: Person(person('lee')))]),
        );
        expect(grant, isA<WithdrawnToStartingModel<String>>());
      });

      test('stands while any row that allowed it still does, whatever the '
          'order of the rows', () {
        final everyone = choose(
          'everyone-opus',
          models: OneOfModels.of([opus])!,
        );
        final lee = choose('lee-anything', who: Person(person('lee')));
        for (final both in [
          [everyone, lee],
          [lee, everyone],
        ]) {
          final allowed = RulesVersion(entry(1), table(both)).choiceUnderRules(
            chooser: leeSlack,
            at: inFinance,
            settings: opusUnderClaude,
            effortChosen: Effort.medium,
          );
          expect(
            allowed,
            isA<ChoiceAllowed>().having((c) => c.rows, 'rows', {
              row('everyone-opus'),
              row('lee-anything'),
            }),
          );
          CallSettingsGrant<String> under(List<Rule> newest) =>
              RulesVersion(entry(2), table(newest)).callSettingsGrantFor(
                newestAllowedChoice: (
                  decision: 'decision-1',
                  rows: switch (allowed) {
                    ChoiceAllowed(:final rows) => rows,
                    ChooserOnNoList() || NoRowCoversChoice() => const {},
                  },
                  person: person('lee'),
                  chooser: leeSlack,
                  settings: opusUnderClaude,
                  effortChosen: Effort.medium,
                ),
                at: inFinance,
              );
          expect(
            under([lee]),
            isA<ChosenUnderRow<String>>().having((g) => g.rows, 'rows', {
              lee.name,
            }),
          );
          expect(
            under([everyone]),
            isA<ChosenUnderRow<String>>().having((g) => g.rows, 'rows', {
              everyone.name,
            }),
          );
          expect(under([]), isA<WithdrawnToStartingModel<String>>());
        }
      });

      test("falls back when the chooser's account is now another person's, "
          'though a row for anyone still covers them', () {
        final everyone = choose(
          'everyone-opus',
          models: OneOfModels.of([opus])!,
        );
        CallSettingsGrant<String> on(PersonAccounts people) =>
            RulesVersion(
              entry(2),
              table([everyone], on: people),
            ).callSettingsGrantFor(
              newestAllowedChoice: (
                decision: 'decision-1',
                rows: {everyone.name},
                person: person('lee'),
                chooser: leeSlack,
                settings: opusUnderClaude,
                effortChosen: Effort.medium,
              ),
              at: inFinance,
            );
        expect(
          on(
            PersonAccounts.of({
              person('lee'): {leeSlack},
            }),
          ),
          isA<ChosenUnderRow<String>>(),
        );
        expect(
          on(
            PersonAccounts.of({
              person('hart'): {leeSlack},
            }),
          ),
          isA<WithdrawnToStartingModel<String>>(),
        );
      });

      test('keeps the choice when a row is fixed under the same name', () {
        expect(
          grantUnder(
            table([
              choose(
                'lee-opus-in-finance',
                who: Person(person('lee')),
                where: InMission(finance),
                models: OneOfModels.of([opus, sonnet])!,
              ),
            ]),
          ),
          isA<ChosenUnderRow<String>>(),
        );
      });

      test('falls back, naming the version, when the row is narrowed', () {
        expect(
          grantUnder(
            table([
              choose(
                'lee-opus-in-finance',
                who: Person(person('lee')),
                where: InMission(finance),
                models: OneOfModels.of([sonnet])!,
              ),
            ]),
          ),
          isA<WithdrawnToStartingModel<String>>()
              .having((g) => g.decision, 'decision', 'decision-1')
              .having((g) => g.version, 'version', entry(2))
              .having((g) => g.startingModel, 'startingModel', starting),
        );
      });

      test("falls back when the chooser's account leaves the person", () {
        final leeMoved = PersonAccounts.of({
          person('hart'): {hartSlack, hartTeams},
          person('lee'): {actor('teams:acme/9c1')},
        });
        expect(
          grantUnder(table(rules.rules.rules, on: leeMoved)),
          isA<WithdrawnToStartingModel<String>>(),
        );
      });
    });
  });

  group('accounts calls could go as', () {
    final research = account('research-team');
    final legalTeam = account('legal-team');
    final inFinance = trajectoryAt(financeThread, finance);
    final rules = RulesVersion(
      entry(1),
      table([
        choose('lee-research', who: Person(person('lee')), under: research),
        choose('legal-only', where: InMission(legal), under: legalTeam),
      ]),
    );

    test("are the starting model's and each covering row's", () {
      expect(rules.accountsCallsCouldGoAs(inFinance), {claudeTeam, research});
      expect(rules.accountsCallsCouldGoAs(trajectoryAt(legal, null)), {
        claudeTeam,
        research,
        legalTeam,
      });
    });

    test('leave out a row that covers no one on the list', () {
      final nobody = RulesVersion(
        entry(1),
        table([
          choose('anyone-research', under: research),
        ], on: PersonAccounts.of({})),
      );
      expect(nobody.accountsCallsCouldGoAs(inFinance), {claudeTeam});
    });

    test('hold every account callSettingsGrantFor answers', () {
      final grant = rules.callSettingsGrantFor<String>(
        newestAllowedChoice: (
          decision: 'decision-1',
          rows: {row('lee-research')},
          person: person('lee'),
          chooser: leeSlack,
          settings: ModelAndAccount(account: research, model: opus),
          effortChosen: Effort.low,
        ),
        at: inFinance,
      );
      expect(grant, isA<ChosenUnderRow<String>>());
      expect(rules.accountsCallsCouldGoAs(inFinance), contains(research));
    });
  });

  group('a crossing to another mission', () {
    final ops = address('teams:19:ops@thread.v2');
    final legalThread = address('teams:19:legal@thread.v2;messageid=3');
    final fromLegal = trajectoryAt(legalThread, legal);
    final mayaSlack = actor('slack:T01/U7');
    final strangerSlack = actor('slack:T01/U0');
    final threePeople = PersonAccounts.of({
      person('hart'): {hartSlack, hartTeams},
      person('lee'): {leeSlack},
      person('maya'): {mayaSlack},
    });
    final needsHart = NeedsOkayFrom(
      Person(person('hart')),
      answerWithin: AnswerWithin.ofSeconds(3600)!,
    );

    MaySendToMission send(
      String name, {
      Who who = const Anyone(),
      Where where = const Anywhere(),
      MissionsReached to = const ToAnyMission(),
      NeedsFirst needsFirst = const NeedsNothingFirst(),
    }) => MaySendToMission(
      name: row(name),
      who: who,
      where: where,
      to: to,
      needsFirst: needsFirst,
    );

    RulesVersion version(Iterable<Rule> rules) =>
        RulesVersion(entry(9), table(rules, on: threePeople));

    CrossingUnderRules judge(
      RulesVersion rules, {
      ActorId? author,
      TrajectoryAddress? at,
      AddressInExternalSystem? mission,
      Set<ActorId> okayedBy = const {},
      Duration after = Duration.zero,
    }) => rules.crossingUnderRules(
      author: author ?? leeSlack,
      at: at ?? fromLegal,
      mission: mission ?? finance,
      okayedBy: {for (final by in okayedBy) by: after},
    );

    TypeMatcher<CrossingAllowed> allowedUnder(
      String name, {
      Set<PersonName> okays = const {},
    }) => isA<CrossingAllowed>()
        .having((c) => [for (final r in c.rows) r.row], 'rows', [row(name)])
        .having((c) => c.rows.single.okaysCounted, 'okaysCounted', okays);

    Matcher noRowFor(String author) => isA<NoRowCouldLetItGo>()
        .having((c) => c.author, 'author', person(author))
        .having((c) => c.version, 'version', entry(9));

    // Each ask as `okay from` its people in name order.
    String described(CrossingAsk ask) => switch (ask) {
      AskOkayFromOneOf(:final people) =>
        'okay from ${(people.map((p) => '$p').toList()..sort()).join(', ')}',
    };

    Matcher asking(Set<String> asks) => isA<CrossingNeedsFirst>().having(
      (c) => {for (final ask in c.asks) described(ask)},
      'asks',
      asks,
    );

    test('goes under a row that needs nothing, naming its author', () {
      final rules = version([send('legal-out', where: InMission(legal))]);
      expect(
        judge(rules),
        allowedUnder('legal-out')
            .having((c) => c.version, 'version', entry(9))
            .having((c) => c.author, 'author', person('lee'))
            .having((c) => c.rows.single.met, 'met', const NeedsNothingFirst()),
      );
    });

    test('says whether no row covers it, or the author is on no list', () {
      expect(judge(version([])), noRowFor('lee'));
      expect(
        judge(version([send('anyone-anywhere')]), author: strangerSlack),
        isA<AuthorOnNoList>().having((c) => c.version, 'version', entry(9)),
      );
    });

    test('a row covers only its who, its where and its missions', () {
      final rules = version([
        send(
          'hart-legal-to-finance',
          who: Person(person('hart')),
          where: InMission(legal),
          to: ToMission(finance),
        ),
      ]);
      expect(
        judge(rules, author: hartTeams),
        allowedUnder('hart-legal-to-finance'),
      );
      expect(judge(rules, author: leeSlack), noRowFor('lee'));
      expect(judge(rules, author: hartTeams, mission: ops), noRowFor('hart'));
      expect(
        judge(
          rules,
          author: hartTeams,
          at: trajectoryAt(financeThread, finance),
        ),
        noRowFor('hart'),
      );
      expect(
        rules.crossingUnderRules(
          author: hartTeams,
          at: null,
          mission: finance,
          okayedBy: const {},
        ),
        noRowFor('hart'),
      );
    });

    test('an okay counts only from an account whose person the row names', () {
      final rules = version([send('needs-hart', needsFirst: needsHart)]);
      expect(judge(rules), asking({'okay from hart'}));
      expect(judge(rules, okayedBy: {mayaSlack}), asking({'okay from hart'}));
      expect(
        judge(rules, okayedBy: {strangerSlack}),
        asking({'okay from hart'}),
      );
      expect(
        judge(rules, okayedBy: {mayaSlack, hartSlack}),
        allowedUnder('needs-hart', okays: {person('hart')})
            .having((c) => c.author, 'author', person('lee'))
            .having((c) => c.rows.single.met, 'met', needsHart),
      );
    });

    test('an okay from anyone needs someone on the list', () {
      final rules = version([
        send(
          'needs-anyone',
          needsFirst: NeedsOkayFrom(
            const Anyone(),
            answerWithin: AnswerWithin.ofSeconds(3600)!,
          ),
        ),
      ]);
      expect(
        judge(rules, okayedBy: {strangerSlack}),
        asking({'okay from hart, maya'}),
      );
      expect(
        judge(rules, okayedBy: {mayaSlack}),
        allowedUnder('needs-anyone', okays: {person('maya')}),
      );
    });

    test('the author never okays their own words, under any account', () {
      final rules = version([
        send(
          'needs-anyone',
          needsFirst: NeedsOkayFrom(
            const Anyone(),
            answerWithin: AnswerWithin.ofSeconds(3600)!,
          ),
        ),
        send(
          'hart-needs-hart',
          who: Person(person('hart')),
          needsFirst: needsHart,
        ),
      ]);
      expect(
        judge(rules, okayedBy: {leeSlack}),
        asking({'okay from hart, maya'}),
      );
      expect(
        judge(rules, author: hartTeams, okayedBy: {hartSlack, hartTeams}),
        asking({'okay from lee, maya'}),
      );
      expect(
        judge(rules, okayedBy: {leeSlack, mayaSlack}),
        allowedUnder('needs-anyone', okays: {person('maya')}),
      );
    });

    test('never asks for an okay only the author could give', () {
      final rules = version([
        send(
          'needs-lee',
          needsFirst: NeedsOkayFrom(
            Person(person('lee')),
            answerWithin: AnswerWithin.ofSeconds(3600)!,
          ),
        ),
      ]);
      expect(judge(rules), noRowFor('lee'));
      expect(judge(rules, okayedBy: {leeSlack}), noRowFor('lee'));
      expect(judge(rules, author: hartSlack), asking({'okay from lee'}));
      final leeAlone = RulesVersion(
        entry(9),
        table(
          [
            send(
              'needs-anyone',
              needsFirst: NeedsOkayFrom(
                const Anyone(),
                answerWithin: AnswerWithin.ofSeconds(3600)!,
              ),
            ),
          ],
          on: PersonAccounts.of({
            person('lee'): {leeSlack},
          }),
        ),
      );
      expect(judge(leeAlone, okayedBy: {leeSlack}), noRowFor('lee'));
    });

    test('every okay a row counts is named, whatever order they came in', () {
      final rules = version([
        send(
          'needs-anyone',
          needsFirst: NeedsOkayFrom(
            const Anyone(),
            answerWithin: AnswerWithin.ofSeconds(3600)!,
          ),
        ),
      ]);
      final both = allowedUnder(
        'needs-anyone',
        okays: {person('hart'), person('maya')},
      );
      expect(
        judge(
          rules,
          okayedBy: {hartTeams, mayaSlack, hartSlack, strangerSlack},
        ),
        both,
      );
      expect(
        judge(rules, okayedBy: {mayaSlack, strangerSlack, hartSlack}),
        both,
      );
    });

    test('an okay counts only for a row it came in time for', () {
      NeedsOkayFrom within(int seconds) => NeedsOkayFrom(
        const Anyone(),
        answerWithin: AnswerWithin.ofSeconds(seconds)!,
      );
      final rules = version([
        send('short', needsFirst: within(1)),
        send('long', needsFirst: within(600)),
      ]);
      expect(
        judge(rules),
        isA<CrossingNeedsFirst>().having(
          (c) => {
            for (final ask in c.asks.whereType<AskOkayFromOneOf>())
              ask.answerWithin.seconds,
          },
          'limits',
          {1, 600},
        ),
      );
      CrossingUnderRules after(int seconds) => judge(
        rules,
        okayedBy: {hartSlack},
        after: Duration(seconds: seconds),
      );
      final okays = {person('hart')};
      expect(
        after(1),
        isA<CrossingAllowed>().having(
          (c) => {for (final r in c.rows) r.row: r.okaysCounted},
          'rows',
          {row('short'): okays, row('long'): okays},
        ),
      );
      expect(after(2), allowedUnder('long', okays: okays));
      expect(after(600), allowedUnder('long', okays: okays));
      expect(after(601), isA<CrossingNeedsFirst>());
    });

    test('names every row that lets it go now, each with its own need', () {
      final free = send('lee-freely', who: Person(person('lee')));
      final gated = send('needs-hart', needsFirst: needsHart);
      for (final rows in [
        [free, gated],
        [gated, free],
      ]) {
        expect(judge(version(rows)), allowedUnder('lee-freely'));
        final both = judge(version(rows), okayedBy: {hartSlack});
        expect(
          both,
          isA<CrossingAllowed>().having(
            (c) => {
              for (final r in c.rows) r.row: (r.met, '${r.okaysCounted}'),
            },
            'rows',
            {
              row('lee-freely'): (const NeedsNothingFirst(), '{}'),
              row('needs-hart'): (needsHart, '{hart}'),
            },
          ),
        );
      }
    });

    test('a rules file needing a projection is refused', () {
      expect(
        () => RulesTable.fromJson(
          tableJson([
            send('projected').toJson().withFields({'needsFirst': 'projection'}),
          ]),
        ),
        refusedNaming('needsFirst'),
      );
    });

    test('rows only add: any covering row whose need is met lets it go', () {
      final rules = version([
        send('needs-hart', needsFirst: needsHart),
        send('ops-freely', to: ToMission(ops)),
      ]);
      expect(judge(rules), asking({'okay from hart'}));
      expect(
        judge(rules, okayedBy: {hartSlack}),
        allowedUnder('needs-hart', okays: {person('hart')}),
      );
      expect(judge(rules, mission: ops), allowedUnder('ops-freely'));
    });

    test('rows of other kinds never let a crossing go', () {
      expect(judge(version([choose('anyone-settings')])), noRowFor('lee'));
    });
  });

  group('a fetch', () {
    final ledger = Origin.parse('https://ledger.example')!;
    final rules = RulesVersion(
      entry(3),
      table([
        MayFetch(
          name: row('finance-reads-ledger'),
          where: InMission(finance),
          grant: GrantToFetch(
            FromAddressesUnder(
              AddressPrefix.of(ledger, PathPrefix.parse('/api/')!),
            ),
            const GoesAsNobody(),
            keeps: const KeepsWholeBody(),
          ),
          needsFirst: const NeedsNothingFirst(),
        ),
      ]),
    );
    final path = WebPath.parse('/api/accounts')!;

    test('names the row and version that allowed it', () {
      final grant = rules
          .fetchGrantFor(
            ledger,
            path,
            const GoesAsNobody(),
            at: trajectoryAt(financeThread, finance),
          )
          .now;
      expect(grant?.row, row('finance-reads-ledger'));
      expect(grant?.version, entry(3));
    });

    test('is refused outside the row\'s where', () {
      expect(
        rules
            .fetchGrantFor(
              ledger,
              path,
              const GoesAsNobody(),
              at: trajectoryAt(legal, null),
            )
            .now,
        isNull,
      );
    });

    test('is not let through by a call-settings row', () {
      final onlySettings = RulesVersion(entry(4), table([choose('any')]));
      expect(
        onlySettings.fetchGrantFor(
          ledger,
          path,
          const GoesAsNobody(),
          at: null,
        ),
        isNull,
      );
    });
  });
}
