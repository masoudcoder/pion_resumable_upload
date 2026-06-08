import 'persisted_upload.dart';
import 'upload_state_store.dart';

/// The default [UploadStateStore]: keeps progress in memory only.
///
/// Resume works within a single app session (e.g. pause/resume, or recovering
/// from transient network loss) but not across a full app restart, because the
/// data is lost when the process exits. Plug in a persistent store to survive
/// restarts.
class InMemoryUploadStateStore implements UploadStateStore {
  final Map<String, PersistedUpload> _records = {};

  @override
  Future<PersistedUpload?> load(String identifier) async =>
      _records[identifier];

  @override
  Future<void> save(PersistedUpload upload) async {
    _records[upload.identifier] = upload;
  }

  @override
  Future<void> markChunkComplete(String identifier, int chunkNumber) async {
    final record = _records[identifier];
    if (record == null) {
      return;
    }
    _records[identifier] = record.copyWith(
      completedChunks: {...record.completedChunks, chunkNumber},
    );
  }

  @override
  Future<void> removeChunk(String identifier, int chunkNumber) async {
    final record = _records[identifier];
    if (record == null) {
      return;
    }
    _records[identifier] = record.copyWith(
      completedChunks: {...record.completedChunks}..remove(chunkNumber),
    );
  }

  @override
  Future<void> delete(String identifier) async {
    _records.remove(identifier);
  }
}
