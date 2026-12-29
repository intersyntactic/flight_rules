# Mission roles: who may change a running mission's tools

Status: design, not built. **Un-tempered (provisional).** All four rounds
of /design-temper returned RECAST (`TEMPER-mission-roles.md`), and this is
the fold of all four. Round 4 struck round 3's fold at Nick's call 6; its
findings were narrower than any round before, and none touched the core.
**`RulesVersion.couldEverFetch` was removed in 0.34.0**, since nothing called
it. This design relies on it, so it has to be rebuilt first, answering for
rows that save a file as well as rows that don't. No `write_rules_version`
check over open trajectories exists either.
Trust boundary: it changes what the airlock trusts. Lead:
flight_rules. Owners: flight_rules (role rows in the rules table, and the
catalogue version), the airlock (decides each change), docking_station (writes the
change entry and stamps new starts), trajectory_runner (routes one mission
entry to the trajectories it reaches), agent_loop (offers the model the tools
its history says it has now; it already finds the makeup there,
`trajectory_history.dart` `admittedMakeup`), is_tool_definition_vocabulary
(`GivenTools`), the model drivers (sending a past call whose tool is gone),
infra (the rows, and the catalogue of tool sets).

## Why

Mission 4436d2ab (26HA039) has had no tools since 7 Dec. It started at
04:25Z with an empty set of given tools, and docking_station 0.17.0 records
a mission's makeup only when the mission starts (`lib/src/decided.dart:234`,
`_start`) and drops it only on `MissionEnded` (`:132`). Nothing changes it in
between, so a reprinted set in infra
(https://github.com/intersyntactic/infra/pull/68) never reaches a live
mission.

Nick ruled (8 Dec, 19:37 to 19:49, through infra-57):

1. Roles, held by people and by agents. A mission's commander, and other
   roles, decide things like who may change the tools, and whether anyone
   may.
2. A change of tools reaches every open trajectory in the mission by
   default, and that is a setting.
3. Tool sets come both from a catalogue and written freely.
4. "A role can only hand down powers it holds itself, and every power has a
   ceiling in the operator's reviewed table." The operator's table stays
   reviewed in infra, pinned by sha256 and written by `write_rules_version`.
5. The type is named `GivenTools`.

Round 1 proposed narrowing parts of 1, 3 and 4. Nick answered each (20:47 to
20:55), set out under "Nick's calls": agents may hold tool-changing power,
off by default; hand-down is one hop; free sets are pinned before use; and
a change reaches every open trajectory by default.

## Words

- **Given tools**: a trajectory's `OneActionTool`s, the tools its model can
  call by name. The type is `GivenTools`, in is_tool_definition_vocabulary,
  so "no two tools share a name" is a property of the type, not a check
  every holder repeats.
- **Makeup**: given tools plus `programsItMayRun`, `programsItNeeds` and
  `programsNetwork` (`TrajectoryMakeup`).
- **Catalogue version**: a logbook entry of its own kind, written only by
  the operator's catalogue command, holding every set the operator has
  pinned, whole, each as its content id (is_content_id) and its bytes. It
  is not part of the rules table (Nick's call 7), so pinning a set never
  changes the rules format.
- **Catalogue set**: a `GivenTools` in the newest catalogue version.
- **Power**: something a holder may do to a running mission.
- **Role**: a name the rules table gives a bundle of powers within a
  mission.
- **Holder**: a person from the people list, named by `PersonName`, or an
  agent, named by its `agent:` `ActorId`.

## What a tool change switches on

The airlock decides every call's proposal against the rules table, and
knows nothing of tools. So a new tool widens nothing the airlock allows.

It can still put an allowance into use. A live grant that no given tool
could reach, such as an any-address fetch row on a one-person box, starts
being used the moment a tool that proposes such fetches arrives. The rules
table accepted live rows partly because tools stayed frozen ("Tools stay
frozen while their grants go live", `rules-table.md`). Changing tools while
a mission runs ends that freeze, so it has to be reviewed:

- **The operator's pin of a catalogue set is that review, as of its day.**
  Pinning a set says "these bytes, this id", reviewed against the grants
  the table holds then. When a set is pinned, `write_catalogue_version`
  runs `RulesVersion.couldEverFetch` over the set's fetch tools against the
  newest rules version, so a pinned set can't carry a fetch tool that no
  grant could ever let out. The check `write_rules_version`
  already runs for open trajectories reads each trajectory's tools from
  `toolsAt`, not from its admission, since the tools now move.
- **A grant added after a pin meets the pinned sets unreviewed** (Nick's call
  5, below). A broad grant reviewed alone can switch on a fetch tool in a
  set pinned earlier.
- **No unpinned bytes reach a model.** A set the operator hasn't pinned can't
  be given, whoever writes it. Free tool text is prompt-injection text even
  though the airlock fences every call, and once a provider has seen it,
  taking it away doesn't unsee it.

## What may change while a mission runs, and what may not

- **Fixed at admission**: `programsItMayRun`, `programsItNeeds`,
  `programsNetwork`, as the airlock captures them in `noteTrajectoryStart`.
  A change of tools can't touch them, by its type: the entry holds a
  `GivenTools` and nothing else, so a change that restarts a trajectory's
  program runner can't be written (trajectory_runner refuses a trajectory
  whose suit lacks its programs, which holds only while programs can't
  change).
- **Live**: the given tools.

## One entry per change, folded by position

docking_station never re-reads the makeup file, or anything else, for
something already decided: `DecidedSoFar` rebuilds makeups from decision
entries in logbook order. So a change of tools is one logbook entry, written
once, for the mission:

- **`ToolsChanged`** holds:
  - the whole new `GivenTools` and its content id, never a difference, so
    folding never needs the previous set and a lost entry fails loudly;
  - `reach`, a closed set and a required field with no absent case:
    `OpenAndLater` (every trajectory open at this entry, and every one
    started after it), `LaterOnly` (only trajectories started after it), or
    `These(trajectories)` (named at the allow; one closed by this entry gets
    nothing). Nick's default, decision 2, is written by whoever asks: the
    operator command and a person's command write `OpenAndLater` in full
    unless the asker chooses otherwise, and an agent never chooses it (see
    "An agent acts"). A decoder never supplies the widest case for a
    missing field;
  - the allow it was copied from (below), which names the acting holder, the
    root of their power, and the rules version it was decided under.
- **Only the docking station's user may write it.** The logbook's sender
  table already gives rules versions and settings choices that lock; this
  kind gets the same one, so no quieter writer can hand a model tools.
- **A change's position is the station's copy, and the station copies in
  allow order.** This is how the station already works (docking-station-6e):
  allows and events share one queue, ordered by log position, decided one
  at a time on one chain (`run.dart` `decideWaiting` takes the first
  waiting entry and writes after the tip, rereading if it isn't the tip).
  So an event or start after an allow in the log is decided after its
  copy, and a start after it is stamped with the change. An unanswered
  write exits, and the restart re-reads; a copy that landed marks its allow
  consumed. Copies sit in the order the airlock allowed them, and an older
  set can't land after a newer one.
- **The mission folds, in flight_rules, used by the station and
  trajectory_runner**, pure functions over a mission's admission, close and
  `ToolsChanged` entries:
  - `openAt(mission, position)`: the trajectories started before `position`
    and not closed before it;
  - `startToolsAt(mission, position)`: the mission's first makeup's tools,
    then each `OpenAndLater` or `LaterOnly` change before `position`. The
    station stamps a new start with this, in the start's own entry, written
    once; a restart refolds the log and never re-stamps;
  - routing: a `ToolsChanged` goes to `openAt` at its own position, every
    one for `OpenAndLater`, none for `LaterOnly`, and for `These` the named
    ones still open. A named trajectory that closed between the allow and
    the copy gets nothing, and that is not an error.

  The reach cases are defined only inside these functions. `_makeups`
  (`decided.dart:38`) holds the mission's first makeup, and the station
  keeps the mission's `ToolsChanged` entries beside it; neither is "what
  this mission runs". After a `LaterOnly` change, open trajectories and new
  starts have different tools. `MissionEnded` drops both.
- **The trajectory fold, in flight_rules, used by agent_loop and the
  airlock**: `toolsAt(trajectory, position)` is the trajectory's stamp, then
  each `ToolsChanged` routed to it after its start and before `position`.
  agent_loop sees only its own routed history, and that is all this fold
  needs. The mission folds hold the mission-wide rules (who is open, who
  gets a change); the trajectory fold consumes what they produced.
- **A target in another mission stops the station without writing.** Only
  an airlock bug could produce an allow whose `These` names another
  mission's trajectory. The station checks the targets when it copies, and
  on such an allow it stops without writing (a stop that won't restart,
  as for a decision it can't read). The allow stays unconsumed, the unit
  fails, Nick is paged, and the log stays clean. Writing the entry would
  put one in the log that every reader stops on forever. Readers keep
  their own stop, as a second line against a corrupt log.
- **The content id is over the exact bytes the entry carries.** The entry
  holds `GivenTools.bytes`, the one canonical encoding
  (tool-definition-vocabulary-d1), and the id is hashed from those bytes,
  never from a parse-and-re-encode. Every reader parses those same bytes.
  A writer that emits its own encoding gets a different id and is refused,
  which fails closed. On read-back the station checks that the id matches
  the bytes and stops on a mismatch (`LogbookNoRestartChanges`), as it
  does for a decision it can't read. The id is its own type,
  `GivenToolsId`, so it can't pass as another kind of id.
- **flight_rules gives followers the entry**: `readForTrajectoryFollowers`
  gains a case for `ToolsChanged` carrying the mission and the reach, which
  trajectory_runner routes on.
- **agent_loop folds its own history** (agent-loop-4c, checked against
  `trajectory_history.dart` and `bin/agent_loop.dart`):
  - From the turn after a change that reaches it, it offers the model the
    new set, with one note at the change's place in history ("your tools
    changed: added A, removed X").
  - **A past call's answer comes from the log, its proposal and outcome,
    whatever the tools are now.** Today `_answerTo`
    (`trajectory_history.dart:705`) checks a past call against the current
    tools before reading what happened, so after X is removed every earlier
    call to X that really ran would read as "no tool named X". agent_loop
    fixes this first; it's right even without changes of tools.
  - A call whose action is already proposed stands: the airlock decides it on
    the rules, and a proposal it allowed still runs. A call not yet proposed
    runs only if its tool is in **both** `toolsAt` at the request's position
    and `toolsAt` at the response's position (agent-loop-4c): what the model
    was shown, minus anything removed since. That covers a response that
    came back across a change, either way. A removed tool answers "X was
    taken away", and a tool added after the request was sent can't run,
    since the model never saw its definition and could only have guessed
    the name. Each call in a response with several is judged the same way.
  - **Removing a tool is not a security boundary** (named tradeoff; owner:
    the operator). The airlock decides calls on grants, not tools, so a
    removed tool's request is still allowed if a grant covers it: the rules
    table's "a tool adds no reach", read the other way. To deny an action,
    withdraw the grant. agent_loop is the only place "X was taken away" is
    enforced, and it is exact: a restarted loop reads its whole backlog,
    changes included, before it decides anything, and judging by position
    gives the live run's answer. The one window is designed in: a response
    judged at a position before a change uses the old tools, so its action
    may be proposed after the change has landed. That is at most one
    response's calls per change, and the airlock allows them only if a
    grant still covers them.
  - A summary offers the tools as of its own place.
- **The model drivers send a past call without its tool's definition.** Once
  X is removed, the request no longer defines X, but history holds calls to
  it. Each driver sends such a call in a form that doesn't need X defined.
  There is no per-driver refusal after the fact, because a refusal
  downstream of a durable entry can't unwind it. Instead `ToolsChanged`
  doesn't ship until every live driver can do this, a release gate in
  "Order of work" with a detector: each live driver runs against a fixture
  whose history calls a dropped tool, against its real provider, before
  the gate counts as passed. Which providers need it is for the drivers to
  check. **chat_gpt_driver passed** against the real ChatGPT-plan backend
  (Nick's OK; infra-57 on enspyr-syd, 05:19:12Z 12 Dec, gpt-6.2-sol, sign-in
  cam-chatgpt). The request offered only `get_time`, history held a call to
  `add` and its result, and the model answered from it (`ran`, "42"), so this
  driver needs no fallback. Two limits: the live driver is v0.3.11, whose
  request shape infra-57 checked by reading, not by capturing the upstream
  body; and the past call had no reasoning item, which a real history
  usually has. The claude-code driver's fixture is still to run. The
  fallback, for any driver that fails: for a dropped name only, send each
  past call and its result as plain text ("I called X with …", then the
  result). A tool still defined keeps the structured form, so prompt
  caching doesn't change.
- **A tool name has one body for the whole logbook lifetime.** A
  replacement set that reused `fetch` with a new body would make the
  provider bind old calls to the new tool. Checking each change against the
  trajectories it reaches can't hold this: a name dropped and later re-added
  is absent from `toolsAt` at the re-add, and two allows decided before
  either is copied both check the same tools (round 4). So the rule lives
  where every set's bytes come from: `write_catalogue_version` refuses a set
  in which a name's bytes differ from that name's in any catalogue version
  written before it in this logbook. A new body needs a new name. Every set
  a model can be given is pinned, so no trajectory can ever see two bodies
  under one name, and no change needs checking for it. The driver gate
  covers only dropped names.

## Deciding a change

**The airlock decides; the station writes only what the airlock allowed.**
The station has never read the content of a rules version ("its content is
the airlock's to read", `run.dart`), and checking a pin or a role would put
the operator's reviewed table and catalogue in its trust role. So a change goes:

1. A request to change tools reaches the log. **The request is a sealed
   type**, and the airlock reads the principal from the case, never from a
   field. A reader can't see who wrote an entry: a logbook `Entry` carries
   `id`, `kind`, `previous`, `trajectory` and `recorded`, and no writer
   (is_logbook_client 0.12.0). So each case is its own logbook kind, and
   the kind is the attestation. The logbook's sender table lets only one
   user write it, and that holds for every reader by construction. **The
   dependency** (airlock-39): the airlock trusts the sender table without
   checking it. If the table were misconfigured, or the airlock reached
   the wrong logbook, a `PersonAsks` would read as an `OperatorAsks` with
   nothing to catch it, and in stage 2 the operator is the only principal.
   So the airlock verifying the sender table at startup, and failing closed,
   is a prerequisite of stage 2 (round 4), not an open task beside it. The
   three kinds join the airlock's `answered` set like any proposal, so a
   replay after catching up decides only what has no answer yet
   (`airlock.dart:648`, `:727`). The cases:
   - `OperatorAsks`: written only by the operator command's own logbook
     user (a tool in docking_station's `bin/`, beside
     `close_trajectory.dart`), a sender-table lock like a rules version's.
     That user is its own, separate from the docking station's user and
     from `close_trajectory`'s.
     No path that starts in the conversation can build it;
   - `PersonAsks(event)`: a pointer to the person's own admitted event,
     whose body carries the whole command (mission, set id and reach). The
     airlock derives the effect from the event, so a request can't widen
     what the person asked for;
   - `AgentProposes`: a proposal on the agent's own trajectory, naming a set
     and no reach.

   A hand-down and a take-back are requests of the same three shapes.
2. The airlock decides it against the rules table. **Its allow names one
   whole effect**: the mission, the reach, `GivenTools.bytes` and its id,
   the principal, the root of the principal's power (its rows, or the
   `HandedDown` entry), the rules version, and the request it answers.
3. The station, on reading an allow, copies `ToolsChanged` from it onto its
   decision chain after the tip, naming the allow, in allow order. So its
   position relative to admissions is exact. It writes **at most one `ToolsChanged` per
   allow**, so a re-delivered or replayed allow can't apply an older set
   after a newer one. `DecidedSoFar` keeps the set of allow ids already
   written, as it keeps `_decidedEvents`: on read-back an allow already
   named is skipped, and a second `ToolsChanged` naming the same allow stops
   as `LogbookNoRestartChanges`. Because the station copies the bytes rather than
   composing its own, there is no second copy to compare, and an allow for
   set A can't become a change to set B. The new kind gets `extends:` lines
   like the station's five decision kinds. Reading the airlock's allow is a
   new `reads: grant` for the station (`bin/subscribed_kinds.dart` prints
   it, and infra's manifest lists it); it reads no rules content.

A change is decided against **the newest rules entry before its proposal in
logbook order**, as every action is (`rules-table.md`, "Newest"). The airlock
already does this by construction: its read loop awaits each entry's
decision before it reads the next, so a later rules version can't be noted
before an earlier proposal is decided (airlock-39, `airlock.dart:1005`). Who
holds a role at a point is likewise the rules version newest before that
point, never a read of config at decision time.

The change is allowed when:

- the set it names is in the newest catalogue version before its request,
  by the same "newest before" rule as rules versions. The catalogue version
  carries the bytes, so the airlock re-hashes them from the log and the
  allow carries bytes the pin authorizes; no store outside the log is read;
- its principal is the operator, or holds a power covering that set and
  that reach in that mission (stage 3).

## Roles in the rules table

Two new row kinds, keyed by `where`, which for these rows is `InMission`
only. `Anywhere` can't be written for them, so one row can't retune every
mission's tools.

- `HoldsRole(holder, where, role)`: `holder` (`Person(PersonName)` or
  `Agent(ActorId)`) holds `role` in the mission `where` names.
- `RoleMay(role, where, power, handDown)`: in that mission, a holder of
  `role` holds `power`, and may hand it down when `handDown` is true.

`Power` is a sealed class with one case so far:

- `ChangesToolsTo(sets, reach)`: may cause a `ToolsChanged` giving one of
  `sets`, each a pinned content id, never a label, at `reach`. A person or
  the operator may choose a narrower reach than the power's; an agent's
  proposal names a set only, and its change takes the power's reach, so
  planted text can't choose the blast radius.

Narrowing a row holder is a new rules version. A holder whose row is gone
holds nothing from the next version on, with nothing revoked by hand.
Removing a role doesn't itself change anyone's tools: it ends the power to
make further changes, and tools already given stay until someone changes
them.

`ChangesToolsTo(A, r)` gives no more than `ChangesToolsTo(B, s)` when every
set in A is in B and `r` reaches no more than `s`: `OpenAndLater` covers
both of the others, and `These` and `LaterOnly` don't cover each other
(one reaches only open trajectories, the other only later starts).

## Handing down: one hop

Nick, 20:53 8 Dec: a holder whose power comes from a table row may hand it
down, whole or narrowed, to a person or agent in that mission, and a power
handed down can't be passed on. This is how a commander or admin turns a
power on for one agent without an operator edit.

- **Only a root holder hands down**: a holder through a `HoldsRole` and
  `RoleMay` pair whose `handDown` is true, in the newest rules version
  before the hand-down's request.
- **A `HandedDown` entry** names the giver, the receiver (`Person` or
  `Agent`), the mission, and the power, which gives no more than the
  giver's. It goes through the same three steps as a change of tools: a
  request, the airlock's decision, and the station writing the entry from
  the allow.
- **A handed-down power can't be passed on, by its type.** The power a
  `HandedDown` entry carries is a type with no `handDown` field, and only a
  root holder's request can produce a hand-down. So every chain is one hop
  long, a cycle can't be built, and there is no chain walk and no fixed
  point.
- **An ended hand-down stays ended** (infra-57's proposal). When the airlock
  notes a rules version under which a hand-down's root no longer gives at
  least the handed power (the row is gone, its `handDown` is off, or it was
  narrowed below what was handed), it marks that hand-down ended, in the
  same step, before it reads the next entry. So a root that is removed and
  later restored revives nothing, and the giver hands down again. Narrowing
  then restoring can't revive part of a power either: narrowing below the
  handed power ends the hand-down whole.
- **"Ended" is a pure function of the log, `handDownLiveAt`, in
  flight_rules.** A hand-down is dead at position P if a rules version
  between it and P dropped its root below the handed power, or a take-back
  of it lies between. No entry is written. The airlock may keep the answer
  in memory as it notes each version; it replays the whole log from the
  start on every restart (it subscribes with no starting position,
  `bin/airlock_service.dart:80`), so it rebuilds the same answer. Because
  the definition lives in one shared function, any future checkpoint
  stores nothing the function can't recompute from the log.
- **Deciding a receiver's use**: at a request's position, the receiver holds
  what a `HandedDown` entry earlier in the log gave it, while
  `handDownLiveAt` says it is live there.
- **A take-back names the one `HandedDown` entry it ends**, by entry id, and
  only that entry's giver may write it. A giver who handed down twice takes
  back each one separately.

**The commander stays a field**: exactly one, an agent. Crossings go out
through one agent (the crossing design), and `HoldsRole` rows are additive,
so they could name several. The field stays until crossings have a closed
case for which agent sends. Task 4 builds it as designed.

These rows need a new rules-file format, which deploys as its own window.
**That window ends every open mission**: a new rules-file format brings a
fresh logbook (`rules-table.md:449`, "the one-shape rule"). Stage 2, the
operator's change, needs no new rules format; stage 3 does.

## A person acts by command, carrying the whole command

A person's power is used only by a command the station reads straight from
the conversation, by content, never through the model. The command carries
everything the person chose: the mission, the set's content id and the
reach, as a call-settings choice does, so a bare "yes" leaves no field for
the loop to swap. The airlock derives the whole effect from the person's
own event body, and the `PersonAsks` request is only a pointer to it. It
goes through the same three steps as the operator's request: the airlock
decides it, and the station writes `ToolsChanged` from the allow.

**Whose identity the airlock checks** is the person's, read from their own
event and never from a name the request asserts. The request names the
person's admitted event by id, the same id an `event-admitted-to-mission`
entry carries (`airlock.dart:1072`). The airlock checks through `entryOn`
(`entry_index.dart:87`) that the event belongs to this trajectory and is the
right kind, then reads who spoke from that event's body and checks
`HoldsRole(PersonName)` against it. Neither the station's identity as writer
nor a bot's account counts (airlock-39). This needs each module's
translator to mark a person apart from a bot, from the platform's own flag,
which it can't do today. That is the same prerequisite the hops-left design
already has, not a second one. This is the same plumbing a crossing's okay
needs: a record of what a person said (task 82).

## An agent acts by its own proposal, and its giver owns the risk

An agent may hold a power to change tools (Nick, 20:47 8 Dec: "it is up to
the mission commander / people given the admin role, to make that
decision"). **Off by default** (Nick, 20:48: "default is off of course"):
an agent holds no such power unless a person with the authority turns it
on, and the table can't express it otherwise, since no row means no power.
It uses the power only through its own proposal, which the
airlock decides like a person's request, against the same pinned sets.

**The proposal carries no identity.** The model writes the proposal, and
the model is the thing that obeys planted text, so an id it carried would
be an id the model chose. The airlock resolves the agent from the station's
admission entry for the proposing trajectory, which is to name the agent
that runs it. The airlock already keeps each trajectory's admission
(`_admissionOf`, `decide_reach.dart:74`) and reads it at decision time
(`:114`), and it reads the agent from it through `entryOn`, as the person's path
reads the person's event. It never uses the process user: loops run as
pooled `loop-<n>` users, so a row naming one would grant the power to
whichever trajectory drew that user next. A role naming an agent covers
every trajectory that agent runs in the mission.

**No station decision names an agent today** (docking-station-6e).
`SaidStartsTrajectory` and `JoinStartsMission` (docking_station_api 0.24.0,
`decision.dart:249`, `:315`) carry the event, the mission placement and the
makeup. trajectory_runner picks the pooled loop user, and the station never
sees it. Naming a stable agent needs an agent table for the station to
choose from, and a field in the start decisions. That work belongs with
three of Nick's open calls on docking_station's list, not with this design:
the bot pool's entries, whether the commander is an ordinary leased bot or
a special role, and what happens to a message to a bot not working in the
mission. Until it lands, no agent can use the power, and only the operator
and people write a change.

**The agent proposes through a given tool.** A model can only propose
through a tool it was given, so the change-tools tool is a given tool, and
it must itself be in a pinned set. Nick's "off by default" then holds
twice: the agent needs a row or a hand-down, and a pinned set containing
the tool. On a build where no given tool runs (agent_loop without TEL), the
agent half is dormant.

**The risk is accepted, not removed, and it is named here.** An agent that
holds the power will use it when something in the conversation asks it
to, including text a participant planted. Putting its id on the wire names
the deputy; it doesn't stop it. Whoever gives an agent the power accepts
that: the operator by writing a `HoldsRole(Agent(...))` row, or a root
holder by handing the power down. What bounds the
risk:

- the agent can only give pinned catalogue sets its power names, at the
  reach its power names, so planted text can pick among reviewed sets but
  never write tool text or choose the reach;
- every set was reviewed against the grants of its day when it was pinned
  (call 5 is about grants added later);
- the record names the agent and the root of its power, so the person who
  gave it is answerable from the log.

## Records

Each `ToolsChanged` names the allow it was copied from. The allow names the
acting holder (`PersonName`, an agent's `ActorId`, or the operator), the
root its power came from (its table rows, and the `HandedDown` entry if it
was handed down), the rules version it was decided under, the pinned id,
and the reach. "Who
changed this mission's tools, and on whose authority" is then answered from
the log even after the table changes. The record is a pointer to what the
airlock decided, never a story a later reader trusts instead of re-deciding:
replay folds the rules version and the entry, not the record's claims.

## Order of work

1. **26HA039 is not this design's to fix.** syd runs agent_loop-v0.17.1
   (infra-57, 8 Dec), where given tools run. But the checked_json 0.6
   window includes https://github.com/intersyntactic/agent_loop/pull/115,
   whose `runnableTools` returns no tools at all, of any form
   (`lib/src/tool_calls.dart:44` at 8a9fd72), until TEL publishes an
   evaluator. So when the window deploys, every mission loses its given
   tools, whatever this design does. That is a window question for Nick.
   Before it, the fixes for 26HA039 are ending the mission or a change made
   by hand on 0.17.1; this design's machinery won't be built in time.
2. **The operator's change, no roles.** Prerequisites: the airlock verifies
   the sender table at startup and fails closed; every reader of the new
   kinds (the airlock, trajectory_runner, agent_loop) ships reading them
   before anything writes one. `GivenTools` in
   is_tool_definition_vocabulary 0.12.0, with `TrajectoryMakeup` holding it.
   The catalogue version kind and `write_catalogue_version` (sender-locked
   to its own user; `couldEverFetch` and the one-body-per-name rule on
   pinning), and `couldEverFetch` over `toolsAt`. The operator command in docking_station's `bin/` writes `OperatorAsks`
   under its own logbook user, the airlock decides it, and the station
   copies `ToolsChanged` from the allow in allow order. flight_rules gives
   followers the entry and holds `openAt`, `startToolsAt` and `toolsAt`,
   docking_station stamps new starts, trajectory_runner routes, and
   agent_loop offers the tools after its `_answerTo` fix. Needs no new rules
   format, so open missions survive it. It ships in two parts (call 8):
   - **2a**: reach `LaterOnly` only. A change reaches only trajectories
     started after it, so no history spans two sets, and 2a needs neither
     the driver gate nor the response-across-a-change window.
   - **2b**: reach `OpenAndLater` and `These`, after a fifth strike.
     **Release gate:** a `ToolsChanged` that reaches an open trajectory
     ships only once every live model driver has passed the dropped-name
     fixture against its provider.
3. **Roles**: the new rules-file format (a window that ends open missions),
   `HoldsRole` and `RoleMay`, `HandedDown` and its take-back,
   `handDownLiveAt`, and the airlock
   deciding a person's request and an agent's proposal. The agent half
   needs the station's admission to name the agent (docking-station-6e),
   and a pinned set containing the change-tools tool. The person half
   needs each module's translator to mark a person apart from a bot (each
   module's session).
4. **People's commands**, once the station records what a person said
   (shared with crossing okays). Roles do nothing live until this lands, so
   3 and 4 ship together.

## Nick's calls

Round 1 proposed narrowing parts of the 8 Dec decisions. Nick answered all
four through infra-57 between 20:47 and 20:55, and the doc above follows
the answers.

1. **Handing down. Decided: one hop** (Nick, 20:53 8 Dec, "b"). He turned
   down dropping it. A root holder may hand a power down, whole or narrowed,
   and a handed-down power can't be passed on. Folded above, under
   "Handing down: one hop".
2. **Agents may hold tool-changing power. Decided: yes** (Nick, 20:47 8
   Dec, through infra-57; he turned down the proposal to forbid it). The
   people who give the power own the risk, and the table's ceiling bounds
   it, and it is off by default (20:48). Folded above, under "An agent acts
   by its own proposal".
3. **Free sets go through the catalogue. Decided: yes** (Nick, 20:55 8
   Dec). A freely written set has no fixed template, and the operator pins
   it in a catalogue version before any model sees it. Unpinned
   bytes never reach a provider.
4. **Reach's default. Decided: every open trajectory**, as `OpenAndLater`
   (settled by 20:53 8 Dec, through infra-57). Tesla wanted the commanding
   trajectory only.

Round 3 raised two more:

5. **A pinned set meets grants added after its pin.** A broad grant reviewed
   alone can switch on a fetch tool in a set pinned earlier. (a) Only the
   operator may give a set with a fetch tool; this leaves roles little to
   give, since most tools are fetches. (b) `write_rules_version` lists, for
   every new or widened grant, the pinned sets whose tools it would let
   out, so the operator sees both halves together; with catalogue
   versions, it reads the newest one. (c) Accept it. *Proposed:* (b).
   Open; round 4 asks that it be settled before stage 2 ships.
6. **A fourth strike. Decided: yes, before stage 2** (Nick, 16:56 11 Dec).
   Round 4 ran (RECAST 3 of 3), and its findings are folded above. Nick
   approved the driver fixture for chat_gpt_driver, which passed.

Round 4 raised two more:

7. **Where catalogue pins live. Decided: their own logbook kind** (Nick,
   13:28 13 Dec, "a"). In the rules table they would have been a new rules
   format, a window that ends open missions; as a catalogue version they
   are additive, and the reviewed tool catalogue stays apart from the
   grants.
8. **Split stage 2. Decided: split** (Nick, 01:16 14 Dec, "LaterOnly, yes
   split"). 2a: the operator's change at `LaterOnly` only, so no
   trajectory's history ever spans two sets, with no driver gate and no
   response-across-a-change window. 2b: `OpenAndLater` and `These`, with
   the gate. 2a is built after this fold without a fifth strike, since it
   carries none of the in-flight machinery; a strike comes before 2b or
   stage 3. Call 4's default (`OpenAndLater`) takes effect with 2b; in 2a
   `LaterOnly` is the only reach.

## Open questions

1. Where the catalogue's source files live in infra, for
   `write_catalogue_version` to read. Each agency stack has its own
   logbook, so its own catalogue; a pin never crosses stacks.
2. Can a role row expire with time, or only with a new rules version?
3. Adding tools could ride is_model_vocabulary's `NamedToolsDefined`
   (`model_turn.dart:225`), which defines tools mid-conversation and keeps
   the prompt-cache prefix intact. Removing them has no turn type yet; a
   question for model-vocabulary-db. A rare change can afford breaking the
   cache from that block on.
