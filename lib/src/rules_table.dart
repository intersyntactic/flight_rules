import 'dart:math' as math;

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show
        AddressInExternalSystem,
        AnsweredCardShape,
        ApprovalCardShape,
        BodiesToPinnedConversation,
        ChangedMessageSegment,
        FixedPart,
        LiteralBase,
        LiteralSegment,
        LiveTextShape,
        MessageKind,
        NoticeShape,
        ObjectPart,
        OrdinaryPostShape,
        PinName,
        PinnedBase,
        PinnedSegment,
        PostAddress,
        PostAsWebRequests,
        PostEndpoint,
        PostShape,
        missionAddress;
import 'package:is_model_vocabulary/is_model_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show ActorId, EntryId, PersonAccounts, PersonName, RuleName;
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart'
    show Args, ProgramName, RunTimeLimit, StdoutRoute;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show
        ChangingMethod,
        FollowsNoRedirect,
        KeepsJsonFields,
        SavesBodyToFile,
        SendsBuiltFile,
        RedirectRule,
        RedirectsTo,
        ResponseBodyRule,
        encodeResponseBodyRule;

import 'ask_whether_to_go_on_text.dart';
import 'grants.dart';
import 'path_pattern.dart' show decodedSegments, holdsABlank, prefixesMeet;
import 'program_grants.dart';
import 'read_strictly.dart';
import 'settings_by_place.dart';

/// Where a trajectory's conversation is: its own [address], and the
/// [containingAddress] it sits inside, such as a thread's channel, or null
/// for a chat with no threads. The two are what [missionAddress] takes.
/// [postEndpoint] is where posts into that conversation go, or null when
/// its relay named none. The caller builds all three from the one entry
/// that started the trajectory, so a post goes to the endpoint named with
/// its address, never one passed apart from it.
typedef TrajectoryAddress = ({
  AddressInExternalSystem address,
  AddressInExternalSystem? containingAddress,
  PostEndpoint? postEndpoint,
});

/// A post the rules allow: drawn in [shape], sent to [to] as [account],
/// under the [goesAs] its row names, and [row] and [version] what allowed
/// it.
typedef PostGrant<S extends PostShape> = ({
  S shape,
  PostEndpoint to,
  Account account,
  GoesAs goesAs,
  RuleName row,
  EntryId version,
});

/// The row and version that let a fetch go, the redirects it may follow and
/// the rows that add them, and what of the response it keeps.
typedef FetchGrant = ({
  RuleName row,
  EntryId version,
  RedirectRule redirects,
  Set<RuleName> redirectRows,
  ResponseBodyRule keeps,
});

/// As [FetchGrant], for a fetch whose body is saved to a file as [saves]
/// says.
typedef SavingToFileGrant = ({
  RuleName row,
  EntryId version,
  RedirectRule redirects,
  Set<RuleName> redirectRows,
  SavesBodyToFile saves,
});

/// The row and version that let a web request go, the redirects it may
/// follow, and what of the response it keeps.
typedef WebRequestGrant = ({
  RuleName row,
  EntryId version,
  RedirectRule redirects,
  ResponseBodyRule keeps,
});

/// The row and version that let a creation from a built file go, the
/// account it goes as, the cap on the file, and what of the answer it keeps.
typedef CreateFromBuiltFileGrant = ({
  RuleName row,
  EntryId version,
  Account account,
  SendsBuiltFile sendsBuiltFile,
  KeepsJsonFields keeps,
});

/// The row and version that let a program run, how long it may take (null
/// for the driver's own limit), where its stdout goes, and the stdin rule
/// its arguments met.
typedef RunGrant = ({
  RuleName row,
  EntryId version,
  RunTimeLimit? timeLimit,
  StdoutRoute stdout,
  StdinRule stdin,
});

/// What a row that covers an action says of it: [GrantedNow], or
/// [GrantedOnceOkayed]. Neither the grant nor its row can be read without
/// first telling the two apart, so no caller lets an action go by
/// overlooking that it needs an okay.
sealed class GrantUnderRules<G> {
  const GrantUnderRules();
}

/// The action may go now, as [grant] says.
final class GrantedNow<G> extends GrantUnderRules<G> {
  const GrantedNow._(this.grant);

  final G grant;
}

/// The action may go as [grant] says, once a person okays it as [needs]
/// says. [RulesTable.personWhoMayOkay] says whether an account's okay
/// counts.
final class GrantedOnceOkayed<G> extends GrantUnderRules<G> {
  const GrantedOnceOkayed._(this.grant, this.needs, this.people);

  final G grant;
  final NeedsOkayFrom needs;

  /// Everyone whose okay would count. Never empty.
  final Set<PersonName> people;
}

/// Whose action or okay a row covers: [Anyone] named, one [Person], or
/// [AnyOfPeople].
sealed class Who {
  const Who();

  /// [json] as a rules file writes it: the bare word `anyone`, or
  /// `{person: name}`, or `{people: [name, name]}`. A person is always an
  /// object, so a person named `anyone` can't be read as the keyword.
  static Who fromJson(JsonValue json) {
    const wanted = WantedPhrase(
      '"anyone", {"person": name} or {"people": [name, name]}',
    );
    return switch (wordOrNull(json, _WhoWord.values, wanted)) {
      _WhoWord.anyone => const Anyone(),
      null => switch (soleCase(json, _WhoCase.values, wanted)) {
        (_WhoCase.person, final named) => Person(
          named.parsed(
            'person',
            PersonName.parse,
            const WantedPhrase("a person's name"),
          ),
        ),
        (_WhoCase.people, final named) => _anyOf(named.value('people')),
      },
    };
  }

  static AnyOfPeople _anyOf(JsonValue json) {
    final names = json.asList();
    final people = AnyOfPeople.of([
      for (final name in names)
        name.asParsed(PersonName.parse, const WantedPhrase("a person's name")),
    ]);
    if (people == null || people.names.length != names.length) {
      throw JsonFieldException.at(
        json.path,
        const WantedPhrase('two or more people, each once'),
      );
    }
    return people;
  }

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

/// Any one of [names], two or more: one person is a [Person].
final class AnyOfPeople extends Who {
  const AnyOfPeople._(this.names);

  /// [names] as a set, or null for fewer than two.
  static AnyOfPeople? of(Iterable<PersonName> names) {
    final set = Set<PersonName>.unmodifiable(names);
    return set.length < 2 ? null : AnyOfPeople._(set);
  }

  final Set<PersonName> names;

  @override
  bool covers(PersonName? person) => names.contains(person);

  @override
  bool operator ==(Object other) =>
      other is AnyOfPeople &&
      other.names.length == names.length &&
      other.names.containsAll(names);

  @override
  int get hashCode => Object.hashAllUnordered(names);

  @override
  Object toJson() => {
    _WhoCase.people.name: [for (final name in names) name.toJson()],
  };
}

enum _WhoWord { anyone }

enum _WhoCase { person, people }

/// Which conversations a row covers: [Anywhere], [InMission] for every
/// trajectory in a mission, or [AtTrajectoryAddress] for one trajectory.
sealed class Where {
  const Where();

  /// [json] as a rules file writes it: the bare word `anywhere`,
  /// `{inMission: address}` or `{atTrajectoryAddress: address}`.
  static Where fromJson(JsonValue json) {
    const wanted = WantedPhrase(
      '"anywhere", {"inMission": address} or '
      '{"atTrajectoryAddress": address}',
    );
    return switch (wordOrNull(json, _WhereWord.values, wanted)) {
      _WhereWord.anywhere => const Anywhere(),
      null => switch (soleCase(json, _WhereCase.values, wanted)) {
        (_WhereCase.inMission, final named) => InMission(
          _address(named.value('inMission')),
        ),
        (_WhereCase.atTrajectoryAddress, final named) => AtTrajectoryAddress(
          _address(named.value('atTrajectoryAddress')),
        ),
      },
    };
  }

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

/// Every trajectory in the mission at [mission], as [missionAddress] groups
/// them, so the docking station and the rules can't disagree about which
/// mission a trajectory is in.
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

/// The one trajectory whose own address is [address], such as a Slack or
/// Teams thread, or a WhatsApp chat. Some addresses exist only once someone
/// has posted, so this row may be written after its trajectory starts.
final class AtTrajectoryAddress extends Where {
  const AtTrajectoryAddress(this.address);

  final AddressInExternalSystem address;

  @override
  bool covers(TrajectoryAddress? at) => at?.address == address;

  @override
  bool operator ==(Object other) =>
      other is AtTrajectoryAddress && other.address == address;

  @override
  int get hashCode => address.hashCode;

  @override
  Object toJson() => {_WhereCase.atTrajectoryAddress.name: address.value};
}

enum _WhereWord { anywhere }

enum _WhereCase { inMission, atTrajectoryAddress }

/// Which models a call-settings row lets a person choose: [AnyModel], or
/// [OneOfModels].
sealed class ModelsAllowed {
  const ModelsAllowed();

  /// [json] as a rules file writes it: the bare word `any`, or a list of at
  /// least one model.
  static ModelsAllowed fromJson(JsonValue json) {
    const wanted = WantedPhrase('"any", nor a list of at least one model');
    return switch (wordOrNull(json, _AnyWord.values, wanted)) {
      _AnyWord.any => const AnyModel(),
      null when json is JsonList =>
        OneOfModels.of([
              for (final model in json)
                model.asParsed(
                  ModelName.parse,
                  const WantedPhrase('a model id'),
                ),
            ]) ??
            (throw JsonFieldException.at(json.path, wanted)),
      null => throw JsonFieldException.at(json.path, wanted),
    };
  }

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

  /// [json] as a rules file writes it: the bare word `any`, or
  /// `{upTo: level}`. A level is a bare word too, so a limit is always an
  /// object and no level can be read as `any`.
  static EffortAllowed fromJson(JsonValue json) {
    const wanted = WantedPhrase('"any" or {"upTo": level}');
    return switch (wordOrNull(json, _AnyWord.values, wanted)) {
      _AnyWord.any => const AnyEffort(),
      null => switch (soleCase(json, _EffortCase.values, wanted)) {
        (_EffortCase.upTo, final named) =>
          EffortUpTo.of(
                named.parsed(
                  'upTo',
                  Effort.parse,
                  const WantedPhrase('an effort level'),
                ),
              ) ??
              (throw JsonFieldException.at(
                named.path.named('upTo'),
                const WantedPhrase('an effort level this code knows'),
              )),
      },
    };
  }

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

  /// [json] as a rules file writes it: the bare word `anyMission`, or
  /// `{mission: address}`.
  static MissionsReached fromJson(JsonValue json) {
    const wanted = WantedPhrase('"anyMission" or {"mission": address}');
    return switch (wordOrNull(json, _MissionWord.values, wanted)) {
      _MissionWord.anyMission => const ToAnyMission(),
      null => switch (soleCase(json, _MissionCase.values, wanted)) {
        (_MissionCase.mission, final named) => ToMission(
          _address(named.value('mission')),
        ),
      },
    };
  }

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

/// What must happen before an action a row covers goes: [NeedsNothingFirst],
/// or [NeedsOkayFrom] someone.
sealed class NeedsFirst {
  const NeedsFirst();

  /// [json] as a rules file writes it: the bare word `nothing`, or
  /// `{okayFrom: {who: who, answerWithinSeconds: n}}`.
  static NeedsFirst fromJson(JsonValue json) {
    const wanted = WantedPhrase(
      '"nothing" or {"okayFrom": {"who": who, "answerWithinSeconds": n}}',
    );
    return switch (wordOrNull(json, _NeedsWord.values, wanted)) {
      _NeedsWord.nothing => const NeedsNothingFirst(),
      null => switch (soleCase(json, _NeedsCase.values, wanted)) {
        (_NeedsCase.okayFrom, final named) => named.decoded(
          'okayFrom',
          _okayFrom,
        ),
      },
    };
  }

  static NeedsOkayFrom _okayFrom(JsonObject json) {
    exactly(json, const [.constant('who'), .constant('answerWithinSeconds')]);
    return NeedsOkayFrom(
      Who.fromJson(json.value('who')),
      answerWithin:
          AnswerWithin.ofSeconds(json.integer('answerWithinSeconds')) ??
          (throw JsonFieldException.at(
            json.path.named('answerWithinSeconds'),
            const WantedPhrase('from 1 to ${AnswerWithin._mostSeconds}'),
          )),
    );
  }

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

/// Someone [who] covers okays that exact action, in the conversation it was
/// proposed in, no later than [answerWithin] after being asked. The rules
/// have no clock, so the caller judges whether an okay came in time.
final class NeedsOkayFrom extends NeedsFirst {
  const NeedsOkayFrom(this.who, {required this.answerWithin});

  final Who who;
  final AnswerWithin answerWithin;

