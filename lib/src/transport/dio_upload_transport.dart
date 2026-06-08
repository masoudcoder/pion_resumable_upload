import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../cancellation_token.dart';
import '../exceptions.dart';
import '../upload_config.dart';
import 'resumable_parameters.dart';
import 'upload_transport.dart';

/// The default [UploadTransport], built on the Dio HTTP client.
///
/// Serializes [ResumableParameters] as query parameters for the `GET`
/// pre-flight and as multipart form fields for the chunk upload, maps a
/// [CancellationToken] onto a Dio `CancelToken`, and classifies responses into
/// success / retryable / permanent failures based on
/// [UploadConfig.successStatuses] and [UploadConfig.permanentErrorStatuses].
class DioUploadTransport implements UploadTransport {
  /// Creates a transport for [config], optionally with a custom [dio] instance
  /// (useful for adding interceptors or for testing).
  DioUploadTransport({required this.config, Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: config.connectTimeout,
                sendTimeout: config.sendTimeout,
                receiveTimeout: config.receiveTimeout,
              ),
            );

  /// The configuration used to build requests.
  final UploadConfig config;

  final Dio _dio;

  @override
  Future<bool> testChunk({
    required ResumableParameters params,
    CancellationToken? cancellation,
  }) async {
    _throwIfCancelled(cancellation);
    final cancelToken = _linkCancellation(cancellation);
    final uri = config.uploadUrl.replace(
      queryParameters: {
        ...config.uploadUrl.queryParameters,
        ...params.toFields(),
      },
    );
    try {
      final response = await _dio.requestUri<dynamic>(
        uri,
        options: Options(
          method: 'GET',
          headers: await _buildHeaders(),
          validateStatus: (_) => true,
        ),
        cancelToken: cancelToken,
      );
      return config.successStatuses.contains(response.statusCode ?? 0);
    } on DioException catch (e) {
      if (_isCancellation(e, cancellation)) {
        throw const UploadCancelledException();
      }
      // The pre-flight could not be completed; treat the chunk as missing and
      // let the upload phase (with its own retry/backoff) handle the network.
      return false;
    }
  }

  @override
  Future<void> sendChunk({
    required ResumableParameters params,
    required Uint8List bytes,
    CancellationToken? cancellation,
  }) async {
    _throwIfCancelled(cancellation);
    final cancelToken = _linkCancellation(cancellation);
    final formData = FormData.fromMap({
      ...params.toFields(),
      config.fileParameterName: MultipartFile.fromBytes(
        bytes,
        filename: params.fileName,
        contentType: _mediaType(params.type),
      ),
    });
    try {
      final response = await _dio.requestUri<dynamic>(
        config.uploadUrl,
        data: formData,
        options: Options(
          method: config.uploadMethod,
          headers: await _buildHeaders(),
          validateStatus: (_) => true,
        ),
        cancelToken: cancelToken,
      );
      final status = response.statusCode ?? 0;
      if (config.successStatuses.contains(status)) {
        return;
      }
      final permanent = config.permanentErrorStatuses.contains(status);
      throw ChunkUploadException(
        'Chunk ${params.chunkNumber} upload failed with HTTP $status',
        chunkNumber: params.chunkNumber,
        statusCode: status,
        isRetryable: !permanent,
      );
    } on DioException catch (e) {
      if (_isCancellation(e, cancellation)) {
        throw const UploadCancelledException();
      }
      throw ChunkUploadException(
        'Network error uploading chunk ${params.chunkNumber}: ${e.message}',
        chunkNumber: params.chunkNumber,
        isRetryable: true,
        cause: e,
      );
    }
  }

  @override
  Future<void> close() async {
    _dio.close(force: true);
  }

  Future<Map<String, String>> _buildHeaders() async {
    final headers = <String, String>{...config.headers};
    final provider = config.authHeaderProvider;
    if (provider != null) {
      headers.addAll(await provider());
    }
    return headers;
  }

  CancelToken _linkCancellation(CancellationToken? cancellation) {
    final cancelToken = CancelToken();
    final whenCancelled = cancellation?.whenCancelled;
    if (whenCancelled != null) {
      unawaited(whenCancelled.then((_) {
        if (!cancelToken.isCancelled) {
          cancelToken.cancel();
        }
      }));
    }
    return cancelToken;
  }

  void _throwIfCancelled(CancellationToken? cancellation) {
    if (cancellation?.isCancelled ?? false) {
      throw const UploadCancelledException();
    }
  }

  bool _isCancellation(DioException e, CancellationToken? cancellation) =>
      CancelToken.isCancel(e) || (cancellation?.isCancelled ?? false);

  DioMediaType? _mediaType(String? type) {
    if (type == null || type.isEmpty) {
      return null;
    }
    try {
      return DioMediaType.parse(type);
    } catch (_) {
      return null;
    }
  }
}
