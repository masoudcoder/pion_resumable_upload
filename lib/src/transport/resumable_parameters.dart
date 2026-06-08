import 'package:meta/meta.dart';

/// The exact set of metadata fields the resumable.js protocol attaches to every
/// request, ready to be serialized as query parameters (GET pre-flight) or
/// multipart form fields (POST upload).
///
/// The keys produced by [toFields] are case-sensitive and must match what the
/// Laravel `ResumableJSUploadHandler` expects, byte-for-byte.
@immutable
class ResumableParameters {
  /// Creates the parameter set for a single chunk.
  const ResumableParameters({
    required this.chunkNumber,
    required this.totalChunks,
    required this.chunkSize,
    required this.currentChunkSize,
    required this.totalSize,
    required this.identifier,
    required this.fileName,
    required this.relativePath,
    this.type,
    this.extra = const {},
  });

  /// 1-based index of this chunk (`resumableChunkNumber`).
  final int chunkNumber;

  /// Total number of chunks (`resumableTotalChunks`).
  final int totalChunks;

  /// Configured chunk size constant (`resumableChunkSize`).
  final int chunkSize;

  /// Actual byte length of *this* chunk (`resumableCurrentChunkSize`).
  final int currentChunkSize;

  /// Full file size in bytes (`resumableTotalSize`).
  final int totalSize;

  /// Deterministic file identifier (`resumableIdentifier`).
  final String identifier;

  /// Sanitized file name (`resumableFilename`).
  final String fileName;

  /// Sanitized relative path (`resumableRelativePath`).
  final String relativePath;

  /// Optional MIME type (`resumableType`).
  final String? type;

  /// Extra fields appended to every request (added verbatim).
  final Map<String, String> extra;

  /// Serializes the parameters into the exact, case-sensitive field map sent on
  /// the wire. The binary `file` field is added separately by the transport.
  Map<String, String> toFields() => {
        'resumableChunkNumber': '$chunkNumber',
        'resumableTotalChunks': '$totalChunks',
        'resumableChunkSize': '$chunkSize',
        'resumableCurrentChunkSize': '$currentChunkSize',
        'resumableTotalSize': '$totalSize',
        'resumableType': type ?? '',
        'resumableIdentifier': identifier,
        'resumableFilename': fileName,
        'resumableRelativePath': relativePath,
        ...extra,
      };
}
