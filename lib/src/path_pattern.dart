import 'dart:math' as math;

import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';

/// The paths one kind of read or creation may take on a site: segments,
/// each a literal or a `{name}`, with at most one `{folders}` standing for any
/// number of them, and the query options it may or must carry.
///
/// Written as a path, such as `/drives/b!D/items/01F:/{name}:/content`. A
/// literal segment is compared decoded, as [PathPrefix] compares them, so
/// `01F%3A` is `01F:`; except in a create row, whose patterns are spelled with
/// no escape and match literals, the suffix after `{name}` and the name's own
/// escaping as written (see `pinnedExactly`). `{name}` is one segment naming
/// one thing in the place the literals before it lead to, never a way past it:
/// once decoded, a name [PathSegment.parse] accepts. It may end in a fixed
/// literal suffix, as `{name}:` does.
///
/// `{folders}` is any number of segments, none included, each what a bare
/// `{name}` takes. Only literals come before it, so it stays under one fixed
/// place, and a `{name}` comes after it. There is no other wildcard, so a
/// pattern reaches exactly the paths it spells.
final class PathPattern {
  const PathPattern._(
    this.path,
    this._segments,
    this.queryOptions, [
    this._asWritten = false,
  ]);

  /// [path] as a pattern whose query carries each of [queryOptions] as its
  /// [QueryOptionRule] says, and nothing else; with none, it carries no
  /// query. Null when [path] isn't one: it must start with `/`, name at
  /// least two segments besides `{folders}`, and start with a literal.
  static PathPattern? parse(
    String path, {
    Map<QueryOptionName, QueryOptionRule> queryOptions = const {},
  }) {
    if (!path.startsWith('/')) return null;
    final segments = <_Segment>[];
    for (final raw in path.substring(1).split('/')) {
      final segment = _Segment.parse(raw);
      if (segment == null) return null;
      segments.add(segment);
    }
    final foldersAt = segments.indexOf(const _Folders());
    if (foldersAt >= 0) {
      final before = segments.take(foldersAt);
      final after = segments.skip(foldersAt + 1);
      if (!before.every((s) => s is _Literal) ||
          after.contains(const _Folders()) ||
          !after.any((s) => s is _Name)) {
        return null;
      }
    }
    if (segments.where((s) => s is! _Folders).length < 2 ||
        segments.first is! _Literal) {
      return null;
    }
    return PathPattern._(
      path,
      List.unmodifiable(segments),
      Map.unmodifiable(queryOptions),
    );
  }

  /// The pattern as it was written.
  final String path;
  final List<_Segment> _segments;
  final Map<QueryOptionName, QueryOptionRule> queryOptions;

  int get _foldersAt => _segments.indexOf(const _Folders());

  /// The fewest segments a path this matches has.
  int get _fewest => _foldersAt < 0 ? _segments.length : _segments.length - 1;

  /// [each] segment's thing, one for each segment of a path of [length], a
  /// `{folders}` repeated as [folder] to fill it; null when no path this
  /// matches is that long.
  List<T>? _spread<T>(List<T> each, T folder, int length) {
    final at = _foldersAt;
    if (at < 0) return length == each.length ? each : null;
    final folders = length - _fewest;
    if (folders < 0) return null;
    return [
      ...each.take(at),
      for (var i = 0; i < folders; i++) folder,
      ...each.skip(at + 1),
    ];
  }

  /// What each segment of a path of [length] must be, or null.
  List<_Segment>? _segmentsFor(int length) =>
      _spread(_segments, _Segment.folder, length);

  /// Whether a path's literals and a name's suffix must be spelled as
  /// [path] spells them, byte for byte, rather than compared decoded: set
  /// only by [pinnedExactly], so `01F%3A` never stands in for `01F:` in a
  /// write, where a site that reads `:` before decoding would see another
  /// path.
  final bool _asWritten;

  /// Whether this pattern matches [path], its query included. The bare
  /// address, [WebPath.root], has no segments, so no pattern matches it.
  bool matches(WebPath path) {
    final queryAt = path.value.indexOf('?');
    final raw = queryAt < 0 ? path.value : path.value.substring(0, queryAt);
    if (!raw.startsWith('/')) return false;
    if (!_allowsQuery(queryAt < 0 ? null : path.value.substring(queryAt + 1))) {
      return false;
    }
    final rawSegments = raw.substring(1).split('/');
    final segments = _segmentsFor(rawSegments.length);
    if (segments == null) return false;
    final written = _asWritten
        ? _spread(
            this.path.substring(1).split('/'),
            _Name.placeholder,
            rawSegments.length,
          )!
        : null;
    for (var i = 0; i < segments.length; i++) {
      if (written != null) {
        if (!_spelledAsWritten(segments[i], written[i], rawSegments[i])) {
          return false;
        }
        continue;
      }
      final decoded = _decoded(rawSegments[i]);
      if (decoded == null || !segments[i].matches(decoded)) return false;
    }
    return true;
  }

