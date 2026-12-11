# TEMPER-agency.md: agencies, a scope above missions

## Round 1

**Overall verdict:** RECAST (3 of 3 seated)
**Struck:** dt-1796965539 on agency.md + rules-table.md at 1fdfc46. Seated: Maxwell, Noether, Carnot. Tesla dark (Grok Build balance exhausted, HTTP 402), so the panel shrank to 3-way. Two adversary families seated, which is enough for the verdict.

### Per-family verdicts

| Family | Verdict | One-line |
|---|---|---|
| Maxwell (Claude) | RECAST | The mission's tenant is held in two places; put it in the address |
| Noether (DeepSeek) | RECAST | "By construction" isn't: pools, the first poster's tenant, and `anywhere` break it |
| Carnot (GPT) | RECAST | The table contains credential names, not Hart's material; ownership needs an execution compartment |

### Fatal flaws (deduped, most severe first)

1. **The first poster can assign a Hart channel to Enspyr** (Noether, Carnot). The draft says a wrong shared-channel tenant only gets a guest's message refused. That holds only when the host posts first. If the activity carries the poster's tenant and an Enspyr guest posts first in a Hart shared channel, the mission opens as Enspyr's and Hart's channel runs on the personal account. That is a real leak, and the draft's bound on the harm was wrong. **Fold:** the agency comes from a fact the host controls, such as the tenant the bot is installed in or the team's owner, never from message authorship. Until that is measured, the Teams gate refuses shared-channel activities mechanically. An operating promise doesn't count.
2. **A rules version can move an open mission to another agency** (Maxwell, Carnot). The signer is fixed when the mission opens, but every check looks it up in the current version's agencies. Swap two tenant ids, or move one from `hart` to `enspyr`, and open Hart missions go out on the personal account. **Fold:** each mission's owning agency is recorded once, at admission. A version that maps a signer with open missions to another agency is refused, or ends those missions (Nick's call).
3. **The guarantee doesn't hold by construction while the workers are pooled** (all three). Carnot goes further: give each agency its own execution compartment (credentials, workers, sessions, storage, reply routes), with separate deployments as the simplest baseline. **Fold:** the guarantee is stated as conditional on the pool split, and Hart's go-live is gated on it. **Frame question for Nick:** one table with agencies, or one deployment per agency (see below).
4. **A row's agency lives in two places** (Maxwell, Noether). A row says `inAgency: hart`, while the mission's real agency comes from the log. A misfiled row fails closed, but silently, and crossings to a named mission can only be checked when they are made. **Fold:** put the signer in the address (`teams:<tenant>/19:…`, the form actor ids already use; `slack:<team>/…`). A mission or trajectory row then names its agency by its address, and the table can refuse a bad row when it reads it. Crossings are checked at read time too, and a different tenant is a different mission. That deletes the opening-signer record, the mismatch refusal and the crossing-time check.
5. **Readers accept the previous format** (Noether; checked: `rules-table.md:172`). Once agencies exist, `write_rules_version` would still accept a v3 file, with no agencies and a box-wide `startingModel`. **Fold:** the agency format's reader refuses every earlier format. Its window ends every open mission anyway, so nothing running needs the old one.
6. **`anywhere` ties the whole table to the set of agencies** (Maxwell, Noether). Adding an agency can make existing `anywhere` rows break the intersection rule, which refuses the whole version. **Fold:** a row that names a sign-in may not be `anywhere` when the agencies are keyed by signer. `anywhere` keeps its meaning in the any-signer table.
7. **A sign-in's name is not the account behind it** (Carnot). `hart-claude-team` could be rebound in the credential store to a personal login, and the table would still read as valid. **Named tradeoff:** the table trusts the store's names. Rebinding a name is a security change owned by infra. Mitigation: the store records which account each name is, and writing a different account to a name goes through the same review as a rules version.
8. **A signerless any-signer mission is underspecified** (Carnot). Point 2's owner, recorded at admission, settles this: in the any-signer table the owner is that one agency, and the observed signer is kept only as a record of where the event came from.

### What holds

Every seated family kept these:
- Keying an agency by what the external system signs.
- Containing every sign-in kind, in two typed lists.
- The sealed either/or `Agencies`, so the dangerous mix can't be built.
- No box-wide default.
- Folding into the v4 release.

### The frame question (for Nick)

Carnot's baseline, separate deployments per agency, would make points 2, 3, 6 and 7 go away rather than guarding them. Each agency's box has its own workers, credentials and rules, and nothing it shares with another box can carry matter across. Its cost is a second set of the core services (logbook, airlock, docking station, drivers) and their deploys. Agencies in one table keep one box but need the pool split anyway (point 3). Once the pools are split by agency, most of what one box shares is gone. I don't know what the second box costs infra, and that number decides it.

### Disposition

RECAST. Fold points 1, 2 and 4 to 6 into `agency.md`, record point 7 as a named tradeoff and point 3 as a precondition, and put the frame question to Nick before round 2. If Nick picks one deployment per agency, most of this design dissolves into infra's deployment config, leaving only the address carrying its signer and the reader refusing earlier formats.

## Round 1 strikes, in arrival order

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** The design keeps a mission's tenant in two places, the row's `inAgency` and the log's recorded signer, and then builds a record, a refusal and a runtime crossing check to keep them agreeing; put the tenant in the address and all three disappear.

**Producer first:** The harm: Hart's matter reaches a model or sign-in outside Hart's list. The producers the design names: (1) a row naming a foreign sign-in, removed by read-time containment (good, structural); (2) a row filed under the wrong agency, guarded by "covers only when both agency and address match"; (3) a later event on a mission signed by another tenant, guarded by recording the opening signer and refusing a mismatch; (4) a crossing into another agency's mission, guarded by a check at crossing time on the target's recorded signer. Producers 2, 3 and 4 have one root: `AddressInExternalSystem` for Teams is `teams:19:…@thread.tacv2`, which doesn't carry the tenant, so a mission's agency is a fact that lives apart from its name. That producer is ours (teams_module's translator chooses the address text) and can be removed: write the address as `teams:<tenant>/19:…` (the form actor ids already use, `teams:<tenant>/<oid>`). Then 2 becomes a read-time refusal, 3 cannot occur (a different tenant is a different address and so a different mission), and 4 becomes a read-time check.

**Fatal flaws:**
- **Make "a mission's agency disagrees with its rows" impossible: put the signer in the address; then the opening-signer record, the mismatch refusal, the `inAgency` beside `inMission`, and the crossing-time check all become unnecessary.** (Coupling to remove, not guard; agency.md "The crux", "Where the signed identity rides", "Crossings stay inside their agency".) Today a row `{inAgency: hart, inMission: teams:19:x}` states the tenant twice, once by name and once (implicitly) through the log. A typo'd row fails closed, but silently: a Hart operator who files a grant under `enspyr` sees it do nothing and has no read-time signal. With the tenant in the address, `{inMission: teams:<hart-tenant>/19:x}` names its agency by itself; the table refuses a mission row whose tenant is in no agency or in an agency whose lists it breaks; `{mission: address}` crossing targets are checked at read time, deleting the one runtime check; `TrajectoryAddress` needs no third field.
- **Agency membership is re-decided by each rules version, not fixed at open.** (Missing failure mode; "Where the signed identity rides".) The doc fixes the *signer* at open but looks it up in "this version's agencies" on every call. A new rules version that swaps two tenant ids, or moves a tenant from `hart` to `enspyr`, silently re-homes every open Hart mission, and its next call goes out as Enspyr's starting model on the personal account. Containment checks rows against their agency, but nothing checks that a mission stays in the agency it opened in. Fold: a rules version that moves a signer between agencies (or changes an agency's `signedBy`) ends that signer's open missions, as a format change does; or record the agency at open and refuse a version that maps the signer elsewhere while it has open missions. (Both are needed whether or not the address change above is taken.)
- **"By construction" is claimed but doesn't hold until the pools are split.** (Unstated assumption, "What the table's guarantee assumes".) The doc names the pool split as infra's, which is right, but the first paragraph still promises by-construction containment. Fold: say the guarantee is conditional, and make Hart's go-live gated on the split (or on Hart having its own pools), not just the table.
- **The `anywhere` intersection rule hides a cliff.** (Blast radius.) Adding a second agency can make existing `anywhere` rows unreadable, so the whole rules version is refused, not just the row. Fold: `write_rules_version` should name each `anywhere` row the new agency breaks before writing; or drop `anywhere` for sign-in-naming rows entirely once there are named agencies (it then only means anything in the any-signer table).

**What holds:**
- Keying an agency by what the external system signs, never a channel list.
- Read-time containment of every sign-in kind, in two typed lists.
- The sealed `Agencies` (by signer, or one any-signer), so the fail-open mix can't be built.
- No box-wide default; failing closed for unknown signers and shared-channel guests.
- Folding the format change into the v4 release.

**If RECAST, what to fold back:**
- Adopt signer-in-the-address for Teams (and `slack:<team_id>/…` for Slack): `where` goes back to `anywhere | {inAgency} | {inMission} | {atTrajectoryAddress}`, with mission and trajectory rows' agency read from the address; delete the opening-signer record, the mismatch refusal and the crossing-time check; crossings become read-time.
- Add the re-homing rule: a version that changes which agency a signer is in ends that signer's open missions (or is refused while it has open ones). Nick's call which.
- Mark the guarantee conditional on the pool split; gate Hart's go-live on it.
- Have `write_rules_version` name the `anywhere` rows a new agency breaks.


## NoetherNullPointer's Design Strike

**Verdict:** RECAST

**Summary:** The invariant at stake is *"the rules table is the only path by which a client's matter reaches a model account, and that path is closed when the table is read"* — and the design breaks it in two places it does not own (pooled workers, the trusted tenant) and bends it in a third (`anywhere`'s global validity), so property 3 is not conserved on every path.

**Producer first:**
Three checks are added: read-time containment (a row may name only its agency's sign-ins), the mission-signer mismatch refusal, and the crossing-time `reaches`. Take them in order.

- **Containment check.** Harm: Hart's matter is sent as (or fetched with) a non-Hart credential. Producer: the resolver that treats a sign-in *name* and an agency's *list* as two independent strings, so a mismatch is representable at all — plus the `anywhere` case, which makes "the agency's list" the *intersection of every agency*. This is removable: give every sign-in-bearing row exactly one agency and make the sign-in reference carry it, so a foreign sign-in is unrepresentable and the read-time check becomes a type invariant rather than a string comparison. Do not write a better comparison; delete the representable mismatch.
- **Mission-signer refusal.** Harm: a mission is processed under the wrong agency. Producer: the translator stamping the *activity's* tenant (`channelData.tenant?.id`) onto the event, and the docking station recording the *opening poster's* tenant as the mission's identity. This is ours, not Microsoft's: the design *chooses* which tenant to trust. Key the agency on a host-controlled fact (the bot installation's / team's tenant) and the assumption stops needing a guard.
- **Reading the table.** The table arrives from the logbook/file, not from in-memory construction, so *some* read-time validation legitimately stays. But its scope shrinks to "is this a well-formed document," not "does this row name a credential it may not name."

**Fatal flaws:**
- **"By construction" is not by construction (under-counted blast radius).** Property 3 claims the Hart-only-Team-account wall "holds by construction," while *What the table's guarantee assumes* admits pooled workers are shared today and "anything a worker keeps between assignments crosses the wall whatever the rules say" — and that the split is infra's and the trajectory runner's, *not this design's*. A wall that leaks through a reused suit is not a conserved quantity; it is a promise with a hole in another repo. The guarantee and the scope disagree.
- **The load-bearing tenant assumption is unmeasured and its stated bound on the harm is wrong.** *Where the signed identity rides* says "Assumed, not measured," then argues the fail-closed rule makes the worst case "a refused message, not a leak." That argument only covers a guest arriving on a mission already signed by the host. If the poster's tenant is what rides, a foreign-tenant user posting *first* in a shared channel signs the mission as *their* tenant, the mission is assigned to *their* agency (on a box serving both Hart and Enspyr — the exact deployment this design exists for), and the host's channel material is processed and replied to on the foreign account. That is the leak. The only thing bounding it is the operational promise "Hart uses no shared channel" — an unenforced assertion, not a check.
- **`anywhere` makes the whole table's validity a function of the global agency set (non-local coupling).** *The crux*: "a row with `anywhere` may name only sign-ins on every agency's list." So adding an agency — a routine, explicitly expected operation (Slack, WhatsApp, GitHub are all named as "later") — can retroactively invalidate existing `anywhere` rows, making the whole table unreadable and refusing *every* action. This directly contradicts "rows only add," and it gives a routine addition a whole-box blast radius. The same coupling bites the single-person box: the `anySigner` agency still admits a newly-allowlisted tenant onto the personal account, and the either/or shape prevents *mixing*, not that.
- **The "a row's agency is a field of the row; the check is total" thesis is false for two of its own cases.** `anywhere` has no agency (it is the intersection of all of them), and a crossing's `to` carries no agency and is checked only at crossing time — the design's own principle, "not a second check for a rule the table should hold," is violated by its own crossing rule. The frame is sound for non-`anywhere` `where` and unsound everywhere else.
- **Migration hole at the trust boundary.** The rules table requires readers to accept the previous format, but the previous format has no `inAgency`; a current reader accepting a previous-format table accepts rows whose agency is unknown and cannot run containment. That silently disables the wall for the width of a deploy window.

**What holds:**
- The reframe itself — agency keyed by the signed tenancy, sign-ins scoped to an agency, containment at read time — is the right shape for this wall.
- `at` becoming non-nullable and the no-conversation case disappearing.
- The sealed either/or `Agencies` shape (a mixed table is unbuildable).
- `signedBy` on `TrajectoryAddress`; identity fixed at mission start from the log; refuse-mismatch, never re-home.
- Folding agencies into the held `keeps` release as one format change.
- Fetch/web-request rows' `GrantWithdrawn` keyed off the trajectory's last `Allow` of the same kind.

**If RECAST, what to fold back:**
- Delete the representable mismatch: give every sign-in-bearing row exactly one agency (drop `anywhere` for those rows, or redefine it as "this agency's own sign-in of this name"), so containment is local and adding an agency is genuinely additive.
- Key the agency on the bot installation's / team's tenant — a host-controlled fact — instead of the activity's tenant; if that is not available, *measure* `channelData.tenant?.id` before the design depends on it, and state the guarantee as conditional until then.
- Fold the pooled-worker split into this release (or make it an explicit precondition), and rewrite property 3 as conditional on it.
- For crossings: either name the target's agency in the row, as `where` does, and corroborate at runtime, or state plainly that the wall is enforced at two times, not one.
- Refuse to apply containment-less (previous-format) rows once agencies exist.
- Re-examine the single-person box so a new allowlist tenant cannot fall onto the personal account.

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** The agency boundary is useful, but the proposed table proves containment of credential names, not containment of Hart's material. Execution isolation, authoritative host identity, and policy changes remain outside that proof. Fold those into the design before release. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are.

**Producer first:** The harm is Hart's material reaching a personal model account, another tenant's conversation, or a worker later assigned elsewhere. A new tenant, a guest post, or a rules edit is a trigger. Our producers are the shared runner that retains context, the dispatcher that resolves credential names, admission that assigns ownership from the opening event, and live lookup that reinterprets that ownership through today's agency map. These producers can be restructured; the corresponding fatal flaws below describe how. Parsing and authenticating external events cannot be deleted: untrusted input must cross that boundary, so strict decoding and authentication remain necessary.

**Fatal flaws:**
- Make cross-agency reuse of Hart's material impossible: give each agency an execution compartment that owns its credentials, workers, sessions, storage and output routes, and pass only that compartment's capabilities to execution. Then row-level credential containment checks become unnecessary as the security boundary. The document explicitly says workers are shared today and makes their split a proposal elsewhere. Shipping the table without that split produces a readable, valid policy whose claimed wall already leaks.
- Opening-event identity does not establish host ownership under the document's own uncertainty. Consider a Hart shared channel whose first admitted post is from an Enspyr guest, if the activity reports the poster's tenant. Enspyr is a configured agency, so admission can assign the Hart channel to Enspyr and use the personal account. There is no recorded Hart signer yet to mismatch. The claimed worst case of a refused message therefore does not follow. Remove ownership inference from message authorship: establish the mission's host through an authoritative installation or provisioning binding. Until that exists, exclusion of shared channels must be an enforced deployment constraint, not an operating intention.
- Live policy can reclassify retained data. Missions retain a signer, while every Where.covers resolves that signer through the current agency map. Moving a signer between agency names, or repurposing its existing agency, can give an open Hart trajectory a different starting model, credentials and worker compartment. Make the mission's execution owner immutable; a policy edit may revoke its capabilities, but moving ownership must require an explicit migration of retained state. The design currently specifies neither that migration nor refusal semantics.
- Credential names are not durable security identities. A structurally valid table remains valid if hart-claude-team is rebound in its credential store to a personal login. The same problem affects fetch and reply identities, and two separate stores increase the number of bindings involved. Use compartment-owned credential capabilities tied to verified account identity, with credential replacement treated as an explicit security change. Membership in a list of names alone cannot establish 'only ever a Team account.'
- The signerless anySigner case leaves mission identity underspecified. The station records the opening event's signer and rejects later mismatches, yet an anySigner mission may open without a signer. What happens when a later event has one, or when a previously signed mission receives a signerless event? Wildcard admission also does not define how workers are partitioned when many signers share one agency. Resolve ownership once at admission into a total, immutable execution-owner value; retain the observed signer separately as provenance.

**What holds:**
- Explicit agency scope on mission and trajectory rows prevents an incorrectly filed address from matching another agency, provided trajectory ownership is authoritative.
- Exclusive named-agency and anySigner configurations remove the dangerous catch-all beside protected tenants.
- Checking crossing destinations against recorded ownership is appropriate: an address alone cannot prove its tenant. Refusing unopened destinations is a coherent conservative choice.
- Versioned rules and proposal-order decisions provide a useful replay model. Separate model and non-model credential types also avoid accidental name equivalence.
- Dijkstra: "Simplicity is prerequisite for reliability." Agency-owned execution capabilities would turn that principle into structure rather than another layer of validation.

**If RECAST, what to fold back:**
- Specify one execution compartment per immutable agency identity. Separate deployments are the simplest baseline; justify shared infrastructure component by component before sharing it.
- Define authoritative host binding and the complete admission state machine, including first events, shared channels, absent signers and signer mismatches.
- Separate immutable ownership from live grants. Define revocation, credential rotation and explicit ownership migration without silently reclassifying retained context.
- Make worker and session isolation a prerequisite of the same release. Include cached files, resumed sessions, queued work and reply routes in its ownership contract.
- Keep additive rows and replayable policy versions inside that boundary. Batch releases only after these semantics are settled; fewer deploy windows do not reduce the entropy of an incomplete security model.


## Tesla (Grok): dark

Not seated: Grok Build usage balance exhausted (HTTP 402). A coverage gap, not a vote.
