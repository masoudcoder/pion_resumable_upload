import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math';

import 'cancellation_token.dart';
import 'chunk.dart';
import 'exceptions.dart';
import 'file_chunker.dart';
import 'persistence/persisted_upload.dart';
import 'persistence/upload_state_store.dart';
import 'retry_policy.dart';
import 'transport/resumable_parameters.dart';
import 'transport/upload_transport.dart';
import 'upload_config.dart';
import 'upload_file_info.dart';
import 'upload_progress.dart';
import 'upload_task_state.dart';

enum _StopReason { none, paused, cancelled }

/// A single resumable upload of one file.
///
/// Create tasks with `UploadClient.createTask`. Drive the upload with [start],
/// [pause], [resume] and [cancel], and observe it through [progress] / [state].
///
/// [start] (and [resume]) return a future that completes when the upload
/// finishes successfully, and completes with an error if it fails or is
/// cancelled. Pausing does not settle that future — resuming continues toward
/// the terminal state.
class UploadTask {
  /// Creates a task. Prefer `UploadClient.createTask`, which derives
  /// [fileInfo] and [identifier] for you. The constructor is exposed mainly so
  /// the engine can be driven directly in tests with a fake [transport]/[store].
  UploadTask({
    required File file,
    required UploadConfig config,
    required UploadTransport transport,
    required UploadStateStore store,
    required UploadFileInfo fileInfo,
    required String identifier,
    Random? random,
  })  : _file = file,
        _config = config,
        _transport = transport,
        _store = store,
        _fileInfo = fileInfo,
        _identifier = identifier,
        _chunker = FileChunker(
          file: file,
          fileSize: fileInfo.size,
          chunkSize: config.chunkSize,
          forceChunkSize: config.forceChunkSize,
        ),
        _retryPolicy = config.buildRetryPolicy(random: random);

  final File _file;
  final UploadConfig _config;
  final UploadTransport _transport;
  final UploadStateStore _store;
  final UploadFileInfo _fileInfo;
  final String _identifier;
  final FileChunker _chunker;
  final RetryPolicy _retryPolicy;

  final StreamController<UploadProgress> _progressController =
      StreamController<UploadProgress>.broadcast();
  final Set<int> _completedChunks = <int>{};

  int _uploadedBytes = 0;
  UploadTaskState _state = UploadTaskState.idle;
  _StopReason _stopReason = _StopReason.none;
  CancellationToken? _cancellation;
  Completer<void>? _done;
  bool _reconciled = false;
  Object? _failure;
  StackTrace? _failureStack;
  Future<void> _storeWrites = Future<void>.value();

  /// The deterministic `resumableIdentifier` for this upload.
  String get identifier => _identifier;

  /// The current lifecycle state.
  UploadTaskState get state => _state;

  /// The total number of chunks this file is split into.
  int get totalChunks => _chunker.totalChunks;

  /// A broadcast stream of progress snapshots.
  ///
  /// Each new subscription immediately receives the current snapshot, then all
  /// subsequent updates, so a freshly-attached UI is never left blank.
  Stream<UploadProgress> get progress async* {
    yield _snapshot();
    yield* _progressController.stream;
  }

  /// Starts (or restarts after a failure) the upload.
  ///
  /// Returns a future that completes on success and completes with an error on
  /// failure or cancellation. Calling [start] while already uploading returns
  /// the in-flight future. Throws [StateError] if the task was cancelled.
  Future<void> start() {
    switch (_state) {
      case UploadTaskState.uploading:
        return _done?.future ?? Future<void>.value();
      case UploadTaskState.completed:
        return Future<void>.value();
      case UploadTaskState.cancelled:
        throw StateError('Cannot start a cancelled upload task');
      case UploadTaskState.idle:
      case UploadTaskState.paused:
      case UploadTaskState.failed:
        _done ??= Completer<void>();
        unawaited(_drive());
        return _done!.future;
    }
  }

  /// Resumes a paused (or failed) upload. Equivalent to [start].
  Future<void> resume() => start();

  /// Pauses an active upload: stops scheduling new chunks and aborts in-flight
  /// requests and retry backoff. No-op unless currently uploading.
  void pause() {
    if (_state != UploadTaskState.uploading) {
      return;
    }
    _stopReason = _StopReason.paused;
    _cancellation?.cancel();
  }

