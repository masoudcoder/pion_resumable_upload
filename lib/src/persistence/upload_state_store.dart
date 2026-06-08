import 'persisted_upload.dart';

/// Persists per-upload progress so an upload can resume after the app is
/// closed or killed.
///
/// The default implementation is [InMemoryUploadStateStore]. Provide your own
/// (backed by Hive, sqflite, shared_preferences, a file, …) to survive process
/// restarts.
///
/// ### Concurrency contract
/// Chunks complete concurrently, so the store must expose **atomic per-chunk**
/// mutations rather than whole-record overwrites: [markChunkComplete] and
/// [removeChunk] must each update a single chunk without clobbering other
/// chunks that completed in parallel. The task engine still serializes its own
/// writes, but implementations should not assume otherwise.
abstract class UploadStateStore {
  /// Loads the persisted record for [identifier], or `null` if none exists.
  Future<PersistedUpload?> load(String identifier);

  /// Creates or replaces the metadata record for an upload.
  ///
  /// Called once when a task starts, to record the file path, size, chunk size
  /// and total chunk count. Per-chunk progress is then tracked via
  /// [markChunkComplete] / [removeChunk].
  Future<void> save(PersistedUpload upload);

  /// Atomically records that chunk [chunkNumber] (1-based) was stored.
  Future<void> markChunkComplete(String identifier, int chunkNumber);

  /// Atomically removes chunk [chunkNumber] from the completed set.
  ///
  /// Used when a previously-acknowledged chunk is found missing on the server
  /// (e.g. purged by the backend's cleanup cron) and must be re-uploaded.
  Future<void> removeChunk(String identifier, int chunkNumber);

  /// Deletes the record for [identifier] (e.g. after the upload completes).
  Future<void> delete(String identifier);
}
