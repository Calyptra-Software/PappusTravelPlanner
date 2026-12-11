import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelplanner/core/widgets/note_field.dart';
import 'package:travelplanner/core/widgets/note_text.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

void main() {
  late AppLocalizations l10n;

  Future<TextEditingController> pump(WidgetTester tester) async {
    final controller = TextEditingController(text: 'pack the keys');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              NoteField(
                controller: controller,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const TextField(key: Key('other')),
            ],
          ),
        ),
      ),
    );
    l10n = AppLocalizations.of(tester.element(find.byType(NoteField)));
    return controller;
  }

  testWidgets('the buttons are there while the note is being written', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byTooltip(l10n.noteFormatBold), findsNothing);

    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();
    expect(find.byTooltip(l10n.noteFormatBold), findsOneWidget);

    await tester.tap(find.byKey(const Key('other')));
    await tester.pumpAndSettle();
    expect(find.byTooltip(l10n.noteFormatBold), findsNothing);
  });

  testWidgets('a button acts on the selection and keeps the field focused', (
    tester,
  ) async {
    final controller = await pump(tester);
    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();
    controller.selection = const TextSelection(baseOffset: 9, extentOffset: 13);

    await tester.tap(find.byTooltip(l10n.noteFormatBold));
    await tester.pumpAndSettle();
    expect(controller.text, 'pack the **keys**');
    expect(find.byTooltip(l10n.noteFormatBold), findsOneWidget);

    await tester.tap(find.byTooltip(l10n.noteFormatBullets));
    await tester.pumpAndSettle();
    expect(controller.text, '- pack the **keys**');
  });

  // Android's menu for a selection opens above it.
  testWidgets('the buttons are below the field', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byTooltip(l10n.noteFormatBold)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byType(TextFormField)).dy),
    );
  });

  testWidgets('Enter goes on with a list', (tester) async {
    final controller = await pump(tester);
    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '1. a');
    // What a keyboard sends for Enter: the text with one more line break.
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '1. a\n',
        selection: TextSelection.collapsed(offset: 5),
      ),
    );
    await tester.pump();
    expect(controller.text, '1. a\n2. ');
  });

  testWidgets('the help shows every example both typed and formatted', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l10n.noteFormatHelp));
    await tester.pumpAndSettle();

    expect(find.text(l10n.noteFormatIntro), findsOneWidget);
    expect(find.text('**${l10n.noteFormatBold}**'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NoteText),
        matching: find.text(l10n.noteFormatBold),
      ),
      findsOneWidget,
    );
    expect(find.byType(NoteText), findsNWidgets(8));
  });
}
