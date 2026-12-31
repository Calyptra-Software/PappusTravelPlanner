import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/shared_folders.dart';
import '../folder/folder_store.dart';

/// Looks into the shared folders while the app is open, and writes to them
/// before it goes. Nothing happens in the background.
class SharedFolderSync extends ConsumerStatefulWidget {
  const SharedFolderSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SharedFolderSync> createState() => _SharedFolderSyncState();
}

class _SharedFolderSyncState extends ConsumerState<SharedFolderSync> {
  /// A desktop app can stay in front for days.
  static const _interval = Duration(minutes: 1);

  AppLifecycleListener? _lifecycle;
  Timer? _timer;

  SharedFolders get _folders => ref.read(sharedFoldersProvider.notifier);

  bool get _isVisible => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
    _ => true,
  };

  @override
  void initState() {
    super.initState();
    if (!sharedFoldersSupported) return;
    _lifecycle = AppLifecycleListener(
      onResume: () => _folders.refresh(),
      onHide: () => _folders.write(),
      onExitRequested: () async {
        // An unreachable network drive must not keep the window open.
        await _folders.write().timeout(
          const Duration(seconds: 3),
          onTimeout: () {},
        );
        return AppExitResponse.exit;
      },
    );
    _timer = Timer.periodic(_interval, (_) {
      // A phone keeps the app alive while it records a track, for one.
      if (_isVisible) _folders.refresh();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _folders.refresh();
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
