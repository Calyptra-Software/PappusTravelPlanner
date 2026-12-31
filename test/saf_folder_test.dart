import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/features/sharing/folder/folder_store.dart';
import 'package:travelplanner/features/sharing/folder/saf_folder.dart';

/// What crosses the channel to `SharedFolderBridge.kt`. The platform is Android
/// in every test unless it says otherwise.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dev.calyptra.pappus/shared_folder');
  const tree = 'content://storage/tree/primary%3AReise%20%231';
  const location = '$tree#Reise%20%231';
  final calls = <MethodCall>[];
  Object? Function(MethodCall call) answer = (_) => null;

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer(call);
        });
  });

  test('a picked folder keeps its URI and gets a readable name', () async {
    expect(sharedFoldersSupported, isTrue);
    answer = (_) => {'tree': tree, 'name': 'Reise #1'};
    expect(await pickFolder(), location);
    expect(folderLabel(location), 'Reise #1');

    answer = (_) => null;
    expect(await pickFolder(), isNull);

    await releaseFolder(location);
    expect(calls.last.method, 'release');
    expect(calls.last.arguments, {'tree': tree});
  });

  test('files are listed, read, written and deleted', () async {
    final folder = openFolder(location);
    expect(folder, isA<SafFolder>());
    answer = (_) => [
      {'name': 'a.tpt', 'size': 3, 'modified': 1000},
    ];
    final file = (await folder.list('photos')).single;
    expect((file.name, file.version), ('a.tpt', '3@1000000'));
    expect(calls.last.arguments, {'tree': tree, 'folder': 'photos'});

    answer = (_) => Uint8List.fromList([1, 2]);
    expect(await folder.read('a.tpt'), [1, 2]);
    answer = (_) => null;
    expect(await folder.read('b.tpt'), isNull);

    await folder.write('c', Uint8List.fromList([3]), folder: 'photos');
    expect(calls.last.method, 'write');
    expect(calls.last.arguments, {
      'tree': tree,
      'folder': 'photos',
      'name': 'c',
      'bytes': [3],
    });
    await folder.delete('c', folder: 'photos');
    expect(calls.last.method, 'delete');
    expect(calls.last.arguments, {
      'tree': tree,
      'folder': 'photos',
      'name': 'c',
    });
  });

  test('a folder out of reach is told from other failures', () async {
    final folder = openFolder(location);
    answer = (_) => throw PlatformException(code: 'unavailable');
    expect(folder.list(), throwsA(isA<FolderUnavailableException>()));
    answer = (_) => throw PlatformException(code: 'failed');
    expect(folder.list(), throwsA(isA<PlatformException>()));
  });
}
