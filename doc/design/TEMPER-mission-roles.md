# TEMPER — mission-roles.md  ⏳ STRIKE IN PROGRESS

**Overall verdict:** _pending: 2 of 4 families returned (Maxwell RECAST, Carnot RECAST). Noether dark (idle timeout, 300s with no bytes, rc 7). Tesla still running at 20:00 AEDT 8 Dec._
**Struck:** dt-1796719710. Bundle: `mission-roles.md`, plus `rules-table.md` as context. Landed so far: Maxwell, Carnot.

The Carnot and Tesla strikes land in `/tmp/dt-1796719710-carnot-output.json` and
`/tmp/dt-1796719710-tesla.md`. Append each one here when it lands, then
synthesize. Each section below was written when its family returned, in arrival
order, not as a ranking.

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
