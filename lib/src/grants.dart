import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show
        ChangingMethod,
        FollowsNoRedirect,
        KeepsJsonFields,
        KeepsWholeBody,
        SavesBodyToFile,
        SendsBuiltFile,
        RedirectRule,
        RedirectsStayUnder,
        ResponseBodyRule,
        decodeSavesBodyToFile,
        decodeSendsBuiltFile,
        decodeResponseBodyRule,
        encodeSavesBodyToFile,
        encodeSendsBuiltFile,
        encodeResponseBodyRule;

import 'path_pattern.dart';
import 'read_strictly.dart';

/// A grant to fetch [from] somewhere, going as [goesAs], keeping what
/// [keeps] lets through of each response: one grant, never the addresses
/// alone, since every bot of a kind reads from the same sites. With
/// [savesToFile], a fetch instead saves the body to a file the trajectory
/// never reads, of at most that rule's bytes, and keeps none of it.
final class GrantToFetch {
  const GrantToFetch(
    this.from,
    this.goesAs, {
    required this.keeps,
    this.savesToFile,
  });

  /// [json] read back, strictly: a key it does not know, or a part that is
  /// not what it names, throws a [FormatException] naming the part. A key
  /// it does not know is never skipped, since a reader that skipped one
  /// would skip whatever it restricts.
  static GrantToFetch fromJson(JsonObject json) {
    for (final removed in _RemovedFetchKey.values) {
      if (json.has(removed.key.text)) {
        throw JsonFieldException.at(
          json.path.vouched(removed.key),
          const WantedPhrase(
            'a key since 0.33.0: a fetch saves to a file (savesToFile), and a '
            'runProgram row reads it',
          ),
        );
      }
    }
    exactly(json, const [
      .constant('from'),
      .constant('goesAs'),
      .constant('keeps'),
      .constant('savesToFile'),
    ]);
    return GrantToFetch(
      WhereFetchesReadFrom._fromJson(json.object('from')),
      GoesAs.fromJson(json.object('goesAs')),
      keeps: readKeeps(json),
      savesToFile: json.has('savesToFile')
          ? decodeSavesBodyToFile(json.value('savesToFile'))
          : null,
    );
  }

  final WhereFetchesReadFrom from;
  final GoesAs goesAs;

  /// What of a response's body reaches the trajectory, which the flight
  /// director copies whole into the granted request.
  final ResponseBodyRule keeps;

  /// How many bytes a fetch may save to a file; null when no fetch under
  /// this grant saves one.
  final SavesBodyToFile? savesToFile;

  @override
  bool operator ==(Object other) =>
      other is GrantToFetch &&
      other.from == from &&
      other.goesAs == goesAs &&
      other.keeps == keeps &&
      other.savesToFile == savesToFile;

  @override
  int get hashCode => Object.hash(from, goesAs, keeps, savesToFile);

