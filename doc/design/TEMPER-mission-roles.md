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

The catalogue-name check guards a role's reach growing when a name is edited, and a change entry carrying a name its bytes do not match. The producer is resolving a mutable name at act time. Pin content ids in the row and let the allow be equality with the bytes already in the entry. No catalogue read on the decision path.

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

# TEMPER — mission-roles.md, round 2

**Overall verdict: RECAST.** All four families seated and all four said
RECAST: Maxwell (Claude), Noether (DeepSeek), Carnot (GPT), Tesla (Grok). No
DISSOLVE. Every family says Nick's four decisions can be built as decided.
**Struck:** dt-1796723769, 8 Dec 20:58 to 21:08 AEDT, on mission-roles.md at
7e9b595, plus `rules-table.md` as context and an author's scope note: Nick's
four decided calls aren't up for strike; strike hardest at "an ended hand-down
stays ended" across a restart, an agent's `ActorId`, and the stamp-versus-routing
split.

> **Cited but not sent, on purpose.** The design cites `TEMPER-mission-roles.md`
> (this file). Round 2's reviewers didn't see round 1's strikes, so each one
> struck the fold fresh rather than grading it against round 1's findings.

Round 1's fold held where it was aimed. All four praise the single mission
entry, the airlock-decides/station-writes split, canonical bytes, and
one-hop-by-type. Round 2 found that the agent half, and the edges between
the folds, were still a step short.

## Synthesis: every flaw, and what happens to it

### Folded

1. **The proposal carries no identity; the airlock reads the agent from the
   admission** (all four). If the `ActorId` rode the proposal, the model,
   which the doc says obeys planted text, would name its own principal. The
   airlock resolves the agent from the station's admission entry for the
   proposing trajectory, by entry id through `entryOn`, as the person's path
   already does. It never uses the process user: loops run as pooled
   `loop-<n>` users, so that would grant power to whichever trajectory drew
   the user next (Maxwell). A role naming an agent covers every trajectory
   that agent runs in the mission (Carnot). The sentence that shipped the
   agent half first is cut. Until the admission names its agent, only the
   operator writes a change (Tesla).
2. **One function decides "what tools at this position", and both the stamp
   and the routing call it** (all four). `toolsAt(trajectory, position)` and
   `openAt(mission, position)` live in flight_rules, as pure folds over
   admission, close and `ToolsChanged` entries. The station stamps a new
   start by calling `toolsAt` at the start's position, and trajectory_runner
   routes by calling `openAt` at the entry's position. The reach cases are
   defined only inside that function. The station's `_makeups` value means
   "what a new start is stamped with", never "what this mission runs"
   (Tesla: under `LaterOnly` the two differ). `These(ts)` is the
   trajectories open at the entry's position, so the "closed before the
   entry" sentence contradicted it and goes (Noether). A restart refolds the
   log and never re-stamps: a stamp is written once, in the start's own
   entry.
3. **An ended hand-down is ended by an entry, `HandDownEnded`** (Maxwell;
   Noether, Carnot and Tesla agree that the newest-version lookup can't see a
   remove-then-restore). When the airlock notes a rules version under which
   a hand-down's root no longer gives at least the handed power, it writes
   `HandDownEnded` for that hand-down in the same step, before it reads the
   next entry. Losing `handDown` on the row counts, and so does narrowing
   below what was handed. The use rule becomes: a `HandedDown` before the
   request, and no take-back or `HandDownEnded` for it before the request.
   "Ended" is then positional, as a take-back already is. A restart reads it
   back, and narrowing-then-restoring can't revive part of a power.
   *Rejected alternatives:* Tesla's "a hand-down dies when any newer rules
   version appears" would end every hand-down in every mission whenever the
   operator adds an unrelated fetch row. Noether's "delete the latch,
   revival is authorized" is sound on security but returns a power the
   mission watched end, with nobody choosing it. Carnot's "replay from the
   hand-down" is the unbounded rebuild this entry avoids.
   *For airlock-39 in round 3:* the end must be written in the same step
   that notes the version, and a restart must resume from a rules entry
   whose ends weren't all written yet.
   **Revised after the owner's answer (21:12):** the entry is dropped. The
   flaw's premise, that a restarted airlock knows only the newest rules
   version, was false. The airlock subscribes with no starting position
   (`bin/airlock_service.dart:80`, checked) and replays every entry on every
   restart, so it notes every rules version again and rebuilds the ended
   marks exactly. infra-57's "derive it in the fold" was right. The rule
   stays (an ended hand-down stays ended); only the entry goes. The design
   names the dependency: a future read checkpoint must carry the ended set.
4. **The allow names one whole effect, applied once** (Carnot; Maxwell's
   "copy, don't compare"). The airlock's allow carries the mission, the
   reach, `GivenTools.bytes` and its id, the principal, the root it rests on
   (rows or `HandedDown`), and the request it answers. The station copies
   `ToolsChanged` from it and writes at most one per allow, so a replayed or
   re-delivered allow can't apply an older set after a newer one. The
   id-equality check goes, because the station no longer has a second copy
   of the bytes.
5. **No per-driver refusal after the fact** (Carnot, Tesla). A refusal
   downstream of a durable entry can't unwind it. `ToolsChanged` ships only
   once every live model driver can send a past call whose tool is gone, and
   that becomes a release gate in "Order of work", not a runtime veto.
6. **`reach` is required, with no absent case** (Tesla). Nick's default,
   every open trajectory, lives in the command, which writes `OpenAndLater`
   in full unless the person chooses otherwise. The decoder never invents
   the widest case.
7. **An agent proposes through a given tool in a pinned set** (Maxwell). The
   model can only propose through a tool it was given, so the change-tools
   tool must itself be pinned. Nick's "off by default" then holds twice, by
   row and by pin. On a build without TEL, no given tool runs, so the agent
   half is dormant there.
8. **A person's command binds the event's exact contents** (Carnot). The
   airlock reads the chosen set's id from the person's own event body, not
   from the request.

### Kept, all four agreeing

The single mission entry with whole sets; the airlock-decides,
station-writes trust line; canonical bytes and `GivenToolsId`; one hop
enforced by the type; programs fixed at admission by the entry's type;
`InMission`-only role rows; `couldEverFetch` at pin time; agent_loop's
`_answerTo` fix.

### Next

Fold 1 to 8, then round 3, the last allowed. Nothing here reopens Nick's
calls.

Each family section below was written when it returned, in arrival order.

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

---

## NoetherNullPointer's Design Strike

**Verdict:** RECAST

**Summary:** The design conserves "who may change a mission's tools" only if three symmetries hold that it never proves: the acting agent's identity is the trajectory's own (not asserted), a hand-down's liveness is a function of the *newest* rules (not the whole history), and the station's stamp and the runner's routing are one fold, not two.

**Producer first:** This change adds checks. Naming each producer and whether it can be deleted:

- **Agent-identity check** (`HoldsRole(Agent(ActorId))`). Harm: an agent with no power — or one a participant prompt-injected — changes a mission's tools. Producer: the model's proposal, *if* the `ActorId` is read from the proposal bytes. That is model output, i.e. attacker-influenced text. Removable: read the actor from the proposing trajectory's own chain (the same way people's identities come from their admitted event, never a name the request asserts). Make the proposal structurally incapable of carrying identity. **→ DEFECT, first Fatal flaw.**
- **`These(ts)` map check.** Harm: a change reaches a trajectory outside the mission, or a reader halts (denial). Producer: the station constructing `ts`. Removable: build `ts` from the station's own open-set so it *cannot* name a non-open or foreign trajectory; then the check is redundant. **→ DEFECT.**
- **"Ended stays ended" latch.** Harm: a power a mission watched end quietly revives. Producer: the airlock's liveness rule reading only the newest rules. Removable: delete the latch; the base rule (root holds in the newest version) is derivable and revival is *not* unauthorized, since the root re-holds the power. **→ DEFECT.**
- **Read-back id check** (`LogbookNoRestartChanges`). Producer: a corrupt/unreadable log entry. The station writes bytes and id together, so it cannot mismatch itself; this guards log integrity, which is not guaranteed. **Keep.**
- **`couldEverFetch` at pin.** Producer: the operator pinning an unreachable set. Human producer, cannot be removed; it is a write-time validation. **Keep.**

**Fatal flaws:**

- **[Target 2 — confused deputy, unstated assumption]** "how the airlock knows the proposing agent's `ActorId`" is left *open*, and round 0's "new `Reach` case carrying it" does not say *from where*. For people the design gets this exactly right ("read from their own event and never from a name the request asserts"); for agents it does not. An agent acts "through its own proposal" — model output. If the id rides the proposal, the model names a powerful agent's id and the check is a no-op. The identity must be the trajectory's own actor, sourced from its chain, and the proposal must have no field to assert one.

