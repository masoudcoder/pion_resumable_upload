import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:pion_resumable_upload/pion_resumable_upload.dart';
import 'package:test/test.dart';

UploadFileInfo _info(String name, int size) => UploadFileInfo(
      fileName: name,
      size: size,
      relativePath: name,
    );

void main() {
  group('resumableJsIdentifierGenerator', () {
    test('joins size and name, stripping non [0-9a-zA-Z_-]', () {
      expect(
        resumableJsIdentifierGenerator(_info('video.mp4', 1000)),
        '1000-videomp4', // the dot is stripped for the identifier
      );
      expect(
        resumableJsIdentifierGenerator(_info('my_file-1.tar.gz', 42)),
        '42-my_file-1targz',
      );
    });

    test('is deterministic', () {
      final a = resumableJsIdentifierGenerator(_info('a.bin', 10));
      final b = resumableJsIdentifierGenerator(_info('a.bin', 10));
      expect(a, b);
    });
  });

  group('defaultIdentifierGenerator', () {
    test('returns the MD5 of the raw identifier', () {
      final info = _info('video.mp4', 1000);
      final expected = md5.convert(utf8.encode('1000-videomp4')).toString();
      expect(defaultIdentifierGenerator(info), expected);
    });

    test('produces a 32-character hex digest', () {
      final id = defaultIdentifierGenerator(_info('x.dat', 7));
      expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    });

    test('different files produce different identifiers', () {
      final a = defaultIdentifierGenerator(_info('a.bin', 10));
      final b = defaultIdentifierGenerator(_info('a.bin', 11));
      final c = defaultIdentifierGenerator(_info('b.bin', 10));
      expect({a, b, c}, hasLength(3));
    });
  });
}
