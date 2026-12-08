# TEMPER — mission-roles.md  ⏳ STRIKE IN PROGRESS

**Overall verdict:** _pending: 1 of 4 families returned (Maxwell). Noether dark (idle timeout, 300s with no bytes, rc 7). Carnot and Tesla were still running at 19:56 AEDT 8 Dec._
**Struck:** dt-1796719710. Bundle: `mission-roles.md`, plus `rules-table.md` as context. Landed so far: Maxwell.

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
