// A `{folders}` in a path pattern: any number of folders under one place.
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_flight_rules/is_flight_rules.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  PathPattern pattern(String raw) => PathPattern.parse(raw)!;
  const root = '/drives/d/items/ROOT:';
  final graph = Origin.parse('https://graph.example')!;

  /// Whether a row creating at [raw] reaches [path] on Graph.
  bool creates(String raw, String path) {
    final parsed = WebPath.parse('$path?conflict=fail');
    return parsed != null &&
        GrantToCreateFromBuiltFile.of(
          origin: graph,
          patterns: [pattern(raw)],
          account: Account.parse('writer')!,
          sendsBuiltFile: SendsBuiltFile.upTo(
            1000,
            method: ChangingMethod.put,
          )!,
          keeps: KeepsJsonFields(
            JsonFieldsToKeep.of({
              JsonFieldName.parse('id')!: const KeptScalar(),
            })!,
          ),
          refusesOverwriteBy: RefusesOverwriteBy(
            QueryOptionName.parse('conflict')!,
            QueryOptionWord.parse('fail')!,
          ),
        )!.covers(graph, parsed);
  }

  bool fetches(String raw, String path) {
    final parsed = WebPath.parse(path);
    return parsed != null && pattern(raw).matches(parsed);
  }

  const save = '$root/{folders}/{name}.docx:/content';

  test('reaches a file in the place itself and in any folder under it', () {
    for (final under in ['', '/Clients', '/Clients/Ana%20B', '/a/b/c/d/e/f']) {
      expect(creates(save, '$root$under/Q3.docx:/content'), isTrue);
      expect(fetches(save, '$root$under/Q3.docx:/content'), isTrue);
    }
  });

  test('reaches nothing outside the place, nor another kind of address', () {
    for (final path in [
      '/drives/d/items/OTHER:/Q3.docx:/content',
      '/drives/d/Q3.docx:/content',
      '$root/Clients/Q3.txt:/content',
      '$root/Clients/Q3.docx:/children',
      '$root/Clients/Q3.docx:',
      root,
    ]) {
      expect(creates(save, path), isFalse, reason: path);
      expect(fetches(save, path), isFalse, reason: path);
    }
  });

  test('a folder is one plain name, as {name} is', () {
    for (final folder in [
      '',
      '.',
      '..',
      '%2E%2E',
      'a%2Fb',
      'a%5Cb',
      'a%23b',
      'a%3Fb',
      'a:',
      'a%3A',
      '%20',
      'a%25',
      'a%253A',
      'a%00',
    ]) {
      for (final path in [
        '$root/$folder/Q3.docx:/content',
        '$root/ok/$folder/Q3.docx:/content',
        '$root/$folder/ok/Q3.docx:/content',
      ]) {
        expect(creates(save, path), isFalse, reason: path);
        expect(fetches(save, path), isFalse, reason: path);
      }
    }
  });

  test('a created folder is spelled one way only', () {
    expect(creates(save, '$root/a%20b/Q3.docx:/content'), isTrue);
    for (final folder in ['a+b', 'a,b', 'a;b', '%61b']) {
      expect(
        creates(save, '$root/$folder/Q3.docx:/content'),
        isFalse,
        reason: folder,
      );
    }
  });

  test('stands once, after a fixed place and before a {name}', () {
    for (final raw in [
      save,
      '/a/{folders}/{name}',
      '/a/{folders}/x/{name}',
      '/a/{folders}/{name}/x',
    ]) {
      expect(PathPattern.parse(raw)?.path, raw);
    }
    for (final raw in [
      '/{folders}/{name}',
      '/{folders}/a/{name}',
      '/a/{folders}',
      '/a/{folders}/x',
      '/a/{name}/{folders}',
      '/a/{name}/{folders}/{name}',
      '/a/{folders}/{folders}/{name}',
      '/a/{folders}/{name}/{folders}',
      '/a/{folders}x/{name}',
      '/a/x{folders}/{name}',
      '/a/%7Bfolders%7D/{name}',
    ]) {
      expect(PathPattern.parse(raw), isNull, reason: raw);
    }
  });

  group('against every short path', () {
    // `b:` is a literal no name or folder can be. Two plain ones, so one
    // pattern's literal can be another's folder.
    const literals = ['a', 'b:', 'c'];
    const pathSegments = ['a', 'b:', 'c'];
    List<List<String>> upTo(int length, List<String> of) {
      var last = [<String>[]];
      final all = <List<String>>[];
      for (var i = 0; i < length; i++) {
        last = [
          for (final head in last)
            for (final next in of) [...head, next],
        ];
        all.addAll(last);
      }
      return all;
    }

    final patterns = [
      for (final segments in upTo(4, [...literals, '{name}', '{folders}']))
        ?PathPattern.parse('/${segments.join('/')}'),
    ];
    // Long enough for the longest start and end of two patterns of four.
    final paths = [
      for (final segments in upTo(6, pathSegments))
        WebPath.parse('/${segments.join('/')}')!,
    ];
    final matched = {
      for (final p in patterns)
        p: {
          for (final (i, path) in paths.indexed)
            if (p.matches(path)) i,
        },
    };

    test('two patterns clash exactly when some path matches both', () {
      expect(patterns.where((p) => p.path.contains('{folders}')), isNotEmpty);
      for (final p in patterns) {
        for (final q in patterns) {
          expect(
            p.sharesAPathWith(q),
            matched[p]!.any(matched[q]!.contains),
            reason: '$p and $q',
          );
        }
      }
    });

    test('a pattern reaches under a prefix exactly when some path does', () {
      for (final under in upTo(3, pathSegments)) {
        final prefix = PathPrefix.parse('/${under.join('/')}/')!;
        final covered = {
          for (final (i, path) in paths.indexed)
            if (prefix.covers(path)) i,
        };
        for (final p in patterns) {
          expect(
            p.reachesUnder(prefix),
            matched[p]!.any(covered.contains),
            reason: '$p under ${prefix.value}',
          );
        }
      }
    });
  });

  test("one pattern's start can meet another's end", () {
    expect(
      pattern('/r/x:/{folders}/{name}')
          .sharesAPathWith(pattern('/r/{folders}/x:/{name}')),
      isTrue,
    );
  });

  test('two patterns that differ only in case clash, but match apart', () {
    expect(
      pattern('/r/Clients/{name}.DOCX')
          .sharesAPathWith(pattern('/r/clients/{name}.docx')),
      isTrue,
    );
    expect(
      pattern('/r/Clients/{name}')
          .sharesAPathWith(pattern('/r/{folders}/{name}')),
      isTrue,
    );
    expect(fetches('/r/Clients/{name}', '/r/clients/x'), isFalse);
  });
}
