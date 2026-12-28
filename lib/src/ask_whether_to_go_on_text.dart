/// The fixed words the flight director posts to a trajectory's own conversation
/// when its hop count has run out, asking whether to go on: plain text holding
/// [placeholder] exactly once, filled with the rounds the count started from.
/// Held as the text either side of the placeholder, so a value can't lack it or
/// carry it twice.
final class AskWhetherToGoOnText {
  const AskWhetherToGoOnText._(this._before, this._after);

  final String _before;
  final String _after;

  /// What [fill] replaces with the rounds.
  static const placeholder = '{rounds}';

  /// The longest text a rules file may hold, in UTF-16 code units, as
  /// [String.length] counts them: a character outside the Basic
  /// Multilingual Plane, such as most emoji, counts as two. Counting units
  /// only makes the limit stricter than one in characters, and a thousand
  /// units is at most three thousand UTF-8 bytes, so every post writer can
  /// post a filled text whole.
  static const maxLength = 1000;

  /// [text] as the words to post, or null unless it holds [placeholder]
  /// exactly once and no other brace, holds something besides it, is at
  /// most [maxLength] UTF-16 code units long, and has no character a reader
  /// of the rules file can't see: no control character but newline (C0,
  /// DEL and C1), no line or paragraph separator, and no bidirectional mark,
  /// embedding, override or isolate. The zero-width joiner is allowed,
  /// since emoji need it.
  static AskWhetherToGoOnText? parse(String text) {
    if (text.length > maxLength || _unseen.hasMatch(text)) return null;
    final parts = text.split(placeholder);
    if (parts.length != 2) return null;
    final [before, after] = parts;
    if (_brace.hasMatch(before) || _brace.hasMatch(after)) return null;
    if ('$before$after'.trim().isEmpty) return null;
    return AskWhetherToGoOnText._(before, after);
  }

  /// The characters [parse] refuses, as it lists them.
  static final _unseen = RegExp(
    r'[^\P{Cc}\n]|\p{Zl}|\p{Zp}|[\u{61C}\u{200E}\u{200F}\u{202A}-\u{202E}\u{2066}-\u{2069}]',
    unicode: true,
  );
  static final _brace = RegExp('[{}]');

  /// The words to post, with [rounds] in place of [placeholder].
  String fill(int rounds) => '$_before$rounds$_after';

  /// The text as a rules file writes it.
  String toJson() => '$_before$placeholder$_after';

  @override
  bool operator ==(Object other) =>
      other is AskWhetherToGoOnText &&
      other._before == _before &&
      other._after == _after;

  @override
  int get hashCode => Object.hash(_before, _after);
}
