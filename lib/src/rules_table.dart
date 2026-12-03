import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show
        AddressInExternalSystem,
        ReplyEndpoint,
        RepliesUnderWebAddress,
        RepliesThroughDriverToAddress,
        RepliesWithPinnedBodyFields,
        WebReplyEndpoint,
        missionAddress;
import 'package:is_model_vocabulary/is_model_vocabulary.dart'
    show Effort, ModelAndSignIn, ModelName, ModelSignInName;
import 'package:is_shapes/is_shapes.dart'
    show ActorId, EntryId, PersonAccounts, PersonName, RuleName;
import 'package:is_sign_in_vocabulary/bot_pool.dart';
import 'package:is_sign_in_vocabulary/is_sign_in_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show FollowsNoRedirect, RedirectRule, RedirectsTo;

import 'grants.dart';
import 'read_strictly.dart';

/// Where a trajectory's conversation is: its own [address], and the
/// [containingAddress] it sits inside, such as a thread's channel, or null
/// for a chat with no threads. The two are what [missionAddress] takes.
typedef TrajectoryAddress = ({
  AddressInExternalSystem address,
  AddressInExternalSystem? containingAddress,
});

/// A reply the rules allow: [to] is where it is sent, [signIn] whom it is
/// sent as, and [row] and [version] what allowed it. What [to] is confined
/// to is as [RulesVersion.replyGrantFor] says for each kind of endpoint.
typedef ReplyGrant = ({
  ReplyEndpoint to,
  SignIn signIn,
  RuleName row,
  EntryId version,
});

/// Whose action a row covers: [Anyone] named, or one [Person].
sealed class Who {
  const Who();

  /// [raw] as a rules file writes it: the bare word `anyone`, or
  /// `{person: name}`. A person is always an object, so a person named
  /// `anyone` can't be read as the keyword.
  static Who fromJson(Object? raw, String field) => switch (raw) {
    final String word => switch (oneOf(_WhoWord.values, word, field)) {
      _WhoWord.anyone => const Anyone(),
    },
    _ => switch (_soleCase(raw, field, _WhoCase.values)) {
      (_WhoCase.person, final value) => Person(_personName(value, field)),
    },
  };

  /// Whether the row covers an action by [person], or by an account on no
  /// one's list when it is null.
  bool covers(PersonName? person);

  Object toJson();
}

/// Any person on the people list. An action by an account on no one's list
/// is covered by no row at all, not even this one.
final class Anyone extends Who {
  const Anyone();

  @override
  bool covers(PersonName? person) => person != null;

  @override
  bool operator ==(Object other) => other is Anyone;

  @override
  int get hashCode => (Anyone).hashCode;

  @override
  Object toJson() => _WhoWord.anyone.name;
}

/// One person from the people list, under any of their accounts.
final class Person extends Who {
  const Person(this.name);

  final PersonName name;

  @override
  bool covers(PersonName? person) => person == name;

  @override
  bool operator ==(Object other) => other is Person && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  Object toJson() => {_WhoCase.person.name: name.toJson()};
}

enum _WhoWord { anyone }

enum _WhoCase { person }

/// Which conversations a row covers: [Anywhere], [InMission] for every
/// thread of a channel, or [InThread] for one thread.
sealed class Where {
  const Where();

  /// [raw] as a rules file writes it: the bare word `anywhere`,
  /// `{inMission: address}` or `{inThread: address}`.
  static Where fromJson(Object? raw, String field) => switch (raw) {
    final String word => switch (oneOf(_WhereWord.values, word, field)) {
      _WhereWord.anywhere => const Anywhere(),
    },
    _ => switch (_soleCase(raw, field, _WhereCase.values)) {
      (_WhereCase.inMission, final value) => InMission(
        _address(value, '$field.${_WhereCase.inMission.name}'),
      ),
      (_WhereCase.inThread, final value) => InThread(
        _address(value, '$field.${_WhereCase.inThread.name}'),
      ),
    },
  };

  /// Whether the row covers a trajectory whose conversation is [at], or one
  /// with no conversation when it is null.
  bool covers(TrajectoryAddress? at);

  Object toJson();
}

/// Every conversation, and a trajectory with none.
final class Anywhere extends Where {
  const Anywhere();

  @override
  bool covers(TrajectoryAddress? at) => true;

  @override
  bool operator ==(Object other) => other is Anywhere;

  @override
  int get hashCode => (Anywhere).hashCode;

  @override
  Object toJson() => _WhereWord.anywhere.name;
}

/// Every thread of the mission at [mission], as [missionAddress] groups
/// them, so the docking station and the rules can't disagree about which
/// mission a thread is in.
final class InMission extends Where {
  const InMission(this.mission);

  final AddressInExternalSystem mission;

  @override
  bool covers(TrajectoryAddress? at) =>
      at != null &&
      missionAddress(
            address: at.address,
            containingAddress: at.containingAddress,
          ) ==
          mission;

  @override
  bool operator ==(Object other) =>
      other is InMission && other.mission == mission;

  @override
  int get hashCode => mission.hashCode;

  @override
  Object toJson() => {_WhereCase.inMission.name: mission.value};
}

/// The one thread at [thread]. A thread's address exists only once someone
/// has posted in it, so this row is written after its trajectory starts.
final class InThread extends Where {
  const InThread(this.thread);

  final AddressInExternalSystem thread;

  @override
  bool covers(TrajectoryAddress? at) => at?.address == thread;

  @override
  bool operator ==(Object other) => other is InThread && other.thread == thread;

  @override
  int get hashCode => thread.hashCode;

  @override
  Object toJson() => {_WhereCase.inThread.name: thread.value};
}

enum _WhereWord { anywhere }

enum _WhereCase { inMission, inThread }

/// Which models a call-settings row lets a person choose: [AnyModel], or
/// [OneOfModels].
sealed class ModelsAllowed {
  const ModelsAllowed();

  /// [raw] as a rules file writes it: the bare word `any`, or a list of at
  /// least one model.
  static ModelsAllowed fromJson(Object? raw, String field) => switch (raw) {
    final String word => switch (oneOf(_AnyWord.values, word, field)) {
      _AnyWord.any => const AnyModel(),
    },
    final List<Object?> models =>
      OneOfModels.of([
            for (final (i, model) in models.indexed)
              (model is String ? ModelName.parse(model) : null) ??
                  (throw refused('$field[$i]', 'not a model id')),
          ]) ??
          (throw refused(field, 'names no model')),
    _ => throw refused(field, 'not any, nor a list of models'),
  };

  bool covers(ModelName model);

  Object toJson();
}

final class AnyModel extends ModelsAllowed {
  const AnyModel();

  @override
  bool covers(ModelName model) => true;

  @override
  bool operator ==(Object other) => other is AnyModel;

  @override
  int get hashCode => (AnyModel).hashCode;

  @override
  Object toJson() => _AnyWord.any.name;
}

final class OneOfModels extends ModelsAllowed {
  const OneOfModels._(this.models);

