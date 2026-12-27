import 'package:is_action_vocabulary/is_action_vocabulary.dart'
    show
        Action,
        AskTheModelAction,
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
  static AllowedBy fromJson(Object? raw, String field) =>
      _allowedByFromJson(raw, field);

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
/// it, through its [CallSettingsGranted].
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
  static DenialReason fromJson(Object? raw, String field) =>
      _denialFromJson(raw, field);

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
/// [PostTooLongForShape]'s, which names the shape's limits so the agent
/// can write a post that fits.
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

/// The connector refused to draw the post because it is too long for its
/// granted shape: at most [maxMessages] messages, each holding at most
/// [maxUnitsPerMessage] units of text. Units are counted after the shape's
/// escape table has run, so one character it escapes counts as the length
/// of its replacement.
final class PostTooLongForShape extends GrantDoesNotFit {
  const PostTooLongForShape._(this.maxMessages, this.maxUnitsPerMessage);

  /// The refusal; null unless both limits are at least 1.
  static PostTooLongForShape? of({
    required int maxMessages,
    required int maxUnitsPerMessage,
  }) => maxMessages < 1 || maxUnitsPerMessage < 1
      ? null
      : PostTooLongForShape._(maxMessages, maxUnitsPerMessage);

  final int maxMessages;
  final int maxUnitsPerMessage;

  @override
  String get why =>
      'the post is too long: it may be at most $maxMessages messages of '
      'at most $maxUnitsPerMessage units each, counted after the platform '
      'escapes the text, so a character such as & can count as several';

  @override
  bool operator ==(Object other) =>
      other is PostTooLongForShape &&
      other.maxMessages == maxMessages &&
      other.maxUnitsPerMessage == maxUnitsPerMessage;

  @override
  int get hashCode => Object.hash(maxMessages, maxUnitsPerMessage);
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
  static WhatAnActionChanges fromJson(Object? raw, String field) =>
      _whatAnActionChangesFromJson(raw, field);

  /// This as the logbook holds it.
  Object? toJson() => _whatAnActionChangesToJson(this);

