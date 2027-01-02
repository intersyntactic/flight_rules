# is_flight_rules

A trajectory's flight rules, in two parts:

- the **rules table**, which is live: what may leave this machine, to where,
  as whom, and which call settings each person may choose. The flight director
  decides every action against the newest version, so a grant taken away
  reaches trajectories already open.
- the **makeup** a trajectory is fixed with when it is admitted: whether its
  programs have a network, the programs it may run and needs, and the tools
  it is given.

The design, and the reasons for it, are in
[doc/design/rules-table.md](doc/design/rules-table.md).

## The rules table

Each row grants one thing, somewhere, under a name unique in the table.
Rows only ever add, so an action is allowed exactly when some row covers
it, and nothing decides which row wins. No two fetch rows, nor two
web-request rows, may be able to grant one request: for a trajectory both
cover, going as the same account (or both as nobody), to an address both
reach. A table holding two such rows is refused and the refusal names
both, even when they agree, so the order of rows never decides what a
response keeps or where it may be redirected. An any-address row reaches
every address under no account, so it can't sit beside a row going as
nobody for a trajectory it covers. A mission row and a trajectory row count
as covering one trajectory, since the rules don't say which mission a
trajectory's address is in.

```dart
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
```

The columns are closed sets, so a row the flight director couldn't enforce can't
be written:

- **who**: `Anyone` on the people list, or one `Person`. An account on no
  one's list is covered by no row, not even `Anyone`. In the file a person
  is always an object, `{"person": "hart"}`, so a person named `anyone`
  can't collide with the keyword.
- **where**: `Anywhere`, `InMission(address)` for every trajectory in a
  mission, or `AtTrajectoryAddress(address)` for one trajectory, written
  `{"atTrajectoryAddress": address}`. A trajectory's place is a
  `TrajectoryAddress`, its address and the one it sits inside, and
  `InMission` groups them with is_conversation_vocabulary's
  `missionAddress`, so the docking station and the rules agree which
  mission a trajectory is in.
- **allows**, one class per kind: `MayChooseCallSettings`,
  `MaySendToMission`, `MayFetch`, `MayMakeWebRequests`,
  `MayPost`, `MayPostApprovalCard`,
  `MayPostRefusalNotice`, `MayStream`, `MayFollowRedirect`,
  `MayFetchFromAnyAddress`, `MayMakeWebRequestsToAnyAddress`,
  `MayCreateFromBuiltFile` and `MayRunProgram`. Each carries only the columns it
  uses: a fetch row names no person, since a tool's fetch is the agent's
  act, and an any-address row names no account, so it can't hand one to a
  site the agent picks.
- **needs first**, on a crossing and on every row that lets the agent act:
  `NeedsNothingFirst`, or `NeedsOkayFrom(who, answerWithin:)`. A
  call-settings row, a redirect row, an approval-card row and a stream row
  have no such column, so a model call, a card or streamed text can never
  wait for a person.

Every lookup is on a `RulesVersion` and answers with the row that allowed
it and the version, so the logbook can say why something was allowed:

- `choiceUnderRules(chooser:, at:, settings:, effortChosen:)`: what the
  version says about a call-settings choice. `ChoiceAllowed` names
  every row that lets the chooser's person choose those settings there; a
  refusal says why: `ChooserOnNoList`, or `NoRowCoversChoice` naming the
  person. Each names the version, since a refusal is recorded too.
- `crossingUnderRules(author:, at:, mission:, okayedBy:)`: what the
  version says about a person's words crossing to another mission.
  `CrossingAllowed` names every row that lets them go now, each with the need
  met and every person whose okay counted; a refusal is `AuthorOnNoList`, `NoRowCouldLetItGo`, or
  `CrossingNeedsFirst` naming what to ask for: an okay from one of some
  people (never the author, whose own okay never counts).