  /// The models, or null when [models] names none, since a row that lets
  /// no model be chosen could never match.
  static OneOfModels? of(Iterable<ModelName> models) {
    final all = Set<ModelName>.unmodifiable(models);
    return all.isEmpty ? null : OneOfModels._(all);
  }

  final Set<ModelName> models;

  @override
  bool covers(ModelName model) => models.contains(model);

  @override
  bool operator ==(Object other) =>
      other is OneOfModels &&
      other.models.length == models.length &&
      other.models.containsAll(models);

  @override
  int get hashCode => Object.hashAllUnordered(models);

  @override
  Object toJson() => [for (final model in models) model.value];
}

/// How hard a call-settings row lets a person ask the model to work:
/// [AnyEffort], or [EffortUpTo] a level.
sealed class EffortAllowed {
  const EffortAllowed();

  /// [raw] as a rules file writes it: the bare word `any`, or
  /// `{upTo: level}`. A level is a bare word too, so a limit is always an
  /// object and no level can be read as `any`.
  static EffortAllowed fromJson(Object? raw, String field) => switch (raw) {
    final String word => switch (oneOf(_AnyWord.values, word, field)) {
      _AnyWord.any => const AnyEffort(),
    },
    _ => switch (_soleCase(raw, field, _EffortCase.values)) {
      (_EffortCase.upTo, final value) =>
        EffortUpTo.of(
              Effort.parse(value) ??
                  (throw refused('$field.upTo', 'not an effort level')),
            ) ??
            (throw refused('$field.upTo', 'not a level this code knows')),
    },
  };

  /// Whether a call at [effort] is covered. Every choice names a level, so
  /// there is no "provider's default" to judge.
  bool covers(Effort effort);

  Object toJson();
}

/// Any level.
final class AnyEffort extends EffortAllowed {
  const AnyEffort();

  @override
  bool covers(Effort effort) => true;

  @override
  bool operator ==(Object other) => other is AnyEffort;

  @override
  int get hashCode => (AnyEffort).hashCode;

  @override
  Object toJson() => _AnyWord.any.name;
}

/// Levels up to [limit], by [Effort.rank]. A level this code doesn't know
/// ranks above every limit, so it is never covered.
final class EffortUpTo extends EffortAllowed {
  const EffortUpTo._(this.limit);

  /// The limit, or null when [limit] is a level this code doesn't know,
  /// since no level could be compared with it.
  static EffortUpTo? of(Effort limit) =>
      Effort.known.contains(limit) ? EffortUpTo._(limit) : null;

  final Effort limit;

  @override
  bool covers(Effort effort) => effort.rank <= limit.rank;

  @override
  bool operator ==(Object other) => other is EffortUpTo && other.limit == limit;

  @override
  int get hashCode => limit.hashCode;

  @override
  Object toJson() => {_EffortCase.upTo.name: limit.wire};
}

enum _AnyWord { any }

enum _EffortCase { upTo }

/// Which missions a crossing row lets a message go to: [ToAnyMission], or
/// [ToMission].
sealed class MissionsReached {
  const MissionsReached();

  /// [raw] as a rules file writes it: the bare word `anyMission`, or
  /// `{mission: address}`.
  static MissionsReached fromJson(Object? raw, String field) => switch (raw) {
    final String word => switch (oneOf(_MissionWord.values, word, field)) {
      _MissionWord.anyMission => const ToAnyMission(),
    },
    _ => switch (_soleCase(raw, field, _MissionCase.values)) {
      (_MissionCase.mission, final value) => ToMission(
        _address(value, '$field.${_MissionCase.mission.name}'),
      ),
    },
  };

  bool reaches(AddressInExternalSystem mission);

  Object toJson();
}

final class ToAnyMission extends MissionsReached {
  const ToAnyMission();

  @override
  bool reaches(AddressInExternalSystem mission) => true;

  @override
  bool operator ==(Object other) => other is ToAnyMission;

  @override
  int get hashCode => (ToAnyMission).hashCode;

  @override
  Object toJson() => _MissionWord.anyMission.name;
}

final class ToMission extends MissionsReached {
  const ToMission(this.mission);

  final AddressInExternalSystem mission;

  @override
  bool reaches(AddressInExternalSystem mission) => mission == this.mission;

  @override
  bool operator ==(Object other) =>
      other is ToMission && other.mission == mission;

  @override
  int get hashCode => mission.hashCode;

  @override
  Object toJson() => {_MissionCase.mission.name: mission.value};
}

enum _MissionWord { anyMission }

enum _MissionCase { mission }

/// What must happen before a crossing goes: [NeedsNothingFirst],
/// [NeedsOkayFrom] someone, or [NeedsProjection].
sealed class NeedsFirst {
  const NeedsFirst();

  /// [raw] as a rules file writes it: the bare word `nothing` or
  /// `projection`, or `{okayFrom: who}`.
  static NeedsFirst fromJson(Object? raw, String field) => switch (raw) {
    final String word => switch (oneOf(_NeedsWord.values, word, field)) {
      _NeedsWord.nothing => const NeedsNothingFirst(),
      _NeedsWord.projection => const NeedsProjection(),
    },
    _ => switch (_soleCase(raw, field, _NeedsCase.values)) {
      (_NeedsCase.okayFrom, final value) => NeedsOkayFrom(
        Who.fromJson(value, '$field.${_NeedsCase.okayFrom.name}'),
      ),
    },
  };

  Object toJson();
}

final class NeedsNothingFirst extends NeedsFirst {
  const NeedsNothingFirst();

  @override
  bool operator ==(Object other) => other is NeedsNothingFirst;

  @override
  int get hashCode => (NeedsNothingFirst).hashCode;

  @override
  Object toJson() => _NeedsWord.nothing.name;
}

/// Someone [who] covers, in the sending conversation, okays that exact text
/// going out.
final class NeedsOkayFrom extends NeedsFirst {
  const NeedsOkayFrom(this.who);

  final Who who;

  @override
  bool operator ==(Object other) => other is NeedsOkayFrom && other.who == who;

  @override
  int get hashCode => who.hashCode;

  @override
  Object toJson() => {_NeedsCase.okayFrom.name: who.toJson()};
}

/// The text is drawn up by a Projection, not relayed.
final class NeedsProjection extends NeedsFirst {
  const NeedsProjection();

  @override
  bool operator ==(Object other) => other is NeedsProjection;

  @override
  int get hashCode => (NeedsProjection).hashCode;

  @override
  Object toJson() => _NeedsWord.projection.name;
}

/// How a crossing's text came to be, for a [NeedsProjection] row to judge.
enum CrossingText {
  /// The words are relayed as they were said.
  relayed,

  /// A Projection drew the text up.
  drawnByProjection,
}

enum _NeedsWord { nothing, projection }

enum _NeedsCase { okayFrom }

/// One row of a [RulesTable]: it grants one thing, [where], under its
/// [name]. Each kind carries only the columns it uses, so a row the airlock
/// couldn't enforce can't be built: a fetch row names no person, and a
/// call-settings row needs nothing first, since the person choosing is the
/// one acting.
sealed class Rule {
  const Rule(this.name, this.where);

