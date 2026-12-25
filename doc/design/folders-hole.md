# A `{folders}` hole: saving into a folder chosen from context

Status: designed, not built. Planned for main's held release (0.34.0), for
r5. r4.1 creates into one fixed folder per create row.

## What it is for

Nick's requirement (25 Dec 2026): the SharePoint folder a built file is
saved to should come from context. That means either the folder the person
names, or a new folder the agent makes inside an existing structure.

In 0.33.x a `createFromBuiltFile` pattern fixes the parent. `{name}` is
exactly one path segment, so a row can create files in one folder only:

```
/v1.0/drives/<d>/items/<ROOT>:/{name}.docx:/content
```

The proposal, from infra, is a hole of zero to N segments under a fixed root
item:

```
/v1.0/drives/<d>/items/<ROOT>:/{folders..3}/{name}.docx:/content
```

`@microsoft.graph.conflictBehavior=fail` stays pinned as it is today. A read
row uses the same hole, so the agent can read what it filed.

## Where a row lets the agent save

Nick (25 Dec 2026, 17:50): "we should have rules that specify where the
agent can save, it should be possible to say the agent can only save to one
place, or a set of pre-set options, or anywhere under a certain folder".

All three are one row kind, `createFromBuiltFile`, and its list of
`patterns`. Each pattern says by its own shape what it reaches, and the row
reaches the union of its patterns.

| Nick's words | Patterns | Reaches |
|---|---|---|
| one place | one pattern with no hole: `…/items/<P>:/Q3 report.docx:/content` | that one file, created once (`conflictBehavior=fail`) |
| one place | one pattern with `{name}`: `…/items/<P>:/{name}.docx:/content` | any new file in one folder |
| a set of pre-set options | several such patterns, one per folder | any new file in any of those folders |
| anywhere under a certain folder | one pattern with `{folders..N}`: `…/items/<ROOT>:/{folders..3}/{name}.docx:/content` | any new file in ROOT or a folder up to N deep under it |

The first two work in 0.33.x. The third needs only one change: a pattern in
the existing list may hold a `{folders..N}` hole. A row may mix the kinds,
say two preset folders plus everything under a third, because rows and
patterns only ever add.

**No mode field.** A field saying "this row is presets" would state again
what its patterns already say, and the two could disagree. A reader tells the
mode from the patterns themselves. For a person or a tool reading a table,
the grant can answer it as a derived, read-only value: each pattern's reach
as one of `oneFile`, `inFolder` and `underFolder(depth)`. It is computed from
the pattern, never written, so it can't drift.

"Anywhere" means up to N folders deep, where N is the hole's bound, at most
the package's cap.

## The hole

- A pattern holds **at most one** `{folders}` hole.
- It comes **after at least one literal segment**, which is the fixed root
  item, and **before the `{name}` segment**. It is never first and never last.
- Each segment it matches gets exactly `{name}`'s check, with no suffix:
  - `PathSegment.parse` on the decoded form;
  - spelled as `PathSegment.encoded`, in a create row where literals match as
    written;
  - **never empty**.
- What the existing checks already refuse:
  - `PathSegment` refuses `..`, `.`, `:` and the empty name.
  - `WebPath` refuses `/../` and `/%2E%2E/`.
  - Refusing `:` is what keeps a folder segment from crossing Graph's `:/`
    boundary into the `{name}.docx:` position.
- `WebPath` does accept `//`, an empty segment. The folder matcher must refuse
  it, as the one-segment holes already do. Otherwise a server that collapses
  `//` sees a different depth from the one that was checked.

## The bound N belongs to the hole

The bound is written in the pattern, as `{folders..3}`. There is no default:
a `{folders}` with no bound is refused.

- A pattern holds one hole, so the bound reads where the hole is.
- A row with two patterns may want different depths.

The package also caps N, at about 8. That keeps the clash expansion below
small, and keeps paths well inside Graph's length limit.

## When two rows clash

A `{folders..N}` hole stands for N+1 concrete patterns, with 0, 1, … N
any-segment holes in its place. Two rows clash when some expansion of one
shares a path with some expansion of the other, under today's
`sharesAPathWith`. That is at most (N+1)² comparisons. It is exact relative to
the per-segment overlap rules that exist today, and needs nothing new.

**Literal segments are compared case-folded** when judging a clash. SharePoint
is case-insensitive, so `Clients` and `clients` are one folder there, though
they are two strings here. Folding can only report more clashes, and that only
refuses tables, which is the safe direction.

What spelling can't see: a root is an opaque item ID, so
`items/R1:/a/{name}` and `items/R2:/{name}` are the same folder when R2 is
R1's child `a`. Fixed parents have the same limit today. Which roots go into a
table is the operator's sign-off.

## A case-insensitive server

Case doesn't widen what a row matches. `{folders}` already accepts any valid
name, so `clients` landing in an existing `Clients` is the "existing
structure" the requirement asks for, not a bypass. flight_rules has no deny
rows for a case variant to slip past. `conflictBehavior=fail` is judged by the
server, so it still refuses `report.docx` beside `Report.docx`.

Case matters only to clash detection, above.

`PathSegment` accepts some names SharePoint refuses or rewrites, such as
`a.`, a trailing space, `CON` and `_vti_x`. A refusal by the server is
harmless. A rewrite (say `a.` to `a`) is another aliasing that matters only
to clash detection. share_point_connector is probing which happens.

## Who has to move, and in what order

0.33.x's `PathPattern.parse` refuses `{folders}`, so an older reader refuses
such a table at that row. It fails closed, and the rules-file format stays
`v5`.

For the rules side, the order is:

1. flight_rules ships it.
2. The flight director moves to that release.
3. Any tool that validates tables at deploy moves (infra's).
4. Only then is such a table written.

The proposal side is the longer chain, and it decides when this can be used.
A tool fills a path through is_web_address_vocabulary's `PathTemplate`, whose
holes are one segment each. For the model to propose N folders, one of two
things must happen:

- `PathTemplate` gains a list hole. That change runs through
  is_web_address_vocabulary, then is_web_request_vocabulary's
  changing-request resolution, then is_tool_definition_vocabulary and
  is_tool_expression_vocabulary, so that a fill can be a list.
- Or the tool hands over a raw path, which is accepted only in
  `PathSegment.encoded` spelling.

## What moves the trust boundary

The PR that builds this says so in its first two lines.

- **A create row also grants creating folders**, if Graph makes missing
  parents when a PUT is addressed by path. `conflictBehavior=fail` probably
  governs only the file, not the folders made on the way. share_point_connector
  probes both before this is built.
- **Text the model chose leaves as up to N folder names**, each up to 255
  characters. It is marginal next to `{name}` and the file's own bytes, but it
  is real.
