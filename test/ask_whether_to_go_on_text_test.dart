import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:test/test.dart';

void main() {
  const wording =
      "We've gone {rounds} rounds on this without a person. "
      'Should we keep going?';

  test('fills the rounds where the placeholder was', () {
    expect(
      AskWhetherToGoOnText.parse(wording)!.fill(10),
      "We've gone 10 rounds on this without a person. Should we keep going?",
    );
  });

  test('writes back the text it read', () {
    expect(AskWhetherToGoOnText.parse(wording)!.toJson(), wording);
  });

  test('a placeholder at either end still has words beside it', () {
    expect(AskWhetherToGoOnText.parse('{rounds} rounds. Go on?'), isNotNull);
    expect(AskWhetherToGoOnText.parse('Rounds so far: {rounds}'), isNotNull);
  });

  test('keeps a newline', () {
    expect(
      AskWhetherToGoOnText.parse('{rounds} rounds.\nGo on?')!.fill(1),
      '1 rounds.\nGo on?',
    );
  });

  test('keeps an emoji held together by zero-width joiners', () {
    const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}';
    expect(
      AskWhetherToGoOnText.parse('{rounds} rounds $family')!.fill(2),
      '2 rounds $family',
    );
  });

  group('refuses', () {
    for (final (why, text) in [
      ('no placeholder', 'Should we keep going?'),
      ('the placeholder twice', '{rounds} of {rounds}'),
      ('the placeholder alone', '{rounds}'),
      ('only space beside it', '  {rounds}\n'),
      ('another placeholder', '{rounds} rounds for {name}'),
      ('a lone brace', '{rounds} rounds :}'),
      ('a misspelt placeholder', '{round} rounds'),
      ('a tab', '{rounds}\trounds'),
      ('a carriage return', '{rounds} rounds\r\n'),
      ('a C1 control', '{rounds} rounds\u0085'),
      ('a line separator', '{rounds} rounds\u2028Go on?'),
      ('a paragraph separator', '{rounds} rounds\u2029Go on?'),
      ('a right-to-left override', '{rounds} \u202Erounds'),
      ('a left-to-right mark', '{rounds} \u200Erounds'),
      ('a bidirectional isolate', '{rounds} \u2066rounds\u2069'),
      ('an Arabic letter mark', '{rounds} \u061Crounds'),
      ('an empty text', ''),
      (
        'a text over the limit',
        '{rounds}${'a' * AskWhetherToGoOnText.maxLength}',
      ),
    ]) {
      test(why, () => expect(AskWhetherToGoOnText.parse(text), isNull));
    }
  });

  test('a text at the limit is taken', () {
    final atLimit = '{rounds}${'a' * (AskWhetherToGoOnText.maxLength - 8)}';
    expect(atLimit.length, AskWhetherToGoOnText.maxLength);
    expect(AskWhetherToGoOnText.parse(atLimit), isNotNull);
  });
}