  /// The row's name, unique in its table, which a decision records as what
  /// allowed it.
  final RuleName name;

  final Where where;

  _RuleKind get _kind;

  /// [json] read back as a row of a table written in [format]: a kind that
  /// format can't hold is refused, as a reader on that format would. The
  /// format is required, so no reader can skip the check by leaving it out.
  static Rule fromJson(
    JsonObject json,
    String field,
    RulesTableFormat format,
  ) => _under(field, () => _fromJson(json, field, format));

  static Rule _fromJson(
    JsonObject json,
    String field,
    RulesTableFormat format,
  ) {
    final allows = json.object('allows');
    final kind = oneOf(
      _RuleKind.values,
      _under('$field.allows', () => allows.string('kind')),
      '$field.allows.kind',
    );
    if (!format._holds(kind)) {
      // Both names are this package's own enum values, never the file's text.
      throw refused(
        '$field.allows.kind',
        '${kind.name} is not in format ${format.name}',
      );
    }
    exactly(field, json, switch (kind) {
      _RuleKind.chooseCallSettings => const {'name', 'who', 'where', 'allows'},
      _RuleKind.sendToMission => const {
        'name',
        'who',
        'where',
        'allows',
        'needsFirst',
      },
      _RuleKind.fetch ||
      _RuleKind.makeWebRequests ||
      _RuleKind.replyThroughDriver ||
      _RuleKind.followRedirect ||
      _RuleKind.fetchFromAnyAddress ||
      _RuleKind.makeWebRequestsToAnyAddress => const {
        'name',
        'where',
        'allows',
      },
    });
    final name =
        RuleName.parse(json.string('name')) ??
        (throw refused('$field.name', 'not a row name'));
    final where = Where.fromJson(json.raw('where'), '$field.where');
    Who who() => Who.fromJson(json.raw('who'), '$field.who');
    final at = '$field.allows';
    // The grant object is read before naming under it, so a missing grant
    // is named `allows.grant`, not `allows.grant.grant`.
    T grant<T>(T Function(JsonObject json, String field) read) {
      final json = _under(at, () => allows.object('grant'));
      return _under('$at.grant', () => read(json, '$at.grant'));
    }

    switch (kind) {
      case _RuleKind.chooseCallSettings:
        exactly(at, allows, const {'kind', 'signIn', 'models', 'effort'});
        return MayChooseCallSettings(
          name: name,
          who: who(),
          where: where,
          signIn:
              ModelSignInName.parse(
                _under(at, () => allows.string('signIn')),
              ) ??
              (throw refused('$at.signIn', 'not a model sign-in')),
          models: ModelsAllowed.fromJson(allows.raw('models'), '$at.models'),
          effort: EffortAllowed.fromJson(allows.raw('effort'), '$at.effort'),
        );
      case _RuleKind.sendToMission:
        exactly(at, allows, const {'kind', 'to'});
        return MaySendToMission(
          name: name,
          who: who(),
          where: where,
          to: MissionsReached.fromJson(allows.raw('to'), '$at.to'),
          needsFirst: NeedsFirst.fromJson(
            json.raw('needsFirst'),
            '$field.needsFirst',
          ),
        );
      case _RuleKind.fetch:
        exactly(at, allows, const {'kind', 'grant'});
        return MayFetch(
          name: name,
          where: where,
          grant: grant(GrantToFetch.fromJson),
        );
      case _RuleKind.makeWebRequests:
        exactly(at, allows, const {'kind', 'grant'});
        return MayMakeWebRequests(
          name: name,
          where: where,
          grant: grant(GrantToMakeWebRequests.fromJson),
        );
      case _RuleKind.replyThroughDriver:
        exactly(at, allows, const {'kind', 'goesAs'});
        return MayReplyThroughDriver(
          name: name,
          where: where,
          goesAs: decodeSignIn(
            _under(at, () => allows.raw('goesAs')),
            '$at.goesAs',
          ),
        );
      case _RuleKind.followRedirect:
        exactly(at, allows, const {'kind', 'extends', 'to'});
        return MayFollowRedirect(
          name: name,
          where: where,
          extendsRow:
              RuleName.parse(_under(at, () => allows.string('extends'))) ??
              (throw refused('$at.extends', 'not a row name')),
          to:
              RedirectsTo.of(decodeOrigin(allows.raw('to'), '$at.to')) ??
              (throw refused('$at.to', 'not an https origin')),
        );
      case _RuleKind.fetchFromAnyAddress:
        exactly(at, allows, const {'kind'});
        return MayFetchFromAnyAddress(name: name, where: where);
      case _RuleKind.makeWebRequestsToAnyAddress:
        exactly(at, allows, const {'kind'});
        return MayMakeWebRequestsToAnyAddress(name: name, where: where);
    }
  }

  /// Every person the row names, in `who` or in what it needs first.
  Iterable<PersonName> get peopleNamed;

  JsonObject toJson();
}

/// A person [who] covers may choose to have calls go as [signIn], with a
/// model [models] covers, at an effort [effort] covers.
final class MayChooseCallSettings extends Rule {
  const MayChooseCallSettings({
    required RuleName name,
    required this.who,
    required Where where,
    required this.signIn,
    required this.models,
    required this.effort,
  }) : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.chooseCallSettings;

  final Who who;
  final ModelSignInName signIn;
  final ModelsAllowed models;
  final EffortAllowed effort;

  /// Whether the row lets [person], in a trajectory at [at], choose
  /// [settings] at [effortChosen].
  bool coversChoice({
    required PersonName? person,
    required TrajectoryAddress? at,
    required ModelAndSignIn settings,
    required Effort effortChosen,
  }) =>
      who.covers(person) &&
      where.covers(at) &&
      settings.signIn == signIn &&
      models.covers(settings.model) &&
      effort.covers(effortChosen);

  @override
  Iterable<PersonName> get peopleNamed => _peopleIn(who);

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'who': who.toJson(),
    'where': where.toJson(),
    'allows': {
      'kind': _kind.name,
      'signIn': signIn.name,
      'models': models.toJson(),
      'effort': effort.toJson(),
    },
  });
}

/// The mission's commander may send words of a person [who] covers to a
/// mission [to] reaches, once what [needsFirst] names has happened.
final class MaySendToMission extends Rule {
  const MaySendToMission({
    required RuleName name,
    required this.who,
    required Where where,
    required this.to,
    required this.needsFirst,
  }) : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.sendToMission;

  final Who who;
  final MissionsReached to;
  final NeedsFirst needsFirst;

  /// Whether the row covers words of [person], from a trajectory at [at],
  /// crossing to the mission at [mission], before asking what it needs
  /// first.
  bool coversCrossing({
    required PersonName? person,
    required TrajectoryAddress? at,
    required AddressInExternalSystem mission,
  }) => who.covers(person) && where.covers(at) && to.reaches(mission);

  @override
  Iterable<PersonName> get peopleNamed => [
    ..._peopleIn(who),
    if (needsFirst case NeedsOkayFrom(:final who)) ..._peopleIn(who),
  ];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'who': who.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'to': to.toJson()},
    'needsFirst': needsFirst.toJson(),
  });
}

