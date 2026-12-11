/// What the buttons above a note's field do to its text. Pure, so each case is
/// a test of its own; the field is `NoteField`.
///
/// Every button undoes itself: pressed again on what it made, it takes its
/// markup away rather than adding more.
library;

import 'package:flutter/services.dart';

/// Inline markup a button sets around the selection.
enum NoteInlineMark {
  bold('**'),
  italic('*'),
  struck('~~');

  const NoteInlineMark(this.sign);

  final String sign;

  /// Whether a run of [count] of this mark's sign holds it. Bold and italic
  /// share the asterisk: three are both.
  bool heldBy(int count) => switch (this) {
    bold => count >= 2,
    italic => count == 1 || count == 3,
    struck => count >= 2,
  };
}

/// Markup a button sets at the start of each selected line.
enum NoteLineMark { heading, bullet, numbered }

final _whitespace = RegExp(r'\s');
final _lineMark = RegExp(r'^( *)(#{1,6} +|[-*] +|\d{1,9}[.)] +)?');
final _numbered = RegExp(r'^( *)(\d{1,9})([.)]) ');
final _listEntry = RegExp(r'^( *)([-*]|(\d{1,9})([.)]))( +)');

/// The selection, or the end of the text when the field has none.
TextSelection _selection(TextEditingValue value) => value.selection.isValid
    ? value.selection
    : TextSelection.collapsed(offset: value.text.length);

/// Sets [mark] around the selection, or takes it away when it is there.
///
/// Spaces at the ends of the selection stay outside: `**word **` is not bold.
/// Without a selection the cursor is put between the two signs.
TextEditingValue toggleInlineMark(TextEditingValue value, NoteInlineMark mark) {
  final text = value.text;
  final selection = _selection(value);
  var start = selection.start;
  var end = selection.end;
  while (start < end && _whitespace.hasMatch(text[start])) {
    start++;
  }
  while (end > start && _whitespace.hasMatch(text[end - 1])) {
    end--;
  }
  final sign = mark.sign;
  final char = sign[0];

  int runBefore(int at) {
    var count = 0;
    while (at - count > 0 && text[at - count - 1] == char) {
      count++;
    }
    return count;
  }

  int runAfter(int at) {
    var count = 0;
    while (at + count < text.length && text[at + count] == char) {
      count++;
    }
    return count;
  }

  // The mark just outside the selection: take it away.
  if (mark.heldBy(runBefore(start)) && mark.heldBy(runAfter(end))) {
    return TextEditingValue(
      text:
          text.substring(0, start - sign.length) +
          text.substring(start, end) +
          text.substring(end + sign.length),
      selection: TextSelection(
        baseOffset: start - sign.length,
        extentOffset: end - sign.length,
      ),
    );
  }
  // The mark selected along with the text.
  final inner = text.substring(start, end);
  if (inner.length >= 2 * sign.length &&
      mark.heldBy(runAfter(start)) &&
      mark.heldBy(runBefore(end))) {
    return TextEditingValue(
      text:
          text.substring(0, start) +
          inner.substring(sign.length, inner.length - sign.length) +
          text.substring(end),
      selection: TextSelection(
        baseOffset: start,
        extentOffset: end - 2 * sign.length,
      ),
    );
  }
  return TextEditingValue(
    text: '${text.substring(0, start)}$sign$inner$sign${text.substring(end)}',
    selection: TextSelection(
      baseOffset: start + sign.length,
      extentOffset: end + sign.length,
    ),
  );
}

