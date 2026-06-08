import 'package:meta/meta.dart';

/// An internal description of a single chunk's position within a file.
///
/// This type is not exported from the public API; it is produced by
/// `FileChunker` and consumed by the task engine.
@immutable
class Chunk {
  /// Creates a chunk descriptor.
  const Chunk({
    required this.number,
    required this.offset,
    required this.length,
    required this.isLast,
  });

  /// The 1-based index of this chunk (resumable.js uses 1-based numbering).
  final int number;

  /// The byte offset of this chunk within the source file.
  final int offset;

  /// The length of this chunk in bytes (the final chunk may be larger or
  /// smaller than the configured chunk size depending on `forceChunkSize`).
  final int length;

  /// Whether this is the last chunk of the file.
  final bool isLast;

  @override
  String toString() =>
      'Chunk(number: $number, offset: $offset, length: $length, '
      'isLast: $isLast)';
}
