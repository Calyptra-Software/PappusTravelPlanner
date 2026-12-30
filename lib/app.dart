import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers.dart';
import 'core/router/app_router.dart';
import 'core/settings/locale_provider.dart';
import 'core/settings/theme_mode_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/time_zone.dart';
import 'features/attachments/camera_flow.dart';
import 'features/home_widget/home_widget_service.dart';
import 'features/sharing/presentation/shared_folder_sync.dart';
import 'features/sharing/trip_share_channel.dart';
import 'l10n/app_localizations.dart';

class PappusApp extends ConsumerStatefulWidget {
  const PappusApp({super.key});

  @override
  ConsumerState<PappusApp> createState() => _PappusAppState();
}

class _PappusAppState extends ConsumerState<PappusApp> {
  StreamSubscription<Uri?>? _widgetClicks;
  late final AppLifecycleListener _lifecycle;
  final _zone = TimeZoneWatch();

  @override
  void initState() {
    super.initState();
    final router = ref.read(routerProvider);
    // Handle a launch from tapping the widget, plus taps while running.
    handleInitialWidgetLaunch(router);
    _widgetClicks = listenWidgetClicks(router);
    // Handle a shared .tpt trip file that launched the app, plus files opened
    // while it's running.
    handleInitialSharedTrip(ref);
    listenSharedTrips(ref);
    // A photo the camera took while Android had ended this app behind it.
    resumeInterruptedPhoto(ref);
    // After a flight the app may come back in another time zone.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_zone.changed()) ref.read(databaseProvider).rereadDays();
      },
    );
    // Push an initial snapshot to the widget once the first frame is up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) updateHomeWidget(ref);
    });
  }

  @override
  void dispose() {
    _widgetClicks?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      builder: (context, child) => HomeWidgetSync(
        child: SharedFolderSync(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
