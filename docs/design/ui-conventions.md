# UI conventions

Design notes moved out of [`AGENTS.md`](../../AGENTS.md) so they are read when the work needs them rather than every session. They were written as one document: an "above" or "below" may point into another file in this directory. Read this for opening a modal sheet, for where Material comes from, and for showing a note.

- **Every modal sheet is opened by `showAppSheet`** (`core/widgets/app_sheet.dart`),
  which is where four settings that belong together now live. A sheet is `useSafeArea`
  and capped at the screen less the status bar less one touch target, so it stops below
  the status bar and always leaves a strip of scrim above itself. Both halves are the
  same bug: `showModalBottomSheet` defaults `useSafeArea` to false, which does more than
  omit a `SafeArea` — Flutter then applies `MediaQuery.removePadding(removeTop: true)`,
  so a `SafeArea` *inside* the sheet cannot make up for it either — and with
  `isScrollControlled` a tall sheet then reaches y = 0, putting its drag handle in the
  strip Android pulls the notification shade down from. The gesture that should shrink
  the sheet opens the system's panel instead, and with no scrim left to tap, the back
  button is the only way out. The cap is a **height** and not a fraction, measured below
  the status bar, because what it has to be is a touch target — a tenth of a short screen
  is not one. The width is restated (`kSheetMaxWidth`) because naming `constraints`
  *replaces* the theme's rather than adding to them, and the M3 default that would be
  lost is exactly `maxWidth: 640`. A sheet wanting less height still constrains its own
  body, as several do; the stricter constraint governs. Nine of twenty-one call sites
  passed `useSafeArea` before this and twelve did not, which is the shape of rule that
  has to live in one function rather than in a convention.
- **Material comes from `package:material_ui`, never from `package:flutter/material.dart`**,
  and Cupertino's localizations from `package:cupertino_ui`. Flutter 3.50 deprecated the
  SDK's copies, and the two are not interchangeable: `material_ui` declares its own
  `MaterialApp`, `ThemeData` and `MaterialLocalizations`, so a widget built from one
  does not see the other's theme or strings. go_router 18 already looks for
  `material_ui`'s `MaterialApp`; while this app still built the SDK's, from 1.10.0 on,
  go_router took it for a plain `WidgetsApp` and gave every route a `NoTransitionPage`,
  which is why screens stopped animating. `flutter_localizations` is still imported, but
  only `show GlobalWidgetsLocalizations`. `lib/l10n/app_localizations.dart` is excluded
  from analysis because `gen-l10n` still lists the deprecated delegates in
  `AppLocalizations.localizationsDelegates`, so that list is not to be used: name
  `material_ui`'s `GlobalMaterialLocalizations.delegates` instead.
- **A note is shown by `NoteText`, or by `notePlainText` where nothing can be formatted**
  (the PDF, the `.ics`, the home-screen widget), never by a bare `Text`. Both read it with
  `parseNote` (`core/format/note_markup.dart`). The stored text stays what was typed, so
  neither the schema nor a `.tpt` knows about Markdown. What was decided there:
  - **The lines are read here and only the inline markup by `package:markdown`.**
    CommonMark's block rules are wrong for notes typed as plain text: they join lines, turn
    an indented line into code, pull the line after a list into its last entry, and count
    "12. July", "14. July" as 12, 13. `+` is no bullet, since it heads the good half of a
    list of pros and cons, and one tilde strikes nothing out, since "10~12" is a range.
  - **The widgets are the app's own.** `flutter_markdown` is discontinued, its successor
    does not depend on `material_ui`, and `gpt_markdown` brings LaTeX, SVG and `http`.
  - **A note can come from a foreign `.tpt`.** So a link opens only `http(s)`, `mailto` and
    `tel`, and only on a tap; any other address is written out behind its text. Images are
    not supported, because loading one would contact a server of the sender's choosing
    (`SECURITY.md` says neither happens). A block over 2000 characters is shown as typed,
    and `_WordSyntax` and `_BareLinkSyntax` keep the package's parser from trying every
    letter of a word: it took eleven seconds for one of 20,000 letters.
  - **A bare address is taken from its text, not from the parser's `href`**, which
    percent-encodes it a second time ("Z%C3%BCrich" became "Z%25C3%25BCrich").
- **The signs are set by buttons, but the field still shows them.** `NoteField` puts a
  row of buttons below the field while it has the focus (`note_editing.dart` holds what
  each does, and each undoes itself). A field that shows the formatting as it is typed
  would need an editor such as `flutter_quill` or `super_editor`, with a document format
  of its own beside the stored text. The buttons offer only what `parseNote` reads: no
  quote, code or checkbox, whose signs would stay on the screen as typed. The row is a
  `TextFieldTapRegion`, so a tap on a button keeps the keyboard up and the selection.
  Below and not above the field, as first built, because Android's menu for a selection
  opens above it and covered the buttons whenever the first line was selected.
- **Enter goes on with a list** (`NoteListContinuation`), with the next number, and ends it
  on an entry that has only its mark. A numbered entry keeps the number it was given, so
  inserting one in the middle of a list does not count the rest on: CommonMark's counting
  would turn "12. July", "14. July" into 12, 13 (above).
- **`openExternalLink` reports a failure in a dialog when called from inside a sheet**, and
  in a snackbar otherwise, since a snackbar would be drawn behind the sheet (`map.md`).
