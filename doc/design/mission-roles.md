# Mission roles: who may change a running mission's tools

Status: design, not built. Trust boundary: it changes what the airlock
trusts. Lead: flight_rules. Owners: flight_rules (roles and their ceiling in
the rules table), the airlock (decides each role action), docking_station
(decides which trajectories a change of tools reaches and writes it to
each), agent_loop (offers the model the tools its history says it has now;
it already finds the makeup there, `trajectory_history.dart`
`admittedMakeup`), is_tool_definition_vocabulary (the type for a set of given tools), infra
(the rows, and the catalogue of tool sets).

## Why

Mission 4436d2ab (26HA039) has had no tools since 7 Dec. It started at
04:25Z with an empty set of given tools, and docking_station 0.17.0 records
a mission's makeup only when the mission starts (`lib/src/decided.dart:234`,
`_start`) and drops it only on `MissionEnded` (`:132`). Nothing changes it in
between, so a reprinted set in infra
(https://github.com/intersyntactic/infra/pull/68) never reaches a live
mission. Ending the mission is the fallback if 26HA039 can't wait.

Nick ruled (8 Dec, 19:37 to 19:44, through infra-57):

1. Roles, held by people and by agents. A mission's commander, and other
   roles, decide things like who may change the tools, and whether anyone
   may.
2. A change of tools reaches every open trajectory in the mission by
   default, and that is a setting.
3. Tool sets come both from a catalogue and written freely.
4. "A role can only hand down powers it holds itself, and every power has a
   ceiling in the operator's reviewed table." Handing down inside a mission
   can give less than the giver holds, never more, and never past the
   operator's table, which stays reviewed in infra, pinned by sha256 and
   written by `write_rules_version`.

## Words

- **Given tools**: a trajectory's `OneActionTool`s, the tools its model can
  call by name. The org's word for them is "kit". The type should be named
  for what it literally is, so this doc proposes `GivenTools` (open question
  1). It lives in is_tool_definition_vocabulary, so "no two tools share a
  name" is a property of the type, not a check every holder repeats.
- **Makeup**: given tools plus `programsItMayRun`, `programsItNeeds` and
  `programsNetwork` (`TrajectoryMakeup`).
- **Power**: something a holder may do to a running mission: change its
  given tools from the catalogue, change them freely, hand a power down.
- **Role**: a name the rules table gives a bundle of powers within a
  mission.
- **Holder**: a person from the people list, or an agent by its `agent:`
  `ActorId`.

## What may change while a mission runs, and what may not

`TrajectoryMakeup`'s own doc says a tool adds no reach: each tool proposes a
program and its input, and the airlock decides every call against the live
rules table. So given tools can change while a trajectory runs without
widening anything the airlock allows. The programs a trajectory may start,
and its network, stay fixed at admission, as the airlock captures them in
`noteTrajectoryStart` (airlock-39).

So the makeup splits in two:

- **Fixed at admission**: `programsItMayRun`, `programsItNeeds`,
  `programsNetwork`. Unchanged.
- **Live**: the given tools. A trajectory's given tools are the newest
  change-of-tools entry that reached it, or its admission's tools if none
  has.

## Everything is a logbook entry, folded in order

docking_station never re-reads the makeup file, or anything else, for
something already decided: `DecidedSoFar` rebuilds makeups from decision
entries in logbook order (docking-station-6e). So:

- **A change of tools is a logbook entry**, never a read of the catalogue
  or a file at decision time. The entry holds the tools themselves. A
  catalogue tool set is named in the entry with its content id
  (is_content_id), so replaying the log gives back exactly the tools that
  were handed over, whatever the catalogue holds later
  (tool-definition-vocabulary-d1).
- **The station writes one change entry per trajectory it reaches.** It
  already knows which trajectories are open, and it stamps each one's
  makeup today. One entry per trajectory keeps trajectory_runner's router
  one entry to one trajectory, and puts the decision about who a change
  reaches in the one place that judges roles, not re-derived by every
  reader (trajectory-runner-56). It costs one entry per open trajectory
  per change, and the log then shows exactly which trajectories got it.
- **A trajectory started after a change begins with the changed tools**:
  the station stamps the mission's current tools into the new start's
  makeup, and the trajectory gets no change entry for it.
- **A change entry holds the whole new set, never a difference.** Folding
  then never needs the previous set to read the next, and a lost or
  unreadable change fails loudly instead of compounding (agent-loop-4c).
- **A trajectory's tools at any point are positional**: the admission's
  tools, then every change entry before that point, in logbook order.
  Never "the newest at decision time", or a replay could decide differently
  from the live run.
- **agent_loop folds its own history** (agent-loop-4c, checked against
  `trajectory_history.dart` and `bin/agent_loop.dart`):
  - From the turn after a change entry, it offers the model the new set.
    It adds one note at the change's place in history ("your tools
    changed: added A, removed X"), so the model knows why X is gone.
  - **A past call's answer comes from the log, its proposal and outcome,
    whatever the tools are now.** Today `_answerTo`
    (`trajectory_history.dart:705`) checks a past call against the
    *current* tools before reading what happened, so after X is removed
    every earlier call to X that really ran would read as "no tool named
    X", and the model may repeat a fetch that already happened. agent_loop
    fixes this first; it's right even without changes of tools.
  - A call whose action is already proposed stands: the airlock decides it
    on the live rules, and knows nothing of tools. A call the model made
    whose action isn't proposed yet is judged against the tools at its own
    place in the log; a removed tool answers "X was taken away", not "no
    tool named X".
  - A summary offers the tools as of its own place, as the answer did.
- **A change of tools can't touch programs or network, by its type**: the
  entry holds a set of given tools and nothing else, so a change that
  restarts a trajectory's program runner can't be written
  (trajectory-runner-56; trajectory_runner refuses a trajectory whose suit
  lacks its programs, which holds only while programs can't change).
- **Handing a power down is a logbook entry**, read back by position like
  any other.

## Roles in the rules table

The operator's reviewed table holds the roots, in two new row kinds keyed by
`where`. `where` here is `InMission` or `Anywhere`, never one trajectory: a
role belongs to a mission.

- `HoldsRole(holder, where, role)`: `holder` holds `role` in the missions
  `where` covers. `holder` is `Person(name)` from the people list or
  `Agent(ActorId)`. An agent row names one agent id, which is how a row
  names an agent today. The rule that no row is keyed by a bare account
  stays for people: a person is always a `PersonName`.
- `RoleMay(role, where, power, handDown)`: in the missions `where` covers,
  a holder of `role` holds `power`, and may hand it down when `handDown`
  is true.

The commander proposed in task 86 becomes a role, not a field. The
`HoldsRole` row that names the commander replaces the `commander` field and
its default (open question 4).

These rows need a new rules-file format. Like v4, a reader that knows the
new format can't read an older table that has a row of the new kinds, so it
deploys as its own window.

## Powers

A closed set, a sealed class:

- `ChangesToolsFromCatalogue(sets)`: may change a mission's given tools to
  one of the catalogue's sets that `sets` names, or any catalogue set.
- `ChangesToolsFreely`: may write a set of given tools that isn't in the
  catalogue. A free tool's description and input schema are text the model
  reads, so an agent writing one is a prompt-injection path even though the
  airlock still fences every call. It is a separate power from the
  catalogue one, and holding one never implies the other (infra-57).
- `SetsToolReach(reach)`: may say whether a change of tools reaches open
  trajectories or only ones started later (decision 2). The default, with
  no such row, is that it reaches all of them.

Each power is ordered by "gives no more than". `ChangesToolsFromCatalogue(A)`
gives no more than `ChangesToolsFromCatalogue(B)` when every set A names is
one B names. Being able to hand a power down is part of the power, so a
power that can be handed down gives more than the same power that can't.

## Handing down, and the ceiling

**There is no "grant" power.** A holder hands down a power it holds, and
only one whose row says `handDown`. That is how the ceiling is made
impossible to break, not merely checked:

- A commander agent can't give itself a power to change tools: if it
  doesn't hold one, it has nothing to hand down, and if it does, handing
  one to itself adds nothing. infra-57 asked for this as a refused case in
  the tests, with a control.
- A handed-down power gives no more than the giver's own. The entry can
  narrow it (fewer catalogue sets, no further handing down), never widen
  it.

**What a holder holds is worked out when it acts, against the live rules
version**, the one `noteRulesVersion` keeps current in the airlock
(airlock-39). A call-settings choice is checked the same way on every use
(`noteAllowedCallSettingsChoice`). A holder holds a power P at the moment it
acts when there is a chain:

- it starts at a `RoleMay` and `HoldsRole` pair in the live table covering
  the mission (the root);
- each step is a hand-down entry earlier in the log than the action;
- at each step the giver's power allows handing down, and the power handed
  down gives no more than the giver's;
- the last step reaches the holder with a power that gives at least P.

**Holding is the smallest set the roots support (least fixed point).** If
two agents each hand the other a power, neither keeps it once the root they
both came from is gone: a cycle can't hold itself up. Without this,
removing a table row would leave a cycle still holding power, and the
operator's table would no longer be the ceiling. This is the case the
tests must pin down hardest.

Narrowing the table narrows everyone at once, with nothing revoked by hand:
a chain whose root is gone is no chain. A giver can also take back a
hand-down with an entry of its own.

## Who acts: the confused deputy

An agent acts by proposing. A person acts by what they say in the
conversation. If a person without a power asks an agent that has one,
and the agent acts, the person has used a power they don't hold, and prompt
injection lets any participant ask.

So:

- **An agent's power is used only through its own proposals.** A new
  `Reach` case in is_airlock_api, decided by a new `on…` method in the
  airlock, carries the proposing agent's id on the wire with the proposal
  (airlock-39: nothing today says who is asking). The airlock checks the
  agent's chain against the live table.
- **A person's power is used only by a command the airlock or the station
  reads straight from the conversation, by content, never through the
  model.** That is the same plumbing a crossing's okay needs: the airlock
  keeping its own record of what a person said (the crossing design,
  "What the needs rest on, and nothing records yet", and task 82). The
  agent never uses a person's power on the person's behalf.

## Records

Each change of tools, and each hand-down, is a logbook entry that names:

- the acting holder (its `ActorId`, and its `PersonName` for a person);
- the power used;
- the chain that justified it, as the entries and rows it rests on;
- the rules version it was decided under.

So "who changed this mission's tools, and on whose authority" is answered
from the log even after the table changes, as a crossing's record names the
commander's agent id.

## Order of work

1. **Now, without roles (unblocks 26HA039):** an operator command, beside
   `write_rules_version`, writes a change-of-tools entry for a mission from
   the reviewed catalogue. The operator is the root of every ceiling, so
   this needs no roles yet. docking_station writes it to each open
   trajectory and stamps it into new ones, and agent_loop offers the new
   tools from the next turn, after its `_answerTo` fix. Ending the mission
   remains the fallback if even this can't wait. One limit to check
   before promising 26HA039 anything: in agent_loop's checked_json 0.6
   build (https://github.com/intersyntactic/agent_loop/pull/115) the loop
   runs no given tool at all until TEL publishes an evaluator, so a change
   of tools does nothing live on that build until then.
2. **The given-tools type** in is_tool_definition_vocabulary 0.12.0, with
   `TrajectoryMakeup` holding it.
3. **Roles, powers, hand-downs and the ceiling**: the new rules-file format
   in flight_rules, the new `Reach` and its decision in is_airlock_api and
   the airlock, and folding in docking_station.
4. **People's commands**, once the airlock records what a person said
   (shared with crossing okays).

## Open questions

1. The type's name: `GivenTools` (literal) or `Kit` (the org's word)?
2. Where the catalogue lives (infra, beside flight-rules.json?), and whether
   each set is pinned by content id in the reviewed table, so a role's
   `ChangesToolsFromCatalogue(sets)` names reviewed content.
3. Is the reach of a change (decision 2) one setting per mission in the
   table, a power to choose per change, or both? This doc has both: the
   table's default and a `SetsToolReach` power.
4. The commander: Nick pictured a person, the 28 Nov design an agent.
   Crossings need an agent to send them. Does sending crossings become a
   power a person can't hold, or does a person commander's crossing go out
   through an agent the commander names?
5. Can a hand-down expire with time, or only when taken back or when its
   root goes?
6. A call the model made from the old tools, decided after the change
   entry. Since a tool adds no reach, the airlock judges the call's
   proposal against the rules either way, so nothing is let through that
   the rules don't allow. But should a call to a removed tool be refused as
   "not in your tools", and does the model see that refusal as the call's
   result? A proposal the airlock allowed before the change still runs; the
   driver doesn't re-check it, and shouldn't. For airlock-39 and
   agent-loop-4c.
7. Does every model provider accept a past tool call whose tool is no
   longer defined in the request? agent-loop-4c believes Anthropic does but
   hasn't checked. Ask the model drivers (chat-gpt-driver-c4 for OpenAI).
8. Adding tools could ride is_model_vocabulary's `NamedToolsDefined`
   (`model_turn.dart:225`), which defines tools mid-conversation and keeps
   the prompt-cache prefix intact. Removing them has no turn type yet; a
   question for model-vocabulary-db. Changing the tools list breaks the
   cache from that block on, which a rare change can afford.
9. Free tools need a reviewer before the model sees them? A person holding
   `ChangesToolsFreely` reviewing their own text is the obvious case; an
   agent holding it is the one to refuse by default.
