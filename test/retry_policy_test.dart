import 'dart:math';

import 'package:pion_resumable_upload/pion_resumable_upload.dart';
import 'package:test/test.dart';

void main() {
  group('delayForAttempt (no jitter)', () {
    final policy = RetryPolicy(
      baseDelay: const Duration(milliseconds: 1000),
      maxDelay: const Duration(seconds: 30),
      maxJitter: Duration.zero,
    );

    test('doubles the delay each attempt', () {
      expect(policy.delayForAttempt(0).inMilliseconds, 1000);
      expect(policy.delayForAttempt(1).inMilliseconds, 2000);
      expect(policy.delayForAttempt(2).inMilliseconds, 4000);
      expect(policy.delayForAttempt(3).inMilliseconds, 8000);
      expect(policy.delayForAttempt(4).inMilliseconds, 16000);
    });

    test('clamps to maxDelay', () {
      expect(policy.delayForAttempt(5).inMilliseconds, 30000); // 32000 clamped
      expect(policy.delayForAttempt(10).inMilliseconds, 30000);
      expect(policy.delayForAttempt(50).inMilliseconds, 30000);
    });

    test('treats negative attempts as zero', () {
      expect(policy.delayForAttempt(-1).inMilliseconds, 1000);
    });
  });

  group('delayForAttempt (with jitter)', () {
    test('adds jitter within [0, maxJitter] on top of the clamped delay', () {
      final policy = RetryPolicy(
        baseDelay: const Duration(milliseconds: 1000),
        maxDelay: const Duration(seconds: 30),
        maxJitter: const Duration(milliseconds: 500),
        random: Random(1234),
      );
      for (final attempt in [0, 1, 2, 5, 20]) {
        final base = min(30000, 1000 * (1 << (attempt > 30 ? 30 : attempt)));
        final delay = policy.delayForAttempt(attempt).inMilliseconds;
        expect(delay, greaterThanOrEqualTo(base));
        expect(delay, lessThanOrEqualTo(base + 500));
      }
    });
  });
}