- `callSettingsGrantFor(newestAllowedChoice:, at:)`: what the next model
  call goes as. `FromStartingModel` when no one chose; `ChosenUnderRow`
  while any row the flight director's decision named, looked up again by name,
  still covers the choice, naming those that do; `WithdrawnToStartingModel`
  when none does, or the chooser's account is no longer that person's, so
  the call falls back and the person can be told. Each names the version
  it was decided under. Generic over the flight director's decision type, which
  this package can't name.
- `fetchGrantFor`, `savingToFileGrantFor`, `webRequestsGrantForMethod`,
  `createFromBuiltFileGrantFor`, `runGrantFor` and `postGrantFor`, as
  below, each taking the trajectory's `at`. Each answers `GrantedNow`,
  `GrantedOnceOkayed` with who could okay it and how soon, or null.
- `RulesTable.personWhoMayOkay(actor, needs)`: whose okay an account gives,
  or null when it doesn't count. A person the row names may okay an action
  they asked for themselves, so an okay isn't a second pair of eyes. Everyone
  in the conversation may see the whole approval card, so it keeps nothing
  private from them either.
- `refusalNoticeGrantFor`: the notice shape and account to say in that
  something was refused, or null. It never needs an okay, since the words are the
  flight director's.
- `RulesTable.fromJson` refuses a file holding a row nothing acts on yet: a
  `MaySendToMission`. It refuses a setting nothing acts on too, as below.
  `RulesTable.of`, for tables built in Dart, takes them.
- `approvalCardGrantFor`: the card shape and account to ask in, with the shape
  that replaces the card once it is answered, or null
  when no card can be posted to this trajectory's conversation.
- `streamGrantFor`: the shape and account a model call's text may stream
  in and as, or null.

Whether a refusal is a withdrawal is the same lookup against an older
version: if the version the trajectory's last allowed request relied on would
have let this one through, the grant was withdrawn.

Every `fromJson` here refuses with checked_json's `JsonFieldException`, which
says where the fault is and what belonged there, and repeats nothing it read:
`` `rules[1].allows.grant.from.patterns[0].path` is not a path pattern ``. The
place starts where the value was read from, so pass a value on with
`json.value('by')`, not `json.raw('by')`, to keep the way to it. An unknown key
is named by its place among its object's keys in alphabetical order, counting
from 0: `rules[0]{2}` is the third. One refusal is a plain `FormatException`:
two rows that can't stand together, since it names the earlier row.

`RulesTable.fromJson` is strict, and reads the wire form shown in the
design doc. It names its `format`, so a reader can refuse one it doesn't
know rather than misread it. A faulty part of the people list is named
under `people.`.

## Grants

```dart
newest.fetchGrantFor(graph,
    WebPath.parse('/v1.0/drives/b!abc/items/01F:/Report.docx:/content')!,
    GoesAsAccount(graphReader), at: trajectoryAddress);
    // the folder grant's row, its version, and the redirect it may follow
newest.postGrantFor(at: trajectoryAddress);
    // the shape to draw the post in, the account it goes as, its row
```

A request names the one grant it goes as: nobody, or an account by name.
Only a row going as exactly that answers it.

Each grant method returns the row that allowed the request and its version,
not just yes or no, so the flight director can record why it was allowed. It
returns too the `redirects` the request may
follow, is_web_request_vocabulary's `RedirectRule`, which the flight director hands
to the driver in the `GrantedRequest`. It is the grant's own limit carried
whole, never one cut from the request's path: an addresses-under grant
gives `RedirectsStayUnder` its own prefix; a post grant, the endpoint's
own prefix; a pattern grant and an any-address row, `FollowsNoRedirect`,
unless `MayFollowRedirect` rows cover the trajectory, when it is one
redirect to any of their sites. `fetchGrantFor` also answers
`redirectRows`, the rows that gave the redirect, so the flight director can record
them.

- Fetch rows and web-request rows are kept apart, so a grant to make
  requests to a site never lets the trajectory read from it, and the
  reverse. Each grant is where *and* who the request goes as: an account
  or nobody. An address is
  never granted alone, and a path reaches under a prefix only when it goes
  deeper than it, so `/v1.0/drives/abc/` reaches neither `/v1.0/drives/abc`
  nor `/v1.0/drives/abcdef/`. `/` is the whole site.
