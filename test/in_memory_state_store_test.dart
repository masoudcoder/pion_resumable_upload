import 'package:pion_resumable_upload/pion_resumable_upload.dart';
import 'package:test/test.dart';

PersistedUpload _record({Set<int> completed = const {}}) => PersistedUpload(
      identifier: 'id-1',
      filePath: '/tmp/a.bin',
      fileSize: 3000,
      chunkSize: 1000,
      totalChunks: 3,
      completedChunks: completed,
    );

void main() {
  late InMemoryUploadStateStore store;

  setUp(() => store = InMemoryUploadStateStore());

  test('load returns null for an unknown identifier', () async {
    expect(await store.load('missing'), isNull);
  });

  test('save then load round-trips the record', () async {
    await store.save(_record(completed: {1}));
    final loaded = await store.load('id-1');
    expect(loaded, isNotNull);
    expect(loaded!.totalChunks, 3);
    expect(loaded.completedChunks, {1});
  });

  test('markChunkComplete adds chunks atomically', () async {
    await store.save(_record());
    await store.markChunkComplete('id-1', 1);
    await store.markChunkComplete('id-1', 2);
    expect((await store.load('id-1'))!.completedChunks, {1, 2});
  });

  test('removeChunk drops a single chunk', () async {
    await store.save(_record(completed: {1, 2, 3}));
    await store.removeChunk('id-1', 2);
    expect((await store.load('id-1'))!.completedChunks, {1, 3});
  });

  test('delete removes the record', () async {
    await store.save(_record());
    await store.delete('id-1');
    expect(await store.load('id-1'), isNull);
  });

  test('PersistedUpload JSON round-trips', () {
    final original = _record(completed: {1, 3});
    final restored = PersistedUpload.fromJson(original.toJson());
    expect(restored.identifier, original.identifier);
    expect(restored.fileSize, original.fileSize);
    expect(restored.completedChunks, original.completedChunks);
    expect(restored.version, PersistedUpload.currentVersion);
  });
}