  @override
  bool operator ==(Object other) =>
      other is NeedsOkayFrom &&
      other.who == who &&
      other.answerWithin == answerWithin;

  @override
  int get hashCode => Object.hash(who, answerWithin);

  @override
  Object toJson() => {
    _NeedsCase.okayFrom.name: {
      'who': who.toJson(),
      'answerWithinSeconds': answerWithin.seconds,
    },
  };
}

/// How long a person has to okay an action once asked: whole seconds, from
/// one to [longest].
final class AnswerWithin {
  const AnswerWithin._(this.seconds);

  static const _mostSeconds = 30 * 24 * 60 * 60;

  static const longest = Duration(seconds: _mostSeconds);

  /// [seconds] as a limit, or null outside one to [longest].
  static AnswerWithin? ofSeconds(int seconds) =>
      seconds < 1 || seconds > _mostSeconds ? null : AnswerWithin._(seconds);

  final int seconds;

  Duration get duration => Duration(seconds: seconds);

  @override
  bool operator ==(Object other) =>
      other is AnswerWithin && other.seconds == seconds;

  @override
  int get hashCode => seconds.hashCode;

  @override
  String toString() => '${seconds}s';
}

enum _NeedsWord { nothing }

enum _NeedsCase { okayFrom }

/// One row of a [RulesTable]: it grants one thing, [where], under its [name].
/// Each kind carries only the columns it uses, so a row the flight director
/// couldn't enforce can't be built: a fetch row names no person, and a
/// call-settings row needs nothing first, since the person choosing is the one
/// acting.
sealed class Rule {
  const Rule(this.name, this.where);

  /// The row's name, unique in its table, which a decision records as what
  /// allowed it.
  final RuleName name;

  final Where where;

  /// [json] read back as a row.
  static Rule fromJson(JsonObject json) {
    final allows = json.object('allows');
    final kindName = allows.string('kind');
    if (_RemovedRuleKind.values.asNameMap()[kindName] case final removed?) {
      throw JsonFieldException.at(allows.path.named('kind'), removed.wanted);
    }
    final kind = allows.oneOf('kind', _RuleKind.values, (kind) => kind.name);
    exactly(json, switch (kind) {
      _RuleKind.chooseCallSettings => const [
        .constant('name'),
        .constant('who'),
        .constant('where'),
        .constant('allows'),
      ],
      _RuleKind.sendToMission => const [
        .constant('name'),
        .constant('who'),
        .constant('where'),
        .constant('allows'),
        .constant('needsFirst'),
      ],
      _RuleKind.fetch ||
      _RuleKind.makeWebRequests ||
      _RuleKind.post ||
      _RuleKind.fetchFromAnyAddress ||
      _RuleKind.makeWebRequestsToAnyAddress ||
      _RuleKind.createFromBuiltFile ||
      _RuleKind.runProgram => const [
        .constant('name'),
        .constant('where'),
        .constant('allows'),
        .constant('needsFirst'),
      ],
      _RuleKind.postApprovalCard ||
      _RuleKind.postRefusalNotice ||
      _RuleKind.stream ||
      _RuleKind.followRedirect => const [
        .constant('name'),
        .constant('where'),
        .constant('allows'),
      ],
    });
    final name = json.parsed(
      'name',
      RuleName.parse,
      const WantedPhrase('a row name'),
    );
    final where = Where.fromJson(json.value('where'));
    Who who() => Who.fromJson(json.value('who'));
    NeedsFirst needsFirst() => NeedsFirst.fromJson(json.value('needsFirst'));
    T grant<T>(T Function(JsonObject json) read) =>
        allows.decoded('grant', read);
    PostShapeName shape() => allows.parsed(
      'shape',
      PostShapeName.parse,
      const WantedPhrase('a post shape name'),
    );
    GoesAs goesAs() => allows.decoded('goesAs', GoesAs.fromJson);
    JsonFieldException goesAsNobody() => JsonFieldException.at(
      allows.path.named('goesAs'),
      const WantedPhrase('an account, as it must be for what is posted'),
    );

    switch (kind) {
      case _RuleKind.chooseCallSettings:
        exactly(allows, const [
          .constant('kind'),
          .constant('account'),
          .constant('models'),
          .constant('effort'),
        ]);
        return MayChooseCallSettings(
          name: name,
          who: who(),
          where: where,
          account: allows.parsed(
            'account',
            Account.parse,
            const WantedPhrase('an account'),
          ),
          models: ModelsAllowed.fromJson(allows.value('models')),
          effort: EffortAllowed.fromJson(allows.value('effort')),
        );
      case _RuleKind.sendToMission:
        exactly(allows, const [.constant('kind'), .constant('to')]);
        return MaySendToMission(
          name: name,
          who: who(),
          where: where,
          to: MissionsReached.fromJson(allows.value('to')),
          needsFirst: needsFirst(),
        );
      case _RuleKind.fetch:
        exactly(allows, const [.constant('kind'), .constant('grant')]);
        return MayFetch(
          name: name,
          where: where,
          grant: grant(GrantToFetch.fromJson),
          needsFirst: needsFirst(),
        );
      case _RuleKind.makeWebRequests:
        exactly(allows, const [.constant('kind'), .constant('grant')]);
        return MayMakeWebRequests(
          name: name,
          where: where,
          grant: grant(GrantToMakeWebRequests.fromJson),
          needsFirst: needsFirst(),
        );
      case _RuleKind.post:
        exactly(allows, const [
          .constant('kind'),
          .constant('goesAs'),
          .constant('shape'),
        ]);
        return MayPost.of(
              name: name,
              where: where,
              goesAs: goesAs(),
              shape: shape(),
              needsFirst: needsFirst(),
            ) ??
            (throw goesAsNobody());
      case _RuleKind.postApprovalCard:
        exactly(allows, const [
          .constant('kind'),
          .constant('goesAs'),
          .constant('shape'),
          .constant('answeredShape'),
        ]);
        return MayPostApprovalCard.of(
              name: name,
              where: where,
              goesAs: goesAs(),
              shape: shape(),
              answeredShape: allows.parsed(
                'answeredShape',
                PostShapeName.parse,
                const WantedPhrase('a post shape name'),
              ),
            ) ??
            (throw goesAsNobody());
      case _RuleKind.postRefusalNotice:
        exactly(allows, const [
          .constant('kind'),
          .constant('goesAs'),
          .constant('shape'),
        ]);
        return MayPostRefusalNotice.of(
              name: name,
              where: where,
              goesAs: goesAs(),
              shape: shape(),
            ) ??
            (throw goesAsNobody());
      case _RuleKind.stream:
        exactly(allows, const [
          .constant('kind'),
          .constant('goesAs'),
          .constant('shape'),
        ]);
        return MayStream.of(
              name: name,
              where: where,
              goesAs: goesAs(),
              shape: shape(),
            ) ??
            (throw goesAsNobody());
      case _RuleKind.followRedirect:
        exactly(allows, const [.constant('kind'), .constant('to')]);
        final sites = allows.value('to').asList();
        final to =
            RedirectsTo.of([
              for (final site in sites)
                HttpsOrigin.of(decodeOrigin(site)) ??
                    (throw JsonFieldException.at(
                      site.path,
                      const WantedPhrase('an https origin'),
                    )),
            ]) ??
            (throw JsonFieldException.at(
              sites.path,
              const WantedPhrase('one or more https origins'),
            ));
        if (to.sites.length != sites.length) {
          throw JsonFieldException.at(
            sites.path,
            const WantedPhrase('a list naming each site once'),
          );
        }
        return MayFollowRedirect(name: name, where: where, to: to);
      case _RuleKind.fetchFromAnyAddress:
        exactly(allows, const [.constant('kind'), .constant('keeps')]);
        return MayFetchFromAnyAddress(
          name: name,
          where: where,
          keeps: readKeeps(allows),
          needsFirst: needsFirst(),
        );
      case _RuleKind.makeWebRequestsToAnyAddress:
        exactly(allows, const [.constant('kind'), .constant('keeps')]);
        return MayMakeWebRequestsToAnyAddress(
          name: name,
          where: where,
          keeps: readKeeps(allows),
          needsFirst: needsFirst(),
        );
      case _RuleKind.createFromBuiltFile:
        exactly(allows, const [.constant('kind'), .constant('grant')]);
        return MayCreateFromBuiltFile(
          name: name,
          where: where,
          grant: grant(GrantToCreateFromBuiltFile.fromJson),
          needsFirst: needsFirst(),
        );
      case _RuleKind.runProgram:
        exactly(allows, const [.constant('kind'), .constant('grant')]);
        return MayRunProgram(
          name: name,
          where: where,
          grant: grant(GrantToRunProgram.fromJson),
          needsFirst: needsFirst(),
        );
    }
  }

  /// Every person the row names, in `who` or in what it needs first.
  Iterable<PersonName> get peopleNamed;

  JsonObject toJson();
}

/// A person [who] covers may choose to have calls go as [account], with a
/// model [models] covers, at an effort [effort] covers.
final class MayChooseCallSettings extends Rule {
  const MayChooseCallSettings({
    required RuleName name,
    required this.who,
    required Where where,
    required this.account,
    required this.models,
    required this.effort,
  }) : super(name, where);

  _RuleKind get _kind => _RuleKind.chooseCallSettings;

  final Who who;
  final Account account;
  final ModelsAllowed models;
  final EffortAllowed effort;

  /// Whether the row lets [person], in a trajectory at [at], choose
  /// [settings] at [effortChosen].
  bool coversChoice({
    required PersonName? person,
    required TrajectoryAddress? at,
    required ModelAndAccount settings,
    required Effort effortChosen,
  }) =>
      who.covers(person) &&
      where.covers(at) &&
      settings.account == account &&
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
      'account': account.name,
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
    ..._peopleNeeded(needsFirst),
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

/// A row that lets a trajectory act, and says what must happen before each
/// action it covers goes. A row a person acts under ([MayChooseCallSettings])
/// or that is no action of its own ([MayFollowRedirect], [MayPostApprovalCard],
/// [MayStream]) isn't one, so none of those can need an okay.
sealed class RuleThatMayNeedOkay extends Rule {
  const RuleThatMayNeedOkay(super.name, super.where, this.needsFirst);

  final NeedsFirst needsFirst;

  @override
  Iterable<PersonName> get peopleNamed => _peopleNeeded(needsFirst);
}

/// A trajectory may fetch as [grant] lets it.
final class MayFetch extends RuleThatMayNeedOkay {
  const MayFetch({
    required RuleName name,
    required Where where,
    required this.grant,
    required NeedsFirst needsFirst,
  }) : super(name, where, needsFirst);

  _RuleKind get _kind => _RuleKind.fetch;

  final GrantToFetch grant;

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'grant': grant.toJson()},
    'needsFirst': needsFirst.toJson(),
  });
}

/// A trajectory's tools may make web requests as [grant] lets them.
final class MayMakeWebRequests extends RuleThatMayNeedOkay {
  const MayMakeWebRequests({
    required RuleName name,
    required Where where,
    required this.grant,
    required NeedsFirst needsFirst,
  }) : super(name, where, needsFirst);

  _RuleKind get _kind => _RuleKind.makeWebRequests;

  final GrantToMakeWebRequests grant;

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'grant': grant.toJson()},
    'needsFirst': needsFirst.toJson(),
  });
}

/// A trajectory may post into its own conversation as [goesAs], drawn in
/// the table's post shape named [shape]. The shape's platform says which
/// conversations' posts the row covers, so one row never covers a post to
/// a platform its shape can't be drawn for.
final class MayPost extends RuleThatMayNeedOkay {
  const MayPost._({
    required RuleName name,
    required Where where,
    required this.goesAs,
    required this.shape,
    required NeedsFirst needsFirst,
  }) : super(name, where, needsFirst);

  /// The row; null when [goesAs] is [GoesAsNobody], since a post is always
  /// sent as someone.
  static MayPost? of({
    required RuleName name,
    required Where where,
    required GoesAs goesAs,
    required PostShapeName shape,
    required NeedsFirst needsFirst,
  }) => goesAs is GoesAsNobody
      ? null
      : MayPost._(
          name: name,
          where: where,
          goesAs: goesAs,
          shape: shape,
          needsFirst: needsFirst,
        );

  _RuleKind get _kind => _RuleKind.post;

  /// Whom the post is sent as. Never [GoesAsNobody].
  final GoesAs goesAs;

  /// The name, in the table's post shapes, of the shape a post is drawn in.
  final PostShapeName shape;

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {
      'kind': _kind.name,
      'goesAs': goesAs.toJson(),
      'shape': shape.value,
    },
    'needsFirst': needsFirst.toJson(),
  });
}

