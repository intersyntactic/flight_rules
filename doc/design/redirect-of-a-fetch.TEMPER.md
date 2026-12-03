# TEMPER.md — Where a fetch may be redirected (redirect-of-a-fetch.md)

**Overall verdict:** RECAST after 3 rounds, not converged (3 of 3 seated families each round; Noether dark throughout)
**Struck:** dt-1796301534, families seated: Maxwell + [Carnot, Tesla]. Noether dark (OpenRouter weekly budget exceeded until 2026-12-07). Wu disabled.
**Bundle:** redirect-of-a-fetch.md, plus the branch's `lib/src/rules_table.dart` (table, read-time checks, fetch and web lookups), `grants.dart` and `path_pattern.dart`. Cited-but-not-sent check: 0 cited paths, 0 not sent.

## Per-family verdicts
| Family | Verdict | One line |
|---|---|---|
| Maxwell (Claude) | RECAST | The fallback "row of record's own rule" keeps the coupling; make the fallback a function of every matching row (broadest prefix). |
| Carnot (GPT) | RECAST | Choosing one rule is the producer; compose redirect capabilities instead, and the any-tier search hides a lease dependency. |
| Tesla (Grok) | RECAST | Compile the hop onto the granting row, read only the row of record, and refuse every table where two grants for one read compile to different rules. |

## Fatal flaws (deduped, most severe first)
- **The "never removes a redirect" claim is false** (all three). A plain pattern added above a prefix grant, or nested prefix grants, still let order decide between `FollowsNoRedirect` and `RedirectsStayUnder`, or between two prefixes. Open question 3 is this bug, not something outside it. DISPOSITION: Nick's call between three remedies (below).
- **The any-tier search creates a hidden lease dependency** (Carnot, Tesla). The redirect could come from a leased bot's row while the row of record says no lease was relied on. When the lease drops, the hop disappears with no rules change, and the trace shows no lease. DISPOSITION: fold back. The redirect comes only from rows in the row of record's tier (open question 1 resolved).
- **`redirectRow` is one name while several same-site extenders may match** (Tesla). Withdrawal would key on the wrong row. DISPOSITION: fold back. Record the set of extenders, and treat it as withdrawn when the set is empty (task 65).
- **The extended-over-prefix refusal is a special case aimed at a configuration nobody writes, and it couples unrelated rows at load** (Carnot, Tesla). DISPOSITION: superseded by whichever remedy is chosen.
- **Unstated assumption: a path leads to one site whoever asks** (Maxwell). True for Graph `/drives/{id}`, and not stated as a limit of `MayFollowRedirect`. DISPOSITION: named tradeoff. Say it in the row's doc. Owner: flight_rules.
- Rejected: Tesla's sub-claim that a pattern with the same segment count as a prefix can match a path the prefix covers. `PathPrefix.covers` requires strictly more segments (is_web_address_vocabulary 0.1.4, `web_address.dart:156`).

## The remaining choice: what decides between matching rows that carry different redirect rules
- **(A) Refuse every disagreement at load** (Tesla). Two grants that can both admit one read and compile to different rules make the table unloadable. Lookup reads only the row of record. Cost: nested prefix grants and plain-over-prefix become unwritable, which may break existing tables.
- **(B) Order the rules by breadth inside the row of record's tier** (Maxwell). Among matching rows, an extended row beats none, and the broadest `RedirectsStayUnder` beats narrower ones. Extended-versus-prefix stays refused, since those two can't be ranked. Existing tables still load, and adding a row only widens. Cost: the logbook's redirect source can differ from the row of record.
- **(C) Compose capabilities** (Carnot). The redirect is a set of permissions, and the driver allows a hop any of them allows. Needs a composite rule in is_web_request_vocabulary and a release in Nick's window. Cost: the largest change.

