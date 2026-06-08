/// Resumable, fault-tolerant chunked file uploads for Dart.
///
/// This library speaks the [resumable.js](https://github.com/23/resumable.js)
/// wire protocol so it interoperates with a Laravel
/// [`pion/laravel-chunk-upload`](https://github.com/pionl/laravel-chunk-upload)
/// backend without any server changes.
///
/// Files are read with a memory-efficient sliding window over a
/// `RandomAccessFile`, chunks upload concurrently, transient failures retry
/// with exponential backoff and jitter, and progress can be persisted through a
/// pluggable [UploadStateStore] so uploads resume after the app restarts.
///
/// Start from [UploadClient].
library;

export 'src/cancellation_token.dart';
export 'src/exceptions.dart';
export 'src/filename_sanitizer.dart';
export 'src/identifiers.dart';
export 'src/persistence/in_memory_state_store.dart';
export 'src/persistence/persisted_upload.dart';
export 'src/persistence/upload_state_store.dart';
export 'src/retry_policy.dart';
export 'src/transport/dio_upload_transport.dart';
export 'src/transport/resumable_parameters.dart';
export 'src/transport/upload_transport.dart';
export 'src/upload_client.dart';
export 'src/upload_config.dart';
export 'src/upload_file_info.dart';
export 'src/upload_progress.dart';
export 'src/upload_task.dart';
export 'src/upload_task_state.dart';