  /// What [action] changes, as far as the action alone says. A read and a
  /// model call change nothing. A run changes its program and, since a
  /// program can change any file, [ChangesAnything]. A post or a card changes
  /// nothing to block on: a post is never sealed, so one that posted
  /// partway never stops the next.
  static Set<WhatAnActionChanges> of(Action<Object> action) => switch (action) {
    ReadAction() ||
    ReadBytesAction() ||
    AskTheModelAction() ||
    PostAction() ||
    PostApprovalCardAction() => const {},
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

/// Why the airlock refused a settings choice: [ChooserIsOnNoList],
/// [NoRowLetsPersonChoose], or, as for any action, [NoRulesEntry] or
/// [UnreadableRules].
sealed class ChoiceRefusal {
  const ChoiceRefusal();

  /// [raw] read back as [toJson] wrote it, refused under [field].
  static ChoiceRefusal fromJson(Object? raw, String field) =>
      _choiceRefusalFromJson(raw, field);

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

/// One of the two texts a [ModelRequestFromPieces] names.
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
  PostTooLongForShape(:final maxMessages, :final maxUnitsPerMessage) => {
    'postTooLongForShape': {
      'maxMessages': maxMessages,
      'maxUnitsPerMessage': maxUnitsPerMessage,
    },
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

/// [raw] read back as [_choiceRefusalToJson] wrote it.
ChoiceRefusal _choiceRefusalFromJson(Object? raw, String field) =>
    switch (soleCase(raw, field, _ChoiceRefusalCase.values)) {
      (_ChoiceRefusalCase.noRulesEntry, _) => const NoRulesEntry(),
      (_ChoiceRefusalCase.chooserIsOnNoList, final body) => atField(
        '$field.chooserIsOnNoList',
        () {
          final at = '$field.chooserIsOnNoList';
          final json = objectAt(at, body);
          exactlyKeys(at, json, const {'rules'});
          return ChooserIsOnNoList(
            rules: _entryId(json.string('rules'), '$at.rules'),
          );
        },
      ),
      (_ChoiceRefusalCase.noRowLetsPersonChoose, final body) => atField(
        '$field.noRowLetsPersonChoose',
        () {
          final at = '$field.noRowLetsPersonChoose';
          final json = objectAt(at, body);
          exactlyKeys(at, json, const {'person', 'rules'});
          return NoRowLetsPersonChoose(
            PersonName.parse(json.string('person')) ??
                (throw refused('$at.person', 'not a person')),
            rules: _entryId(json.string('rules'), '$at.rules'),
          );
        },
      ),
      (_ChoiceRefusalCase.unreadableRules, final body) => atField(
        '$field.unreadableRules',
        () {
          final at = '$field.unreadableRules';
          final json = objectAt(at, body);
          exactlyKeys(at, json, const {'entry'});
          return UnreadableRules(
            entry: _entryId(json.string('entry'), '$at.entry'),
          );
        },
      ),
    };

/// The cases [_choiceRefusalFromJson] reads.
enum _ChoiceRefusalCase implements WireCase {
  noRulesEntry(bare: true),
  chooserIsOnNoList(),
  noRowLetsPersonChoose(),
  unreadableRules();

  const _ChoiceRefusalCase({this.bare = false});

  @override
  final bool bare;
}

/// [call] as the logbook holds it: one key naming its case.

/// The cases [_allowedByFromJson] reads.
enum _AllowedByCase implements WireCase {
  person(),
  row(),
  startingModel(),
  makeup();

  @override
  bool get bare => false;
}

/// [raw] read back as `_allowedByToJson` wrote it.
AllowedBy _allowedByFromJson(Object? raw, String field) => switch (soleCase(
  raw,
  field,
  _AllowedByCase.values,
)) {
  (_AllowedByCase.person, final body) => atField('$field.person', () {
    final at = '$field.person';
    final json = objectAt(at, body);
    exactlyKeys(at, json, const {'person', 'approval', 'rule', 'rules'});
    return AllowedByPerson(
      _person(json.string('person'), '$at.person'),
      approval: _entryId(json.string('approval'), '$at.approval'),
      rule: _ruleName(json.string('rule'), '$at.rule'),
      rules: _entryId(json.string('rules'), '$at.rules'),
    );
  }),
  (_AllowedByCase.row, final body) => atField('$field.row', () {
    final json = objectAt('$field.row', body);
    exactlyKeys('$field.row', json, const {'rule', 'rules'});
    return AllowedByRow(
      _ruleName(json.string('rule'), '$field.row.rule'),
      rules: _entryId(json.string('rules'), '$field.row.rules'),
    );
  }),
  (_AllowedByCase.startingModel, final body) => atField(
    '$field.startingModel',
    () {
      final json = objectAt('$field.startingModel', body);
      exactlyKeys('$field.startingModel', json, const {'rules'});
      return AllowedByStartingModel(
        rules: _entryId(json.string('rules'), '$field.startingModel.rules'),
      );
    },
  ),
  (_AllowedByCase.makeup, final body) => atField('$field.makeup', () {
    final json = objectAt('$field.makeup', body);
    exactlyKeys('$field.makeup', json, const {'admission'});
    return AllowedByMakeup(
      admission: _entryId(json.string('admission'), '$field.makeup.admission'),
    );
  }),
};

/// [raw] read back as `_denialToJson` wrote it.
DenialReason _denialFromJson(Object? raw, String field) => switch (soleCase(
  raw,
  field,
  _DenialCase.values,
)) {
  (_DenialCase.noRulesEntry, _) => const NoRulesEntry(),
  (_DenialCase.redirectRuleDoesNotFit, _) => const RedirectRuleDoesNotFit(),
  (_DenialCase.keepRuleDoesNotFit, _) => const KeepRuleDoesNotFit(),
  (_DenialCase.drawingDoesNotFitShape, _) => const DrawingDoesNotFitShape(),
  (_DenialCase.postTooLongForShape, final body) => atField(
    '$field.postTooLongForShape',
    () {
      final at = '$field.postTooLongForShape';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'maxMessages', 'maxUnitsPerMessage'});
      return PostTooLongForShape.of(
            maxMessages: json.integer('maxMessages'),
            maxUnitsPerMessage: json.integer('maxUnitsPerMessage'),
          ) ??
          (throw refused(at, 'a limit is below 1'));
    },
  ),
  (_DenialCase.shapeNotDrawnByConnector, final body) => atField(
    '$field.shapeNotDrawnByConnector',
    () {
      final at = '$field.shapeNotDrawnByConnector';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'shape'});
      return ShapeNotDrawnByConnector(
        PostShapeId.parse(json.string('shape')) ??
            (throw refused('$at.shape', 'not a post shape id')),
      );
    },
  ),
  (_DenialCase.noModelDriverForAccount, final body) => atField(
    '$field.noModelDriverForAccount',
    () {
      final at = '$field.noModelDriverForAccount';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'account'});
      return NoModelDriverForAccount(
        Account.parse(json.string('account')) ??
            (throw refused('$at.account', 'not an account')),
      );
    },
  ),
  (_DenialCase.noRowCovers, final body) => atField('$field.noRowCovers', () {
    final json = objectAt('$field.noRowCovers', body);
    exactlyKeys('$field.noRowCovers', json, const {'rules'});
    return NoRowCovers(
      rules: _entryId(json.string('rules'), '$field.noRowCovers.rules'),
    );
  }),
  (_DenialCase.grantWithdrawn, final body) => atField(
    '$field.grantWithdrawn',
    () {
      final at = '$field.grantWithdrawn';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'rule', 'allowedBefore', 'rules'});
      return GrantWithdrawn(
        _ruleName(json.string('rule'), '$at.rule'),
        allowedBefore: _entryId(
          json.string('allowedBefore'),
          '$at.allowedBefore',
        ),
        rules: _entryId(json.string('rules'), '$at.rules'),
      );
    },
  ),
  (_DenialCase.unreadableRules, final body) => atField(
    '$field.unreadableRules',
    () {
      final json = objectAt('$field.unreadableRules', body);
      exactlyKeys('$field.unreadableRules', json, const {'entry'});
      return UnreadableRules(
        entry: _entryId(json.string('entry'), '$field.unreadableRules.entry'),
      );
    },
  ),
  (_DenialCase.mayHaveRunBefore, final body) => atField(
    '$field.mayHaveRunBefore',
    () {
      final at = '$field.mayHaveRunBefore';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'target', 'previous'});
      return MayHaveRunBefore(
        _whatAnActionChangesFromJson(json.raw('target'), '$at.target'),
        previous: _entryId(json.string('previous'), '$at.previous'),
      );
    },
  ),
  (_DenialCase.waitsOn, final body) => atField('$field.waitsOn', () {
    final at = '$field.waitsOn';
    final json = objectAt(at, body);
    exactlyKeys(at, json, const {'target', 'allow'});
    return WaitsOn(
      _whatAnActionChangesFromJson(json.raw('target'), '$at.target'),
      allow: _entryId(json.string('allow'), '$at.allow'),
    );
  }),
  (_DenialCase.hopsSpent, final body) => atField('$field.hopsSpent', () {
    final json = objectAt('$field.hopsSpent', body);
    exactlyKeys('$field.hopsSpent', json, const {'spentAt'});
    return HopsSpent(
      spentAt: _entryId(json.string('spentAt'), '$field.hopsSpent.spentAt'),
    );
  }),
  (_DenialCase.modelRequestEntryMissing, final body) =>
    ModelRequestEntryMissing(
      _modelRequestEntry(body, '$field.modelRequestEntryMissing'),
    ),
  (_DenialCase.modelRequestEntryOfWrongKind, final body) =>
    ModelRequestEntryOfWrongKind(
      _modelRequestEntry(body, '$field.modelRequestEntryOfWrongKind'),
    ),
  (_DenialCase.modelRequestEntryUnreadable, final body) =>
    ModelRequestEntryUnreadable(
      _modelRequestEntry(body, '$field.modelRequestEntryUnreadable'),
    ),
  (_DenialCase.modelRequestTextDoesNotMatchHash, final body) => atField(
    '$field.modelRequestTextDoesNotMatchHash',
    () {
      final at = '$field.modelRequestTextDoesNotMatchHash';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'entry', 'text'});
      return ModelRequestTextDoesNotMatchHash(
        _entryId(json.string('entry'), '$at.entry'),
        TextOfModelRequest.values.asNameMap()[json.string('text')] ??
            (throw refused('$at.text', 'not a text of a model request')),
      );
    },
  ),
  (_DenialCase.refusedByRules, final String why) => RefusedByRules(why),
  (_DenialCase.refusedByRules, _) => throw refused(
    field,
    'its words are not a string',
  ),
  (_DenialCase.refusedByPerson, final body) => atField(
    '$field.refusedByPerson',
    () {
      final at = '$field.refusedByPerson';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'person', 'approval', 'why'});
      return RefusedByPerson(
        _person(json.string('person'), '$at.person'),
        approval: _entryId(json.string('approval'), '$at.approval'),
        why: json.string('why'),
      );
    },
  ),
  (_DenialCase.waitsOnPerson, final body) => atField(
    '$field.waitsOnPerson',
    () {
      final at = '$field.waitsOnPerson';
      final json = objectAt(at, body);
      exactlyKeys(at, json, const {'people'});
      final names = json.strings('people');
      final waits = WaitsOnPerson.of([
        for (final name in names) _person(name, '$at.people'),
      ]);
      if (waits == null || waits.people.length != names.length) {
        throw refused('$at.people', 'not one or more people, each once');
      }
      return waits;
    },
  ),
};

