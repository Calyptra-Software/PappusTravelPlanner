import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../format/note_markup.dart';
import 'external_link.dart';

/// A note as its Markdown means it (see [parseNote]), with links that open on a
/// tap.
class NoteText extends StatefulWidget {
  const NoteText(this.note, {super.key, this.style});

  final String note;
  final TextStyle? style;

  @override
  State<NoteText> createState() => _NoteTextState();
}

class _NoteTextState extends State<NoteText> {
  late List<NoteBlock> _blocks;
  final _recognizers = <Uri, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(NoteText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.note != widget.note) _read();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _read() {
    _disposeRecognizers();
    _blocks = parseNote(widget.note);
    for (final block in _blocks) {
      for (final span in block.spans) {
        if (span.link case final link?) {
          _recognizers[link] ??= TapGestureRecognizer()
            ..onTap = () => openExternalLink(context, '$link');
        }
      }
    }
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final size = style.fontSize ?? 14;
    final children = [
      for (final block in _blocks)
        Padding(
          padding: EdgeInsets.only(top: block.gapBefore ? size * 0.75 : 0),
          child: switch (block) {
            NoteParagraph() => _text(block, style),
            // Muted: a note sits inside a card that has a title of its own.
            NoteHeading(:final level) => _text(
              block,
              style.copyWith(
                fontSize:
                    size *
                    switch (level) {
                      1 => 1.25,
                      2 => 1.12,
                      _ => 1,
                    },
                fontWeight: FontWeight.bold,
              ),
            ),
            NoteListItem(:final marker, :final depth) => Padding(
              padding: EdgeInsetsDirectional.only(start: size * 1.25 * depth),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(minWidth: size),
                    child: Text('$marker ', style: style),
                  ),
                  Expanded(child: _text(block, style)),
                ],
              ),
            ),
          },
        ),
    ];
    if (children.length == 1) return children.single;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _text(NoteBlock block, TextStyle style) {
    final linkColor = Theme.of(context).colorScheme.primary;
    return Text.rich(
      TextSpan(
        children: [
          for (final span in block.spans)
            TextSpan(
              text: span.text,
              recognizer: _recognizers[span.link],
              style: TextStyle(
                fontWeight: span.bold ? FontWeight.bold : null,
                fontStyle: span.italic ? FontStyle.italic : null,
                color: span.link == null ? null : linkColor,
                decorationColor: span.link == null ? null : linkColor,
                decoration: span.struck || span.link != null
                    ? TextDecoration.combine([
                        if (span.struck) TextDecoration.lineThrough,
                        if (span.link != null) TextDecoration.underline,
                      ])
                    : null,
              ),
            ),
        ],
      ),
      style: style,
    );
  }
}