/// A trajectory may fetch as [grant] lets it.
final class MayFetch extends Rule {
  const MayFetch({
    required RuleName name,
    required Where where,
    required this.grant,
  }) : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.fetch;

  final GrantToFetch grant;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'grant': grant.toJson()},
  });
}

/// A trajectory's tools may make web requests as [grant] lets them.
final class MayMakeWebRequests extends Rule {
  const MayMakeWebRequests({
    required RuleName name,
    required Where where,
    required this.grant,
  }) : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.makeWebRequests;

  final GrantToMakeWebRequests grant;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'grant': grant.toJson()},
  });
}

/// A trajectory may reply as [goesAs] through a driver that sends to an
/// address in its external system, such as a WhatsApp linked device. It
/// covers only a reply to the trajectory's own conversation: the
/// endpoint's address must be the one the trajectory is at.
final class MayReplyThroughDriver extends Rule {
  const MayReplyThroughDriver({
    required RuleName name,
    required Where where,
    required this.goesAs,
  }) : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.replyThroughDriver;

  /// The account the reply is sent as. A reply is always sent as someone,
  /// so the row names a sign-in, never nobody.
  final SignIn goesAs;

  /// Whether the row lets a trajectory at [at] reply to [endpoint]. A
  /// trajectory with no conversation has no address to reply to, so [at] is
  /// never null here.
  bool coversReply(
    RepliesThroughDriverToAddress endpoint,
    TrajectoryAddress at,
  ) => endpoint.address == at.address && where.covers(at);

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'goesAs': encodeSignIn(goesAs)},
  });
}

/// A fetch the [MayFetch] row [extendsRow] grants may follow one redirect,
/// to [to]'s site, fetched under no sign-in: the site that serves a signed
/// download, such as the SharePoint site a Graph `/content` read answers
/// with. The table holds the row it names to a pattern grant, which follows
/// no redirect of its own, and lets no other row extend that one, so one
/// fetch has exactly one place it may be sent on to.
final class MayFollowRedirect extends Rule {
  const MayFollowRedirect({
    required RuleName name,
    required Where where,
    required this.extendsRow,
    required this.to,
  }) : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.followRedirect;

  /// The name of the fetch row whose grant this row lets follow [to].
  final RuleName extendsRow;

  /// The redirect a fetch under [extendsRow] may follow.
  final RedirectsTo to;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {
      'kind': _kind.name,
      'extends': extendsRow.toJson(),
      'to': encodeOrigin(to.to),
    },
  });
}

/// A trajectory may fetch from any address, under no sign-in, following no
/// redirect: for one person's own box, where they trust the agent with
/// everything. The row has no sign-in column, so it can never hand a
/// sign-in to a site the agent names; a fetch as someone still needs a
/// [MayFetch] row for its site.
final class MayFetchFromAnyAddress extends Rule {
  const MayFetchFromAnyAddress({required RuleName name, required Where where})
    : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.fetchFromAnyAddress;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name},
  });
}

/// A trajectory's tools may make web requests to any address, under no
/// sign-in, following no redirect, as [MayFetchFromAnyAddress] fetches.
final class MayMakeWebRequestsToAnyAddress extends Rule {
  const MayMakeWebRequestsToAnyAddress({
    required RuleName name,
    required Where where,
  }) : super(name, where);

  @override
  _RuleKind get _kind => _RuleKind.makeWebRequestsToAnyAddress;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name},
  });
}

enum _RuleKind {
  chooseCallSettings,
  sendToMission,
  fetch,
  makeWebRequests,
  replyThroughDriver,
  followRedirect,
  fetchFromAnyAddress,
  makeWebRequestsToAnyAddress,
}

/// The formats a rules table is written in. A reader learns a format before
/// any writer moves to it, so an entry names the one it was written in. Each
/// format holds a fixed set of row kinds, so a table written in one never
/// carries a kind its readers can't read.
enum RulesTableFormat {
  /// Call-settings, send-to-mission, fetch and web-request rows.
  v1,

  /// Also reply-through-driver rows.
  v2,

  /// Also follow-redirect rows, and fetch and web-request rows for any
  /// address.
  v3;

  bool _holds(_RuleKind kind) => switch (kind) {
    _RuleKind.chooseCallSettings ||
    _RuleKind.sendToMission ||
    _RuleKind.fetch ||
    _RuleKind.makeWebRequests => true,
    _RuleKind.replyThroughDriver => index >= v2.index,
    _RuleKind.followRedirect ||
    _RuleKind.fetchFromAnyAddress ||
    _RuleKind.makeWebRequestsToAnyAddress => index >= v3.index,
  };
}

/// One version of the live rules: the model calls start on, the people
/// list, and the rows. Rows only ever add, so an action is allowed exactly
/// when some row covers it, and nothing decides which row wins.
///
/// No two rows share a name, every person a row names is on [people], and
/// each [MayFollowRedirect] extends a [MayFetch] row with path patterns
/// that no other follow-redirect row extends, to a site other than that
/// grant's own, and no grant overlapping it is extended to another site.
/// None can be built otherwise.
final class RulesTable {
  RulesTable._(this.startingModel, this.people, this._rowsByName);

  /// The table, or null when two of [rules] share a name, one names a
  /// person not on [people], or a follow-redirect row extends a row it
  /// may not.
  static RulesTable? of({
    required ModelAndSignIn startingModel,
    required PersonAccounts people,
    required Iterable<Rule> rules,
  }) => switch (_indexRows(people, rules)) {
    (final rows, null) => RulesTable._(startingModel, people, rows),
    (_, _?) => null,
  };

  /// [rules] by name, in the order given, and what breaks the rules [of]
  /// holds them to, with the row's place in [rules], or null when nothing
  /// does.
  static (Map<RuleName, Rule>, ({String part, String what})?) _indexRows(
    PersonAccounts people,
    Iterable<Rule> rules,
  ) {
    final byName = <RuleName, Rule>{};
    for (final (i, rule) in rules.indexed) {
      if (byName.containsKey(rule.name)) {
        return (
          const {},
          (part: '[$i].name', what: 'an earlier row has this name'),
        );
      }
      for (final person in rule.peopleNamed) {
        if (people.accountsOf(person) == null) {
          return (
            const {},
            (part: '[$i]', what: 'names someone not on the people list'),
          );
        }
      }
      byName[rule.name] = rule;
    }
    // Each follow-redirect row so far: the row it extends, that row's
    // patterns, and the site it sends a fetch on to.
    final redirects = <(RuleName, FromPathsMatching, RedirectsTo)>[];
    for (final (i, rule) in byName.values.indexed) {
      if (rule is! MayFollowRedirect) continue;
      FromPathsMatching? from;
      if (byName[rule.extendsRow] case MayFetch(
        grant: GrantToFetch(from: final FromPathsMatching f),
      )) {
        from = f;
      }
      final what = from == null
          ? 'extends no fetch row with path patterns'
          // A hop to the grant's own site would reach any path there,
          // unsigned, which the patterns exist to stop.
          : rule.to.to == from.origin
          ? "redirects to the extended grant's own site"
          : redirects.any((earlier) => earlier.$1 == rule.extendsRow)
          ? 'an earlier follow-redirect row extends the same row'
          // Two sites for one fetch would leave table order to pick one.
          : redirects.any(
              (earlier) => earlier.$3 != rule.to && earlier.$2.overlaps(from!),
            )
          ? 'an earlier follow-redirect row sends a fetch this one '
                'covers to another site'
          : null;
      if (what != null) {
        return (const {}, (part: '[$i].allows.extends', what: what));
      }
      redirects.add((rule.extendsRow, from!, rule.to));
    }
    return (Map.unmodifiable(byName), null);
  }

