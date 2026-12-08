# TEMPER — mission-roles.md, round 1

**Overall verdict: RECAST.** Three families struck, all RECAST: Maxwell
(Claude), Carnot (GPT), Tesla (Grok). Noether (DeepSeek) was dark (idle
timeout, 300s with no bytes, rc 7). No family voted DISSOLVE. Two adversary
families seated, so the verdict stands as a real strike, not a provisional one.
**Struck:** dt-1796719710, 8 Dec 19:48 to 20:00 AEDT. Bundle: `mission-roles.md`,
plus `rules-table.md` as context.

The three strikes agree more than they differ. Each one says the design spent
its machinery on delegation (chains, a least fixed point, hand-down entries)
and left the plain parts unsettled: where a mission's tools live as one fact,
who may write that fact, and what a tool change switches on. The family
sections below are verbatim, in the order they arrived.

## Synthesis: every flaw, and what happens to it

Each flaw is either folded into `mission-roles.md` or named as a call for Nick
with its cost. "All three" means Maxwell, Carnot and Tesla each raised it.

### Folded

1. **One mission-scoped entry is the fact, not N trajectory copies** (all
   three). A change of tools is one logbook entry for the mission: the whole
   given-tools set, its content id, the acting holder, the rules version it
   was decided under, and a closed `reach` field. Each trajectory works out
   its tools by folding that entry at its log position. The station's
   one-entry-per-trajectory fan-out goes, along with its torn states: a crash
   mid-fan-out, a start admitted between two copies, and a "future starts
   only" change in a mission with no open trajectory, which had nowhere to be
   recorded. trajectory_runner's router learns to route one mission entry to
   the trajectories its reach covers. That is the coupling to cut.
   *Rejected alternative (Maxwell): the given tools as a rules-table row.*
   Rows only add: two rows for the same `where` union. Given tools replace
   the whole set, so as a row they'd need a rule against two rows, and every
   per-mission change would become an operator table edit and a window
   deploy. The entry keeps the table's discipline (sole writer, content id,
   folded by position) without the union problem.
2. **The new kind has a sole writer** (Tesla). Only the docking station's user
   may write a change-of-tools entry, the same sender-table lock a rules
   version and a settings choice have.
3. **Catalogue sets are immutable content ids pinned in the reviewed table**
   (all three). A power names content ids, never a mutable label. The check is
   that the entry's bytes hash to a pinned id, and nothing reads the
   catalogue at decision time. This answers open question 2.
4. **One authorization time** (Carnot). A change is decided against the newest
   rules entry before its proposal in logbook order, the wording
   `rules-table.md` already uses ("Newest"), not "when it acts, against the
   live version".
5. **"A tool adds no reach" is reworded** (Tesla; checked against
   `rules-table.md:493`, "Tools stay frozen while their grants go live"). A
   tool widens nothing the airlock allows, but it can put an allowance into
   use that no tool used before, such as an any-address fetch row. The
   operator's pin of a catalogue set is the review of that. Tesla's further
   claim, that a tool change gets past `couldEverFetch`, doesn't hold:
   `RulesVersion.couldEverFetch` guards the withdrawal direction only. A new
   set's fetch tools get the same check when the set is pinned.
6. **Role rows are `InMission` only** (Tesla). `Anywhere` can't be written for
   `HoldsRole` or `RoleMay`, so one row can't retune every mission's tools.
7. **The commander stays a field: exactly one, an agent** (Carnot, Tesla).
   Crossings go out through one agent, and additive `HoldsRole` rows can name
   several holders. The field stays until crossings have a closed case for
   which agent sends. Task 86 is no longer folded into this design.
8. **A person's command carries the exact content id from their own event**
   (Tesla). That is the settings-choice shape. A bare "yes" leaves nothing for
   the loop to swap.
9. **Stage 1 is stated honestly** (Maxwell, Tesla). It unblocks 26HA039 only on
   an agent_loop build that runs given tools. The first step checks what the
   deployed build runs. If it runs none until TEL publishes, ending the
   mission is the fix this week.
