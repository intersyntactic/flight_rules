# Agencies: a scope above missions (dissolved)

DISSOLVED, 11 Dec 2026. Round 1 of the temper (`TEMPER-agency.md`, RECAST
3/3) led to a simpler frame, which Nick chose: one stack per agency on syd,
each with its own Teams relay (own endpoint, bot app id and logbook), rules
table, credentials and workers. The rules table needs no agency scope: each
stack's box-wide `startingModel` is its agency's. What keeps agencies apart:

- each multi-person stack lets in an explicit `addressesLetIn` list, never by
  tenant or "any", so a shared channel's first poster decides nothing;
- one relay per stack, never routing by tenant.

Both are infra's. The draft below is kept as the record of what was weighed.

## What Nick asked for

Enspyr's Teams and documents testing runs on Nick's personal Claude. Hart's
matter material must only ever reach a Claude Team account. Today
`startingModel` is the one box-wide setting in the rules table, so switching
it for Enspyr would switch it for Hart too.

An agency runs missions; a mission flies trajectories:

    agency      Hart (its Microsoft tenant)   Enspyr (its tenant)   a Slack workspace
      mission     a Teams channel
        trajectory  one thread

The four properties he agreed to:

1. An agency is keyed by the identity the external system signs (a Teams
   tenant, a Slack workspace), never by a list of channels.
2. No box-wide default. Each agency names its starting model. A conversation
   in no agency isn't admitted. The top-level `startingModel` goes.
3. "Hart only ever uses a Team account" holds by construction: an agency lists
   the model sign-ins it may use, and the table refuses any row in it naming
   another.
4. `inAgency` is a new place a row can cover.

## The crux: a row's agency must be known when the table is read

Property 3 asks the table to refuse a bad row when it is *read*, not to catch
a bad call when it is *made*. A row covering `{inMission: teams:19:…}` today
names only an address, and the address doesn't carry the tenant, so nothing
at read time knows which agency that mission is in. The containment check
could then only run at grant time, a second check for a rule the table should
hold.

So every `where` but `anywhere` names its agency:

    "anywhere"
    {"inAgency": "hart"}
    {"inAgency": "hart", "inMission": "teams:19:legal@thread.v2"}
    {"inAgency": "hart", "atTrajectoryAddress": "teams:19:…;messageid=…"}

A row's agency is then a field of the row, and the check is total:

- a row with `inAgency: a` may name only sign-ins on `a`'s list;
- a row with `anywhere` may name only sign-ins on every agency's list (in
  practice, Enspyr's personal Claude can't be chosen `anywhere` once Hart
  exists; write it `inAgency: enspyr`);
- each agency's own starting model must be on its own list.

A mission row filed under the wrong agency doesn't leak: it covers a
trajectory only when both the agency and the address match, so it covers
nothing.

The same applies to every row kind, not just call settings, which is
property 4 for free: a fetch or reply grant written `inAgency: enspyr` can't
reach a Hart thread.

### Every sign-in, not just models

A Hart thread replied to as Enspyr's Teams bot is the same leak as a Hart
call made on the personal Claude, and `cam-graph` is the only key to Hart's
SharePoint, so "an Enspyr row can't name `cam-graph`" is the actual data
wall. The containment covers every sign-in a row names: model, reply, fetch
and web request. (infra-57 is putting this to Nick; I agree.)

Model sign-ins (`ModelSignInName`, is_model_vocabulary) and the others
(`SignIn`, is_sign_in_vocabulary) are two types from two stores, and a name
can't be trusted to mean the same credential in both. So an agency lists two
fields, `modelSignIns` and `signIns`, each parsed into its own type, under one
rule: a row may name only what its agency lists.

### Crossings stay inside their agency

A crossing row (`MissionsReached`) sends from one mission to another. A
crossing may reach only missions in its own row's agency: `anyMission` means
any mission in this agency, and `{mission: address}` must be one of them.

This one can't be checked when the table is read, since the target address
doesn't carry its tenant. It is checked when the crossing is made:
`reaches` takes the target mission's recorded signer and is true only when
that signer is in the row's agency. That is the only place the rule is
checked, not a second one; a target with no recorded signer (a mission that
never opened) is reached by no row.

## What keys an agency

A new vocabulary type for what the external system signs, named for what it
literally is. Working name `SignedTenancy` (naming open), sealed:

- `TeamsTenant(id)`: the GUID, lowercased, as teams_gate already checks it
  against the allowlist (`teams_gate.dart:404`);
- `SlackWorkspace(teamId)`: as slack_relay already checks it;
- later cases as modules need them (a WhatsApp linked account, a GitHub org).

It lives in `is_conversation_vocabulary` because a module produces it and
flight_rules and the docking station read it. Additive, so a minor release.

In the rules file:

    "agencies": [
      {"name": "hart",
       "signedBy": {"teamsTenant": "…"},
       "startingModel": {"signIn": "hart-claude-team", "model": "claude-sonnet-5-5"},
       "modelSignIns": ["hart-claude-team"]},
      {"name": "enspyr",
       "signedBy": {"teamsTenant": "…"},
       "startingModel": {"signIn": "nick-claude", "model": "claude-opus-5-5"},
       "modelSignIns": ["nick-claude", "enspyr-claude-team"]}
    ]