  /// [json] read back, strictly: a key it does not know, or a part that is
  /// not what it names, throws a [FormatException] naming the part. A key
  /// it does not know is never skipped, since a reader that skipped one
  /// would skip whatever it restricts.
  static RulesTable fromJson(JsonObject json, [String field = 'rulesTable']) =>
      _under(field, () => _fromJson(json, field));

  static RulesTable _fromJson(JsonObject json, String field) {
    exactly(field, json, const {'format', 'startingModel', 'people', 'rules'});
    final format = oneOf(
      RulesTableFormat.values,
      json.string('format'),
      '$field.format',
    );
    exactly('$field.startingModel', json.object('startingModel'), const {
      'signIn',
      'model',
    });
    final ModelAndSignIn startingModel;
    try {
      startingModel = ModelAndSignIn.fromJson(json.raw('startingModel'));
    } on FormatException {
      // Its message comes from another package and may repeat what it read.
      throw refused('$field.startingModel', 'not a model and sign-in');
    }
    final peopleJson = json.object('people');
    final PersonAccounts people;
    try {
      people = PersonAccounts.fromJson(peopleJson);
    } on JsonFieldException catch (e) {
      throw JsonFieldException('$field.people.${e.field}', e.wanted);
    }
    final (rows, why) = _indexRows(people, [
      for (final (i, row) in json.objects('rules').indexed)
        Rule.fromJson(row, '$field.rules[$i]', format),
    ]);
    if (why case (:final part, :final what)?) {
      throw refused('$field.rules$part', what);
    }
    return RulesTable._(startingModel, people, rows);
  }

  /// The model and sign-in a trajectory's calls go as when no one has
  /// chosen otherwise, granted by whoever wrote the table.
  final ModelAndSignIn startingModel;

  /// Each person, with every account that is theirs.
  final PersonAccounts people;

  final Map<RuleName, Rule> _rowsByName;

  /// The rows, in the order the table lists them.
  Iterable<Rule> get rules => _rowsByName.values;

  /// The row named [name], or null when the table has none.
  Rule? rowNamed(RuleName name) => _rowsByName[name];

  /// The oldest format that holds every row, which a reader must know to
  /// read this table.
  RulesTableFormat get oldestFormatHolding => RulesTableFormat.values
      .firstWhere((format) => rules.every((rule) => format._holds(rule._kind)));

  /// The table written in [format], or null when a row is of a kind that
  /// format can't hold, so no table is ever named as a format its readers
  /// can't read.
  JsonObject? toJsonAs(RulesTableFormat format) =>
      rules.every((rule) => format._holds(rule._kind))
      ? _written(format)
      : null;

  /// The table written in [oldestFormatHolding].
  JsonObject toJson() => _written(oldestFormatHolding);

  JsonObject _written(RulesTableFormat format) => JsonObject.of({
    'format': format.name,
    'startingModel': startingModel.toJson(),
    'people': people.toJson(),
    'rules': [for (final rule in rules) rule.toJson()],
  });
}

/// A [rules] table as the logbook holds it: the version written as [entry].
/// Every lookup answers with the row that allowed it and this version, so
/// the logbook can always say why something was allowed.
final class RulesVersion {
  const RulesVersion(this.entry, this.rules);

  /// The logbook entry that wrote this version, which a decision lists as
  /// relied on.
  final EntryId entry;

  final RulesTable rules;

  /// What this version says about [chooser] choosing [settings] at
  /// [effortChosen] in a trajectory at [at]: [ChoiceAllowed] under the
  /// first row that covers it, [ChooserOnNoList] when [chooser] is no one's
  /// account, or [NoRowCoversChoice] when their person is on the list but
  /// no row covers the choice. Each names this version, so a refusal is
  /// recorded with the rules it was refused under.
  ChoiceUnderRules choiceUnderRules({
    required ActorId chooser,
    required TrajectoryAddress? at,
    required ModelAndSignIn settings,
    required Effort effortChosen,
  }) {
    final person = rules.people.personOf(chooser);
    if (person == null) return ChooserOnNoList(entry);
    for (final rule in rules.rules) {
      if (rule is MayChooseCallSettings &&
          rule.coversChoice(
            person: person,
            at: at,
            settings: settings,
            effortChosen: effortChosen,
          )) {
        return ChoiceAllowed(row: rule.name, person: person, version: entry);
      }
    }
    return NoRowCoversChoice(person, entry);
  }

  /// What the next model call of a trajectory at [at] goes as, given the
  /// airlock's [newestAllowedChoice]: its decision, the row that decision
  /// named, who chose, and what.
  ///
  /// The row is looked up by name in this version, never searched for
  /// again, since rows overlap and a second search could name another row.
  /// The chooser's person is found again on this version's list, so an
  /// account taken off a person withdraws their choices. Never null: a
  /// withdrawn choice falls back to this version's [RulesTable.startingModel].
  CallSettingsGrant<D> callSettingsGrantFor<D>({
    required ({
      D decision,
      RuleName row,
      ActorId chooser,
      ModelAndSignIn settings,
      Effort effortChosen,
    })?
    newestAllowedChoice,
    required TrajectoryAddress? at,
  }) {
    if (newestAllowedChoice == null) {
      return FromStartingModel(entry, rules.startingModel);
    }
    final (:decision, :row, :chooser, :settings, :effortChosen) =
        newestAllowedChoice;
    return switch (rules.rowNamed(row)) {
      final MayChooseCallSettings rule
          when rule.coversChoice(
            person: rules.people.personOf(chooser),
            at: at,
            settings: settings,
            effortChosen: effortChosen,
          ) =>
        ChosenUnderRow(decision, entry),
      MayChooseCallSettings() ||
      MaySendToMission() ||
      MayFetch() ||
      MayMakeWebRequests() ||
      MayReplyThroughDriver() ||
      MayFollowRedirect() ||
      MayFetchFromAnyAddress() ||
      MayMakeWebRequestsToAnyAddress() ||
      null => WithdrawnToStartingModel(decision, entry, rules.startingModel),
    };
  }

  /// The sign-ins a trajectory at [at]'s model calls could go as under this
  /// version: the starting model's, and that of each settings row covering
  /// [at] and someone on the list. [callSettingsGrantFor] on this version
  /// never answers a sign-in outside it. A row whose `who` covers no one,
  /// such as `anyone` over an empty list, adds nothing.
  Set<ModelSignInName> signInsCallsCouldGoAs(TrajectoryAddress? at) => {
    rules.startingModel.signIn,
    for (final rule in rules.rules)
      if (rule
          case MayChooseCallSettings(:final who, :final where, :final signIn)
          when where.covers(at) && rules.people.people.any(who.covers))
        signIn,
  };