10. **Removing a tool needs a history rule for the drivers** (Tesla, from open
    question 7). A past call is sent in a form that doesn't need the removed
    tool's definition. A driver that can't do that refuses the removal rather
    than breaking a weeks-old trajectory.
11. **Kept as they were** (all three): whole sets, never differences, folded by
    position; programs and network fixed at admission, which the entry's type
    can't name; agent_loop's `_answerTo` fix first, right regardless; a new
    rules format as its own window.

### Nick's calls (each reverses part of an 8 Dec decision, so the strike can't settle it)

12. **Hand-down: drop it for now?** Tesla says delete it, Carnot says defer it
    until a workflow needs it, Maxwell says one hop at most. Two of three
    drop it. Without hand-down, narrowing is a new rules version, and the
    least fixed point, chain records and take-back all go. Decision 4's
    ceiling holds trivially. *Cost:* in-mission delegation waits until it
    has a named use. *Proposed:* drop it, and record one hop from a table
    root as the shape it takes if it returns.
13. **Agents: no standing power to change tools?** Carnot and Tesla: an agent
    that holds a power will use it when text in the conversation asks, so
    putting its id on the wire names the deputy without stopping it. The
    choice is between accepting that an agent acts on its own judgement and
    can be talked into a change, or giving agents no tool-changing power.
    *Cost of the second:* decision 1's "held by agents" covers only the
    commander's crossings, not tools. *Proposed:* the second.
14. **Free tool sets: only through the catalogue?** Tesla says delete
    `ChangesToolsFreely`: its payload is bytes the table never hashed, and
    once a provider has seen them, removal doesn't scrub them. Carnot keeps
    it for people, never for agents. *Proposed:* a free set is one the
    operator pins into the catalogue, so "written freely" means written
    without a fixed template, never unreviewed. A person writing one from the
    conversation waits for people's commands (stage 4) and needs the same
    pin.
15. **Reach's default.** Tesla wants it to be the commanding trajectory only.
    Nick ruled every open trajectory (decision 2). *Proposed:* keep Nick's
    default. `SetsToolReach` goes; reach is a closed field on the entry,
    chosen by whoever writes it.

### Next

Fold 1 to 11 into `mission-roles.md` now. Put 12 to 15 to Nick through
infra-57, then fold his answers and run round 2.

---

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** The design builds a delegation calculus (chains, a least fixed point, positional hand-downs) on top of a frame that treats the tools as mission state. The rules table is already the live, operator-written, logbook-versioned, position-folded object every reader already follows, and putting the tools there dissolves most of the machinery.

