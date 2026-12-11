import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/format/note_editing.dart';

/// The buttons above a note's field, on text written with `[` and `]` around
/// the selection and `|` for a cursor.
void main() {
  TextEditingValue value(String marked) {
    final cursor = marked.indexOf('|');
    if (cursor >= 0) {
      return TextEditingValue(
        text: marked.replaceFirst('|', ''),
        selection: TextSelection.collapsed(offset: cursor),
      );
    }
    final start = marked.indexOf('[');
    final end = marked.indexOf(']') - 1;
    return TextEditingValue(
      text: marked.replaceFirst('[', '').replaceFirst(']', ''),
      selection: TextSelection(baseOffset: start, extentOffset: end),
    );
  }

  String show(TextEditingValue value) {
    final s = value.selection;
    final text = value.text;
    if (s.isCollapsed) {
      return '${text.substring(0, s.start)}|${text.substring(s.start)}';
    }
    return '${text.substring(0, s.start)}[${text.substring(s.start, s.end)}]'
        '${text.substring(s.end)}';
  }

  String inline(String marked, NoteInlineMark mark) =>
      show(toggleInlineMark(value(marked), mark));
  String line(String marked, NoteLineMark mark) =>
      show(toggleLineMark(value(marked), mark));

  group('bold, italic, struck out', () {
    test('wraps the selection, and unwraps it again', () {
      expect(inline('a [word] b', NoteInlineMark.bold), 'a **[word]** b');
      expect(inline('a **[word]** b', NoteInlineMark.bold), 'a [word] b');
      expect(inline('a [**word**] b', NoteInlineMark.bold), 'a [word] b');
      expect(inline('a [word] b', NoteInlineMark.struck), 'a ~~[word]~~ b');
      expect(inline('a ~~[word]~~ b', NoteInlineMark.struck), 'a [word] b');
    });

    test('leaves spaces at the ends of the selection outside', () {
      expect(inline('a[ word ]b', NoteInlineMark.italic), 'a *[word]* b');
    });

    test('without a selection, puts the cursor between the signs', () {
      expect(inline('a |', NoteInlineMark.bold), 'a **|**');
      expect(inline('a **|**', NoteInlineMark.bold), 'a |');
    });

    test('bold and italic share the asterisk without mistaking each other', () {
      expect(inline('**[word]**', NoteInlineMark.italic), '***[word]***');
      expect(inline('***[word]***', NoteInlineMark.italic), '**[word]**');
      expect(inline('***[word]***', NoteInlineMark.bold), '*[word]*');
      expect(inline('*[word]*', NoteInlineMark.bold), '***[word]***');
    });

    test('works in a field that has no selection yet', () {
      final result = toggleInlineMark(
        const TextEditingValue(text: 'a'),
        NoteInlineMark.bold,
      );
      expect(show(result), 'a**|**');
    });
  });

  group('lines', () {
    test('marks every selected line, skipping blank ones', () {
      expect(line('[a\n\nb]', NoteLineMark.bullet), '[- a\n\n- b]');
      expect(line('[a\nb\nc]', NoteLineMark.numbered), '[1. a\n2. b\n3. c]');
    });

    test('takes the mark away when every line has it', () {
      expect(line('[- a\n- b]', NoteLineMark.bullet), '[a\nb]');
      expect(line('[1. a\n2. b]', NoteLineMark.numbered), '[a\nb]');
    });

    test('puts its mark in place of another one, keeping the indentation', () {
      expect(line('[- a\n  - b]', NoteLineMark.numbered), '[1. a\n  2. b]');
      expect(line('[# a\n- b]', NoteLineMark.bullet), '[- a\n- b]');
    });

    test('with a cursor, marks its line and keeps the cursor on the text', () {
      expect(line('x\nhead|ing\ny', NoteLineMark.heading), 'x\n# head|ing\ny');
      expect(line('x\n# head|ing', NoteLineMark.heading), 'x\nhead|ing');
    });

    test('marks an empty line, so an entry can begin with its mark', () {
      expect(line('a\n|', NoteLineMark.bullet), 'a\n- |');
      expect(line('|', NoteLineMark.heading), '# |');
      expect(line('|', NoteLineMark.numbered), '1. |');
    });

    test('a numbered list goes on from the line above', () {
      expect(line('1. a\n2. b\n|', NoteLineMark.numbered), '1. a\n2. b\n3. |');
      expect(line('7) a\n[b\nc]', NoteLineMark.numbered), '7) a\n[8) b\n9) c]');
      // Not from a number at another depth.
      expect(line('1. a\n  |', NoteLineMark.numbered), '1. a\n  1. |');
    });

    test('a selection ending at the start of a line leaves that line', () {
      expect(line('[a\n]b', NoteLineMark.bullet), '[- a]\nb');
    });
  });

  group('links', () {
    /// The text after [insertLink], and what it selects.
    (String, String) link(String text, int start, int end) {
      final result = insertLink(
        TextEditingValue(
          text: text,
          selection: TextSelection(baseOffset: start, extentOffset: end),
        ),
      );
      return (result.text, result.selection.textInside(result.text));
    }

    test('selected text becomes the text, with the address to type over', () {
      expect(link('see hotel now', 4, 9), (
        'see [hotel](https://) now',
        'https://',
      ));
    });

    test('a selected address becomes the target, the text still to type', () {
      final result = insertLink(
        const TextEditingValue(
          text: 'www.x.de',
          selection: TextSelection(baseOffset: 0, extentOffset: 8),
        ),
      );
      expect(result.text, '[](https://www.x.de)');
      expect(result.selection, const TextSelection.collapsed(offset: 1));
    });

    test('without a selection, the cursor goes where the text goes', () {
      final result = insertLink(
        const TextEditingValue(
          text: 'a ',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      expect(result.text, 'a [](https://)');
      expect(result.selection, const TextSelection.collapsed(offset: 3));
    });
  });

  group('Enter in a list', () {
    final formatter = NoteListContinuation();

    /// Presses Enter at the cursor of [marked].
    String enter(String marked) {
      final before = value(marked);
      final cursor = before.selection.start;
      final typed = TextEditingValue(
        text: before.text.replaceRange(cursor, cursor, '\n'),
        selection: TextSelection.collapsed(offset: cursor + 1),
      );
      return show(formatter.formatEditUpdate(before, typed));
    }

    test('goes on with the same mark, or the next number', () {
      expect(enter('- a|'), '- a\n- |');
      expect(enter('* a|'), '* a\n* |');
      expect(enter('9. a|\nb'), '9. a\n10. |\nb');
      expect(enter('  1) a|'), '  1) a\n  2) |');
    });

    test('takes the rest of the line along', () {
      expect(enter('- a|b'), '- a\n- |b');
    });

    test('ends the list on an entry that has only its mark', () {
      expect(enter('- a\n- |'), '- a\n|');
      expect(enter('1. a\n2. |\nb'), '1. a\n|\nb');
    });

    test('is a plain line break elsewhere', () {
      expect(enter('a|'), 'a\n|');
      expect(enter('# a|'), '# a\n|');
      expect(enter('|- a'), '\n|- a');
      expect(enter('-| a'), '-\n| a');
    });

    test('leaves pasted text as it is', () {
      final before = value('- a|');
      final pasted = TextEditingValue(
        text: '- a\nb',
        selection: const TextSelection.collapsed(offset: 5),
      );
      expect(formatter.formatEditUpdate(before, pasted), pasted);
    });
  });
}
