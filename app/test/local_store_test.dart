import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_app/core/models/domain.dart';
import 'package:travel_app/core/storage/local_travel_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Enforces max 2 active folders free-tier cap', () async {
    final store = LocalTravelStore();
    expect(store.folders.length, 1);

    final okRes = await store.createFolder(title: 'Goa');
    expect(okRes.ok, isTrue);
    expect(store.folders.length, 2);

    final blocked = await store.createFolder(title: 'Ladakh');
    expect(blocked.ok, isFalse);
    expect(store.folders.length, 2);
  });

  test('Enforces 15 s / 15 MB free video cap', () async {
    final store = LocalTravelStore();
    final tooLong = await store.addMedia(
      folderId: 'spiti',
      mediaType: MediaType.video,
      sizeBytes: 10 * 1024 * 1024,
      durationMs: 20000,
    );
    expect(tooLong.ok, isFalse);

    final tooBig = await store.addMedia(
      folderId: 'spiti',
      mediaType: MediaType.video,
      sizeBytes: 16 * 1024 * 1024,
      durationMs: 12000,
    );
    expect(tooBig.ok, isFalse);

    final valid = await store.addMedia(
      folderId: 'spiti',
      mediaType: MediaType.video,
      sizeBytes: 8 * 1024 * 1024,
      durationMs: 10000,
    );
    expect(valid.ok, isTrue);
  });

  test('Admin-only delete, DeletionRequest, 24h Trash restore & hard-delete', () async {
    final store = LocalTravelStore();
    final initialBytes = store.folderUsedBytes('spiti');

    // Contributor cannot delete directly
    store.setRole(MemberRole.editor);
    final denied = await store.moveToTrash('m1');
    expect(denied.ok, isFalse);

    final req = await store.requestDeletion('m1', reason: 'Blurry photo');
    expect(req.ok, isTrue);

    // Admin moves to 24h trash (quota stays counted until hard-delete)
    store.setRole(MemberRole.owner);
    final trashed = await store.moveToTrash('m1');
    expect(trashed.ok, isTrue);
    expect(store.folderUsedBytes('spiti'), initialBytes);

    // Restore works
    await store.restoreFromTrash('m1');
    expect(store.visibleMedia('spiti').any((m) => m.id == 'm1'), isTrue);

    // Hard delete reclaims bytes
    await store.hardDelete('m1');
    expect(store.folderUsedBytes('spiti'), lessThan(initialBytes));
  });

  test('Folder settings, member add/remove, and owner protection', () async {
    final store = LocalTravelStore();
    expect((await store.updateFolderDetails(folderId: 'spiti', title: '  ')).ok, isFalse);
    expect((await store.updateFolderDetails(folderId: 'spiti', title: 'Autumn Valley')).ok, isTrue);
    expect(store.folders.first.title, 'Autumn Valley');

    expect((await store.addMember(folderId: 'spiti', name: 'Kabir', role: MemberRole.viewer)).ok, isTrue);
    expect((await store.addMember(folderId: 'spiti', name: 'kabir', role: MemberRole.editor)).ok, isFalse);
    expect((await store.removeMember(folderId: 'spiti', name: 'Adi')).ok, isFalse); // owner protected
    expect((await store.removeMember(folderId: 'spiti', name: 'Kabir')).ok, isTrue);

    // Contributor cannot edit or add members
    store.setRole(MemberRole.editor);
    expect((await store.addMember(folderId: 'spiti', name: 'Zoya')).ok, isFalse);
    expect((await store.deleteFolder('spiti')).ok, isFalse);
  });
}
