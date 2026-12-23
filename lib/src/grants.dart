import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/bot_pool.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show
        PostEndpoint,
        PostsThroughDriverToAddress,
        PostsUnderWebAddress,
        PostsWithPinnedBodyFields;
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show
        ChangingMethod,
        FollowsNoRedirect,
        ReadsWordText,
        RedirectRule,
        RedirectsStayUnder,
        ResponseBodyRule,
        decodeReadsWordText,
        decodeResponseBodyRule,
        encodeReadsWordText,
        encodeResponseBodyRule;

import 'path_pattern.dart';
import 'read_strictly.dart';

/// A grant to fetch [from] somewhere, going as [goesAs], keeping what
/// [keeps] lets through of each response: one grant, never the addresses
/// alone, since every bot of a kind reads from the same sites. With
/// [readsWordText], a fetch may instead keep a window of a Word document's
/// text, as that rule bounds it.
final class GrantToFetch {
  const GrantToFetch(
    this.from,
    this.goesAs, {
    required this.keeps,
    this.readsWordText,
  });

  /// [json] read back, strictly: a key it does not know, or a part that is
  /// not what it names, throws a [FormatException] naming the part. A key
  /// it does not know is never skipped, since a reader that skipped one
  /// would skip whatever it restricts.
  static GrantToFetch fromJson(JsonObject json, String field) {
    exactly(field, json, const {'from', 'goesAs', 'keeps', 'readsWordText'});
    return GrantToFetch(
      WhereFetchesReadFrom._fromJson(json.object('from'), '$field.from'),
      GoesAs._fromJson(json.object('goesAs'), '$field.goesAs'),
      keeps: readKeeps(json),
      readsWordText: json.has('readsWordText')
          ? decodeReadsWordText(json.value('readsWordText'))
          : null,
    );
  }

  final WhereFetchesReadFrom from;
  final GoesAs goesAs;

  /// What of a response's body reaches the trajectory, which the airlock
  /// copies whole into the granted request.
  final ResponseBodyRule keeps;

  /// How much of a Word document's text a fetch may keep, and which reader
  /// cuts it; null when no fetch under this grant may read one.
  final ReadsWordText? readsWordText;

  @override
  bool operator ==(Object other) =>
      other is GrantToFetch &&
      other.from == from &&
      other.goesAs == goesAs &&
      other.keeps == keeps &&
      other.readsWordText == readsWordText;

  @override
  int get hashCode => Object.hash(from, goesAs, keeps, readsWordText);

  JsonObject toJson() => JsonObject.of({
    'from': from._toJson(),
    'goesAs': goesAs._toJson(),
    'keeps': encodeResponseBodyRule(keeps),
    if (readsWordText case final reads?)
      'readsWordText': encodeReadsWordText(reads),
  });
}

/// The required `keeps` of [json]. Its refusals name the field's path,
/// never a name the rule holds.
ResponseBodyRule readKeeps(JsonObject json) =>
    decodeResponseBodyRule(json.value('keeps'));

/// Where fetches may read from: [FromAddressesUnder] a prefix the rules
/// name, or [FromPathsMatching], only the paths the rules' patterns spell.
sealed class WhereFetchesReadFrom {
  const WhereFetchesReadFrom();

  static WhereFetchesReadFrom _fromJson(JsonObject json, String field) {
    switch (oneOf(_FromKind.values, json.string('kind'), '$field.kind')) {
      case _FromKind.addressesUnder:
        exactly(field, json, const {'kind', 'prefix'});
        return FromAddressesUnder(
          _addressPrefixFromJson(json.object('prefix'), '$field.prefix'),
        );
      case _FromKind.pathsMatching:
        exactly(field, json, const {'kind', 'origin', 'patterns'});
        return FromPathsMatching.of(decodeOrigin(json.value('origin')), [
              for (final (i, pattern) in json.objects('patterns').indexed)
                _pathPatternFromJson(pattern, '$field.patterns[$i]'),
            ]) ??
            (throw refused('$field.patterns', 'names no pattern'));
    }
  }

