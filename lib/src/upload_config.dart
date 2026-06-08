import 'dart:math';

import 'package:meta/meta.dart';

import 'filename_sanitizer.dart';
import 'identifiers.dart';
import 'retry_policy.dart';

/// Builds the dynamic headers (e.g. a fresh `Authorization` bearer token) sent
/// with each request. Invoked per request so expiring tokens can be refreshed
/// during a long upload.
typedef AuthHeaderProvider = Future<Map<String, String>> Function();

/// Immutable configuration for an [UploadClient].
///
/// All values have sensible defaults that match the resumable.js protocol, so
/// the minimal configuration is just an [uploadUrl].
@immutable
class UploadConfig {
  /// Creates an upload configuration.
  const UploadConfig({
    required this.uploadUrl,
    this.chunkSize = 1048576,
    this.forceChunkSize = false,
    this.simultaneousUploads = 3,
    this.testChunks = true,
    this.uploadMethod = 'POST',
    this.fileParameterName = 'file',
    this.maxChunkRetries = 5,
    this.baseRetryDelay = const Duration(milliseconds: 1000),
    this.maxRetryDelay = const Duration(seconds: 30),
    this.maxRetryJitter = const Duration(milliseconds: 500),
    this.headers = const {},
    this.authHeaderProvider,
    this.extraParameters = const {},
    this.successStatuses = const [200, 201, 202],
    this.permanentErrorStatuses = const [400, 404, 415, 500, 501],
    this.identifierGenerator,
    this.filenameSanitizer,
    this.connectTimeout,
    this.sendTimeout,
    this.receiveTimeout,
  })  : assert(chunkSize > 0, 'chunkSize must be positive'),
        assert(
          simultaneousUploads > 0,
          'simultaneousUploads must be positive',
        ),
        assert(maxChunkRetries >= 0, 'maxChunkRetries must be non-negative');

  /// The endpoint that receives both the `GET` pre-flight and the chunk `POST`.
  final Uri uploadUrl;

  /// The target size of each chunk in bytes. Defaults to 1 MiB (`1048576`),
  /// the resumable.js default and a value safe for most PHP `post_max_size`
  /// limits.
  final int chunkSize;

  /// When `false` (default), the final chunk absorbs the remainder and may be
  /// larger than [chunkSize]; when `true`, every chunk is exactly [chunkSize]
  /// except a small trailing remainder.
  final bool forceChunkSize;

  /// The maximum number of chunks uploaded concurrently. Defaults to `3`.
  final int simultaneousUploads;

  /// Whether to send the lightweight `GET` pre-flight before each chunk to skip
  /// chunks already on the server. Defaults to `true`.
  final bool testChunks;

  /// The HTTP method used to upload chunks (`POST`, `PUT` or `PATCH`).
  final String uploadMethod;

  /// The multipart field name for the binary chunk. Defaults to `file`.
  final String fileParameterName;

  /// The maximum number of retry attempts per chunk. Defaults to `5`.
  final int maxChunkRetries;

  /// The base delay for the first retry. Defaults to 1 second.
  final Duration baseRetryDelay;

  /// The upper bound on the exponential backoff delay. Defaults to 30 seconds.
  final Duration maxRetryDelay;

  /// The maximum random jitter added to each backoff delay. Defaults to 500 ms.
  final Duration maxRetryJitter;

  /// Static headers sent with every request (merged with [authHeaderProvider]).
  final Map<String, String> headers;

  /// Optional provider of dynamic headers, invoked per request so an expiring
  /// bearer token can be refreshed mid-upload. Values returned here override
  /// [headers] on key collisions.
  final AuthHeaderProvider? authHeaderProvider;

  /// Extra fields appended to every `GET`/`POST` (e.g. a folder id).
  final Map<String, String> extraParameters;

  /// HTTP status codes treated as "chunk accepted / already present".
  /// Defaults to `[200, 201, 202]`.
  final List<int> successStatuses;

  /// HTTP status codes treated as permanent (non-retryable) chunk failures.
  /// Defaults to `[400, 404, 415, 500, 501]`, matching resumable.js.
  final List<int> permanentErrorStatuses;

  /// Strategy for deriving `resumableIdentifier`. Defaults to
  /// [defaultIdentifierGenerator] (MD5).
  final IdentifierGenerator? identifierGenerator;

  /// Strategy for sanitizing the file name. Defaults to
  /// [defaultFilenameSanitizer].
  final FilenameSanitizer? filenameSanitizer;

  /// Optional Dio connect timeout.
  final Duration? connectTimeout;

  /// Optional Dio send timeout.
  final Duration? sendTimeout;

  /// Optional Dio receive timeout.
  final Duration? receiveTimeout;

  /// Builds a [RetryPolicy] from this configuration. Pass a seeded [random] in
  /// tests for deterministic jitter.
  RetryPolicy buildRetryPolicy({Random? random}) => RetryPolicy(
        maxAttempts: maxChunkRetries,
        baseDelay: baseRetryDelay,
        maxDelay: maxRetryDelay,
        maxJitter: maxRetryJitter,
        random: random,
      );
}
