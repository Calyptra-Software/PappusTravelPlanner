import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelplanner/core/widgets/app_sheet.dart';
import 'package:travelplanner/core/widgets/note_text.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

void main() {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');

  /// Answers the launcher with [opens]; returns the addresses it was asked for.
  List<String> mockLauncher(WidgetTester tester, {required bool opens}) {
    final opened = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return opens;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
    return opened;
  }

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );

  testWidgets('draws a list with its markers and the text without markup', (
    tester,
  ) async {
    await pump(tester, const NoteText('# Pack\n- **two** keys\n  - spare'));

    expect(find.text('Pack'), findsOneWidget);
    expect(find.text('• '), findsNWidgets(2));
    expect(find.text('two keys'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('spare')).dx,
      greaterThan(tester.getTopLeft(find.text('two keys')).dx),
    );
  });

  testWidgets('a link opens on a tap, and the card around it does not', (
    tester,
  ) async {
    final opened = mockLauncher(tester, opens: true);
    var cardTaps = 0;
    await pump(
      tester,
      InkWell(
        onTap: () => cardTaps++,
        child: const NoteText('Our [hotel](https://x.de/a) by the sea'),
      ),
    );

    await tester.tapOnText(find.textRange.ofSubstring('hotel'));
    await tester.pumpAndSettle();
    expect(opened, ['https://x.de/a']);
    expect(cardTaps, 0);

    await tester.tapOnText(find.textRange.ofSubstring('by the sea'));
    expect(cardTaps, 1);
    expect(opened, hasLength(1));
  });

  testWidgets('follows a changed note', (tester) async {
    final opened = mockLauncher(tester, opens: true);
    await pump(tester, const NoteText('[a](https://x.de/a)'));
    await pump(tester, const NoteText('[b](https://x.de/b)'));

    await tester.tapOnText(find.textRange.ofSubstring('b'));
    await tester.pumpAndSettle();
    expect(opened, ['https://x.de/b']);
  });

  testWidgets('loads no picture', (tester) async {
    await pump(tester, const NoteText('![x](https://x.de/a.png)'));
    expect(find.byType(Image), findsNothing);
  });

  // A snackbar would be drawn behind the sheet.
  testWidgets('a link that fails inside a sheet says so above it', (
    tester,
  ) async {
    mockLauncher(tester, opens: false);
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppSheet<void>(
            context,
            builder: (_) => const NoteText('[a](https://x.de/a)'),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring('a'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('https://x.de/a'),
      ),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
  });
}