## What holds
- The split between the row of record (0.18.0's walk) and the redirect, with the round-1 preference latch deleted (all three).
- Refusing two overlapping grants extended to different sites, and a hop back to the grant's own origin (all three).
- Any-address rows only after every `MayFetch` and only under no sign-in.

## Disposition
RECAST. Waiting on Nick to choose (A), (B) or (C), then fold into redirect-of-a-fetch.md and re-strike (round 2 of at most 3).

---

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** Separating "which row allowed it" from "where may it be redirected" is the right cut. But step 2's fallback hands the redirect straight back to the row that won, so the redirect still depends on which row wins. The note's own monotonicity table is false on its first line.

**Producer first:** The bad outcome is a download's redirect changing, or vanishing, when a row is added or reordered. What produces it is any part of the redirect that comes from the row of record, because the row of record is chosen by table order and by sign-in tier. Step 2 removes that dependence for extended grants and keeps it for the fallback: "otherwise, the row of record's own rule". That producer can be deleted. Make the fallback a function of the set of matching rows too: the broadest `RedirectsStayUnder` among all matching prefix grants in the tiers that could serve the request (nested, since every one covers the same path on the same origin, so the broadest is unique), else `FollowsNoRedirect`. Then the redirect is a pure function of which rows match, never of order, and growing that set only widens the answer. The new extended-over-prefix refusal stays. It is what stops an extended `RedirectsTo` from displacing a `RedirectsStayUnder`. There, two different kinds of redirect can't be ranked by breadth, so the clash must not be writable.

**Fatal flaws:**
- Make "adding a row takes a redirect away" impossible: compute step 2's fallback from all matching rows, not from the row of record. (Class: a coupling that should be removed.) Counterexample to the table's first row, "Add a plain pattern row: never contributes": prefix grant P (`/v1.0/sites/x/`, `RedirectsStayUnder`) is the row of record for a fetch. Add a plain pattern row Q above P, same sign-in, matching the same path. Q now wins, and the redirect falls back to Q's `FollowsNoRedirect`. The redirect was taken away by an addition, and that is exactly round 3's class. With the broadest-prefix fallback, Q contributes nothing (a pattern grant has no redirect of its own) and P's `RedirectsStayUnder` survives.
- Open question 3 isn't separate from this design. Nested prefix grants are the same producer: two matching prefix grants, the first wins, so the narrower redirect can win by order. Broadest-prefix resolves it too, so fold it in rather than defer it. (Class: wrong option frame. The note treats a pre-existing instance of its own bug as out of scope.)
- Unstated assumption: the refusal ignores `GoesAs` and `where` because "a drive's path leads to one site whoever asks". That's true of Graph `/drives/{id}`, but `MayFollowRedirect` is generic, and the note never limits it to Graph. For a site whose redirect target depends on the caller, the over-strict refusal would make a correct file unwritable. Accept it as a named tradeoff, or say in the row's doc that it presumes the redirect target is a function of the address.

**What holds:**
- The split itself: the row of record stays 0.18.0's first-match, named-before-lease rule, so lease accounting and the logbook are untouched.
- Refusing two overlapping grants extended to different sites makes a unique site representable without a many-site rule in the vocabulary.
- Refusing an extended grant overlapping a prefix grant is the one refusal the broadest-prefix fallback still needs, since `RedirectsTo` and `RedirectsStayUnder` aren't ordered by breadth.
- Folding task 65 (`redirectRow`) in follows naturally once the redirect is its own fact.

**If RECAST, what to fold back:**
- Step 2: "Otherwise, the broadest `RedirectsStayUnder` among the prefix grants that match the fetch (any reachable tier, `where` covering `at`), else `FollowsNoRedirect`." Delete "the row of record's own rule".
- Answer with `redirectRow`: the follow-redirect row, or the prefix row whose rule was used, so the record names where the redirect came from.
- Resolve open question 3 as closed by the same rule. Apply the same broadest-prefix rule to `webRequestsGrantFor`, where nested `ToAddressesUnder` grants have the same order dependence.
- Fix the monotonicity table's first row, and add the counterexample above as a test.

## Tesla, the Arc-Prophet's Design Strike

Tesla: "If you want the secrets of the universe, think in energy, frequency and vibration."

**Verdict:** RECAST

**Summary:** The hop is still chosen, so a lease expiring at 3am snaps a working SharePoint download back to silence while the log swears the decision relied on no lease — the same glass, a new oscillator — and the new refusal is tuned to a prefix overlap the note itself says nobody authors.

**Producer first:** The harm is a fetch that followed a redirect and then does not, or follows a different one: the download breaks, or a hop that stayed under a prefix is replaced. The trigger is a row added or reordered, and, under step 2, a lease taken or released. The producer is ours: step 2 still chooses a redirect when more than one grant covers the read, and lets a lower `GoesAs` tier supply the hop after the row of record was picked so the decision would not rely on a lease. That chooser can be deleted. Compile the hop onto the granting row at load (the follow-redirect that extends that row, already at most one), and at request time read only the row of record, the way `callSettingsGrantFor` re-reads the named row and refuses a second search. Rules JSON is untrusted structure, so the loader still refuses a table in which two grants that can both admit one read compile to different redirect rules — that bad state stays unrepresentable. With the chooser gone, step 2 and the special-case "extended pattern overlaps any `FromAddressesUnder`" refusal become unnecessary. Make "adding a row changes the hop" impossible: disagreement cannot be loaded, so lookup has nothing to choose; then that overlap check and the any-tier search are unnecessary.

**Fatal flaws:**
- Make "the hop changes under a lease the row of record does not use" impossible, as above. Step 2 of `redirect-of-a-fetch.md` searches every tier in the request's tier set and lets any extended pattern replace the row of record's rule. Tier order exists so a named sign-in wins over a pool lease and the record can say it relied on no lease (the same reason `fetchGrantFor` walks `_goesAsFor` and stops). The second search undoes that for the dangerous part only — leaving the origin. Round 3's case (named plain grant ahead of a leased bot's extended grant) becomes a hop that is present while the lease is held and gone when the lease drops, with `redirectRow` pointing at a pool row and the row of record still the named grant. No rules edit. The download stops. The trace shows no lease. Three review rounds moved the boundary between rows; this couples the string to the lease map, which vibrates all night without a commit.
- The proof that the class is closed does not hold. "Why this closes the class" says adding or reordering never removes or changes a redirect. A plain pattern grant overlapping a prefix is loadable: the new refusal fires only when the pattern is extended. First match then decides `FollowsNoRedirect` or `RedirectsStayUnder`, so adding or reordering a plain pattern over a prefix takes a same-origin redirect away. That is the stated harm, in ordinary clothes. Open question 3 names the same chord for nested prefixes (`RedirectsStayUnder` of the first match) and sets it outside the note, while the proof's last sentence speaks as if the class were closed. The table even says a non-overlapping prefix "behaves exactly as in 0.18.0," and 0.18.0 is the order-dependence this note is leaving. The conclusion is a harmonic the table does not play.
- `redirectRow` is one name, and the loader still allows two overlapping extended grants that name the same site ("leaves the same site"). Step 2 says "if there is one." When there are two, table order picks the name. Task 65 (removing that row reads as a withdrawal) then opens the wrong circuit: the log names row A, someone removes A, row B still supplies the site, the hop continues, and the incident looks contained. The site is unique. The withdrawal handle is not. Reorder changes the story of the decision with the bytes unchanged.
- The new predicate does not mean "some read is admitted by both," so the guarantee it is supposed to buy ("an extended redirect can only ever displace `FollowsNoRedirect`") is already false on the page. `PathPattern.overlapsPrefix` demands the pattern have more segments than the prefix. A pattern with the same segment count can still match a path `prefix.covers` admits (the prefix's own path, whenever the prefix admits it). Queries are ignored; `where` and `GoesAs` are ignored even when those two rows can never meet on one trajectory, so the refusal also rejects tables that cannot displace anything. Open question 4 is the tell: nobody writes a Graph prefix grant, because a prefix cannot bound Graph reads. The check is tuned to a configuration the motivation says is empty, and the live Graph wire — plain pattern versus extended pattern across tiers — is allowed on purpose.

**What holds:**
- The diagnosis holds under load. The redirect inherited a winner that was chosen for lease accounting and table order. Three rounds each wrote a better contest and the next boundary sang. Splitting "which row allowed the read" from "which hop may be followed" is the cut. The row of record staying on the 0.18.0 walk, with the within-tier "prefer the extended row" preference deleted, is the right restoration: that preference was a second job stuffed into the first.
- Refusing two overlapping extended grants that name different sites (already on the branch, `FromPathsMatching.overlaps` against `rule.to`) is the real impossibility. One path, one site. Order then has no site left to invent.
- A follow-redirect to the grant's own origin stays refused. That hop would arrive unsigned and walk past the patterns. That producer is the rule itself; the refusal at load is the trust boundary and stays.
- `callSettingsGrantFor` already states the law this design should have obeyed: rows overlap, so a second search can name another row, so the decision re-reads the row it recorded. The fetch path is the place that law gets broken again.
- Any-address rows only after every `MayFetch`, and only under no sign-in, still keep an anonymous catch-all from wearing a named site's hop.

**If RECAST, what to fold back:**
- In DESIGN.md §2, delete the any-tier extended search. The redirect is the row of record's own compiled rule: `RedirectsStayUnder` for its prefix, `FollowsNoRedirect` for its pattern or any-address grant, replaced only by the single `MayFollowRedirect` that extends that same row and whose `where` covers `at`. `redirectRow` is that extender, or absent. Open question 1 resolves to the row of record's tier. "The site is a fact about the drive" is why two sites cannot be loaded, not why a lower tier may spend a hop the winning identity did not grant.
- In §3, replace the extended-versus-prefix special case with one boundary condition, defined by the matchers lookup already uses (`prefix.covers`, `PathPattern.matches` / `overlaps`), not a parallel segment-count test: the loader does not build a table in which two grants that can both admit one read (path, query, co-present `GoesAs`, overlapping `where`) compile to different effective redirect rules. A plain pattern over a prefix, two prefixes, and a named plain grant over a leased extended grant are the same refusal. Adding the row that would have changed the hop fails at load. Open question 3 comes back inside the note; the sentence "adding or reordering never removes or changes a redirect" stays only after that condition is the one that enforces it.
- Same site from two extenders may remain. Record every extender that supplies it, and define withdrawal as that set becoming empty. One `redirectRow` while same-site overlap is legal leaves task 65's lever connected to the wrong wire.
- Open question 2: leave it. A follow-redirect whose `where` can never meet the row it extends is inert. It does not move the hop. A refusal there is another check on a producer that does not produce this harm.
- Open question 4, inverted: do not aim the refusal at "Graph prefixes," which the note says are unwritten. Aim it at every pair the matcher can actually fire for one read. State in the proof, in one row each, plain-versus-prefix, prefix-versus-prefix, and lease-tier-versus-named-tier, and show the loader rejects them. `webRequestsGrantFor` still takes its redirect from whichever row wins inside a tier; say so, and do not carry step 2's any-tier search across when that path is next, or reply-endpoint `RedirectsStayUnder` grows the same lease oscillator.

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** Separating fetch authorization from redirect authorization is the right move, but the proposed answer still hides lease dependencies and preserves order-dependent fallback behavior. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are. Here, global table refusals pay for entropy introduced by a single-answer redirect interface.

**Producer first:** Bad outcome: an otherwise authorized download loses an allowed redirect, follows a different redirect, or becomes unavailable because an unrelated rule makes the entire table invalid. Trigger: adding or reordering rules. Producer: selecting one RedirectRule and replacing its existing permission with another; the proposed overlap refusals compensate for that replacement. This producer can be removed by evaluating redirect permission as an independent capability, preserving every applicable permission. Structural checks for valid references and parsing must remain because untrusted configuration still crosses a trust boundary. A second producer is using another tier's grant while recording dependencies through only the row of record; that must be restructured into explicit authorization evidence.

**Fatal flaws:**
- make loss of an existing redirect permission impossible: authorize each redirect against the applicable redirect capabilities, preserving prefix permissions alongside explicit destination permissions; then the extended-pattern-over-prefix refusal and different-destination overlap refusal become unnecessary. The alternatives section dismisses union because the current vocabulary needs changing, but that interface is precisely the machinery producing the conflict. Adding an explicit destination capability widens permission visibly; choosing one winner conceals which permission was discarded.
- Any-tier lookup creates a lease dependency that the row of record deliberately does not carry. Example: a named sign-in's plain grant wins, while an extended grant through pool P supplies the redirect. Releasing P's lease removes the justification for that redirect. A redirectRow name does not itself specify how the decision records and revalidates that lease. The design must carry evidence for both the source grant and the redirect capability, including the extended fetch row and its applicable GoesAs/lease.
- The claimed monotonicity theorem is false for the proposed design as written. With no extended grant, adding an earlier narrow prefix row can replace a broad RedirectsStayUnder permission and remove previously allowed redirects; reordering nested prefixes does likewise. Calling this unchanged behavior does not establish the document's unconditional claim that additions and reordering never remove redirects. Either solve it through capability composition or explicitly restrict the guarantee to extended pattern redirects.
- The new refusal couples unrelated authorization domains at table load. An extension for one trajectory and identity can invalidate a prefix grant used only by another, potentially preventing the whole rules version from loading. 'Nobody writes a Graph prefix grant today' does not bound that blast radius: the restriction covers every origin. This needs an explicit compatibility and failure-policy decision, not just a conservative overlap predicate.

**What holds:**
- Restoring the original row-of-record selection removes redirect preferences from lease-accounting choices.
- The proposed search correctly requires both the extended fetch row and its follow-redirect row to cover the current trajectory.
- Ignoring queries is conservative for overlap with a prefix that admits every query, provided the segment and prefix-boundary semantics match the address vocabulary.
- Rejecting an extension whose trajectory scope never intersects its base grant is optional configuration hygiene; it does not repair an authorization failure.

**If RECAST, what to fold back:**
- Specify redirect authorization as a target-permission decision with explicit supporting evidence. Dijkstra: "Simplicity is prerequisite for reliability."
- Keep source-fetch evidence and redirect evidence separately, and define how every lease dependency is recorded, withdrawn, and revalidated before use.
- If a single destination is a deliberate product requirement, retain the ambiguity refusal with that stated justification; narrow the monotonicity claim and explicitly accept the global compatibility cost.
- Resolve the prefix boundary semantics and demonstrate the guarantees with nested prefixes, cross-tier lease withdrawal, disjoint trajectory scopes, and removal of one of several equivalent supporting rows.


---

# Round 2 (dt-1796302946): RECAST from all three seated (Maxwell, Carnot, Tesla; Noether dark)

The core held: compile each row, refuse disagreement, read the row of record. Folded into revision 3: any-address rows join the check (Maxwell, Carnot); removal and withdrawal semantics, with redirectRow as evidence and the guarantees scoped to versions that load (Carnot, Tesla); ToAddressesUnder web-request pairs join 0.19.0 (Tesla); sign-in-versus-lease strictness named as a tradeoff (Maxwell, Tesla). Rejected: keeping the follow-redirect row's own where (Tesla). A narrower fetch row with its own extender gives the same effect with no check over each trajectory.

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** Revision 2 deletes the chooser by making disagreement impossible to load, and for MayFetch rows the argument closes. But it leaves any-address rows outside the check on the grounds that they "never meet" a MayFetch row. With web_request 0.3.0's `RedirectsToAnyPublicSite` coming to those rows, that exemption reopens the class.

**Producer first:** The bad outcome is a read's redirect narrowing or vanishing when a row is added. Within MayFetch rows, its producer (a lookup choosing between disagreeing rows) is removed: rows that disagree can't be loaded, and the lookup reads only the row of record. A second producer remains, and it is ours. For a read under no sign-in, adding a `MayFetch` row with `GoesAsNobody` *replaces* the any-address row as the answer. Today that's harmless, because any-address follows no redirect, so every replacement only widens. Once any-address answers `RedirectsToAnyPublicSite` (task 64, web_request 0.3.0, already published), a `GoesAsNobody` prefix row on some site narrows that read's redirect from "any public site" to "stay under this prefix". It can be made unable to do that. Either the any-address rule takes part in section 2's agreement check, or a nobody-grant row is defined to answer the *join* with any-address. The first is the only one that fits (A).

**Fatal flaws:**
- Make "adding a nobody grant narrows an any-address read's redirect" impossible: include any-address rows in section 2, compiled to their effective rule. An any-address row meets every `GoesAsNobody` MayFetch row whose `where` can meet it, on every read. So under (A), a table with an any-address row and a nobody grant whose rule differs from it is refused. (Class: unstated assumption. "Never meets on the same read" is true of which row ANSWERS, not of which reads BOTH ALLOW.) Practical cost: on a one-person box with an any-address row, nobody grants become pointless, and refusing them is honest. Sign-in grants are untouched, since any-address can't carry a sign-in.
- Section 2, condition 2, treats `GoesAsSignIn(s)` as meeting every lease "because nothing in the lookup's inputs stops a caller passing a sign-in as both named and leased". That's a guard for an input inconsistency the type allows. The producer is `leasedNow` and `pooled` being separate parameters that can disagree. Making the lookup take one value in which a leased bot is necessarily pooled would remove the reason for the strict rule. (Class: guard instead of decouple.) Not fatal for 0.19.0: the lookup's parameters are the airlock's API, so call it a named tradeoff with a follow-up, not a blocker.

**What holds:**
- The compile-then-agree structure. Each row has one effective rule, a table where two can disagree on one read doesn't load, and the lookup rereads the row of record, as `callSettingsGrantFor` does. Ordering, leases and preferences can no longer reach the redirect for MayFetch reads.
- Removing the follow-redirect row's `where` is what makes "one rule per row" true, and it costs nothing shipped.
- `redirectRow` as a single name is enough, by the argument given: another overlapping row that would still supply the site would disagree with the now-plain row of record, so the table couldn't be loaded.
- The live table on syd has one web-request row and no fetch rows, so (A) changes nothing live.

**If RECAST, what to fold back:**
- Section 1: compile any-address rows too (today `FollowsNoRedirect`, and `RedirectsToAnyPublicSite` once web_request 0.3.0 lands). Section 2: an any-address row meets every `GoesAsNobody` MayFetch row whose `where` meets it. Refuse when their rules differ.
- Section 2, condition 2: keep the strict sign-in-versus-lease rule, named as a tradeoff, with a follow-up to make `leasedNow` and `pooled` one value that can't disagree.
- "Why the class is closed": add any-address to the cases.

## Tesla, the Arc-Prophet's Design Strike

**Verdict:** RECAST

**Summary:** The order-picker is gone, and the glass has moved into the logbook's one name: delete that follow-redirect row at 3am and the new table will not sound, so the previous version keeps the hop while the incident looks withdrawn.

**Producer first:** The harm the new load refusal guards is a download whose redirect changes or vanishes when a row is added or reordered, or when a lease is taken or released. The producer is a lookup that has to choose between two `MayFetch` rows that both allow that read and compile to different redirect rules. Table order, tier order, and a second search are how it chooses. Section 2 makes that producer unable to produce the harm: a disagreeing pair is not a table the loader will build. The refusal stays, because rules JSON is untrusted bytes at a trust boundary, and the loader is what keeps that state unrepresentable. The refusal plus section 3's single `redirectRow` introduces a second producer, and it is ours: removing one of two same-site extenders on overlapping grants makes those rows disagree, the write does not become the live table, and the hop that is actually running is the previous version's. That producer can be removed by recording every row that compiles to the rule for that read, and by defining withdrawal as a write that loads and leaves that set empty. The disagreement refusal is still required for the untrusted bytes.

**Fatal flaws:**
- Make "the hop survives the row the log told you to cut" impossible, as above. Section 3 says one `redirectRow` is enough, and that if removing it would leave another overlapping row at `RedirectsTo(site)`, section 2 refuses the table, "so the recorded follow-redirect row is gone really does mean the redirect was withdrawn." Two grants extended to the same site are legal. They agree, so they load (section 2, "Two rows that agree still load"). Strip one extender and they disagree. `RulesTable.of` then yields nothing and `fromJson` throws (`rules_table.dart`, `_indexRows` / `fromJson`). The doc then tells three different stories about that silence. The upgrade paragraph: the file stops loading and every action turns off. Section 3: the redirect was withdrawn. "Why the class is closed," remove-a-row: either another agreeing grant still allows the read, or the fetch is refused and other rows of the new version stand. A publisher that keeps the last table that built matches none of the three. The on-call deletes the one name in the log, the write does not take, the SharePoint hop keeps ringing. The same chord runs backward: two plain overlapping grants agree at `FollowsNoRedirect`; adding the extender the design tells you to add trips section 2, the write does not load, and the download grows no hop. The unit that can be edited is the overlap closure. The doc edits one row.
- Section 1 takes the follow-redirect row's `where` away so each `MayFetch` row has one rule on every read it allows. The trajectory is a coordinate of the read, the same way the path is. One grant, one extender, a `where` covering only some of that grant's trajectories, already has one rule at each `at`. There is no second row and nothing to pick. The load check already quantifies over wheres (section 2, condition 3). Stripping `where` widens `RedirectsTo(site)` onto every trajectory the fetch grant covers. Today's `_redirectExtending` (`rules_table.dart`) still requires `rule.where.covers(at)`. A hop written for one thread becomes a standing wave across a wide `MayFetch`. Open question 3 asks whether a narrower SharePoint hop is needed. The closure proof holds with that `where` still on the extender.
- Open question 2 holds `ToAddressesUnder` until after the format moves to v3. `webRequestsGrantFor` still returns the first matching row's own `RedirectsStayUnder` (`rules_table.dart`), so nested prefix grants still let order choose the prefix. enspyr-syd's live table has a single web-request row today (`replies-to-teams`), which is why a pairwise refusal is cheap in this same window. v3 is the moment that window closes and the second prefix gets written down. `ToOwnReplyEndpoint` really cannot be compiled when the table is read: the prefix is the inbound event's, and for `RepliesWithPinnedBodyFields` the grant allows no raw request (`grants.dart`). `ToAddressesUnder` has the fetch-prefix shape and can take section 2's test in this revision. Leave it out and the format you are cutting now freezes the sibling oscillator.

**What holds:**
- The cut holds under load. The redirect is the row of record's compiled rule, and `fetchGrantFor` reads that row the way `callSettingsGrantFor` re-reads the row it recorded. Lease and table order can change which agreeing row is named. They have no second rule left to play. The within-tier "prefer the extended row" latch stays deleted.
- Section 2's four conditions are the refusal round 1 left open: plain pattern against prefix, and prefix against prefix, on the matchers the lookup already uses (pattern longer than the prefix, which is what `PathPrefix.covers` requires). Same-site agreement still loads. A hop to the grant's own origin stays refused in `_indexRows`. One extender per fetch row stays.
- Any-address rows stay outside the check. They answer only under no sign-in, after every `MayFetch`, with `FollowsNoRedirect`.
- `GoesAsNobody` meets only itself. Two `GoesAsBotLeasedFrom` rows meet, which is right while one bot can sit in two pools and the table is read before membership exists.
- Open question 1's sign-in-versus-lease meeting is the right strictness for the lookup as it stands. The web-request grant text says that when both match, the named sign-in is returned, so both are one request, and the named tier wins. A named `RedirectsTo` and a lease `FollowsNoRedirect` on one read would retune the hop when the lease is what remains. Keep the refusal. Loosen it only in a revision that also stops the tier walk from emitting both.
- The live enspyr-syd table (rules-version 1, one web-request row, no fetch rows) still loads. This upgrade does not darken that site. Remedy (A) is the right ore. Composing capabilities can stay rejected.

**If RECAST, what to fold back:**
- In DESIGN.md §3 and "Why the class is closed," replace the single-name withdrawal sentence. The decision records every follow-redirect row that extends a grant allowing this read and compiling to this rule. A write loads only when it is whole. Removing one extender of a same-site overlap does not load, and the previous version's hop remains. Withdrawal is a write that loads and leaves that read with no `RedirectsTo`. Adding an extender onto one of several overlapping plain grants is the same refusal in the other direction: every overlapping grant that should hop is extended in that same write, or the write does not load. State that publish keeps the last version that built, so a refusal leaves every current action on that version.
- In §1, keep the follow-redirect row's `where`. The effective rule is `RedirectsTo(site)` only on trajectories that `where` covers, and `FollowsNoRedirect` on the rest of the fetch grant. Section 2's "different rule" is: there exists a trajectory both rows cover where those rules differ. Answer open question 3 in the doc: a hop narrower than its fetch grant is one grant's own rule, and the closure proof holds with it left in place.
- Answer open question 1 in the doc with the lookup's own sentence: named and lease meet because both can match one call and the named tier wins. Keep the refusal, and name the cost — a sign-in grant and a pool grant carry the same hop on any read they can share.
- Answer open question 2 by putting `ToAddressesUnder` pairs under the same four conditions in this revision, before v3. Leave `ToOwnReplyEndpoint` uncompiled, and say in "Web requests" that first match still chooses among those event-scoped prefixes, so that path sits outside the closed class.
- Retune the four lines of the closure proof so each line is a loader outcome: agreeing `MayFetch` add (rule unchanged), disagreeing add (write does not load, previous version remains), reorder (recorded row only), lease toggle (recorded tier only), remove one of two same-site extenders (write does not load, previous hop remains), remove the last extender in the closure (hop withdrawn).

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** Option A closes disagreement among simultaneously applicable MayFetch rows. It does not close transitions through the anonymous fallback, and its withdrawal proof assumes the recorded base grant survives. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are.

**Producer first:** Bad outcome: a permitted download loses its redirect while fetching remains authorized, or an unrelated action stops because a conflicting edit invalidates the entire table. Triggers: removing a grant or adding a conflicting row. Producers: the anonymous any-address fallback replaces the vanished grant's redirect with FollowsNoRedirect; whole-table rejection turns a local disagreement into global unavailability. The fallback coupling can be removed from an existing authorization by binding continuation to its recorded grant and treating disappearance as withdrawal. Untrusted configuration still requires structural validation. Global rejection is an explicitly accepted cost of A, so the proof must state that boundary rather than imply uninterrupted service.

**Fatal flaws:**
- Make a fallback unable to silently replace an existing fetch's redirect: bind continuation to the recorded granting row and withdraw that authorization when the row disappears; then a second lookup selecting an anonymous fallback is unnecessary. Counterexample: anonymous prefix grant P and an Anywhere any-address grant U load together. A read uses P and RedirectsStayUnder(P). Remove P: U still authorizes the same read, now with FollowsNoRedirect. Section 2 exempts U because it never wins simultaneously with P, but precedence across versions is exactly the coupling. Section 'Why the class is closed' incorrectly says the fetch must now be refused.
- The single-redirectRow withdrawal argument silently assumes its base row remains applicable. Let A and B overlap, each extended to the same site by EA and EB. Remove A and EA together: B and EB form a valid table and still authorize the redirect. EA's disappearance proves withdrawal of that recorded support, not withdrawal of the destination permission. The design must specify whether an existing decision stays bound to A or can be authorized again through B; those policies produce different outcomes.
- The closure proof moves between accepted tables and attempted edits. 'Refused when written' is stronger than the specified RulesTable.of/fromJson boundary, while the compatibility section explicitly allows upgrade failure to turn every action off. The chosen global failure cost is legitimate, but it cannot also count as preserving downloads. State which transition the theorem covers and where validation occurs before activation.

**If RECAST, what to fold back:**
- Define lookup for a new fetch separately from revalidation of an existing fetch, including whether fallback or equivalent-row substitution is allowed.
- Add the prefix-plus-any-address removal example and specify its intended result. Narrow the theorem if fresh authorization through the fallback remains permitted.
- Define redirectRow as evidence for the recorded grant, and distinguish withdrawal of that evidence from disappearance of every equivalent permission.
- Limit invariance claims to successfully constructed versions and name the activation boundary; retain the explicitly accepted global rejection cost.
- Keep A's compile-and-read structure. Dijkstra: "Simplicity is prerequisite for reliability." Do not reintroduce a second search to repair these lifecycle gaps; that merely exports entropy.


---

# Round 3 (dt-1796303515): RECAST from all three seated (Noether dark). Round budget spent, not converged.

The core (compile, refuse disagreement, read the row of record) held again for MayFetch rows and ToAddressesUnder rows. Still open:
- Removing the follow-redirect row's where loses the narrow hop. The suggested substitute, a narrower fetch row, is itself refused (Carnot, Tesla). Restore the where, and compare rules on the trajectories where both rows meet.
- ToOwnReplyEndpoint shares webRequestsGrantFor's first-match walk with ToAddressesUnder and any-address, so order still moves a web hop (Carnot, Tesla).
- Section 4 overclaims: an intended extender edit changes a rule, and cold start has no previous version (Carnot, Tesla).
- The refusal must apply only to v3 tables, or an older writer can write what a newer reader refuses (Maxwell).
- Moving any-address rows to RedirectsToAnyPublicSite later would make every coexisting nobody grant disagree (Tesla).

## MaxwellMergeSlam's Design Strike

**Verdict:** RECAST

**Summary:** Revision 3's structure holds. Its one remaining premise is that a table that disagrees is "refused when written". That holds only while the writer runs the same is_flight_rules as the readers, and the project's own upgrade order (readers first, writers after) guarantees a window where it doesn't.

**Producer first:** The bad outcome is every action turning off because the live rules version can't be read. The producer is a new reader-side refusal applied to tables in formats an older writer can still produce. `write_rules_version.dart` (docking_station `service/bin`, line 74) checks a table with ITS OWN `RulesTable.fromJson` before writing, so it refuses only what its version refuses. During the reader-first window, a writer on 0.18 accepts a v1 table with nested prefix grants (legal in 0.18) and writes it. The 0.19 readers then refuse it, `UnreadableRules`, and everything is off. That can be made impossible without a new check: make "holds no disagreement" a property of format v3, not of every format. A v1 or v2 table keeps 0.18's first-match meaning, which the lookup already gives, since it reads the row of record. A v3 table can only be written by a writer that knows v3, and that writer applies the refusal. Then no reader refuses something its writer accepted.

**Fatal flaws:**
- Make "a reader refuses a table its writer accepted" impossible: apply section 2 only to tables written in format v3. (Class: under-counted blast radius. The note checked the live table, but not the next table an older writer may write.) v1 and v2 tables load as in 0.18, first match deciding among disagreeing rows, and section 4's guarantees are stated for v3 tables. The lookup needs no change: reading the row of record gives 0.18's behaviour on an old table and the closed behaviour on a v3 one. `oldestFormatHolding` must then answer v3 for any table that would have a disagreement-free guarantee to keep. Simplest: the writer writes v3 once readers know it, which is the existing format rule.

**What holds:**
- The table of effective rules, the four meeting conditions, any-address rows joining as nobody callers, and `ToAddressesUnder` pairs coming in at the same cut.
- `redirectRow` as evidence, with withdrawal decided by looking the request up again in the newer version. That's the airlock's existing mechanism, and it answers Carnot's A-and-B case correctly.
- Section 4's change table is now stated over versions that load, and every row of it follows from section 2 for those versions.
- `ToOwnReplyEndpoint` is named honestly as outside the closed class.

**If RECAST, what to fold back:**
- Section 2, first line: "In a table written in format v3, ..." Add a sentence saying v1 and v2 tables keep 0.18's first match, and that writers move to v3 only after readers know it (the existing format rule), so a refusal is always at the writer.
- Section 4: "Within v3 versions that load".

## Tesla, the Arc-Prophet's Design Strike

**Verdict:** RECAST

**Summary:** The compiled-row chord is in tune, and the glass has slid one wire over: the narrow hop this revision tells you to write is a table the loader will not sound, while the reply grant left outside the lattice still shares a first-match walk with the prefix grant and will retune a live hop at 3am with no disagreement to catch it.

**Producer first:** The harm is a fetch or a web read that followed one redirect and then follows another, or follows none, while the read itself is still allowed. The trigger is a row added, reordered, or removed, a lease taken or released, or a process that loads the file cold. The producer is a lookup that must choose among rows that both allow that read and do not carry the same rule: `fetchGrantFor`'s tier-and-order walk, and `webRequestsGrantFor`'s single first-match walk.

For two compiled `MayFetch` rows, and for two compiled `ToAddressesUnder` rows, section 2 makes that producer unable to produce the harm. A disagreeing pair is not a table `RulesTable.of` will build. That refusal stays. The file is untrusted bytes at a trust boundary, and nothing in the row types stops those bytes from containing two grants. The refusal is what keeps that state unrepresentable.

Two producers are still ours, and both sit in this revision.

The first is section 1's deletion of the follow-redirect row's `where`. The page's substitute is a second, narrower fetch row with its own extender. Section 2 condition 3 then refuses that pair: an `InThread` meets the `InMission` it belongs to, and `Anywhere` meets everything, so the narrow `RedirectsTo` and the wide `FollowsNoRedirect` are a disagreement. The `where` lattice has no complement, so the wide row cannot be cut to let the narrow one stand. The publish does not take, the previous hop keeps ringing, and the operator hears silence. Restore the extender's `where` and this producer is gone. One grant already has one rule at each trajectory. "Different rule" is the existence of one shared trajectory where the two compiled rules differ, which is condition 3 as already written. No second check.

The second is the exemption under "Outside the closed class." `ToOwnReplyEndpoint` is left uncompiled, so it never enters section 2, and the code's `webRequestsGrantFor` still walks it in the same first-match loop as `ToAddressesUnder`, with any-address behind that loop. Order and removal choose between `RedirectsStayUnder` of the event, `RedirectsStayUnder` of a written prefix, and `FollowsNoRedirect`. Give the reply grant a symbolic rule, `RedirectsStayUnder` of the inbound endpoint, and the existing equality sees it. It equals only another reply grant. It differs from every concrete prefix, from `FollowsNoRedirect`, and from the future `RedirectsToAnyPublicSite`. The pair that can meet is then a table that will not build. The fall-through dies with the rest of the class. A further check is the wrong shape. The missing value is the shape.

**Fatal flaws:**
- Make the thread-scoped hop writable again, as above. Section 1 says a hop narrower than its fetch grant is a narrower fetch row with its own extender, and that this keeps "one rule per row" without a check over trajectories. Section 2 condition 3 makes that recipe unloadable, and it is the only shape the `where` lattice can stand next to a wider grant of the same path and caller. What loads is the standing wave: the extender has no `where`, so `RedirectsTo(site)` covers every trajectory of the fetch grant. Today's `_redirectExtending` still requires `rule.where.covers(at)`. The revision deletes the coordinate the trajectory already is. "Nothing has shipped with that `where` yet" counts live files. It does not make the field's absence free. A SharePoint hop written for one thread becomes the mission's hop, or the publish that tries to keep it narrow never becomes a version.
- Make reply-versus-prefix order unable to move a hop, as above. "Outside the closed class" says the reply rule depends on the inbound endpoint, so it cannot be compiled, and first match still decides, as in 0.18.0. The event dependence is real. The conclusion that the row sits outside equality is not. Counterexample, same caller, `where`s that meet. Row R is `ToOwnReplyEndpoint` whose `onOneOf` contains the origin. Row P is `ToAddressesUnder` of a prefix on that origin. Both admit a request to the reply address. R answers `RedirectsStayUnder` of the event prefix. P answers `RedirectsStayUnder` of the written prefix. Section 2 never sees the pair. Reorder, and section 4's reorder line ("changes only which agreeing row is recorded") is false: the hop's prefix changes, and the table loads. Remove R while a nobody any-address row remains: section 2 does not compare those either, the write loads, `webRequestsGrantFor` falls through to `FollowsNoRedirect`, and the request is still allowed. That is the bad outcome in the opening paragraph, on the web path this revision just pulled into 0.19.0. The live file has only `replies-to-teams`, which is why the wire is quiet. The second row is the frequency.
- Section 4's blanket — no loaded change moves a request from one rule to another, except a request that is no longer allowed — does not cover the valve that is supposed to move a rule, and it assumes a resident previous version. Add or remove the sole `MayFollowRedirect` on a grant that meets nobody: the grant's rule changes between `FollowsNoRedirect` and `RedirectsTo(site)`, the request stays allowed, and the table loads. That edit is missing from the change table, whose first row says an agreeing add changes no request's rule. Separately, section 1 already writes the future any-address rule `RedirectsToAnyPublicSite`. Under section 2 that value disagrees with every nobody grant that exists today (`FollowsNoRedirect`, `RedirectsStayUnder`, `RedirectsTo(site)`). A cold start has no previous version to keep. The file that built under 0.19.0 will not build, and `UnreadableRules` is the wrong name for it, because the format did not change. "The previous version stays live" is true of a resident docking station. It is false of the restart.

**What holds:**
- Remedy (A) holds for rows that compile to a fixed rule. Two `MayFetch` grants, or two `ToAddressesUnder` grants, that can admit one request and compile to different rules are not a version. `fetchGrantFor` reading the row of record is the same law as `callSettingsGrantFor` re-reading the named row. Lease and table order can change which agreeing row is recorded. They have no second rule left to play. The within-tier preference for an extended row stays deleted.
- A named sign-in meeting every lease is the right strictness while `leasedNow` and `pooled` can disagree, and the doc names the follow-up. Two leases meeting is the right strictness while one bot can sit in two pools and the table is read before membership exists.
- `redirectRow` as evidence, with the hop re-looked-up in the new version, is the right withdrawal story for compiled rows. Carnot's case (A and its extender gone, B and its extender still agreeing) stays allowed because a permission remains. Removing one extender of a same-site overlap does not load, so the previous version's hop remains. The publish boundary is stated.
- A hop back to the grant's own origin stays refused in `_indexRows`. One extender per fetch row stays. Same-site overlap still loads. Pattern-versus-prefix uses "strictly more segments," which is what `PathPrefix.covers` requires.
- The live enspyr-syd table, one `ToOwnReplyEndpoint` row and no fetch rows, still loads. This upgrade does not darken that site. Composing capabilities can stay rejected.

**If RECAST, what to fold back:**
- In section 1, put the follow-redirect row's `where` back. The effective rule is `RedirectsTo(site)` on trajectories that `where` covers, and `FollowsNoRedirect` on the rest of that same fetch grant. Delete the sentence that a narrower hop is a second fetch row. In section 2, "different rule" means there exists a trajectory both rows admit where those compiled rules differ. A hop narrower than its grant is one row's own rule. The closure proof holds with the `where` left in place.
- Under "Outside the closed class," compile `ToOwnReplyEndpoint` to a symbolic `RedirectsStayUnder` of the inbound endpoint. It meets a `ToAddressesUnder` when the prefix origin is in `onOneOf`, the callers meet, and the `where`s meet. It meets an any-address row the way a nobody grant does. Concrete prefixes, `FollowsNoRedirect`, and `RedirectsToAnyPublicSite` differ from it, so those pairs are refused. Two reply rows agree, and first match among them changes the recorded name only. State the cost in the named tradeoffs: a reply grant and a concrete prefix grant on one of its origins cannot share a caller and a `where`, and a nobody reply grant cannot share a `where` with an any-address row.
- In section 4, replace the blanket with collateral invariance, and add the valve as its own row. Adding or removing the extender of a grant changes that grant's rule on the trajectories the extender covers. The write loads only when every other row that meets those trajectories already carries the same rule. Reorder and lease toggle change only which agreeing row is recorded. A disagreeing write does not become a version. Say that a cold start which fails to build has no previous version, and that retuning any-address to `RedirectsToAnyPublicSite` is a migration of the lattice, not a parenthetical in section 1: every coexisting nobody grant disagrees, and the restart will not keep the last table.

## CarnotCodeCarver's Design Strike

**Verdict:** RECAST

**Summary:** The compile-and-agree core holds within its closed class. Revision 3 still overclaims invariance across versions, leaves mixed reply-endpoint lookups order-dependent, and promises a narrower-hop encoding its own refusal rejects. No real engine matches the Carnot cycle; a reviewer's job is to say how far short we are.

**Fatal flaws:**
- Make reply-specific permissions unable to change a general web request's redirect by row order: separate reply operations into a distinct authorization path with explicit request identity; then mixed reply/general overlap checks become unnecessary. Today a ToOwnReplyEndpoint row yielding RedirectsStayUnder(/conversations/c) and a ToAddressesUnder(/conversations) row can admit the same request under the same caller and where. Reordering them changes the redirect. Excluding the dynamic row from compilation does not isolate it from the shared lookup. One live row is deployment evidence, not structural closure.
- Section 4's concluding theorem is false. Version V contains one pattern grant extended to site A. Replace that extender with one targeting site B in version V+1. Both versions load, the fetch remains authorized, and its rule changes. Removing the sole extender likewise changes RedirectsTo(A) to FollowsNoRedirect without withdrawing the fetch. The table's own instruction to remove both extenders from overlapping grants also permits this transition. Agreement constrains simultaneous rows, not successive versions.
- The claimed substitute for an extender's narrower where is not equivalent. Keep an Anywhere pattern fetch grant unextended, then add an overlapping InThread fetch grant with its own extender: section 2 rejects their disagreement in that thread. Extending the broad grant widens the hop everywhere. Without scopes that express the complementary trajectories, a narrower fetch row cannot preserve broad fetch access while restricting the hop. Removing where may be an accepted expressiveness loss, but 'the same effect is available' is false.

**If RECAST, what to fold back:**
- Restrict the invariance theorem to agreeing additions, reordering, lease changes while authorization remains available, and removal of complete agreeing grants that leaves support. Explicitly permit intentional redirect changes through extender edits or coordinated replacements.
- Separate reply authorization from general web-request selection, or explicitly exclude every lookup involving reply-endpoint candidates from the guarantee, including requests also admitted by static grants.
- State that removing extender where sacrifices scoped redirect expressiveness. If that behavior is required, redesign scope representation before claiming a narrower fetch grant is equivalent.
- Demonstrate the boundary with three design examples: sole-extender replacement, mixed reply/static reordering, and broad-fetch/narrow-hop authorization. Dijkstra: "Simplicity is prerequisite for reliability." Delete the false promises before adding machinery to enforce them.
