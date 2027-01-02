import 'package:checked_json/checked_json.dart';
import 'package:is_action_vocabulary/is_action_vocabulary.dart'
    show
        Action,
        AskTheModelAction,
        ChangeClosedApprovalCardAction,
        FetchAction,
        MakeWebRequestsAction,
        PostAction,
        PostApprovalCardAction,
        ReadAction,
        ReadBytesAction,
        RunAction,
        WriteAction;
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show PostShapeId;
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show ProgramName;
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart'
    show RelativePath;
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show DecidedBy, EntryId, PersonName, RuleName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';

import 'read_strictly.dart';
import 'wire_helpers.dart';

/// What let an action through.
sealed class AllowedBy {
  const AllowedBy();

  /// [raw] read back as [toJson] wrote it, refused under [field].
  static AllowedBy fromJson(JsonValue json) => _allowedByFromJson(json);

  /// This as the logbook holds it.
  Object? toJson() => _allowedByToJson(this);
}

/// What can let a program start: a row, the person, or the trajectory's
/// makeup ([AllowedByMakeup]).
sealed class AllowedRunBy extends AllowedBy {
  const AllowedRunBy();
}

/// A row of the rules, or the person: what can let through any action but
/// a model call, whose settings say what let it through.
sealed class AllowedByRowOrPerson extends AllowedBy {
  const AllowedByRowOrPerson();
}

/// The makeup recorded in the logbook entry [admission], the one that
/// admitted the trajectory, which names the programs it may start.
final class AllowedByMakeup extends AllowedRunBy {
  const AllowedByMakeup({required this.admission});

  final EntryId admission;

  @override
  bool operator ==(Object other) =>
      other is AllowedByMakeup && other.admission == admission;

  @override
  int get hashCode => admission.hashCode;
}

/// The row named [rule] of the rules version written as [rules].
final class AllowedByRow extends AllowedByRowOrPerson implements AllowedRunBy {
  const AllowedByRow(this.rule, {required this.rules});

  final RuleName rule;
  final EntryId rules;

  @override
  bool operator ==(Object other) =>
      other is AllowedByRow && other.rule == rule && other.rules == rules;

  @override
  int get hashCode => Object.hash(rule, rules);
}

/// The starting model of the rules version written as [rules]: granted by
/// whoever wrote the rules, not by a row. Only a model call is allowed by
/// it.
final class AllowedByStartingModel extends AllowedBy {
  const AllowedByStartingModel({required this.rules});

  final EntryId rules;

  @override
  bool operator ==(Object other) =>
      other is AllowedByStartingModel && other.rules == rules;

  @override
  int get hashCode => rules.hashCode;
}

/// [person] okayed it, in the flight director's entry [approval], as the
/// row [rule] of the rules version written as [rules] needed.
final class AllowedByPerson extends AllowedByRowOrPerson
    implements AllowedRunBy {
  const AllowedByPerson(
    this.person, {
    required this.approval,
    required this.rule,
    required this.rules,
  });

  final PersonName person;
  final EntryId approval;
  final RuleName rule;
  final EntryId rules;

  @override
  bool operator ==(Object other) =>
      other is AllowedByPerson &&
      other.person == person &&
      other.approval == approval &&
      other.rule == rule &&
      other.rules == rules;

  @override
  int get hashCode => Object.hash(person, approval, rule, rules);
}

/// Why an action was denied.
sealed class DenialReason {
  const DenialReason();

  /// [raw] read back as [toJson] wrote it, refused under [field].
  static DenialReason fromJson(JsonValue json) => _denialFromJson(json);

  /// This as the logbook holds it.
  Object? toJson() => _denialToJson(this);

  /// Why, in words, for the model.
  String get why;

  /// Whom it was denied by.
  DecidedBy get by => DecidedBy.rules;
}

/// No row of the rules version written as [rules] covers the action.
final class NoRowCovers extends DenialReason {
  const NoRowCovers({required this.rules});

  final EntryId rules;

  @override
  String get why => 'no rule covers it';
}

/// The row [rule], which allowed an action of this kind in the decision
/// written as [allowedBefore], no longer covers it in the rules version
/// written as [rules].
final class GrantWithdrawn extends DenialReason {
  const GrantWithdrawn(
    this.rule, {
    required this.allowedBefore,
    required this.rules,
  });

  final RuleName rule;
  final EntryId allowedBefore;
  final EntryId rules;

  @override
  String get why => 'rule ${rule.value} no longer covers it';
}

/// The trajectory has no rules version yet, so nothing is allowed.
final class NoRulesEntry extends DenialReason implements ChoiceRefusal {
  const NoRulesEntry();

  @override
  String get why => 'no rules for this trajectory yet';
}

