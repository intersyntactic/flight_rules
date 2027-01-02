# The rules table: per-person, per-conversation permissions

Status: flight_rules' part is built (`lib/src/rules_table.dart`): the row
types, the people list, `callSettingsGrantFor`, and the fetch and
web-request lookups naming their row and version, and the crossing lookup
`crossingUnderRules`. The `commander` field is not
built yet: it changes the file format. Rules are live, and a withdrawn choice
falls back and tells the person (Nick, 28
Nov). Fetch and web-request grants are live rows too, since trajectories stay
open for days to weeks (Nick, 28 Nov).

## What Nick asked for (27 Nov 2026)

- Call settings **bind**. The model, account and effort a person chooses are
  what the flight director sends every call with. The loop can only ask for a
  change.
- Rules for messages between missions **differ per mission**.
- The most general shape. A simple default, with permissions that can be
  decided down to a fine grain: different people can have different settings
  in different situations.
- A "situation" is **a conversation or channel**.
- One human on Slack and on Teams is **one person**.
- Custom rules are **rows in a table**.

## The idea in one paragraph

The rules become a table. Each row grants one thing, to someone, somewhere,
perhaps after something else has happened first. Rows only ever add: no row
takes away what another gave. So an action is allowed exactly when some row
covers it, and nothing has to decide which row wins. When the flight director allows
something, it records the row that allowed it, so the logbook can always
answer "why was this allowed, and for whom?". This is how web requests already
work: `webRequestsGrantFor` returns the row that allowed it, not a yes.

## The columns

| Column | Holds | Cases |
|---|---|---|
| who | whose action the row covers | `anyone` (any named person in the conversation), or a person from the people list |
| where | which conversation | `anywhere`, or a mission (a channel) |
| allows | what the row lets them do | choose call settings, send to another mission, fetch, or make web requests |
| needs first | what must happen first | nothing, or an okay from someone |

