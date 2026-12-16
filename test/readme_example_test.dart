import 'dart:io';

import 'package:test/test.dart';

import '../example/rules_table.dart';

void main() {
  test("the README's example is example/rules_table.dart's, word for word", () {
    final example = File('example/rules_table.dart').readAsLinesSync();
    final start = example.indexWhere(
      (line) => line.trim() == '// README:start',
    );
    final end = example.indexWhere((line) => line.trim() == '// README:end');
    final fromExample = [
      for (final line in example.sublist(start + 1, end))
        line.startsWith('  ') ? line.substring(2) : line,
    ].join('\n');

    final readme = File('README.md').readAsStringSync();
    final open = readme.indexOf('```dart\n') + '```dart\n'.length;
    final fromReadme = readme.substring(open, readme.indexOf('\n```', open));

    expect(fromReadme, fromExample);
  });

  test("the README's example builds a table", () {
    expect(readmeExample().rules.rules, hasLength(2));
  });
}
