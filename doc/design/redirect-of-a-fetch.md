# Where a fetch or web request may be redirected: one answer, fixed when the table is read

Status: proposed, revision 3, 4 Dec 2026, for is_flight_rules 0.19.0
(https://github.com/intersyntactic/flight_rules/pull/36). Revisions 1 and 2
were struck RECAST (`redirect-of-a-fetch.TEMPER.md`). Nick chose remedy
(A): refuse every disagreement. Revision 2's core (compile each row's rule,
refuse disagreement, read the row of record) held under all three families.
This revision folds in what round 2 found about any-address rows, removal,
and web requests.

## The bad outcome, and what produces it

**Bad outcome:** a read's redirect changes, or vanishes, because a row was
added, reordered or removed elsewhere, or because a bot's lease was taken
or released.

**What produces it:** a table that holds two rows which both allow one
request and carry different redirect rules. A lookup then has to choose
between them, whether by table order, by tier, by preference, by a second
search, or by falling back when one row is removed.

**Restructure:** such a table is never built. The lookup reads only the row
of record, and every other row that allows the same request gives the same
rule.

## 1. Every granting row compiles to one redirect rule

| Row | Effective rule |
|---|---|
| `MayFetch` / `FromAddressesUnder(p)` | `RedirectsStayUnder(p)` |
| `MayFetch` / `FromPathsMatching`, extended by a `followRedirect` row | `RedirectsTo(site)` |
| `MayFetch` / `FromPathsMatching`, not extended | `FollowsNoRedirect` |
| `MayFetchFromAnyAddress` | `FollowsNoRedirect` (later `RedirectsToAnyPublicSite`, web_request 0.3.0) |
| `MayMakeWebRequests` / `ToAddressesUnder(p)` | `RedirectsStayUnder(p)` |
| `MayMakeWebRequestsToAnyAddress` | as for fetch |
| `MayMakeWebRequests` / `ToOwnReplyEndpoint` | not compiled (see "Outside the closed class") |

The follow-redirect row has no `where` of its own. It applies wherever the
row it extends applies. A hop narrower than its fetch grant is written as
a narrower fetch row with its own extender. This keeps "one rule per row"
true without a check over each trajectory, which Tesla offered as the
alternative. It is not adopted, because the same effect is available with
no new machinery. Nothing has shipped with that `where` yet.

## 2. The table refuses two rows that can meet on one request and disagree

Fetch rows are checked against fetch rows, and web-request rows against
web-request rows. A pair is refused when all four hold:

1. **Same request target.** Same origin, and some path, with its query,
   is allowed by both:
   - pattern against pattern: `PathPattern.overlaps`;
   - pattern against prefix: the pattern has more segments than the
     prefix, and each prefix segment is matched in the same place;
   - prefix against prefix: one prefix's segments begin the other's;
   - an any-address row meets every row on every target.

   A pair involving a prefix ignores the query.
2. **Same caller.** Their callers can be one request:
   - equal `GoesAs`;
   - two leases;
   - a named sign-in and a lease (the lookup's own documentation says both
     can match one call, and the named tier wins);
   - `GoesAsNobody` meets `GoesAsNobody`;
   - an any-address row counts as `GoesAsNobody`.
3. **Same place.** Their `where`s can cover one trajectory:
   - `Anywhere` meets everything;
   - an `InThread` meets the `InMission` its `missionAddress` names;
   - otherwise only equal `where`s meet.
4. **Different rule.** Their effective rules (section 1) differ.

What this refuses that loads today:

- nested prefix grants that can meet;
- a plain pattern under a prefix that can meet it;
- an extended pattern under a prefix;
- an any-address row alongside any nobody-grant, in a `where` it meets,
  whose rule differs from the any-address row's.

On a one-person box with an any-address row, nobody-grants with their own
redirect rule can't be written. That's honest: the any-address row already
answers those reads. Grants under a sign-in are unaffected, since an
any-address row never carries one.

Nick accepted the cost of refusing these when he chose (A). infra-a5
checked the live rules on enspyr-syd (rules-version 1, 4 Dec): one row,
`replies-to-teams`, a `ToOwnReplyEndpoint` web-request row, so it still
loads.

## 3. The lookup reads only the row of record

`fetchGrantFor` and `webRequestsGrantFor` choose the row of record exactly
as 0.18.0 did: `GoesAs` tiers in order, the first covering row in table
order, then any-address rows for no sign-in. They answer that row's
effective rule. Any other row that allows the same request has the same
rule (section 2), so order and tier choose only which row is recorded. The
fetch answer also carries `redirectRow`, the follow-redirect row behind the
rule, or none.

`redirectRow` is **evidence** for the recorded decision: which row supplied
the hop. It is not the permission itself. Whether a hop is still allowed
under a newer version is decided the way the airlock already decides a
withdrawal: look the request up again in that version. If the recorded
row is gone but an agreeing row still allows the request with the same
rule (Carnot's case: A and its extender removed, B and its extender
remaining), the hop is still allowed, correctly, because a permission for
it still exists. That is not a withdrawal.

## 4. What a change to the rules can do

The guarantees are about **versions that load**. The point where a change
takes effect is when the rules version is written: the docking station
builds every version with `RulesTable.of` and refuses one that doesn't
build, so a refused change never becomes a version, and the previous
version stays live. Readers that can't read a version (an older format)
are a separate, existing case: `UnreadableRules`.

| Change | Outcome |
|---|---|
| Add a row that agrees with every row it meets | Loads. No request's rule changes. |
| Add a row that disagrees | Refused when written. The previous version stays. |
| Reorder rows | Loads. Changes only which agreeing row is recorded. |
| Take or release a lease | No table change. Changes only which tier's row is recorded. Rows that meet across tiers agree. |
| Remove one of several agreeing rows | Loads if the rest still agree with every row they meet. The request keeps its rule through the rest. |
| Remove a row so that the rows meeting it now disagree | Refused when written. Example: two overlapping grants, both extended to one site; removing one extender leaves one extended grant and one plain one. Remove both extenders, or both grants, in the same change. |
| Remove every row allowing a request | Loads. The request is refused, which is the airlock's withdrawal case. |

So within versions that load, no change to the table moves a request from
one redirect rule to another. A change either keeps every rule or is
refused. The only exception is a request that is no longer allowed at all.

## Outside the closed class

`ToOwnReplyEndpoint`'s rule depends on the inbound event's endpoint, so it
can't be compiled when the table is read. The first matching row among
those reply grants still decides, as in 0.18.0. Each such row covers only
its own trajectory's endpoint, and the live table has exactly one.

## Named tradeoffs

- **A named sign-in meets a lease** (section 2, condition 2), and that is
  stricter than consistent callers need. The cause is that `leasedNow` and
  `pooled` are separate lookup parameters that can disagree. Follow-up:
  make them one value in which a leased bot is necessarily pooled, then
  loosen the rule. Owner: flight_rules, with airlock-60, since it changes
  the lookup's signature.
- **A path leads to one site whoever asks.** Refusing overlapping extended
  grants that name different sites assumes it. It holds for Graph
  `/drives/{id}`. `MayFollowRedirect`'s documentation says the hop it
  grants must be a function of the address alone.

## Alternatives considered

(B) the widest grant wins, and (C) composing capabilities: not chosen by
Nick. Revision 1's search across every tier: deleted, because it hid a
lease dependency. Revision 2's exemption of any-address rows: deleted,
because a fallback across versions is a disagreement (Carnot, Maxwell).
