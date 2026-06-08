/// Exception hierarchy for the `pion_resumable_upload` package.
///
/// All errors thrown by the library extend [ResumableUploadException], so a
/// single `on ResumableUploadException catch (e)` clause can capture every
/// failure mode the package can produce.
library;

/// Base class for every error thrown by this package.
abstract class ResumableUploadException implements Exception {
  /// Creates a base exception with a human readable [message] and an optional
  /// underlying [cause].
  const ResumableUploadException(this.message, {this.cause});

  /// Human readable description of what went wrong.
  final String message;

  /// The underlying error that triggered this exception, if any.
  final Object? cause;

  @override
  String toString() {
    final buffer = StringBuffer('$runtimeType: $message');
    if (cause != null) {
      buffer.write(' (cause: $cause)');
    }
    return buffer.toString();
  }
}

/// Thrown when the server rejects an individual chunk.
///
/// [isRetryable] indicates whether the task engine should retry the chunk with
/// exponential backoff (transient errors, timeouts, retryable status codes) or
/// fail immediately (permanent errors such as `400`/`404`/`415`/`500`/`501`).
class ChunkUploadException extends ResumableUploadException {
  /// Creates a chunk-level failure for the chunk numbered [chunkNumber].
  const ChunkUploadException(
    super.message, {
    required this.chunkNumber,
    this.statusCode,
    this.isRetryable = false,
    super.cause,
  });

  /// The 1-based number of the chunk that failed.
  final int chunkNumber;

  /// The HTTP status code returned by the server, when available.
  final int? statusCode;

  /// Whether the task engine should retry this chunk.
  final bool isRetryable;
}

/// Thrown when a chunk keeps failing after exhausting all retry attempts.
class MaxRetriesExceededException extends ResumableUploadException {
  /// Creates the exception for chunk [chunkNumber] after [attempts] retries.
  const MaxRetriesExceededException({
    required this.chunkNumber,
    required this.attempts,
    super.cause,
  }) : super('Chunk $chunkNumber failed after $attempts retries');

  /// The 1-based number of the chunk that exhausted its retries.
  final int chunkNumber;

  /// How many retry attempts were made before giving up.
  final int attempts;
}

/// Thrown when an upload (or a chunk within it) is cancelled by the caller.
class UploadCancelledException extends ResumableUploadException {
  /// Creates a cancellation exception.
  const UploadCancelledException() : super('The upload was cancelled');
}

/// Thrown when the local source file cannot be read.
class FileAccessException extends ResumableUploadException {
  /// Creates a file access failure for [path].
  const FileAccessException(super.message, {this.path, super.cause});

  /// The path of the file that could not be read, when available.
  final String? path;
}

/// Thrown when the source file changes (size or modification time) between the
/// moment the task was created and a later resume.
///
/// Because the resumable identifier is derived from the file size, silently
/// continuing would corrupt the reconstructed file on the server, so the task
/// fails fast instead.
class FileChangedException extends ResumableUploadException {
  /// Creates a file-changed failure for [path].
  const FileChangedException(super.message, {this.path});

  /// The path of the file that changed, when available.
  final String? path;
}