  /// The row whose grant lets a fetch from [path] on [site] go as [signIn],
  /// or as nobody when it is null, for a trajectory at [at], with this
  /// version and the redirects the grant lets the fetch follow, its own limit
  /// carried whole; null when none does. [leasedNow] and [pooled] are as
  /// [webRequestsGrantFor] takes them.
  ///
  /// A [MayFollowRedirect] row extending the granting row, and covering
  /// [at] itself, replaces the grant's own rule with its one redirect. Rows
  /// only add, so among the rows granting the fetch as the same [GoesAs], one
  /// a follow-redirect row extends is chosen over an earlier one none does:
  /// adding or reordering a grant never takes a redirect away. The table
  /// holds no two overlapping grants extended to different sites, so which
  /// site a fetch may be sent on to never depends on row order. A
  /// [MayFetchFromAnyAddress] row is looked at only after every [MayFetch]
  /// row, so a fetch a named site's row grants carries that row's
  /// redirects, and only for a fetch under no sign-in.
  ({RuleName row, EntryId version, RedirectRule redirects})? fetchGrantFor(
    Origin site,
    WebPath path,
    SignIn? signIn, {
    required Map<BotPool, SignIn> leasedNow,
    required Set<SignIn> pooled,
    required TrajectoryAddress? at,
  }) {
    for (final goesAs in _goesAsFor(signIn, leasedNow, pooled)) {
      ({RuleName row, EntryId version, RedirectRule redirects})? first;
      for (final rule in rules.rules) {
        if (rule case MayFetch(:final grant) when rule.where.covers(at)) {
          if (grant.goesAs != goesAs) continue;
          if (grant.from.redirectsFor(site, path) case final redirects?) {
            if (_redirectExtending(rule.name, at) case final extended?) {
              return (row: rule.name, version: entry, redirects: extended);
            }
            first ??= (row: rule.name, version: entry, redirects: redirects);
          }
        }
      }
      if (first != null) return first;
    }
    if (signIn == null) {
      for (final rule in rules.rules) {
        if (rule is MayFetchFromAnyAddress && rule.where.covers(at)) {
          return (
            row: rule.name,
            version: entry,
            redirects: const FollowsNoRedirect(),
          );
        }
      }
    }
    return null;
  }

  /// The redirect of the [MayFollowRedirect] row extending [row] and
  /// covering [at], or null when none does. The table lets at most one
  /// row extend any row.
  RedirectsTo? _redirectExtending(RuleName row, TrajectoryAddress? at) {
    for (final rule in rules.rules) {
      if (rule case MayFollowRedirect(:final extendsRow, :final to)
          when extendsRow == row && rule.where.covers(at)) {
        return to;
      }
    }
    return null;
  }

  /// Whether some fetch row covering a trajectory at [at] reaches [path] on
  /// [site] and could let it go as [signIn], or as nobody when it is null.
  /// False means [fetchGrantFor] refuses that fetch under this version
  /// whatever the leases, so a fixed fetch can be judged when a version is
  /// written. A grant to a pool's leased bot counts for any sign-in, since
  /// which bot is leased is known only when the fetch runs. A grant of a
  /// sign-in in [pooled] never counts, since [fetchGrantFor] never grants a
  /// pooled bot by name.
  bool couldEverFetch(
    Origin site,
    WebPath path,
    SignIn? signIn, {
    required Set<SignIn> pooled,
    required TrajectoryAddress? at,
  }) => rules.rules.any(
    (rule) => switch (rule) {
      MayFetch(:final grant, :final where) =>
        where.covers(at) &&
            grant.from.redirectsFor(site, path) != null &&
            switch (grant.goesAs) {
              GoesAsNobody() => signIn == null,
              GoesAsSignIn(signIn: final named) =>
                named == signIn && !pooled.contains(named),
              GoesAsBotLeasedFrom() => signIn != null,
            },
      MayFetchFromAnyAddress(:final where) =>
        where.covers(at) && signIn == null,
      MayChooseCallSettings() ||
      MaySendToMission() ||
      MayMakeWebRequests() ||
      MayReplyThroughDriver() ||
      MayFollowRedirect() ||
      MayMakeWebRequestsToAnyAddress() => false,
    },
  );

  /// The row whose grant lets a web request to [path] on [site] go as
  /// [signIn], or as nobody when it is null, for a trajectory at [at], with
  /// this version and the redirects the grant lets the request follow, its
  /// own limit carried whole; null when none does. Every request a tool builds
  /// is decided on its own, and all of them must have a grant.
  ///
  /// [leasedNow] is each bot this trajectory holds a lease on right now, by
  /// the pool it came from; [pooled] is every sign-in ever added to any
  /// pool, whoever holds it, since a bot taken out of a pool must not
  /// become grantable by name while a lease on it may still run.
  /// [replyEndpoint] is where replies to the event that started this
  /// trajectory go, or null when no event did. A [ToOwnReplyEndpoint] grant
  /// lets a request through only under a [RepliesUnderWebAddress] prefix;
  /// for a [RepliesWithPinnedBodyFields] it lets none through, since the
  /// conversation is named in the body, which these rules never read, so
  /// such a reply leaves only as one the airlock builds from the endpoint.
  ///
  /// A request under no sign-in matches only a [GoesAsNobody] grant, so a
  /// grant to reach a site anonymously never lets the trajectory make
  /// requests there as a bot. One under a sign-in matches a
  /// [GoesAsBotLeasedFrom] grant whose pool's lease is that sign-in, or,
  /// for a sign-in in no pool, a grant of that sign-in. A pooled bot's
  /// sign-in is never granted by name, so no rules can let a trajectory
  /// post as a bot leased to another. When both match, the grant of the
  /// sign-in is returned, since it relies on no lease.
  ///
  /// A [MayMakeWebRequestsToAnyAddress] row is looked at only after every
  /// [MayMakeWebRequests] row, and only for a request under no sign-in, as
  /// [fetchGrantFor] looks at its any-address rows.
  ({RuleName row, EntryId version, RedirectRule redirects})?
  webRequestsGrantFor(
    Origin site,
    WebPath path,
    SignIn? signIn, {
    required Map<BotPool, SignIn> leasedNow,
    required Set<SignIn> pooled,
    required ReplyEndpoint? replyEndpoint,
    required TrajectoryAddress? at,
  }) {
    for (final goesAs in _goesAsFor(signIn, leasedNow, pooled)) {
      for (final rule in rules.rules) {
        if (rule case MayMakeWebRequests(:final grant)
            when rule.where.covers(at)) {
          if (grant.goesAs != goesAs) continue;
          if (grant.to.redirectsFor(site, path, replyEndpoint)
              case final redirects?) {
            return (row: rule.name, version: entry, redirects: redirects);
          }
        }
      }
    }
    if (signIn == null) {
      for (final rule in rules.rules) {
        if (rule is MayMakeWebRequestsToAnyAddress && rule.where.covers(at)) {
          return (
            row: rule.name,
            version: entry,
            redirects: const FollowsNoRedirect(),
          );
        }
      }
    }
    return null;
  }

