# TEMPER-agency.md: agencies, a scope above missions  ⏳ STRIKE IN PROGRESS

**Overall verdict:** _pending, 1 of 4 families returned_
**Struck:** dt-1796965539 on agency.md + rules-table.md at 1fdfc46 · landed so far: Maxwell, in arrival order

<!-- Each section below was written when that family returned. Arrival order, not a ranking. -->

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