  /// Whether [raw], one segment as a path spells it, is [segment] as
  /// [written] spells it: a literal byte for byte, and a name as its
  /// suffix is written, after a name that decodes to one [PathSegment.parse]
  /// accepts and is spelled as that segment's [PathSegment.encoded], the one
  /// spelling `PathTemplate.fill` writes: so no raw `;`, `+` or `,` a site
  /// might read before decoding. Cutting at the suffix can split an escape
  /// (`%2B` before `Budget`), so the name must be a path segment on its own
  /// before it is decoded, and must not end in `%` once decoded, as
  /// [_Name.matches] refuses.
  static bool _spelledAsWritten(_Segment segment, String written, String raw) =>
      switch (segment) {
        _Literal() => raw == written,
        _Name() => switch (written.substring(_Name.placeholder.length)) {
          final suffix when raw.endsWith(suffix) => switch (raw.substring(
            0,
            raw.length - suffix.length,
          )) {
            final name when WebPath.parse('/$name') != null => switch (_decoded(
              name,
            )) {
              final decoded? =>
                !decoded.endsWith('%') &&
                    PathSegment.parse(decoded)?.encoded == name,
              null => false,
            },
            _ => false,
          },
          _ => false,
        },
        _Folders() => false, // spread into names before this is asked
      };

  /// Whether [query], or no query when it is null, carries each option at
  /// most once, only options [queryOptions] names, each with words its rule
  /// allows, and every option a rule says it must carry.
  bool _allowsQuery(String? query) {
    final seen = <QueryOptionName>{};
    for (final pair in query?.split('&') ?? const <String>[]) {
      final equalsAt = pair.indexOf('=');
      if (equalsAt < 0) return false;
      final writtenName = pair.substring(0, equalsAt);
      final name = _decodedQuery(writtenName);
      final written = pair.substring(equalsAt + 1);
      final value = _decodedQuery(written);
      final option = name == null ? null : QueryOptionName.parse(name);
      final rule = queryOptions[option];
      if (rule == null ||
          value == null ||
          !seen.add(option!) ||
          !rule._allowsName(option, writtenName) ||
          !rule._allowsValue(value, written)) {
        return false;
      }
    }
    return queryOptions.entries.every(
      (entry) =>
          entry.value.presence != QueryOptionPresence.mustCarry ||
          seen.contains(entry.key),
    );
  }

  /// Whether some path, its query included, matches both this and [other],
  /// taking literals that differ only in case as one, since some sites do.
  bool sharesAPathWith(PathPattern other) =>
      _sharesAQueryWith(other) &&
      other._sharesAQueryWith(this) &&
      _lengthsToTryWith(other).any((length) {
        final mine = _segmentsFor(length);
        final theirs = other._segmentsFor(length);
        return mine != null &&
            theirs != null &&
            Iterable<int>.generate(length)
                .every((i) => mine[i].sharesAValueWith(theirs[i]));
      });

  /// Every length at which this and [other] could first share a path. With a
  /// `{folders}` in each, a path long enough to hold the longer start and the
  /// longer end side by side is the last to try: a longer one only adds
  /// folders both take. Shorter ones matter, since with few folders one
  /// pattern's start meets the other's end.
  Iterable<int> _lengthsToTryWith(PathPattern other) {
    final from = math.max(_fewest, other._fewest);
    final (mine, theirs) = (_foldersAt, other._foldersAt);
    final int to = mine < 0 || theirs < 0
        ? from
        : math.max(mine, theirs) +
              math.max(_fewest - mine, other._fewest - theirs);
    return Iterable.generate(to - from + 1, (i) => from + i);
  }

  /// Whether every option this pattern must carry is one [other] names,
  /// with a word both allow. The options neither must carry can be left
  /// out, so a query both allow exists exactly when this holds both ways.
  bool _sharesAQueryWith(PathPattern other) => queryOptions.entries.every(
    (entry) =>
        entry.value.presence != QueryOptionPresence.mustCarry ||
        (other.queryOptions[entry.key]?.wordsFrom.any(
              entry.value.wordsFrom.contains,
            ) ??
            false),
  );