/// A trajectory's own conversation may be shown an approval card as
/// [goesAs], drawn in the table's card shape named [shape], asking a person
/// to okay an action another row covers. A card's texts are the flight
/// director's, except the agent's own reason.
///
/// The row has no `needsFirst`, so a card never waits for a card.
final class MayPostApprovalCard extends Rule {
  const MayPostApprovalCard._({
    required RuleName name,
    required Where where,
    required this.goesAs,
    required this.shape,
    required this.answeredShape,
  }) : super(name, where);

  /// The row; null when [goesAs] is [GoesAsNobody], since a card is always
  /// sent as someone.
  static MayPostApprovalCard? of({
    required RuleName name,
    required Where where,
    required GoesAs goesAs,
    required PostShapeName shape,
    required PostShapeName answeredShape,
  }) => goesAs is GoesAsNobody
      ? null
      : MayPostApprovalCard._(
          name: name,
          where: where,
          goesAs: goesAs,
          shape: shape,
          answeredShape: answeredShape,
        );

  _RuleKind get _kind => _RuleKind.postApprovalCard;

  /// Whom the card is sent as, as [MayPost.goesAs].
  final GoesAs goesAs;

  /// The name, in the table's post shapes, of the card shape.
  final PostShapeName shape;

  /// The name of the shape that replaces the card once it is answered, for
  /// everyone. Required, so no card can go out with nothing to replace it.
  final PostShapeName answeredShape;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {
      'kind': _kind.name,
      'goesAs': goesAs.toJson(),
      'shape': shape.value,
      'answeredShape': answeredShape.value,
    },
  });
}

/// A trajectory's own conversation may be told that something was refused, as
/// [goesAs], drawn in the table's notice shape named [shape]. The sentence is
/// one of the flight director's own, never the agent's words.
///
/// The row has no `needsFirst`, so a notice goes out even where the agent's
/// posts need an okay. [RulesVersion.refusalsToldAt] says which refusals it is
/// used for.
final class MayPostRefusalNotice extends Rule {
  const MayPostRefusalNotice._({
    required RuleName name,
    required Where where,
    required this.goesAs,
    required this.shape,
  }) : super(name, where);

  /// The row; null when [goesAs] is [GoesAsNobody], since a notice is always
  /// sent as someone.
  static MayPostRefusalNotice? of({
    required RuleName name,
    required Where where,
    required GoesAs goesAs,
    required PostShapeName shape,
  }) => goesAs is GoesAsNobody
      ? null
      : MayPostRefusalNotice._(
          name: name,
          where: where,
          goesAs: goesAs,
          shape: shape,
        );

  _RuleKind get _kind => _RuleKind.postRefusalNotice;

  /// Whom the notice is sent as, as [MayPost.goesAs].
  final GoesAs goesAs;

  /// The name, in the table's post shapes, of the notice shape.
  final PostShapeName shape;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {
      'kind': _kind.name,
      'goesAs': goesAs.toJson(),
      'shape': shape.value,
    },
  });
}

/// A model call's text may stream into the trajectory's own conversation as
/// [goesAs] while the call runs, before anyone has seen the whole answer.
/// Each message is the whole text so far, drawn in the table's shape named
/// [shape], and replaces the one before; an empty one withdraws the text.
///
/// The row has no `needsFirst`, since a stream can't wait for a person. So a
/// table can't hold it beside a post row that needs an okay for the same
/// conversation: the words would be out before anyone okayed them.
final class MayStream extends Rule {
  const MayStream._({
    required RuleName name,
    required Where where,
    required this.goesAs,
    required this.shape,
  }) : super(name, where);

  /// The row; null when [goesAs] is [GoesAsNobody], since a streamed message
  /// is always sent as someone.
  static MayStream? of({
    required RuleName name,
    required Where where,
    required GoesAs goesAs,
    required PostShapeName shape,
  }) => goesAs is GoesAsNobody
      ? null
      : MayStream._(name: name, where: where, goesAs: goesAs, shape: shape);

  _RuleKind get _kind => _RuleKind.stream;

  /// Whom each message is sent as, as [MayPost.goesAs].
  final GoesAs goesAs;

  final PostShapeName shape;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {
      'kind': _kind.name,
      'goesAs': goesAs.toJson(),
      'shape': shape.value,
    },
  });
}

/// The name a rules table gives one of its post shapes, which its post rows
/// name: a letter or `_`, then up to 63 letters, digits or `_`.
final class PostShapeName {
  const PostShapeName._(this.value);

  static final _alphabet = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');

  /// [s] as a shape name; null unless it fits the alphabet.
  static PostShapeName? parse(String s) =>
      _alphabet.hasMatch(s) ? PostShapeName._(s) : null;

  final String value;

  @override
  bool operator ==(Object other) =>
      other is PostShapeName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// A fetch by a trajectory this row covers, whose grant follows no redirect
/// of its own, may follow one redirect to any of [to]'s sites, fetched under
/// no account: the sites that serve a signed download, such as the
/// SharePoint site a Graph `/content` read answers with. Every such row
/// covering a trajectory adds its sites, so no row is ever chosen over
/// another, and a trajectory no row covers follows no redirect its grant
/// doesn't.
final class MayFollowRedirect extends Rule {
  const MayFollowRedirect({
    required RuleName name,
    required Where where,
    required this.to,
  }) : super(name, where);

  _RuleKind get _kind => _RuleKind.followRedirect;

  /// The sites a fetch may be sent on to.
  final RedirectsTo to;

  @override
  Iterable<PersonName> get peopleNamed => const [];

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {
      'kind': _kind.name,
      'to': [for (final site in to.sites) encodeOrigin(site.origin)],
    },
  });
}

/// A trajectory may fetch from any address, under no account, following no
/// redirect of its own (only those of [MayFollowRedirect] rows covering the
/// trajectory): for one person's own box, where they trust the agent with
/// everything. The row has no account column, so it can never hand a
/// account to a site the agent names; a fetch as someone still needs a
/// [MayFetch] row for its site.
final class MayFetchFromAnyAddress extends RuleThatMayNeedOkay {
  const MayFetchFromAnyAddress({
    required RuleName name,
    required Where where,
    required this.keeps,
    required NeedsFirst needsFirst,
  }) : super(name, where, needsFirst);

  /// What of a response's body reaches the trajectory, as
  /// [GrantToFetch.keeps].
  final ResponseBodyRule keeps;

  _RuleKind get _kind => _RuleKind.fetchFromAnyAddress;

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'keeps': encodeResponseBodyRule(keeps)},
    'needsFirst': needsFirst.toJson(),
  });
}

/// A trajectory's tools may make web requests to any address, under no
/// account, following no redirect at all: [MayFollowRedirect] rows reach
/// fetches only.
final class MayMakeWebRequestsToAnyAddress extends RuleThatMayNeedOkay {
  const MayMakeWebRequestsToAnyAddress({
    required RuleName name,
    required Where where,
    required this.keeps,
    required NeedsFirst needsFirst,
  }) : super(name, where, needsFirst);

  /// What of a response's body reaches the trajectory, as
  /// [GrantToMakeWebRequests.keeps].
  final ResponseBodyRule keeps;

  _RuleKind get _kind => _RuleKind.makeWebRequestsToAnyAddress;

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'keeps': encodeResponseBodyRule(keeps)},
    'needsFirst': needsFirst.toJson(),
  });
}

/// A trajectory may create things from a built file as [grant] lets it, and
/// never replace one: every path it reaches carries the grant's
/// [GrantToCreateFromBuiltFile.refusesOverwriteBy].
final class MayCreateFromBuiltFile extends RuleThatMayNeedOkay {
  const MayCreateFromBuiltFile({
    required RuleName name,
    required Where where,
    required this.grant,
    required NeedsFirst needsFirst,
  }) : super(name, where, needsFirst);

  _RuleKind get _kind => _RuleKind.createFromBuiltFile;

  final GrantToCreateFromBuiltFile grant;

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'grant': grant.toJson()},
    'needsFirst': needsFirst.toJson(),
  });
}

/// A trajectory may run a program as [grant] lets it, when its makeup
/// lets it run that program too: both must allow a run.
final class MayRunProgram extends RuleThatMayNeedOkay {
  const MayRunProgram({
    required RuleName name,
    required Where where,
    required this.grant,
    required NeedsFirst needsFirst,
  }) : super(name, where, needsFirst);

  _RuleKind get _kind => _RuleKind.runProgram;

  final GrantToRunProgram grant;

  @override
  JsonObject toJson() => JsonObject.of({
    'name': name.toJson(),
    'where': where.toJson(),
    'allows': {'kind': _kind.name, 'grant': grant.toJson()},
    'needsFirst': needsFirst.toJson(),
  });
}

/// How [a] and [b] could both grant one fetch, one web request, one creation
/// from a built file, or one run, for a trajectory both cover: `could grant the
/// same request` to an address both reach, or `names the same program`. Null
/// when they can't. Fetch and web-request rows going as different [GoesAs]
/// never compete, since a request names the one it goes as; two creation rows
/// compete whoever they go as, since their lookup answers with the account.
String? _clashBetween(Rule a, Rule b) {
  if (!_couldCoverOneTrajectory(a.where, b.where)) return null;
  // Two rows running one program compete, so no row's order decides where
  // its stdout goes or how long it may run.
  if ((a, b) case (MayRunProgram(grant: final x), MayRunProgram(grant: final y))
      when x.program == y.program) {
    return 'names the same program';
  }
  return switch ((_requestGrantOf(a), _requestGrantOf(b))) {
    (final x?, final y?) when x.couldGrantOneRequestWith(y) =>
      'could grant the same request',
    _ => null,
  };
}

/// Whether [a] and [b] are both post rows, both approval-card rows, or both
/// stream rows, that could cover one trajectory with shapes that fit the same
/// endpoints, so either could grant one post. They compete whatever each goes
/// as, since a post names no account before it is granted.
bool _couldGrantOnePost(Rule a, Rule b, Map<PostShapeName, PostShape> shapes) {
  if ((a, b)
      case (MayPost(shape: final x), MayPost(shape: final y)) ||
          (
            MayPostApprovalCard(shape: final x),
            MayPostApprovalCard(shape: final y),
          ) ||
          (
            MayPostRefusalNotice(shape: final x),
            MayPostRefusalNotice(shape: final y),
          ) ||
          (MayStream(shape: final x), MayStream(shape: final y))) {
    if ((shapes[x], shapes[y]) case (final mine?, final theirs?)) {
      return _couldCoverOneTrajectory(a.where, b.where) &&
          mine.platform == theirs.platform &&
          _samePins(mine.pinNames, theirs.pinNames);
    }
  }
  return false;
}

/// Whether one of [a] and [b] would stream a model's words into a
/// conversation where the other makes a post wait for a person's okay.
bool _wouldStreamPastAnOkay(
  Rule a,
  Rule b,
  Map<PostShapeName, PostShape> shapes,
) => switch ((a, b)) {
  (
    MayStream(shape: final x),
    MayPost(shape: final y, needsFirst: NeedsOkayFrom()),
  ) ||
  (
    MayPost(shape: final y, needsFirst: NeedsOkayFrom()),
    MayStream(shape: final x),
  ) =>
    _couldCoverOneTrajectory(a.where, b.where) &&
        shapes[x]?.platform == shapes[y]?.platform,
  _ => false,
};

/// Whether one of [a] and [b] would let a tool send raw requests to where
/// the other's posts go: past its shape, its pinned conversation and any
/// okay it needs. As the post's own account that is always refused; as any
/// other account, when the post needs an okay or is an approval card, since
/// another bot's words need the okay as much, and could pass for a card.
/// Beside an approval card the whole site counts, since a shape's base may be
/// narrower than the API, and another path to it could change the card or
/// return its buttons' secrets.
/// Which trajectories each covers doesn't matter: that says who sends a raw
/// request, never which conversation it lands in.
bool _wouldPostPastAShape(
  Rule a,
  Rule b,
  Map<PostShapeName, PostShape> shapes,
) {
  bool past(Rule raw, Rule post) => switch ((
    _rawReach(raw, exactToo: post is MayPostApprovalCard),
    _drawnIn(post),
  )) {
    (
      (goesAs: final rawAs, :final reachesUnder)?,
      (goesAs: final postAs, :final drawnIn, :final guardsAnOkay)?,
    ) =>
      (rawAs == postAs || (guardsAnOkay && rawAs is! GoesAsNobody)) &&
          drawnIn
              .expand((name) => _webAddressesOf(shapes[name]!))
              .map(
                (sentUnder) => post is MayPostApprovalCard
                    ? AddressPrefix.of(sentUnder.origin, PathPrefix.parse('/')!)
                    : sentUnder,
              )
              .any(reachesUnder),
    _ => false,
  };
  return past(a, b) || past(b, a);
}