  JsonObject toJson() => JsonObject.of({
    'from': from._toJson(),
    'goesAs': goesAs._toJson(),
    'keeps': encodeResponseBodyRule(keeps),
    if (savesToFile case final saves?)
      'savesToFile': encodeSavesBodyToFile(saves),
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

  static WhereFetchesReadFrom _fromJson(JsonObject json) {
    switch (json.oneOf('kind', _FromKind.values, (kind) => kind.name)) {
      case _FromKind.addressesUnder:
        exactly(json, const [.constant('kind'), .constant('prefix')]);
        return FromAddressesUnder(
          _addressPrefixFromJson(json.object('prefix')),
        );
      case _FromKind.pathsMatching:
        exactly(json, const [
          .constant('kind'),
          .constant('origin'),
          .constant('patterns'),
        ]);
        return FromPathsMatching.of(decodeOrigin(json.value('origin')), [
              for (final pattern in json.objects('patterns'))
                _pathPatternFromJson(pattern),
            ]) ??
            (throw JsonFieldException.at(
              json.path.named('patterns'),
              const WantedPhrase('a list of at least one pattern'),
            ));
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
    'patterns': [for (final pattern in patterns) _pathPatternToJson(pattern)],
  });
}

/// [pattern] as a rules file writes it.
JsonObject _pathPatternToJson(PathPattern pattern) => JsonObject.of({
  'path': pattern.path,
  'queryOptions': [
    for (final MapEntry(key: name, value: rule) in pattern.queryOptions.entries)
      {
        'name': name.value,
        'presence': rule.presence.name,
        'wordsFrom': [for (final word in rule.wordsFrom) word.value],
      },
  ],
});

/// [json] as a [PathPattern], read strictly.
PathPattern _pathPatternFromJson(JsonObject json) {
  exactly(json, const [.constant('path'), .constant('queryOptions')]);
  final options = <QueryOptionName, QueryOptionRule>{};
  for (final option in json.objects('queryOptions')) {
    exactly(option, const [
      .constant('name'),
      .constant('presence'),
      .constant('wordsFrom'),
    ]);
    final name = option.parsed(
      'name',
      QueryOptionName.parse,
      const WantedPhrase('a query option name'),
    );
    final rule =
        QueryOptionRule.of(
          option.oneOf(
            'presence',
            QueryOptionPresence.values,
            (presence) => presence.name,
          ),
          [
            for (final word in option.value('wordsFrom').asList())
              word.asParsed(
                QueryOptionWord.parse,
                const WantedPhrase('a word, letters only'),
              ),
          ],
        ) ??
        (throw JsonFieldException.at(
          option.path.named('wordsFrom'),
          const WantedPhrase('a list of at least one word'),
        ));
    if (options.containsKey(name)) {
      throw JsonFieldException.at(
        option.path.named('name'),
        const WantedPhrase('a name no earlier query option has'),
      );
    }
    options[name] = rule;
  }
  return PathPattern.parse(json.string('path'), queryOptions: options) ??
      (throw JsonFieldException.at(
        json.path.named('path'),
        const WantedPhrase('a path pattern'),
      ));
}

/// A grant to create things on [origin], at the paths one of [patterns]
/// matches, as [account]: a PUT whose body is a built file, one a program
/// made in the suit's `built/` folder, of at most [sendsBuiltFile]'s bytes,
/// keeping what [keeps] lets through of the answer and following no
/// redirect. Which program built it (a Word document from Markdown, say) is
/// the program row's to decide, never this one's.
///
/// A PUT to a path that already holds something replaces it unless the
/// site is told not to, and Graph replaces one by default. So the grant
/// names, in [refusesOverwriteBy], the query option and word that tell its
/// site to refuse instead, and every one of [patterns] must carry exactly
/// that word under that option. Which option a site reads, and on which
/// paths it honours it, is the operator's to know: a row naming the wrong
/// option, or a pattern where the site ignores it, grants writes that
/// replace.
final class GrantToCreateFromBuiltFile {
  const GrantToCreateFromBuiltFile._(
    this.origin,
    this.patterns,
    this._pinned,
    this.account,
    this.sendsBuiltFile,
    this.keeps,
    this.refusesOverwriteBy,
  );

  /// The grant, or null when [patterns] names none, one of them names
  /// [refusesOverwriteBy]'s option in any case or spells an escape,
  /// [sendsBuiltFile] is by another method than PUT, or [keeps] keeps whether
  /// there are more pages, which no write keeps.
  static GrantToCreateFromBuiltFile? of({
    required Origin origin,
    required Iterable<PathPattern> patterns,
    required Account account,
    required SendsBuiltFile sendsBuiltFile,
    required KeepsJsonFields keeps,
    required RefusesOverwriteBy refusesOverwriteBy,
  }) {
    final written = Set<PathPattern>.unmodifiable(patterns);
    if (written.isEmpty ||
        sendsBuiltFile.method != ChangingMethod.put ||
        keeps.keepsWhetherMorePages) {
      return null;
    }
    final pinned = <PathPattern>{};
    for (final pattern in written) {
      final narrowed = pinnedExactly(
        pattern,
        refusesOverwriteBy.option,
        refusesOverwriteBy.word,
      );
      if (narrowed == null) return null;
      pinned.add(narrowed);
    }
    return GrantToCreateFromBuiltFile._(
      origin,
      written,
      Set.unmodifiable(pinned),
      account,
      sendsBuiltFile,
      keeps,
      refusesOverwriteBy,
    );
  }

  /// [json] read back, strictly, as [GrantToFetch.fromJson] reads its
  /// parts.
  static GrantToCreateFromBuiltFile fromJson(JsonObject json) {
    exactly(json, const [
      .constant('origin'),
      .constant('patterns'),
      .constant('account'),
      .constant('sendsBuiltFile'),
      .constant('keeps'),
      .constant('refusesOverwriteBy'),
    ]);
    final refuses = RefusesOverwriteBy._fromJson(
      json.object('refusesOverwriteBy'),
    );
    final patterns = [
      for (final pattern in json.objects('patterns'))
        _pathPatternFromJson(pattern),
    ];
    final at = json.path.named('patterns');
    if (patterns.isEmpty) {
      throw JsonFieldException.at(
        at,
        const WantedPhrase('a list of at least one pattern'),
      );
    }
    for (final (i, pattern) in patterns.indexed) {
      if (spellsAnEscape(pattern)) {
        throw JsonFieldException.at(
          at.element(i).named('path'),
          const WantedPhrase('spelled with no literal or suffix escaped'),
        );
      }
      // The word and the spelling are already checked, so only naming the
      // option, in any case, makes the pin fail.
      if (pinnedExactly(pattern, refuses.option, refuses.word) == null) {
        throw JsonFieldException.at(
          at.element(i).named('queryOptions'),
          const WantedPhrase(
            'free of the option refusesOverwriteBy pins, in every case',
          ),
        );
      }
    }
    final sends = decodeSendsBuiltFile(json.value('sendsBuiltFile'));
    if (sends.method != ChangingMethod.put) {
      throw JsonFieldException.at(
        json.path.named('sendsBuiltFile').named('method'),
        const WantedPhrase('"put", the only method a site creates by yet'),
      );
    }
    final jsonFields = switch (readKeeps(json)) {
      final KeepsJsonFields fields when !fields.keepsWhetherMorePages => fields,
      KeepsJsonFields() || KeepsWholeBody() => throw JsonFieldException.at(
        json.path.named('keeps'),
        const WantedPhrase('jsonFields without morePages'),
      ),
    };
    // Every way of() refuses is refused above, each naming its field.
    return of(
          origin: decodeOrigin(json.value('origin')),
          patterns: patterns,
          account: decodeAccount(json.value('account')),
          sendsBuiltFile: sends,
          keeps: jsonFields,
          refusesOverwriteBy: refuses,
        ) ??
        (throw JsonFieldException.at(
          json.path,
          const WantedPhrase('a grant to create from a built file'),
        ));
  }

  final Origin origin;

  /// The paths something may be created at, as written. A write matches
  /// one only also carrying [refusesOverwriteBy]'s option once, with
  /// exactly its word.
  final Set<PathPattern> patterns;

  /// [patterns], each also carrying [refusesOverwriteBy] exactly. Never
  /// handed out, since a rules file can't hold that exactness.
  final Set<PathPattern> _pinned;

  /// Who every write under this grant goes as. A write is always someone's,
  /// so it is never nobody.
  final Account account;

  /// How many bytes the built file sent may hold, and the method it is sent
  /// by: always PUT, since no site yet creates from uploaded bytes by another.
  final SendsBuiltFile sendsBuiltFile;

  /// What of the site's answer reaches the trajectory.
  final KeepsJsonFields keeps;

  final RefusesOverwriteBy refusesOverwriteBy;

  /// Whether a write to [path] on [site] is one this grant covers, when it is
  /// sent by [sendsBuiltFile]'s method.
  bool covers(Origin site, WebPath path) =>
      site == origin && _pinned.any((pattern) => pattern.matches(path));

  /// Whether some write could be covered by both this and [other].
  bool sharesAPathWith(GrantToCreateFromBuiltFile other) =>
      origin == other.origin &&
      _pinned.any((pattern) => other._pinned.any(pattern.sharesAPathWith));

  @override
  bool operator ==(Object other) =>
      other is GrantToCreateFromBuiltFile &&
      other.origin == origin &&
      other.patterns.length == patterns.length &&
      other.patterns.containsAll(patterns) &&
      other.account == account &&
      other.sendsBuiltFile == sendsBuiltFile &&
      other.keeps == keeps &&
      other.refusesOverwriteBy == refusesOverwriteBy;

  @override
  int get hashCode => Object.hash(
    origin,
    Object.hashAllUnordered(patterns),
    account,
    sendsBuiltFile,
    keeps,
    refusesOverwriteBy,
  );

  JsonObject toJson() => JsonObject.of({
    'origin': encodeOrigin(origin),
    'patterns': [for (final pattern in patterns) _pathPatternToJson(pattern)],
    'account': encodeAccount(account),
    'sendsBuiltFile': encodeSendsBuiltFile(sendsBuiltFile),
    'keeps': encodeResponseBodyRule(keeps),
    'refusesOverwriteBy': refusesOverwriteBy._toJson(),
  });
}

/// The query [option] whose value [word] tells a site to refuse a write to
/// a path that already holds something, rather than replace it: for Graph,
/// `@microsoft.graph.conflictBehavior` and `fail`.
final class RefusesOverwriteBy {
  const RefusesOverwriteBy(this.option, this.word);

  static RefusesOverwriteBy _fromJson(JsonObject json) {
    exactly(json, const [.constant('option'), .constant('word')]);
    return RefusesOverwriteBy(
      json.parsed(
        'option',
        QueryOptionName.parse,
        const WantedPhrase('a query option name'),
      ),
      json.parsed(
        'word',
        QueryOptionWord.parse,
        const WantedPhrase('a word, letters only'),
      ),
    );
  }

  final QueryOptionName option;
  final QueryOptionWord word;

  @override
  bool operator ==(Object other) =>
      other is RefusesOverwriteBy &&
      other.option == option &&
      other.word == word;

  @override
  int get hashCode => Object.hash(option, word);

  JsonObject _toJson() =>
      JsonObject.of({'option': option.value, 'word': word.value});
}

/// The tag a [WhereFetchesReadFrom] carries on the wire.
enum _FromKind { addressesUnder, pathsMatching }

/// A grant to make web requests [to] somewhere, going as [goesAs], keeping
/// what [keeps] lets through of each response.
final class GrantToMakeWebRequests {
  const GrantToMakeWebRequests(this.to, this.goesAs, {required this.keeps});

  /// [json] read back, strictly, as [GrantToFetch.fromJson] reads its
  /// parts.
  static GrantToMakeWebRequests fromJson(JsonObject json) {
    exactly(json, const [
      .constant('to'),
      .constant('goesAs'),
      .constant('keeps'),
    ]);
    return GrantToMakeWebRequests(
      WhereWebRequestsGo._fromJson(json.object('to')),
      GoesAs.fromJson(json.object('goesAs')),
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

/// Where web requests may go: [ToAddressesUnder] a prefix the rules name.
/// A post goes under a post shape, by a `MayPost` row, and a table is refused
/// when a prefix here reaches where a row posts as the same account.
sealed class WhereWebRequestsGo {
  const WhereWebRequestsGo();

  static WhereWebRequestsGo _fromJson(JsonObject json) {
    switch (json.oneOf('kind', _WhereKind.values, (kind) => kind.name)) {
      case _WhereKind.addressesUnder:
        exactly(json, const [.constant('kind'), .constant('prefix')]);
        return ToAddressesUnder(_addressPrefixFromJson(json.object('prefix')));
    }
  }

  /// The redirects a request to [path] on [site] may follow when it goes
  /// here, or null when it doesn't go here. The rule is this grant's own
  /// limit, carried whole, never one derived from the path.
  RedirectRule? redirectsFor(Origin site, WebPath path);

  /// Whether a request sent with [method] may go here.
  bool allows(ChangingMethod method);

  /// Whether some request could go both here and to [other].
  bool sharesAnAddressWith(WhereWebRequestsGo other) => switch ((this, other)) {
    (ToAddressesUnder(prefix: final a), ToAddressesUnder(prefix: final b)) =>
      a.origin == b.origin && prefixesMeet(a.pathPrefix, b.pathPrefix),
  };

  JsonObject _toJson();
}

/// Requests go to the addresses under [prefix].
final class ToAddressesUnder extends WhereWebRequestsGo {
  const ToAddressesUnder(this.prefix);

  final AddressPrefix prefix;

  /// A redirect stays under exactly [prefix].
  @override
  RedirectRule? redirectsFor(Origin site, WebPath path) =>
      prefix.covers(site, path) ? RedirectsStayUnder(prefix) : null;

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

/// The tag a [WhereWebRequestsGo] carries on the wire.
enum _WhereKind { addressesUnder }

/// [json] as an [AddressPrefix], read strictly: is_effects' reader skips a
/// key it does not know.
AddressPrefix _addressPrefixFromJson(JsonObject json) {
  exactly(json, const [.constant('origin'), .constant('pathPrefix')]);
  return AddressPrefix.of(
    decodeOrigin(json.value('origin')),
    decodePathPrefix(json.value('pathPrefix')),
  );
}

/// Who a request to a granted address goes as: a [GoesAsAccount], or
/// [GoesAsNobody]. Never null, so "no account" cannot be read as "any
/// account", here or on the wire.
sealed class GoesAs {
  const GoesAs();

  /// [json] read back, strictly, as [toJson] writes it.
  static GoesAs fromJson(JsonObject json) {
    switch (json.oneOf('kind', _GoesAsKind.values, (kind) => kind.name)) {
      case _GoesAsKind.account:
        exactly(json, const [.constant('kind'), .constant('account')]);
        return GoesAsAccount(decodeAccount(json.value('account')));
      case _GoesAsKind.nobody:
        exactly(json, const [.constant('kind')]);
        return const GoesAsNobody();
    }
  }

  /// The grant as a rules file writes it.
  JsonObject toJson() => _toJson();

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
enum _GoesAsKind { account, nobody }

/// Keys a fetch grant no longer takes, refused by name so an operator
/// reading the refusal sees what replaced them.
enum _RemovedFetchKey {
  readsText(.constant('readsText')),
  readsWordText(.constant('readsWordText'));

  const _RemovedFetchKey(this.key);

  final VouchedText key;
}