/// The newest rules version, written as [entry], can't be read, so nothing
/// is allowed until a readable one is written.
final class UnreadableRules extends DenialReason implements ChoiceRefusal {
  const UnreadableRules({required this.entry});

  final EntryId entry;

  @override
  String get why => 'the rules can not be read';
}

/// The rules refused it for a reason none of the other cases names, such
/// as a post with nowhere granted to post to.
final class RefusedByRules extends DenialReason {
  const RefusedByRules(this.why);

  @override
  final String why;
}

/// An earlier action on the trajectory that changed [target] stopped
/// partway, in the outcome written as [previous], so it may have changed
/// [target] already. Nothing else may change [target] on this trajectory
/// until a person allows it.
final class MayHaveRunBefore extends DenialReason {
  const MayHaveRunBefore(this.target, {required this.previous});

  final WhatAnActionChanges target;

  /// The outcome that stopped partway.
  final EntryId previous;

  @override
  String get why =>
      'an earlier action on $target may have run partway, so a person must '
      'allow this one';
}

/// An allow on the trajectory, written as [allow], would change [target]
/// too and has no outcome yet. Ended by that allow's outcome, not by a
/// person: the loop can propose this again once it has one.
final class WaitsOn extends DenialReason {
  const WaitsOn(this.target, {required this.allow});

  final WhatAnActionChanges target;

  /// The allow still in flight.
  final EntryId allow;

  @override
  String get why =>
      'an earlier action on $target has not finished; propose this again '
      'once it has';
}

/// A row covers it, but needs an okay from one of [people], and none is on
/// record for it. Ended by a person's answer: the loop can propose this
/// again once it has one.
final class WaitsOnPerson extends DenialReason {
  const WaitsOnPerson._(this.people);

  /// Waiting on [people], or null when there are none.
  static WaitsOnPerson? of(Iterable<PersonName> people) {
    final set = Set<PersonName>.unmodifiable(people);
    return set.isEmpty ? null : WaitsOnPerson._(set);
  }

  /// Everyone whose okay would count. Never empty.
  final Set<PersonName> people;

  @override
  String get why =>
      'a person must okay it first; propose this again once they have';
}

/// A post refused because the trajectory's count of hops left is zero.
/// [spentAt] is the entry where the count reached zero: the first entry
/// recording 0 since the count was last above 0. A later entry that
/// inherits 0 doesn't move it, so only a person's stamp, which lifts the
/// count, can lead to a new [spentAt].
final class HopsSpent extends DenialReason {
  const HopsSpent({required this.spentAt});

  final EntryId spentAt;

  @override
  String get why =>
      'no hops left on this conversation; a person must speak before it '
      'posts again';
}

/// The rules allowed it, but what they granted can't be bound to it or
/// sent, so nothing is. Each case's [why] is fixed text that names nothing
/// from the grant, since the model is told it, except
/// [PostTakesTooManyMessages]'s and [PostTooLong]'s, which name the limit so
/// the agent can write a post that fits, and [PostDrawingTookTooLong]'s, which
/// names the time its program had.
sealed class GrantDoesNotFit extends DenialReason {
  const GrantDoesNotFit();
}

/// No model driver serves [account], the account the granted settings go
/// as. [account] is kept for the record, never told the model.
final class NoModelDriverForAccount extends GrantDoesNotFit {
  const NoModelDriverForAccount(this.account);

  final Account account;

  @override
  String get why => 'no model driver serves the account it would go as';
}

/// A granted redirect rule can't be bound to its request or fetch.
final class RedirectRuleDoesNotFit extends GrantDoesNotFit {
  const RedirectRuleDoesNotFit();

  @override
  String get why => 'a redirect rule can not be granted to its request';
}

/// A granted keep rule can't be paired with what its request or fetch
/// keeps of the body, such as only some fields of a body kept as bytes.
final class KeepRuleDoesNotFit extends GrantDoesNotFit {
  const KeepRuleDoesNotFit();

  @override
  String get why => 'a keep rule can not be granted to its request';
}

/// The connector drew the post, but what it drew doesn't fit the shape
/// the post was granted in, so it isn't sent.
final class DrawingDoesNotFitShape extends GrantDoesNotFit {
  const DrawingDoesNotFitShape();

  @override
  String get why => 'the post as drawn does not fit its granted shape';
}

/// The post would take [wouldTake] messages, and [limit] is the most it may
/// take where it was going.
final class PostTakesTooManyMessages extends GrantDoesNotFit {
  const PostTakesTooManyMessages._(this.wouldTake, this.limit);