  /// Where and as whom a reply to [replyEndpoint] may go, for a trajectory
  /// at [at]; null when it may not. The caller sends to the answer's `to`,
  /// never to an endpoint of its own. What `to` is confined to depends on
  /// the endpoint's kind, as below.
  ///
  /// For a web endpoint: the sign-in a [ToOwnReplyEndpoint] row covering it
  /// on [replyEndpoint]'s origin goes as, by name before by lease, as
  /// [webRequestsGrantFor] prefers, so every request the loop builds under
  /// a [RepliesUnderWebAddress] goes as it is granted. For a
  /// [RepliesWithPinnedBodyFields], whether and as whom the trajectory may
  /// reply in its conversation at all, since this is the only lookup that
  /// allows it. A reply grant under no sign-in is never chosen, since a
  /// reply is posted as someone. `to` is [replyEndpoint] itself: the rows
  /// check only its origin, since one row covers every conversation its
  /// `where` covers and so can't name one. Which conversation it is in rests
  /// on the caller passing the endpoint of the event that started the
  /// trajectory.
  ///
  /// For a [RepliesThroughDriverToAddress]: the sign-in of the first
  /// [MayReplyThroughDriver] row covering it, only when the endpoint's
  /// address is the trajectory's own, and `to` is built from [at]'s own
  /// address, not taken from the endpoint. Web reply rows never cover a
  /// driver endpoint, and driver rows never cover a web one.
  ///
  /// With every grant come the row that allowed it and this version, as
  /// every lookup here answers. [leasedNow] and [pooled] are as
  /// [webRequestsGrantFor] takes them.
  ReplyGrant? replyGrantFor({
    required ReplyEndpoint replyEndpoint,
    required Map<BotPool, SignIn> leasedNow,
    required Set<SignIn> pooled,
    required TrajectoryAddress? at,
  }) => switch (replyEndpoint) {
    final WebReplyEndpoint web => _webReplyGrant(web, leasedNow, pooled, at),
    final RepliesThroughDriverToAddress driver => _driverReplyGrant(
      driver,
      pooled,
      at,
    ),
  };

  ReplyGrant? _driverReplyGrant(
    RepliesThroughDriverToAddress endpoint,
    Set<SignIn> pooled,
    TrajectoryAddress? at,
  ) {
    if (at == null) return null;
    for (final rule in rules.rules) {
      if (rule case MayReplyThroughDriver(:final goesAs)
          when rule.coversReply(endpoint, at) && !pooled.contains(goesAs)) {
        return (
          to: RepliesThroughDriverToAddress(at.address),
          signIn: goesAs,
          row: rule.name,
          version: entry,
        );
      }
    }
    return null;
  }

  ReplyGrant? _webReplyGrant(
    WebReplyEndpoint endpoint,
    Map<BotPool, SignIn> leasedNow,
    Set<SignIn> pooled,
    TrajectoryAddress? at,
  ) {
    final origin = endpoint.origin;
    final replyRows = [
      for (final rule in rules.rules)
        if (rule case MayMakeWebRequests(:final grant, :final where)
            when where.covers(at))
          if (grant.to case ToOwnReplyEndpoint(:final onOneOf)
              when onOneOf.contains(origin))
            (row: rule.name, goesAs: grant.goesAs),
    ];
    for (final (:row, :goesAs) in replyRows) {
      if (goesAs case GoesAsSignIn(:final signIn)
          when !pooled.contains(signIn)) {
        return (to: endpoint, signIn: signIn, row: row, version: entry);
      }
    }
    for (final (:row, :goesAs) in replyRows) {
      if (goesAs case GoesAsBotLeasedFrom(:final pool)) {
        if (leasedNow[pool] case final leased?) {
          return (to: endpoint, signIn: leased, row: row, version: entry);
        }
      }
    }
    return null;
  }

  /// What this version says about words of [author]'s person, from a
  /// trajectory at [at], crossing to the mission at [mission]:
  /// [CrossingAllowed] under the first covering row whose need has
  /// happened; or refused as [AuthorOnNoList], [NoRowCouldLetItGo], or
  /// [CrossingNeedsFirst], which names what the airlock could ask for. Rows
  /// only add, so a crossing goes when any covering row's need is met.
  /// [mission] is the target's mission address, as [missionAddress] gives
  /// it, never one of its threads.
  ///
  /// [okayedBy] is every account that okayed this exact text in the sending
  /// conversation, and [text] says whether a Projection drew it up. A row
  /// needing an okay is met by one from an account whose person its
  /// [NeedsOkayFrom.who] covers. An account on no one's list okays nothing,
  /// and nor does the author's own person under any of their accounts, so a
  /// row needing an okay always needs someone else's. An allowed crossing
  /// names, for an okay, every person whose okay that row counts, so the
  /// logbook says on whose say-so the words went, whatever order the okays
  /// came in.
  CrossingUnderRules crossingUnderRules({
    required ActorId author,
    required TrajectoryAddress? at,
    required AddressInExternalSystem mission,
    required Set<ActorId> okayedBy,
    required CrossingText text,
  }) {
    final person = rules.people.personOf(author);
    if (person == null) return AuthorOnNoList._(entry);
    final okayers = {
      for (final account in okayedBy) ?rules.people.personOf(account),
    }..remove(person);
    final asks = <CrossingAsk>{};
    for (final rule in rules.rules) {
      if (rule case MaySendToMission(:final needsFirst)
          when rule.coversCrossing(person: person, at: at, mission: mission)) {
        final Set<PersonName> counted;
        switch (needsFirst) {
          case NeedsNothingFirst():
            counted = const {};
          case NeedsProjection():
            if (text != CrossingText.drawnByProjection) {
              asks.add(const AskForProjection._());
              continue;
            }
            counted = const {};
          case NeedsOkayFrom(:final who):
            counted = Set.unmodifiable(okayers.where(who.covers));
            if (counted.isEmpty) {
              final askable = {
                for (final p in rules.people.people)
                  if (p != person && who.covers(p)) p,
              };
              if (askable.isNotEmpty) {
                asks.add(AskOkayFromOneOf._(Set.unmodifiable(askable)));
              }
              continue;
            }
        }
        return CrossingAllowed._(
          row: rule.name,
          author: person,
          met: needsFirst,
          okaysCounted: counted,
          version: entry,
        );
      }
    }
    return asks.isEmpty
        ? NoRowCouldLetItGo._(person, entry)
        : CrossingNeedsFirst._(person, Set.unmodifiable(asks), entry);
  }

  /// Each [GoesAs] a request under [signIn] may be granted by, the one
  /// relying on no lease first.
  static List<GoesAs> _goesAsFor(
    SignIn? signIn,
    Map<BotPool, SignIn> leasedNow,
    Set<SignIn> pooled,
  ) => switch (signIn) {
    null => const [GoesAsNobody()],
    final SignIn signIn => [
      if (!pooled.contains(signIn)) GoesAsSignIn(signIn),
      for (final MapEntry(key: pool, value: leased) in leasedNow.entries)
        if (leased == signIn) GoesAsBotLeasedFrom(pool),
    ],
  };
}