Two agencies may not share a `signedBy`, and names are unique; both are
refused when the table is read.

## Where the signed identity rides

`TrajectoryAddress` gains it: `(address, containingAddress, signedBy)`. Each
`Where.covers` reads the agency from it by looking the `signedBy` up in this
version's agencies. Missing from every agency means no row covers it and
there is no starting model: not admitted.

The identity of a mission is fixed when the mission starts, from the log, not
from each new event.

The translator carries it. The relay records the raw activity; the gate has
already checked its tenant and hands it into the projection, so the module's
translator puts the `SignedTenancy` on the translated event, beside its
address. The docking station never reads the raw activity for it. A mission
opens at its first admitted event (`SaidStartsTrajectory` with a new
mission), and the station records that event's signer as the mission's; a later event on that mission signed by another
tenant is refused, never re-homed. This matches the mission-roles design's
"identity always from the log" and fails closed.

**The agency is the host's tenant, never the poster's.** An agency answers
"whose deployment is this?", which is the host's question. Keying on the
activity's tenant is right only if, in a channel shared across tenants, the
activity carries the host's tenant. **Assumed, not measured:** Microsoft's
docs read `channelData.tenant?.id` in their shared-channel samples without
saying which tenant it is, and CAM has never been in a shared channel.
Settling it takes one live post by an external-tenant user in a shared
channel with the bot installed. Until then, Hart uses no shared channel. If it
turns out to be the poster's tenant, the fail-closed rule refuses the guest's
event (their tenant isn't the mission's), so the worst case is a refused
message, not a leak.

## The single-person box

docking-station-6e raised Nick's 3 Dec ask: a box that trusts everything
(survey: `~/.claude/projects/-Users-nick-git-experiments-lg-oled-tv-clean/survey/2026-12-03-single-person-setup.md`).
With no box-wide default it needs an agency that matches any signer. A table
has either one such agency or one or more agencies keyed by signer, never
both, and that is its shape, not a check. In the file they are two keys, and
a file with both, or neither, is refused:

    "agencies": [{"name": "hart", "signedBy": {"teamsTenant": "…"}, …}, …]
    "anySigner": {"name": "mine", "startingModel": …, "modelSignIns": […], "signIns": […]}

In code, a sealed `Agencies` with two cases, `AgenciesBySigner` (a non-empty
list) and `AnySignerAgency` (one agency), so a table mixing them can't be
built: the file's reader is the one place a mix is refused, and the docking
station's admission switches on the two cases. The any-signer agency still
has a name, so rows write `inAgency` the same way in both shapes
(docking-station-6e's suggestion).

Beside named agencies an any-signer agency would fail open: a third tenant
added to the relay's allowlist without its own agency would fall into it,
onto the personal account, and the allowlist would be the only thing between
a new client's matter and that account (infra-57's catch). The any-signer
agency also covers an event with no signer
(teams_gate's `anyTenant` mode, as teams-module-7e pointed out), and only it
does; past an allowlisting gate a Teams event always has its tenant.

This is also where `addressesLetIn` could fold in: a conversation is let in
when its signer is in an agency, and a mission's makeup is looked up as
today. That is docking-station-6e's call; I'd expect it to shrink their
config.

**A trajectory with no conversation can't exist.** Nothing starts one today:
the docking station's only start is `SaidStartsTrajectory`, made for a
translated message-said event, which always carries its address
(docking_station main ee1ef78, `lib/src/decide.dart`). So `at` stops being
nullable: `Where.covers` and `signInsCallsCouldGoAs` take a
`TrajectoryAddress`, and `anywhere` no longer has a no-conversation case to
cover.

## What the table's guarantee assumes

The pooled workers (agent-loop users, the claude-code driver's spares and
live sessions, suits reused through `suit-wipe@`) are split by agency. Today
they are shared, and anything a worker keeps between assignments crosses the
wall whatever the rules say. infra-57 is proposing the split to Nick; it is
infra's and the trajectory runner's, not the table's.

## What each repo does

- **conversation_vocabulary**: `SignedTenancy` (additive, minor).
- **teams_module**: hand the gate's checked tenant to the translator as a
  `TeamsTenant`, non-null past an allowlisting gate (most of it already
  exists: every actor id embeds it).
- **flight_rules**: `agencies`, the agency in each `where`, containment at
  read time, `startingModel` per agency, `signedBy` on `TrajectoryAddress`.
  Rules format changes, so the open missions end at the deploy, as for any
  format change.
- **docking_station**: record the opening event's signer on the mission,
  refuse a mismatch, admit by agency.
- **airlock**: `decide_reach.dart` takes the starting model from the
  trajectory's agency; the airlock_api's `CallGoesAsStartingModel` is
  unchanged in shape.
- **slack_module**: later, `SlackWorkspace`.

## Keeping the release count down

flight_rules' format changes here and in the held `keeps` release
(https://github.com/intersyntactic/flight_rules/pull/44, format v4). One
format change is one deploy window that ends every open mission, so I'd fold
agencies into the same release rather than publish v4 and then v5.