  /// The refusal; null unless [limit] is at least 1 and [wouldTake] over it.
  static PostTakesTooManyMessages? of({
    required int wouldTake,
    required int limit,
  }) => limit < 1 || wouldTake <= limit
      ? null
      : PostTakesTooManyMessages._(wouldTake, limit);

  final int wouldTake;
  final int limit;

  @override
  String get why =>
      'the post is too long: it would take $wouldTake messages, and the '
      'limit is $limit';

  @override
  bool operator ==(Object other) =>
      other is PostTakesTooManyMessages &&
      other.wouldTake == wouldTake &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(wouldTake, limit);
}

/// The post is [length] long and its platform takes at most [limit], both in
/// the connector's own units, where a longer text can't become more messages.
final class PostTooLong extends GrantDoesNotFit {
  const PostTooLong._(this.length, this.limit);

  /// The refusal; null unless [limit] is 0 or more and [length] over it.
  static PostTooLong? of({required int length, required int limit}) =>
      limit < 0 || length <= limit ? null : PostTooLong._(length, limit);

  final int length;
  final int limit;

  @override
  String get why =>
      'the post is too long: its length is $length, and the limit is $limit, '
      'as its platform counts them';

  @override
  bool operator ==(Object other) =>
      other is PostTooLong && other.length == length && other.limit == limit;

  @override
  int get hashCode => Object.hash(length, limit);
}

/// The connector's program was still laying out the post after [limit], so it
/// was stopped. The fault is the program's, and says nothing of how long the
/// post is. [limit] is what the connector says it was: it is shown, and nothing
/// is decided by it.
final class PostDrawingTookTooLong extends GrantDoesNotFit {
  const PostDrawingTookTooLong._(this.limit);

  /// The refusal; null when [limit] is under a millisecond. Any part of one
  /// over is dropped.
  static PostDrawingTookTooLong? of(Duration limit) => limit.inMilliseconds < 1
      ? null
      : PostDrawingTookTooLong._(Duration(milliseconds: limit.inMilliseconds));

  final Duration limit;

  @override
  String get why =>
      'the program that lays out the post was too slow and was stopped, by its '
      'own account after ${limit.inMilliseconds} milliseconds; this does not '
      'mean the post is too long';

  @override
  bool operator ==(Object other) =>
      other is PostDrawingTookTooLong && other.limit == limit;

  @override
  int get hashCode => limit.hashCode;
}

/// The connector refused to draw the post because it can't draw [shape],
/// the shape the post was granted in. [shape] is kept for the record,
/// never told the model.
final class ShapeNotDrawnByConnector extends GrantDoesNotFit {
  const ShapeNotDrawnByConnector(this.shape);

  final PostShapeId shape;

  @override
  String get why => 'the connector can not draw the shape this post is in';

  @override
  bool operator ==(Object other) =>
      other is ShapeNotDrawnByConnector && other.shape == shape;

  @override
  int get hashCode => shape.hashCode;
}

/// What an action changes outside the station: what a trajectory may not
/// change again without a person once an action on it stopped partway.
sealed class WhatAnActionChanges {
  const WhatAnActionChanges();

  /// [raw] read back as [toJson] wrote it, refused under [field].
  static WhatAnActionChanges fromJson(JsonValue json) =>
      _whatAnActionChangesFromJson(json);

  /// This as the logbook holds it.
  Object? toJson() => _whatAnActionChangesToJson(this);

  /// What [action] changes, as far as the action alone says. A read and a
  /// model call change nothing. A run changes its program and, since a
  /// program can change any file, [ChangesAnything]. A post or a card changes
  /// nothing to block on: a post is never sealed, so one that posted
  /// partway never stops the next. Changing an answered card twice changes
  /// nothing more.
  static Set<WhatAnActionChanges> of(Action<Object> action) => switch (action) {
    ReadAction() ||
    ReadBytesAction() ||
    AskTheModelAction() ||
    PostAction() ||
    PostApprovalCardAction() ||
    ChangeClosedApprovalCardAction() => const {},
    WriteAction(:final file) => {ChangesFileAt(file.path)},
    RunAction(:final program) => {
      ChangesThroughProgram(program),
      const ChangesAnything(),
    },
    MakeWebRequestsAction(:final requests) => {
      for (final request in requests.requests) ChangesAtOrigin(request.origin),
    },
    FetchAction(:final fetch) => {ChangesAtOrigin(fetch.origin)},
  };

