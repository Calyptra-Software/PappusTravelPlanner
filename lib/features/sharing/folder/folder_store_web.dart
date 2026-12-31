import 'folder_store.dart';

const bool platformSupportsSharedFolders = false;

Future<String?> pickPlatformFolder() async => null;

FolderStore openPlatformFolder(String location) =>
    throw const FolderUnavailableException();

String platformFolderLabel(String location) => location;

Future<void> releasePlatformFolder(String location) async {}
