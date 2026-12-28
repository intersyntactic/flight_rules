import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_flight_rules/src/path_pattern.dart' show pinnedExactly;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  final option = QueryOptionName.parse('@microsoft.graph.conflictBehavior')!;
  final pattern = pinnedExactly(
    PathPattern.parse('/drives/b!D/items/01F:/{name}:/content')!,
    option,
    QueryOptionWord.parse('fail')!,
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

  group('spelled as written', () {
    final pinned = pinnedExactly(
      PathPattern.parse('/v1.0/drives/D/items/P:/{name}:/content')!,
      option,
      QueryOptionWord.parse('fail')!,
    )!;
    bool pinnedMatches(String raw) => pinned.matches(WebPath.parse(raw)!);

    test('matches literals and the suffix as the pattern writes them', () {
      expect(
        pinnedMatches('/v1.0/drives/D/items/P:/a.docx:/content?$fail'),
        isTrue,
      );
    });

    test('refuses an escaped colon in a literal or the suffix', () {
      for (final raw in [
        '/v1.0/drives/D/items/P%3A/a.docx%3A/content',
        '/v1.0/drives/D/items/P:/a.docx%3A/content',
        '/v1.0/drives/D/items/P%3A/a.docx:/content',
      ]) {
        expect(WebPath.parse('$raw?$fail'), isNotNull, reason: raw);
        expect(pinnedMatches('$raw?$fail'), isFalse, reason: raw);
      }
    });

    test('still decodes and checks the name itself', () {
      expect(
        pinnedMatches(
          '/v1.0/drives/D/items/P:/Q3%20report%20%26%20plan.docx:/content?$fail',
        ),
        isTrue,
      );
      expect(
        pinnedMatches('/v1.0/drives/D/items/P:/a%3Ab.docx:/content?$fail'),
        isFalse,
        reason: 'a name holding a colon is refused, escaped or not',
      );
      expect(
        pinnedMatches('/v1.0/drives/D/items/P:/:/content?$fail'),
        isFalse,
        reason: 'no name before the suffix',
      );
    });

    test('refuses, never throws, when the suffix cuts an escape in two', () {
      final budget = pinnedExactly(
        PathPattern.parse(
          '/v1.0/drives/D/items/P:/{name}Budget.xlsx:/content',
        )!,
        option,
        QueryOptionWord.parse('fail')!,
      )!;
      final cut = WebPath.parse(
        '/v1.0/drives/D/items/P:/x%2Budget.xlsx:/content?$fail',
      )!;
      expect(budget.matches(cut), isFalse);
      expect(
        budget.matches(
          WebPath.parse(
            '/v1.0/drives/D/items/P:/Q3Budget.xlsx:/content?$fail',
          )!,
        ),
        isTrue,
      );
    });

    test('refuses a name ending in % before a suffix of hex digits', () {
      final colon = pinnedExactly(
        PathPattern.parse('/v1.0/drives/D/items/P:/{name}3A.txt:/content')!,
        option,
        QueryOptionWord.parse('fail')!,
      )!;
      bool pinnedTxt(String name) => colon.matches(
        WebPath.parse('/v1.0/drives/D/items/P:/${name}3A.txt:/content?$fail')!,
      );
      // `x%` then `3A` reads as `x:` to a site that decodes twice.
      expect(pinnedTxt('x%25'), isFalse);
      expect(pinnedTxt('x'), isTrue);
      final plain = PathPattern.parse('/d/{name}3A.txt')!;
      expect(plain.matches(WebPath.parse('/d/x%253A.txt')!), isFalse);
      expect(plain.matches(WebPath.parse('/d/x3A.txt')!), isTrue);
    });

    test('refuses, never throws, on the bare address', () {
      expect(PathPattern.parse('/d/{name}')!.matches(WebPath.root), isFalse);
      expect(pattern.matches(WebPath.root), isFalse);
    });

    test('takes a name only in the one spelling PathTemplate.fill writes', () {
      for (final raw in [
        'a;x.docx',
        'a,x=y.docx',
        'a+b.docx',
        r'a$b.docx',
        'Q3 report.docx'.replaceAll(' ', '%20').replaceFirst('Q', '%51'),
      ]) {
        final path = WebPath.parse(
          '/v1.0/drives/D/items/P:/$raw:/content?$fail',
        );
        expect(path == null || !pinned.matches(path), isTrue, reason: raw);
      }
      for (final name in [
        'Q3 report & plan.docx',
        'Résumé 2026.docx',
        '50%.docx',
      ]) {
        final encoded = PathSegment.parse(name)!.encoded;
        expect(
          pinnedMatches('/v1.0/drives/D/items/P:/$encoded:/content?$fail'),
          isTrue,
          reason: name,
        );
      }
    });

    test('refuses a raw colon inside the name', () {
      expect(
        pinnedMatches('/v1.0/drives/D/items/P:/a:b.docx:/content?$fail'),
        isFalse,
      );
    });

    test('refuses to pin a pattern spelled with an escape', () {
      for (final path in [
        '/v1.0/drives/D/items/P%3A/{name}:/content',
        '/v1.0/drives/D/items/P:/{name}%3A/content',
      ]) {
        expect(
          pinnedExactly(
            PathPattern.parse(path)!,
            option,
            QueryOptionWord.parse('fail')!,
          ),
          isNull,
          reason: path,
        );
      }
    });

    test('pins an extension in the suffix', () {
      final docxOnly = pinnedExactly(
        PathPattern.parse('/v1.0/drives/D/items/P:/{name}.docx:/content')!,
        option,
        QueryOptionWord.parse('fail')!,
      )!;
      bool docx(String name) => switch (WebPath.parse(
        '/v1.0/drives/D/items/P:/$name:/content?$fail',
      )) {
        final path? => docxOnly.matches(path),
        null => false,
      };
      expect(docx('Q3%20report.docx'), isTrue);
      expect(docx('Q3.html'), isFalse);
      expect(docx('Q3.docx.html'), isFalse);
      expect(docx('Q3.DOCX'), isFalse);
      expect(docx('Q3%2Edocx'), isFalse, reason: 'no WebPath, or no match');
      expect(docx('.docx'), isFalse, reason: 'no name before the extension');
    });

    test('a pattern that is not pinned still compares decoded', () {
      final fetch = PathPattern.parse(
        '/v1.0/drives/D/items/P:/{name}:/content',
      )!;
      expect(
        fetch.matches(
          WebPath.parse('/v1.0/drives/D/items/P%3A/a.docx%3A/content')!,
        ),
        isTrue,
      );
    });
  });

  test('refuses to pin an option the pattern already names', () {
    final named = PathPattern.parse(
      '/drives/b!D/items/01F:/{name}:/content',
      queryOptions: {
        option: QueryOptionRule.of(QueryOptionPresence.mayCarry, [
          QueryOptionWord.parse('replace')!,
        ])!,
      },
    )!;
    expect(
      pinnedExactly(named, option, QueryOptionWord.parse('fail')!),
      isNull,
    );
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
            [QueryOptionWord.parse('replace')!],
          )!,
        },
      )!;
      expect(
        pinnedExactly(named, option, QueryOptionWord.parse('fail')!),
        isNull,
        reason: spelling,
      );
    }
  });
}