  /// Cancels the upload. Aborts in-flight requests and settles the [start]
  /// future with an [UploadCancelledException]. No-op once terminal.
  void cancel() {
    if (_state.isTerminal) {
      return;
    }
    _stopReason = _StopReason.cancelled;
    _cancellation?.cancel();
    if (_state == UploadTaskState.idle) {
      _setState(UploadTaskState.cancelled);
      _emit();
      _completeError(const UploadCancelledException());
      _closeProgress();
    }
  }

  Future<void> _drive() async {
    _setState(UploadTaskState.uploading);
    _stopReason = _StopReason.none;
    _failure = null;
    _failureStack = null;
    _cancellation = CancellationToken();
    try {
      if (!_reconciled) {
        await _reconcile();
        _reconciled = true;
      }
      _emit();
      await _uploadPendingChunks();
    } catch (error, stack) {
      _failure ??= error;
      _failureStack ??= stack;
    }
    await _finishRun();
  }

  Future<void> _uploadPendingChunks() async {
    final pending = Queue<int>.from([
      for (var n = 1; n <= _chunker.totalChunks; n++)
        if (!_completedChunks.contains(n)) n,
    ]);
    if (pending.isEmpty) {
      return;
    }
    final workerCount = min(_config.simultaneousUploads, pending.length);
    final workers = [
      for (var i = 0; i < workerCount; i++) _worker(pending),
    ];
    await Future.wait(workers);
  }

  Future<void> _worker(Queue<int> pending) async {
    while (true) {
      if (_stopReason != _StopReason.none || _failure != null) {
        return;
      }
      if (pending.isEmpty) {
        return;
      }
      final number = pending.removeFirst();
      try {
        await _processChunk(number);
      } on UploadCancelledException {
        return;
      } catch (error, stack) {
        _failure ??= error;
        _failureStack ??= stack;
        // Abort sibling workers' in-flight requests and backoff.
        _cancellation?.cancel();
        return;
      }
    }
  }

  Future<void> _processChunk(int number) async {
    final chunk = _chunker.chunkAt(number);
    final params = _buildParameters(chunk);
    var attempt = 0;
    while (true) {
      _throwIfStopped();
      try {
        if (_config.testChunks) {
          final exists = await _transport.testChunk(
            params: params,
            cancellation: _cancellation,
          );
          if (exists) {
            await _acknowledge(number, chunk.length);
            return;
          }
        }
        final bytes = await _chunker.readChunk(chunk);
        _throwIfStopped();
        await _transport.sendChunk(
          params: params,
          bytes: bytes,
          cancellation: _cancellation,
        );
        await _acknowledge(number, chunk.length);
        return;
      } on UploadCancelledException {
        rethrow;
      } on ChunkUploadException catch (error) {
        if (!error.isRetryable) {
          rethrow;
        }
        if (attempt >= _config.maxChunkRetries) {
          throw MaxRetriesExceededException(
            chunkNumber: number,
            attempts: attempt,
            cause: error,
          );
        }
        await _backoff(attempt);
        attempt++;
      }
    }
  }

  Future<void> _backoff(int attempt) async {
    final cancellation = _cancellation;
    if (cancellation == null || cancellation.isCancelled) {
      throw const UploadCancelledException();
    }
    final delay = _retryPolicy.delayForAttempt(attempt);
    await Future.any<void>([
      Future<void>.delayed(delay),
      cancellation.whenCancelled,
    ]);
    if (cancellation.isCancelled) {
      throw const UploadCancelledException();
    }
  }

  Future<void> _acknowledge(int number, int length) async {
    if (_completedChunks.add(number)) {
      _uploadedBytes += length;
    }
    // Serialize and best-effort persist (a failing store must not fail upload).
    _storeWrites = _storeWrites.then((_) async {
      try {
        await _store.markChunkComplete(_identifier, number);
      } catch (_) {
        // Persistence is best-effort.
      }
    });
    await _storeWrites;
    _emit();
  }

