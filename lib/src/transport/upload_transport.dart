import 'dart:typed_data';

import '../cancellation_token.dart';
import 'resumable_parameters.dart';

/// Abstraction over the network layer that talks to the chunk-upload backend.
///
/// The default implementation is [DioUploadTransport]. Implement this interface
/// to use a different HTTP client, add custom interceptors, or stub the network
/// in tests.
abstract class UploadTransport {
  /// Performs the lightweight pre-flight `GET` test for a chunk.
  ///
  /// Returns `true` when the server reports the chunk already exists (a success
  /// status, by default `200`/`201`/`202`), in which case the task skips the
  /// upload. Any other status means the chunk must be uploaded and must return
  /// `false` (a `404`/`204` here is normal, not an error).
  Future<bool> testChunk({
    required ResumableParameters params,
    CancellationToken? cancellation,
  });

  /// Uploads a single chunk's [bytes].
  ///
  /// Completes normally on a success status. Throws a `ChunkUploadException`
  /// with `isRetryable: true` for transient failures (timeouts, connection
  /// errors, retryable status codes) and `isRetryable: false` for permanent
  /// failures. Throws an `UploadCancelledException` if [cancellation] fires.
  Future<void> sendChunk({
    required ResumableParameters params,
    required Uint8List bytes,
    CancellationToken? cancellation,
  });

  /// Releases any resources held by the transport (e.g. closes the HTTP client).
  Future<void> close();
}