/// Whom the requests [rule] lets a tool make go as, and whether one could
/// reach some address under a prefix; null when it lets it make none. A
/// fetch counts, since some sites act on a GET, and a creation, since some
/// send a message by PUT. A fetch by a pattern with no blank counts only when
/// [exactToo]: it reads one address the row spells, where a tool can say nothing
/// but the words the row lists, yet that address may return a card with its
/// buttons' secrets.
({GoesAs goesAs, bool Function(AddressPrefix) reachesUnder})? _rawReach(
  Rule rule, {
  required bool exactToo,
}) => switch (rule) {
  MayMakeWebRequests(
    grant: GrantToMakeWebRequests(
      to: ToAddressesUnder(:final prefix),
      :final goesAs,
    ),
  ) ||
  MayFetch(
    grant: GrantToFetch(from: FromAddressesUnder(:final prefix), :final goesAs),
  ) => (
    goesAs: goesAs,
    reachesUnder: (other) =>
        prefix.origin == other.origin &&
        prefixesMeet(prefix.pathPrefix, other.pathPrefix),
  ),
  MayCreateFromBuiltFile(:final grant) => (
    goesAs: GoesAsAccount(grant.account),
    reachesUnder: (other) =>
        other.origin == grant.origin &&
        grant.patterns.any(
          (path) => path.reachesUnder(other.pathPrefix, orItself: true),
        ),
  ),
  MayFetch(
    grant: GrantToFetch(
      from: FromPathsMatching(:final origin, :final patterns),
      :final goesAs,
    ),
  ) =>
    (
      goesAs: goesAs,
      reachesUnder: (other) =>
          other.origin == origin &&
          patterns
              .where((path) => exactToo || holdsABlank(path))
              .any(
                (path) => path.reachesUnder(other.pathPrefix, orItself: true),
              ),
    ),
  // Going as nobody, so never as an account that could post.
  MayFetchFromAnyAddress() ||
  MayMakeWebRequestsToAnyAddress() ||
  MayRunProgram() ||
  MayFollowRedirect() ||
  MayPost() ||
  MayPostApprovalCard() ||
  MayPostRefusalNotice() ||
  MayStream() ||
  MayChooseCallSettings() ||
  MaySendToMission() => null,
};

/// Whom what [rule] posts goes as, the shape it is drawn in, and whether a
/// post past it would get around an okay; null when it posts nothing.
({GoesAs goesAs, List<PostShapeName> drawnIn, bool guardsAnOkay})? _drawnIn(
  Rule rule,
) => switch (rule) {
  MayPost(:final goesAs, :final shape, :final needsFirst) => (
    goesAs: goesAs,
    drawnIn: [shape],
    guardsAnOkay: needsFirst is NeedsOkayFrom,
  ),
  MayPostApprovalCard(:final goesAs, :final shape, :final answeredShape) => (
    goesAs: goesAs,
    drawnIn: [shape, answeredShape],
    guardsAnOkay: true,
  ),
  MayPostRefusalNotice(:final goesAs, :final shape) ||
  MayStream(
    :final goesAs,
    :final shape,
  ) => (goesAs: goesAs, drawnIn: [shape], guardsAnOkay: false),
  MayFetch() ||
  MayFetchFromAnyAddress() ||
  MayMakeWebRequests() ||
  MayMakeWebRequestsToAnyAddress() ||
  MayCreateFromBuiltFile() ||
  MayRunProgram() ||
  MayFollowRedirect() ||
  MayChooseCallSettings() ||
  MaySendToMission() => null,
};

/// The prefixes a post drawn in [shape] goes under; none when its driver
/// makes no web request. The segments a shape puts after its base are left
/// out on purpose: an API has other ways to post than the one a shape names,
/// such as an older version of the same call.
Iterable<AddressPrefix> _webAddressesOf(PostShape shape) =>
    switch (shape.delivery) {
      PostAsWebRequests(:final address) => switch (address.base) {
        LiteralBase(:final prefix) => [prefix],
        PinnedBase(:final within) => within,
      },
      BodiesToPinnedConversation() => const [],
    };

/// Whether some program acts on [rule]. A rules file holding a row nothing
/// acts on is refused, since it would be believed and not obeyed. Every kind is
/// named, so a new one can't be added without deciding.
bool _isActedOn(Rule rule) => switch (rule) {
  MaySendToMission() => false,
  MayPostApprovalCard() ||
  MayPostRefusalNotice() ||
  MayChooseCallSettings() ||
  MayFetch() ||
  MayFetchFromAnyAddress() ||
  MayMakeWebRequests() ||
  MayMakeWebRequestsToAnyAddress() ||
  MayPost() ||
  MayStream() ||
  MayFollowRedirect() ||
  MayCreateFromBuiltFile() ||
  MayRunProgram() => true,
};

/// Whether [post], with [body], could draw a message that [live] could too:
/// both go to a conversation of one platform by one driver, and no field has
/// one fixed value in every message of [post] and another in every message of
/// [live].
bool _couldReadAsLive(
  PostShape post,
  ObjectPart<MessageKind> body,
  LiveTextShape live,
) =>
    post.platform == live.platform &&
    post.driver == live.driver &&
    post.delivery is BodiesToPinnedConversation &&
    !live.body.fields.entries.any(
      (field) => switch ((field.value, body.fields[field.key])) {
        (FixedPart(value: final streamed), FixedPart(value: final posted)) =>
          streamed != posted,
        _ => false,
      },
    );

/// The address messages drawn in [shape] are sent to; null when its driver
/// makes no web request.
PostAddress? _addressOf(PostShape shape) => switch (shape.delivery) {
  PostAsWebRequests(:final address) => address,
  BodiesToPinnedConversation() => null,
};

/// Whether an answered card sent to [answered] goes to the site its card,
/// sent to [card], went to: one origin, or one pinned by the same name.
bool _onOneSite(PostAddress? card, PostAddress? answered) =>
    switch ((card?.base, answered?.base)) {
      (LiteralBase(prefix: final a), LiteralBase(prefix: final b)) =>
        a.origin == b.origin,
      (PinnedBase(name: final a), PinnedBase(name: final b)) => a == b,
      _ => false,
    };

/// One segment an address may have: [fixed] text in lower case, or null for
/// one filled in later, which [namesChangedMessage] when that is the id of the
/// message being changed.
typedef _AddressSegment = ({String? fixed, bool namesChangedMessage});

/// An address as segments: [start], then any number of others when it
/// [mayGoDeeper], then [end].
typedef _AddressForm = ({
  Origin origin,
  List<_AddressSegment> start,
  bool mayGoDeeper,
  List<_AddressSegment> end,
});

/// Every form [address] may take: one for a literal base, and for a pinned one
/// a form for each prefix it may lie under, at any depth. Null when it isn't
/// written plainly: a fixed segment that isn't printable ASCII or holds a `/`,
/// `\`, `?` or `#`, which sites read in more than one way, or more segments or prefixes
/// than any address needs.
List<_AddressForm>? _formsOf(PostAddress address) {
  final (prefixes, mayGoDeeper) = switch (address.base) {
    LiteralBase(:final prefix) => ([prefix], false),
    PinnedBase(:final within) => (within.toSet().toList(), true),
  };
  if (prefixes.length > _mostPrefixes ||
      address.segments.length > _mostSegments) {
    return null;
  }
  final starts = [
    for (final prefix in prefixes) decodedSegments(prefix.pathPrefix),
  ];
  final plain = RegExp(
    r'^[ -"$-.0->@-\[\]-~]+$',
  ); // no `/`, `\`, `?`, `#` or non-ASCII
  if (prefixes.any(
        (prefix) => prefix.pathPrefix.value.contains(RegExp('%3F|%23')),
      ) ||
      starts.any((start) => start.length > _mostSegments) ||
      !starts.expand((start) => start).every(plain.hasMatch) ||
      !address.segments.every(
        (segment) => segment is! LiteralSegment || plain.hasMatch(segment.text),
      )) {
    return null;
  }
  _AddressSegment fixed(String text) =>
      (fixed: text.toLowerCase(), namesChangedMessage: false);
  final end = [
    for (final segment in address.segments)
      segment is LiteralSegment
          ? fixed(segment.text)
          : (
              fixed: null,
              namesChangedMessage: segment is ChangedMessageSegment,
            ),
  ];
  return [
    for (final (i, prefix) in prefixes.indexed)
      (
        origin: prefix.origin,
        start: starts[i].map(fixed).toList(),
        mayGoDeeper: mayGoDeeper,
        end: end,
      ),
  ];
}

const _mostPrefixes = 8;
const _mostSegments = 16;

/// Whether two addresses, given as their [_formsOf], could be filled in as one,
/// taking what differs only in case as one; true too when either isn't written
/// plainly enough to tell. A segment filled in later could be any text, but the
/// id of a changed message is never the same as a fixed one.
bool _couldBeOneAddress(List<_AddressForm>? a, List<_AddressForm>? b) =>
    a == null || b == null || a.any((x) => b.any((y) => _formsMeet(x, y)));

bool _formsMeet(_AddressForm a, _AddressForm b) {
  if (a.origin != b.origin) return false;
  int fewest(_AddressForm form) => form.start.length + form.end.length;
  _AddressSegment? at(_AddressForm form, int i, int length) =>
      i < form.start.length
      ? form.start[i]
      : i >= length - form.end.length
      ? form.end[i - (length - form.end.length)]
      : null; // between them, anything
  bool fit(_AddressSegment? x, _AddressSegment? y) =>
      x == null ||
      y == null ||
      (x.fixed != null && y.fixed != null
          ? x.fixed == y.fixed
          : !(x.fixed != null && y.namesChangedMessage) &&
                !(y.fixed != null && x.namesChangedMessage));
  // Past the longer start and the longer end side by side, a longer address
  // only adds segments either may have.
  final int most = math.max(
    math.max(fewest(a), fewest(b)),
    math.max(a.start.length, b.start.length) +
        math.max(a.end.length, b.end.length),
  );
  return Iterable<int>.generate(most + 1).any(
    (length) =>
        [a, b].every(
          (form) => form.mayGoDeeper
              ? length >= fewest(form)
              : length == fewest(form),
        ) &&
        Iterable<int>.generate(length)
            .every((i) => fit(at(a, i, length), at(b, i, length))),
  );
}

/// Whether [a] and [b] hold the same names.
bool _samePins(Set<PinName> a, Iterable<PinName> b) {
  final other = b.toSet();
  return a.length == other.length && a.containsAll(other);
}

/// The request [rule] grants, or null when it grants none. Every kind of
/// row is named, so a new kind can't be added without deciding whether its
/// rows can overlap.
_RequestGrant? _requestGrantOf(Rule rule) => switch (rule) {
  MayFetch(:final grant) => _FetchGrant(grant.goesAs, grant.from),
  MayFetchFromAnyAddress() => const _FetchGrant(GoesAsNobody(), null),
  MayMakeWebRequests(:final grant) => _WebRequestGrant(grant.goesAs, grant.to),
  MayMakeWebRequestsToAnyAddress() => const _WebRequestGrant(
    GoesAsNobody(),
    null,
  ),
  MayCreateFromBuiltFile(:final grant) => _CreateFromBuiltFileGrant(grant),
  MayChooseCallSettings() ||
  MaySendToMission() ||
  MayPost() ||
  MayPostApprovalCard() ||
  MayPostRefusalNotice() ||
  MayStream() ||
  MayFollowRedirect() ||
  MayRunProgram() => null,
};

/// A fetch, a web request or a creation from a built file a row grants,
/// going as [goesAs]. A creation's [goesAs] is its account, never compared.
sealed class _RequestGrant {
  const _RequestGrant(this.goesAs);

  final GoesAs goesAs;

  /// Whether a request this grants could also be granted by [other]. Two
  /// creation grants compete whoever they go as, since the lookup answers
  /// with the account rather than taking one.
  bool couldGrantOneRequestWith(_RequestGrant other) => switch ((this, other)) {
    (_FetchGrant(from: final x), _FetchGrant(from: final y)) =>
      goesAs == other.goesAs &&
          (x == null || y == null || x.sharesAnAddressWith(y)),
    (_WebRequestGrant(to: final x), _WebRequestGrant(to: final y)) =>
      goesAs == other.goesAs &&
          (x == null || y == null || x.sharesAnAddressWith(y)),
    (
      _CreateFromBuiltFileGrant(grant: final x),
      _CreateFromBuiltFileGrant(grant: final y),
    ) =>
      x.sharesAPathWith(y),
    (_FetchGrant(), _WebRequestGrant() || _CreateFromBuiltFileGrant()) ||
    (_WebRequestGrant(), _FetchGrant() || _CreateFromBuiltFileGrant()) ||
    (_CreateFromBuiltFileGrant(), _FetchGrant() || _WebRequestGrant()) => false,
  };
}

/// A fetch from [from], or from any address when it is null.
final class _FetchGrant extends _RequestGrant {
  const _FetchGrant(super.goesAs, this.from);

  final WhereFetchesReadFrom? from;
}