- `FromPathsMatching.of(origin, patterns)`: a fetch grant for a site where
  no prefix can bound a read. Microsoft Graph, for one, names a file in a
  folder as `{folder}:/{name}:`, a segment that isn't `{folder}`, and a
  file read by its own id doesn't name its folder at all. A `PathPattern`
  spells one route a read may take, and every other route is refused
  rather than checked. Each segment is a literal, compared decoded as a
  prefix compares it, or `{name}`: one segment naming one thing, never
  empty, and once decoded only what is_web_address_vocabulary's
  `PathSegment.parse` accepts: no `/`, `\` or `:`, nothing that folds to
  one, no control character, not only dots, and from a set of letters,
  digits and ordinary punctuation; optionally followed by a fixed suffix,
  as in `{name}:`. A pattern may hold one `{folders}`: any number of
  segments, none included, each what a bare `{name}` takes, after literals
  only and before a `{name}`. So `/items/ROOT:/{folders}/{name}.docx:/content`
  reaches a file in ROOT or in any folder under it, and nothing else. **On
  Graph, the literal before `{folders}` must end in `:`**, as `ROOT:` does:
  Graph reads what follows as folder names only after that colon. Without it,
  `/items/{folders}/{name}` also matches `/items/X/permissions` and every other
  item in the drive, and in a create row `/items/X/content`, which replaces the
  file X. This package can't tell, so it is the operator's sign-off.
  There is
  no other wildcard; a literal can't hold a `*`, so no pattern reads as one. A pattern names at least two segments and starts with a
  literal. Its query may carry only the options it lists, each once and
  each with a comma-separated list of words drawn from the option's own
  `wordsFrom`, so `$select=name,size` can narrow a listing and
  `$expand=children` can't widen it. The words are an allow-list, never a
  pattern: Graph lists each file with a `downloadUrl` that downloads it
  signed in as nobody for no `$select`, `$select=*` and
  `$select=name,content.downloadUrl`, and a spelling nobody tried could do
  the same. An option the pattern says it `mustCarry` makes a read without
  it refused, so a bare `/children` never matches. An option's name is
  letters after one `$`, or dot-separated letters after an optional `@`,
  as Graph's `@microsoft.graph.conflictBehavior` is; a path spells the `@`
  as `%40`, and the pattern compares names decoded. A read it grants follows
  no redirect of its own: a pattern bounds exactly the paths it spells, and
  no prefix cut from one bounds a redirect as tightly. Only the sites of a
  `MayFollowRedirect` row can send it on.
  A folder with `#` in its name, such as `C#`, can't be spelled in a pattern, and
  two prefix rows that differ only after one clash. Name it by its item id.
- `savesToFile`: a fetch grant may add
  `"savesToFile": {"mostBytes": <1 to 16 MiB>}`, is_web_request_vocabulary's
  `SavesBodyToFile`. A fetch then saves the body to a file the trajectory
  never reads, in a folder only the drivers reach, and keeps none of it:
  only the file's sha256, size and type come back. Without it no fetch
  under the grant saves one, and an any-address row can't carry it.
  `savingToFileGrantFor` answers from the row `fetchGrantFor` would, only
  when that row carries it, and returns it as `saves`; `fetchGrantFor`
  refuses a plain fetch such a row covers, so the file's bytes never come
  back under it.