  /// Whether some path this pattern matches lies under [prefix], taking
  /// literals that differ only in case as one, since some sites do: it goes
  /// past the prefix's segments, and each is one this pattern allows there.
  ///
  /// With [orItself], a path that is the prefix without its last slash counts
  /// too, since some sites take the two as one address.
  bool reachesUnder(PathPrefix prefix, {bool orItself = false}) {
    final under = decodedSegments(prefix);
    final from = math.max(_fewest, under.length + (orItself ? 0 : 1));
    // Past this length, everything after a `{folders}` lies past [under].
    final to = _foldersAt < 0 ? from : from + _fewest - _foldersAt;
    return Iterable.generate(to - from + 1, (i) => from + i).any((length) {
      final segments = _segmentsFor(length);
      return segments != null &&
          Iterable<int>.generate(under.length)
              .every((i) => segments[i].sharesAValueWith(_Literal(under[i])));
    });
  }

  @override
  bool operator ==(Object other) =>
      other is PathPattern &&
      other._asWritten == _asWritten &&
      (!_asWritten || other.path == path) &&
      _sameSegments(other._segments, _segments) &&
      other.queryOptions.length == queryOptions.length &&
      queryOptions.entries.every(
        (entry) => other.queryOptions[entry.key] == entry.value,
      );

  @override
  int get hashCode => Object.hash(
    _asWritten,
    _asWritten ? path : null,
    Object.hashAll(_segments),
    Object.hashAllUnordered([
      for (final entry in queryOptions.entries)
        Object.hash(entry.key, entry.value),
    ]),
  );

  @override
  String toString() => path;
}

/// [pattern], also carrying [option] with exactly [word] as its whole
/// value: not a list that holds it, nor another case of it, and with its
/// literals and a name's suffix spelled as [PathPattern.path] spells them,
/// never escaped otherwise. Null when the pattern [spellsAnEscape], when the
/// pattern names [option] in any case, since a site may read option names
/// without regard to case. Not exported: a
/// rules file can't hold a pin's exactness, so only the grant that pins a
/// pattern ever holds one.
PathPattern? pinnedExactly(
  PathPattern pattern,
  QueryOptionName option,
  QueryOptionWord word,
) {
  final folded = option.value.toLowerCase();
  if (pattern.queryOptions.keys.any((n) => n.value.toLowerCase() == folded) ||
      spellsAnEscape(pattern)) {
    return null;
  }
  return PathPattern._(
    pattern.path,
    pattern._segments,
    Map.unmodifiable({
      ...pattern.queryOptions,
      option: QueryOptionRule._(QueryOptionPresence.mustCarry, {word}, true),
    }),
    true,
  );
}

/// Whether [pattern] writes a literal or a suffix with a `%` escape. A
/// pinned pattern matches as written, so an escaped `:` there would allow
/// only the escaped form; a create row spells its literals plainly.
bool spellsAnEscape(PathPattern pattern) => pattern.path.contains('%');

/// Whether [pattern] holds a `{name}` or a `{folders}`, text whoever makes the
/// request chooses. One with neither spells a single path.
bool holdsABlank(PathPattern pattern) =>
    pattern._segments.any((segment) => segment is! _Literal);