  Future<void> _reconcile() async {
    final stat = await _file.stat();
    if (stat.type == FileSystemEntityType.notFound) {
      throw FileAccessException('Source file not found', path: _file.path);
    }
    if (stat.size != _fileInfo.size) {
      throw FileChangedException(
        'File size changed from ${_fileInfo.size} to ${stat.size} since the '
        'task was created',
        path: _file.path,
      );
    }
    final expectedMtime = _fileInfo.lastModified;
    if (expectedMtime != null && stat.modified != expectedMtime) {
      throw FileChangedException(
        'File modification time changed since the task was created',
        path: _file.path,
      );
    }

    PersistedUpload? persisted;
    try {
      persisted = await _store.load(_identifier);
    } catch (_) {
      persisted = null;
    }

    if (persisted != null &&
        (persisted.fileSize != _fileInfo.size ||
            persisted.chunkSize != _config.chunkSize)) {
      // The file or chunking config changed; the old record is stale.
      try {
        await _store.delete(_identifier);
      } catch (_) {}
      persisted = null;
    }

    if (persisted != null && !_config.testChunks) {
      // Without the GET pre-flight, trust the persisted set to skip chunks.
      _completedChunks
        ..clear()
        ..addAll(
          persisted.completedChunks
              .where((n) => n >= 1 && n <= _chunker.totalChunks),
        );
    }
    // With testChunks enabled we deliberately do not pre-trust persisted
    // chunks: every chunk is GET-tested, so chunks purged by the backend's
    // cleanup cron are detected and re-uploaded automatically.

    _uploadedBytes = _completedChunks.fold(
      0,
      (sum, n) => sum + _chunker.chunkAt(n).length,
    );

    try {
      await _store.save(
        PersistedUpload(
          identifier: _identifier,
          filePath: _file.path,
          fileSize: _fileInfo.size,
          chunkSize: _config.chunkSize,
          totalChunks: _chunker.totalChunks,
          completedChunks: {..._completedChunks},
          lastModifiedMs: _fileInfo.lastModified?.millisecondsSinceEpoch,
        ),
      );
    } catch (_) {}
  }

  ResumableParameters _buildParameters(Chunk chunk) => ResumableParameters(
        chunkNumber: chunk.number,
        totalChunks: _chunker.totalChunks,
        chunkSize: _config.chunkSize,
        currentChunkSize: chunk.length,
        totalSize: _fileInfo.size,
        identifier: _identifier,
        fileName: _fileInfo.fileName,
        relativePath: _fileInfo.relativePath,
        type: _fileInfo.mimeType,
        extra: _config.extraParameters,
      );

  Future<void> _finishRun() async {
    if (_stopReason == _StopReason.cancelled) {
      _setState(UploadTaskState.cancelled);
      _emit();
      _completeError(const UploadCancelledException());
      _closeProgress();
      return;
    }
    if (_failure != null) {
      final error = _failure!;
      final stack = _failureStack;
      _setState(UploadTaskState.failed);
      _emit();
      _completeError(error, stack);
      // Keep the progress stream open: the task can be restarted via start().
      return;
    }
    if (_stopReason == _StopReason.paused) {
      _setState(UploadTaskState.paused);
      _emit();
      // Leave _done pending; resume() continues toward a terminal state.
      return;
    }
    try {
      await _store.delete(_identifier);
    } catch (_) {}
    _setState(UploadTaskState.completed);
    _emit();
    _completeSuccess();
    _closeProgress();
  }

  void _throwIfStopped() {
    if (_stopReason != _StopReason.none) {
      throw const UploadCancelledException();
    }
  }

  void _setState(UploadTaskState state) => _state = state;

  UploadProgress _snapshot() => UploadProgress(
        uploadedBytes: _uploadedBytes,
        totalBytes: _fileInfo.size,
        completedChunks: _completedChunks.length,
        totalChunks: _chunker.totalChunks,
        state: _state,
      );

  void _emit() {
    if (!_progressController.isClosed) {
      _progressController.add(_snapshot());
    }
  }

  void _completeSuccess() {
    final done = _done;
    _done = null;
    done?.complete();
  }

  void _completeError(Object error, [StackTrace? stack]) {
    final done = _done;
    _done = null;
    done?.completeError(error, stack);
  }

  void _closeProgress() {
    if (!_progressController.isClosed) {
      unawaited(_progressController.close());
    }
  }
}