  /// The redirects a fetch of [path] on [site] may follow when it reads
  /// from here, or null when it doesn't read from here. The rule is this
  /// grant's own limit, carried whole, never one derived from the path.
  RedirectRule? redirectsFor(Origin site, WebPath path);

  /// Whether some address is both here and in [other].
  bool sharesAnAddressWith(WhereFetchesReadFrom other) => switch ((
    this,
    other,
  )) {
    (
      FromAddressesUnder(prefix: final a),
      FromAddressesUnder(prefix: final b),
    ) =>
      a.origin == b.origin && prefixesMeet(a.pathPrefix, b.pathPrefix),
    (
      FromAddressesUnder(:final prefix),
      FromPathsMatching(:final origin, :final patterns),
    ) ||
    (
      FromPathsMatching(:final origin, :final patterns),
      FromAddressesUnder(:final prefix),
    ) =>
      prefix.origin == origin &&
          patterns.any((pattern) => pattern.reachesUnder(prefix.pathPrefix)),
    (
      FromPathsMatching(origin: final o, patterns: final mine),
      FromPathsMatching(origin: final p, patterns: final theirs),
    ) =>
      o == p && mine.any((pattern) => theirs.any(pattern.sharesAPathWith)),
  };

  JsonObject _toJson();
}

/// Fetches read from the addresses under [prefix].
final class FromAddressesUnder extends WhereFetchesReadFrom {
  const FromAddressesUnder(this.prefix);

  final AddressPrefix prefix;

  /// A redirect stays under exactly [prefix].
  @override
  RedirectRule? redirectsFor(Origin site, WebPath path) =>
      prefix.covers(site, path) ? RedirectsStayUnder(prefix) : null;

  @override
  bool operator ==(Object other) =>
      other is FromAddressesUnder && other.prefix == prefix;

  @override
  int get hashCode => prefix.hashCode;

  @override
  JsonObject _toJson() => JsonObject.of({
    'kind': _FromKind.addressesUnder.name,
    'prefix': encodeAddressPrefix(prefix),
  });
}

/// Fetches read from [origin], only the paths one of [patterns] matches.
///
/// For a site where a prefix can't bound a read: one that names a thing in
/// a folder by a segment that isn't the folder's, or a thing by an id that
/// names no folder at all. The patterns spell the routes a read may take,
/// and every other route is refused rather than checked.
final class FromPathsMatching extends WhereFetchesReadFrom {
  const FromPathsMatching._(this.origin, this.patterns);

  /// The grant's source, or null when [patterns] names none.
  static FromPathsMatching? of(Origin origin, Iterable<PathPattern> patterns) {
    final all = Set<PathPattern>.unmodifiable(patterns);
    return all.isEmpty ? null : FromPathsMatching._(origin, all);
  }

  final Origin origin;
  final Set<PathPattern> patterns;

  /// No redirect is followed: a pattern bounds exactly the paths it
  /// spells, and no prefix of one bounds a redirect as tightly.
  @override
  RedirectRule? redirectsFor(Origin site, WebPath path) =>
      site == origin && patterns.any((pattern) => pattern.matches(path))
      ? const FollowsNoRedirect()
      : null;

  @override
  bool operator ==(Object other) =>
      other is FromPathsMatching &&
      other.origin == origin &&
      other.patterns.length == patterns.length &&
      other.patterns.containsAll(patterns);

  @override
  int get hashCode => Object.hash(origin, Object.hashAllUnordered(patterns));

  @override
  JsonObject _toJson() => JsonObject.of({
    'kind': _FromKind.pathsMatching.name,
    'origin': encodeOrigin(origin),
    'patterns': [
      for (final pattern in patterns)
        {
          'path': pattern.path,
          'queryOptions': [
            for (final MapEntry(key: name, value: rule)
                in pattern.queryOptions.entries)
              {
                'name': name.value,
                'presence': rule.presence.name,
                'wordsFrom': [...rule.wordsFrom],
              },
          ],
        },
    ],
  });
}