- **[Target 1 — wrong option-frame: kept state masquerading as derivation]** "An ended hand-down stays ended" is the invariant *"the root held at every rules version from the hand-down to the request."* That is a temporal predicate over the whole version history. The airlock's conserved quantity is "the newest rules in memory" (rules-table.md). A newest-snapshot cannot decide "held at *every* version"; you need either a per-hand-down lapsed latch, or a replay from the hand-down forward. The doc's "can be worked out during that fold rather than stored" is only true *within one run*; across a restart it is kept state rebuilt by full replay — exactly what the doc then flags as unproven. Worse, it is not a security invariant: a revived hand-down gives no power the root does not already hold, so the whole latch buys least-surprise at the cost of a restart-sensitive hidden variable. Delete it; the base rule is derivable and safe.

- **[Target 3 — two folds where one suffices]** The design presents "two folds, and neither does the other's job": the station's per-mission stamp (later starts) and the runner's per-trajectory routing (open trajectories). Two independent folds of the same log are two invariants that must be proven equal at every position, and the doc gives them *different membership notions*: the stamp keys on mission, the routing keys on "live," and `These(ts)` is checked against `_trajectoryMissions`. The doc then contradicts itself on `These`: "names only trajectories open in that mission" vs. "a trajectory in `ts` that closed before the entry is simply not reached." Both cannot hold, and the disagreement is exactly where the station and the runner would route differently. A restart compounds it: a restart folds the log (routing) but must not re-stamp, or a trajectory that closed across a `ToolsChanged` gets S1 by routing and S2 by stamp. The stamp should be *the same `DecidedSoFar` fold*, with the reach defined so the two folds are provably one.

**What holds:**

- The trust split: the airlock decides, the station writes only what the airlock allowed, the sender table admits no quieter writer. An unauthorized `ToolsChanged` is structurally unable to reach the log — a genuine deletion of the producer, not a guard.
- Whole-set entries: the fold is idempotent, so a replay or a double-application (restart, re-route) lands on the same set. This is the conserved quantity, and it is right.
- Canonical bytes + typed `GivenToolsId`: a writer with its own encoding hashes to a different id and is refused, and the id cannot pass as another kind. Structural.
- Programs fixed at admission *by the entry's type* — a tool change literally cannot represent "restart the runner." The type, not a check, carries it.
- `OpenAndLater` as a default value, not a config read at decision time.

**If RECAST, what to fold back:**