  /// Whether this, a target an earlier action may have changed, blocks a
  /// proposed action that would change [proposed]: when they're equal, when
  /// either is [ChangesAnything], or when one is [ChangesAtAnyOrigin] and
  /// the other changes at an origin.
  ///
  /// [ChangesAnything] meets every target both ways: a program's effects
  /// aren't confined, since it can change any file or open any socket, so
  /// a start overlaps every change, earlier or proposed.
  bool blocks(WhatAnActionChanges proposed) => switch ((this, proposed)) {
    (ChangesAnything(), _) || (_, ChangesAnything()) => true,
    (ChangesAtAnyOrigin(), ChangesAtAnyOrigin() || ChangesAtOrigin()) ||
    (ChangesAtOrigin(), ChangesAtAnyOrigin()) => true,
    _ => this == proposed,
  };
}

/// Anything sent to any origin, as a redirect to any public site may reach.
final class ChangesAtAnyOrigin extends WhatAnActionChanges {
  const ChangesAtAnyOrigin();

  @override
  bool operator ==(Object other) => other is ChangesAtAnyOrigin;

  @override
  int get hashCode => (ChangesAtAnyOrigin).hashCode;

  @override
  String toString() => 'any origin';
}

/// Anything at all, as a started program may change.
final class ChangesAnything extends WhatAnActionChanges {
  const ChangesAnything();

  @override
  bool operator ==(Object other) => other is ChangesAnything;

  @override
  int get hashCode => (ChangesAnything).hashCode;

  @override
  String toString() => 'anything';
}

/// Anything sent to [origin]: a GET is not assumed safe to repeat.
final class ChangesAtOrigin extends WhatAnActionChanges {
  const ChangesAtOrigin(this.origin);

  final Origin origin;

  @override
  bool operator ==(Object other) =>
      other is ChangesAtOrigin && other.origin == origin;

  @override
  int get hashCode => origin.hashCode;

  @override
  String toString() => origin.value.toString();
}

/// Whatever starting [program] changes.
final class ChangesThroughProgram extends WhatAnActionChanges {
  const ChangesThroughProgram(this.program);

  final ProgramName program;

  @override
  bool operator ==(Object other) =>
      other is ChangesThroughProgram && other.program == program;

  @override
  int get hashCode => program.hashCode;

  @override
  String toString() => program.value;
}

/// The file at [path], compared by its normal form, which [RelativePath]
/// keeps, so two spellings of one path are one target. A link to it under
/// another path is another target.
final class ChangesFileAt extends WhatAnActionChanges {
  const ChangesFileAt(this.path);

  final RelativePath path;

  @override
  bool operator ==(Object other) =>
      other is ChangesFileAt && other.path == path;

  @override
  int get hashCode => path.hashCode;

  @override
  String toString() => path.value;
}

/// [person] refused it, in the flight director's entry [approval].
final class RefusedByPerson extends DenialReason {
  const RefusedByPerson(
    this.person, {
    required this.approval,
    required this.why,
  });

  final PersonName person;
  final EntryId approval;

  @override
  final String why;

  @override
  DecidedBy get by => DecidedBy.person;
}

/// Why the flight director refused a settings choice: [ChooserIsOnNoList],
/// [NoRowLetsPersonChoose], or, as for any action, [NoRulesEntry] or
/// [UnreadableRules].
sealed class ChoiceRefusal {
  const ChoiceRefusal();

  /// [raw] read back as [toJson] wrote it, refused under [field].
  static ChoiceRefusal fromJson(JsonValue json) => _choiceRefusalFromJson(json);

  /// This as the logbook holds it.
  Object? toJson() => _choiceRefusalToJson(this);

  /// Why, in words, for the person.
  String get why;
}

/// The account that chose resolves to no one on the people list of the
/// rules version written as [rules].
final class ChooserIsOnNoList extends ChoiceRefusal {
  const ChooserIsOnNoList({required this.rules});

  final EntryId rules;

  @override
  String get why => 'the account that chose is not on the people list';
}

/// No row of the rules version written as [rules] lets [person] choose
/// these settings at this effort.
final class NoRowLetsPersonChoose extends ChoiceRefusal {
  const NoRowLetsPersonChoose(this.person, {required this.rules});

  final PersonName person;
  final EntryId rules;

  @override
  String get why => 'no rule lets ${person.value} choose these settings';
}

/// One of the two texts a model request written in pieces names.
enum TextOfModelRequest { systemPrompt, request }

/// A model call refused because an entry it names, [entry], is not as
/// named. It names ids only, never what an entry holds.
sealed class ModelRequestNotAsNamed extends DenialReason {
  const ModelRequestNotAsNamed();

  /// The request or piece entry that failed.
  EntryId get entry;
}

/// [entry] is not in the logbook, or not on the call's trajectory.
final class ModelRequestEntryMissing extends ModelRequestNotAsNamed {
  const ModelRequestEntryMissing(this.entry);

  @override
  final EntryId entry;

  @override
  String get why => 'an entry the model request names is missing';
}