- `MayCreateFromBuiltFile(name:, where:, grant:)`: a trajectory may create
  something at a path one of the grant's patterns matches on its `origin`,
  as its `account`, by a PUT whose body is a built file: one a program
  wrote to the suit's `built/` folder, of at most the grant's
  `sendsBuiltFile.mostBytes` (1 to 16 MiB). Which program built it is the
  program row's to decide. Written
  `{"kind": "createFromBuiltFile", "grant": {"origin": …, "patterns": […],
  "account": …, "sendsBuiltFile": {"mostBytes": …, "method": "put"},
  "keeps": …, "refusesOverwriteBy": {"option": …, "word": …}}}`. The row
  names the method because the consent the driver is sent does, and the
  reader refuses any but `put`, since no site yet creates from uploaded
  bytes by another. `keeps` is a `jsonFields` rule without `morePages`; it
  follows no redirect.

  **It never replaces.** A PUT to a path that already holds something
  replaces it unless the site is told not to, and Graph replaces by
  default. So `refusesOverwriteBy` is required, and the reader builds it
  into every pattern as a query option the path must carry once, with
  exactly that word as its whole value: not a list holding it, not twice,
  not in another case. A pattern may not name that option itself. For
  Graph it is `{"option": "@microsoft.graph.conflictBehavior", "word":
  "fail"}`, which a path spells `%40microsoft.graph.conflictBehavior=fail`:
  a web path never holds a raw `@`. This package knows no site's
  vocabulary, so it can't check that a site honours the pair where a
  pattern points: **a row naming the wrong option or word, or a pattern
  where the site ignores it, grants writes that replace, and both are the
  operator's sign-off.** For Graph the option governs a create by name
  under a parent, `/items/<parent>:/{name}:/content`; a pattern addressing
  an existing item by its id, `/items/{name}/content`, replaces it.

  A create row's patterns are spelled with no `%` escape and match their
  literals, and the suffix after `{name}`, as written, byte for byte:
  `01W:` is never matched by `01W%3A`. The name between them must be
  spelled as `PathTemplate.fill` writes it (`PathSegment.encoded`), and is
  then decoded and checked.
  Each folder a `{folders}` stands for is held to the same. A PUT by path
  makes the folders that are missing, so such a row also lets the agent make
  folders under that place.

  `createFromBuiltFileGrantFor(site, path, method:, at:)` is the
  only lookup that answers from such a row, and only for a PUT, with
  `({row, version, account, sendsBuiltFile, keeps})`; the caller refuses a
  proposal going as anyone but `account` and grants it only by
  is_web_request_vocabulary's grant for a built file, which no other grant
  gives. No two such rows may share a path, whatever accounts they name.
- `MayRunProgram(name:, where:, grant:)`: a trajectory may run the
  grant's `program`, when its makeup lets it run that program too: a run
  needs both. Written `{"kind": "runProgram", "grant": {"program": …,
  "stdin": …, "flags": […], "stdout": …, "timeLimit"?: <seconds>}}`.
  `stdin` is `{"kind": "none"}`, `{"kind": "text", "mostBytes": <1 to 1
  MiB>}` or `{"kind": "fetchedFile"}`, a file the web driver fetched,
  which the program driver reads and the trajectory never does. `flags` is
  every argument the program is given, none of them optional: each
  `{"flag": "--<words>", "wholeNumber": {"from": …, "to": …}}`, given once
  as the flag then digits in bounds, in any order. There is no free-text
  argument, so no row can hand a program a path, and a run must be in the
  driver's root folder. `stdout` is is_program_request_vocabulary's
  `StdoutRoute` (the outcome, a built file of at most N bytes of the
  `contentType` the row names, such as
  `application/vnd.openxmlformats-officedocument.wordprocessingml.document`,
  so the operator signs off the type, or a text
  window of at most N characters; at most 16 MiB and 1,000,000 characters;
  a `fetchedFile` stdin never goes with the outcome, only a window or a
  built file),
  and `timeLimit`, when given, shortens
  the driver's own. `runGrantFor(program, args, at:)` checks the proposed
  `Args` itself and answers `({row, version, timeLimit, stdout, stdin})`;
  the caller sends `stdout` and `timeLimit` on its allow, never taking
  them from the proposal. No two such rows may name one program for one
  trajectory.