bool _sameSegments(List<_Segment> a, List<_Segment> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A query option a [PathPattern] lets a read carry, such as `$select`.
final class QueryOptionName {
  const QueryOptionName._(this.value);

  /// [raw] as an option name, or null unless it is letters after one `$`,
  /// or dot-separated runs of letters, optionally after one `@`, as
  /// `@microsoft.graph.conflictBehavior` is.
  static QueryOptionName? parse(String raw) =>
      _optionName.hasMatch(raw) ? QueryOptionName._(raw) : null;

  final String value;

  @override
  bool operator ==(Object other) =>
      other is QueryOptionName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// One word a query option's value may list, such as a field name: letters
/// only.
final class QueryOptionWord {
  const QueryOptionWord._(this.value);

  static final _letters = RegExp(r'^[A-Za-z]+$');

  /// [raw] as a word, or null unless it is letters only.
  static QueryOptionWord? parse(String raw) =>
      _letters.hasMatch(raw) ? QueryOptionWord._(raw) : null;

  final String value;

  @override
  bool operator ==(Object other) =>
      other is QueryOptionWord && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// Whether a read must carry a query option, or only may.
enum QueryOptionPresence { mayCarry, mustCarry }

/// What a [PathPattern] lets a read carry as one query option: a
/// comma-separated list of words, each one of [wordsFrom], so an option
/// can only narrow what a read returns to what the rules chose to show.
///
/// The words are an allow-list, never a pattern: a site can return what
/// a word names in a spelling nobody tried, such as Graph handing out a
/// signed-in-by-nobody `downloadUrl` for `$select=*` or
/// `$select=name,content.downloadUrl`.
final class QueryOptionRule {
  const QueryOptionRule._(this.presence, this.wordsFrom, [this._exact = false]);

  /// The rule, or null when [wordsFrom] is empty.
  static QueryOptionRule? of(
    QueryOptionPresence presence,
    Iterable<QueryOptionWord> wordsFrom,
  ) {
    final words = Set<QueryOptionWord>.unmodifiable(wordsFrom);
    return words.isEmpty ? null : QueryOptionRule._(presence, words);
  }

  final QueryOptionPresence presence;
  final Set<QueryOptionWord> wordsFrom;

  /// Whether the value must be exactly the one word in [wordsFrom], never a
  /// list: set only by [pinnedExactly].
  final bool _exact;

  /// Whether [option] may be spelled [written]. A pinned one is spelled only as
  /// [option] is, but for the `@` a web path always escapes.
  bool _allowsName(QueryOptionName option, String written) =>
      !_exact || written == option.value.replaceFirst('@', '%40');

  /// Whether [value], decoded from [written], is allowed. A pinned word is
  /// letters only, so it is compared as [written]: no other spelling of it
  /// is one a site is sure to read the same way.
  bool _allowsValue(String value, String written) => _exact
      ? written == wordsFrom.single.value
      : value
            .split(',')
            .every((word) => wordsFrom.contains(QueryOptionWord.parse(word)));

  @override
  bool operator ==(Object other) =>
      other is QueryOptionRule &&
      other.presence == presence &&
      other._exact == _exact &&
      other.wordsFrom.length == wordsFrom.length &&
      other.wordsFrom.containsAll(wordsFrom);

  @override
  int get hashCode =>
      Object.hash(presence, _exact, Object.hashAllUnordered(wordsFrom));
}

/// An option name: `$` then letters, or dot-separated letters after an
/// optional `@`.
final _optionName = RegExp(r'^(?:\$[A-Za-z]+|@?[A-Za-z]+(?:\.[A-Za-z]+)*)$');

/// One segment of a [PathPattern].
sealed class _Segment {
  const _Segment();

  /// What one segment a `{folders}` stands for must be.
  static const _Segment folder = _Name('');

  static _Segment? parse(String raw) {
    if (raw == _Folders.placeholder) return const _Folders();
    if (raw.startsWith(_Name.placeholder)) {
      final suffix = raw.substring(_Name.placeholder.length);
      if (suffix.isEmpty) return const _Name('');
      final decoded = _literal(suffix);
      return decoded == null ? null : _Name(decoded);
    }
    final decoded = _literal(raw);
    return decoded == null ? null : _Literal(decoded);
  }

  bool matches(String decoded);

  /// Whether one decoded segment matches both this and [other], taking what
  /// differs only in case as one. Two names share one only when one suffix
  /// ends with the other; then `n` before the longer suffix is one exactly
  /// when any name before it is, since what the shorter suffix's name must
  /// also hold is the same text.
  bool sharesAValueWith(_Segment other) => switch ((_folded, other._folded)) {
    (_Literal(:final decoded), final theirs) => theirs.matches(decoded),
    (final mine, _Literal(:final decoded)) => mine.matches(decoded),
    (final _Name mine, final _Name theirs) =>
      (mine.suffix.endsWith(theirs.suffix) ||
              theirs.suffix.endsWith(mine.suffix)) &&
          [mine.suffix, theirs.suffix].every(
            (suffix) =>
                suffix.length <
                    math.max(mine.suffix.length, theirs.suffix.length) ||
                (mine.matches('n$suffix') && theirs.matches('n$suffix')),
          ),
    // Spread into names before this is asked.
    (_Folders(), _) || (_, _Folders()) => false,
  };

  /// This in lower case, a literal's leading byte-order marks dropped.
  _Segment get _folded => switch (this) {
    _Literal(:final decoded) => _Literal(
      _withoutLeadingMarks(decoded).toLowerCase(),
    ),
    _Name(:final suffix) => _Name(suffix.toLowerCase()),
    _Folders() => this,
  };
}

/// Any number of segments, none included, each a [_Segment.folder].
final class _Folders extends _Segment {
  const _Folders();

  static const placeholder = '{folders}';

  @override
  bool matches(String decoded) => false; // it is never one segment
}

/// A segment spelled exactly, held decoded.
final class _Literal extends _Segment {
  const _Literal(this.decoded);

  final String decoded;

  @override
  bool matches(String decoded) => decoded == this.decoded;

  @override
  bool operator ==(Object other) =>
      other is _Literal && other.decoded == decoded;

  @override
  int get hashCode => decoded.hashCode;
}

/// A segment naming one thing, then [suffix], held decoded.
final class _Name extends _Segment {
  const _Name(this.suffix);

  static const placeholder = '{name}';

  final String suffix;

  /// A name ending in `%` is refused: before a suffix starting with two hex
  /// digits it would spell an escape (`x%` and `3A.txt`) that a site
  /// decoding twice reads as a character the row never signed for.
  @override
  bool matches(String decoded) {
    if (!decoded.endsWith(suffix)) return false;
    final name = decoded.substring(0, decoded.length - suffix.length);
    return !name.endsWith('%') && PathSegment.parse(name) != null;
  }

  @override
  bool operator ==(Object other) => other is _Name && other.suffix == suffix;

  @override
  int get hashCode => Object.hash(_Name, suffix);
}

/// [raw], one literal segment of a pattern, decoded, or null unless a
/// path could carry it as one segment exactly: not empty or only byte-order
/// marks, and as [WebPath] would send it, which refuses `.` and `..`. Once decoded it holds no `{`,
/// `}`, `?` or `*`, so no pattern reads as a wildcard it isn't, however
/// spelled, and no `\` or `#`, which some sites
/// read as `/` or the path's end.
String? _literal(String raw) {
  if (raw.isEmpty || WebPath.parse('/$raw') == null) return null;
  final decoded = _decoded(raw);
  return decoded == null ||
          RegExp(r'^\.{0,2}$').hasMatch(_withoutLeadingMarks(decoded)) ||
          decoded.contains(RegExp(r'[/\\{}?#*]'))
      ? null
      : decoded;
}

/// [raw], one segment of a [WebPath], decoded, or null when it isn't
/// UTF-8. Every escape in a [WebPath] is well formed.
String? _decoded(String raw) {
  try {
    return _keepingLeadingMark(raw, Uri.decodeComponent);
  } on FormatException {
    return null;
  }
}

/// [prefix]'s segments, each decoded, to compare one row with another, as the
/// loosest site might read them: an escaped `/` or `\` splits one, an escaped
/// `?` or `#` ends the path, and empty ones, `.` and any leading byte-order mark
/// are left out. Every segment of a [PathPrefix] decodes.
List<String> decodedSegments(PathPrefix prefix) => [
  for (final raw in prefix.value.split(RegExp('%3F|%23')).first.split('/'))
    for (final piece in _keepingLeadingMark(
      raw,
      Uri.decodeComponent,
    ).split(RegExp(r'[/\\]')))
      if (_withoutLeadingMarks(piece) case final segment
          // wire-ok: `.` is a path's own word for the same place.
          when segment.isNotEmpty && segment != '.')
        segment,
];

/// Whether some path lies under both [a] and [b], one's segments starting
/// the other's, taking what differs only in case as one, since some sites do.
bool prefixesMeet(PathPrefix a, PathPrefix b) {
  final (first, second) = (decodedSegments(a), decodedSegments(b));
  final both = first.length < second.length ? first.length : second.length;
  for (var i = 0; i < both; i++) {
    if (first[i].toLowerCase() != second[i].toLowerCase()) return false;
  }
  return true;
}

/// [raw], one name or value of a [WebPath]'s query, decoded, or null when
/// it isn't UTF-8.
String? _decodedQuery(String raw) {
  try {
    return _keepingLeadingMark(raw, Uri.decodeQueryComponent);
  } on FormatException {
    return null;
  }
}

/// [raw] decoded by [decode], a leading U+FEFF included. Dart's UTF-8 decoder
/// drops one that starts the text, and a site that keeps it reads another
/// name than the one compared here. With a letter before it, it starts
/// nothing.
String _keepingLeadingMark(String raw, String Function(String) decode) =>
    decode('x$raw').substring(1);

/// [decoded] without any U+FEFF that starts it, so stripping twice changes
/// nothing.
String _withoutLeadingMarks(String decoded) =>
    decoded.replaceFirst(RegExp('^\u{FEFF}+'), '');