- State that an agent's `ActorId` is read from the proposing trajectory's own chain (its actor, the analogue of the person's `event-admitted-to-mission`), and that the proposal carries no identity field. Make assertion structurally impossible.
- Delete "ended stays ended." Liveness = (no take-back before the request) AND (the giver's root holds in the newest rules version before the request). If the latch is kept despite this, name it as *kept state* the airlock must rebuild from a full replay of every rules version since the hand-down, and prove the restart case.
- Collapse the two folds into one. Define the station's stamp as the output of the same `DecidedSoFar` fold the runner uses; define `These(ts)` as the station's open-set *at the entry's position*, so the map and "live" are the same predicate by construction; and state explicitly that a restart folds the log (routing) and never re-stamps.
---

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** The event-log foundation holds, but authority provenance and application are not closed designs yet. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are. Here the entropy comes from reconstructing one authorized change in several places.

**Producer first:** The harms are unauthorized tool changes, duplicate or misdirected changes, revived delegated authority, and broken running trajectories. Triggers include forged identities, replayed allows, root-row removal and restoration, and unsupported tool removal. Our producers are respectively the airlock accepting asserted identity, the station reconstructing an effect from an allow bound only to tool bytes, authorization reconstructed without historical root continuity, and publication before affected drivers can represent the resulting history. These belong in the fatal flaws below. Structurally bind identity to admission, make an allow authorize one complete effect applied once, derive delegation validity from its exact root history, and establish driver compatibility before publication. Digest verification and strict decoding remain necessary: supplied tool bytes and log entries still cross trust boundaries.

**Fatal flaws:**
- Make duplicate or misdirected tool changes impossible: make the airlock's allow name one complete immutable effect—mission, reach, GivenToolsId, acting principal, authority provenance, and originating request—and make ToolsChanged a single application of that effect. Then independently reconstructing and checking those permission-bearing fields becomes unnecessary. Currently the station explicitly compares only the content id. An allow for set A does not by itself authorize applying A to a different mission or reach, and no consumed-allow rule prevents a crash or replay from applying an older change again after a newer one.
- Agent identity is still an unanswered prerequisite for granting agents power. Adding an ActorId-bearing Reach case would merely move the assertion unless its producer is trusted. Derive the principal from the proposing trajectory's authenticated admission and ownership chain, and prohibit proposals from selecting their principal. Specify whether another trajectory belonging to the same agent may exercise the mission power. Stage 3 cannot safely ship its agent half before this binding exists.
- An ended hand-down can be derived, but not from the newest rules version alone. Consider grant D under root R, removal of R, restoration of R, then restart and use of D. The final table cannot distinguish that history from uninterrupted authority. Bind D to its exact HoldsRole/RoleMay provenance and define the first historical transition that permanently ends it. Replay every relevant transition from D onward, or restore a checkpoint that preserves this derived fact. Also settle whether losing handDown alone ends existing grants, and whether narrowing then restoring a power revives its previously excluded portion. The current wording does not close those cases.
- Driver refusal has no defined place in the authoritative application protocol. The document says a driver that cannot represent removed definitions refuses removal for its trajectories, while OpenAndLater promises every open trajectory receives the change. Publishing ToolsChanged and discovering incompatibility afterward produces divergent effective sets or broken histories. Establish representability before the single effect is committed; the rules pin alone cannot prove compatibility with each trajectory's existing history. Define how a concurrent start is included in that decision.
- The two folds agree only if they share an exact lifecycle boundary. 'Open at this entry' must mean the same committed admission and closure entries for both station stamping and runner routing, including restart recovery. A start before ToolsChanged must receive the routed change; one after it must receive the changed stamp. Specify that routing is reconstructed from log position rather than current running processes, and that redelivery cannot duplicate the history note or application. Otherwise delayed followers can omit a change from a trajectory that was open at publication but has since closed.

**What holds:**
- Full replacement sets, canonical bytes, content ids, and ordered history provide a sound deterministic foundation.
- Keeping program permissions fixed separates tool presentation from runner admission and avoids another mutable authority surface.
- Operator pinning respects the owner's free-set decision while keeping unreviewed tool definitions out of provider requests through this mechanism.
- One-hop delegation removes recursive authority walks. The four owner decisions need no reversal.
- The stamp/routing split is sound when both derive lifecycle state from the same committed log order.

**If RECAST, what to fold back:**
- Define one authorized-effect object and its once-only application semantics before adding role machinery.
- Specify authenticated principal derivation for both agents and people; person commands must bind the referenced event's exact command contents, not merely its speaker and trajectory.
- Write the delegation lifecycle as a deterministic fold with explicit root provenance and termination rules. Verify remove/restore and narrow/restore histories across restart and checkpoint recovery.
- Resolve driver compatibility before committing a mission-wide replacement, and specify the publication boundary for concurrent admissions.
- Use boundary examples covering admission, closure, change, delayed routing, and restart to demonstrate agreement between the two folds.
- Dijkstra: "Simplicity is prerequisite for reliability." Keep the necessary trust-boundary checks; delete the independently reconstructed authority they currently have to police.

---

## Tesla, the Arc-Prophet's Design Strike

**Verdict:** RECAST

**Summary:** Three fractures hum on one frequency: a hand-down whose death the newest-rules cache cannot remember, an agent who baptises himself on the proposal, and a mission stamp that has already walked away from the trajectories still open.

**Producer first:** The new guards are real, and three of their producers are ours and can be deleted.

The harm behind "an ended hand-down stays ended" is a deputy the room watched lose the power, changing a live mission's tools after a table edit made for something else. The trigger is a rules version that drops the root and a later version that puts it back, or a restart. The producer is the decider treating "the root row sits in the newest version" as if that row had been present for the whole interval. That producer can be deleted. A `HandedDown` names the one rules `EntryId` it was cut from, and it is alive only while that entry is still the newest. A newer version leaves the old hand-down dead by the shape of the reference, so a restored row has nothing to wake. The interval scan, the restart caveat in "Handing down: one hop", and "deciding a receiver's use is one lookup" then have nothing left to guard.

The harm behind an agent `ActorId` check is a trajectory that was never given the power rewriting the tools of one that was. The producer is the proposal body, which the model writes, carrying the id the airlock will trust. Planted text is only the trigger. The producer can be deleted. The proposal has no actor field. The airlock reads the agent from the admission entry the station wrote, cited by entry id the way a person's request cites `entryOn`. There is then no asserted id to validate.

The harm behind "a driver that can't refuses the removal" is a trajectory that has been open for weeks failing its next call, or quietly keeping the tool the operator removed. The producer is the station writing `ToolsChanged` onto the log before any driver can speak, in "One entry per change" and again under the model drivers. A refusal downstream of a durable entry cannot unwind it. The producer can be deleted by holding the kind back until every live driver can send a past call with no definition for the removed tool. The veto then has no moment in which it could act.

An absent `reach` defaulting to `OpenAndLater` is a fallback, and it is ours. The harm is one trajectory's edit landing on every open trajectory and every later start. The producer is the decoder inventing the widest case where the entry said nothing. Delete it by making `reach` required on the type. The command writes `OpenAndLater` when that is the choice the person made.

Two checks stay because their producer cannot be removed. Unpinned tool bytes have to cross to a provider if a live mission is ever to gain a tool, so the content-id pin stays. `couldEverFetch` at pin time is the old dead-tool alarm from `rules-table.md`. It does not bind the set to the grants it will meet later. I am not stacking a second alarm on it. The human pin is the review, and it is a snapshot.

**Fatal flaws:**
- Make quiet revival impossible: a `HandedDown` is alive only while the rules `EntryId` it names is still newest, so a restored root has no handle to pick the old deputy up. Then the lapse fold, the restart special case, and the one-lookup claim in "Handing down: one hop" become unnecessary. As written, liveness is an absence inside an interval, and the airlock decides from the newest table ("When rules change: live" in `rules-table.md` keeps that table and no earlier one). A restart that rebuilds the cache, or a version that drops `HoldsRole` / `RoleMay` and a later version that writes them back, plays the hand-down again. The section admits this holds only if every version since the hand-down is refolded. That is kept state in a derivation costume, and the failure direction is the power returning at 3am.
- Make impostor authority impossible: strip the actor off the proposal and read `ActorId` from the station's admission entry. "An agent acts by its own proposal" leaves the id open, and the path it sketches is a `Reach` case the requester fills in. Nothing in the log today says who is asking, the sender table names the loop's system user, and the model is the thing the same section says will obey planted text. "Order of work" then ships that half first ("an agent's half can ship before people's commands") while the person's path, which already refuses assertion, waits on task 82. The same hole is the giver of a hand-down and the giver of a take-back, once an agent can be a root.
- Make the two tool-folds one function. In "One entry per change, folded by position", at a `LaterOnly` entry, for every trajectory that started before it and is still open, the station's `_makeups` value is already the new `GivenTools` and the route has applied nothing. That map is the mission's makeup today (`decided.dart`, one value keyed by mission). The next reader that asks it "what is this open trajectory running?" gets the later-start answer. A `These` of every trajectory that is open now leaves the same map untouched, so the next trajectory in the channel, including a new one at the same address after the old one ends, reverts. Separately, the driver veto is a third fold the reach algebra does not know: the stamp swaps, one weeks-long trajectory keeps the old set, and replay from the log will not match the live route unless "open at this position" is a single pure function of the log that both the stamp and the runner call. Two processes, two memories, one entry. The glass is the day those memories differ by one start.

**What holds:**
- The airlock decides and the station writes, reading an allow and a content id, never the rules table. That trust line is the right one.
- A `ToolsChanged` carries the whole `GivenTools` in canonical bytes, hashed as `GivenToolsId`. A lost earlier entry fails loud. A full replacement applied twice is the same set, so a double fold does not compound.
- Unpinned bytes never reach a provider, and a free set becomes a catalogue id before any model sees it. The ceiling stays in the operator's version.
- One hop is in the type: the handed power has no `handDown`, and only a root request can produce a `HandedDown`. There is no chain to walk.
- A person's command cites their own admitted event, and the speaker is read from that body. That half is already the right shape.
- Programs stay fixed at admission because the entry cannot name them. Fetch and web grants stay live at the call, so a new tool spends a grant only when a row still covers the request.
- The past-call fix in agent_loop (answer from the log, not from the current name set) is right on its own.
- `Anywhere` cannot be written for these rows, so one line cannot retune every mission.

**If RECAST, what to fold back:**
- In "Handing down: one hop", delete the derived-lapse paragraph, the restart caveat, and "one lookup." A `HandedDown` stores the rules `EntryId` it was decided under and is dead once a newer rules entry exists. Narrowing is a fresh hand-down by the root. A take-back remains for ending one hand-down while that version is still newest. Revival is then unrepresentable, including across a restart that only reloads the newest table.
- In "An agent acts by its own proposal" and "Order of work", the proposal carries no `ActorId`. The airlock resolves the agent by entry id from the trajectory admission the station wrote, the same move as the person's `entryOn` path. Until that field exists, the only writer of a tool change is the operator command. Cut the sentence that ships the agent's half first.
- In "One entry per change, folded by position", replace the stamp update and the runner route with one function, `toolsAt(trajectory, logPosition)`, living where both can call it. Define `OpenAndLater`, `LaterOnly`, and `These` only inside it. The station stamps a new start by calling it at the start's position. The runner delivers to open trajectories by calling it at the entry's position. `_makeups` stops meaning "the tools of this mission." `reach` is a required field with no absent case. The command writes `OpenAndLater` in full when the person chooses the wide setting. Drop the per-driver refusal. The kind stays unshipped until each live driver can send a past call whose tool is gone.

---

# TEMPER — mission-roles.md, round 3 (last)

**Overall verdict: UN-TEMPERED (provisional).** Round 3 returned RECAST from
all four families: Maxwell, Noether, Carnot and Tesla. No DISSOLVE. This was
the third and last round the temper allows. The fold below is not
strike-tested, so the design needs a fresh strike before anyone builds it.
That is Nick's call.
**Struck:** dt-1796724903, 8 Dec 21:14 to 21:19 AEDT, on mission-roles.md
at d5fe0d2, plus `rules-table.md` and a scope note (Nick's four calls not up
for strike; three facts checked against code given as facts). Round 1 and 2
strikes not sent.

**The trend is convergence, not churn.** Round 1 attacked the frame (tools as
mission state), round 2 the agent half and the edges between the folds, and
round 3 the boundaries inside a single change: which position a change has,
what the person actually asked for, and what removing a tool enforces. No
round reopened an earlier fold. All four families again hold the same core:
whole pinned sets as one mission entry, airlock decides and station copies,
one hop by type, identity from the log and never from a proposal.

## Synthesis: every flaw, and what happens to it

### Folded into mission-roles.md

1. **A change's position is the station's copy, written in allow order; a
   `These` target is fixed at the allow, and one closed by the copy is
   simply not reached** (Noether, Carnot, Tesla). The race all three found:
   the allow names `These(t)`, `t` closes, and the station either writes an
   entry every reader stops on, or never writes it and meets the same allow
   forever. Now the station copies allows strictly in the order it reads
   them, each written before it reads the next, so an older set can't land
   after a newer one. `These` is resolved at the allow's position, and a
   target closed by the copy's position gets nothing. That isn't
   corruption, and nobody stops on it. Readers stop only on a target
   outside the mission. *Rejected (Noether): fold by the allow's position.*
   Then a change allowed before a start but copied after it would precede
   the start's stamp in the fold while missing from the stamp.
2. **A start's stamp is `startToolsAt(mission, position)`; `toolsAt` is that
   stamp, then the changes routed to the trajectory after its start**
   (Maxwell; Tesla, from the other side). This removes the circular
   definition and stops `_makeups[mission]` being read as the tools of any
   open trajectory.
3. **Mission folds and the trajectory fold are separate, with a stated
   projection** (Carnot; Tesla). agent_loop sees only its routed history, so
   it can't run a mission fold. The station and trajectory_runner hold the
   mission-wide invariant (`openAt`, `startToolsAt`, routing), and agent_loop
   runs the local fold over its stamp and what was routed to it.
4. **The person's own event carries the whole command: mission, set id and
   reach** (Carnot). Permission to choose a set doesn't prove the person
   asked for `OpenAndLater` rather than one trajectory. The airlock derives
   the effect from the event. The request is only a pointer to it. The
   same goes for hand-down and take-back.
5. **An agent's proposal names a set and no reach; reach is set by the root**
   (Tesla). Otherwise planted text picks the widest reach as well as the
   set. `RoleMay` and `HandedDown` carry the reach their holder may use.
6. **The request is a sealed type, and the operator's case has its own
   writer** (Maxwell, Tesla). `OperatorAsks` is written only by the operator
   command's own logbook user. `PersonAsks(event)` and `AgentProposes`
   can't be built into it. The airlock reads the principal from the case
   and its writer.
7. **The bytes have a named source** (Noether). Pinned sets live in a store
   keyed by `GivenToolsId`. The airlock resolves an id to bytes there and
   re-hashes, and the reviewed table's pin is the authorization. "Nothing
   reads the catalogue at decision time" becomes "nothing reads the
   catalogue's list". An id-to-bytes fetch that re-hashes is a lookup, not
   a choice.
8. **A tool name can't change its bytes within one trajectory** (Tesla). A
   replacement set that reuses `fetch` with a new body would make the
   provider bind old calls to the new tool. A change is refused if it gives
   any trajectory it reaches a name already in that trajectory's tools with
   different bytes. The airlock checks this with `toolsAt`. The driver gate
   then covers only dropped names.
9. **Hand-down liveness is a pure function, `handDownLiveAt`, in flight_rules**
   (Tesla, Noether). A hand-down is dead at P if a rules version between it
   and P dropped its root below the handed power, or a take-back of it lies
   between. The airlock may keep it in memory, which it rebuilds on replay.
   The definition is shared, so a future checkpoint stores nothing the
   function can't recompute.
10. **The open-trajectory `couldEverFetch` in `write_rules_version` reads
    `toolsAt`, not the admission makeup** (Tesla). Once tools move, the
    admission is the wrong set.
11. **The release gate has a detector** (Noether, Tesla). Each live model
    driver is run against a fixture with a dropped tool name before the
    gate counts as passed.
12. **The roles window ends open missions, and the doc says so** (Noether;
    checked: `rules-table.md:449`, "a new rules-file format, so an infra
    window and a fresh logbook"). Stage 2, the operator's change, needs no
    new rules format. Stage 3 does.
13. **Removing a role doesn't itself change any tools** (Tesla). It ends the
    power to make further changes. Tools already given stay until someone
    changes them.

### Named tradeoffs (owner, cost, reason)

14. **Removing a tool is not a security boundary** (Noether, Carnot). The
    airlock decides calls on grants, not tools, so a removed tool's request
    is still allowed if a grant covers it. That is the rules table's own
    rule ("a tool adds no reach"), read the other way. *Owner:* the
    operator. *To deny an action, withdraw the grant.* Removal is what the
    model is offered. agent_loop is the enforcement point for "X was taken
    away", for a call it hasn't proposed yet. A model response returned
    across a change is judged at its own log position. *Cost:* a stale or
    restarted loop could propose a removed tool's action once, and the
    airlock allows it only if a grant still covers it.
15. **Nick's call: a pinned set meets grants added after its pin** (Noether,
    Tesla). The pin reviews a set against the grants of its day. A broad
    grant added later, reviewed alone, can switch on a fetch tool in a set
    pinned earlier. Options: (a) only the operator may give a set with a
    fetch tool (Tesla; this leaves roles little to give, since most tools
    are fetches); (b) `write_rules_version` lists, for every new or widened
    grant, the pinned sets whose tools it would let out, so the operator
    sees both halves together; (c) accept it. *Proposed:* (b).

### Disposition

UN-TEMPERED (provisional). Items 1 to 13 are folded and 14 is named. 15 is
Nick's. A round 4 would strike the fold of items 1 to 15; whether to run it
before stage 2 is built, or only before stage 3, is Nick's call. Stage 2,
the operator's change, touches items 1 to 3, 7, 8, 10, 11 and 14, and
nothing about roles.

Each family section below was written when it returned, in arrival order.

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** The trust lines now hold and the agent half is honestly gated, but the one function both readers call is defined in terms of itself for a new start, and the request that starts every change has no writer lock or principal shape, so the airlock can't tell the operator's request from a person's.

**Producer first:** Two checks are in play.
- **Disagreeing stamps.** The harm: a new start gets different tools from the station than a replay or the runner would compute. The producer is ours: the stamp rule ("stamps a new start with `toolsAt` at the start's position", "One entry per change") feeds `toolsAt` a trajectory whose admission tools *are* the stamp being computed. Each implementer breaks the loop their own way. It can be removed by definition, not checked: a mission-level fold `startToolsAt(mission, position)` (the mission's first makeup, then each `OpenAndLater` or `LaterOnly` change before the position), and `toolsAt(trajectory, p)` = its stamp, then each change routed to it after its start. Then no reader can disagree with another.
- **An unlimited request.** The harm: a change written with the operator's authority that the operator never asked for. The producer: the request kind in "Deciding a change" step 1 has no sender lock, and the operator principal has no shape, so anything that can write that kind as the station's user, or a station bug turning a person's command into a request without an event, is the operator. It can be removed: the request is a sealed type, `OperatorAsks` (written only by the operator command's own logbook user, a sender-table lock like a rules version's) or `PersonAsks(event)` or `AgentProposes` (a proposal on the trajectory's own chain). The airlock decides the principal from the case and its writer, never from a field.

**Fatal flaws:**
- **Make disagreeing stamps impossible: define `startToolsAt(mission, position)` and build `toolsAt` on it** (missing definition, one-line fold). As written, "stamps a new start with `toolsAt` at the start's position" is circular, which reopens exactly what round 2 closed by putting one function in flight_rules.
- **Make an unauthorised operator request impossible: give the request a sealed shape and the operator a writer lock** (unstated assumption). The doc locks `ToolsChanged` and `HandedDown` to the station's user but says nothing of who may write the request the airlock decides. The operator is the root of every ceiling, so its request is the most powerful entry in the design, and it is the only one with no lock. Also, `HandedDown` and its take-back are requests too, and the same sealed shape covers them.

**What holds:**
- Every round 2 fold, checked against code where it could be: the replay-from-start premise for "ended" (`airlock_service.dart:80`); `_admissionOf` for the agent; the station's allow-id set.
- The agent half gated honestly: no start decision names an agent, so agent-held power waits on docking_station's open calls, and the doc says so.
- The allow names the whole effect, copied once; `reach` required; driver support for removed tools as a release gate.
- Nick's four decisions built as decided, with the risk named and owned.

**If RECAST, what to fold back:**
- Add `startToolsAt(mission, position)` beside `openAt`, and define `toolsAt` as the stamp, then routed changes after the start.
- In "Deciding a change", make the request a sealed type (`OperatorAsks`, `PersonAsks(event)`, `AgentProposes`) with `OperatorAsks` locked to the operator command's own logbook user, and say the principal comes from the case and its writer.

---

## NoetherNullPointer's Design Strike

**Verdict:** RECAST

**Summary:** The design claims one conserved quantity — "a trajectory's tools at a position are a pure function of the log up to that position, and the effect of a change is a function of the decision" — and quietly breaks it in three places: the entry's *position* is chosen by the station after the decision, the model's *menu* is a lossy routed projection, and *removal* is not represented at any point the airlock reads.

**Producer first:** Two producers carry the load.

(a) The harm: a mission runs an older tool set than the log decided for it, or a legitimate change is dropped and every reader stops. Producer: the station's *second* write (`ToolsChanged`), whose position is chosen by the station after the airlock decided, and which is retried at the tip when a write is lost between the allow and the entry. Ours, and removable: make the change's effective position the position of the allow (or the request) it copies, so the effect is a function of the decision. Then the checks that exist only to police the second write — the "allow ids already written" set, the `LogbookNoRestartChanges` stop on a second entry naming one allow, and the station's `These`-is-open refusal — all become unnecessary. They are guarding a producer that can be deleted.

(b) The harm: a tool the operator removed still runs. Producer: no enforcement point holds the trajectory's tool set, so removal exists only as a message agent_loop prints, and agent_loop's view is a routed, at-most-once projection of the log. Ours, and removable: have the decision that allows a call resolve the proposing tool against `toolsAt(trajectory, position)`. Then "X was taken away" is a courtesy, not the guard.

The rest: the `GivenToolsId`/bytes hash check has an untrusted producer (a requester supplying bytes) crossing a trust boundary, so it stays — and the station is already structurally unable to produce it, since it copies bytes it never re-encodes. The pin check likewise stays, but see Fatal flaw 3: the person's path carries only an id, so the check cannot even be evaluated there. `couldEverFetch` on pinning and on writing a rules version has *our* producer (the operator command) and the right shape: fails loudly, decides the same on replay. The release gate's producer is our drivers' serializers, already being fixed in the drivers, so the gate is a release-ordering promise with no detector — give it one or fold it into the driver change.

**Fatal flaws:**

- **The position of a change is chosen by the writer, not by the decision. [BROKEN INVARIANT / ORDERING]** "One entry per change, folded by position" claims the station's copy lands "after the tip, so its position relative to admissions is exact." But the allow already has a logbook position; the copy has the *station's write* position. So `reach` is defined against a position that does not exist when the airlock names it. Two failures follow. (i) A write lost between allow and entry is retried at a later tip, so an *older* set lands after a newer change and clobbers it — exactly the harm the "at most one `ToolsChanged` per allow" guard exists to prevent, and the guard cannot see it because the first write never happened; the guard covers re-delivery, not the retry. (ii) A `These(ts)` whose trajectories have closed by the retry is refused by the station, or written and then treated as unreadable by every reader, "never skipped" — a lost write becomes a dropped change or a permanently stopped log. The doc's "guard against a corrupt log" is guarding *our own* late write.

- **Removal is not enforced anywhere the enforcement point reads. [WRONG OPTION-FRAME / UNSTATED ASSUMPTION]** "The airlock decides every call's proposal against the rules table, and knows nothing of tools. So a new tool widens nothing the airlock allows." True — and it means *removing* a tool narrows nothing the airlock enforces either. A removed tool's fetch is still allowed if a grant covers it. The only thing that stops it is agent_loop's "a removed tool answers 'X was taken away'", whose input is a routed, at-most-once history — while the design deliberately keeps past calls to X in the request so the model keeps seeing X. A dropped route, a loop restart before the route lands, or the model naming X from its own history, and X runs. "The station, the runner, agent_loop and any replay call the same functions over the same entries, they can't disagree at any position" is false: three fold the log, one folds a projection of it.

- **The bytes for a pinned id have no stated source at decision time. [MISSING FAILURE MODE / UNBUILDABLE AS WRITTEN]** A person's command "carries the exact content id the person chose"; the allow must name `GivenTools.bytes` *and* its id; the check is "the entry's bytes hash to the pinned id"; and "nothing reads the catalogue at decision time". Either the requester supplies the bytes (the person's path supplies only an id, and a model reproducing canonical bytes is the model writing tool text), or the airlock resolves id→bytes from the catalogue, contradicting the stated property. As written, the person's path cannot produce an allow.

- **The per-trajectory tools stamp is a second copy of a derived value, and any fix to the position flaw invalidates it. [REDUNDANT STATE]** "The station stamps a new start with `toolsAt` at the start's position, written once; a restart refolds the log and never re-stamps." That equality holds only while a change's position equals its write order. Order the change by the allow's position — the fix for the first flaw — and a change decided before a start but written after it folds *before* the stamp, so the stamp and the fold disagree. The stamp must go; the mission's admission is the only base case the fold needs.

- **"Ended" is the one piece of state that is neither in the log nor a bounded function of it. [BROKEN REPLAY INVARIANT]** "Deciding a receiver's use is one lookup" is false. Validity is "the root's row held at least this power *continuously* since the hand-down" — a fold over every version in between, memoized in the airlock. The doc names the checkpoint dependency itself and adds no mechanism; a future checkpoint silently revives ended powers, and a restored root hands down again. Either derive it in the fold (`powerAt(holder, position)`) so replay reproduces it like everything else, or put it in the type the checkpoint carries.

- **The pin's review is against grants that are no longer frozen. [UNDER-COUNTED BLAST RADIUS]** "Pinning a set says 'these tools, under the grants they will meet'." Grants are live rows; the set meets grants that did not exist when it was pinned. A broad grant added later (reviewed alone) and a broad fetch tool pinned earlier (reviewed alone) widen the pair with no review that sees both — the reverse of the case the design reasons about. Run the pin review over the new version's grants at every version that changes grants, not only over open trajectories' tools.

- **The window that turns roles on ends every open mission, and the design never says so. [BLAST RADIUS]** These rows need a new rules-file format, and rules-table.md's own rule is that a new rules-file format brings a fresh logbook. The design's motivating case is a mission open for days to weeks; the deploy that enables live tool changes closes it. State the consequence, or fold the rows into an existing format.

- **The release gate is a promise with no detector. [CHECK WITHOUT A PRODUCER FIX]** "`ToolsChanged` ships only once every live model driver can send a past call whose tool is gone" — "every live driver" is discovered at deploy, not at build, and a driver that errors surfaces as a stalled mission, not a failed gate. The producer is our serializer and is being fixed there; give the gate a startup assertion (the serializer accepts a call whose definition is absent) or ship the driver form first.

**What holds:**

- The type discipline conserves real quantities: `GivenTools` in the vocabulary makes name-uniqueness a property of the type, `GivenToolsId` cannot pass as another id, `Power` is sealed with one case, and a handed-down power *has no `handDown` field*, so every chain is one hop long by construction — no chain walk, no fixed point, no cycle to detect. That is a genuine symmetry.
- Programs cannot be changed by this entry: it holds a `GivenTools` and nothing else, so a change that restarts a program runner is unrepresentable, and trajectory_runner's refusal holds. Real conservation at the type level.
- The airlock-decides / station-writes split is right, and "the station copies the bytes rather than composing its own" is a sound argument *for the bytes*. It is the position that the station composes, and that is the field that matters.
- `reach` as a required closed set with no absent case, and "a decoder never supplies the widest case for a missing field", is the correct default-safety shape.
- The catalogue pin as the review of tool text, and "no unpinned bytes reach a model", is the right rule; the id-over-exact-bytes check is the right shape once the bytes' source is named.
- `couldEverFetch` on pinning and on writing a rules version, with the loud flag and the same decision on replay, is the right shape: fails loudly in the safe direction, never slow.
- The `_answerTo` fix — a past call's answer comes from the log, its proposal and outcome, whatever the tools are now — is correct and is a strict improvement independent of this design.

**If RECAST, what to fold back:**

- Order every change by the position of the decision that authorized it, not the position of the copy. Fold the airlock's allow directly, or key `ToolsChanged` by the allow's logbook position; `These` is evaluated against `openAt(decision position)`. Delete the "allow ids already written" set, the `LogbookNoRestartChanges` stop on a second entry naming one allow, and the station's `These`-is-open refusal — all three guard a producer you just deleted.
- Make removal enforced, not advised: the decision that allows a call resolves the proposing tool against `toolsAt(trajectory, decision position)`. A tool not in the set is refused. Say in the doc that a removed tool is refused, not merely unoffered, and that agent_loop's message is a courtesy.
- Name where the bytes live: a content-addressed store keyed by `GivenToolsId` whose resolution re-hashes, with the reviewed table's pin as the authorization. The person's command carries the id; the airlock resolves and verifies. Restate the property as "nothing reads the catalogue's *list* at decision time".
- Delete the per-trajectory tools stamp and "written once, never re-stamped". The mission's admission is the only base case; `toolsAt` derives a trajectory's starting set from the mission's admission and the changes before its start.
- Derive hand-down validity in the fold (`powerAt(holder, position)`) and delete the ended memo; if a checkpoint ever exists, say in the type that it must carry the derived set.
- Widen the rules-version review to every pinned catalogue set against the new version's grants, not only open trajectories' given tools.
- State what the roles window does to open missions, and either accept a fresh logbook explicitly or fold the new row kinds into an existing format.
- Give the driver release gate a detector, or fold it into the driver change and delete the gate.
---

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** The authority model can hold, but the command binding and commit boundary remain unsafe as written. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are. Here, the wasted work is interpreting an authorization twice while claiming one shared fold guarantees agreement.

**Producer first:** Harm: a person's choice can become a broader tool change than they authorized. Trigger: a request references their genuine event but supplies a different reach. Producer: the airlock authenticates the person and reads the set id from their event, yet obtains the remaining effect from the request. Delete that producer by making the authenticated command itself carry the complete effect. Harm: an ordinary trajectory closure can make an authorized change uncommittable or unreadable. Trigger: a named trajectory closes between proposal and station commit. Producer: the station materializes an earlier allow at a later position while requiring its targets to remain open there. Remove that temporal dependency by resolving explicit targets at authorization and making subsequently closed targets inert. Identity authentication and validation of pinned bytes cannot disappear: untrusted events and tool definitions still cross the trust boundary.

**Fatal flaws:**
- Make unauthorized widening impossible: the person's authenticated event must contain the complete typed command—mission, reach, and exact set id—and the airlock must derive the effect directly from it; then request-to-command matching checks become unnecessary. The current text binds only the content id. Permission to choose a set does not prove that the person requested OpenAndLater rather than These(one trajectory). Apply the same complete-command rule to handing down and taking back powers.
- The allow-to-ToolsChanged boundary has no defined outcome when These targets close between authorization and commit. The station must copy the whole allowed effect, but must also refuse targets that are no longer open at the commit position. A later reader must stop on such an entry. Resolve targets at the authorization boundary and let closed targets have no subsequent effect; retain immutable mission membership as a type or admission reference. Do not add another freshness check that merely moves this race.
- The claimed shared fold does not have shared inputs. The station sees mission admissions, closures, and changes; agent_loop sees its routed trajectory history. A These entry can name other trajectories whose admissions and closures that loop never receives, so it cannot perform the mandated open-set validation or run the advertised mission fold over the same entries. Define a mission fold that produces a trajectory-local projection, and a separate local fold consuming that projection. State which reader validates the mission-wide invariant.
- A removed tool is judged at the call's own log position, but the design never identifies the authoritative event or component that binds a model-produced call to that position and enforces the judgment before action proposal. An in-flight model response can return X after ToolsChanged removes X. Fixing historical answers and supporting undefined historical tool names do not settle this execution path. Specify the response-to-proposal transition, including concurrent changes and multi-call responses; otherwise removal has an undefined enforcement boundary.

**What holds:**
- Pinned exact bytes, a distinct GivenToolsId, and complete replacement sets provide a useful immutable unit of authorization.
- Keeping programs and network makeup fixed substantially limits the change's blast radius.
- One-hop delegation and permanently ended hand-downs are coherent under the supplied full-replay facts.
- Stable agent identity is correctly treated as an admission prerequisite rather than inferred from pooled process users.
- The historical-answer correction and model-driver release gate address real consequences of tool removal.

**If RECAST, what to fold back:**
- Keep the owner's four decisions. None requires the unsafe command binding or ambiguous commit semantics.
- Make authenticated commands complete immutable effects, with transport requests carrying references rather than independently interpreted effect fields.
- Choose one target-resolution boundary and explicitly define closure between authorization and application.
- Separate mission-state reduction from trajectory-history reduction, with a specified projection connecting them.
- Define the execution boundary for calls returned across a tool change before shipping the operator-only stage.
- Dijkstra: "Simplicity is prerequisite for reliability." Reduce the number of places that interpret authority and reach; every repeated interpretation adds entropy without adding power.

---

## Tesla, the Arc-Prophet's Design Strike

**Verdict:** RECAST

**Summary:** The spine rings true, and it still shatters at stage 2: the pin, the live grants, and the mission-keyed makeup are three oscillators with no common frequency, so the first change that is not the widest set, kept forever, on every open trajectory bricks the log or hands a trajectory tools the fold cannot represent.


**Producer first:** A catalogue pin plus `RulesVersion.couldEverFetch` is being asked to stop a mission from using a fetch allowance no one reviewed against that tool. The producer is ours: `ToolsChanged` applies a global content id while fetch rows stay live and additive, and the pin check only rejects a fetch tool that no grant, at no address, could ever let out. `couldEverFetch` takes a trajectory `at` (`rules-table.md`, "What stays fixed at admission"); a catalogue pin has none. Role and agent paths can be made unable to produce this by a type that cannot carry a fetch tool; the operator command cannot, because that same trust root already writes the grants. The open-trajectory `couldEverFetch` in `write_rules_version` still reads admission makeup, so once tools move it checks a set the mission may no longer be running.

`These(ts)` is checked so a corrupt reach cannot widen a change. The producer of a dead log is ours: the reader treats "not in `openAt` at the `ToolsChanged` position" as corruption, while the station copies the allow's id list from an earlier position and will not consume an allow it refuses to copy. A close between the two positions is the trigger; the position-shifted open-set test is the producer. Restricting the corruption guard to "not in this mission" removes it. A foreign-mission id can still be written by a corrupt station user; that residual stays, because the sender table already collapsed every trusted writer into one user.

The driver release gate is being asked to stop a history call from being refused or replayed as the wrong tool. Removal is the case it names. The producer of a rebound is ours: drivers bind calls by name, and a whole-set replacement may reuse a name with new bytes. Name-immutable history on a trajectory makes redefinition impossible; the detached form then stays only for a dropped name, which still has to cross the provider wire.

`toolsAt` is being asked to stop two readers from running different tools. The producer is the drawer the design names: `DecidedSoFar._makeups` is keyed by mission (`mission-roles.md`, "One entry per change"), and `LaterOnly` / `These` need each start entry's own stamp. Reading only that start entry makes the collapse impossible.

The ended-hand-down mark is being asked to stop a restored root from reviving a deputy. The producer is the mark living in airlock RAM, with the doc telling the next checkpoint to store that set. A pure `handDownLiveAt` beside `toolsAt` makes a second recomputation unable to revive anyone; no second guard.

The agent proposal is being asked to stay inside the giver's ceiling. The producer is a `reach` field the model writes, while `ChangesToolsTo` ceilings only the set ids. Dropping `reach` from the proposal makes a planted widest-reach impossible. The human command still writes `OpenAndLater` in full.

One request shape that can say "operator" can be produced on a path that starts in the conversation. A distinct operator entry kind, unconstructable from a person's event or an agent proposal, removes that.

**Fatal flaws:**
- Make a stuck or unreadable log impossible: in `These(trajectories)` (`mission-roles.md`, "One entry per change"), coverage is the trajectory ids in the allow, judged at the proposal position stored on that allow; a trajectory that closes before the station appends the entry is not covered and is not corruption. Then the reader's "not in `openAt` at the entry" stop, and the station's matching refuse, become unnecessary. As written, stage 2 can already do this: the operator command chooses `These`, the airlock allows, a close lands, the station either copies an entry every restart will treat as `LogbookNoRestartChanges`, or withholds the copy and meets the same allow forever, because an unwritten allow is not in the consumed-allow set.
- Make "open trajectories keep the old set, new starts take the new one" impossible to get wrong: `toolsAt` takes `GivenTools` only from that trajectory's start entry, the stamp written once at that position, and then applies `ToolsChanged` after that start whose reach covers it. Retire `DecidedSoFar._makeups` (keyed by mission) as an input to the fold. The design states the state — after `LaterOnly`, open trajectories and later starts differ — and then names a mission-level makeup as what the station keeps for the fold. A faithful build will overwrite or reread that one makeup and put the later set on trajectories the reach excluded. `agent_loop` "folds what it was routed" is a second oscillator; it has to call the same `toolsAt`, or a missed route is a permanent private tool list.
- Make a past call bind to a new body impossible: along one trajectory, a name already present in history may be dropped or kept byte-for-byte, never redefined. Then the replacement case needs no driver heroics. The release gate in "Order of work" only demands a form for a tool that is gone; the ordinary operator act is to swap in a revised catalogue set that reuses `fetch`. The request still carries the new `fetch` definition, and the provider binds the old call by name. Six hours later the history is a different tool. Dropped names still need the detached form, because that wire is outside the type.
- Make an unreviewed fetch wake-up impossible on every path that is not the operator: `ChangesToolsTo` names only sets with no fetch tool, so a hand-down and an agent proposal cannot put a fetch tool on a live grant. The pin-time `couldEverFetch` run "over the set's fetch tools" (`mission-roles.md`, "What a tool change switches on") then becomes unnecessary as a review. It has the wrong polarity for the sentence above it — it rejects a tool nothing could ever let out, and it has no mission `at` to run against — so an any-address row anywhere in the table blesses the pin for every mission, and a grant row added after the pin still meets a tool that is already in use. Point the existing open-trajectory `couldEverFetch` at `toolsAt` for each open trajectory; aimed at admission makeup it will block a real withdrawal on a ghost tool, or miss a tool `ToolsChanged` just gave. The operator command remains able to grow fetch surface; that root also writes the grants, so this design cannot delete it.
- Make revival impossible without a private set: define `handDownLiveAt` in flight_rules as a pure fold — a `HandedDown` is dead at P if any rules version strictly between it and P dropped the root below the handed power, or a take-back of that entry id is in between — and delete the checkpoint sentence under "Handing down: one hop." The RAM latch, rebuilt because the airlock subscribes from the start, agrees with the log only inside that one process. The doc's own future, a checkpoint that stores the ended set, is a second clock: a restored `HoldsRole` plus a cache that missed the gap hands the deputy the power again at 3am, and the log still looks like the operator meant to give it back.
- Make the model unable to choose the blast radius: an agent proposal names a pinned set id and no `reach`. The root writes the reach on `RoleMay` / `HandedDown`, whole or narrowed, the same way it narrows sets. `ChangesToolsTo(sets)` (`mission-roles.md`, "Roles in the rules table") ceilings the ids and then says choosing reach is part of writing the change, so the injection the giver accepted — planted text picks among reviewed sets — also picks `OpenAndLater` for every trajectory that agent runs. The human command keeps Nick's default: it writes `OpenAndLater` unless that person's own event body says otherwise, the same place the content id is already taken from.

**What holds:**
- The station copies `GivenTools.bytes` and the id off the allow and writes at most one `ToolsChanged` per allow. There is no second encoding to drift, a replay cannot apply an older set after a newer one, and a missing `reach` has no decoder default.
- Programs stay in the admission type, so a tool entry cannot restart a runner or retune `programsNetwork`.
- Person and agent identity are taken from the admitted event and the trajectory admission, not from a name the model wrote, and not from the pooled `loop-<n>` user.
- One hop is a type with no `handDown` field. That cycle cannot be built.
- A past proposal the airlock already allowed still runs, and a call not yet proposed is judged at its own log position. That matches live grants: what has already left the airlock is not rewound.
- Whole-set entries, content id over the canonical bytes, `GivenToolsId` as its own type, and "26HA039 is not this design's to fix" are the parts I would build on.

**If RECAST, what to fold back:**
- Stage 2, in "One entry per change": `toolsAt` / `openAt` stay the only reach definitions; `toolsAt`'s admission input is that trajectory's start-entry stamp, never `_makeups[mission]`. `These` stores the allow's ids against the proposal position on the allow; failure to be open at the later write consumes the allow with a refusal entry and does not stop the log. Corruption remains only a trajectory id outside the mission.
- Stage 2, same section and "Order of work": a trajectory's history may not see a name change bytes. The driver gate is only the detached form for a dropped name, and it is a run against each live provider with a replaced-name fixture before anyone calls the gate passed. `agent_loop` offers `toolsAt` at the turn's position, routing included.
- Stage 2, "What a tool change switches on": delete "these tools, under the grants they will meet" as the meaning of a pin. Pins stay "these bytes, this id." Fetch-bearing sets are operator-command only; `couldEverFetch` for open trajectories reads `toolsAt`. The operator command prints the mission's current fetch rows beside the set it is about to write.
- Stage 3, "Handing down": replace the in-memory ended mark and the checkpoint dependency with `handDownLiveAt` next to `toolsAt`. Take-back stays a written entry.
- Stage 3, "Roles" and "An agent acts": `ChangesToolsTo` does not carry fetch tools and does not carry a model-chosen reach. Reach lives on the role row and on the hand-down, set by the root. The operator path is its own log kind in every stage, so a bad change can be undone without a `HoldsRole` row, and removing a role does not itself write a `ToolsChanged`.


## Round 4

**Overall verdict:** RECAST (3 of 3 seated). Past the three-round budget, struck at Nick's call 6 (16:56 11 Dec).
**Struck:** dt-1796968590 on mission-roles.md + rules-table.md at 7a034ce. Seated: Maxwell, Noether, Carnot. Tesla dark (Grok Build balance, HTTP 402).

### Per-family verdicts

| Family | Verdict | One-line |
|---|---|---|
| Maxwell (Claude) | RECAST | Stage 2 builds in-flight machinery it could defer; the name rule reads today's tools, not history |
| Noether (DeepSeek) | RECAST | The name rule is checked before the copy position exists; the sender table is load-bearing and unverified |
| Carnot (GPT) | RECAST | Reused names give old calls new bodies; stage 2's pins need a format change the doc says it doesn't need |

### Fatal flaws (deduped, most severe first)

1. **A tool name can get a new body inside one trajectory** (all three). Two paths lead there. (a) History: X is given and called, dropped, then re-added with new bytes. The rule reads `toolsAt`, where a dropped X is absent, so it passes, and old calls bind to the new X (Maxwell, Carnot). (b) Race: the airlock allows A, then B, before the station copies A. Both checks read the same `toolsAt`, so conflicting bodies land in correct allow order (Noether, Carnot). **Fold, which makes this impossible:** within a stack, a tool name has one body forever. `write_rules_version` refuses to pin a set in which a name's bytes differ from those of any set ever pinned in that stack, so a new body needs a new name. The bytes come only from pins, so no trajectory can ever see two bodies under one name. The per-trajectory refusal and the race both go away. This is Carnot's "immutable callable identity", with the identity being the name.
2. **Stage 2 needs a new rules format** (Carnot; checked: the table reader accepts only `format`, `startingModel`, `people`, `rules`, `rules_table.dart:992`). Catalogue pins in the rules table are a new format, and a new format is a window that ends open missions (`rules-table.md`, the one-shape rule). **Fold, Nick's call:** (a) pins become their own logbook kind, a catalogue version, written by a sender-locked command like a rules version. That's additive, readers learn it first, and no window is needed. Or (b) stage 2 takes the window. I'd take (a): it also keeps the operator's reviewed tool catalogue apart from the grants table.
3. **The sender table is unverified, and stage 2 makes it the whole attestation** (all three). With `OperatorAsks` as stage 2's only principal, a misconfigured table makes any writer the operator. **Fold:** the airlock's startup check of the sender table becomes a stage 2 prerequisite, failing closed, not an open task beside it.
4. **Stage 2 builds in-flight machinery it could defer** (Maxwell). The driver release gate, the dropped-name fixtures on Nick's plan, the response-across-a-change window, and the name rule all exist only because a change reaches trajectories already open. **Fold, Nick's call:** split stage 2. 2a is the operator's change at `LaterOnly` only: new tools for new threads, with no driver gate. 2b adds `OpenAndLater` and `These`, with the gate. Fold 1 already removes the name rule from both.
5. **Call 5 is still open, so a pin's review has no lasting meaning** (Noether, Carnot). Before stage 2 ships, Nick decides call 5. If (b), the list of pinned sets each grant would let out becomes part of what `write_rules_version` prints for review.
6. **Readers before writers** (Carnot). Every reader of `ToolsChanged` (trajectory_runner, agent_loop, the airlock) ships reading the kind before the station writes one. The order of work should say so.
7. **Replay writes a second allow** (Noether). **Checked, false for the existing path:** after catching up, the airlock decides only proposals not already answered in the log (`airlock.dart:648`, `:727`). Fold one line: the three request kinds join that `answered` set.
8. **Stage 3's prerequisites** (Noether): the station naming the agent, and the translators marking a person apart from a bot. The doc already says stage 3 can't act until they land. It should name owners: docking-station-6e, and each module's session.

Considered and set aside: Noether's idea of making `ToolsChanged` a rules version. Rules versions are the operator's alone, and per-mission changes by people and agents would then need operator writes.

### What holds

Every seated family kept these:
- One whole-set `ToolsChanged` per allow, copied in allow order.
- Content ids over exact bytes, with `GivenToolsId` as its own type.
- The mission and trajectory folds as pure functions.
- Fixed-at-admission programs.
- One-hop hand-down by type, and `handDownLiveAt`.
- No unpinned bytes ever reach a model.
- Removing a tool is not a security boundary, named and owned.

### Disposition

RECAST, and the design stays **un-tempered (provisional)**: four rounds, four RECASTs. That said, each round's findings have been narrower than the last, and none of this round's attacks the core: the copy order, the folds, the sealed request, the pins. Folds 1, 3, 6 and 7 are mechanical. Folds 2 and 4 are Nick's calls, and each makes stage 2 smaller. My recommendation: fold all eight. Then build stage 2a, the operator's `LaterOnly` change with catalogue versions and the sender-table check, without a fifth strike, since 2a carries none of the in-flight machinery. Strike again before 2b or stage 3.

### Round 4 strikes, in arrival order

(Maxwell's strike follows; then Noether, Carnot, and Tesla's dark seat.)

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** Stage 2 builds its most expensive machinery (the driver release gate, the response-across-a-change window, the name-bytes rule) to serve open trajectories, and its name-bytes rule checks today's tools when the hazard lives in the whole history.

**Producer first:** Three checks guard outcomes a different reach would stop producing. (1) The driver gate and its plain-text fallback guard "a provider rejects or misbinds a past call to a tool no longer defined". (2) The two-position rule in agent_loop guards "a response computed under old tools runs a removed tool". (3) The name-bytes refusal guards "the provider binds an old call to a new tool body". The producer of all three is one choice: a change reaches trajectories that are already open (`OpenAndLater`, `These`), so a single trajectory's history spans two tool sets. That producer is ours, and it can be removed for stage 2. If stage 2's operator change ships with `LaterOnly` as its only reach, no trajectory's tools ever change after its start. Then the driver gate, its fixtures on Nick's plan, the window, and the name rule are all unnecessary for stage 2. They return only when open-trajectory reach ships, and they can ship with it. The station-stops-on-a-foreign-target check guards an airlock bug, and the airlock is a separate program whose output crosses a trust boundary, so that check stays.

**Fatal flaws:**
- **Make "one trajectory's history spans two tool sets" impossible in stage 2: ship the operator's change with `LaterOnly` only. Then the driver release gate, the dropped-name fixtures, the response-window tradeoff and the name-bytes rule become unnecessary until open reach ships.** (Wrong option-frame; "Order of work" 2, "agent_loop folds its own history", "The model drivers".) Call 4 settled the *default* reach between "every open trajectory" and "the commanding trajectory only". It never priced the reach that needs none of the in-flight machinery. Stage 2's own motivating case, 26HA039, is out of scope by the doc's own item 1. So stage 2 is buying general machinery, and the cheap version can come first: new tools for new threads. `OpenAndLater` and `These` then land as a stage 2b with the gate, measured on the real providers. This also gets the first `ToolsChanged` into production without waiting on every driver's fixture.
- **The name-bytes rule checks the wrong set: it reads `toolsAt` (tools now), but the hazard is any call in history.** (Broken invariant; "A tool name never changes its bytes within one trajectory".) Take X, given and called, then dropped by a change, then re-added with different bytes by a later change. At the re-add, X isn't in `toolsAt`, so the rule passes. The trajectory's history now holds calls to old-X answered against new-X's definition, which is exactly the misbinding the rule exists to stop. The invariant the doc states ("never changes its bytes within one trajectory") is right. The check it names doesn't enforce it. Fold: a trajectory fold `namesEverGiven(trajectory, position)` (every name with its bytes across the stamp and every routed change), and the refusal reads that. Or simpler: a dropped name can never be re-added to the same trajectory.
- **The airlock trusts the sender table unverified, and the design makes that load-bearing for a new principal.** (Unstated assumption, named but not closed; "Deciding a change", step 1.) The doc names it as an open airlock task. But stage 2's `OperatorAsks` is the only principal in stage 2, and a misconfigured sender table makes any writer an operator. Fold: make that airlock startup check a stage 2 prerequisite in "Order of work", not an open task beside it.
- **Today's agency decision: one stack per agency** (Nick, 11 Dec). Each stack has its own rules table, catalogue store and pins, so a catalogue set reviewed in one stack is not pinned in another. Not a flaw, but "Where the catalogue's bytes live" (Open question 1) now has a per-stack answer, and the doc should say pins never cross stacks.

**What holds:**
- One whole-set `ToolsChanged` per allow, copied by the station in allow order onto its one chain. Exact position, no difference-folding, replay-safe.
- The sealed request whose kind is the attestation. No identity read from a body the model wrote.
- Folds as pure functions in flight_rules, shared by the station, the runner, agent_loop and the airlock.
- Pinning as the review, with no unpinned bytes ever reaching a model.
- Fixed-at-admission programs, by the entry's type.
- One-hop hand-down by type, and `handDownLiveAt` as a pure function of the log.
- The `_answerTo` fix (right on its own).

**If RECAST, what to fold back:**
- Split stage 2: 2a is the operator's change with `LaterOnly` only, with no driver gate and no window. 2b adds open reach with the gate and fixtures.
- Replace the name rule's `toolsAt` read with a fold over every name the trajectory was ever given, or forbid re-adding a dropped name.
- Move the airlock's sender-table startup check into stage 2's prerequisites.
- Say catalogue pins are per stack.


## NoetherNullPointer's Design Strike

**Verdict:** RECAST

**Summary:** The design breaks the invariant that every permission change is ordered once by the rules version that authorizes it; it adds a second, asynchronously copied order (`ToolsChanged`) and then places the name-stability and idempotency checks in the airlock, where they cannot see the final position or the same request.

**Producer first:**
- The name-conflict check (“A tool name never changes its bytes within one trajectory”) exists to prevent a trajectory from holding two different tool definitions under one name. The harm is a provider binding old calls to new bytes, or the model seeing inconsistent tools. The producer is the airlock’s decision-time check using `toolsAt` at the request position, while the actual reached set is fixed at the station’s copy position; new starts and earlier pending changes are invisible to it. This producer can be removed: enforce the conflict check at the station when it writes `ToolsChanged`, where `openAt` and the prior entries are final. Then the airlock check is unnecessary.
- The station’s `DecidedSoFar` allow-id dedup exists to prevent a replayed allow from applying an older set. The harm is duplicate `ToolsChanged` or duplicate `HandedDown` entries, leaving orphaned powers. The producer is the airlock re-deciding a request after restart and writing a new allow with a new id; the station dedups by allow id, not by the request the allow answers. This producer can be removed: make the airlock idempotent per request, or have the station dedup by the request id. Then the allow-id check is unnecessary.
- The sender-table lock exists to attest the principal (`OperatorAsks`, `PersonAsks`, `AgentProposes`). The harm is a lower principal changing tools by writing an entry the airlock reads as operator. The producer is the airlock trusting the logbook sender table without verifying it at startup (`airlock-39`), which the design says is an open task. This producer can be removed: verify the sender table at startup and fail closed; make it a prerequisite.
- The content-id rehash and cross-mission target checks guard against corrupt bytes or a wrong-mission allow. Their producers are bugs in the airlock or writer; they cannot be structurally removed entirely, so they stay as fail-closed second lines.

**Fatal flaws:**
- **Broken invariant / race: name-stability is checked before the effect position exists.** In “A tool name never changes its bytes within one trajectory”, the airlock checks `toolsAt` for every trajectory the change reaches. But `OpenAndLater` reaches trajectories that start between the request and the station’s copy, and earlier allowed changes may not yet be copied. The airlock cannot see the final reached set or their current tools. The check must move to the station’s `ToolsChanged` write, or the allow must carry a precondition the station validates.
- **Non-idempotency / missing failure mode: one effect per request is not conserved.** The airlock replays from the start on restart (`bin/airlock_service.dart:80`). It can re-decide a request and write a second allow with a new allow id. The station dedups by allow id (`DecidedSoFar` keeps allow ids), so it writes a second `ToolsChanged` or `HandedDown`. For hand-downs, a take-back names one entry, leaving the duplicate live. This breaks the claim that a replayed allow cannot apply an older set.
- **Unverified trust boundary made load-bearing.** The design says the airlock trusts the sender table without checking it, and verifying at startup is an open airlock task. The entire principal-attestation scheme (`OperatorAsks`, `PersonAsks`, `AgentProposes`) rests on this. A misconfigured table or wrong logbook turns `PersonAsks` into `OperatorAsks` with nothing to catch it. A design cannot ship a trust boundary on an open task.
- **Security hole left open by call 5.** A grant added after a pin meets the pinned sets unreviewed. The proposed fix (b) is only proposed, not designed. Until `write_rules_version` lists, for every new or widened grant, the pinned sets whose tools it would let out, a pinned set reviewed as safe can become dangerous. The claim that “every set was reviewed against the grants of its day” does not bound the risk.
- **Stage 3 is not buildable as specified.** The agent half needs the station’s admission to name the agent; the design says no station decision names an agent today. The person-command half needs translators to mark a person apart from a bot; the design says they cannot today. Stage 3/4 cannot ship until those prerequisites land. The design should stage them out or fold the prerequisites in with owners.

**What holds:**
- The decision to keep `GivenTools` as its own type and refuse unpinned bytes to a model.
- The content-id-over-exact-bytes rule and the `GivenToolsId` type separation.
- The separation of mission folds (`openAt`, `startToolsAt`) from trajectory folds (`toolsAt`).
- The one-hop hand-down type with no `handDown` field on handed-down powers, and the `handDownLiveAt` pure function.
- The release gate for model drivers and the fail-closed stops for cross-mission targets and id mismatches.
- The choice to make `reach` a required closed set with no absent case.

**If RECAST, what to fold back:**
- Move the name-stability check to the station’s `ToolsChanged` write, or make the airlock’s allow conditional on a final-position validation. State the invariant over the write position: for every trajectory in `openAt` or named by `These`, any tool name present in both its current tools and the new set must have identical bytes.
- Make allow creation idempotent by request id. The station should dedup by the request the allow answers, not just the allow id, or the airlock should check for an existing allow before writing. This prevents duplicate `ToolsChanged` and `HandedDown` entries.
- Make sender-table verification a hard prerequisite in the design, not an open task. The airlock must verify the sender table at startup and fail closed.
- Design call 5’s check: `write_rules_version` must list, for every new or widened grant, the pinned sets whose tools it would let out. Until then, the security model is incomplete.
- Stage the agent and person command halves explicitly blocked on their missing prerequisites, or fold those prerequisites into the plan with owners.
- Consider whether `ToolsChanged` should be a rules-table version instead of a parallel log kind, to reuse the existing ordering and idempotency. If not, document why the second ordering is necessary and how it conserves the same invariants.

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** The event model can hold, but the name invariant and authorization boundary are not yet sound. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are. Here, asynchronous decisions generate entropy that ordered copying alone cannot remove. Dijkstra: "Simplicity is prerequisite for reliability."

**Producer first:** The harms are historical calls acquiring different meanings, unauthorized holders changing tools, and open missions becoming unreadable during deployment. Tool replacement triggers the first; our reuse of provider-visible names produces it. Remove that producer with immutable callable identities. Misconfiguration triggers the second; our decoder treating an entry kind as authenticated authorship produces it. That coupling can be removed with logbook-authenticated provenance. A deployment triggers the third; our writer emitting shapes existing readers cannot understand produces it, so reader-first deployment must be explicit. Catalogue bytes still cross a trust boundary: their integrity and operator authorization checks remain necessary. Delegation and replay checks also remain necessary because the requested powers and durable effects cannot simply be deleted.

**Fatal flaws:**
- Make historical calls acquire a different tool body impossible: derive each provider-visible callable name from an immutable definition identity, using a distinct display label if needed; then the current-set name-reuse refusals become unnecessary. Today the claimed lifetime invariant is checked only against toolsAt: give X₁, drop X, then give X₂ passes because X is absent. The old calls remain.
- Ordered copying does not serialize validation. The airlock can allow A and then B before the station copies A. Both validations can observe the same toolsAt; conflicting definitions then land in perfectly correct allow order. The queue establishes effect order, not the state against which later allows were checked. Immutable callable identities dissolve this particular conflict; any remaining state-dependent admission rule needs one explicit authoritative transition point.
- Entry kind is being promoted into principal identity without an authenticated binding visible to the reader. The document explicitly admits that a wrong sender table or wrong logbook can turn an ordinary request into operator authority. Remove that coupling by consuming logbook-authenticated writer provenance bound to the expected logbook. If the existing architecture must retain sender-table attestation, its verification is a stage-2 prerequisite, not an open neighboring task.
- Stage 2's deployment claim contradicts the bundled format contract. Catalogue pins enter the reviewed table, but rules-table.md says each format has a fixed set of row kinds and new kinds require a new format. Explain an existing compatible representation or specify the format and migration. Likewise, every durable ToolsChanged consumer must understand the new entry before writing begins; the driver fixture gate covers only provider behavior.
- Pin review has no durable meaning under grant expansion until call 5 is settled. The producer is the rules-version publication step that activates previously dormant tools. The proposed expansion report must be part of the concrete reviewed publication artifact, covering applicable mission scopes and redirect behavior. A historical pin alone cannot substantiate the current review claim.

**What holds:**
- Whole replacement sets, canonical bytes, content identities, and one durable effect per allow make replay and attribution tractable.
- Keeping programs fixed and stating that tool removal does not revoke grants correctly separates presentation from authority.
- One-hop delegation and permanent termination after root narrowing avoid recursive delegation and accidental revival.
- Testing dropped-tool history against every actual backend before release is the right compatibility gate.

**If RECAST, what to fold back:**
- Adopt immutable callable identities and define their treatment in structured history, summaries, and provider requests.
- Write one state-transition specification distinguishing request, authorization, committed effect, and trajectory observation; test concurrent allows and starts against it.
- Close the authenticated-principal dependency before enabling OperatorAsks.
- Resolve the stage-2 schema and reader rollout contract, then settle call 5 and strike that bounded stage before building roles.


## Tesla (Grok): dark

Not seated: Grok Build usage balance exhausted (HTTP 402).