/// A web request to [to], or to any address when it is null.
final class _WebRequestGrant extends _RequestGrant {
  const _WebRequestGrant(super.goesAs, this.to);

  final WhereWebRequestsGo? to;
}

/// A creation from a built file as [grant] lets it.
final class _CreateFromBuiltFileGrant extends _RequestGrant {
  _CreateFromBuiltFileGrant(this.grant) : super(GoesAsAccount(grant.account));

  final GrantToCreateFromBuiltFile grant;
}

/// Whether one trajectory could be covered by both [a] and [b]. Which
/// mission a trajectory's own address is in isn't in the rules, so a
/// mission and a trajectory address count as covering one.
bool _couldCoverOneTrajectory(Where a, Where b) => switch ((a, b)) {
  (Anywhere(), _) || (_, Anywhere()) => true,
  (InMission(mission: final x), InMission(mission: final y)) => x == y,
  (
    AtTrajectoryAddress(address: final x),
    AtTrajectoryAddress(address: final y),
  ) =>
    x == y,
  (InMission(), AtTrajectoryAddress()) ||
  (AtTrajectoryAddress(), InMission()) => true,
};

enum _RuleKind {
  chooseCallSettings,
  sendToMission,
  fetch,
  makeWebRequests,
  post,
  postApprovalCard,
  postRefusalNotice,
  stream,
  followRedirect,
  fetchFromAnyAddress,
  makeWebRequestsToAnyAddress,
  createFromBuiltFile,
  runProgram,
}

/// Row kinds no longer read, refused by name with the kind that replaced
/// each, so an operator reading the refusal sees what to write instead.
enum _RemovedRuleKind {
  createFromBuiltBody(
    WantedPhrase(
      'a kind since 0.33.0, which removed createFromBuiltBody: use '
      'createFromBuiltFile',
    ),
  );

  const _RemovedRuleKind(this.wanted);

  final WantedPhrase wanted;
}

/// The format a rules table is written in, named on every table. A reader
/// reads only its own format and refuses any other, so a table written for
/// another reader is never half read.
enum RulesTableFormat {
  /// Every fetch and web-request row says what of a response it keeps, and
  /// the table holds the words posted when a trajectory's hops run out. A
  /// grant going as one account names it under `account`. The table holds
  /// its post shapes, and each post row names the one a post is drawn in. It
  /// holds three settings by place: refusal notices, their limits, and reply
  /// lengths.
  v6,
}

/// One version of the live rules: the model calls start on, the people
/// list, and the rows. Rows only ever add, so an action is allowed exactly
/// when some row covers it, and nothing decides which row wins.
///
/// No two rows share a name, every person a row names is on [people], no
/// two fetch rows, nor two web-request rows, nor two rows creating from a
/// built file, could grant one request, and no two program rows name one
/// program for one trajectory. Someone on [people] could give every okay a
/// row needs before its action goes. Every post row names a shape in
/// [postShapes] for an agent's posts, every approval-card row a card shape,
/// every notice row a notice shape and every stream row a live text shape.
/// Beside a stream row, the shape of a post or notice row has a fixed field
/// that tells its messages from the streamed words. No stream row could cover a
/// trajectory whose posts need an okay, and no fetch or web-request row
/// under a prefix could reach where another row's posts go as its account,
/// and no two post rows could cover one trajectory with shapes that fit the
/// same endpoints: of one platform, pinning the same names. None can be
/// built otherwise, so at most one row answers a fetch, a web request, a
/// creation, a run or a post, and the order of the rows never decides what
/// it keeps, where it may be redirected, where a run's stdout goes, or what
/// shape a post takes.
final class RulesTable {
  RulesTable._(
    this.startingModel,
    this.askWhetherToGoOn,
    this.people,
    Map<PostShapeName, PostShape> postShapes,
    this._rowsByName,
    Map<Where, RefusalsTold> refusalNotices,
    Map<Where, MessageLimit> noticeLimits,
    Map<Where, MessageLimit> replyLengths,
  ) : postShapes = Map.unmodifiable(postShapes),
      refusalNotices = Map.unmodifiable(refusalNotices),
      noticeLimits = Map.unmodifiable(noticeLimits),
      replyLengths = Map.unmodifiable(replyLengths);

  /// The table, or null when a name on [people] is longer than
  /// [longestPersonName], two of [rules] share a name, one names a person
  /// not on [people], two could grant one fetch, web request or creation from a
  /// built file, a row names a shape not in [postShapes] or of another kind
  /// than its own, a post or notice row names one with no fixed field that
  /// tells its messages from a stream row's words, a row needs an okay no one
  /// on [people] could give, a stream row could cover a trajectory whose posts need an
  /// okay, or a fetch or web-request row could post past a shape; or when two
  /// post rows, two card rows, two notice rows or two stream rows could cover
  /// one trajectory with shapes that fit the same endpoints.
  static RulesTable? of({
    required ModelAndAccount startingModel,
    required AskWhetherToGoOnText askWhetherToGoOn,
    required PersonAccounts people,
    Map<PostShapeName, PostShape> postShapes = const {},
    required Iterable<Rule> rules,
    Map<Where, RefusalsTold> refusalNotices = const {},
    Map<Where, MessageLimit> noticeLimits = const {},
    Map<Where, MessageLimit> replyLengths = const {},
  }) => switch (_indexRows(people, postShapes, rules)) {
    (final rows, null)
        when people.people.every(
          (person) => person.value.length <= longestPersonName,
        ) =>
      RulesTable._(
        startingModel,
        askWhetherToGoOn,
        people,
        postShapes,
        rows,
        refusalNotices,
        noticeLimits,
        replyLengths,
      ),
    _ => null,
  };

  /// [rules] by name, in the order given, and the refusal of what breaks the
  /// rules [of] holds them to, given where the rows are, or null when nothing
  /// does.
  static (Map<RuleName, Rule>, FormatException Function(FieldPath rows)?)
  _indexRows(
    PersonAccounts people,
    Map<PostShapeName, PostShape> postShapes,
    Iterable<Rule> rules,
  ) {
    final byName = <RuleName, Rule>{};
    for (final (i, rule) in rules.indexed) {
      if (_wrongWithRow(rule, byName, people, postShapes) case final wrong?) {
        return (const {}, (rows) => wrong(rows.element(i)));
      }
      byName[rule.name] = rule;
    }
    // A post or notice that could be the message words stream in would read as
    // live text, which the next message replaces. A card never could: its row
    // sends it by web request, and words stream to a pinned conversation.
    final streamedIn = {
      for (final rule in byName.values)
        if (rule is MayStream) ?postShapes[rule.shape],
    }.whereType<LiveTextShape>().toList();
    final readAsLive = {
      for (final MapEntry(key: name, value: shape) in postShapes.entries)
        if (switch (shape) {
              OrdinaryPostShape(:final body) => body,
              NoticeShape(:final body) => body,
              ApprovalCardShape() ||
              AnsweredCardShape() ||
              LiveTextShape() => null,
            }
            case final body?
            when streamedIn.any((live) => _couldReadAsLive(shape, body, live)))
          name,
    };
    // A post to the address that changes cards could rewrite a waiting one before
    // anyone answers it, as any account.
    final whereCardsChange = [
      for (final name in {
        for (final rule in byName.values)
          if (rule is MayPostApprovalCard) rule.answeredShape,
      })
        if (postShapes[name] case final shape?)
          if (_addressOf(shape) case final address?) _formsOf(address),
    ];
    final couldChangeCards = {
      if (whereCardsChange.isNotEmpty)
        for (final name in {
          for (final rule in byName.values)
            if (rule is MayPost) rule.shape,
        })
          if (postShapes[name] case final shape?)
            if (_addressOf(shape) case final address?)
              if (_formsOf(address) case final forms
                  when whereCardsChange.any(
                    (changed) => _couldBeOneAddress(forms, changed),
                  ))
                name,
    };
    for (final (i, rule) in byName.values.indexed) {
      if (rule is MayPost && couldChangeCards.contains(rule.shape)) {
        return (
          const {},
          (rows) => JsonFieldException.at(
            rows.element(i).named('allows').named('shape'),
            const WantedPhrase(
              'the name of a shape sent, by an address written plainly, to '
              'where no approval card is changed',
            ),
          ),
        );
      }
      if ((rule is MayPost && readAsLive.contains(rule.shape)) ||
          (rule is MayPostRefusalNotice && readAsLive.contains(rule.shape))) {
        return (
          const {},
          (rows) => JsonFieldException.at(
            rows.element(i).named('allows').named('shape'),
            const WantedPhrase(
              'the name of a shape with a fixed field that tells its messages '
              'from streamed words',
            ),
          ),
        );
      }
    }
    return (Map.unmodifiable(byName), null);
  }

  /// The refusal of [rule] in a table with [people], [postShapes] and the
  /// rows [earlier] than it, given where the row is, or null when it fits.
  static FormatException Function(FieldPath row)? _wrongWithRow(
    Rule rule,
    Map<RuleName, Rule> earlier,
    PersonAccounts people,
    Map<PostShapeName, PostShape> postShapes,
  ) {
    if (earlier.containsKey(rule.name)) {
      return (row) => JsonFieldException.at(
        row.named('name'),
        const WantedPhrase('a name no earlier row has'),
      );
    }
    if (rule.peopleNamed.any((person) => people.accountsOf(person) == null)) {
      return (row) => JsonFieldException.at(
        row,
        const WantedPhrase('a row naming only people on the people list'),
      );
    }
    if (rule case RuleThatMayNeedOkay(needsFirst: NeedsOkayFrom(:final who))
        when !people.people.any(who.covers)) {
      return (row) => JsonFieldException.at(
        row.named('needsFirst'),
        const WantedPhrase('an okay someone on the people list could give'),
      );
    }
    if (_wrongWithShape(rule, postShapes) case final wanted?) {
      return (row) =>
          JsonFieldException.at(row.named('allows').named('shape'), wanted);
    }
    if (_wrongWithAnsweredShape(rule, postShapes) case final wanted?) {
      return (row) => JsonFieldException.at(
        row.named('allows').named('answeredShape'),
        wanted,
      );
    }
    for (final other in earlier.values) {
      if (_wrongBeside(other, rule, postShapes) case final what?) {
        // refusal-ok: a WantedPhrase can't name the other row, and an operator
        // needs both. A row's name is a RuleName, never free text.
        return (row) => FormatException('`$row` $what ${other.name.value}');
      }
    }
    return null;
  }

  /// What the shape [rule] names should have been, or null when it names
  /// none or one it may.
  static WantedPhrase? _wrongWithShape(
    Rule rule,
    Map<PostShapeName, PostShape> postShapes,
  ) {
    const notInTable = WantedPhrase('the name of a post shape in the table');
    switch (rule) {
      case MayPost(:final shape):
        return switch (postShapes[shape]) {
          null => notInTable,
          OrdinaryPostShape() => null,
          ApprovalCardShape() ||
          AnsweredCardShape() ||
          NoticeShape() ||
          LiveTextShape() => const WantedPhrase(
            "the name of a shape for an agent's posts",
          ),
        };
      case MayPostApprovalCard(:final shape):
        return switch (postShapes[shape]) {
          null => notInTable,
          ApprovalCardShape() => null,
          OrdinaryPostShape() ||
          AnsweredCardShape() ||
          NoticeShape() ||
          LiveTextShape() => const WantedPhrase('the name of a card shape'),
        };
      case MayPostRefusalNotice(:final shape):
        return switch (postShapes[shape]) {
          null => notInTable,
          NoticeShape() => null,
          OrdinaryPostShape() ||
          AnsweredCardShape() ||
          ApprovalCardShape() ||
          LiveTextShape() => const WantedPhrase('the name of a notice shape'),
        };
      case MayStream(:final shape):
        return switch (postShapes[shape]) {
          null => notInTable,
          LiveTextShape() => null,
          OrdinaryPostShape() ||
          AnsweredCardShape() ||
          ApprovalCardShape() ||
          NoticeShape() => const WantedPhrase('the name of a live text shape'),
        };
      case MayChooseCallSettings() ||
          MaySendToMission() ||
          MayFetch() ||
          MayFetchFromAnyAddress() ||
          MayMakeWebRequests() ||
          MayMakeWebRequestsToAnyAddress() ||
          MayCreateFromBuiltFile() ||
          MayRunProgram() ||
          MayFollowRedirect():
        return null;
    }
  }

