import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../format/note_editing.dart';
import 'app_sheet.dart';
import 'note_text.dart';

/// The field a note is written in, with buttons for its Markdown below it while
/// it is being edited, and a sheet that shows all of it.
///
/// Below rather than above: the system's menu for a selection (cut, copy, ...)
/// opens above the selection, where it covered the buttons whenever the first
/// line was selected.
class NoteField extends StatefulWidget {
  const NoteField({
    super.key,
    required this.controller,
    required this.decoration,
    this.minLines = 2,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final int minLines;

  @override
  State<NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<NoteField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_focusChanged)
      ..dispose();
    super.dispose();
  }

  void _focusChanged() => setState(() {});

  void _apply(TextEditingValue Function(TextEditingValue value) edit) {
    final controller = widget.controller;
    controller.value = edit(controller.value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget button(IconData icon, String tooltip, VoidCallback onPressed) =>
        IconButton(
          icon: Icon(icon),
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          onPressed: onPressed,
        );
    final toolbar = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          button(
            Icons.format_bold,
            l10n.noteFormatBold,
            () => _apply((v) => toggleInlineMark(v, NoteInlineMark.bold)),
          ),
          button(
            Icons.format_italic,
            l10n.noteFormatItalic,
            () => _apply((v) => toggleInlineMark(v, NoteInlineMark.italic)),
          ),
          button(
            Icons.format_strikethrough,
            l10n.noteFormatStruck,
            () => _apply((v) => toggleInlineMark(v, NoteInlineMark.struck)),
          ),
          button(
            Icons.title,
            l10n.noteFormatHeading,
            () => _apply((v) => toggleLineMark(v, NoteLineMark.heading)),
          ),
          button(
            Icons.format_list_bulleted,
            l10n.noteFormatBullets,
            () => _apply((v) => toggleLineMark(v, NoteLineMark.bullet)),
          ),
          button(
            Icons.format_list_numbered,
            l10n.noteFormatNumbers,
            () => _apply((v) => toggleLineMark(v, NoteLineMark.numbered)),
          ),
          button(Icons.link, l10n.noteFormatLink, () => _apply(insertLink)),
          button(
            Icons.help_outline,
            l10n.noteFormatHelp,
            () => showAppSheet<void>(
              context,
              builder: (_) => const NoteFormattingHelp(),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          minLines: widget.minLines,
          maxLines: null,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [NoteListContinuation()],
          // Scrolls the buttons into view with the line being typed, rather
          // than leaving them under the keyboard.
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 20 + 48),
          decoration: widget.decoration,
        ),
        // A tap on a button is a tap inside the field, which keeps the
        // keyboard up and the selection the button acts on.
        TextFieldTapRegion(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 150),
            alignment: Alignment.topCenter,
            child: _focus.hasFocus
                ? toolbar
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );
  }
}

/// Every piece of Markdown a note understands, typed and as it is shown.
class NoteFormattingHelp extends StatelessWidget {
  const NoteFormattingHelp({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final examples = [
      (l10n.noteFormatBold, '**${l10n.noteFormatBold}**'),
      (l10n.noteFormatItalic, '*${l10n.noteFormatItalic}*'),
      (l10n.noteFormatStruck, '~~${l10n.noteFormatStruck}~~'),
      (l10n.noteFormatHeading, '# ${l10n.noteFormatHeading}'),
      (l10n.noteFormatBullets, '- A\n- B\n  - C'),
      (l10n.noteFormatNumbers, '1. A\n2. B'),
      (l10n.noteFormatLink, '[Example](https://example.org)'),
      (l10n.noteFormatAddress, 'www.example.org'),
    ];
    final code = theme.textTheme.bodyMedium?.copyWith(
      fontFamily: 'monospace',
      color: theme.colorScheme.onSurfaceVariant,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.noteFormatHelp, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l10n.noteFormatIntro),
          const SizedBox(height: 16),
          Table(
            columnWidths: const {0: FlexColumnWidth(), 1: FlexColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            children: [
              for (final (label, typed) in examples)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16, right: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: theme.textTheme.labelMedium),
                          const SizedBox(height: 2),
                          Text(typed, style: code),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 18, bottom: 16),
                      child: NoteText(typed, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