/// [entry] is not of the kind the model request needs there.
final class ModelRequestEntryOfWrongKind extends ModelRequestNotAsNamed {
  const ModelRequestEntryOfWrongKind(this.entry);

  @override
  final EntryId entry;

  @override
  String get why => 'an entry the model request names is not of its kind';
}

/// [entry] is of its kind, but its body can't be read as one.
final class ModelRequestEntryUnreadable extends ModelRequestNotAsNamed {
  const ModelRequestEntryUnreadable(this.entry);

  @override
  final EntryId entry;

  @override
  String get why => 'an entry the model request names can not be read';
}

/// The [text] that the request entry [entry] names doesn't join, from its
/// pieces, to the sha256 it names.
final class ModelRequestTextDoesNotMatchHash extends ModelRequestNotAsNamed {
  const ModelRequestTextDoesNotMatchHash(this.entry, this.text);

  @override
  final EntryId entry;

  final TextOfModelRequest text;

  @override
  String get why => 'a model request text does not match its hash';
}

/// [by] as the logbook holds it: a bare word for a case that carries
/// nothing, a one-key object for one that carries a value.
Object? _allowedByToJson(AllowedBy by) => switch (by) {
  AllowedByRow(:final rule, :final rules) => {
    'row': {'rule': rule.value, 'rules': rules.hex},
  },
  AllowedByStartingModel(:final rules) => {
    'startingModel': {'rules': rules.hex},
  },
  AllowedByMakeup(:final admission) => {
    'makeup': {'admission': admission.hex},
  },
  AllowedByPerson(:final person, :final approval, :final rule, :final rules) =>
    {
      'person': {
        'person': person.value,
        'approval': approval.hex,
        'rule': rule.value,
        'rules': rules.hex,
      },
    },
};

/// [reason] as the logbook holds it, as [_allowedByToJson] writes a case.
Object? _denialToJson(DenialReason reason) => switch (reason) {
  NoRowCovers(:final rules) => {
    'noRowCovers': {'rules': rules.hex},
  },
  GrantWithdrawn(:final rule, :final allowedBefore, :final rules) => {
    'grantWithdrawn': {
      'rule': rule.value,
      'allowedBefore': allowedBefore.hex,
      'rules': rules.hex,
    },
  },
  NoRulesEntry() => 'noRulesEntry',
  UnreadableRules(:final entry) => {
    'unreadableRules': {'entry': entry.hex},
  },
  MayHaveRunBefore(:final target, :final previous) => {
    'mayHaveRunBefore': {
      'target': _whatAnActionChangesToJson(target),
      'previous': previous.hex,
    },
  },
  WaitsOn(:final target, :final allow) => {
    'waitsOn': {
      'target': _whatAnActionChangesToJson(target),
      'allow': allow.hex,
    },
  },
  HopsSpent(:final spentAt) => {
    'hopsSpent': {'spentAt': spentAt.hex},
  },
  ModelRequestEntryMissing(:final entry) => {
    'modelRequestEntryMissing': {'entry': entry.hex},
  },
  ModelRequestEntryOfWrongKind(:final entry) => {
    'modelRequestEntryOfWrongKind': {'entry': entry.hex},
  },
  ModelRequestEntryUnreadable(:final entry) => {
    'modelRequestEntryUnreadable': {'entry': entry.hex},
  },
  ModelRequestTextDoesNotMatchHash(:final entry, :final text) => {
    'modelRequestTextDoesNotMatchHash': {'entry': entry.hex, 'text': text.name},
  },
  NoModelDriverForAccount(:final account) => {
    'noModelDriverForAccount': {'account': account.name},
  },
  RedirectRuleDoesNotFit() => 'redirectRuleDoesNotFit',
  KeepRuleDoesNotFit() => 'keepRuleDoesNotFit',
  DrawingDoesNotFitShape() => 'drawingDoesNotFitShape',
  PostTakesTooManyMessages(:final wouldTake, :final limit) => {
    'postTakesTooManyMessages': {'wouldTake': wouldTake, 'limit': limit},
  },
  PostTooLong(:final length, :final limit) => {
    'postTooLong': {'length': length, 'limit': limit},
  },
  PostDrawingTookTooLong(:final limit) => {
    'postDrawingTookTooLong': {'limitInMilliseconds': limit.inMilliseconds},
  },
  ShapeNotDrawnByConnector(:final shape) => {
    'shapeNotDrawnByConnector': {'shape': shape.hex},
  },
  RefusedByRules(:final why) => {'refusedByRules': why},
  RefusedByPerson(:final person, :final approval, :final why) => {
    'refusedByPerson': {
      'person': person.value,
      'approval': approval.hex,
      'why': why,
    },
  },
  WaitsOnPerson(:final people) => {
    'waitsOnPerson': {
      'people': [for (final person in people) person.value],
    },
  },
};

