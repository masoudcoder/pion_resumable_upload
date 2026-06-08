import 'package:meta/meta.dart';

import 'upload_task_state.dart';

/// An immutable snapshot of an upload's progress.
///
/// The current [state] is carried inside the snapshot so a UI can drive itself
/// from a single subscription to `UploadTask.progress` without separately
/// racing against `UploadTask.state`.
@immutable
class UploadProgress {
  /// Creates a progress snapshot.
  const UploadProgress({
    required this.uploadedBytes,
    required this.totalBytes,
    required this.completedChunks,
    required this.totalChunks,
    required this.state,
  });

  /// The number of bytes confirmed as stored on the server.
  final int uploadedBytes;

  /// The total size of the file in bytes.
  final int totalBytes;

  /// The number of chunks confirmed as stored on the server.
  final int completedChunks;

  /// The total number of chunks the file is split into.
  final int totalChunks;

  /// The state of the task at the time of this snapshot.
  final UploadTaskState state;

  /// Upload completion as a fraction in `[0.0, 1.0]`.
  ///
  /// For a zero-byte file this is `1.0` once [state] is
  /// [UploadTaskState.completed] and `0.0` otherwise.
  double get fraction {
    if (totalBytes == 0) {
      return state == UploadTaskState.completed ? 1.0 : 0.0;
    }
    final value = uploadedBytes / totalBytes;
    return value.clamp(0.0, 1.0);
  }

  /// Upload completion as a percentage in `[0, 100]`.
  double get percentage => fraction * 100;

  @override
  bool operator ==(Object other) =>
      other is UploadProgress &&
      other.uploadedBytes == uploadedBytes &&
      other.totalBytes == totalBytes &&
      other.completedChunks == completedChunks &&
      other.totalChunks == totalChunks &&
      other.state == state;

  @override
  int get hashCode => Object.hash(
        uploadedBytes,
        totalBytes,
        completedChunks,
        totalChunks,
        state,
      );

  @override
  String toString() => 'UploadProgress(${percentage.toStringAsFixed(1)}%, '
      '$completedChunks/$totalChunks chunks, state: ${state.name})';
}