/// What a rules [version] says about a call-settings choice:
/// [ChoiceAllowed], or refused as [ChooserOnNoList] or [NoRowCoversChoice].
/// The airlock records a refusal as well as an allowed choice, so the person
/// can be told why.
sealed class ChoiceUnderRules {
  const ChoiceUnderRules(this.version);

  final EntryId version;
}

/// Allowed under [row], for [person], the chooser's person.
final class ChoiceAllowed extends ChoiceUnderRules {
  const ChoiceAllowed({
    required this.row,
    required this.person,
    required EntryId version,
  }) : super(version);

  final RuleName row;
  final PersonName person;
}

/// Refused: the chooser's account is under no one on the people list, so no
/// row can cover it, not even one for `anyone`.
final class ChooserOnNoList extends ChoiceUnderRules {
  const ChooserOnNoList(super.version);
}

/// Refused: the chooser is [person], and no call-settings row covers their
/// choice there.
final class NoRowCoversChoice extends ChoiceUnderRules {
  const NoRowCoversChoice(this.person, super.version);

  final PersonName person;
}

/// What a rules [version] says about a person's words crossing to another
/// mission: [CrossingAllowed], or refused as [AuthorOnNoList],
/// [NoRowCouldLetItGo] or [CrossingNeedsFirst]. The airlock can tell the
/// person which, and ask for what a [CrossingNeedsFirst] names.
sealed class CrossingUnderRules {
  const CrossingUnderRules(this.version);

  final EntryId version;
}

/// Allowed under [row]: words of [author] may cross, since [met] has
/// happened. For an okay, [okaysCounted] is every person whose okay the row
/// counts; otherwise it is empty.
final class CrossingAllowed extends CrossingUnderRules {
  const CrossingAllowed._({
    required this.row,
    required this.author,
    required this.met,
    required this.okaysCounted,
    required EntryId version,
  }) : super(version);

  final RuleName row;
  final PersonName author;
  final NeedsFirst met;
  final Set<PersonName> okaysCounted;
}

/// Refused: the author's account is under no one on the people list, so no
/// row can cover their words, not even one for `anyone`.
final class AuthorOnNoList extends CrossingUnderRules {
  const AuthorOnNoList._(super.version);
}

/// Refused: the author is [author], and no crossing row could let their
/// words go from there to that mission, whatever happens first. Either no
/// row covers them, or every row that does needs an okay that only the
/// author, whose okay never counts, could give.
final class NoRowCouldLetItGo extends CrossingUnderRules {
  const NoRowCouldLetItGo._(this.author, super.version);

  final PersonName author;
}

/// Not yet: rows cover the crossing, and none's need has happened. Any one
/// of [asks] would let it go, so the airlock may ask for one and ask again.
final class CrossingNeedsFirst extends CrossingUnderRules {
  const CrossingNeedsFirst._(this.author, this.asks, super.version);

  final PersonName author;

  /// Never empty.
  final Set<CrossingAsk> asks;
}

/// Something the airlock can ask for that would let a crossing go:
/// [AskOkayFromOneOf] some people, or [AskForProjection].
sealed class CrossingAsk {
  const CrossingAsk();
}

/// An okay of the exact text from any one of [people]: everyone on the list
/// the row's `okayFrom` covers, except the author. Never empty, and never
/// the author, so every person named is one whose okay would count.
final class AskOkayFromOneOf extends CrossingAsk {
  const AskOkayFromOneOf._(this.people);

  final Set<PersonName> people;

  @override
  bool operator ==(Object other) =>
      other is AskOkayFromOneOf &&
      other.people.length == people.length &&
      other.people.containsAll(people);

  @override
  int get hashCode => Object.hashAllUnordered(people);
}

/// The text drawn up by a Projection, in place of relaying it.
final class AskForProjection extends CrossingAsk {
  const AskForProjection._();

  @override
  bool operator ==(Object other) => other is AskForProjection;

  @override
  int get hashCode => (AskForProjection).hashCode;
}

/// What a model call goes as, and why: [FromStartingModel] when no one
/// chose, [ChosenUnderRow] when the newest choice still stands, or
/// [WithdrawnToStartingModel] when the rules no longer cover it. [D] is the
/// airlock's decision on a choice, which already names its row.
sealed class CallSettingsGrant<D> {
  const CallSettingsGrant();
}

/// No one chose, so the call goes as [startingModel], from [version].
final class FromStartingModel<D> extends CallSettingsGrant<D> {
  const FromStartingModel(this.version, this.startingModel);

  final EntryId version;
  final ModelAndSignIn startingModel;
}

/// The call goes as the choice [decision] allowed.
final class ChosenUnderRow<D> extends CallSettingsGrant<D> {
  const ChosenUnderRow(this.decision, this.version);

  final D decision;

  /// The version whose row still covered the choice, so the call's record
  /// relies on it as well as on the decision.
  final EntryId version;
}

/// The row [decision] named no longer covers its choice in [version], so
/// the call goes as that version's [startingModel], and the record says
/// which choice was withdrawn so the person can be told.
final class WithdrawnToStartingModel<D> extends CallSettingsGrant<D> {
  const WithdrawnToStartingModel(
    this.decision,
    this.version,
    this.startingModel,
  );

  final D decision;
  final EntryId version;
  final ModelAndSignIn startingModel;
}

/// What [read] returns, with any [JsonFieldException] it throws named under
/// [field]: checked_json names a key relative to the object it was read
/// from, and an operator fixing a file needs the whole path. One already
/// named under [field] passes through.
T _under<T>(String field, T Function() read) {
  try {
    return read();
  } on JsonFieldException catch (e) {
    if (e.field.startsWith('$field.')) rethrow;
    throw JsonFieldException('$field.${e.field}', e.wanted);
  }
}

/// The people [who] names.
Iterable<PersonName> _peopleIn(Who who) => switch (who) {
  Anyone() => const [],
  Person(:final name) => [name],
};

/// The one case [raw] names, an object with exactly one key from [cases],
/// and that key's value; a [FormatException] naming [field] otherwise.
(K, Object?) _soleCase<K extends Enum>(
  Object? raw,
  String field,
  List<K> cases,
) {
  final object =
      JsonObject.parse(raw) ??
      (throw refused(field, 'not a word, nor an object'));
  if (object.keys.length != 1) {
    throw refused(field, 'not one of ${cases.map((c) => c.name).join(', ')}');
  }
  final key = object.keys.single;
  return (oneOf(cases, key, field), object.raw(key));
}

PersonName _personName(Object? raw, String field) =>
    (raw is String ? PersonName.parse(raw) : null) ??
    (throw refused('$field.person', 'not a person\'s name'));

AddressInExternalSystem _address(Object? raw, String field) =>
    (raw is String ? AddressInExternalSystem.parse(raw) : null) ??
    (throw refused(field, 'not an address'));