/// [target] as a bare word for a case that carries nothing, or a one-key
/// object naming its case.
Object? _whatAnActionChangesToJson(WhatAnActionChanges target) =>
    switch (target) {
      ChangesAtOrigin(:final origin) => {'origin': encodeOrigin(origin)},
      ChangesThroughProgram(:final program) => {'program': program.value},
      ChangesFileAt(:final path) => {'file': path.toJson()},
      ChangesAtAnyOrigin() => 'anyOrigin',
      ChangesAnything() => 'anything',
    };

/// [reason] as the logbook holds it: a bare word, or one key naming its
/// case.
Object? _choiceRefusalToJson(ChoiceRefusal reason) => switch (reason) {
  ChooserIsOnNoList(:final rules) => {
    'chooserIsOnNoList': {'rules': rules.hex},
  },
  NoRowLetsPersonChoose(:final person, :final rules) => {
    'noRowLetsPersonChoose': {'person': person.value, 'rules': rules.hex},
  },
  NoRulesEntry() => 'noRulesEntry',
  UnreadableRules(:final entry) => {
    'unreadableRules': {'entry': entry.hex},
  },
};

/// [json] read back as [_choiceRefusalToJson] wrote it.
ChoiceRefusal _choiceRefusalFromJson(JsonValue json) =>
    switch (wireCase(json, _ChoiceRefusalCase.values)) {
      (_ChoiceRefusalCase.noRulesEntry, _) => const NoRulesEntry(),
      (_ChoiceRefusalCase.chooserIsOnNoList, final named) => named.decoded(
        'chooserIsOnNoList',
        (body) {
          exactly(body, const [.constant('rules')]);
          return ChooserIsOnNoList(rules: _entryId(body.value('rules')));
        },
      ),
      (_ChoiceRefusalCase.noRowLetsPersonChoose, final named) => named.decoded(
        'noRowLetsPersonChoose',
        (body) {
          exactly(body, const [.constant('person'), .constant('rules')]);
          return NoRowLetsPersonChoose(
            _person(body.value('person')),
            rules: _entryId(body.value('rules')),
          );
        },
      ),
      (_ChoiceRefusalCase.unreadableRules, final named) => named.decoded(
        'unreadableRules',
        _unreadableRules,
      ),
    };

/// The body of an `unreadableRules` case.
UnreadableRules _unreadableRules(JsonObject body) {
  exactly(body, const [.constant('entry')]);
  return UnreadableRules(entry: _entryId(body.value('entry')));
}

/// The cases [_choiceRefusalFromJson] reads.
enum _ChoiceRefusalCase implements WireCase {
  noRulesEntry(.constant('noRulesEntry')),
  chooserIsOnNoList(),
  noRowLetsPersonChoose(),
  unreadableRules();

  const _ChoiceRefusalCase([this.bareWord]);

  @override
  final VouchedText? bareWord;
}

/// [call] as the logbook holds it: one key naming its case.

/// The cases [_allowedByFromJson] reads.
enum _AllowedByCase implements WireCase {
  person(),
  row(),
  startingModel(),
  makeup();

  @override
  VouchedText? get bareWord => null;
}

/// [json] read back as `_allowedByToJson` wrote it.
AllowedBy _allowedByFromJson(JsonValue json) =>
    switch (wireCase(json, _AllowedByCase.values)) {
      (_AllowedByCase.person, final named) => named.decoded('person', (body) {
        exactly(body, const [
          .constant('person'),
          .constant('approval'),
          .constant('rule'),
          .constant('rules'),
        ]);
        return AllowedByPerson(
          _person(body.value('person')),
          approval: _entryId(body.value('approval')),
          rule: _ruleName(body.value('rule')),
          rules: _entryId(body.value('rules')),
        );
      }),
      (_AllowedByCase.row, final named) => named.decoded('row', (body) {
        exactly(body, const [.constant('rule'), .constant('rules')]);
        return AllowedByRow(
          _ruleName(body.value('rule')),
          rules: _entryId(body.value('rules')),
        );
      }),
      (_AllowedByCase.startingModel, final named) => named.decoded(
        'startingModel',
        (body) {
          exactly(body, const [.constant('rules')]);
          return AllowedByStartingModel(rules: _entryId(body.value('rules')));
        },
      ),
      (_AllowedByCase.makeup, final named) => named.decoded('makeup', (body) {
        exactly(body, const [.constant('admission')]);
        return AllowedByMakeup(admission: _entryId(body.value('admission')));
      }),
    };

