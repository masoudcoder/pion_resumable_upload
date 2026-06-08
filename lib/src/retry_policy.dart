import 'dart:math';

/// Computes the delay before retrying a failed chunk using exponential backoff
/// with jitter.
///
/// The delay for retry attempt `n` (0-based) is:
///
/// ```text
/// delay(n) = min(maxDelay, baseDelay * 2^n) + jitter
/// ```
///
/// where `jitter` is a uniformly random value in `[0, maxJitter]`. The jitter
/// is added *after* the clamp so that, once the exponential term saturates at
/// [maxDelay], many disconnected clients recovering at once do not all retry at
/// exactly the same instant (the "thundering herd" problem).
class RetryPolicy {
  /// Creates a retry policy.
  ///
  /// Pass a seeded [random] in tests to make the jitter deterministic.
  RetryPolicy({
    this.maxAttempts = 5,
    this.baseDelay = const Duration(milliseconds: 1000),
    this.maxDelay = const Duration(seconds: 30),
    this.maxJitter = const Duration(milliseconds: 500),
    Random? random,
  })  : assert(maxAttempts >= 0, 'maxAttempts must be non-negative'),
        _random = random ?? Random();

  /// The maximum number of retry attempts before giving up.
  final int maxAttempts;

  /// The base delay used for the first retry.
  final Duration baseDelay;

  /// The upper bound applied to the exponential term.
  final Duration maxDelay;

  /// The maximum random jitter added on top of the (clamped) exponential delay.
  final Duration maxJitter;

  final Random _random;

  /// Returns the delay to wait before retry [attempt] (0-based).
  Duration delayForAttempt(int attempt) {
    final safeShift = attempt < 0 ? 0 : (attempt > 30 ? 30 : attempt);
    final exponentialMs = baseDelay.inMilliseconds * (1 << safeShift);
    final clampedMs = min(maxDelay.inMilliseconds, exponentialMs);
    final jitterMs = maxJitter.inMilliseconds <= 0
        ? 0
        : _random.nextInt(maxJitter.inMilliseconds + 1);
    return Duration(milliseconds: clampedMs + jitterMs);
  }
}