/// [json] as a [PathPattern], read strictly.
PathPattern _pathPatternFromJson(JsonObject json, String field) {
  exactly(field, json, const {'path', 'queryOptions'});
  final options = <QueryOptionName, QueryOptionRule>{};
  for (final (i, option) in json.objects('queryOptions').indexed) {
    final at = '$field.queryOptions[$i]';
    exactly(at, option, const {'name', 'presence', 'wordsFrom'});
    final name =
        QueryOptionName.parse(option.string('name')) ??
        (throw refused('$at.name', 'not a query option name'));
    final rule =
        QueryOptionRule.of(
          oneOf(
            QueryOptionPresence.values,
            option.string('presence'),
            '$at.presence',
          ),
          [
            for (final (j, word) in option.list('wordsFrom').indexed)
              word is String
                  ? word
                  : throw refused('$at.wordsFrom[$j]', 'not a word'),
          ],
        ) ??
        (throw refused('$at.wordsFrom', 'not a list of words'));
    if (options.containsKey(name)) {
      throw refused('$at.name', 'an earlier query option has this name');
    }
    options[name] = rule;
  }
  return PathPattern.parse(json.string('path'), queryOptions: options) ??
      (throw refused('$field.path', 'not a path pattern'));
}

/// The tag a [WhereFetchesReadFrom] carries on the wire.
enum _FromKind { addressesUnder, pathsMatching }

/// A grant to make web requests [to] somewhere, going as [goesAs], keeping
/// what [keeps] lets through of each response.
final class GrantToMakeWebRequests {
  const GrantToMakeWebRequests(this.to, this.goesAs, {required this.keeps});

  /// [json] read back, strictly, as [GrantToFetch.fromJson] reads its
  /// parts.
  static GrantToMakeWebRequests fromJson(JsonObject json, String field) {
    exactly(field, json, const {'to', 'goesAs', 'keeps'});
    return GrantToMakeWebRequests(
      WhereWebRequestsGo._fromJson(json.object('to'), '$field.to'),
      GoesAs._fromJson(json.object('goesAs'), '$field.goesAs'),
      keeps: readKeeps(json),
    );
  }

  final WhereWebRequestsGo to;
  final GoesAs goesAs;

  /// What of a response's body reaches the trajectory, as
  /// [GrantToFetch.keeps].
  final ResponseBodyRule keeps;

  @override
  bool operator ==(Object other) =>
      other is GrantToMakeWebRequests &&
      other.to == to &&
      other.goesAs == goesAs &&
      other.keeps == keeps;

  @override
  int get hashCode => Object.hash(to, goesAs, keeps);

  JsonObject toJson() => JsonObject.of({
    'to': to._toJson(),
    'goesAs': goesAs._toJson(),
    'keeps': encodeResponseBodyRule(keeps),
  });
}

/// Where web requests may go: [ToAddressesUnder] a prefix the rules name,
/// or [ToTrajectoryConversation], wherever the trajectory posts into its own
/// conversation.
sealed class WhereWebRequestsGo {
  const WhereWebRequestsGo();

  static WhereWebRequestsGo _fromJson(JsonObject json, String field) {
    switch (oneOf(_WhereKind.values, json.string('kind'), '$field.kind')) {
      case _WhereKind.addressesUnder:
        exactly(field, json, const {'kind', 'prefix'});
        return ToAddressesUnder(
          _addressPrefixFromJson(json.object('prefix'), '$field.prefix'),
        );
      case _WhereKind.trajectoryConversation:
        exactly(field, json, const {'kind', 'onOneOf'});
        return ToTrajectoryConversation.of([
              for (final origin in json.value('onOneOf').asList())
                decodeOrigin(origin),
            ]) ??
            (throw refused('$field.onOneOf', 'names no origin'));
    }
  }