Not every kind of row has every column. A row is a sealed case per kind of
`allows`, each carrying only the columns it uses: fetch and web-request rows
have no `who` and no `needs first` (see [Fetch and web-request
rows](#fetch-and-web-request-rows)).

Each column is a closed set of cases (a sealed class), so a row the code
can't enforce can't be written. A new kind of permission is a code change,
because the flight director can only enforce what it has code to check.

### who

- `Anyone`: any **named** person in the conversation. An event that names no
  person (`TranslatedEvent.from` is null) is covered by no row at all, not
  even `Anyone`. It gets the trajectory's `startingModel` and can't choose
  anything else.
- `Person(name)`: a person from the people list, under any of their accounts.

There is no row keyed by a bare `ActorId`: Nick wants one person, not one per
account.

In the file, `anyone` is the bare word and a person is always an object,
`who: {person: hart}`. `anyone` is a valid `PersonName`, so writing a person
as a bare name too would let a person called `anyone` collide with the
keyword. With the two written differently, no name is reserved and none can
collide.

### The commander

Nick ruled on 28 Nov that each mission has exactly
one commander, named in a `commander` field of its rules. Left unset, it is
the coordinator bot of whoever started the mission (such as CAM). Every
crossing to another mission goes out through the commander. The
`SendToMission` rows decide whether it may go and what it needs first.

The commander is an agent, not a person, so it never appears in `who`. A
crossing row's `who` names the people whose words may be sent, and its
`OkayFrom` names the people who must okay them. Who may change the
commander is whoever edits the rules file, and since rules are live, the
change reaches open trajectories at their next crossing.

The flight director's decision on a crossing records the commander that sent it,
as its `ActorId` (an `agent:` id), beside the row's name and the
`PersonName`s it resolved for `who` and `OkayFrom`. The `commander` field can
change between rules versions, so the record names the agent itself, not
"the commander", and still answers "who sent this" after the field changes.

### where

A mission is a channel, or a chat with no threads, and each conversation in
it with its own address (a Slack or Teams thread, or the chat itself) is one
trajectory, as the docking station's README puts it.

- `Anywhere`
- `InMission(AddressInExternalSystem)`: every trajectory in that mission.
- `AtTrajectoryAddress(AddressInExternalSystem)`, written
  `{"atTrajectoryAddress": address}`: the one trajectory at that address.
  Some addresses exist only once someone has posted, so this row may be
  written after its trajectory is admitted. Live rules are what make it
  reach the trajectory: the flight director reads the newest rules at every action.

The docking station's rules file is already a table with only this column:
`default` is an `Anywhere` row, and `byMissionAddress` holds `InMission`
rows. This design adds the other three columns. The docking station's
operator command refuses to write a version with a row whose `InMission`
names a channel it doesn't let in, as its reader refuses one today. That
check is the command's: `RulesTable.fromJson` can't make it, since it
doesn't know which channels are let in.

### Each row has a name

Every row carries a `RuleName`, unique in the file, such as
`hart-opus-anywhere`. The flight director records that name as what allowed an
action, so "why was this allowed?" leads back to a line someone wrote, wherever
the row was copied to.

### When rules change: live (Nick, 28 Nov)

Today the docking station reads the rules file once, at service start, and
copies the rules into each trajectory's admission, so a change, including a
grant taken away, reaches only trajectories started after a restart. That was
the alternative, called frozen. It was turned down because a permission
taken away has to reach the trajectories already open.

Instead, the rules file is written to the logbook as a versioned entry, and
the flight director decides each action against the newest version. It matches
`where` itself, with `missionAddress` from is_conversation_vocabulary
0.2.1, which the docking station calls too: a trajectory's mission is its
`containingAddress`, or its own address for a chat with no threads, the
rule the docking station's `AddressesLetIn` keeps today. One function, so
the two can't disagree about which mission a trajectory is in. A change
reaches every open trajectory at its next action. The record names the version
and the row.

"Newest" means the newest rules entry **before the action's proposal in
logbook order**, never the newest when the flight director happens to decide, so
replaying the logbook decides the same way every time. A version is that
entry's `EntryId`, with no counter of its own, and a decision lists it in
`reliedOn`. The flight director keeps the newest rules in memory, updating them
when a rules entry passes as it follows the chain, so deciding costs a
match over the rows, not a logbook read.

- **Only the table and the people list are live.** A trajectory's makeup
  (`programsItMayRun`, `programsItNeeds`, `givenTools`) stays fixed at
  admission, so a new version can't take away a program partway through a
  step. Fetch and web-request grants are rows in the table, so they are
  live: taking one away refuses the next request, which harms nothing
  already running. The makeup is one for every mission: the per-mission
  override, which could give a mission its own programs and tools, is
  given up, since only the live grants needed to vary by mission.
- **The rules entry is its own logbook kind**, which the sender table lets
  only the docking station's user write. The flight director decides each action
  against the newest rules entry written before that action's proposal. The
  logbook keeps one order, so "newest" always has one answer.
- **A row is the same row across versions when it has the same name.** At
  each call the flight director looks up the rows the decision named, by name, in
  the newest version, and checks that one still covers that person and those
  settings. Fixing a typo keeps every choice made under the row. Narrowing,
  removing or renaming a row withdraws a choice only when no other row its
  decision named still covers it.
- **`FromStartingModel` names the rules version it came from**, since
  `startingModel` can change between versions too.
- **A call whose choice is withdrawn falls back and tells the person**
  (Nick, 28 Nov). It goes as the newest `startingModel`, recorded as
  `FromStartingModel`. The flight director can't post, so its decision records
  that the choice was withdrawn. The program that writes the trajectory's
  posts reads that and tells the person; whether that's the loop or the
  docking station is still to settle with them. The alternative, refusing
  the call until someone chooses again, was turned down: a trajectory that
  stalls until someone happens to look is worse than one that keeps going
  on the default and says why.
- **A reader reads only its own format** and refuses any other, so a table
  written for another reader is never half read.
- **A new version is written by an operator command**, not by watching the
  file: a one-shot command (beside `close_trajectory`) reads the file,
  reads it back strictly, and writes it as the next version. It refuses to
  write a version it can't read back. The docking station also reads the
  newest rules from the logbook rather than from the file, so it and the
  flight director never decide on different versions.
- **No rules entry yet means refuse.** The docking station writes version 1
  before it admits anything. An action with no rules entry before its
  proposal is refused, whatever it is.
- **A newest entry the flight director can't read means refuse, not fall back.**
  Skipping it to decide on the version before would bring back any grant it
  took away. Refusing everything until a readable version is written fails
  safe. The command refusing unreadable versions, and the sender table
  letting only the docking station write the kind, keep this from happening
  by accident.
- **Each rules entry names its format, and a reader reads only its own.**
  A log is read only by the lifetime that wrote it, so a new format comes
  with a fresh logbook: the rules version in the new format is written
  first, then the readers that know it start. A reader refuses any other
  format whole, so a table written for another reader is never half read.
  `v4` is the only format: every grant row says what of a response it
  `keeps`, and the table holds `askWhetherToGoOn`, the words posted when a
  trajectory's hops run out.

### allows

Each kind of row is its own class, named for what it grants:

- `MayChooseCallSettings(account, models, effort)`: the person may choose
  that account, with a model `models` covers (`AnyModel`, or `OneOfModels`),
  at an effort `effort` covers (`AnyEffort`, or `EffortUpTo` a level).
  Effort compares by `Effort.rank`, so a level this code doesn't know ranks
  above every limit and is refused, and a limit this code doesn't know
  can't be written. Every choice names a level (the one the dialog shows),
  so there is no "provider's default" for a limit to judge. These rows
  replace `modelSignInsCallsMayGoOutAs`: the accounts calls may go out as
  are the ones the rows name.
- `MaySendToMission(to)`: a message may cross to the mission `to`
  (`ToMission`, or `ToAnyMission`), sent by the mission's commander.
- `MayFetch(grant)` and `MayMakeWebRequests(grant)`: the `GrantToFetch` and
  `GrantToMakeWebRequests` grants, moved into rows. The `May`
  keeps them apart from the tool action `Fetch` in
  is_tool_definition_vocabulary. A fetch grant may add `savesToFile` (a
  byte cap): such a row only saves bodies to files the trajectory never
  reads, answered by `savingToFileGrantFor` from the row `fetchGrantFor`
  would choose, and `fetchGrantFor` refuses every plain fetch it covers, so
  its `keeps` never lets the document's bytes out. A web-request grant answers every
  method under its prefix, until rows name their methods.
- `MayCreateFromBuiltFile(grant)`: the trajectory may create, never
  replace, at the paths the grant's patterns match, by a PUT whose body is
  a built file of at most the grant's bytes. Every pattern must
  carry the grant's `refusesOverwriteBy` option exactly once, with exactly
  its word, so the site refuses a write where something already is. Only
  `createFromBuiltFileGrantFor` answers from it. The row doesn't limit the
  file's content type: the flight director sends only a file this
  trajectory's own run built, as the type that run's row signed. So a table
  whose run rows build two types lets either go out under one create row.
- `MayRunProgram(grant)`: the trajectory may run the grant's program, its
  makeup allowing it too, with stdin as the grant allows, arguments only
  its whole-number flags, in the driver's root, its stdout routed and its
  time bounded as the row says. Only `runGrantFor` answers from it.
- `MayPost(goesAs, shape)`: the trajectory may post into its own
  conversation as `goesAs` (an account,
  never nobody), drawn in the table's post shape named `shape`. Shapes are data
  a connector declares and each agency signs once (Nick, 19 Dec 08:43); a
  connector may publish several for one platform, such as Slack with link
  previews on or off, and the agency's row names the one it signed (Nick,
  19 Dec 08:48). The relay vouches only the endpoint's pinned values, so
  this row is the only place a shape is chosen. A shape fits the endpoints
  of its `platform` that pin exactly its pin names, so a Slack direct
  message (`channel`) and a Slack thread (`channel`, `thread_ts`) each
  need a shape, and an agency can sign both. Two post rows that could
  cover one trajectory with shapes fitting the same endpoints are
  refused, whatever each goes as, so no order among rows ever picks the
  shape or the account. A row can't name a shape for another platform's
  conversation, since it covers only endpoints its shape fits.
  `postGrantFor` answers with the shape, the endpoint, the account, the
  row and the version, and only when the shape admits the endpoint's
  values, such as a pinned `serviceUrl` lying under one of its `within`
  prefixes.
  A table is refused when a web-request row, a fetch row under a prefix or by
  a pattern with a `{name}` or `{folders}` blank, or a row creating from a
  built file could reach where a post, card, notice or stream
  row sends, as the same account, or as any account when that row is a card
  or a post needing an okay:
  a raw request would skip the shape, the pinned conversation and any okay,
  and could forge a card. `where` doesn't matter here: it says who sends a raw
  request, not which conversation it lands in. Nor do the segments after the
  shape's base, since an API has other ways to post than the one it names. A
  blank counts because the agent chooses its text, up to 255 characters, and
  some sites act on a plain read. A fetch by a pattern with no blank is
  allowed, except beside a card row: it reads the one address the row spells, and its options take only
  listed words.
- What holds a post to its conversation is who writes the message (Nick, 29 Dec
  2026). The connector hands back only what goes in the places a shape names;
  the flight director fills in the address, the conversation and the fixed
  settings. Nothing checks what a place holds, so an okay covers the words on
  the approval card, and the connector is trusted to post those words. Whoever
  signs a shape checks that every field saying where a message goes, who it is
  from or what kind it is, is fixed or pinned, never a place.
- `MayPostApprovalCard(goesAs, shape, answeredShape)`: the trajectory's own conversation
  may be shown a card asking a person to okay an action another row covers.
  `shape` names a card shape, which a `MayPost` row can't, and this row
  can't name any other. It is its own kind so that it has no `needsFirst`
  column: a card never waits for a card, and an agent that may not post
  freely can still ask. The card shows the action it asks about, so anyone
  in the conversation reads that text before it is okayed.
  Each of its buttons carries a secret, and a platform may return a message
  with its buttons' data. So don't sign a fetch or web-request row, as any
  account, that returns raw messages from a conversation where cards are
  posted: the agent would read the secret in the approve button. It approves
  nothing alone, since a press must also arrive as a listed person's. The
  reader refuses the rows above, and beside a card row a fetch by a pattern with
  no blank too, whatever account it goes as. Here any address on the site the card is
  posted or changed through counts, not only those under its shape's base: a base
  may be as narrow as one tenant, and the same API may answer at another path.
  For any other row only the base counts, so sign a base that covers the whole
  API. The reader can't see another host that returns the same messages,
  as Microsoft Graph may for Teams, so whoever signs the table checks for one.
  `answeredShape` names what replaces the card once it is answered, for everyone
  (Nick, 28 and 30 Dec 2026). One row names both, so a card can't be allowed
  that could never be finished: its buttons would stay. It names an
  answered-card shape, a kind no other field may name, of the card's own
  platform, driver and site, that accounts for every pin the card has.
  `approvalCardGrantFor` answers with both shapes, and only where both admit the
  conversation. **It doesn't judge the words:** whoever posts the card first
  checks that the answered shape holds its content with the longest result it
  could end in, or the buttons could never be taken away.
  A raw request may reach neither address, and no post row may
  post, as any account, where cards are changed: either could rewrite a card
  before anyone answers it. For that check both addresses must be written
  plainly, or the table is refused: fixed segments in printable ASCII with no `/`,
  `\`, `?` or `#`, at most 16 segments, and at most 8 prefixes for a pinned base.
  It compares whole addresses, so whoever signs a post shape on a card's site
  checks that it can't reach the same call by another path.
  Nothing is granted, card or post, where a value that fills a segment of the
  address holds a `/`, `\`, `?` or `#`. The change goes out under this same row and never needs an okay.
  **Reading this row isn't a sign that cards are ready to switch on.** No card
  has been posted or pressed on a real platform yet, and trying one takes a
  rules file that holds the row. So nothing here holds cards back: an agency's
  file gets the row only after every program that reads the table is on a
  release that accepts it, and Nick says yes.
- `MayPostRefusalNotice(goesAs, shape)`: the trajectory's own conversation may
  be told that something was refused. `shape` names a notice shape, a kind of
  its own that no other row may name. Nothing here stops a post shape from
  looking the same, so whoever signs the shapes checks that an agent's post
  can't pass for a notice. The words are one of the flight director's own
  sentences, so the row has no `needsFirst`, and a notice goes out even where the agent's posts need
  an okay. It is the permission; `refusalNotices` and `noticeLimits`, below, say
  which refusals it is used for and how often. The agent can still cause one, by
  being refused.
- `MayStream(goesAs, shape)`: a model call's text may stream into the
  trajectory's own conversation while the call runs
  (https://github.com/intersyntactic/flight_director/issues/125). Each
  message is the whole text so far, drawn in `shape`, and replaces the one
  before. An empty one withdraws the text. `shape` names a live text shape, a
  kind of its own that no other row may name: it has one place, for the text,
  and is handed to the pinned conversation, never sent as web requests, since
  each request would create a message and none could be withdrawn. A post or a
  notice must be told from streamed words too, or it would read as text about to
  be replaced. So beside any stream row, wherever each row applies, a shape that
  a post row or a refusal-notice row names needs a field
  that is fixed in both shapes, to different values, as xflow's `kind` is
  `posted` or `liveText`. The field is at the top of both bodies. This holds
  for shapes of the same platform and driver, both sent to a pinned
  conversation.
  Text goes out before anyone sees
  the whole answer and can't wait for a person, so a table is refused when a
  stream row and a `MayPost` row needing an okay could cover one trajectory
  on one platform: the words would be out before the okay. "Stream a
  preview, approve the final post" can't be written.
- `MayFollowRedirect(sites)`: a per-mission setting, and with no row the
  default is nowhere. A fetch whose grant follows no redirect of its own
  (a pattern grant, or an any-address row) may follow one redirect to any
  of the sites of every such row covering the trajectory, under no
  account, never to the fetch's own site: an unsigned hop there would
  reopen paths the grant had confined, and the flight director refuses that
  request. A Graph `/content` read answers with a signed download on the
  drive's SharePoint site, and a team site and a OneDrive are different
  sites, so a row lists several. The row is keyed by `where` alone and
  names no grant row, and rows only add. No two grant rows can cover one
  fetch: a table holding two fetch rows, or two web-request rows, that
  could grant one request (a trajectory both cover, the same `goesAs`, an
  address both reach) is refused, even when they agree, so the order of
  rows never decides what a response keeps or which redirect applies. An
  any-address row reaches every address under no account, so it can't sit
  beside a row going as nobody whose `where` meets its own. A grant that follows
  redirects of its own keeps them and gains none, because the wire carries
  one redirect rule per request, and joining a signed same-prefix rule to
  an unsigned one would let an outside site pick a hop that goes out
  signed. flight_rules folds the sites into `fetchGrantFor`'s answer, with
  the rows that gave them, so the flight director copies the redirect rule whole
  and records why.
- `MayFetchFromAnyAddress` and `MayMakeWebRequestsToAnyAddress` (Nick,
  3 Dec): any address, under no account, following no redirect of their
  own (a fetch still follows the mission's `MayFollowRedirect` sites; a web
  request follows none). The stack
  stays secure and multi-user by default, and also has to serve one person
  on their own box who trusts the agent with everything. Every other
  column already had a wildcard. These rows have no account column, so
  "trust the agent" never becomes "trust every site the agent visits": a
  request as someone still needs a row naming its site.

### needs first

Every crossing row says it, and every row that lets the agent act: fetches,
web requests, posts, creations and runs. The key is required, so a row that
leaves it out is refused rather than read as needing nothing. The lookups
answer `GrantedNow` or `GrantedOnceOkayed`, two cases of a sealed class, so a
caller can't take a grant without seeing that it waits for an okay.

These rows have no such column: a call-settings row, since a person is the
one acting and a model call must never wait for one; a redirect row, since a
redirect is followed in the middle of a fetch; an approval-card row; and a
stream row.

- `NeedsNothingFirst`
- `NeedsOkayFrom(who, answerWithin:)`: someone `who` covers okays that exact
  action, within `answerWithin` (1 second to 30 days) of being asked. `who`
  is `anyone` on the people list, one person, or any of two or more. The
  rules have no clock, so the caller judges the time. A table is refused when
  no one on its people list could give the okay a row needs.

**Don't use an approval to keep something private from the conversation it is
asked in.** Everyone there may see the whole approval card, whoever may answer
it (Nick, 29 Dec 2026).

For an agent's action, the person who asked the agent for it may okay it, as
long as the row names them. So a row that needs an okay does not guarantee a
second pair of eyes: if `who` is `anyone`, whoever asked can approve. To have
someone else decide, name only people who won't be the ones asking. For a
crossing, the okay is trajectory_runner's "decided like
  a declassification", so it is always someone other than the author: the
  author's own okay counts for nothing, under any of their accounts, even
  where `who` covers them (Nick, 3 Dec).

`crossingUnderRules` answers a crossing as `CrossingAllowed` (the author's
person, and every row that lets it go now, each with the need met and every
person whose okay counted), or
refuses it as one of:
- `AuthorOnNoList`;
- `NoRowCouldLetItGo`: no row covers it, or every row that does needs an
  okay only the author could give;
- `CrossingNeedsFirst`, naming what the flight director could ask for, any one of
  which would let it go: `AskOkayFromOneOf(people)`, the people on the list
  the row's `okayFrom` covers except the author. It names people rather than the
  row's `okayFrom`, so the flight director never has to
  work out that the author is excluded, and never asks them.

Rows only add, so the first covering row whose need has happened allows
it, and the flight director never chooses between rows.

Call-settings rows need nothing first: the person choosing is the one
acting.

#### What the need rests on, and nothing records yet

`crossingUnderRules` takes `okayedBy` (every account that okayed this exact
text in the sending conversation, and how long after being asked) as an
argument. Nothing in the stack
produces it yet: the flight director has no record of an account okaying a text.

Whatever builds it must give the flight director its own record, read from what it
saw happen, never from the crossing's proposal. The lookup trusts its
arguments, so an `okayedBy` the agent can state is an agent okaying its own
crossing. An okay is a person's message in the sending conversation naming
an exact text, so the flight director must tie it to that text by content, not by
the agent quoting it.

## The people list

A name is at most 64 characters. An answered approval card says who answered
it, so a layout with room for 64 can finish a card whoever answers. Without a
limit, one long name could leave a card with its buttons for good. A layout's
own limit counts what escaping and wrapping add, and each hyphen is shown as a
space, a place to wrap. So test a layout with 64 letters, and with 64
characters that are letters and hyphens in turn, `a-a-a-…`.

```
people:
  hart: [slack:T01/U9, teams:acme/4f2…]
```

A person's name, with every account that is theirs. The list lives in the
rules file. Only whoever edits that file can link two accounts, because
linking an account to `hart` hands it Hart's permissions. An account may
appear under at most one person. A row naming a person not on the list
makes the file unreadable, as an unknown program does today. A decision
records both the `ActorId` and the `PersonName` it resolved to, so the
logbook answers "for whom" even after the list changes.

The types are `PersonName` and `PersonAccounts` in is_shapes 0.6.1
(https://github.com/intersyntactic/shapes/pull/25), beside `ActorId`.
`PersonAccounts` can't be built with an account under two people, or with a
person who has no accounts, since a row naming that person could never
match. Its `fromJson` reads the value of `people`, and names the faulty part
relative to it, so the rules reader prefixes `people.`.

## Binding call settings

1. A person chooses settings in the conversation: the More options dialog,
   or the agent proposing "switch to Opus" and the person accepting. The
   docking station writes a **settings choice**, a logbook kind of its own,
   holding the exact settings and the person's `ActorId` from the event they
   wrote. The logbook's sender table lets only the docking station's user
   write that kind, so the loop can't write one. An acceptance carries the
   exact settings it accepts, so a "yes" can't bind something the loop
   swapped in.
2. The flight director reads choosers only from that kind, and asks the newest
   rules version what it says about the choice (`choiceUnderRules`). It
   writes its decision either way:
   - `ChoiceAllowed(rows, person, version)`: the account and model, the
     effort chosen (always a level: the dialog's own when the person
     changed nothing), the chooser's `ActorId`, the `PersonName` it
     resolved to, the names of every row that allowed it, the rules version, and the choice it
     answers. Calls then go at exactly the effort chosen, never one the
     flight director filled in.
   - A refusal, as a logbook entry of its own (Nick, 1 Dec):
     is_flight_director_entries'
     `FlightDirectorRefusedCallSettingsChoice`, naming the trajectory, the
     choice entry it answers, the chooser, and a sealed `ChoiceRefusal`
     reason. Two reasons come from this package's answer:
     `ChooserOnNoList(version)` (the account is under no one on the people
     list) becomes `ChooserIsOnNoList(rules:)`, and
     `NoRowCoversChoice(person, version)` (the person is on the list, and no
     row covers the choice there) becomes `NoRowLetsPersonChoose(person,
     rules:)`. The flight director adds its own two, `NoRulesEntry` and
     `UnreadableRules(entry:)`, from before there is a version to ask. A
     refused choice changes no call: calls keep going as the newest allowed
     choice, or `startingModel`.

   The agent loop tells the person each choice's outcome as a post:
   allowed, refused, or later withdrawn (Nick, 1 Dec).
3. Every model call takes its account, model and effort from the newest
   allowed choice, or from `startingModel` when there is none. The loop no
   longer sends them: `ModelCall` shrinks to its request (airlock-api's
   breaking change).
4. At each call, `allowsModelCall(account) → bool` becomes
   `callSettingsGrantFor(…) → CallSettingsGrant?`, a sealed result:
   - `FromStartingModel`: no choice was made, and the call goes as the
     rules file's `startingModel`, granted by whoever wrote the file.
   - `ChosenUnderRow(decision, rows)`: the call points at the flight director's decision
     on the newest choice, which already names its rows. Rows overlap (in the
     examples below, both `everyone-sonnet` and `hart-claude-anything` cover
     Hart choosing Sonnet), so the decision names every row that allowed the
     choice, and it stands while any of them still does. The order of the rows
     decides nothing. A row the decision didn't name never stands in.
     `rows` are the ones that still allow it, so the call's record never names
     a row the newest version no longer has.
   - `WithdrawnToStartingModel(decision, version)`: no row the
     decision named still covers the choice in the newest rules version, or the
     chooser's account is no longer that person's, so the call goes
     as that version's `startingModel`, and the record says which choice
     was withdrawn so the person can be told. The flight director records it as
     is_flight_director_entries' `FlightDirectorWithdrewCallSettingsChoice`.

   It never returns null for a model call: a withdrawn choice falls back.
   So every call's record says which applied, and "why" has one answer.

## Examples

```
rules:
  - name: everyone-sonnet
    who: anyone   where: anywhere
    allows: choose claude-team, models: [claude-sonnet-5-5], effort up to high
  - name: hart-claude-anything
    who: {person: hart}   where: anywhere
    allows: choose claude-team, any model, any effort
  - name: hart-gpt-in-finance
    who: {person: hart}   where: in mission teams:19:finance@thread.v2
    allows: choose openai-team, models: [gpt-5]
  - name: legal-to-finance
    who: anyone   where: in mission teams:19:legal@thread.v2
    allows: send to mission teams:19:finance@thread.v2
    needs first: okay from hart
  - name: finance-reads-ledger
    where: in mission teams:19:finance@thread.v2
    allows: fetch from addresses under https://ledger.example/api/, as nobody,
            keeping the whole body
```

## Settings by place

Rows only ever permit. Three settings can also turn something down, so each is a
list of its own beside `rules`, and permits nothing (Nick, 29 Dec 2026):

- `refusalNotices`: which refusals a conversation is told about, `everything`,
  `replies` (refused posts and model calls) or `nothing`. Unset is `replies`.
- `noticeLimits`: how many notices may go out since a person last wrote there,
  a whole number or `noLimit`. Unset is no limit.
- `replyLengths`: how many messages one reply may be split into, a whole number
  or `noLimit`. Unset is no limit.

They are separate lists so that a narrow entry for one never drops a wider
entry for another. The narrowest place wins: one trajectory's address, then its
mission, then anywhere. At most one entry of each kind covers a trajectory, so
the order of a list decides nothing.

Nothing acts on `everything` or on `replyLengths` yet: the flight director tells
a conversation of refused replies only, and limits a reply by its post shape's
`maxRequestsPerPost` alone. A file that used one would be believed and not
obeyed, so the reader refuses the word, and a `replyLengths` that isn't empty.
The format holds them already, so accepting one later is a release, not a new format. Every program
that reads the table, among them docking_station, deck_chief and the flight
director, moves to that release before a file uses it.

## As the logbook entry holds it

`RulesTable.toJson`, read back strictly by `RulesTable.fromJson`. A closed
choice is a bare word for its keyword case and a one-key object for a case
that carries a value, so no value can be read as a keyword:

```json
{
  "format": "v6",
  "askWhetherToGoOn": "We've gone {rounds} rounds without a person. Should we keep going?",
  "startingModel": {"account": "claude-team", "model": "claude-sonnet-5-5"},
  "people": {"hart": ["slack:T01/U9", "teams:acme/4f2"]},
  "postShapes": {"slack_no_previews": {"platform": "slack", "…": "…"}},
  "refusalNotices": [],
  "noticeLimits": [],
  "replyLengths": [],
  "rules": [
    {"name": "posts-on-slack", "where": "anywhere",
     "allows": {"kind": "post", "goesAs": {"kind": "account", "account": "hart-bot"},
                "shape": "slack_no_previews"},
     "needsFirst": "nothing"},
    {"name": "everyone-sonnet", "who": "anyone", "where": "anywhere",
     "allows": {"kind": "chooseCallSettings", "account": "claude-team",
                "models": ["claude-sonnet-5-5"], "effort": {"upTo": "high"}}},
    {"name": "finance-reads-ledger",
     "where": {"inMission": "teams:19:finance@thread.v2"},
     "allows": {"kind": "fetch", "grant": {"from": {"…": "…"},
                                           "goesAs": {"kind": "nobody"},
                                           "keeps": {"rule": "wholeBody"}}},
     "needsFirst": "nothing"}
  ]
}
```

**A file holds only rows something acts on.** `RulesTable.fromJson` refuses
`sendToMission`, such as `legal-to-finance` above: it would be believed and not
obeyed. The release that accepts a kind says so in the changelog, and every
program that reads the table moves to it before a file uses the row. Until then
its form can change without a new format, since no accepted file holds one. A
new kind of row never needs a new format either: old files still read, and an older reader refuses it.

A `RulesVersion` pairs a table with the `EntryId` of the entry that wrote
it, and every lookup is on it, so each answer carries its row and version.

What stays fixed at admission is `TrajectoryMakeup`: `programsNetwork`,
`programsItMayRun`, `programsItNeeds` and `givenTools`. It replaces
`FlightRules`, whose name meant "what may leave this machine", which is now
the table's. It no longer checks that each given tool's fetch is one some
grant could let out, since the grants change under it. Admission doesn't
check it either: refusing a new trajectory a tool that open trajectories keep would
treat one withdrawn grant two ways, against "a tool stays given, and its
requests are refused", and would make admission depend on a rules version.
Instead the operator command should refuse to write a version under which a
given fetch tool of an open trajectory could never fetch, unless the
operator passes a flag saying the withdrawal is meant. No such check exists. A
warning couldn't report its own absence; a refusal fails loudly and decides
the same way on replay. The flag is one word on the command line, since
withdrawing a grant is the safe direction and must never be slow to do.
Service start only warns, since refusing there would stop the service on a
version already written.

## What changes, and who does it

| Where | Change | Session |
|---|---|---|
| shapes | `PersonName`, `PersonAccounts` (additive, 0.6.1, needs no window) | shapes-6e |
| flight_rules | the row types, `callSettingsGrantFor`; rows replace `modelSignInsCallsMayGoOutAs`, `fetchesMayReach` and `webRequestsMayReach`; the grant lookups return the row's name and version | flight-rules-55 |
| airlock_api, airlock | the settings entry, binding, `ModelCall` without model and account; `Deny` gets a sealed reason in place of its `String` (`NoRowCovers`, `GrantWithdrawn`, `NoRulesEntry`, `UnreadableRules`, and a catch-all for today's refusals), and `Allow` names its row and rules entry, in is_airlock_api 0.27.0 behind `decisionFormat` | airlock-api-b2, airlock-d5 |
| docking_station | the rules file's people list and named rows; writing each version of the file to the logbook | docking-station-97 |
| infra | a new rules-file format, so an infra window and a fresh logbook (the one-shape rule) | infra-95 |

All of these are breaking, so they should ship as one batch, in one window.

## Fetch and web-request rows

Nick, 28 Nov: trajectories stay open for days to weeks. A grant fixed at
admission would then outlive its being taken away by that long, and web
requests are the channel words most easily leave by. So these grants are
live, and they are rows.

**Live** needs only the versioned rules entry: the flight director checks each fetch
and web request against the newest version, as it does a model call.

**Rows**, rather than a live copy of today's lists, so that `where` has one
encoding and one matching function. Keeping the lists would need a second
way to say "only in this mission" (the per-mission override map), and a
second function to match it.

- **No `who`, no `needs first`.** A tool's fetch is the agent's act, not a
  person's, so no person is there to cover or to okay it. These row kinds
  don't carry the columns, so a fetch row naming a person can't be written.
- **The decision names the row and the version.** `fetchGrantFor` and
  `webRequestsGrantFor` return the row's `RuleName` and the rules version
  rather than a yes, with the redirects the request may follow, so the
  logbook answers "why was this allowed?" as it does for every other row.
- **A post row stays relative to the trajectory.** It names a shape, never
  a conversation, so one row covers every trajectory its `where` covers,
  each posting to the endpoint its own start was vouched with.
- **A refusal says the grant was withdrawn**, so the loop can tell "stop
  trying" from an ordinary refusal (the model still sees the tool, and
  will keep calling it), and the person learns why a tool that worked
  yesterday doesn't today. When no row covers a request, the flight director takes
  this trajectory's **last** Allow of the same kind (fetch, or web request)
  and matches the request against the rules version that Allow relied on.
  If a row there covers it, the refusal is `GrantWithdrawn`, naming that
  row and that Allow's entry, so the logbook itself proves it used to work.
  No row to key on survives the withdrawal, which is why the check goes by
  kind, and why the last Allow is enough: it's the rules the trajectory last
  worked under. Every trajectory shares the rules versions, so the flight director
  holds each parsed version once, by its `EntryId`. Per trajectory and kind
  it remembers only two ids: the last Allow's entry, and the rules entry
  that Allow relied on. A version is dropped once no trajectory's last Allow
  names it.
- **Tools stay frozen while their grants go live.** A tool given at
  admission whose grant is taken away is still given, and every request it
  makes is refused. That is the wanted result: the tool can't reach what it
  may no longer reach, and nothing is pulled out from under a running step.

What this costs:

- **A trajectory can gain reach while it runs.** A row added today reaches
  every open trajectory its `where` covers. Rows only add, so this follows from
  live rules, as it does for call settings, but it's new for fetches.
- **A mission can no longer reach less than the default.** Today
  `byMissionAddress` replaces a mission's rules whole, so a mission can
  narrow them. Rows only add, so an `Anywhere` fetch row reaches every
  mission. A file that narrows has to be rewritten as `InMission` rows for
  every mission but the narrowed one, so a new channel reaches nothing until
  someone writes its row. That fails closed, which suits fetches, but it's
  more to write. The live file has no per-mission overrides at all (infra,
  28 Nov), so converting it needs only the default's rows.
- **Admission no longer lists everything a trajectory could reach.** "What could
  this trajectory reach at time T?" is answered instead by the rows whose
  `where` covers it in the rules version that was newest at T. That's one
  logbook read, not a field on the admission.
