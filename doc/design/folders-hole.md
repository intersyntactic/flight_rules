# A `{folders}` hole: saving into a folder chosen from context

Status: the rules side is built, for 0.34.0. A tool can't fill a hole of
several folders yet (see "Who has to move").

## What it is for

Nick's requirement (25 Dec 2026): the SharePoint folder a built file is
saved to should come from context. That means either the folder the person
names, or a new folder the agent makes inside an existing structure.

In 0.33.x a `createFromBuiltFile` pattern fixes the parent. `{name}` is
exactly one path segment, so a row can create files in one folder only:

```
/v1.0/drives/<d>/items/<ROOT>:/{name}.docx:/content
```

The proposal, from infra, is a hole of any number of segments, none
included, under a fixed root
item:

```
/v1.0/drives/<d>/items/<ROOT>:/{folders}/{name}.docx:/content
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
| anywhere under a certain folder | one pattern with `{folders}`: `…/items/<ROOT>:/{folders}/{name}.docx:/content` | any new file in ROOT or in any folder under it, at any depth |

The first two work in 0.33.x. The third needs only one change: a pattern in
the existing list may hold a `{folders}` hole. A row may mix the kinds,
say two preset folders plus everything under a third, because rows and
patterns only ever add.

**No mode field.** A field saying "this row is presets" would state again
what its patterns already say, and the two could disagree. A reader tells the
mode from the patterns themselves. For a person or a tool reading a table,
the grant could answer it as a derived, read-only value (not built): each pattern's reach
as one of `oneFile`, `inFolder` and `underFolder`. It is computed from
the pattern, never written, so it can't drift.

"Anywhere under a folder" covers the whole drive when the folder is the
drive's root. Nothing broader is offered, and nothing broader is needed.

## The hole

- A pattern holds **at most one** `{folders}` hole.
- It comes **after at least one literal segment**, which is the fixed root
  item, and **before the `{name}` segment**. It is never first and never last.
- **On Graph, the literal before it must end in `:`**, as `ROOT:` does. Graph
  reads what follows as folder names only after that colon. Without it the hole
  takes Graph's own words and other items' ids: `/items/{folders}/{name}`
  matches `/items/X/permissions`, and `/items/ROOT/{folders}/{name}` matches
  `/items/ROOT/permissions/abc`. In a create row it is worse: a PUT to
  `/items/X/content` replaces the file X. The reader accepts such a pattern, since this
  package knows no site's words, so it is the operator's sign-off.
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

## No depth bound

`{folders}` takes any number of segments, none included. "Under a given
folder" means at any depth, and no rule needs a depth: Graph's own limit on a
path's length stops an absurd one, and a deeper folder is no more harmful
than a shallow one. Since a PUT makes the missing folders on the way, a
save can make as many folders as the path is deep.

## When two rows clash

Two patterns clash when some path matches both. For one length of path, a
pattern with `{folders}` is a plain list of segments, the hole filled with as
many bare names as it takes, and today's `sharesAValueWith` judges each pair.
So the rule tries each length that could matter:

- **With at most one hole between them,** only the fixed pattern's own length,
  or the longer one's fewest.
- **With a hole in each,** from the longer pattern's fewest up to the longer
  start and the longer end side by side. A longer path only adds segments both
  holes take, so it says nothing new.

The short lengths matter. `/r/x:/{folders}/{name}` and `/r/{folders}/x:/{name}`
both match `/r/x:/doc`: with no folders, one pattern's start meets the other's
end. Comparing starts with starts and ends with ends alone would miss it. A
test compares the rule with every short path.

Query options are compared as today.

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

## What Graph does: probe evidence

share_point_connector probed Graph at 07:49Z on 25 Dec 2026, as
`ens-cam-docx-writer`, in a scratch folder deleted afterwards. The full
write-up is
https://github.com/intersyntactic/share_point_connector/blob/main/doc/graph-wall-probe-2026-12-25.md.
The `%23` row comes from a re-run at 06:18Z on 26 Dec, in the same write-up.

| Request | Graph's answer |
|---|---|
| PUT `a/b/new.docx` with `a` and `b` missing | 201, and both folders are created |
| the same PUT again | 409, body unchanged |
| PUT `A/B/NEW.docx` beside an existing `a/b/new.docx` | 409: names match **without case** |
| PUT `A/b/new2.docx` | 201, into the existing `a` |
| a file named like an existing folder | 501, and the folder is kept |
| a path through an existing file | 404 |
| a trailing dot or space: in a file name / in a folder on the way | 400 / 404 |
| `CON` | 400 |
| `_vti_x`: as a file / as a folder on the way | 403 / 400 |
| `%2F` or `%5C` in a name | 201: Graph makes a subfolder |
| create-only PUT to `<existing>.docx%23x` | 201: a new file literally named `<existing>.docx#x`; the original unchanged |

What follows for this design:

- **The premise holds.** A PUT addressed by path creates the missing folders,
  so a create row with `{folders}` also grants creating folders. That is
  the first trust-boundary point below, now confirmed.
- **`conflictBehavior=fail` covers the file, and existing folders are
  reused.** It never replaces a file. It doesn't stop a new folder being made
  on the way.
- **Case is the only aliasing.** No rewrites were seen. Names SharePoint
  rejects get a 4xx or 501, never a different name. So the clash rule's
  case-folded literals are confirmed necessary, and nothing else needs
  folding.
- **Fold where segments are compared, not where a path is matched.** Clash
  detection compares two rows' literals, so it folds. Matching a proposed
  path against a pattern stays exact: `items/P:/Reports/{name}` refuses
  `…/reports/x.docx` although Graph would take it as the same folder. That
  refusal is the safe direction, and it keeps one spelling per row.
- **Graph decodes a name once.** `%2F` and `%5C` become separators, making a
  subfolder out of what was checked as one name. `%23` becomes a literal `#`
  in a new file's name, so it can't reach an existing file. `PathSegment` already refuses `/`, `\`
  and `#` in a decoded name, and `WebPath` refuses a lower-case `%2f`
  outright. A probe of 0.33.1 confirms that a `{name}` hole refuses
  `a%2Fb.docx`, `a%5Cb.docx` and `a%23b.docx`. Each `{folders}` segment gets
  the same check, so the same refusals hold there. The test for the hole
  must include these three.

## Who has to move, and in what order

It ships in rules-file `v6`, which an older reader refuses whole.

For the rules side, the order is:

1. flight_rules ships it.
2. The flight director moves to that release.
3. Any tool that validates tables at deploy moves (infra's).
4. Only then is such a table written.

The proposal side is the longer chain, and it decides when this can be used.
A tool fills a path through is_web_address_vocabulary's `PathTemplate`, whose
holes are one segment each. For the model to propose a path of several
folders, one of two
things must happen:

- `PathTemplate` gains a list hole. That change runs through
  is_web_address_vocabulary, then is_web_request_vocabulary's
  changing-request resolution, then is_tool_definition_vocabulary and
  is_tool_expression_vocabulary, so that a fill can be a list.
- Or the tool hands over a raw path, which is accepted only in
  `PathSegment.encoded` spelling.

## What moves the trust boundary

The PR that builds this says so in its first two lines.

- **A create row also grants creating folders.** Graph makes the missing
  folders when a PUT is addressed by path (probe above). `conflictBehavior=fail`
  governs the file only: it reuses existing folders and doesn't stop new
  ones being made.
- **Text the model chose leaves as folder names**, as many as the path holds,
  each up to 255 characters. It is marginal next to `{name}` and the file's
  own bytes, but it is real.