  /// What the shape a card row names for an answered card should have been, or
  /// null when it is right or [rule] is no card row. Its card must already be
  /// known to be one.
  static WantedPhrase? _wrongWithAnsweredShape(
    Rule rule,
    Map<PostShapeName, PostShape> postShapes,
  ) {
    if (rule is! MayPostApprovalCard) return null;
    final card = postShapes[rule.shape];
    return switch (postShapes[rule.answeredShape]) {
      null => const WantedPhrase('the name of a post shape in the table'),
      final AnsweredCardShape answered =>
        card != null &&
                answered.platform == card.platform &&
                answered.driver == card.driver &&
                _onOneSite(_addressOf(card), _addressOf(answered)) &&
                _samePins(card.pinNames, [
                  ...answered.pinNames,
                  ...answered.pinsNotUsed,
                ])
            ? null
            : const WantedPhrase(
                "the name of a shape for the card's own platform, driver, site "
                'and pins',
              ),
      OrdinaryPostShape() ||
      ApprovalCardShape() ||
      NoticeShape() ||
      LiveTextShape() => const WantedPhrase(
        'the name of an answered-card shape',
      ),
    };
  }

  /// What [rule] would do beside [other], up to that row's name, or null when
  /// the two may stand together.
  static String? _wrongBeside(
    Rule other,
    Rule rule,
    Map<PostShapeName, PostShape> postShapes,
  ) {
    if (_wouldPostPastAShape(other, rule, postShapes)) {
      return "would let raw requests past a post's shape beside row";
    }
    if (_wouldStreamPastAnOkay(other, rule, postShapes)) {
      return 'would stream words out before the okay a post needs beside row';
    }
    if (_couldGrantOnePost(other, rule, postShapes)) {
      return 'could grant the same post as row';
    }
    return switch (_clashBetween(other, rule)) {
      final clash? => '$clash as row',
      null => null,
    };
  }

  /// [json] read back, strictly: a key it does not know, or a part that is
  /// not what it names, throws a [FormatException] naming the part. A key
  /// it does not know is never skipped, since a reader that skipped one
  /// would skip whatever it restricts.
  static RulesTable fromJson(JsonObject json) {
    exactly(json, const [
      .constant('format'),
      .constant('startingModel'),
      .constant('askWhetherToGoOn'),
      .constant('people'),
      .constant('postShapes'),
      .constant('rules'),
      .constant('refusalNotices'),
      .constant('noticeLimits'),
      .constant('replyLengths'),
    ]);
    json.oneOf('format', RulesTableFormat.values, (format) => format.name);
    exactly(json.object('startingModel'), const [
      .constant('account'),
      .constant('model'),
    ]);
    final ModelAndAccount startingModel;
    try {
      startingModel = ModelAndAccount.fromJson(json.raw('startingModel'));
    } on FormatException {
      // Its message comes from another package and may repeat what it read.
      throw JsonFieldException.at(
        json.path.named('startingModel'),
        const WantedPhrase('a model and account'),
      );
    }
    final askWhetherToGoOn =
        AskWhetherToGoOnText.parse(json.string('askWhetherToGoOn')) ??
        (throw JsonFieldException.at(
          json.path.named('askWhetherToGoOn'),
          const WantedPhrase(
            'plain text holding ${AskWhetherToGoOnText.placeholder} once, '
            'at most ${AskWhetherToGoOnText.maxLength} long',
          ),
        ));
    final peopleJson = json.object('people');
    final people = PersonAccounts.fromJson(peopleJson);
    for (final (i, name) in peopleJson.keys.indexed) {
      if (name.length > longestPersonName) {
        throw JsonFieldException.at(
          peopleJson.path.position(i),
          const WantedPhrase(
            "a person's name of at most $longestPersonName characters",
          ),
        );
      }
    }
    final postShapes = {
      for (final (:where, :key, :value)
          in json.object('postShapes').decodedFields(PostShape.fromJson))
        PostShapeName.parse(key) ??
                (throw JsonFieldException.at(
                  where,
                  const WantedPhrase('a post shape name'),
                )):
            value,
    };
    final (rows, refusal) = _indexRows(
      people,
      postShapes,
      json.decodedList('rules', Rule.fromJson),
    );
    if (refusal != null) throw refusal(json.path.named('rules'));
    for (final (i, rule) in rows.values.indexed) {
      if (!_isActedOn(rule)) {
        throw JsonFieldException.at(
          json.path.named('rules').element(i).named('allows').named('kind'),
          const WantedPhrase('a kind of row anything acts on yet'),
        );
      }
    }
    final refusalNotices = settingsByPlace(
      json.objects('refusalNotices'),
      key: const .constant('tell'),
      read: (entry) {
        final tell = entry.value('tell');
        return switch (RefusalsTold.fromJson(tell)) {
          // Would be believed and not obeyed: only replies are told of.
          RefusalsTold.everything => throw JsonFieldException.at(
            tell.path,
            const WantedPhrase(
              '"replies" or "nothing", and nothing acts on "everything" yet',
            ),
          ),
          final told && (RefusalsTold.replies || RefusalsTold.nothing) => told,
        };
      },
    );
    final noticeLimits = settingsByPlace(
      json.objects('noticeLimits'),
      key: const .constant('mostNotices'),
      read: (entry) => MessageLimit.fromJson(entry.value('mostNotices')),
    );
    final replyLengths = settingsByPlace(
      json.objects('replyLengths'),
      key: const .constant('mostMessages'),
      read: (entry) => MessageLimit.fromJson(entry.value('mostMessages')),
    );
    if (replyLengths.isNotEmpty) {
      throw JsonFieldException.at(
        json.path.named('replyLengths'),
        const WantedPhrase(
          'an empty list, and nothing acts on this setting yet',
        ),
      );
    }
    return RulesTable._(
      startingModel,
      askWhetherToGoOn,
      people,
      postShapes,
      rows,
      refusalNotices,
      noticeLimits,
      replyLengths,
    );
  }

  /// The model and account a trajectory's calls go as when no one has
  /// chosen otherwise, granted by whoever wrote the table.
  final ModelAndAccount startingModel;

  /// The words posted to a trajectory's own conversation when its hops run
  /// out, asking whether to go on.
  final AskWhetherToGoOnText askWhetherToGoOn;

  /// The most characters a person's name may have. An answered card says who
  /// answered it, so a layout with room for this many holds anyone's name. A
  /// layout's own limit counts what escaping and wrapping add as well.
  static const longestPersonName = 64;

  /// Each person, with every account that is theirs.
  final PersonAccounts people;

  /// The shapes a post may be drawn in, by the name a post row gives one.
  final Map<PostShapeName, PostShape> postShapes;

  /// Which refusals a conversation is told about, by place.
  final Map<Where, RefusalsTold> refusalNotices;

  /// How many refusal notices may go out since a person last wrote, by place.
  final Map<Where, MessageLimit> noticeLimits;

  /// How many messages one reply may be split into, by place.
  final Map<Where, MessageLimit> replyLengths;

  final Map<RuleName, Rule> _rowsByName;

  /// The rows, in the order the table lists them.
  Iterable<Rule> get rules => _rowsByName.values;

  /// The person whose account [actor] is, when their okay meets [needs];
  /// null when it doesn't, or when [actor] is on no one's list.
  ///
  /// It doesn't ask who wanted the action: a person the row names may okay
  /// what they asked the agent for, so an okay isn't a second person's.
  PersonName? personWhoMayOkay(ActorId actor, NeedsOkayFrom needs) =>
      switch (people.personOf(actor)) {
        final person? when needs.who.covers(person) => person,
        _ => null,
      };

  /// The row named [name], or null when the table has none.
  Rule? rowNamed(RuleName name) => _rowsByName[name];

