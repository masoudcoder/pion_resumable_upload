import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'chunk.dart';
import 'exceptions.dart';

/// Splits a file into chunks and reads them on demand using a memory-efficient
/// sliding window over a [RandomAccessFile].
///
/// The chunker never loads the whole file into memory; each [readChunk] opens
/// its own file handle, seeks to the chunk offset, reads exactly the chunk
/// length and closes the handle. This keeps the peak memory footprint bounded
/// and makes concurrent reads safe (no shared cursor).
class FileChunker {
  /// Creates a chunker for [file] of [fileSize] bytes.
  ///
  /// When [forceChunkSize] is `false` (the default and the resumable.js
  /// behaviour) the final chunk absorbs the remainder and may be up to almost
  /// twice [chunkSize]. When `true`, every chunk is exactly [chunkSize] except
  /// a small trailing remainder.
  FileChunker({
    required this.file,
    required this.fileSize,
    required this.chunkSize,
    required this.forceChunkSize,
  })  : assert(chunkSize > 0, 'chunkSize must be positive'),
        assert(fileSize >= 0, 'fileSize must be non-negative');

  /// The source file.
  final File file;

  /// The total size of [file] in bytes.
  final int fileSize;

  /// The configured chunk size in bytes.
  final int chunkSize;

  /// Whether to force every non-final chunk to exactly [chunkSize].
  final bool forceChunkSize;

  /// The total number of chunks the file is split into.
  ///
  /// A zero-byte file still produces exactly one (empty) chunk, matching
  /// resumable.js, so the backend can create the final empty file.
  int get totalChunks {
    if (fileSize == 0) {
      return 1;
    }
    if (forceChunkSize) {
      return (fileSize / chunkSize).ceil();
    }
    return math.max(1, fileSize ~/ chunkSize);
  }

  /// Returns the [Chunk] descriptor for the 1-based [number].
  Chunk chunkAt(int number) {
    final total = totalChunks;
    if (number < 1 || number > total) {
      throw ArgumentError.value(
        number,
        'number',
        'must be between 1 and $total',
      );
    }
    final offset = (number - 1) * chunkSize;
    final isLast = number == total;
    // The last chunk absorbs whatever remains; earlier chunks are exactly
    // [chunkSize]. This holds for both the floor() and ceil() branches above.
    final length = isLast ? fileSize - offset : chunkSize;
    return Chunk(
      number: number,
      offset: offset,
      length: length,
      isLast: isLast,
    );
  }

  /// All chunk descriptors, in ascending order.
  List<Chunk> get chunks => [for (var n = 1; n <= totalChunks; n++) chunkAt(n)];

  /// Reads the bytes for [chunk] from disk.
  ///
  /// Opens a fresh read-only handle, seeks to the chunk offset and reads
  /// exactly [Chunk.length] bytes, always closing the handle afterwards.
  Future<Uint8List> readChunk(Chunk chunk) async {
    if (chunk.length == 0) {
      return Uint8List(0);
    }
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      await raf.setPosition(chunk.offset);
      final bytes = await raf.read(chunk.length);
      if (bytes.length != chunk.length) {
        throw FileAccessException(
          'Expected ${chunk.length} bytes for chunk ${chunk.number} but read '
          '${bytes.length}; the file may have been truncated',
          path: file.path,
        );
      }
      return bytes;
    } on FileSystemException catch (e) {
      throw FileAccessException(
        'Failed to read chunk ${chunk.number} from "${file.path}"',
        path: file.path,
        cause: e,
      );
    } finally {
      await raf?.close();
    }
  }
}
