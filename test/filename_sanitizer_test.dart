import 'package:pion_resumable_upload/pion_resumable_upload.dart';
import 'package:test/test.dart';

final _safe = RegExp(r'^[A-Za-z0-9._-]+$');

void main() {
  group('defaultFilenameSanitizer', () {
    test('replaces spaces and unsafe characters with underscores', () {
      expect(defaultFilenameSanitizer('my video.mp4'), 'my_video.mp4');
      expect(defaultFilenameSanitizer('a/b\\c:d.txt'), 'a_b_c_d.txt');
    });

    test('produces only safe characters for a Persian name', () {
      final result = defaultFilenameSanitizer('گزارش نهایی.pdf');
      expect(result, matches(_safe));
      expect(result, endsWith('.pdf'));
    });

    test('never returns an empty string', () {
      expect(defaultFilenameSanitizer(''), '_');
      expect(defaultFilenameSanitizer('﷽'), isNotEmpty);
    });
  });

  group('sanitizeFilename truncation', () {
    test('truncates to the max length, preserving the extension', () {
      final longName = '${'a' * 200}.txt';
      final result = sanitizeFilename(longName, maxLength: 100);
      expect(result.length, lessThanOrEqualTo(100));
      expect(result, endsWith('.txt'));
    });

    test('leaves short names unchanged', () {
      expect(sanitizeFilename('short.txt', maxLength: 100), 'short.txt');
    });

    test('truncates extensionless names', () {
      final result = sanitizeFilename('b' * 150, maxLength: 100);
      expect(result.length, 100);
    });
  });
}