/// [json] read back as `_denialToJson` wrote it.
DenialReason _denialFromJson(JsonValue json) => switch (wireCase(
  json,
  _DenialCase.values,
)) {
  (_DenialCase.noRulesEntry, _) => const NoRulesEntry(),
  (_DenialCase.redirectRuleDoesNotFit, _) => const RedirectRuleDoesNotFit(),
  (_DenialCase.keepRuleDoesNotFit, _) => const KeepRuleDoesNotFit(),
  (_DenialCase.drawingDoesNotFitShape, _) => const DrawingDoesNotFitShape(),
  (_DenialCase.postTakesTooManyMessages, final named) => named.decoded(
    'postTakesTooManyMessages',
    (body) {
      exactly(body, const [.constant('wouldTake'), .constant('limit')]);
      return PostTakesTooManyMessages.of(
            wouldTake: body.integer('wouldTake'),
            limit: body.integer('limit'),
          ) ??
          (throw JsonFieldException.at(
            body.path,
            const WantedPhrase('a limit of at least 1 and a count over it'),
          ));
    },
  ),
  (_DenialCase.postTooLong, final named) => named.decoded('postTooLong', (
    body,
  ) {
    exactly(body, const [.constant('length'), .constant('limit')]);
    return PostTooLong.of(
          length: body.integer('length'),
          limit: body.integer('limit'),
        ) ??
        (throw JsonFieldException.at(
          body.path,
          const WantedPhrase('a limit of 0 or more and a length over it'),
        ));
  }),
  (_DenialCase.postDrawingTookTooLong, final named) => named.decoded(
    'postDrawingTookTooLong',
    (body) {
      exactly(body, const [.constant('limitInMilliseconds')]);
      return PostDrawingTookTooLong.of(
            Duration(milliseconds: body.integer('limitInMilliseconds')),
          ) ??
          (throw JsonFieldException.at(
            body.path,
            const WantedPhrase('a limit of at least 1 millisecond'),
          ));
    },
  ),
  (_DenialCase.shapeNotDrawnByConnector, final named) => named.decoded(
    'shapeNotDrawnByConnector',
    (body) {
      exactly(body, const [.constant('shape')]);
      return ShapeNotDrawnByConnector(
        body.parsed(
          'shape',
          PostShapeId.parse,
          const WantedPhrase('a post shape id'),
        ),
      );
    },
  ),
  (_DenialCase.noModelDriverForAccount, final named) => named.decoded(
    'noModelDriverForAccount',
    (body) {
      exactly(body, const [.constant('account')]);
      return NoModelDriverForAccount(
        body.parsed('account', Account.parse, const WantedPhrase('an account')),
      );
    },
  ),
  (_DenialCase.noRowCovers, final named) => named.decoded('noRowCovers', (
    body,
  ) {
    exactly(body, const [.constant('rules')]);
    return NoRowCovers(rules: _entryId(body.value('rules')));
  }),
  (_DenialCase.grantWithdrawn, final named) => named.decoded('grantWithdrawn', (
    body,
  ) {
    exactly(body, const [
      .constant('rule'),
      .constant('allowedBefore'),
      .constant('rules'),
    ]);
    return GrantWithdrawn(
      _ruleName(body.value('rule')),
      allowedBefore: _entryId(body.value('allowedBefore')),
      rules: _entryId(body.value('rules')),
    );
  }),
  (_DenialCase.unreadableRules, final named) => named.decoded(
    'unreadableRules',
    _unreadableRules,
  ),
  (_DenialCase.mayHaveRunBefore, final named) => named.decoded(
    'mayHaveRunBefore',
    (body) {
      exactly(body, const [.constant('target'), .constant('previous')]);
      return MayHaveRunBefore(
        _whatAnActionChangesFromJson(body.value('target')),
        previous: _entryId(body.value('previous')),
      );
    },
  ),
  (_DenialCase.waitsOn, final named) => named.decoded('waitsOn', (body) {
    exactly(body, const [.constant('target'), .constant('allow')]);
    return WaitsOn(
      _whatAnActionChangesFromJson(body.value('target')),
      allow: _entryId(body.value('allow')),
    );
  }),
  (_DenialCase.hopsSpent, final named) => named.decoded('hopsSpent', (body) {
    exactly(body, const [.constant('spentAt')]);
    return HopsSpent(spentAt: _entryId(body.value('spentAt')));
  }),
  (_DenialCase.modelRequestEntryMissing, final named) =>
    ModelRequestEntryMissing(
      named.decoded('modelRequestEntryMissing', _modelRequestEntry),
    ),
  (_DenialCase.modelRequestEntryOfWrongKind, final named) =>
    ModelRequestEntryOfWrongKind(
      named.decoded('modelRequestEntryOfWrongKind', _modelRequestEntry),
    ),
  (_DenialCase.modelRequestEntryUnreadable, final named) =>
    ModelRequestEntryUnreadable(
      named.decoded('modelRequestEntryUnreadable', _modelRequestEntry),
    ),
  (_DenialCase.modelRequestTextDoesNotMatchHash, final named) => named.decoded(
    'modelRequestTextDoesNotMatchHash',
    (body) {
      exactly(body, const [.constant('entry'), .constant('text')]);
      return ModelRequestTextDoesNotMatchHash(
        _entryId(body.value('entry')),
        body.oneOf('text', TextOfModelRequest.values, (text) => text.name),
      );
    },
  ),
  (_DenialCase.refusedByRules, final named) => RefusedByRules(
    named.string('refusedByRules'),
  ),
  (_DenialCase.refusedByPerson, final named) => named.decoded(
    'refusedByPerson',
    (body) {
      exactly(body, const [
        .constant('person'),
        .constant('approval'),
        .constant('why'),
      ]);
      return RefusedByPerson(
        _person(body.value('person')),
        approval: _entryId(body.value('approval')),
        why: body.string('why'),
      );
    },
  ),
  (_DenialCase.waitsOnPerson, final named) => named.decoded('waitsOnPerson', (
    body,
  ) {
    exactly(body, const [.constant('people')]);
    final names = body.value('people').asList();
    final waits = WaitsOnPerson.of(names.map(_person));
    if (waits == null || waits.people.length != names.length) {
      throw JsonFieldException.at(
        names.path,
        const WantedPhrase('one or more people, each once'),
      );
    }
    return waits;
  }),
};

