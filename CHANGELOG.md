## 0.34.0

For r5: posts go under post shapes, on is_conversation_vocabulary ^0.17.0 and is_action_vocabulary ^0.6.0, is_model_vocabulary ^0.11.1, is_outcome_vocabulary ^0.6.0, is_web_request_vocabulary ^0.15.0, is_program_request_vocabulary ^0.9.0, is_file_request_vocabulary ^0.10.0, and is_tool_definition_vocabulary ^0.14.1, on is_tool_expression_vocabulary ^0.4.0 (also the dev dependency). A connector declares each shape it draws posts in as data, and each agency signs the ones it uses into its rules. A shape's platform is an opaque `PlatformName`, which flight_rules only compares for equality. It includes everything in 0.32.1, 0.32.2, 0.33.0, 0.33.1 and 0.33.2. The rules-file format is `v6`.

- **Breaking:** a rules table holds `postShapes`, a map from a `PostShapeName` to a `PostShape`, and `RulesTable.of` takes them. Rules tables are format `v6`, and a reader refuses `v5`.
- **Breaking:** `MayPost(goesAs, shape)` replaces `MayPostThroughDriver`. It goes as an account, never nobody, and names one of the table's shapes. Wire: `{"kind": "post", "goesAs": …, "shape": "<name>"}`.
- **Breaking:** a shape in `postShapes` is in is_conversation_vocabulary 0.17.0's form: it names its `driver`, its `address` and `response` sit under `webRequests` (or it is `toConversation`), and it is one of five kinds: an `OrdinaryPostShape`, an `ApprovalCardShape`, an `AnsweredCardShape`, a `NoticeShape` or a `LiveTextShape`. A post row may name only the first, a card row the second and third, a notice row the fourth and a stream row the fifth, and each lookup answers with that type: `PostGrant<S>` is generic.
- **Breaking:** the reader refuses a post row naming a shape the table doesn't hold, and two post rows that could cover one trajectory with shapes that fit the same endpoints: one platform, the same pin names (whatever shape or account each names). So a Slack direct-message shape and a Slack thread shape can sit side by side.
- **Breaking:** `postGrantFor` answers with the row whose shape fits the endpoint (its platform, pinning exactly its pin names), only when the shape admits the endpoint's values, and its `PostGrant` carries the `shape`. It takes no `postEndpoint`: a `TrajectoryAddress` carries the trajectory's `postEndpoint` (null when its relay named none), so the caller pairs the address and the endpoint once, from the entry that started the trajectory, rather than at every post. It answers nothing for no trajectory, no endpoint, or an endpoint on another platform than the trajectory's address. Its `postEndpoint` is is_conversation_vocabulary's one `PostEndpoint` class.
- **Breaking:** a query option's word is a `QueryOptionWord`, made by `parse`. `QueryOptionRule.of` takes them and is null only when given none, and `RefusesOverwriteBy(option, word)` is a plain constructor. The wire is unchanged.
- A path pattern may hold one `{folders}`: any number of segments, none included, each what a bare `{name}` takes. Only literals come before it and a `{name}` comes after, so `/items/ROOT:/{folders}/{name}.docx:/content` reaches any new file in ROOT or in any folder under it. A create row with one also lets folders be made on the way (doc/design/folders-hole.md).
- **Narrower:** two rows whose patterns or prefixes differ only in case now clash, since SharePoint takes them as one path. So do two that differ only by a doubled slash in a prefix, which some sites read as one, or by a byte-order mark that starts a segment, which some drop. The option a create row pins must be spelled exactly, its name too: `%24name` no longer stands for `$name`. Matching a request stays exact.
- **Narrower:** a person's name in a rules table is at most `RulesTable.longestPersonName`, 64 characters, so an answered card has room for whoever answers it.
- **Narrower:** comparing two rows reads an escaped `/` or `\` in a prefix as a separator and an escaped `?` or `#` as the path's end, since some sites do. A raw request to the very address a shape is sent under counts as reaching it, last slash or not. `postGrantFor`, `approvalCardGrantFor` and `refusalNoticeGrantFor` answer nothing where a pinned value that fills a segment of the address holds one, or a `?` or `#`.
- **Narrower:** a path pattern is refused when a literal or suffix holds `*`, `?`, `#`, `{`, `}` or `\` once decoded, or is a dot segment behind a byte-order mark, so `%2A` is refused as `*` is.
- **Breaking:** a create row's `sendsBuiltFile` names its method, on is_web_request_vocabulary's `SendsBuiltFile.upTo(mostBytes, method:)`: `{"mostBytes": …, "method": "put"}`. A row without one is refused, and so is any method but `put`, since `createFromBuiltFileGrantFor` answers only a PUT and such a row would never allow anything. `GrantToCreateFromBuiltFile.of` is null for one. infra's row `enscam-create-docx-from-built-file` needs `"method": "put"` in the deploy that takes this release, and not before: an older reader refuses the key.
- **Breaking:** bot pools are gone, on is_account_vocabulary ^0.3.0. `GoesAsBotLeasedFrom` is removed, no lookup takes `pooled` or `leasedNow`, and a rules file with a `botLeasedFrom` account is refused.
- **Breaking:** `TrajectoryAddress` has a third field, `postEndpoint`.
- **Breaking:** a row can need a person's okay before its action goes. `MayFetch`, `MayFetchFromAnyAddress`, `MayMakeWebRequests`, `MayMakeWebRequestsToAnyAddress`, `MayPost`, `MayCreateFromBuiltFile` and `MayRunProgram` extend `RuleThatMayNeedOkay` and take `needsFirst`, a required key in a rules file. Rows for call settings, redirects and approval cards can't have one.
- **Breaking:** `fetchGrantFor`, `savingToFileGrantFor`, `webRequestsGrantFor`, `webRequestsGrantForMethod`, `createFromBuiltFileGrantFor`, `runGrantFor` and `postGrantFor` answer a sealed `GrantUnderRules`: `GrantedNow(grant)`, or `GrantedOnceOkayed(grant, needs, people)`.
- **Breaking:** `RulesVersion.couldEverFetch` is gone. Nothing called it, and it said no for a fetch saved to a file. Ask `fetchGrantFor` or `savingToFileGrantFor`.
- **Breaking:** `NeedsOkayFrom` takes `answerWithin`, an `AnswerWithin` of 1 second to 30 days. Wire: `{"okayFrom": {"who": …, "answerWithinSeconds": n}}`. `Who` gains `AnyOfPeople`, two or more people, written `{"people": […]}`. `RulesTable.personWhoMayOkay` says whose okay an account gives. A table with a row whose okay no one could give is refused.
- **Breaking:** a new row, `MayPostApprovalCard(goesAs, shape, answeredShape)`, lets an approval card into the trajectory's own conversation, and names the shape that replaces it once it is answered. `approvalCardGrantFor` answers with both, as `(card, answered)`, only where both fit the conversation. Wire: `{"kind": "postApprovalCard", "goesAs": …, "shape": "<card shape>", "answeredShape": "<answered-card shape>"}`. A table is refused when the second shape is of another kind, platform, driver or site, or leaves out a pin the card has, and when a post row's shape could be sent to the address where cards are changed, or either address isn't written plainly enough to tell. The caller checks that the answered shape has room for the card's words.
- **Breaking:** a new row, `MayPostRefusalNotice(goesAs, shape)`, lets a conversation be told that something was refused, and `refusalNoticeGrantFor` answers from it. Wire: `{"kind": "postRefusalNotice", "goesAs": …, "shape": "<notice shape>"}`, with no `needsFirst`.
- **Breaking:** beside an approval-card row, a web-request, fetch or creation row going as any account is refused when it reaches the site the card is posted or changed through, at any path. That includes a fetch by a pattern with no `{name}` or `{folders}`, since it could return the card with its buttons' secrets.
- **Breaking:** `RulesTable.fromJson` refuses a file holding a row nothing acts on yet: `sendToMission`. The release that accepts it will say so here. A `postApprovalCard` or `postRefusalNotice` row is read. **Every program reading the rules table must be on this release before any file uses either.**
- **Breaking:** a table is refused when a web-request row, a fetch row under a prefix or by a pattern with a `{name}` or `{folders}` blank, or a row creating from a built file could reach where a post, card, notice or stream row sends, as the same account, or as any account when that row is a card or a post needing an okay: a raw request would skip the shape, the pinned conversation and any okay. It is refused whichever trajectories each row covers, since a raw request picks where it lands, and for any address under the shape's base, since an API has other ways to post.
- **Breaking:** a rules table requires three more lists, `refusalNotices`, `noticeLimits` and `replyLengths`: settings by place for which refusals a conversation is told about, how many of those notices may go out since a person last wrote, and how many messages one reply may be split into. `refusalNotices` may say `replies` or `nothing`, and `noticeLimits` any limit. **Every program reading the rules table must be on this release before any file uses either.** Nothing acts on `everything` in `refusalNotices`, or on `replyLengths`, yet, so `RulesTable.fromJson` refuses the word, and a `replyLengths` that isn't `[]`. The release that accepts one will say so here. `RulesVersion.refusalsToldAt`, `noticeLimitAt` and `replyLengthAt` answer from them.
- **Breaking:** where rows overlap, a decision names every row that allowed it, so their order decides nothing. `ChoiceAllowed.row` is `rows`, and `callSettingsGrantFor`'s `newestAllowedChoice` takes `rows`: the choice stands while any of them still covers it, and `ChosenUnderRow.rows` names those that do. It also takes the `person` the decision recorded: a choice is withdrawn when the chooser's account is now another person's. `CrossingAllowed` holds `rows`, each a `(row, met, okaysCounted)`. Only a `RulesVersion` builds a `ChoiceAllowed`.
- **Breaking:** `crossingUnderRules` takes how long after being asked each okay came (`Map<ActorId, Duration>`), and counts one only within its row's `answerWithin`, which `AskOkayFromOneOf` names.
- **Breaking:** a new row, `MayStream(goesAs, shape)`, lets a model call's text stream into the trajectory's own conversation, and `streamGrantFor` answers from it with a `PostGrant`, as `approvalCardGrantFor` does. Wire: `{"kind": "stream", "goesAs": …, "shape": "<name>"}`. Each message is the whole text so far and replaces the one before, and an empty one withdraws it. Its shape is a live text shape, which no other row may name, and beside it, wherever each row applies, a shape a post or refusal-notice row names, of the same platform and driver and sent to a pinned conversation, needs a field at the top of its body that is fixed in both shapes, to different values. A table is refused when a stream row and a post row needing an okay could cover one trajectory on one platform.
- **Breaking:** `AllowedByPerson` names the person, the approval entry, the row and the rules version, and `RefusedByPerson` the person, the approval entry and why. A new denial, `WaitsOnPerson(people)`.
- **Breaking:** a crossing can no longer need a Projection. `NeedsProjection`, `AskForProjection` and `CrossingText` are gone, and `crossingUnderRules` takes no `text`. A rules file whose `needsFirst` is `projection` is refused. Nothing could ever meet the need, since no program draws a Projection.
- **Breaking:** `ToTrajectoryConversation` is gone, so no web-request grant lets a post out, and `webRequestsGrantFor` takes no `postEndpoint`.
- **Breaking:** denials: `PostDoesNotFitEndpoint` is `DrawingDoesNotFitShape` (`drawingDoesNotFitShape`), and `NoDriverForPostEndpoint` is gone. New: `PostTakesTooManyMessages(wouldTake, limit)` and `PostTooLong(length, limit)`, whose words give the agent both numbers, `PostDrawingTookTooLong(limit)`, for a connector's program stopped for being too slow, whose words don't blame the post, and `ShapeNotDrawnByConnector(shape)`, for a connector that refused to draw.
- **Breaking:** refusals are checked_json's `JsonFieldException`, whose place comes from the value read and whose words are fixed in the code. A message reads `` `rules[1].name` is not a name no earlier row has `` where it read `rulesTable.rules[1].name: an earlier row has this name`. An unknown key is named by its position (`rules[0]{2}`). Which files are refused is unchanged. The one plain `FormatException` left names two rows that can't stand together.
- **Breaking:** no reader takes a `field`: the value carries its place. `AllowedBy`, `DenialReason`, `ChoiceRefusal`, `WhatAnActionChanges`, `Who`, `Where`, `ModelsAllowed`, `EffortAllowed`, `MissionsReached` and `NeedsFirst` read a `JsonValue`, so `AllowedBy.fromJson(json.raw('by'), '$field.by')` is `AllowedBy.fromJson(json.value('by'))`. `RulesTable`, `Rule`, `TrajectoryMakeup`, `GoesAs` and the grants only lose the argument.
- **Breaking:** a `ParameterName` or `RecordKey` built in Dart refuses a lone surrogate or a noncharacter, which JSON never carried, and their `.limits` is `.rules`. A refusal of tool text reads `text ${Text.rules}, at: …`. This package names neither.

## 0.33.2

- **Security:** a create row's no-overwrite option could be passed. A byte-order mark (`%EF%BB%BF`) before the option's name or its word still matched, because Dart's decoder drops a leading one, while the site was sent it. A site that ignores an option it doesn't know could then replace a file the row only lets be created. The mark is now kept, in queries and in path literals, so such a request matches no pattern, and a pinned word must be spelled exactly as written. Fetch rows had the same gap for `$select`. A row that keeps named fields kept nothing more, but one that keeps the whole body relies on `$select` alone, so it could have kept fields the row doesn't list.

## 0.33.1

For the r4.1 deploy, on is_program_request_vocabulary ^0.8.1. The rules-file format stays `v5`.

- **Breaking:** a `runProgram` row's built-file `stdout` names its `contentType` (is_program_request_vocabulary 0.8.1's `MediaType`): `{"kind": "builtFile", "mostBytes": …, "contentType": "application/vnd.openxmlformats-officedocument.wordprocessingml.document"}`. The type is the row's, signed off by the operator, never the program's or the model's. A row without one is refused at its `contentType`, and two routes differing only in type are different grants.

- **Narrower:** a makeup refuses a given tool that runs a program its `programsItMayRun` doesn't list: `TrajectoryMakeup.of` returns null, and `fromJson` refuses at `trajectoryMakeup.givenTools[i]` with `runs a program not in programsItMayRun`. A makeup that may run any program is unaffected. Before, such a makeup was built and only the flight director's check at run time refused the run.

## 0.33.0

For r4.1's documents on files (web_request_driver's `doc/design/docx-on-files.md`): the web driver only makes web requests, a fetched document goes to a file no program of the trajectory reads, and a built one is sent from a file. On is_web_request_vocabulary ^0.14.0, is_program_request_vocabulary ^0.8.0, is_action_vocabulary ^0.4.1 (the first on those two) and is_tool_definition_vocabulary ^0.13.2, so a makeup giving a run tool (`OneActionTool.run`, which names its program) reads; 0.13.1 refuses one. 0.32.3 was never released; its fixes are here. The rules-file format stays `v5`; a 0.32.2 reader refuses a table using what's new, and this reader refuses one written with `readsText`, `readsWordText` or `createFromBuiltBody`, naming the removed key or kind and what replaced it.

- A fetch of a site's bare address (`WebPath.root`) is refused; it threw a `RangeError` from `fetchGrantFor`, in 0.32.2 too, and from `savingToFileGrantFor`.
- **Breaking:** the text read is gone: `GrantToFetch.readsText`, `readingTextGrantFor` and the denial `TextWindowDoesNotFit` (`textWindowDoesNotFit`). A program reads a fetched file now, under its own row.
- A fetch grant may carry `savesToFile: {mostBytes}` (`SavesBodyToFile`, 1 to 16 MiB). Such a row answers only `savingToFileGrantFor`, returning `({row, version, redirects, redirectRows, saves})`; `fetchGrantFor` refuses a plain fetch it covers, so the file's bytes never come back through its `keeps`.
- A new row, `MayRunProgram` (`runProgram`): a program run, which also needs the trajectory's makeup to allow the program. It names the `program`, a `stdin` rule (`TakesNoStdin`, `TakesText` up to N bytes, or `TakesFetchedFile`), `flags` (`WholeNumberFlag`, named by a `FlagName`: `--words` then a whole number in bounds; a run gives every flag the row lists, once each, read from its text), the `stdout` route (is_program_request_vocabulary's `StdoutRoute`, a text window of at most 1,000,000 characters or a built file of at most 16 MiB; a `fetchedFile` stdin may not go with the outcome route, so a fetched file's bytes never come back raw) and an optional `timeLimit` that can only shorten the driver's. No argument is free text, so no row can hand a program a path, and a run must be in the driver's root. `runGrantFor(program, args, at:)` checks the proposed `Args` and answers `({row, version, timeLimit, stdout, stdin})`. Two rows naming one program for one trajectory are refused, as `names the same program as row …`.
- `SendsBuiltFile` is is_web_request_vocabulary's, read and written by its codec.
- **Breaking:** `createFromBuiltBody` is `createFromBuiltFile` (`MayCreateFromBuiltFile`, `GrantToCreateFromBuiltFile`, `createFromBuiltFileGrantFor`). Its `buildsBody` is gone: a create row takes a built file of at most `sendsBuiltFile.mostBytes` (1 to 16 MiB). `createFromBuiltFileGrantFor` takes the request's `method` and answers only a PUT. Everything else about the row, `refusesOverwriteBy` included, is as 0.32.2 had it, with:
  - **Narrower:** a create row's patterns match literals and the suffix after `{name}` as the pattern spells them, byte for byte, never an escaped spelling of them. `/items/P:/{name}:/content` no longer matches `/items/P%3A/a.docx%3A/content`, `/items/P:/a.docx%3A/content` or `/items/P%3A/a.docx:/content`: a site that reads `:` before decoding would see a path other than the one the row signed for. Fetch rows still compare decoded.
  - **Narrower:** the name in a create row's path must be spelled as `PathTemplate.fill` writes it, `PathSegment.encoded`: `Q3%20report%20%26%20plan.docx`, never `a;x.docx`, `a+b.docx` or `a,x=y.docx` raw, which a site might read before decoding. A proposal that resolves its path from a template and fills gets that spelling; a raw path in any other spelling is refused.
  - **Narrower:** a create row's pattern may not spell a literal or its suffix with a `%` escape (`01W%3A`), refused at `…patterns[i].path`; matched as written, an escaped `:` would allow only the escaped form.
  - A name ending in `%` is refused before any suffix, in create and fetch rows alike: before a suffix of hex digits (`{name}3A.txt` against `x%253A.txt`) it spells an escape a site decoding twice would read as `:`.
  - A name cut at a suffix that starts with a hex digit (`{name}Budget.xlsx:` against `x%2Budget.xlsx:`) is refused; it threw an uncaught `ArgumentError` in a build of this release before review.

## 0.32.2

For r4's documents, on is_web_request_vocabulary ^0.13.2 and is_web_address_vocabulary ^0.4.5, where reading a body's text and sending a built body name a program rather than a Word document. **Not a drop-in for 0.32.1**, which is retracted: the read is renamed, with no old name kept, and `Rule` gains a subclass (an exhaustive switch over `Rule` stops compiling; no dependent on this machine has one). web_request renames its own read in 0.13.2 too, so a package that used the Word read names stops compiling on its next `dart pub upgrade` either way, and must rename in that commit; raise both floors together. The rules-file format stays `v5`; a 0.32.1 reader refuses a table using what's new, and this reader refuses a table written with `readsWordText`.

- **Breaking:** the read is no longer Word's. `GrantToFetch.readsWordText` is `readsText` (`ReadsText`, whose reader is a `ProgramRelease`), `readingWordTextGrantFor` is `readingTextGrantFor`, and the denial `WordTextWindowDoesNotFit` is `TextWindowDoesNotFit`. On the wire, `readsWordText` is `readsText: {mostChars, reader: {name, version}}`, and the denial is `textWindowDoesNotFit`.
- A new row, `MayCreateFromBuiltBody` (`createFromBuiltBody`): create at the paths its patterns match, as its `Account`, by a PUT whose body the driver builds with the builder its `BuildsBody` names, keeping a `jsonFields` rule without `morePages`, following no redirect. Which builder, and so what is created, is the row's data. A `BuildsBody` naming any method but PUT is refused.
- The row never replaces, as far as its operator named the site's option rightly. Its required `refusesOverwriteBy: {option, word}` is built into every pattern as an option the path must carry once, with exactly that word as its whole value: a list holding the word, a second copy of the option, or the word in another case is refused, and a pattern may not name the option itself, in any case. **This package can't know which option a site reads, nor where it honours it: a row naming the wrong option or word, or a pattern where the site ignores it, grants writes that replace, and both are the operator's sign-off.** For Graph the pair is `@microsoft.graph.conflictBehavior` and `fail` (a path spells it `%40…`), and it governs only a create by name under a parent (`/items/<parent>:/{name}:/content`); a pattern addressing an item by its id replaces it.
- `RulesVersion.createFromBuiltBodyGrantFor(site, path, pooled:, at:)` is the only lookup that answers from such a row, with `({row, version, account, buildsBody, keeps})`. No other lookup answers from it, and no two such rows may share a path, whatever accounts they go as.
- **Narrower:** is_web_address_vocabulary 0.4.5's `PathSegment` refuses `?` and `#` in a name even escaped, so a `{name}` hole no longer matches a document named with either; a fetch 0.32.1 granted, such as `Incident #2.docx`, is now refused. A server that decodes `%3F` before reading the path would otherwise start the query inside the name, and a pinned option after it would go unread.
- From is_web_request_vocabulary 0.13.2: `GrantedRequest.under` refuses any built body, so one is sent only under `sendingBuiltBody`; and a changing request may name its path as a template and fills, resolved to the path these rules check before any lookup.

