/// The lifecycle state of an [UploadTask].
///
/// {@template upload_task_state}
/// A task starts [idle], transitions to [uploading] when started, and ends in
/// one of the terminal states [completed], [cancelled] or [failed]. It can also
/// be temporarily [paused] and later resumed.
/// {@endtemplate}
enum UploadTaskState {
  /// The task has been created but not started yet.
  idle,

  /// The task is actively testing and uploading chunks.
  uploading,

  /// The task has been paused; in-flight chunks have settled and no new chunks
  /// are being scheduled. It can be resumed.
  paused,

  /// All chunks were accepted by the server. Terminal.
  completed,

  /// The task was cancelled by the caller. Terminal.
  cancelled,

  /// The task stopped because of an unrecoverable error. Terminal.
  failed;

  /// Whether this is a terminal state (no further transitions occur).
  bool get isTerminal =>
      this == completed || this == cancelled || this == failed;

  /// Whether the task is currently active (uploading).
  bool get isActive => this == uploading;
}