/// The `entry` of a model request refusal's [body].
EntryId _modelRequestEntry(JsonObject body) {
  exactly(body, const [.constant('entry')]);
  return _entryId(body.value('entry'));
}

/// The cases [_denialFromJson] reads.
enum _DenialCase implements WireCase {
  noRulesEntry(.constant('noRulesEntry')),
  redirectRuleDoesNotFit(.constant('redirectRuleDoesNotFit')),
  keepRuleDoesNotFit(.constant('keepRuleDoesNotFit')),
  drawingDoesNotFitShape(.constant('drawingDoesNotFitShape')),
  postTakesTooManyMessages(),
  postTooLong(),
  postDrawingTookTooLong(),
  shapeNotDrawnByConnector(),
  noModelDriverForAccount(),
  noRowCovers(),
  grantWithdrawn(),
  unreadableRules(),
  mayHaveRunBefore(),
  waitsOn(),
  hopsSpent(),
  modelRequestEntryMissing(),
  modelRequestEntryOfWrongKind(),
  modelRequestEntryUnreadable(),
  modelRequestTextDoesNotMatchHash(),
  refusedByRules(),
  refusedByPerson(),
  waitsOnPerson();

  const _DenialCase([this.bareWord]);

  @override
  final VouchedText? bareWord;
}

/// [json] read back as `_whatAnActionChangesToJson` wrote it.
WhatAnActionChanges _whatAnActionChangesFromJson(JsonValue json) =>
    switch (wireCase(json, _WhatAnActionChangesCase.values)) {
      (_WhatAnActionChangesCase.anyOrigin, _) => const ChangesAtAnyOrigin(),
      (_WhatAnActionChangesCase.anything, _) => const ChangesAnything(),
      (_WhatAnActionChangesCase.origin, final named) => ChangesAtOrigin(
        decodeOrigin(named.value('origin')),
      ),
      (_WhatAnActionChangesCase.program, final named) => ChangesThroughProgram(
        named.parsed(
          'program',
          ProgramName.parse,
          const WantedPhrase('a program name'),
        ),
      ),
      (_WhatAnActionChangesCase.file, final named) => ChangesFileAt(
        named.parsed(
          'file',
          RelativePath.parse,
          const WantedPhrase(
            'a normalised relative path with no NUL, lone surrogate or '
            'noncharacter',
          ),
        ),
      ),
    };

/// The cases [_whatAnActionChangesFromJson] reads.
enum _WhatAnActionChangesCase implements WireCase {
  anyOrigin(.constant('anyOrigin')),
  anything(.constant('anything')),
  origin(),
  program(),
  file();

  const _WhatAnActionChangesCase([this.bareWord]);

  @override
  final VouchedText? bareWord;
}

EntryId _entryId(JsonValue json) =>
    json.asParsed(EntryId.parse, const WantedPhrase('an entry id'));

RuleName _ruleName(JsonValue json) =>
    json.asParsed(RuleName.parse, const WantedPhrase('a rule name'));

PersonName _person(JsonValue json) =>
    json.asParsed(PersonName.parse, const WantedPhrase("a person's name"));