  /// The redirects a request to [path] on [site] may follow when it goes
  /// here, or null when it doesn't go here. The rule is this grant's own
  /// limit, carried whole, never one derived from the path.
  RedirectRule? redirectsFor(
    Origin site,
    WebPath path,
    PostEndpoint? postEndpoint,
  );

  /// Whether a request sent with [method] may go here.
  bool allows(ChangingMethod method);

  /// Whether some request could go both here and to [other]. A post
  /// endpoint is known only from the event that starts a trajectory, so one
  /// on an origin a prefix is on counts as sharing an address with it.
  bool sharesAnAddressWith(WhereWebRequestsGo other) => switch ((this, other)) {
    (ToAddressesUnder(prefix: final a), ToAddressesUnder(prefix: final b)) =>
      a.origin == b.origin && prefixesMeet(a.pathPrefix, b.pathPrefix),
    (
      ToAddressesUnder(:final prefix),
      ToTrajectoryConversation(:final onOneOf),
    ) ||
    (
      ToTrajectoryConversation(:final onOneOf),
      ToAddressesUnder(:final prefix),
    ) => onOneOf.contains(prefix.origin),
    (
      ToTrajectoryConversation(onOneOf: final mine),
      ToTrajectoryConversation(onOneOf: final theirs),
    ) =>
      mine.any(theirs.contains),
  };

  JsonObject _toJson();
}

/// Requests go to the addresses under [prefix].
final class ToAddressesUnder extends WhereWebRequestsGo {
  const ToAddressesUnder(this.prefix);

  final AddressPrefix prefix;

  /// A redirect stays under exactly [prefix].
  @override
  RedirectRule? redirectsFor(
    Origin site,
    WebPath path,
    PostEndpoint? postEndpoint,
  ) => prefix.covers(site, path) ? RedirectsStayUnder(prefix) : null;

  /// Every method, DELETE and PATCH included: no row names its methods
  /// yet, so a row under a prefix lets out whatever a request there does.
  @override
  bool allows(ChangingMethod method) => true;

  @override
  bool operator ==(Object other) =>
      other is ToAddressesUnder && other.prefix == prefix;

  @override
  int get hashCode => prefix.hashCode;

  @override
  JsonObject _toJson() => JsonObject.of({
    'kind': _WhereKind.addressesUnder.name,
    'prefix': encodeAddressPrefix(prefix),
  });
}

/// Requests go under the post endpoint of the event that started the
/// trajectory, when that endpoint is on one of [onOneOf]. One row covers
/// every trajectory its `where` covers, while each trajectory's conversation is its
/// own, so a grant can't name the conversation. The
/// endpoint comes from the inbound event, so the rules name the origins it
/// may be on, never leaving them open.
final class ToTrajectoryConversation extends WhereWebRequestsGo {
  const ToTrajectoryConversation._(this.onOneOf);

  /// The grant's destination, or null when [onOneOf] names no origin.
  static ToTrajectoryConversation? of(Iterable<Origin> onOneOf) {
    final origins = Set<Origin>.unmodifiable(onOneOf);
    return origins.isEmpty ? null : ToTrajectoryConversation._(origins);
  }

  final Set<Origin> onOneOf;

  /// A redirect stays under exactly the endpoint's own prefix.
  @override
  RedirectRule? redirectsFor(
    Origin site,
    WebPath path,
    PostEndpoint? postEndpoint,
  ) => switch (postEndpoint) {
    PostsUnderWebAddress(:final prefix)
        when onOneOf.contains(postEndpoint.origin) &&
            postEndpoint.admitsAddress(site, path) =>
      RedirectsStayUnder(prefix),
    // These endpoints name the conversation in the request's body, which
    // these rules never read, so no raw request to one is confined to it.
    // A driver endpoint takes no web request at all: its driver sends.
    PostsUnderWebAddress() ||
    PostsWithPinnedBodyFields() ||
    PostsThroughDriverToAddress() ||
    null => null,
  };