  /// The table as a rules file writes it.
  JsonObject toJson() => JsonObject.of({
    'format': RulesTableFormat.v6.name,
    'startingModel': startingModel.toJson(),
    'askWhetherToGoOn': askWhetherToGoOn.toJson(),
    'people': people.toJson(),
    'postShapes': {
      for (final MapEntry(:key, :value) in postShapes.entries)
        key.value: value.toJson(),
    },
    'rules': [for (final rule in rules) rule.toJson()],
    'refusalNotices': [
      for (final MapEntry(key: where, value: told) in refusalNotices.entries)
        {'where': where.toJson(), 'tell': told.name},
    ],
    'noticeLimits': [
      for (final MapEntry(key: where, value: limit) in noticeLimits.entries)
        {'where': where.toJson(), 'mostNotices': limit.toJson()},
    ],
    'replyLengths': [
      for (final MapEntry(key: where, value: length) in replyLengths.entries)
        {'where': where.toJson(), 'mostMessages': length.toJson()},
    ],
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

  /// Which refusals the conversation of a trajectory at [at] is told about,
  /// from the narrowest place covering it; [RefusalsTold.replies] when none
  /// does. It permits no post.
  RefusalsTold refusalsToldAt(TrajectoryAddress? at) =>
      settingAt(rules.refusalNotices, at) ?? RefusalsTold.replies;

  /// How many refusal notices may go out in the conversation of a trajectory
  /// at [at] since a person last wrote there, from the narrowest place covering
  /// it; no limit when none does.
  MessageLimit noticeLimitAt(TrajectoryAddress? at) =>
      settingAt(rules.noticeLimits, at) ?? const NoMessageLimit();

  /// How many messages one reply may be split into in the conversation of a
  /// trajectory at [at], from the narrowest place covering it; no limit when
  /// none does. It never lifts a shape's own `maxRequestsPerPost`.
  MessageLimit replyLengthAt(TrajectoryAddress? at) =>
      settingAt(rules.replyLengths, at) ?? const NoMessageLimit();

  /// What this version says about [chooser] choosing [settings] at
  /// [effortChosen] in a trajectory at [at]: [ChoiceAllowed] under
  /// every row that covers it, [ChooserOnNoList] when [chooser] is no one's
  /// account, or [NoRowCoversChoice] when their person is on the list but
  /// no row covers the choice. Each names this version, so a refusal is
  /// recorded with the rules it was refused under.
  ChoiceUnderRules choiceUnderRules({
    required ActorId chooser,
    required TrajectoryAddress? at,
    required ModelAndAccount settings,
    required Effort effortChosen,
  }) {
    final person = rules.people.personOf(chooser);
    if (person == null) return ChooserOnNoList(entry);
    final rows = {
      for (final rule in rules.rules)
        if (rule is MayChooseCallSettings &&
            rule.coversChoice(
              person: person,
              at: at,
              settings: settings,
              effortChosen: effortChosen,
            ))
          rule.name,
    };
    return rows.isEmpty
        ? NoRowCoversChoice(person, entry)
        : ChoiceAllowed._(
            rows: Set.unmodifiable(rows),
            person: person,
            version: entry,
          );
  }

  /// What the next model call of a trajectory at [at] goes as, given the flight
  /// director's [newestAllowedChoice]: its decision, the rows that decision
  /// named, the person it recorded, their account, and what they chose.
  ///
  /// The choice stands while any of those rows, looked up by name in this
  /// version, still covers it. A row the decision didn't name never stands in.
  /// The chooser's person is found again on this version's list, so an account
  /// taken off the person who chose withdraws their choices, whoever has it now. Never null: a
  /// withdrawn choice falls back to this version's [RulesTable.startingModel].
  CallSettingsGrant<D> callSettingsGrantFor<D>({
    required ({
      D decision,
      Set<RuleName> rows,
      PersonName person,
      ActorId chooser,
      ModelAndAccount settings,
      Effort effortChosen,
    })?
    newestAllowedChoice,
    required TrajectoryAddress? at,
  }) {
    if (newestAllowedChoice == null) {
      return FromStartingModel(entry, rules.startingModel);
    }
    final (:decision, :rows, :person, :chooser, :settings, :effortChosen) =
        newestAllowedChoice;
    bool covers(RuleName row) => switch (rules.rowNamed(row)) {
      final MayChooseCallSettings rule => rule.coversChoice(
        person: person,
        at: at,
        settings: settings,
        effortChosen: effortChosen,
      ),
      MaySendToMission() ||
      MayFetch() ||
      MayMakeWebRequests() ||
      MayPost() ||
      MayPostApprovalCard() ||
      MayPostRefusalNotice() ||
      MayStream() ||
      MayFollowRedirect() ||
      MayFetchFromAnyAddress() ||
      MayMakeWebRequestsToAnyAddress() ||
      MayCreateFromBuiltFile() ||
      MayRunProgram() ||
      null => false,
    };

    final standing = {
      if (rules.people.personOf(chooser) == person)
        for (final row in rows)
          if (covers(row)) row,
    };
    return standing.isEmpty
        ? WithdrawnToStartingModel(decision, entry, rules.startingModel)
        : ChosenUnderRow._(decision, Set.unmodifiable(standing), entry);
  }

  /// The accounts a trajectory at [at]'s model calls could go as under this
  /// version: the starting model's, and that of each settings row covering
  /// [at] and someone on the list. [callSettingsGrantFor] on this version
  /// never answers an account outside it. A row whose `who` covers no one,
  /// such as `anyone` over an empty list, adds nothing.
  Set<Account> accountsCallsCouldGoAs(TrajectoryAddress? at) => {
    rules.startingModel.account,
    for (final rule in rules.rules)
      if (rule
          case MayChooseCallSettings(:final who, :final where, :final account)
          when where.covers(at) && rules.people.people.any(who.covers))
        account,
  };

  /// The row whose grant lets a fetch from [path] on [site] go as [goesAs],
  /// for a trajectory at [at], with this version and the redirects the
  /// grant lets the fetch follow, its own limit carried whole; null when
  /// none does.
  ///
  /// Where the grant follows no redirect, the sites of every
  /// [MayFollowRedirect] row covering [at] are added together into its one
  /// redirect, and [redirectRows] names those rows, so the record shows a
  /// redirect withdrawn when its row goes. A grant that follows redirects of
  /// its own keeps them, and [redirectRows] is empty. A
  /// [MayFetchFromAnyAddress] row answers only a fetch going as nobody. At
  /// most one row answers any fetch, since a [RulesTable] holds no two that
  /// could. A row carrying [GrantToFetch.savesToFile] answers none: only
  /// [savingToFileGrantFor] answers from it, so a plain fetch there is
  /// refused.
  ///
  /// [keeps] is the row's rule for what of the response comes back, which the
  /// flight director copies whole into the granted request. Whether it pairs
  /// with what the fetch proposed to keep is checked there, by
  /// `GrantedRequest.under`, the one place that rule lives.
  GrantUnderRules<FetchGrant>? fetchGrantFor(
    Origin site,
    WebPath path,
    GoesAs goesAs, {
    required TrajectoryAddress? at,
  }) {
    if (_fetchRowFor(site, path, goesAs, at) case (
      :final row,
      :final redirects,
    )) {
      // A row that saves to a file answers only savingToFileGrantFor,
      // so its keeps never lets a plain fetch bring the document back.
      if (row.grant.savesToFile != null) return null;
      return _asNeeded(
        row,
        _withMissionRedirects(row.name, redirects, row.grant.keeps, site, at),
      );
    }
    if (goesAs == const GoesAsNobody()) {
      for (final rule in rules.rules) {
        if (rule is MayFetchFromAnyAddress && rule.where.covers(at)) {
          return _asNeeded(
            rule,
            _withMissionRedirects(
              rule.name,
              const FollowsNoRedirect(),
              rule.keeps,
              site,
              at,
            ),
          );
        }
      }
    }
    return null;
  }

  /// The grant for a fetch of [path] on [site] that saves the body to a
  /// file, going as [goesAs], for a trajectory at [at]; null when it may
  /// not. It answers from the row [fetchGrantFor] would, and only when that
  /// row's grant carries [GrantToFetch.savesToFile], which it returns as
  /// [saves]: no other row lends it one. A [MayFetchFromAnyAddress] row
  /// never saves one. The row's `keeps` plays no part: nothing of the body
  /// comes back, only the saved file's hash, size and type.
  GrantUnderRules<SavingToFileGrant>? savingToFileGrantFor(
    Origin site,
    WebPath path,
    GoesAs goesAs, {
    required TrajectoryAddress? at,
  }) {
    final found = _fetchRowFor(site, path, goesAs, at);
    if (found == null) return null;
    final (:row, :redirects) = found;
    final saves = row.grant.savesToFile;
    if (saves == null) return null;
    final granted = _withMissionRedirects(
      row.name,
      redirects,
      row.grant.keeps,
      site,
      at,
    );
    return _asNeeded(row, (
      row: granted.row,
      version: granted.version,
      redirects: granted.redirects,
      redirectRows: granted.redirectRows,
      saves: saves,
    ));
  }

  /// The one [MayFetch] row covering [at] whose grant goes as [goesAs] and
  /// reads [path] on [site], with the redirects its grant follows there;
  /// null when none does. Both fetch lookups choose by it.
  ({MayFetch row, RedirectRule redirects})? _fetchRowFor(
    Origin site,
    WebPath path,
    GoesAs goesAs,
    TrajectoryAddress? at,
  ) {
    for (final rule in rules.rules) {
      if (rule case MayFetch(:final grant) when rule.where.covers(at)) {
        if (grant.goesAs != goesAs) continue;
        if (grant.from.redirectsFor(site, path) case final redirects?) {
          return (row: rule, redirects: redirects);
        }
      }
    }
    return null;
  }

  /// [row]'s grant answer for a fetch from [site], its [own] redirects
  /// replaced, when they follow none, by one redirect to the sites of every
  /// [MayFollowRedirect] row covering [at] other than [site] itself. A
  /// redirect may never be sent on to the fetch's own site unsigned, so a
  /// row listing only that site gives the fetch nothing and isn't named.
  /// [keeps] passes through unchanged.
  FetchGrant _withMissionRedirects(
    RuleName row,
    RedirectRule own,
    ResponseBodyRule keeps,
    Origin site,
    TrajectoryAddress? at,
  ) {
    final redirectRows = <RuleName>{};
    final sites = <HttpsOrigin>{};
    if (own is FollowsNoRedirect) {
      for (final rule in rules.rules) {
        if (rule case MayFollowRedirect(:final where, :final to)
            when where.covers(at)) {
          final others = to.sites.where((other) => other.origin != site);
          if (others.isEmpty) continue;
          redirectRows.add(rule.name);
          sites.addAll(others);
        }
      }
    }
    // Every row's sites are https, so a non-empty union always builds.
    return (
      row: row,
      version: entry,
      redirects: RedirectsTo.of(sites) ?? own,
      redirectRows: Set.unmodifiable(redirectRows),
      keeps: keeps,
    );
  }

  /// The row whose grant lets a web request to [path] on [site] go as
  /// [goesAs], for a trajectory at [at], with this version and the
  /// redirects the grant lets the request follow, its own limit carried
  /// whole; null when none does. Every request a tool builds is decided on
  /// its own, and all of them must have a grant.
  ///
  /// A request matches only a grant going as exactly [goesAs], so a grant
  /// to reach a site anonymously never lets the trajectory make requests
  /// there as a bot.
  ///
  /// A [MayMakeWebRequestsToAnyAddress] row answers only a request going as
  /// nobody, and at most one row answers any request, as for
  /// [fetchGrantFor]. [keeps] is the row's
  /// rule for what of the response comes back, as [fetchGrantFor] answers
  /// it.
  ///
  /// It never asks the request's method, so a grant answers every method:
  /// [webRequestsGrantForMethod] is the lookup to use.
  @Deprecated('pass the method: use webRequestsGrantForMethod')
  GrantUnderRules<WebRequestGrant>? webRequestsGrantFor(
    Origin site,
    WebPath path,
    GoesAs goesAs, {
    required TrajectoryAddress? at,
  }) => _webRequestsGrant(site, path, goesAs, at: at, method: null);

  /// As [webRequestsGrantFor], for a request sent with [method]: a grant
  /// answers only the methods its destination allows
  /// ([WhereWebRequestsGo.allows]).
  GrantUnderRules<WebRequestGrant>? webRequestsGrantForMethod(
    Origin site,
    WebPath path,
    GoesAs goesAs, {
    required ChangingMethod method,
    required TrajectoryAddress? at,
  }) => _webRequestsGrant(site, path, goesAs, at: at, method: method);

  GrantUnderRules<WebRequestGrant>? _webRequestsGrant(
    Origin site,
    WebPath path,
    GoesAs goesAs, {
    required TrajectoryAddress? at,
    required ChangingMethod? method,
  }) {
    for (final rule in rules.rules) {
      if (rule case MayMakeWebRequests(:final grant)
          when rule.where.covers(at)) {
        if (grant.goesAs != goesAs) continue;
        if (method != null && !grant.to.allows(method)) continue;
        if (grant.to.redirectsFor(site, path) case final redirects?) {
          return _asNeeded(rule, (
            row: rule.name,
            version: entry,
            redirects: redirects,
            keeps: grant.keeps,
          ));
        }
      }
    }
    if (goesAs == const GoesAsNobody()) {
      for (final rule in rules.rules) {
        if (rule is MayMakeWebRequestsToAnyAddress && rule.where.covers(at)) {
          return _asNeeded(rule, (
            row: rule.name,
            version: entry,
            redirects: const FollowsNoRedirect(),
            keeps: rule.keeps,
          ));
        }
      }
    }
    return null;
  }

  /// The grant for a request sent with [method] that creates something
  /// from a built file at [path] on [site], for a trajectory at [at]: the
  /// one [MayCreateFromBuiltFile] row covering both, with this version, the
  /// [account] the request must go as, the cap [sendsBuiltFile] puts on the
  /// file's bytes, and what of the answer it [keeps]. Null when [method]
  /// isn't PUT, since no site yet creates from uploaded bytes by another,
  /// or when no row covers it.
  ///
  /// It answers only this kind of write: neither [webRequestsGrantForMethod]
  /// nor [fetchGrantFor] answers from such a row, and this answers from no
  /// other. The caller refuses a proposal going as anyone but [account], and
  /// grants it only by is_web_request_vocabulary's grant for a built file,
  /// which follows no redirect. At most one row answers, since a [RulesTable]
  /// holds no two that could. Every path a row reaches carries its
  /// [GrantToCreateFromBuiltFile.refusesOverwriteBy], so the site refuses a
  /// write where a document already is rather than replacing it.
  ///
  /// It says nothing of the file's content type. The caller checks that this
  /// trajectory's own run built that file as the type its [MayRunProgram] row
  /// signed.
  GrantUnderRules<CreateFromBuiltFileGrant>? createFromBuiltFileGrantFor(
    Origin site,
    WebPath path, {
    required ChangingMethod method,
    required TrajectoryAddress? at,
  }) {
    if (method != ChangingMethod.put) return null;
    for (final rule in rules.rules) {
      if (rule case MayCreateFromBuiltFile(:final grant)
          when rule.where.covers(at) && grant.covers(site, path)) {
        return _asNeeded(rule, (
          row: rule.name,
          version: entry,
          account: grant.account,
          sendsBuiltFile: grant.sendsBuiltFile,
          keeps: grant.keeps,
        ));
      }
    }
    return null;
  }

  /// The grant for running [program] with [args], for a trajectory at [at]:
  /// the one [MayRunProgram] row covering [at] that names [program] and
  /// whose grant [GrantToRunProgram.allows] [args], with this version, how
  /// long the run may take ([timeLimit], null for the driver's own), where
  /// its [stdout] goes, and the [stdin] rule [args] met. Null when no row
  /// does. At most one row names a program for any trajectory, since a
  /// [RulesTable] holds no two that could.
  ///
  /// The caller also needs the trajectory's makeup to let it run
  /// [program]: a run needs both. It sends [stdout] and [timeLimit] to the
  /// program driver on its allow, never taking either from [args].
  GrantUnderRules<RunGrant>? runGrantFor(
    ProgramName program,
    Args args, {
    required TrajectoryAddress? at,
  }) {
    for (final rule in rules.rules) {
      if (rule case MayRunProgram(:final grant)
          when grant.program == program && rule.where.covers(at)) {
        if (!grant.allows(args)) return null;
        return _asNeeded(rule, (
          row: rule.name,
          version: entry,
          timeLimit: grant.timeLimit,
          stdout: grant.stdout,
          stdin: grant.stdin,
        ));
      }
    }
    return null;
  }

  /// The shape and account a post into the conversation of the trajectory
  /// at [at] may go in and as; null when it may not. Null too when [at] is
  /// null or names no [TrajectoryAddress.postEndpoint], since only a
  /// trajectory's own conversation takes a post, and when that endpoint is
  /// on another platform than [at]'s address.
  ///
  /// The one [MayPost] row covering [at] whose shape fits the endpoint answers:
  /// a shape of its platform pinning exactly the names it holds, and only when
  /// the shape admits the values too. The table holds at most one such row, so
  /// no order among rows decides the shape. `to` is [at]'s endpoint, which the caller reads with its address
  /// from the relay's vouched admission of the event that started the
  /// trajectory, never from what the agent proposes.
  ///
  /// With every grant come the row that allowed it and this version, as
  /// every lookup here answers.
  GrantUnderRules<PostGrant<OrdinaryPostShape>>? postGrantFor({
    required TrajectoryAddress? at,
  }) {
    for (final rule in rules.rules) {
      if (rule case MayPost(:final shape, :final goesAs)) {
        if (_fitting<OrdinaryPostShape>(rule, shape, at) case final drawnIn?) {
          final grant = _postGrant(rule, drawnIn, goesAs, at);
          return grant == null ? null : _asNeeded(rule, grant);
        }
      }
    }
    return null;
  }

  /// The card shape and account an approval card may be posted in and as,
  /// into the conversation of the trajectory at [at], and the shape that
  /// replaces it once it is answered; null when none may. The one
  /// [MayPostApprovalCard] row covering [at] whose card shape fits the
  /// endpoint answers, by the rules [postGrantFor] picks a post row by, and
  /// only when both shapes admit the endpoint's values. It judges the
  /// conversation, not the words: whoever posts the card first checks that
  /// `answered` holds its content with the longest result it could end in, or
  /// its buttons could never be taken away.
  ///
  /// It never says a card needs an okay, whatever the row of the action the
  /// card is about needs. A null means no one can be asked here, so an
  /// action needing an okay has no way to get one.
  ({PostGrant<ApprovalCardShape> card, AnsweredCardShape answered})?
  approvalCardGrantFor({required TrajectoryAddress? at}) {
    for (final rule in rules.rules) {
      if (rule case MayPostApprovalCard(
        :final shape,
        :final goesAs,
        :final answeredShape,
      )) {
        if (_fitting<ApprovalCardShape>(rule, shape, at) case final drawnIn?) {
          final card = _postGrant(rule, drawnIn, goesAs, at);
          final answered = rules.postShapes[answeredShape];
          return card != null &&
                  answered is AnsweredCardShape &&
                  answered.admits(card.to) &&
                  _fillsOneSegmentEach(answered, card.to)
              ? (card: card, answered: answered)
              : null;
        }
      }
    }
    return null;
  }

  /// The notice shape and account a refusal notice may go in and as, into the
  /// conversation of the trajectory at [at]; null when none may. The one
  /// [MayPostRefusalNotice] row covering [at] whose shape fits the endpoint
  /// answers, by the rules [postGrantFor] picks a post row by. Whether the
  /// conversation is told of a refusal at all is [refusalsToldAt]'s to say.
  PostGrant<NoticeShape>? refusalNoticeGrantFor({
    required TrajectoryAddress? at,
  }) {
    for (final rule in rules.rules) {
      if (rule case MayPostRefusalNotice(:final shape, :final goesAs)) {
        if (_fitting<NoticeShape>(rule, shape, at) case final drawnIn?) {
          return _postGrant(rule, drawnIn, goesAs, at);
        }
      }
    }
    return null;
  }

  /// The shape and account a model call's text may stream in and as, into the
  /// conversation of the trajectory at [at], while the call runs; null when
  /// it may not. The one [MayStream] row covering [at] whose shape fits the
  /// endpoint answers, by the rules [postGrantFor] picks a post row by.
  PostGrant<LiveTextShape>? streamGrantFor({required TrajectoryAddress? at}) {
    for (final rule in rules.rules) {
      if (rule case MayStream(:final shape, :final goesAs)) {
        if (_fitting<LiveTextShape>(rule, shape, at) case final drawnIn?) {
          return _postGrant(rule, drawnIn, goesAs, at);
        }
      }
    }
    return null;
  }

  /// The shape named [shape], when [rule], drawing in it, covers [at] and it
  /// is one of its endpoint's platform, pinning exactly the names the endpoint
  /// holds.
  S? _fitting<S extends PostShape>(
    Rule rule,
    PostShapeName shape,
    TrajectoryAddress? at,
  ) {
    final to = at?.postEndpoint;
    if (at == null || to == null || at.address.platform != to.platform) {
      return null;
    }
    final drawnIn = rules.postShapes[shape];
    return drawnIn is S &&
            rule.where.covers(at) &&
            drawnIn.platform == to.platform &&
            _samePins(drawnIn.pinNames, to.pinMap.keys)
        ? drawnIn
        : null;
  }

  /// Whether each of [to]'s values that fills a segment of [shape]'s address
  /// is one segment however a site reads it. With a `/`, `\`, `?` or `#` in it, a site
  /// that decodes before it routes would see another address than the one the
  /// table was judged by.
  static bool _fillsOneSegmentEach(PostShape shape, PostEndpoint to) {
    final address = _addressOf(shape);
    if (address == null) return true;
    // A pinned base may be any depth, so only what ends a path matters there.
    if (address.base case PinnedBase(:final name)
        when RegExp('%3F|%23').hasMatch(to.pinMap[name] ?? '')) {
      return false;
    }
    return address.segments.every(
      (segment) =>
          segment is! PinnedSegment ||
          !(to.pinMap[segment.name] ?? '').contains(
            RegExp(r'[/\\?#]|^\u{FEFF}', unicode: true),
          ),
    );
  }

  /// The grant of a [rule] whose shape is [_fitting], or null when [drawnIn]
  /// doesn't admit the endpoint's values or it has no account to go as.
  PostGrant<S>? _postGrant<S extends PostShape>(
    Rule rule,
    S drawnIn,
    GoesAs goesAs,
    TrajectoryAddress? at,
  ) {
    final to = at?.postEndpoint;
    if (to == null ||
        !drawnIn.admitsPins(to.pinMap) ||
        !_fillsOneSegmentEach(drawnIn, to)) {
      return null;
    }
    final account = switch (goesAs) {
      GoesAsAccount(:final account) => account,
      GoesAsNobody() => null,
    };
    if (account == null) return null;
    return (
      shape: drawnIn,
      to: to,
      account: account,
      goesAs: goesAs,
      row: rule.name,
      version: entry,
    );
  }

  /// [grant] as [row] gives it: now, or once okayed.
  GrantUnderRules<G> _asNeeded<G>(RuleThatMayNeedOkay row, G grant) =>
      switch (row.needsFirst) {
        NeedsNothingFirst() => GrantedNow._(grant),
        final NeedsOkayFrom needs => GrantedOnceOkayed._(
          grant,
          needs,
          Set.unmodifiable(rules.people.people.where(needs.who.covers)),
        ),
      };

  /// What this version says about words of [author]'s person, from a trajectory
  /// at [at], crossing to the mission at [mission]: [CrossingAllowed] under
  /// every covering row whose need has happened; or refused as
  /// [AuthorOnNoList], [NoRowCouldLetItGo], or [CrossingNeedsFirst], which
  /// names what the flight director could ask for. Rows only add, so a crossing
  /// goes when any covering row's need is met. [mission] is the target's
  /// mission address, as [missionAddress] gives it, never the address of one
  /// trajectory in it.
  ///
  /// [okayedBy] is every account that okayed this exact text in the sending
  /// conversation, and how long after being asked each did. An okay counts for
  /// a row only within its [NeedsOkayFrom.answerWithin]. A row needing an okay
  /// is met by one from an account whose person its [NeedsOkayFrom.who] covers.
  /// An account on no one's list okays nothing, and nor does the author's own
  /// person under any of their accounts, so a row needing an okay always needs
  /// someone else's. An allowed crossing names, for an okay, every person whose
  /// okay that row counts, so the logbook says on whose say-so the words went,
  /// whatever order the okays came in.
  CrossingUnderRules crossingUnderRules({
    required ActorId author,
    required TrajectoryAddress? at,
    required AddressInExternalSystem mission,
    required Map<ActorId, Duration> okayedBy,
  }) {
    final person = rules.people.personOf(author);
    if (person == null) return AuthorOnNoList._(entry);
    final rows =
        <({RuleName row, NeedsFirst met, Set<PersonName> okaysCounted})>[];
    final asks = <CrossingAsk>{};
    for (final rule in rules.rules) {
      if (rule case MaySendToMission(:final needsFirst)
          when rule.coversCrossing(person: person, at: at, mission: mission)) {
        final Set<PersonName> counted;
        switch (needsFirst) {
          case NeedsNothingFirst():
            counted = const {};
          case final NeedsOkayFrom needs:
            final NeedsOkayFrom(:who, :answerWithin) = needs;
            counted = Set.unmodifiable({
              for (final MapEntry(key: account, value: took)
                  in okayedBy.entries)
                if (took <= answerWithin.duration)
                  if (rules.personWhoMayOkay(account, needs) case final okayer?
                      when okayer != person)
                    okayer,
            });
            if (counted.isEmpty) {
              final askable = {
                for (final p in rules.people.people)
                  if (p != person && who.covers(p)) p,
              };
              if (askable.isNotEmpty) {
                asks.add(
                  AskOkayFromOneOf._(Set.unmodifiable(askable), answerWithin),
                );
              }
              continue;
            }
        }
        rows.add((row: rule.name, met: needsFirst, okaysCounted: counted));
      }
    }
    if (rows.isNotEmpty) {
      return CrossingAllowed._(
        rows: List.unmodifiable(rows),
        author: person,
        version: entry,
      );
    }
    return asks.isEmpty
        ? NoRowCouldLetItGo._(person, entry)
        : CrossingNeedsFirst._(person, Set.unmodifiable(asks), entry);
  }
}

/// What a rules [version] says about a call-settings choice: [ChoiceAllowed],
/// or refused as [ChooserOnNoList] or [NoRowCoversChoice]. The flight director
/// records a refusal as well as an allowed choice, so the person can be told
/// why.
sealed class ChoiceUnderRules {
  const ChoiceUnderRules(this.version);

  final EntryId version;
}

/// Allowed under each of [rows], never empty, for [person], the chooser's
/// person.
final class ChoiceAllowed extends ChoiceUnderRules {
  const ChoiceAllowed._({
    required this.rows,
    required this.person,
    required EntryId version,
  }) : super(version);

  final Set<RuleName> rows;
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
/// [NoRowCouldLetItGo] or [CrossingNeedsFirst]. The flight director can tell
/// the person which, and ask for what a [CrossingNeedsFirst] names.
sealed class CrossingUnderRules {
  const CrossingUnderRules(this.version);

  final EntryId version;
}

/// Allowed under each of [rows], never empty: words of [author] may cross,
/// since what each row names as `met` has happened. For an okay, a row's
/// `okaysCounted` is every person whose okay it counts; otherwise it is empty.
final class CrossingAllowed extends CrossingUnderRules {
  const CrossingAllowed._({
    required this.rows,
    required this.author,
    required EntryId version,
  }) : super(version);

  final List<({RuleName row, NeedsFirst met, Set<PersonName> okaysCounted})>
  rows;
  final PersonName author;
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

/// Not yet: rows cover the crossing, and none's need has happened. Any one of
/// [asks] would let it go, so the flight director may ask for one and ask
/// again.
final class CrossingNeedsFirst extends CrossingUnderRules {
  const CrossingNeedsFirst._(this.author, this.asks, super.version);

  final PersonName author;

  /// Never empty.
  final Set<CrossingAsk> asks;
}

/// Something the flight director can ask for that would let a crossing go:
/// [AskOkayFromOneOf] some people.
sealed class CrossingAsk {
  const CrossingAsk();
}

/// An okay of the exact text from any one of [people]: everyone on the list
/// the row's `okayFrom` covers, except the author. Never empty, and never
/// the author, so every person named is one whose okay would count.
final class AskOkayFromOneOf extends CrossingAsk {
  const AskOkayFromOneOf._(this.people, this.answerWithin);

  final Set<PersonName> people;

  /// How soon after being asked the okay must come to count.
  final AnswerWithin answerWithin;

  @override
  bool operator ==(Object other) =>
      other is AskOkayFromOneOf &&
      other.answerWithin == answerWithin &&
      other.people.length == people.length &&
      other.people.containsAll(people);

  @override
  int get hashCode =>
      Object.hash(answerWithin, Object.hashAllUnordered(people));
}

/// What a model call goes as, and why: [FromStartingModel] when no one
/// chose, [ChosenUnderRow] when the newest choice still stands, or
/// [WithdrawnToStartingModel] when the rules no longer cover it. [D] is the
/// flight director's decision on a choice, which already names its rows.
sealed class CallSettingsGrant<D> {
  const CallSettingsGrant();
}

/// No one chose, so the call goes as [startingModel], from [version].
final class FromStartingModel<D> extends CallSettingsGrant<D> {
  const FromStartingModel(this.version, this.startingModel);

  final EntryId version;
  final ModelAndAccount startingModel;
}

/// The call goes as the choice [decision] allowed.
final class ChosenUnderRow<D> extends CallSettingsGrant<D> {
  const ChosenUnderRow._(this.decision, this.rows, this.version);

  final D decision;

  /// The rows [decision] named that still cover the choice in [version], never
  /// empty.
  final Set<RuleName> rows;

  /// The version in which [rows] still covered the choice, so the call's record
  /// relies on it as well as on the decision.
  final EntryId version;
}

/// No row [decision] named still covers its choice in [version], so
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
  final ModelAndAccount startingModel;
}

/// The people [who] names.
Iterable<PersonName> _peopleIn(Who who) => switch (who) {
  Anyone() => const [],
  Person(:final name) => [name],
  AnyOfPeople(:final names) => names,
};

/// The people whose okay [needs] names.
Iterable<PersonName> _peopleNeeded(NeedsFirst needs) => switch (needs) {
  NeedsNothingFirst() => const [],
  NeedsOkayFrom(:final who) => _peopleIn(who),
};

AddressInExternalSystem _address(JsonValue json) => json.asParsed(
  AddressInExternalSystem.parse,
  const WantedPhrase('an address'),
);