/// The `entry` of a model request refusal's [body], at [at].
EntryId _modelRequestEntry(Object? body, String at) => atField(at, () {
  final json = objectAt(at, body);
  exactlyKeys(at, json, const {'entry'});
  return _entryId(json.string('entry'), '$at.entry');
});

/// The cases [_denialFromJson] reads.
enum _DenialCase implements WireCase {
  noRulesEntry(bare: true),
  redirectRuleDoesNotFit(bare: true),
  keepRuleDoesNotFit(bare: true),
  drawingDoesNotFitShape(bare: true),
  postTooLongForShape(),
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

  const _DenialCase({this.bare = false});

  @override
  final bool bare;
}

/// [raw] read back as `_whatAnActionChangesToJson` wrote it.
WhatAnActionChanges _whatAnActionChangesFromJson(Object? raw, String field) =>
    switch (soleCase(raw, field, _WhatAnActionChangesCase.values)) {
      (_WhatAnActionChangesCase.anyOrigin, _) => const ChangesAtAnyOrigin(),
      (_WhatAnActionChangesCase.anything, _) => const ChangesAnything(),
      (_WhatAnActionChangesCase.origin, final value) => ChangesAtOrigin(
        decodeOriginAt(value, '$field.origin'),
      ),
      (_WhatAnActionChangesCase.program, final String value) =>
        ChangesThroughProgram(
          ProgramName.parse(value) ??
              (throw refused('$field.program', 'not a program')),
        ),
      (_WhatAnActionChangesCase.program, _) => throw refused(
        '$field.program',
        'not a string',
      ),
      (_WhatAnActionChangesCase.file, final value) => ChangesFileAt(
        namingField(RelativePath.fromJson)(value, '$field.file'),
      ),
    };

/// The cases [_whatAnActionChangesFromJson] reads.
enum _WhatAnActionChangesCase implements WireCase {
  anyOrigin(bare: true),
  anything(bare: true),
  origin(),
  program(),
  file();

  const _WhatAnActionChangesCase({this.bare = false});

  @override
  final bool bare;
}

EntryId _entryId(String raw, String at) =>
    EntryId.parse(raw) ?? (throw refused(at, 'not an entry id'));

RuleName _ruleName(String raw, String at) =>
    RuleName.parse(raw) ?? (throw refused(at, 'not a rule name'));

PersonName _person(String raw, String at) =>
    PersonName.parse(raw) ?? (throw refused(at, 'not a person'));
