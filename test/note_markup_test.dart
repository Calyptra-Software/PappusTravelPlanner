import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/format/note_markup.dart';

/// Reading a note as Markdown: what is formatted, and just as much what a note
/// typed as plain text must keep.
void main() {
  /// The spans of the only block of [note], with their style as letters.
  List<String> spans(String note) => [
    for (final s in parseNote(note).single.spans)
      [
        s.text,
        if (s.bold) 'b',
        if (s.italic) 'i',
        if (s.struck) 's',
        if (s.link != null) '${s.link}',
      ].join('|'),
  ];

  /// One line per block: its kind, its marker and its text.
  List<String> blocks(String note) => [
    for (final block in parseNote(note))
      [
        if (block.gapBefore) 'gap',
        switch (block) {
          NoteParagraph() => 'p',
          NoteHeading(:final level) => 'h$level',
          NoteListItem(:final depth, :final marker) => 'li$depth $marker',
        },
        block.spans.map((s) => s.text).join(),
      ].join(' '),
  ];

  group('inline', () {
    test('reads bold, italic and struck out, also nested', () {
      expect(spans('a **b** *c* _d_ ~~e~~'), [
        'a ',
        'b|b',
        ' ',
        'c|i',
        ' ',
        'd|i',
        ' ',
        'e|s',
      ]);
      expect(spans('**a *b***'), ['a |b', 'b|b|i']);
    });

    test('leaves signs alone that are no markup', () {
      for (final note in [
        '3* Hotel, 4* Hotel',
        'Open 10~12 and 14~16',
        'foo_bar_baz',
        '[ ] passport [copy]',
        'A & B <i>x</i> &amp; `code`',
        '| a | b |',
        '> quoted',
        '---',
        '+49 40 1234',
        '#hashtag',
      ]) {
        expect(blocks(note), ['p $note'], reason: note);
      }
    });

    test('a backslash keeps a sign from being markup', () {
      expect(blocks(r'\*not italic\*'), ['p *not italic*']);
    });

    test('a very long block is shown as typed', () {
      final note = '**a** ' * 1000;
      expect(blocks(note), ['p ${note.trim()}']);
    });
  });

  // A foreign `.tpt` can hold any note. Without the two guards in the parser
  // each of these takes several seconds.
  test('reads long words in reasonable time', () {
    for (final word in ['a', 'a_', 'a.']) {
      final block = word * (1990 ~/ word.length);
      final watch = Stopwatch()..start();
      parseNote(List.filled(100, block).join('\n\n'));
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)), reason: word);
    }
  });

  group('links', () {
    test('reads one with a text, and one typed as it is', () {
      expect(spans('[Hotel](https://x.de/a)'), ['Hotel|https://x.de/a']);
      expect(spans('see https://x.de/a_b_c.'), [
        'see ',
        'https://x.de/a_b_c|https://x.de/a_b_c',
        '.',
      ]);
      expect(spans('www.x.de'), ['www.x.de|http://www.x.de']);
      expect(spans('me@x.de'), ['me@x.de|mailto:me@x.de']);
      expect(spans('[call](tel:+49401234)'), ['call|tel:+49401234']);
    });

    test('does not encode a percent-encoded address again', () {
      const url = 'https://de.wikipedia.org/wiki/Z%C3%BCrich';
      expect(spans(url), ['$url|$url']);
      expect(spans('[Z]($url)'), ['Z|$url']);
    });

    test('opens nothing on the device, and shows where it would lead', () {
      for (final address in [
        'file:///etc/passwd',
        'intent://x',
        'javascript:x',
        'pappus://trip?id=1',
        'other/page',
      ]) {
        final block = parseNote('[tap]($address)').single;
        expect(block.spans.every((s) => s.link == null), isTrue);
        expect(block.spans.map((s) => s.text).join(), 'tap ($address)');
      }
    });
  });

  group('blocks', () {
    test('keeps every line break and the indentation of plain text', () {
      expect(blocks('one\n    two\nthree\n\nfour'), [
        'p one\n    two\nthree',
        'gap p four',
      ]);
      expect(blocks('a\r\nb'), ['p a\nb']);
    });

    test('reads headings', () {
      expect(blocks('# A\ntext\n### B'), ['h1 A', 'p text', 'h3 B']);
    });

    test('reads nested lists', () {
      expect(blocks('- a\n  - b\n    * c\n  - d\n- e'), [
        'li0 • a',
        'li1 • b',
        'li2 • c',
        'li1 • d',
        'li0 • e',
      ]);
      expect(blocks('1. a\n\t- b\n2) c'), ['li0 1. a', 'li1 • b', 'li0 2) c']);
    });

    test('a line under a list belongs to it only when indented', () {
      expect(blocks('- a\n  more\nafter'), ['li0 • a\nmore', 'p after']);
    });

    test('a numbered entry keeps its number', () {
      expect(blocks('12. July: Rome\n14. July: Naples'), [
        'li0 12. July: Rome',
        'li0 14. July: Naples',
      ]);
    });

    test('pros and cons keep their plus', () {
      expect(blocks('+ close\n+ cheap'), ['p + close\n+ cheap']);
    });

    test('an empty note has no blocks', () {
      expect(parseNote(''), isEmpty);
      expect(parseNote(' \n '), isEmpty);
    });
  });

  group('as plain text', () {
    test('drops the markup and keeps the structure', () {
      expect(
        notePlainText('# Hotel\n\n**Room** ~~3~~ 4\n- key\n  - code\n    1234'),
        'Hotel\n\nRoom 3 4\n• key\n  • code\n    1234',
      );
    });

    test('a link is followed by its address unless it shows it', () {
      expect(
        notePlainText('[my **hotel**](https://x.de/a), https://x.de/b'),
        'my hotel (https://x.de/a), https://x.de/b',
      );
      expect(notePlainText('www.x.de me@x.de'), 'www.x.de me@x.de');
    });

    test('leaves a note without markup as it is', () {
      const note = 'to München Hbf · Pl. 5 → Pl. 20\nBring water\n\n1. Seat 12';
      expect(notePlainText(note), note);
    });
  });
}
