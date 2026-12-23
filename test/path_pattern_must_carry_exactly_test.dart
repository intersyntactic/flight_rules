import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_flight_rules/src/path_pattern.dart' show pinnedExactly;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  final option = QueryOptionName.parse('@microsoft.graph.conflictBehavior')!;
  final pattern = pinnedExactly(
    PathPattern.parse('/drives/b!D/items/01F:/{name}:/content')!,
    option,
    'fail',
  )!;

  bool matches(String path) => pattern.matches(WebPath.parse(path)!);
  const base = '/drives/b!D/items/01F:/report.docx:/content';
  const fail = '%40microsoft.graph.conflictBehavior=fail';

  test('matches a path carrying the option once, exactly the word', () {
    expect(matches('$base?$fail'), isTrue);
  });

  test('refuses a path without the option', () {
    expect(matches(base), isFalse);
  });

  test('refuses a list that holds the word', () {
    expect(
      matches('$base?%40microsoft.graph.conflictBehavior=fail,fail'),
      isFalse,
    );
    expect(
      matches('$base?%40microsoft.graph.conflictBehavior=fail%2Creplace'),
      isFalse,
    );
  });

  test('refuses the option twice, even when one copy is the word', () {
    expect(
      matches('$base?$fail&%40microsoft.graph.conflictBehavior=replace'),
      isFalse,
    );
    expect(
      matches('$base?%40microsoft.graph.conflictBehavior=replace&$fail'),
      isFalse,
    );
    expect(matches('$base?$fail&$fail'), isFalse);
  });

  test('a second spelling of the name is the same option, or no path', () {
    // WebPath refuses a raw `@` in a query; were it ever let through, the
    // name is compared decoded, so it would still be a second copy.
    final raw = WebPath.parse(
      '$base?$fail&@microsoft.graph.conflictBehavior=replace',
    );
    expect(raw == null || !pattern.matches(raw), isTrue);
    expect(
      WebPath.parse(
        '$base?%40microsoft.graph.conflictBehavio%72=replace&$fail',
      ),
      isNull,
      reason: 'an escaped unreserved character has no WebPath',
    );
  });

  test('refuses another case of the name, which the pattern never names', () {
    expect(
      matches('$base?$fail&%40Microsoft.Graph.ConflictBehavior=replace'),
      isFalse,
    );
  });

  test('refuses another case of the word', () {
    expect(matches('$base?%40microsoft.graph.conflictBehavior=FAIL'), isFalse);
  });

  test('refuses to pin an option the pattern already names', () {
    final named = PathPattern.parse(
      '/drives/b!D/items/01F:/{name}:/content',
      queryOptions: {
        option: QueryOptionRule.of(QueryOptionPresence.mayCarry, ['replace'])!,
      },
    )!;
    expect(pinnedExactly(named, option, 'fail'), isNull);
  });

  test('refuses to pin an option the pattern names in another case', () {
    for (final spelling in [
      '@Microsoft.Graph.ConflictBehavior',
      '@MICROSOFT.GRAPH.CONFLICTBEHAVIOR',
      '@microsoft.graph.conflictbehavior',
    ]) {
      final named = PathPattern.parse(
        '/drives/b!D/items/01F:/{name}:/content',
        queryOptions: {
          QueryOptionName.parse(spelling)!: QueryOptionRule.of(
            QueryOptionPresence.mayCarry,
            ['replace'],
          )!,
        },
      )!;
      expect(pinnedExactly(named, option, 'fail'), isNull, reason: spelling);
    }
  });

  test('refuses a word that is not letters only', () {
    final plain = PathPattern.parse('/drives/b!D/items/01F:/{name}:/content')!;
    expect(pinnedExactly(plain, option, 'fail,replace'), isNull);
    expect(pinnedExactly(plain, option, ''), isNull);
  });
}
