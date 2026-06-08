import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:pion_resumable_upload/src/file_chunker.dart';
import 'package:test/test.dart';

File _makeFile(Directory dir, String name, int size) {
  final file = File(p.join(dir.path, name));
  file.writeAsBytesSync(
    Uint8List.fromList([for (var i = 0; i < size; i++) i % 256]),
  );
  return file;
}

void main() {
  late Directory tempDir;

  setUp(() => tempDir = Directory.systemTemp.createTempSync('chunker_test'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  group('totalChunks', () {
    test('forceChunkSize=false uses floor and a large final chunk', () {
      final chunker = FileChunker(
        file: _makeFile(tempDir, 'a.bin', 2500),
        fileSize: 2500,
        chunkSize: 1000,
        forceChunkSize: false,
      );
      expect(chunker.totalChunks, 2);
      expect(chunker.chunkAt(1).length, 1000);
      expect(chunker.chunkAt(2).length, 1500); // remainder absorbed
      expect(chunker.chunkAt(2).offset, 1000);
      expect(chunker.chunkAt(2).isLast, isTrue);
    });

    test('forceChunkSize=true uses ceil and a small final chunk', () {
      final chunker = FileChunker(
        file: _makeFile(tempDir, 'b.bin', 2500),
        fileSize: 2500,
        chunkSize: 1000,
        forceChunkSize: true,
      );
      expect(chunker.totalChunks, 3);
      expect(chunker.chunkAt(1).length, 1000);
      expect(chunker.chunkAt(2).length, 1000);
      expect(chunker.chunkAt(3).length, 500);
      expect(chunker.chunkAt(3).offset, 2000);
    });

    test('exact multiple produces no trailing empty chunk', () {
      for (final force in [false, true]) {
        final chunker = FileChunker(
          file: _makeFile(tempDir, 'c$force.bin', 3000),
          fileSize: 3000,
          chunkSize: 1000,
          forceChunkSize: force,
        );
        expect(chunker.totalChunks, 3, reason: 'forceChunkSize=$force');
        expect(chunker.chunkAt(3).length, 1000);
        expect(chunker.chunkAt(3).offset, 2000);
      }
    });

    test('file smaller than chunk size yields one chunk', () {
      final chunker = FileChunker(
        file: _makeFile(tempDir, 'd.bin', 500),
        fileSize: 500,
        chunkSize: 1000,
        forceChunkSize: false,
      );
      expect(chunker.totalChunks, 1);
      expect(chunker.chunkAt(1).length, 500);
      expect(chunker.chunkAt(1).isLast, isTrue);
    });

    test('zero-byte file yields exactly one empty chunk', () {
      final chunker = FileChunker(
        file: _makeFile(tempDir, 'empty.bin', 0),
        fileSize: 0,
        chunkSize: 1000,
        forceChunkSize: false,
      );
      expect(chunker.totalChunks, 1);
      final chunk = chunker.chunkAt(1);
      expect(chunk.length, 0);
      expect(chunk.offset, 0);
      expect(chunk.isLast, isTrue);
    });
  });

  group('chunkAt bounds', () {
    test('rejects numbers outside 1..totalChunks', () {
      final chunker = FileChunker(
        file: _makeFile(tempDir, 'e.bin', 1500),
        fileSize: 1500,
        chunkSize: 1000,
        forceChunkSize: false,
      );
      expect(() => chunker.chunkAt(0), throwsArgumentError);
      expect(() => chunker.chunkAt(2), throwsArgumentError);
    });
  });

  group('readChunk', () {
    test('reads exactly the chunk bytes from disk', () async {
      final file = _makeFile(tempDir, 'f.bin', 2500);
      final all = file.readAsBytesSync();
      final chunker = FileChunker(
        file: file,
        fileSize: 2500,
        chunkSize: 1000,
        forceChunkSize: false,
      );

      final first = await chunker.readChunk(chunker.chunkAt(1));
      final last = await chunker.readChunk(chunker.chunkAt(2));

      expect(first, equals(all.sublist(0, 1000)));
      expect(last, equals(all.sublist(1000, 2500)));
    });

    test('returns empty bytes for a zero-length chunk', () async {
      final file = _makeFile(tempDir, 'g.bin', 0);
      final chunker = FileChunker(
        file: file,
        fileSize: 0,
        chunkSize: 1000,
        forceChunkSize: false,
      );
      final bytes = await chunker.readChunk(chunker.chunkAt(1));
      expect(bytes, isEmpty);
    });
  });
}
