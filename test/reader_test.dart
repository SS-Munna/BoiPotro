import 'dart:io';

import 'package:boipotro/commerce.dart';
import 'package:flutter_test/flutter_test.dart';

const _long =
    'The rain had not stopped for three days, and the river beside the '
    'ghat rose a little higher with every boat that came in from the south.';

void main() {
  test(
    'short dialogue lines stay in the text instead of becoming headings',
    () {
      for (final line in [
        '“Stop.”',
        '“Wait”',
        '"Who is there?"',
        '‘Not yet,’',
        '(silence)',
        'She laughed.',
        '“থামো।”',
      ]) {
        final chapters = readerChapters('$_long\n\n$line\n\n$_long', 'Story');
        expect(chapters, hasLength(1), reason: line);
        expect(chapters.single.paragraphs, [_long, line, _long], reason: line);
      }
    },
  );

  test('short unpunctuated lines before longer text still start chapters', () {
    final chapters = readerChapters(
      'The red envelope\n\n$_long\n\n# The address\n\n$_long',
      'Story',
    );
    expect(chapters.map((chapter) => chapter.title), [
      'The red envelope',
      'The address',
    ]);
  });

  test('public-domain e-books split into their real chapters', () {
    List<String> titles(String file, String title) =>
        readerChapters(File('assets/ebooks/$file').readAsStringSync(), title)
            .map((chapter) => chapter.title.replaceAll(' (continued)', ''))
            .toSet()
            .toList();

    expect(titles('alice-in-wonderland.txt', 'Alice'), hasLength(12));
    expect(
      titles('gitanjali-song-offerings.txt', 'Gitanjali'),
      containsAll(['Introduction by W. B. Yeats', 'Song 1', 'Song 103']),
    );
    expect(titles('dakghar.txt', 'ডাকঘর'), [
      'প্রথম দৃশ্য',
      'দ্বিতীয় দৃশ্য',
      'তৃতীয় দৃশ্য',
    ]);
    expect(
      titles('the-jungle-book.txt', 'The Jungle Book'),
      contains("Mowgli's Brothers"),
    );
    expect(
      titles('the-crescent-moon.txt', 'The Crescent Moon'),
      contains('Paper Boats'),
    );
  });

  test('sample stories keep their original chapter titles', () {
    final monsoon = readerChapters(
      File('boipotro-brief/catalogue/monsoon.txt').readAsStringSync(),
      'The Monsoon Letters',
    );
    expect(
      monsoon.map((chapter) => chapter.title).toSet(),
      containsAll(['The red envelope', 'The address', 'A second cup']),
    );
  });
}