/// Sets [mark] at the start of every line the selection touches, or takes it
/// away when all of them have it. A line with another mark gets this one in
/// its place. Blank lines are left alone unless no other line is selected,
/// since an entry is often begun with its mark. A numbered list goes on from
/// a number on the line above, and counts from 1 otherwise.
TextEditingValue toggleLineMark(TextEditingValue value, NoteLineMark mark) {
  final text = value.text;
  final selection = _selection(value);
  final first = selection.start == 0
      ? 0
      : text.lastIndexOf('\n', selection.start - 1) + 1;
  var last = text.indexOf('\n', selection.end);
  if (last < 0) last = text.length;
  // A selection that ends at the start of a line does not take that line.
  if (selection.end > selection.start &&
      selection.end > first &&
      text[selection.end - 1] == '\n') {
    last = selection.end - 1;
  }
  final lines = text.substring(first, last).split('\n');

  bool has(String line) {
    final current = _lineMark.firstMatch(line)![2]?.trimRight() ?? '';
    return switch (mark) {
      NoteLineMark.heading => current.startsWith('#'),
      NoteLineMark.bullet => current == '-' || current == '*',
      NoteLineMark.numbered => RegExp(r'^\d').hasMatch(current),
    };
  }

  final withText = lines.where((line) => line.trim().isNotEmpty);
  final skipBlank = withText.isNotEmpty;
  final remove = withText.isNotEmpty && withText.every(has);
  var number = 0;
  var delimiter = '.';
  if (first > 0) {
    final above = text.substring(
      text.lastIndexOf('\n', first - 2) + 1,
      first - 1,
    );
    final indent = _lineMark.firstMatch(lines.first)![1]!;
    if (_numbered.firstMatch(above) case final match? when match[1] == indent) {
      number = int.parse(match[2]!);
      delimiter = match[3]!;
    }
  }
  final changed = [
    for (final line in lines)
      if (skipBlank && line.trim().isEmpty)
        line
      else
        line.replaceFirstMapped(_lineMark, (match) {
          final indent = match[1]!;
          if (remove) return indent;
          return indent +
              switch (mark) {
                NoteLineMark.heading => '# ',
                NoteLineMark.bullet => '- ',
                NoteLineMark.numbered => '${++number}$delimiter ',
              };
        }),
  ].join('\n');

  final newText = text.replaceRange(first, last, changed);
  final shift = changed.length - (last - first);
  return TextEditingValue(
    text: newText,
    selection: selection.isCollapsed && lines.length == 1
        ? TextSelection.collapsed(
            offset: (selection.end + shift).clamp(
              first,
              first + changed.length,
            ),
          )
        : TextSelection(
            baseOffset: first,
            extentOffset: first + changed.length,
          ),
  );
}

/// Makes the selection a link: its text, with the address selected to be typed
/// over. A selected address becomes the target, and without a selection the
/// cursor is put where the text goes.
TextEditingValue insertLink(TextEditingValue value) {
  final text = value.text;
  final selection = _selection(value);
  final selected = text.substring(selection.start, selection.end).trim();
  final before = text.substring(0, selection.start);
  final after = text.substring(selection.end);
  final isAddress = RegExp(r'^(https?://|www\.)\S+$').hasMatch(selected);
  if (selected.isEmpty || isAddress) {
    final address = !isAddress
        ? 'https://'
        : selected.startsWith('www.')
        ? 'https://$selected'
        : selected;
    return TextEditingValue(
      text: '$before[]($address)$after',
      selection: TextSelection.collapsed(offset: before.length + 1),
    );
  }
  const address = 'https://';
  final start = before.length + selected.length + 3;
  return TextEditingValue(
    text: '$before[$selected]($address)$after',
    selection: TextSelection(
      baseOffset: start,
      extentOffset: start + address.length,
    ),
  );
}

/// Goes on with a list when Enter is pressed in one of its entries: the new line
/// starts with the same mark, or the next number, and the same indentation.
/// Enter on an entry that has nothing but its mark ends the list instead, and
/// takes the mark away.
///
/// Only a single line break typed at the cursor counts, so text pasted into the
/// field arrives as it is.
class NoteListContinuation extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final old = oldValue.text;
    final selection = oldValue.selection;
    if (!selection.isValid || !selection.isCollapsed) return newValue;
    final cursor = selection.start;
    if (newValue.text !=
            '${old.substring(0, cursor)}\n${old.substring(cursor)}' ||
        newValue.selection != TextSelection.collapsed(offset: cursor + 1)) {
      return newValue;
    }
    final start = cursor == 0 ? 0 : old.lastIndexOf('\n', cursor - 1) + 1;
    var end = old.indexOf('\n', cursor);
    if (end < 0) end = old.length;
    final line = old.substring(start, end);
    final match = _listEntry.firstMatch(line);
    // Enter before the end of the mark is a line break like any other.
    if (match == null || cursor - start < match.end) return newValue;

    if (line.substring(match.end).trim().isEmpty) {
      return TextEditingValue(
        text: old.replaceRange(start, end, ''),
        selection: TextSelection.collapsed(offset: start),
      );
    }
    final indent = match[1]!;
    final mark = switch (match[3]) {
      final number? => '${int.parse(number) + 1}${match[4]}',
      null => match[2]!,
    };
    final insert = '\n$indent$mark ';
    return TextEditingValue(
      text: old.replaceRange(cursor, cursor, insert),
      selection: TextSelection.collapsed(offset: cursor + insert.length),
    );
  }
}
