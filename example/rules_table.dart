// The README's example, checked by the analyzer and by
// test/readme_example_test.dart, which also holds the README to the lines
// between the markers.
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

final claudeTeam = Account.parse('claude-team')!;
final sonnet = ModelName.parse('claude-sonnet-5-5')!;
final hart = PersonName.parse('hart')!;
final hartOnSlack = ActorId.parse('slack:U0HART')!;
final hartOnTeams = ActorId.parse('teams:29:hart')!;
final financeChannel = AddressInExternalSystem.parse(
  'teams:19:finance@thread.v2',
)!;
final ledgerApi = AddressPrefix.of(
  Origin.parse('https://ledger.example')!,
  PathPrefix.parse('/api/')!,
);
final rulesEntryId = EntryId.parse('0' * 64)!;

/// The newest rules version the README builds.
RulesVersion readmeExample() {
  // README:start
  final table = RulesTable.of(
    askWhetherToGoOn: AskWhetherToGoOnText.parse(
      "We've gone {rounds} rounds without a person. Should we keep going?",
    )!,
    startingModel: ModelAndAccount(account: claudeTeam, model: sonnet),
    people: PersonAccounts.of({
      hart: {hartOnSlack, hartOnTeams},
    }),
    rules: [
      MayChooseCallSettings(
        name: RuleName.parse('hart-claude-anything')!,
        who: Person(hart),
        where: const Anywhere(),
        account: claudeTeam,
        models: const AnyModel(),
        effort: const AnyEffort(),
      ),
      MayFetch(
        name: RuleName.parse('finance-reads-ledger')!,
        where: InMission(financeChannel),
        grant: GrantToFetch(
          FromAddressesUnder(ledgerApi),
          const GoesAsNobody(),
          keeps: const KeepsWholeBody(),
        ),
        needsFirst: const NeedsNothingFirst(),
      ),
    ],
  ); // null when two rows share a name, a row names someone not on the
  // list, or two rows could grant one fetch or web request

  final newest = RulesVersion(rulesEntryId, table!);
  // README:end
  return newest;
}

void main() => print(readmeExample().rules.toJson());