**Producer first:** The checks added are the ceiling check at action time (the chain walk), the least-fixed-point rule against cycles, and the "a person's power is never used through the model" rule. The harm: a mission's model is handed tools, meaning text it reads plus proposals the airlock judges, that the operator never reviewed, or reviewed for someone else. The producers are ours:
- **Multi-hop hand-down** produces cycles and stale chains, and the fixed point exists only to catch those. It can be made structurally unable to produce them: let only a holder at a table root hand down, and let a handed-down power never carry `handDown`. Every chain then has length at most one, a cycle can't be built, and the fixed point and chain records go. Nick's rule ("can only hand down powers it holds itself", "less, never more") is satisfied by one hop.
- **A separate store for a mission's tools** (station state plus change entries) produces the 26HA039 bug class: a kit frozen while the table moves. That store can be deleted by making the given tools a row kind in the live rules table, keyed by `where`. It is then reviewed, pinned and written by `write_rules_version`, and folded by position like every rule, so it reaches open trajectories without the station inventing a fan-out.
- **The confused deputy** (an agent using a person's power) has an external trigger, a person's message, and a producer of ours, the agent acting on it. Structural removal: an agent can't use a person's power because people's powers can't be exercised by proposals at all, which the design already does. That holds.

**Fatal flaws:**
- **Wrong option-frame: the tools are framed as mission state, not as a live rule (flaw class: option-frame, coupling to remove).** The doc invents change-of-tools entries, a station fan-out of one entry per trajectory, stamping into new starts, and positional folding in agent_loop. All of that exists already for the rules table: `RulesVersion` is logbook-versioned, live, read by position, and decided against at every action (airlock-39's point 2). A row `GivesTools(where, set)`, where `set` is a catalogue reference pinned by content id, makes the operator's change of tools a new rules version. It reaches every open trajectory by construction (Nick's decision 2 becomes a `where` choice), and "the catalogue" is just reviewed table content. Roles then govern only in-mission changes the operator didn't make, which shrinks stage 3 to "a role may switch its mission to another set the table already names for it". Make the design say why it rejects this; if it doesn't, adopt it.
- **Multi-hop delegation is unforced machinery (producer first; simpler alternative).** As above: hand-down at most one hop from a table root, with no `handDown` on a handed-down power, removes cycles, the fixed point, chain records and per-step validity. If Nick truly needs deeper chains, the doc must name the case; none is given.
- **Stage 1 doesn't fix 26HA039 on the build that's deploying (unstated assumption; blast radius).** agent_loop's checked_json 0.6 build runs no given tool until TEL publishes, so a change of tools does nothing live there. The doc notes this but still sells stage 1 as the unblock. The honest unblock order is: does the deployed agent_loop run tools at all? If not, nothing here helps 26HA039 before TEL, and ending the mission is the only fix this week.
- **People hold roles nobody can use (missing failure mode).** Nick pictured a person as commander, but a person's power is usable only through commands the airlock reads from the conversation, which don't exist (task 82, shared with crossing okays). Until they do, every person-held role is inert, and the commander-as-person reading is unbuildable. The order of work must say this.
- **Free tools are unscoped (blast radius).** `ChangesToolsFreely` lets the holder write text every later call's model reads, across every open trajectory if reach is "all". The doc names the injection path but leaves no default: it should be off for agents at the type level (a power only a person can hold), not "refuse by default".

**What holds:**
- No "grant" power: handing down only what you hold makes self-escalation impossible by construction.
- Deciding against the live rules version at each use (airlock-39's pattern), not a captured one.
- Whole sets, never differences; content-id pinning; no programs or network in a change, by type.
- agent_loop's `_answerTo` fix (answer past calls from the log) is right regardless.
- Agents use powers only through their own proposals, carrying their id on the wire.

**If RECAST, what to fold back:**
- Add a section weighing "the given tools are a live rules-table row" against "the tools are mission state", and pick one with reasons. Maxwell's bet: the row.
- Limit hand-down to one hop from a table root, delete the least-fixed-point section, and record the root row plus the hand-down entry.
- Re-state stage 1: check what agent_loop build 26HA039 runs and whether it runs tools; if not, ending the mission is the fix until TEL.
- Say person-held roles are inert until people's commands exist, and make `ChangesToolsFreely` a power only a person can hold.

---

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** The replay discipline holds, but the authority boundary and mission state do not yet. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are. This design spends machinery on delegation proofs while leaving the confused deputy intact and the authoritative tool-change event undefined.

**Producer first:** Harm: an agent can place attacker-influenced instructions into other trajectories' tool definitions, causing those agents to misuse permissions they already hold. The trigger is malicious conversation content or an agent's mistaken proposal. The producers are the privileged agent that authors free tool text and the station/agent_loop path that installs it into model requests. Remove unattended agent authorship of free tool definitions; retain direct human-authored free changes and give agents access to reviewed, immutable catalogue content. Separately, authenticated proposals still cross a trust boundary, so identity and authorization checks remain necessary: an ActorId supplied in a proposal cannot authenticate its sender.

**Fatal flaws:**
- Make agent-authored tool instructions reaching other models without review impossible: remove ChangesToolsFreely from unattended agent authority and publish reviewed definitions as immutable catalogue content; then runtime free-text reviewer checks become unnecessary. The document itself identifies this prompt-injection producer, but leaves its removal as open question 9. Fencing individual program calls does not protect other allowed actions from instructions introduced through tool descriptions.
- The confused-deputy solution does not establish its claimed boundary. A powerless participant asks a privileged agent to change tools; the agent emits its own authenticated proposal; the airlock accepts its chain. Every stated rule is satisfied. Separate human commands prevent impersonating a human, but do not prevent inducing an agent to exercise ambient authority. Either define agent powers as autonomous authority whose conversational influence is accepted, or remove that ambient authority and require an explicit authorized command for these changes. More proposal-origin checks cannot establish whose intent caused a model's action.
- The authority-bearing mission change has no specified canonical record. Per-trajectory entries cannot alone preserve a change targeting only future trajectories, especially with zero open trajectories. The station nevertheless needs persistent mission-current tools for later admissions. Partial fan-out, a crash, or an admission interleaved with fan-out also lacks a defined outcome. Record one accepted mission change containing the full tools and resolved reach; make trajectory deliveries derived, idempotent effects of that entry. One-entry-to-one-trajectory routing is a consumer convenience, not a sufficient state model.
- The catalogue ceiling is unresolved at the point where it must be structural. If ChangesToolsFromCatalogue names mutable catalogue labels, replacing a label's content gives every existing holder newly authored tool instructions without changing the reviewed rules. A content id recorded after selection proves what happened; it does not prove that content was authorized. Bind catalogue powers to reviewed immutable content ids, including a versioned catalogue snapshot for any wildcard.
- The design uses two authorization times. rules-table.md explicitly selects the newest rules before the action's proposal; mission-roles.md says holding is computed 'when it acts' against the live version. A queued delegation or change spanning a withdrawal can therefore be accepted or refused depending on interpretation. Specify one proposal position for rules, preceding delegations and revocations, and distinguish authorization from later fan-out. A removed tool also needs one defined call-binding position; open question 6 currently leaves execution semantics unsettled.
- Replacing commander with additive HoldsRole rows loses the existing exactly-one-commander invariant and its default. The table can grant commander to several holders, including people, while crossings still require one sending agent. Resolve this before removing the field. Keep a single mission commander binding until role membership has a defined relationship to the unique crossing sender.

**What holds:**
- Whole replacement tool sets and positional history give replay a clear basis. Fixing historical call answers before enabling changes prevents real completed work from being misrepresented.
- Keeping program and network admission fields out of the change type removes an entire class of accidental runner changes.
- Live-root support with a least fixed point correctly prevents delegation cycles from sustaining authority after their supporting roots disappear.
- Recording the rules version, acting identity and supporting authority provides useful audit evidence, provided those records refer to authenticated, accepted actions.

**If RECAST, what to fold back:**
- Ship the operator catalogue change and historical-answer fix first, using one durable mission event as the source of tool state. This also handles future-only changes and recovery without inventing a second state channel.
- Before delegation, settle immutable catalogue authorization, authenticated proposal identity, proposal-position ordering and the intended autonomy of privileged agents.
- Specify delegation lifecycle explicitly: whether withdrawn grants revive when roots return, whether revocation permanently kills a grant and its descendants, and which grant entry each revocation targets.
- Preserve commander uniqueness separately. Defer general delegation until a concrete workflow needs it; direct reviewed holder permissions already support people and agents.
- Dijkstra: "Simplicity is prerequisite for reliability." Reduce the irreversible authority surface first. Adding guards around ambient authority increases review entropy without removing its producer.

---

## Tesla, the Arc-Prophet's Design Strike

**Verdict:** RECAST

**Summary:** The logbook can carry a new kit; the authority graph you hung on it will shake apart the first time a live, additive, weeks-long mission is asked to both grant and revoke.

**Producer first:** The ceiling walk, the self-grant refusal, take-back, and the recorded chain all guard one harm: a live mission's tools change on authority the operator's table does not still grant, and the model then aims every later turn at that kit. The producer is the hand-down entry, re-read as its own source of power inside a table whose rule (rules-table, "The idea in one paragraph") is that rows only add. Delete hand-down. A holder's power is the one live row the operator wrote, and "less" is a narrower row in that same table, with a second `(role, where)` record unreadable at parse. The walk, the tombstone, the chain snapshot, and the self-grant test then have nothing left to guard.

The confused-deputy attribution guards a person with no power still changing tools. The producer is an agent that holds the power and will spend it because text in the mission asked. The agent id on the wire only names that producer. Delete it: an `Agent` id cannot hold these powers, and no agent-facing reach exists. What remains is a person's own command. That one stays, because conversation bytes arrive whatever the design does. Bind them as call settings already bind: the entry carries the exact set from the person's own event, so a bare assent has no field left to swap.

`ChangesToolsFreely` guards unreviewed prompt bytes. Its producer is the power itself: description and schema text the model reads, written by the same holder. A reviewer who is that holder does not move the producer. Delete the power. A set absent from the catalogue exists only after the operator pins its content id in the reviewed table.

The catalogue-name check guards a role's reach growing when a name is edited, and a change entry wearing a name its bytes do not match. The producer is resolving a mutable name at act time. Pin content ids in the row and let the allow be equality with the bytes already in the entry. No catalogue read on the decision path.

`SetsToolReach` and the default "all open trajectories" guard a kit rewrite of threads that never asked. The producer is the station's fan-out default. Delete the power and the default. Reach is a closed field on the one change entry.

The entry type that cannot carry programs or network already makes that widening unwritable. No check added there. The positional whole-set fold is sound. The sender lock is not optional: an authority-bearing kind with no sole writer is the producer of a change the airlock never allowed, and untrusted log writers do not go away.

**Fatal flaws:**
- Make power-beyond-the-table impossible: drop hand-down entries from "Handing down, and the ceiling," and make a second `RoleMay` for the same `(role, where)` fail at parse. As specified, the least-fixed-point walk is a check over a graph the entries themselves sustain, and "rows only add" unions a `handDown: false` row with a `handDown: true` row into the wider power. Take-back is one sentence with no fold, while every earlier hand-down "reads back by position." At 3am the tombstone is a later entry, one folder unions the old grant, and a cycle whose root row is gone still hums.
- "A tool adds no reach" ("What may change while a mission runs") is the wrong frame, and it is the beam. The airlock's grant set stays put; the set of proposals that grant will allow grows to every new tool's actions. Fetch and web rows are live, often `Anywhere`, and the any-address rows already exist for the one-person box (rules-table, "allows"). Tools were the freeze that kept those grants dormant ("Tools stay frozen while their grants go live"). A catalogue swap lights them. The operator command `couldEverFetch` only sees the tools present at rules-write time, so a kit applied next week walks through a grant the withdrawal check never met.
- `ChangesToolsFreely` ("Powers") cannot have a ceiling inside a reviewed table. Its payload is bytes the table has not hashed. Open question 9's reviewer is the same holder. Once that text has reached a provider that requires historical tool definitions to replay a past call (open question 7), removal does not scrub it: the containment action either leaves the payload in the prompt or bricks a trajectory that has been open for weeks. That is the blast the others will file as provider noise.
- One change written once per open trajectory ("Everything is a logbook entry") tears. `SetsToolReach` plus "future starts only" means there is no single "mission's current tools" to stamp into the next admission, yet new starts are defined as that stamp, with no change entry of their own. A start that lands mid-fan-out takes a torn kit. Authority was decided once and then copied N times by a second writer. One mission-scoped entry, with the reach field inside it, is the fact; readers apply it by log position. The router's one-entry-one-trajectory preference is the coupling to cut.
- `where` may be `Anywhere` ("Roles in the rules table") in the same breath that says a role belongs to one mission. One `HoldsRole` then retunes every mission's kit. `Anywhere` is unrepresentable for these two row kinds.
- Replacing the commander field with additive `HoldsRole` rows ("Roles in the rules table," open question 4) drops the invariant rules-table states outright: exactly one commander, and it is an agent, because every crossing goes out through that agent. Two rows, two commanders, and no rule for which id a crossing records. The field stays until that power is a closed case of its own.
- "By content" for a person's command ("Who acts: the confused deputy") leaves the payload out of the person's event. The parent design already watched a bare assent bind whatever the loop had swapped in. The same swap here writes the kit.
- The new log kinds (tool change, and any hand-down that survived) never meet the sender table. Rules versions and settings choices are writable only by the docking station's user (rules-table, "When rules change" and "Binding call settings"). An authority entry with a quieter writer becomes the tools `agent_loop` offers, and the chain recorded inside it is the actor's own story if any later reader trusts the snapshot instead of re-folding the live row.

**What holds:**
- A change entry that carries the whole set, folded by log position from admission, so a replay cannot consult "whatever the catalogue says now."
- Programs, needs, and network stay admission-fixed, and the change entry's type cannot name them.
- `_answerTo` must answer a past call from the log's proposal and outcome. That fix stands even if no kit ever changes.
- Step 1, the operator command from the reviewed catalogue, is the real unblock for mission 4436d2ab. The checked_json 0.6 limit is already named: until an evaluator is published, a new kit does nothing live on that build.
- A new rules format as its own window, readers first, matches the format rule the table already runs on.
- People remain `PersonName`. A bare account still keys nothing.

**If RECAST, what to fold back:**
- Recast mission-roles.md around one mission-scoped logbook entry: full `GivenTools`, content id, acting holder, rules-version id, and a closed reach (`this trajectory`, a named list, or `starts after this entry`). Sole writer is the docking station's user, the same lock as a rules version. The station does not fan the decision out into N trajectory entries. A later start stamps that entry's set. Default reach is the commanding trajectory only.
- `RoleMay` and `HoldsRole`, when they come, are people-only, `InMission` only, one record per `(role, where)` or the file is unreadable, and the power names catalogue content ids pinned in the reviewed table. No `ChangesToolsFreely`, no `SetsToolReach`, no hand-down, no agent holder, no chain walk. Narrowing is a new rules version. The commander field is untouched until crossings have a sealed "which agent sends" case.
- A person's command is a station-written entry carrying the exact content id from that person's event, the settings-choice shape. Strike the sentence that a tool adds no reach; say plainly that a new tool lights whatever live grant will cover its proposals, and that an operator catalogue pin is the review of that lighting.
- Keep the `_answerTo` fix, the type split inside `TrajectoryMakeup`, and the format window. Leave open questions 3, 4, 5, and 9 closed by deletion, and 2 closed as content ids in the table. Question 6 stays a one-line rule: a proposal already allowed still runs; a call not yet proposed is judged against the tools at its own log position. Question 7 becomes an explicit history rule for the drivers: a past call is sent in a form that does not require the removed tool's definition to still be in the live set, and if a driver cannot do that, that driver refuses removal rather than killing the trajectory.

---

# TEMPER — mission-roles.md, round 2  ⏳ STRIKE IN PROGRESS

**Overall verdict:** _pending: 1 of 4 families returned (Maxwell)._
**Struck:** dt-1796723769, 8 Dec from 20:58 AEDT, on mission-roles.md at 7e9b595, plus `rules-table.md` as context and an author's scope note (Nick's four decided calls aren't up for strike; strike hardest at "an ended hand-down stays ended" across a restart, an agent's `ActorId`, and the stamp-versus-routing split). Landed so far: Maxwell.

> **Cited but not sent, on purpose.** The design cites `TEMPER-mission-roles.md`
> (this file). Round 2's reviewers didn't see round 1's strikes, so each one
> struck the fold fresh rather than grading it against round 1's findings.

Each section below was written when its family returned, in arrival order.

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** The fold settled where a change lives and who writes it. But the three things that make an agent a holder are each one unstated step from working: what an agent's id names, how an agent proposes a change at all, and how "ended" survives a restart.

**Producer first:** The checks this round adds or hardens: the receiver-use lookup (hand-down, no take-back, root still holds), "an ended hand-down stays ended", the allow-id-equals-written-id check, and `These(ts)` ⊆ mission.
- **A revived hand-down.** The harm: an agent regains a power the people in the mission saw end, because a table edit made for another reason restored its giver's row. The trigger is that table edit. The producer is ours: the lookup reads only the newest rules version before the use, so it can't see a lapse in between. Making "stays ended" depend on the airlock re-scanning every rules version since the hand-down is a check over history the airlock doesn't keep. `rules-table.md` says a version "is dropped once no trajectory's last Allow names it". The producer can be removed: when the airlock notes a rules version under which a hand-down's root no longer holds, the end becomes a log entry (`HandDownEnded`, naming the hand-down and the version), written once by the airlock's own user. "Ended" is then positional like everything else, and restart and replay read it back. The re-scan is no longer needed.
- **Set A allowed, set B written.** The allow-id check guards the station writing tools the airlock never allowed. The producer is the station composing `ToolsChanged` from its own copy of the request. It can be removed: the station copies the bytes from the allow itself, the allow carrying `GivenTools.bytes`, so no second source of bytes exists to disagree. The equality check then has nothing left to catch.
- **`These(ts)` outside the mission.** The producer is a request naming trajectories by bare id. If `These` holds ids the station resolves against `_trajectoryMissions` at decide time, and the request can't name another mission's trajectory in the first place because the request is scoped by the mission it was admitted to, the readers' "unreadable, stop" check stays only as defence against a corrupt log. That is the right reason to keep it.

**Fatal flaws:**
- **Make a revived hand-down impossible: write its end as an entry** (missing failure mode, restart). As written, "the giver's root still holds in the newest rules version before the request" can't express "stayed ended". infra-57's "derive it in the fold" holds only if the airlock rebuilds from every rules version since the oldest live hand-down. The rules table says old versions are dropped from memory, and the doc never says the airlock replays from log start on restart. Either commit to that replay and price it (unbounded with mission age), or write `HandDownEnded` when the lapse is noted. The entry also fixes the asymmetry with take-back, which is already an entry.
- **Unstated assumption: an agent's `ActorId` names a stable agent** (option-frame). `HoldsRole(Agent(ActorId))` assumes the id a row names is the same agent every time. Loops run as pooled process users (`loop-<n>`, agent_loop PR 115's `LoopUser`), and a trajectory gets whichever one is free. If the id the airlock checks is, or is derived from, the process user, then a row naming an agent grants power to whichever trajectory next draws that loop user. The id must come from the trajectory's admission, the station's decision naming which agent runs it, and the airlock must read it from that admission entry through `entryOn`, never from the proposal or the process. Answer this before round 3. It is the agent half of the identity question, and the doc leaves it open.
- **Missing mechanism: how an agent proposes a change** (unstated assumption). An agent acts by proposing, and a model proposes only through a tool it was given. The doc never says what the agent calls. If it is a given tool (`change_tools(set)`), then that tool must itself be in a pinned set, so the operator's pin is a second switch, and on the checked_json 0.6 build no given tool runs, so no agent can use the power at all until TEL publishes. If it is a built-in action of agent_loop, it bypasses the catalogue's review of what the model is shown. Pick one. Maxwell's bet is the given tool: "off by default" then holds twice, once by row and once by pin.
- **Two definitions of "open"** (coupling). The station checks `These(ts)` against its own map at decide time, and trajectory_runner routes to trajectories "live" at the entry's position. If the station counts a trajectory open that the runner has already closed (or the reverse), one side routes a change the other says can't exist. Make "open at position P" one fold in flight_rules that both call, over the same admission and close entries.

**What holds:**
- One mission-scoped `ToolsChanged` with a closed reach; stamp for later starts, routing for open ones; the fold "admission, then each routed change after the start".
- The airlock decides and the station writes from the allow, so the station never reads rules content.
- One-hop by type: a received power has no `handDown` field, so no chain or cycle can be built.
- The content id over the exact carried bytes, failing closed on non-canonical writers.
- A person's identity from their own admitted event via `entryOn`.

**If RECAST, what to fold back:**
- Add `HandDownEnded(handDown, rulesVersion)`, written by the airlock when it notes a version under which the root no longer holds. The receiver-use lookup becomes: a hand-down before the request, and no take-back or `HandDownEnded` for it before the request.
- State where an agent's `ActorId` comes from: the station's admission of the trajectory, read by the airlock through `entryOn`, never the process user or the proposal.
- Name the agent's mechanism for proposing a change as a given tool in a pinned set, and say it is dormant on builds without TEL.
- Have the allow carry `GivenTools.bytes` and the station copy them, rather than check equality.
- Put "open at position P" in flight_rules as one function the station and trajectory_runner both use.
