import 'dart:async';

/// A lightweight, transport-agnostic cancellation signal.
///
/// The task engine creates one token per run and passes it to the
/// [transport](UploadTransport). When the token is [cancel]led, in-flight
/// requests should abort and any pending retry backoff should be interrupted.
///
/// A [DioUploadTransport] maps this token onto a Dio `CancelToken`; custom
/// transports can listen to [whenCancelled] or poll [isCancelled].
class CancellationToken {
  final Completer<void> _completer = Completer<void>();

  /// Whether [cancel] has been called.
  bool get isCancelled => _completer.isCompleted;

  /// A future that completes when the token is cancelled.
  ///
  /// Never completes with an error, so it is safe to use in
  /// `Future.any([...])` races without an error handler.
  Future<void> get whenCancelled => _completer.future;

  /// Requests cancellation. Idempotent — subsequent calls are no-ops.
  void cancel() {
    if (!_completer.isCompleted) {
      _completer.complete();
    }
  }
}
