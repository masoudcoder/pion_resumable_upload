import 'package:meta/meta.dart';

/// A serializable record of an upload's progress, used by an
/// [UploadStateStore] to resume an upload after the app restarts.
@immutable
class PersistedUpload {
  /// Creates a persisted record.
  const PersistedUpload({
    required this.identifier,
    required this.filePath,
    required this.fileSize,
    required this.chunkSize,
    required this.totalChunks,
    required this.completedChunks,
    this.lastModifiedMs,
    this.version = currentVersion,
  });

  /// The current schema version written by this package.
  static const int currentVersion = 1;

  /// The deterministic file identifier (`resumableIdentifier`).
  final String identifier;

  /// The absolute path of the source file.
  final String filePath;

  /// The total file size in bytes.
  final int fileSize;

  /// The chunk size the upload was started with.
  final int chunkSize;

  /// The total number of chunks.
  final int totalChunks;

  /// The set of 1-based chunk numbers confirmed as stored on the server.
  final Set<int> completedChunks;

  /// The source file's last-modified time, in milliseconds since epoch.
  final int? lastModifiedMs;

  /// The schema version of this record.
  final int version;

  /// Returns a copy with the given fields replaced.
  PersistedUpload copyWith({
    Set<int>? completedChunks,
  }) =>
      PersistedUpload(
        identifier: identifier,
        filePath: filePath,
        fileSize: fileSize,
        chunkSize: chunkSize,
        totalChunks: totalChunks,
        completedChunks: completedChunks ?? this.completedChunks,
        lastModifiedMs: lastModifiedMs,
        version: version,
      );

  /// Serializes this record to a JSON-compatible map.
  Map<String, dynamic> toJson() => {
        'version': version,
        'identifier': identifier,
        'filePath': filePath,
        'fileSize': fileSize,
        'chunkSize': chunkSize,
        'totalChunks': totalChunks,
        'completedChunks': completedChunks.toList()..sort(),
        'lastModifiedMs': lastModifiedMs,
      };

  /// Reconstructs a record from a JSON-compatible map produced by [toJson].
  factory PersistedUpload.fromJson(Map<String, dynamic> json) =>
      PersistedUpload(
        version: (json['version'] as num?)?.toInt() ?? currentVersion,
        identifier: json['identifier'] as String,
        filePath: json['filePath'] as String,
        fileSize: (json['fileSize'] as num).toInt(),
        chunkSize: (json['chunkSize'] as num).toInt(),
        totalChunks: (json['totalChunks'] as num).toInt(),
        completedChunks: {
          for (final c in (json['completedChunks'] as List? ?? const []))
            (c as num).toInt(),
        },
        lastModifiedMs: (json['lastModifiedMs'] as num?)?.toInt(),
      );
}