## 0.32.1

For r4's docx reading: is_web_request_vocabulary ^0.13.1 and is_web_address_vocabulary ^0.4.4. Every existing API keeps its shape, but this is not a drop-in: what `{name}` accepts narrows, a reading row refuses plain fetches, `DenialReason` gains a case (an exhaustive switch over it stops compiling; no dependent has one), and calling `webRequestsGrantFor` fails `dart analyze --fatal-infos`. The rules-file format stays `v5`; a 0.32.0 reader refuses a table using what's new.

- A fetch grant may carry `readsWordText` (is_web_request_vocabulary's `ReadsWordText`, read and written by its codec): how many characters of a Word document's text a fetch may keep, and which docx reader release cuts them. An any-address row can't carry it.
- `readingWordTextGrantFor` answers a fetch that reads Word text: from the row `fetchGrantFor` would choose, with its redirects, and only when that row carries `readsWordText`, which it returns as `reads`.
- A row that carries `readsWordText` answers only `readingWordTextGrantFor`: `fetchGrantFor` refuses a plain fetch it covers, whatever that fetch keeps, so the row's `keeps` never lets a document's bytes back.
- `webRequestsGrantForMethod` takes the request's `ChangingMethod`. A grant to the trajectory's own conversation answers POST and PUT, never DELETE or PATCH; a grant under an address prefix names no method yet and answers every one. `webRequestsGrantFor` is deprecated, since it never narrows by method.
- A new denial, `WordTextWindowDoesNotFit` (`wordTextWindowDoesNotFit`), for a Word-text read whose window the row's `readsWordText` doesn't cover. A 0.32.0 reader refuses a denial written with it.
- A path pattern's query option may be named like `@microsoft.graph.conflictBehavior` (dot-separated letters after an optional `@`). A path spells the `@` as `%40`.
- A path pattern's `{name}` takes only a name is_web_address_vocabulary 0.4.4's `PathSegment.parse` accepts, once decoded: printable ASCII but `/`, `\` and `:`, and outside ASCII only letters, marks, digits, spaces, dashes, brackets, connectors, quotes and currency signs; no `%` before a letter or digit; nothing NFKC folds to structure; at most 255 UTF-16 code units. A file named with an emoji, a control character or punctuation such as `…` was readable before and is now refused.

## 0.32.0

For r4, the release r4 uses (0.31.0 is not): is_model_vocabulary ^0.10.0, is_web_request_vocabulary ^0.13.0, is_conversation_vocabulary ^0.14.0, is_tool_definition_vocabulary ^0.13.1 and is_action_vocabulary ^0.4.0, which all take `Account` from is_account_vocabulary. "Sign-in" is gone from this package. The rules-file format stays `v5`.

- **Breaking:** a model call's account is an `Account` too. `ModelSignInName` is `Account`, and `ModelAndSignIn` is `ModelAndAccount` (is_model_vocabulary). `MayChooseCallSettings.signIn` is `account`, `signInsCallsCouldGoAs` is `accountsCallsCouldGoAs`, and `NoModelDriverForSignIn` is `NoModelDriverForAccount`.
- **Breaking:** on the wire, a rules table's `startingModel` is `{"account": …, "model": …}`, and a call-settings row's `signIn` is `account`. A denial written `noModelDriverForSignIn: {signIn}` is now `noModelDriverForAccount: {account}`. A `v5` table written for 0.31.0 with a `startingModel.signIn` is refused.
- **Breaking:** a web request's and a fetch's `signIn` is `account` (is_web_request_vocabulary 0.13.0, is_action_vocabulary 0.4.0).

## 0.31.0

On is_account_vocabulary ^0.2.0 in place of is_sign_in_vocabulary. The checks are unchanged. The rules-file format is `v5`.

- **Breaking:** `SignIn` is `Account`, and `GoesAsSignIn` is `GoesAsAccount`, whose field is `account`. A `PostGrant`'s `signIn` is `account`, and `couldEverFetch` takes an `Account? account`. `BotPool` and `GoesAsBotLeasedFrom` are unchanged.
- **Breaking:** rules tables are format `v5`, and a reader refuses `v4`. A grant going as one account is written `{"kind": "account", "account": "cam-teams"}`, where `v4` wrote `signIn` for both. `startingModel.signIn` and a call-settings row's `signIn` are is_model_vocabulary's, and unchanged.

## 0.30.0

For r4: is_file_request_vocabulary ^0.9.0 and is_action_vocabulary ^0.3.0, which bring is_trajectory_os_user_vocabulary ^0.4.0. This package's API, checks and wire are unchanged.

- **Breaking:** is_trajectory_os_user_vocabulary 0.4.0 names numbered users for their agency: a suit is `<agency>-suit-<n>` and a loop user `<agency>-loop-<n>`, so `suit-<n>` no longer parses. A file grant naming a suit the old way is refused. This package names no suit itself.

## 0.29.0

For r4's last round: checked_json ^0.7.6, is_program_request_vocabulary ^0.7.0, is_file_request_vocabulary ^0.8.0, is_action_vocabulary ^0.2.0, is_conversation_vocabulary ^0.13.1, is_relative_path_vocabulary ^0.2.2 and is_web_address_vocabulary ^0.4.2. This package's API, checks and wire are unchanged.

- **Breaking:** `ProgramName.parse` and `Args.parse` (is_program_request_vocabulary 0.7.0), and `PostText.parse` (is_conversation_vocabulary 0.13.1), return null for text JSON can't carry: a lone surrogate or a noncharacter. A rules file or makeup naming such a program is refused where it was read before. `Args`'s unnamed constructor is gone.
- **Breaking:** is_file_request_vocabulary 0.8.0 takes `Suit` from is_trajectory_os_user_vocabulary ^0.3.0 in place of is_pool_user_vocabulary. This package uses only `FileText`, which is unchanged.
- checked_json ^0.7.6 refuses a JSON object read from outside with more than 512 keys, so a rules file or makeup holding one is refused.
- is_web_address_vocabulary ^0.4.2 refuses a host whose escapes decode to anything outside ASCII, so `https://%E2%84%AA.example` (U+212A KELVIN SIGN) no longer reads as `https://k.example`. It is r4's minimum, and the range no longer allows a version without the fix.

## 0.28.0

On the checked_json 0.7 generation, for r4: checked_json ^0.7.5, is_model_vocabulary ^0.8.0, is_outcome_vocabulary ^0.5.0, is_program_request_vocabulary ^0.6.0, is_tool_definition_vocabulary ^0.13.0, is_web_address_vocabulary ^0.4.0, is_web_request_vocabulary ^0.12.0, is_conversation_vocabulary ^0.13.0, is_file_request_vocabulary ^0.7.1 and is_action_vocabulary ^0.1.0.

- **Breaking:** needs Dart SDK ^3.14.0, as is_action_vocabulary and is_tool_definition_vocabulary 0.13.0 do.
- **Breaking:** depends on is_node_vocabulary ^0.1.0 in place of is_shapes, which it was renamed from. Every type keeps its name.
- **Breaking:** `WebFetch` and `ChangingRequests` are gone from here; is_web_request_vocabulary 0.12.0 holds them, with the same JSON written. Their `fromJson` takes a `JsonValue` and refuses with a `JsonFieldException`. One reading is looser: a fetch with no `signIn` key reads as going under no sign-in, where 0.27.0 refused it. That never grants more, since no sign-in is the narrowest way to go.
- **Breaking:** `Reach` and its cases (`Reads`, `ReadsAs`, `Writes`, `Runs`, `MakesWebRequests`, `FetchesFromWeb`, `PostsToTrajectoryConversation`, `CallsTheModel`) are gone. They copied is_action_vocabulary's `Action` case for case, so the rules now judge the `Action` itself: `WhatAnActionChanges.of` takes an `Action<Object>`. A text read and a bytes read are `ReadAction` and `ReadBytesAction` there. `ModelRequestEntryId` is gone from here too; is_action_vocabulary holds it, with the same JSON, and `AskTheModelAction` carries it. Its `fromJson` takes a `JsonValue` and refuses with a `JsonFieldException`.
- **Breaking:** `TrajectoryMakeup.fromJson` takes the makeup as a `VouchedJsonValue`: the caller's claim, made where the makeup's author is known, that no model wrote any of it. Each given tool is passed on to `OneActionTool.parse` still vouched for, so a refusal of a tool's call may name the fields its schema declares. This package never makes that claim itself.
- **Breaking:** depends on is_program_request_vocabulary ^0.5.0, where `ExecResult` is `RunResult`. This package uses neither name. The checks and the wire are unchanged.

## 0.27.0

Depends on is_web_request_vocabulary ^0.11.0, is_conversation_vocabulary ^0.12.0 and is_tool_definition_vocabulary ^0.12.0. Rules-file format `v4`, for r4's fresh logbook lifetime: every grant row says what of a response it keeps, the table holds the words posted when hops run out, and a reader reads `v4` only. The `v4` rules version is written before any `v4` reader starts.

- **Breaking:** `GrantToFetch`, `GrantToMakeWebRequests`, `MayFetchFromAnyAddress` and `MayMakeWebRequestsToAnyAddress` take a required `keeps`, is_web_request_vocabulary's `ResponseBodyRule`: `KeepsWholeBody`, or `KeepsJsonFields`, an allowlist of a JSON body's fields. On the wire it is `"keeps": {"rule": "wholeBody"}` or `{"rule": "jsonFields", "fields": {…}}`, optionally with `"morePages": true` to keep only whether an OData site said there are more pages (as `true` or `false` under `@morePages`, never the `@odata.nextLink` address itself), beside a grant's `from` or `to` and `goesAs`, and beside an any-address row's `kind`. It is required, so no row keeps a whole body without saying so. It is the wall against Microsoft Graph's pre-signed download links that holds even if Graph ignores `$select`: no name holding `@` can be kept.
- **Breaking:** `fetchGrantFor` and `webRequestsGrantFor` also answer `keeps`, the granting row's rule, for the airlock to copy whole into the granted request. `GrantedRequest.under` refuses a rule that doesn't pair with what the request proposed to keep.
- **Breaking:** `RulesTable` holds a required `askWhetherToGoOn`, an `AskWhetherToGoOnText`: the plain-text words posted to a trajectory's own conversation when its hops run out, holding `{rounds}` exactly once, which `fill(rounds)` replaces. `AskWhetherToGoOnText.parse` returns null for text without it once, with another brace, with a character a reader of the rules file can't see (a control character other than newline, C1 included; a line or paragraph separator; a bidirectional mark, embedding, override or isolate; the zero-width joiner emoji need is allowed), with nothing besides it, or over 1000 UTF-16 code units (an emoji outside the Basic Multilingual Plane counts as two). A table without valid words is refused at `rulesTable.askWhetherToGoOn`, never repeating them.
- **Breaking:** a `RulesTable` refuses two fetch rows, or two web-request rows, that could grant one request, even when they agree: a trajectory both could cover, the same `goesAs`, an address both reach. `RulesTable.of` returns null and `fromJson` throws, naming both rows. An any-address row reaches every address under no sign-in, so it can't sit beside a row going as nobody whose `where` meets its own. An `InMission` row and an `AtTrajectoryAddress` row count as covering one trajectory. Every kind of row is named in the check, so a new kind can't be added without deciding whether its rows can overlap. The refusal reads "could grant the same request as row X". So at most one row answers a fetch or a web request, and the order of rows never decides what it keeps or where it may be redirected. `PathPattern.sharesAPathWith`, `PathPattern.reachesUnder` and `sharesAnAddressWith` on `WhereFetchesReadFrom` and `WhereWebRequestsGo` decide it.
- **Breaking:** `fetchGrantFor` and `webRequestsGrantFor` take the one `GoesAs` a request goes as (nobody, a sign-in by name, or a pool's leased bot) in place of `SignIn? signIn` and `leasedNow`. A request is answered only by a row going as exactly that, so no order among a bot's ways of going decides a grant. A pooled bot is still never granted by name (`pooled` stays). For a request going as a pool's leased bot, the caller sends it as the bot that pool has leased the trajectory, and refuses it when there is none. `PostGrant` also answers `goesAs`, which each request of the post names.
- **Breaking:** a reader reads format `v4` only, and refuses any other at `rulesTable.format`; every table is written as `v4`. `RulesTableFormat` has only `v4`, and `oldestFormatHolding`, `toJsonAs` and `Rule.fromJson`'s format argument are gone.
- **Breaking:** the director's ruling vocabulary moves here from is_airlock_api 0.43.0, its last release, with the wire unchanged: `Reach` and its cases (`Starts` is now `Runs`, as the wire already says `run`), and the types a reach holds, `ChangingRequests`, `WebFetch` and `ModelRequestEntryId`, each with a public `toJson`/`fromJson`; `AllowedBy` and its cases (`AllowedStartBy` is now `AllowedRunBy`); `DenialReason` and its cases, `WhatAnActionChanges` and its cases, and `ChoiceRefusal` and its cases, each sealed type with `fromJson(raw, field)` and `toJson()` beside it; `TextOfModelRequest`, and `ModelRequestNotAsNamed`'s four cases, with public const constructors since the director builds them when it checks a model request. Every refusal the moved codecs throw is a `FormatException` built through this package's `refused`, with is_airlock_api's messages.
- **Breaking:** the agent's outgoing message is a post, not a reply: a post answers nothing by necessity, and people reply to the agent too. The old names are gone, wire strings included. `ToOwnReplyEndpoint` is `ToTrajectoryConversation`, written `{"kind": "trajectoryConversation", …}` (was `ownReplyEndpoint`); `MayReplyThroughDriver` is `MayPostThroughDriver`, written `{"kind": "postThroughDriver", …}` (was `replyThroughDriver`); `replyGrantFor` and `ReplyGrant` are `postGrantFor` and `PostGrant`; `coversReply` is `coversPost`; `RepliesToOwnConversation` is `PostsToTrajectoryConversation`; `ReplyDoesNotFitEndpoint` and `NoDriverForReplyEndpoint` are `PostDoesNotFitEndpoint` and `NoDriverForPostEndpoint`, with wire cases `postDoesNotFitEndpoint` and `noDriverForPostEndpoint`. is_conversation_vocabulary 0.12.0's names come through: `ReplyEndpoint` is `PostEndpoint`, and `Replies…` endpoints are `Posts…`.
- **Breaking:** depends on is_tool_definition_vocabulary ^0.12.0, where `AirlockProgramName` is `ActionName`: a `ProposalCheck` callback takes an `ActionName`. Its checks and wire are unchanged.
- `keeps` is read through checked_json, so its refusals name the field's whole path, and compared with is_web_request_vocabulary's own `==`. Two grants that differ only in `keeps` are different grants.

## 0.26.0

- **Breaking:** depends on is_web_request_vocabulary ^0.10.0, in step with is_airlock_api 0.42. This package uses only its redirect rules (`RedirectRule`, `FollowsNoRedirect`, `RedirectsStayUnder`, `RedirectsTo`), which are unchanged, and calls none of its decoders. The rules-file format and every refusal are unchanged.

## 0.25.0

- **Breaking:** depends on is_conversation_vocabulary ^0.11.0. An address in a rules file (`inMission`, `atTrajectoryAddress`) is read only from one of its five sources (`teams`, `slack`, `whatsapp`, `whatsapp-linked`, `github`); any other source, such as `test:chat`, is refused as `not an address`. The rules-file format is otherwise unchanged. This package reads no granted reply key and calls none of its decoders, so their changes in 0.10 and 0.11 don't reach it.
- **Breaking:** depends on is_web_request_vocabulary ^0.8.0, which only adds `CreationReadingRule`.

## 0.24.0

- **Breaking:** depends on is_conversation_vocabulary ^0.9.0. Its `ReplyText` and `GrantedReplyKey` print their length, not their text. This package uses only `AddressInExternalSystem` from it, which is unchanged, so neither the rules-file format nor any refusal changes.

## 0.23.0

The checked_json 0.6 generation, in step with is_airlock_api 0.36.0. The flight-rules.json format is unchanged.

- **Breaking:** depends on checked_json ^0.6.0, is_conversation_vocabulary ^0.8.0, is_model_vocabulary ^0.7.0, is_program_request_vocabulary ^0.4.0, is_shapes ^0.8.0, is_sign_in_vocabulary ^0.1.4, is_tool_definition_vocabulary ^0.11.0, is_web_address_vocabulary ^0.3.0 and is_web_request_vocabulary ^0.7.0. None of their refusals repeats the value it refused.
- **Breaking:** `TrajectoryMakeup.fromJson(json, check:)` takes a required `ProposalCheck`, handed each given tool's proposal; a tool it refuses makes the makeup unreadable (`givenTools[i]: not a one-action tool`). A reader that checks each tool itself passes `ProposalCheck.none`. The field label is now the named `field:`.
- **Breaking:** a `MayFollowRedirect` row's `to.sites` is a `Set<HttpsOrigin>`, as is_web_request_vocabulary's `RedirectsTo` now holds, so a site not on https can't be built, not only not read. The reader still refuses one as `not one or more https origins`.
- A `JsonFieldException` from reading a table names its whole path from the table's root, as checked_json 0.6 gives it (`` `rules[0].allows.grant` is not an object``), and names a person's account by position (`people{1}[0]`), never by the name the file gave. This package's own refusals keep their `rulesTable.` prefix.

## 0.22.0

- **Breaking:** depends on is_conversation_vocabulary ^0.6.0. `PinnedBodyFields` always has a `textField` (`pinningOnly` is gone), and `SourceMessageId.parse` accepts only 1 to 512 printable ASCII characters other than space. This package reads neither form, so the rules-file format is unchanged; it deploys with the airlock on the same conversation version, on a new logbook.

## 0.21.0

- **Breaking:** `InThread` is now `AtTrajectoryAddress`, and its field `thread` is now `address`. "Thread" is a Slack and Teams word, and a WhatsApp chat has no threads. The row covers the one trajectory whose own address it names.
- **Breaking:** in every rules-file format it is written `{"atTrajectoryAddress": address}`. A reader on 0.20.0 or older refuses that key, and this version refuses `inThread`.
- The README and the design doc say "trajectory" where they said "thread".

## 0.20.0

Rules-file format `v3`, and a makeup word. A reader on 0.19.0 or older refuses a `v3` table and a makeup naming `anyProgram`, rather than misreading either.

- **`MayFollowRedirect`** (`{"kind": "followRedirect", "to": [<https origin>, …]}`): a per-mission list of sites. A fetch whose grant follows no redirect of its own (a pattern grant or an any-address row) may follow one redirect, fetched under no sign-in, to any site of every follow-redirect row covering the trajectory, other than the fetch's own site, which an unsigned redirect may never reach. With no such row it follows none. This brings back Graph `/content` reads, which 0.18.0 stopped: each drive's download redirects to its SharePoint site. A grant that follows redirects of its own, such as a prefix grant, keeps them unchanged. The row holds is_web_request_vocabulary's `RedirectsTo`, so it can't be built with no site or one not on https, and the reader refuses both, and a site named twice in any spelling.
- **Breaking:** depends on is_web_request_vocabulary ^0.5.0, whose `RedirectsTo` carries a set of sites. Its wire form changes, so this release deploys with it, never alone.
- **Breaking:** `fetchGrantFor` also answers `redirectRows`, the follow-redirect rows that gave the fetch its redirect (empty when none did), so a record shows a redirect withdrawn when its row goes.
- **`MayFetchFromAnyAddress` and `MayMakeWebRequestsToAnyAddress`** (Nick, 3 Dec), for one person's own box where they trust the agent with everything: any address, under no sign-in, following no redirect of their own. A fetch under one still follows the sites of the follow-redirect rows covering the trajectory; a web request follows none. Neither has a sign-in column, so neither can hand a sign-in to a site the agent names. They answer only after every row naming a site, so a named site's row keeps its own redirects. `couldEverFetch` counts the fetch one, for no sign-in.
- **`TrajectoryMakeup.runningAnyProgram`**: a makeup whose `programsItMayRun` is `AnyProgram`, written as the word `"anyProgram"`.
- **Breaking:** `fetchGrantFor` and `webRequestsGrantFor` answer `(row, version, redirects)`, no longer the grant. An any-address row has no grant to give, and the row's name finds it (`rules.rowNamed(row)`).
- **Breaking:** `TrajectoryMakeup.programsItMayRun` is a sealed `ProgramsItMayRun`: `ListedPrograms(names)` or `AnyProgram`. `allowsProgram` is unchanged, and `TrajectoryMakeup.of` still takes a list.
- `RulesTableFormat.v3`. A table holding any of the three new kinds is written as `v3`, and `toJsonAs(v2)` answers null for it.
- The design doc names is_airlock_api's `AirlockWithdrewCallSettingsChoice` as the airlock's record of a `WithdrawnToStartingModel`.

## 0.19.0

- **Breaking:** depends on is_web_address_vocabulary ^0.2.0, so a program using this package must be on it too. `Origin` holds its host in the URL Standard's form, so two spellings of one site are one origin (`https://127.1` is `https://127.0.0.1`). `Origin.parse` refuses a non-decimal port, a host the standard fails, a non-ASCII domain (use its `xn--` form), a label outside `[a-z0-9_-]`, and a domain with a trailing dot. A rules table or makeup naming such an origin no longer reads.
- Moves with it to each vocabulary's release on web_address ^0.2.0: is_conversation_vocabulary ^0.5.0 (`PinnedBodyFields` is built with `pinning` or `pinningOnly`, keyed by `BodyFieldName`), is_web_request_vocabulary ^0.4.0 (which adds `RedirectsToAnyPublicSite`; nothing here grants it yet), and is_tool_definition_vocabulary ^0.10.0 (0.9.0 with model ^0.6.0).
- **Breaking:** is_program_request_vocabulary ^0.3.0 and is_model_vocabulary ^0.6.0, both on is_outcome_vocabulary ^0.2.0, which is_web_request_vocabulary ^0.4.0 needs. The makeup reads a program name with `ProgramName.parse` and refuses one it can't read as `not a program name`; the refusal no longer repeats the name it refused. The JSON is unchanged.
- The flight-rules.json format is unchanged, apart from the narrower set of origins it accepts.

## 0.18.0

- **Breaking:** `fetchGrantFor` and `webRequestsGrantFor` answer `redirects`, is_web_request_vocabulary 0.2.0's `RedirectRule`, in place of `grantedPathPrefix`. The airlock hands it to the driver in the `GrantedRequest`. It is the grant's own limit carried whole, never one cut from the request's path (https://github.com/intersyntactic/flight_rules/issues/23):
  - a `FromAddressesUnder` or `ToAddressesUnder` grant gives `RedirectsStayUnder` its own prefix;
  - a `ToOwnReplyEndpoint` grant gives `RedirectsStayUnder` the endpoint's own prefix;
  - a `FromPathsMatching` grant gives `FollowsNoRedirect`. It used to grant the read under its own path less the last segment and query, a looser limit than the pattern it had checked. Graph `/content` reads, which redirect to a signed address on SharePoint, now fail until a rule names where that redirect may go (accepted by Nick; the rule's shape is his call).
- **Breaking:** `prefixCovering` on `WhereFetchesReadFrom` and `WhereWebRequestsGo` is `redirectsFor`, answering a `RedirectRule`. `PathPattern.prefixMatching` is `matches`, answering a bool.
- Depends on is_web_request_vocabulary ^0.2.0.
- The flight-rules.json format is unchanged.

## 0.17.0

- **Breaking:** depends on checked_json ^0.5.0 and is_shapes ^0.7.0, so a program using this package must be on those too. A build gets one checked_json and one is_shapes. With is_airlock_api 0.29.0 and is_docking_station_api, the airlock moves to both together.
- Raises the other floors to the first version on checked_json 0.5 or is_shapes 0.7: is_conversation_vocabulary ^0.3.3, is_model_vocabulary ^0.5.1, is_tool_definition_vocabulary ^0.8.1.
- is_web_address_vocabulary ^0.1.4: `Origin.parse` refuses ports 0 and above 65535, and returns null for a port too big for an int, where it threw a `dart:core` FormatException that repeated the input. A grant or reply endpoint naming such a port no longer reads.
- is_program_request_vocabulary stays ^0.1.0, which has no checked_json dependency.
- No code change. The flight-rules.json format is unchanged.

## 0.16.2

- No refusal repeats what it refused. Every reader's FormatException is built by one function, `refused(field, what)`, which is never given the value or key it refused, since a message reaches logs and either could be a token. `field` is built only from this package's own key names and list positions. So an unknown key, a word that is none of its cases, an effort limit, a duplicated row, tool or query-option name, a person not on the list, a program not allowed, and an unreadable starting model are refused by where they are and what is wrong, not by what they said. A test plants a secret in each and fails if any file but `read_strictly.dart` builds a FormatException. Eight of its nine cases fail on 0.16.1.
- Tests build entry ids with `EntryId.parse`, ready for is_shapes 0.7.0 dropping `EntryId.of`.
- The flight-rules.json format is unchanged.

## 0.16.1

- `RulesVersion.crossingUnderRules`: what a version says about a person's words, from a trajectory at `at`, crossing to another mission, so `MaySendToMission` rows are enforced. The caller passes every account that okayed that exact text in the sending conversation, and a `CrossingText` saying whether a Projection drew it up. It answers a sealed `CrossingUnderRules`, each case naming its version:
  - `CrossingAllowed(row, author, met, okaysCounted)`: the first covering row whose need has happened. `okaysCounted` is every person whose okay that row counts, so the record doesn't depend on the order the okays came in.
  - `AuthorOnNoList`: the author's account is under no one on the people list.
  - `NoRowCouldLetItGo(author)`: no row could let these words go from there to that mission: none covers them, or every one that does needs an okay only the author could give.
  - `CrossingNeedsFirst(author, asks)`: rows cover it and none's need has happened; any one of `asks` would let it go. An ask is `AskOkayFromOneOf(people)`, the people on the list the row's `okayFrom` covers except the author (never empty), or `AskForProjection`. It names people, not the row's `okayFrom`, so the airlock never asks the author.
- An okay counts only from someone other than the author, under any of their accounts, even where the row's `okayFrom` covers the author. An account on no one's list okays nothing.
- `mission` is the target's mission address, never one of its threads.
- `MaySendToMission.coversCrossing`: whether a row covers a crossing's person, conversation and mission, before what it needs first.
- The flight-rules.json format is unchanged.

## 0.16.0

- **Breaking:** `choiceRowFor` is `choiceUnderRules`, and it answers a sealed `ChoiceUnderRules` in place of a nullable record: `ChoiceAllowed(row, person, version)`, or a refusal saying why, `ChooserOnNoList(version)` or `NoRowCoversChoice(person, version)`. The airlock records a refused choice as an entry of its own, so it needs to tell "this account is on no people list" from "no row covers this person's choice". Each case names the version it was decided under.
- The flight-rules.json format is unchanged.

## 0.15.0

- **Breaking:** `signInForReply` is `replyGrantFor`, and it answers a `ReplyGrant`: `to`, where the reply is sent, beside `signIn`, `row` and `version`. A caller sends to `to`, never to an endpoint of its own.
  - For a web endpoint, `to` is the endpoint passed in. The rows check only its origin, since one row covers every conversation and can't name one, so which conversation it is in still rests on the caller passing the start event's endpoint.
  - For a `RepliesThroughDriverToAddress`, `to` is built from the trajectory's own address `at.address`, not taken from the endpoint.
- **Breaking:** `MayReplyThroughDriver.coversReply` takes a non-null `TrajectoryAddress`. A trajectory with no conversation has no address to reply to, and `replyGrantFor` answers null for it before any row is asked, so a caller holding a nullable address checks it first rather than forcing it.
- The flight-rules.json format is unchanged.

## 0.14.1

- `RulesVersion.signInsCallsCouldGoAs(at)`: the sign-ins a trajectory's model calls could go as under a version, for a limit counted per sign-in. They are the starting model's, and those of the settings rows covering `at` and someone on the list. `callSettingsGrantFor` never answers one outside it.
- The flight-rules.json format is unchanged.

## 0.14.0

- **Breaking:** depends on is_conversation_vocabulary ^0.3.0, whose `ReplyEndpoint` has a third case, `RepliesThroughDriverToAddress`, and moves `origin`, `admitsAddress` and `redirectsStayUnder` onto `WebReplyEndpoint`. A program passing a reply endpoint must build it from 0.3.0.
- **Breaking:** a new row kind, `MayReplyThroughDriver(name, where, goesAs)`. A `switch` over `Rule` needs an arm for it. It lets a trajectory reply as the sign-in `goesAs` through a driver that sends to an address, such as a WhatsApp linked device, and only to the trajectory's own address.
- `signInForReply` answers for a `RepliesThroughDriverToAddress`: the first `MayReplyThroughDriver` row covering the trajectory, only when the endpoint's address is the trajectory's own `at.address`, and never as a pooled sign-in. The caller needn't check the address again. Web reply rows never cover a driver endpoint, and driver rows never cover a web one.
- `webRequestsGrantFor` lets no raw web request through under a driver endpoint: its driver sends the reply.
- **The rules-table format gains `v2`**, which holds `replyThroughDriver` rows. `v1` never holds one: `RulesTable.toJsonAs(RulesTableFormat.v1)` returns null for a table with a driver row, and a reader refuses a `v1` table carrying one, naming the row. `toJson()` writes `oldestFormatHolding`, so a table without driver rows is still written as `v1` and reads on 0.13 as before. `Rule.fromJson` requires the table's format (breaking), so no reader skips the check by leaving it out.

## 0.13.0

- **Breaking:** the rules are a live table. `RulesTable` holds the `startingModel`, the people list (is_shapes' `PersonAccounts`) and named rows: `MayChooseCallSettings`, `MaySendToMission`, `MayFetch` and `MayMakeWebRequests`, each with a `who`, `where` and `needs first` only where its kind uses them. `RulesVersion` pairs a table with the `EntryId` of the logbook entry that wrote it.
- **Breaking:** `WhatMayLeaveThisMachine` is gone. Its grants are rows, and its lookups are `RulesVersion`'s: `fetchGrantFor`, `webRequestsGrantFor`, `signInForReply` and `couldEverFetch` take the trajectory's `at`, a `TrajectoryAddress`, and each returns the row's name and the version: the grant lookups beside the grant, and `signInForReply` as `(signIn, row, version)`. `couldEverFetch` takes `pooled`, and never counts a grant of a pooled bot by name, which `fetchGrantFor` never makes.
- **Breaking:** `allowsModelCall` is replaced by `callSettingsGrantFor`, which returns a sealed `CallSettingsGrant`: `FromStartingModel`, `ChosenUnderRow` or `WithdrawnToStartingModel`, each naming the version it was decided under. `choiceRowFor` finds the row that lets a person choose settings. Every choice names an effort level: `effortChosen` is an `Effort`, never null, so no choice is silently refused for naming none.
- **Breaking:** `FlightRules` is `TrajectoryMakeup`, the part fixed at admission: `programsNetwork`, `programsItMayRun`, `programsItNeeds` and `givenTools`. It no longer holds `whatMayLeaveThisMachine` or `startingModel`, nor checks that each given tool's fetch could be let out: a tool stays given and its requests are refused. The docking station's operator command warns with `RulesVersion.couldEverFetch` instead.
- A refusal names the faulty part by its whole path, such as `rulesTable.rules[3].name`, for checked_json's reads too.
- `InMission` groups threads with is_conversation_vocabulary's `missionAddress`.
- `prefixCovering` on `WhereFetchesReadFrom` and `WhereWebRequestsGo` is public.
- Depends on is_conversation_vocabulary ^0.2.1 and is_shapes ^0.6.1.
- **The flight-rules.json format changes:** the live rules are a `RulesTable` (`format: v1`), and an admission's part is a `TrajectoryMakeup`. Ships in one infra window with the airlock and the docking station.

## 0.12.0

- **Breaking:** no longer depends on is_effects, which was broken up into vocabularies. The types in this package's API come from them:
  - `ModelSignInName` (`modelSignInsCallsMayGoOutAs`, `allowsModelCall`) and `ModelAndSignIn` (`startingModel`) from is_model_vocabulary.
  - `ProgramName` (`programsItMayRun`, `programsItNeeds`) from is_program_request_vocabulary.
  - `BotPool` (`GoesAsBotLeasedFrom`, `leasedNow`) from `package:is_sign_in_vocabulary/bot_pool.dart`. A program that passes only `leasedNow: const {}` needs no import for it.
- Depends on is_model_vocabulary ^0.5.0, is_program_request_vocabulary ^0.1.0, is_sign_in_vocabulary ^0.1.2 and is_tool_definition_vocabulary ^0.8.0.
- The flight-rules.json format is unchanged.

## 0.11.0

- **Breaking:** depends on is_conversation_vocabulary ^0.2.0, whose `ReplyEndpoint` has two cases, neither named for a service: `RepliesUnderWebAddress`, and `RepliesWithPinnedBodyFields` in place of `RepliesInSlackConversation`. A program passing a reply endpoint must build it from 0.2.0.
- `signInForReply` works for any endpoint, Slack's, WhatsApp's or a later one's, by its `origin`.
- `webRequestsGrantFor` lets no raw web request through under a `RepliesWithPinnedBodyFields` endpoint, even one to its own address, since the conversation is named in the body and these rules never read bodies. Under a `RepliesUnderWebAddress` endpoint it is decided as before.
- Depends on checked_json ^0.4.0, is_effects ^0.19.0 and is_tool_definition_vocabulary ^0.7.0.
- The flight-rules.json format is unchanged.

## 0.10.0

- **Breaking:** `ReplyEndpoint` is is_conversation_vocabulary's, which is_conversation_reply_vocabulary was merged into. A program passing one must import it from there too.
- **Breaking:** `OneActionTool`, `Fetch` and `ToolName`, which `givenTools` holds, are is_tool_definition_vocabulary's, the package is_tools_api was renamed to.
- Depends on checked_json ^0.3.0 and is_effects ^0.18.0.
- The flight-rules.json format is unchanged.

## 0.9.0

- **Breaking:** `ReplyEndpoint`, which `signInForReply` and `webRequestsGrantFor` take, is is_conversation_reply_vocabulary's, the package is_reply_vocabulary was renamed to. A program passing one from a package still on is_reply_vocabulary must move to the new name too.
- Depends on is_effects ^0.17.0, and directly on is_web_address_vocabulary and is_sign_in_vocabulary, since is_effects no longer re-exports them. Import `Origin`, `WebPath`, `PathPrefix` and `AddressPrefix` from is_web_address_vocabulary, and `SignIn` from is_sign_in_vocabulary.
- The flight-rules.json format is unchanged.

## 0.8.0

- **Breaking:** `signInForReply` takes is_reply_vocabulary's `ReplyEndpoint`, and `webRequestsGrantFor`'s `replyEndpoint` is a `ReplyEndpoint?`; both took an `AddressPrefix`. A Teams-style endpoint is `RepliesUnderWebAddress(prefix)` and is decided as before.
- A `RepliesInSlackConversation` endpoint: `signInForReply` returns the sign-in of a `ToOwnReplyEndpoint` grant naming its origin, as for any reply. `webRequestsGrantFor` lets no raw web request through under it, since Slack names the conversation in the request's body and these rules never read bodies. A Slack reply leaves only as one the airlock builds from the endpoint.
- Depends on is_reply_vocabulary ^0.2.0. The flight-rules.json format is unchanged.

## 0.7.0

- **Breaking:** `givenTools` is keyed by is_tools_api's `ToolName`, not `String`, since a `OneActionTool`'s `name` is now a `ToolName`. Look a tool up with `givenTools[ToolName.of('list_folder')]`.
- `fromJson` throws for a given tool whose name breaks `^[a-zA-Z0-9_-]{1,64}$`, since `OneActionTool.parse` now refuses it. The wire format is otherwise unchanged, so rules 0.6.x wrote with valid tool names read back as before.
- Depends on is_tools_api ^0.5.0.

## 0.6.1

- Depends on is_effects ^0.15.0. is_flight_rules uses none of what 0.15.0 changed (`Outcome`, `ModelReply`), so its own API is the same.

## 0.6.0

- **Breaking:** `FlightRules` gains a required `givenTools`: the tools a trajectory is given, as is_tools_api `OneActionTool`s written inline, keyed by name in the order the rules list them. `FlightRules.of` returns null, and `fromJson` throws, when two share a name; `fromJson` also throws for a tool `OneActionTool.parse` refuses. On the wire, `"givenTools": [<tool>…]`, each tool in the shape `OneActionTool.toJson` writes. So 0.5.0's rules are not read.
- `FlightRules.of` returns null, and `fromJson` throws, when a given tool's action is one no grant could let out: for a `Fetch`, when `couldEverFetch` is false.
- `WhatMayLeaveThisMachine.couldEverFetch(site, path, signIn)`: whether some fetch grant reaches `path` on `site` and could let it go as `signIn`, by name or as a pool's leased bot. A false answer means `fetchGrantFor` refuses that fetch whatever the leases.
- **Breaking:** a `PathPattern`'s query options are `queryOptions`, a map from `QueryOptionName` to a `QueryOptionRule.of(presence, wordsFrom)`, in place of `optionsTakingWordLists`. Each option's words are an allow-list: a read's value must be a comma-separated list of words from `wordsFrom`, not any letters. A `QueryOptionPresence.mustCarry` option makes a read without it refused, so a Graph listing can require a `$select` of chosen fields: with none, `*`, or `content.downloadUrl`, Graph hands out a link that downloads each file signed in as nobody. On the wire, a pattern is `{"path": …, "queryOptions": [{"name": …, "presence": "mayCarry" | "mustCarry", "wordsFrom": […]}]}`.
- Depends on is_tools_api ^0.4.0 and is_effects ^0.14.3, so a tool's `SignIn` and a grant's are one type.

## 0.5.0

- **Breaking:** `GrantToFetch.from` is a `WhereFetchesReadFrom`: `FromAddressesUnder(prefix)`, what an `AddressPrefix` granted before, or `FromPathsMatching.of(origin, patterns)`, only the paths one of its `PathPattern`s matches on `origin`. A pattern such as `/drives/D/items/F:/{name}:/content` spells its segments: literals, compared decoded, and `{name}`, one segment that is not empty, has no `/`, `\` or `:` once decoded and is not only dots, with an optional fixed suffix. There is no wildcard and no "any depth". A pattern names at least two segments, starts with a literal, and its query may carry only the `QueryOptionName`s it lists, each once, each with a comma-separated list of words. A read is granted under its own path less its last segment. On the wire `from` carries a `kind`: `addressesUnder` with a `prefix`, or `pathsMatching` with an `origin` and `patterns`, each `{"path": …, "optionsTakingWordLists": […]}`. So 0.4.0's rules are not read.

## 0.4.0

- **Breaking:** `sitesTheWebDriverMayReach` is split in two, so a grant to make web requests never lets a fetch through, and the reverse. `fetchesMayReach` holds `GrantToFetch(from, goesAs)`, decided by `fetchGrantFor(site, path, signIn, leasedNow:, pooled:)`. `webRequestsMayReach` holds `GrantToMakeWebRequests(to, goesAs)`, decided by `webRequestsGrantFor(site, path, signIn, leasedNow:, pooled:, replyEndpoint:)`, once for each request a tool builds. Each returns `(grant:, grantedPathPrefix:)`, the prefix being the one the request was granted under, for is_effects' `GrantedRequest.under(proposed, grantedPathPrefix)`: for a reply grant it is the endpoint's. `SiteAndSignIn` and `grantFor` are removed, and 0.3.0's rules are not read.
- `signInForReply(replyEndpoint:, leasedNow:, pooled:)`: the sign-in a reply to the trajectory's endpoint can go as, chosen the way `webRequestsGrantFor` prefers (by name before by lease, never a pooled bot by name), so the loop sending a reply and the airlock checking it can't disagree. Null when no reply grant can go as anyone.
- Every grant reaches only under an is_effects `AddressPrefix`: an origin and a `PathPrefix`, compared by canonical segments, so a path reaches under a prefix only when it goes deeper than it. `/` is the whole site, written on purpose.
- `ToOwnReplyEndpoint.of(onOneOf)`: a web-request grant to wherever replies to the event that started the trajectory go, on one of the origins named. It matches nothing for a trajectory no event started, and `of` returns null for an empty list. A fixed prefix goes in `ToAddressesUnder(prefix)`.
- **Breaking:** `FlightRules` gains two required keys: `programsItMayRun`, the programs a trajectory may run (`allowsProgram`), and `programsItNeeds`, the ones a machine must have for it to start. `FlightRules.of` returns null, and `fromJson` throws, when a needed program isn't one it may run.
- Depends on is_effects ^0.14.0.

## 0.3.0

- `GoesAsBotLeasedFrom(BotPool)`: a grant to the sign-in of whichever bot the trajectory leases from that pool, matching nothing without a lease. On the wire, `{"kind": "botLeasedFrom", "pool": …}`.
- `WhatMayLeaveThisMachine.grantFor(site, signIn, leasedNow:, pooled:)` returns the grant that allows a web request, or null, and replaces `allowsWebRequest`, which could not say which lease a decision relied on. A sign-in in `pooled` is never granted by name: only a current lease lets a trajectory go as a pooled bot.
- Depends on is_effects ^0.12.0.

## 0.2.0

- `FlightRules`: `whatMayLeaveThisMachine` and a required `startingModel` (an is_effects `ModelAndSignIn`) whose sign-in must be one model calls may go out as. A trajectory's rules copy is now a `FlightRules`.
- Depends on is_effects ^0.11.0.

## 0.1.2

- Depends on is_effects ^0.9.0.

## 0.1.1

- Depends on is_effects ^0.8.0.

## 0.1.0

- `WhatMayLeaveThisMachine`, `SiteAndSignIn`, `GoesAs`, `ProgramsNetwork`, read and written with checked_json.