- `MayFollowRedirect(name:, where:, to:)`: a fetch by a trajectory the
  row covers, whose grant follows no redirect of its own, may follow one
  redirect to any of `to`'s sites (a `RedirectsTo`), fetched under no account:
  the signed download a Graph `/content` read answers with, on the drive's
  own SharePoint site. Written
  `{"kind": "followRedirect", "to": [<https origin>, …]}`, with at least
  one site, each on https. Every such row covering a trajectory adds its
  sites, so no row is chosen over another, and with none a trajectory's
  pattern grants follow no redirect. A grant that follows redirects of its
  own, such as a prefix grant, keeps them. A fetch is never sent on
  to its own site, so a row listing only that site gives it nothing. The
  sites apply to fetches only, never to web requests.
- `MayFetchFromAnyAddress` and `MayMakeWebRequestsToAnyAddress`: any
  address, under no account, following no redirect of their own (a fetch
  may still follow a `MayFollowRedirect` row's sites; a web request never
  does), for one person's own
  box where they trust the agent with everything. They have no account
  column, so a request as someone still needs a row for its site. A rules
  version is a logbook entry, so the logbook shows whenever one is in force.
- `keeps`: every fetch and web-request grant, and both any-address rows,
  says what of a response reaches the trajectory, as
  is_web_request_vocabulary's `ResponseBodyRule`: `{"rule": "wholeBody"}`,
  or `{"rule": "jsonFields", "fields": {…}}`, an allowlist of JSON fields at
  any depth, each `true` or holding its own fields. A `jsonFields` rule
  may add `"morePages": true`: the kept body then also says, as `true` or
  `false` under `@morePages`, whether the site (Microsoft Graph, or any
  OData service) wrote an `@odata.nextLink`. The link itself, a full
  address that can carry a token, never comes back. A grant writes it as
  `"keeps"` beside `from` or `to` and `goesAs`, and an any-address row
  beside its `kind`. It is required, so no row keeps the whole body without
  saying so. `fetchGrantFor` and `webRequestsGrantFor` answer the row's
  rule as `keeps`, and the flight director copies it whole into the granted
  request, where `GrantedRequest.under` refuses one that doesn't pair with
  what the request proposed to keep. An allowlist names fields, not what
  they hold, and one name can mean two things: a Graph listing's `url`
  under `thumbnails`, and `webUrl` under an anonymous sharing link's
  `link`, are links that work without an account. Name the fields a tool
  needs, as a folder listing keeps `value`'s `name`, `size`,
  `lastModifiedDateTime` and `folder`. No name holding `@` can be kept,
  so Graph's `@microsoft.graph.downloadUrl` never can.
- Format: every table is `v6`, and a reader refuses any other. In `v6` a
  grant going as one account names it under `account`, and
  every grant row carries `keeps`, and the table carries
  `askWhetherToGoOn`: the plain-text words posted to a trajectory's own
  conversation when its hops run out, holding `{rounds}` exactly once (at
  most 1000 UTF-16 code units, so a character outside the Basic
  Multilingual Plane, such as most emoji, counts as two; no other brace, no
  control character but newline). Its refusal names the field, never the words.
- Settings by place: three lists beside `rules`. Each entry has a `where`, and
  permits nothing: a post still needs its row, and a shape's own
  `maxRequestsPerPost` still holds.
  - `refusalNotices`, `"tell": "everything" | "replies" | "nothing"`: which
    refusals a conversation is told about. Unset is `replies`.
  - `noticeLimits`, `"mostNotices": <whole number from 1> | "noLimit"`: how many
    of those may go out since a person last wrote there. Unset is no limit.
  - `replyLengths`, `"mostMessages": <whole number from 1> | "noLimit"`: how
    many messages one reply may be split into. Unset is no limit.

  The narrowest place wins, the trajectory's own address, then its mission,
  then `anywhere`, and a place listed twice in one list is refused, so order
  decides nothing. `refusalsToldAt(at)`, `noticeLimitAt(at)` and
  `replyLengthAt(at)` answer from them.
  `fromJson` requires the three lists. **Nothing acts on `everything` or on
  `replyLengths` yet, so it refuses the word, and a `replyLengths` that isn't
  empty.** Every program that reads the table must move to the release that
  accepts a setting before a rules file uses it.