  /// POST, a new message, and PUT, which replaces one already sent: Teams
  /// lets a bot replace only its own messages. Never DELETE or PATCH.
  @override
  bool allows(ChangingMethod method) => switch (method) {
    ChangingMethod.post || ChangingMethod.put => true,
    ChangingMethod.patch || ChangingMethod.delete => false,
  };

  @override
  bool operator ==(Object other) =>
      other is ToTrajectoryConversation &&
      other.onOneOf.length == onOneOf.length &&
      other.onOneOf.containsAll(onOneOf);

  @override
  int get hashCode => Object.hashAllUnordered(onOneOf);

  @override
  JsonObject _toJson() => JsonObject.of({
    'kind': _WhereKind.trajectoryConversation.name,
    'onOneOf': [for (final origin in onOneOf) encodeOrigin(origin)],
  });
}

/// The tag a [WhereWebRequestsGo] carries on the wire.
enum _WhereKind { addressesUnder, trajectoryConversation }

/// [json] as an [AddressPrefix], read strictly: is_effects' reader skips a
/// key it does not know.
AddressPrefix _addressPrefixFromJson(JsonObject json, String field) {
  exactly(field, json, const {'origin', 'pathPrefix'});
  return AddressPrefix.of(
    decodeOrigin(json.value('origin')),
    decodePathPrefix(json.value('pathPrefix')),
  );
}

/// Who a request to a granted address goes as: a [GoesAsAccount], a
/// [GoesAsBotLeasedFrom], or [GoesAsNobody]. Never null, so "no account" cannot be read as "any
/// account", here or on the wire.
sealed class GoesAs {
  const GoesAs();

  static GoesAs _fromJson(JsonObject json, String field) {
    switch (oneOf(_GoesAsKind.values, json.string('kind'), '$field.kind')) {
      case _GoesAsKind.account:
        exactly(field, json, const {'kind', 'account'});
        return GoesAsAccount(
          decodeAccount(json.raw('account'), '$field.account'),
        );
      case _GoesAsKind.botLeasedFrom:
        exactly(field, json, const {'kind', 'pool'});
        return GoesAsBotLeasedFrom(
          decodeBotPool(json.raw('pool'), '$field.pool'),
        );
      case _GoesAsKind.nobody:
        exactly(field, json, const {'kind'});
        return const GoesAsNobody();
    }
  }

  JsonObject _toJson();
}

/// Requests go as [account].
final class GoesAsAccount extends GoesAs {
  const GoesAsAccount(this.account);

  final Account account;

  @override
  bool operator ==(Object other) =>
      other is GoesAsAccount && other.account == account;

  @override
  int get hashCode => account.hashCode;

  @override
  JsonObject _toJson() => JsonObject.of({
    'kind': _GoesAsKind.account.name,
    'account': encodeAccount(account),
  });
}

/// Requests go as the account of the bot this trajectory leases from [pool],
/// whichever bot that is when the request is decided. A row is written
/// before any bot is leased, and covers every trajectory its `where` covers,
/// so a grant can't name the bot; granting every bot in the pool would let one trajectory
/// post as another's. With no lease from [pool], the grant matches nothing.
final class GoesAsBotLeasedFrom extends GoesAs {
  const GoesAsBotLeasedFrom(this.pool);

  final BotPool pool;

  @override
  bool operator ==(Object other) =>
      other is GoesAsBotLeasedFrom && other.pool == pool;

  @override
  int get hashCode => pool.hashCode;

  @override
  JsonObject _toJson() => JsonObject.of({
    'kind': _GoesAsKind.botLeasedFrom.name,
    'pool': encodeBotPool(pool),
  });
}

/// Requests go under no account.
final class GoesAsNobody extends GoesAs {
  const GoesAsNobody();

  @override
  bool operator ==(Object other) => other is GoesAsNobody;

  @override
  int get hashCode => (GoesAsNobody).hashCode;

  @override
  JsonObject _toJson() => JsonObject.of({'kind': _GoesAsKind.nobody.name});
}

/// The tag a [GoesAs] carries on the wire.
enum _GoesAsKind { account, botLeasedFrom, nobody }