- Posts: a table holds `postShapes`, each a connector's is_conversation_vocabulary
  `PostShape` that an agency signed, by a name its rows use. A `MayPost`
  row names one shape and whom the post goes as: an account,
  never nobody. A shape fits the endpoints
  of its `platform` that pin exactly its pin names, so one agency can post
  to Slack and WhatsApp side by side, and to Slack's direct messages
  (`channel`) beside its threads (`channel`, `thread_ts`). The reader
  refuses two post rows that could cover one trajectory with shapes that
  fit the same endpoints, whatever each goes as, and a row naming a shape
  the table doesn't hold. `postGrantFor` takes the trajectory's
  `PostEndpoint` inside its `TrajectoryAddress`, which the caller builds
  from the one start entry naming both, and answers with the
  one row whose shape fits it, only when the shape admits the endpoint's
  values too: the shape, `to` (the endpoint
  itself), the account, the row and the version. The flight director
  passes these to `OrdinaryPostGrant.of` and records the shape's id. The reader
  refuses a table where a web-request row, a fetch row under a prefix or by a
  pattern with a `{name}` or `{folders}` blank, or a row creating from a built
  file reaches where a row posts, streams, or shows a
  card or a notice, as the same account, or as any account when the row is a
  card or a post needing an okay:
  a raw request would skip the shape, the conversation and any okay.
  Beside a card row a fetch by any pattern counts, blank or not, since it could
  return the card with its buttons' secrets, and so does any address on the
  card's site. For any other row only its shape's base counts, so sign a base
  that covers the whole API.

## The makeup

```dart
final makeup = TrajectoryMakeup.of(
  programsNetwork: ProgramsNetwork.noNetworkOfTheirOwn,
  programsItMayRun: [git, pandoc],
  programsItNeeds: [git],
  givenTools: [listCaseFolder],
); // null unless every program it needs is one it may run, and no two
   // given tools share a name
```

A program it may run can be missing from a machine; one it needs can't,
and the check against the machine's programs happens when the trajectory
starts. Reading, writing and running a program carry nothing off the
machine by themselves; a program leaves only through its own network,
which `programsNetwork` decides. With `sharesThisMachinesNetwork` the web
grants limit only the web driver.

`givenTools` are is_tool_definition_vocabulary `OneActionTool`s, written
inline, so the admission that starts a trajectory records exactly what it
was given, keyed by `ToolName` in the order listed. A tool grants nothing:
the flight director decides each action it proposes against the newest rules
table, so a tool whose grant is taken away is still given, and every
request it makes is refused.

`TrajectoryMakeup.runningAnyProgram(programsNetwork:, programsItNeeds:,
givenTools:)` is a makeup that may run any program (`AnyProgram`), for one
person's own box where they trust the agent with everything. Otherwise
`programsItMayRun` is `ListedPrograms`.

`TrajectoryMakeup.fromJson` takes the makeup as checked_json's
`VouchedJsonValue`: the caller's claim, made where the makeup's author is
known (such as the verified admission that carried it), that no model wrote
any of it. Only then may a refusal of a tool's call name the fields its
schema declares. Never vouch for JSON a model could have shaped; this
package never vouches for anything itself. It reads `{"programsNetwork": …,
"programsItMayRun": […] or "anyProgram", "programsItNeeds": […],
"givenTools": […]}`; every key is required, an unknown one is refused, a
word other than `anyProgram` is refused, and a tool `OneActionTool.parse`
refuses makes the makeup unreadable. It takes a required `check`, a
`ProposalCheck` it hands each tool's proposal to, so a tool proposing what
the reader refuses is refused when the makeup is read; a reader that checks
each tool itself passes `ProposalCheck.none`. A reader on 0.19.0 or older refuses
`anyProgram` rather than reading it as no programs.
