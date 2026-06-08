import 'package:pion_resumable_upload/pion_resumable_upload.dart';
import 'package:test/test.dart';

void main() {
  group('ResumableParameters.toFields', () {
    test('emits the exact resumable.js field names and values', () {
      final params = ResumableParameters(
        chunkNumber: 3,
        totalChunks: 10,
        chunkSize: 1048576,
        currentChunkSize: 500,
        totalSize: 9437184,
        identifier: 'abc123',
        fileName: 'video.mp4',
        relativePath: 'video.mp4',
        type: 'video/mp4',
      );

      expect(params.toFields(), {
        'resumableChunkNumber': '3',
        'resumableTotalChunks': '10',
        'resumableChunkSize': '1048576',
        'resumableCurrentChunkSize': '500',
        'resumableTotalSize': '9437184',
        'resumableType': 'video/mp4',
        'resumableIdentifier': 'abc123',
        'resumableFilename': 'video.mp4',
        'resumableRelativePath': 'video.mp4',
      });
    });

    test('uses an empty string when type is null', () {
      final params = ResumableParameters(
        chunkNumber: 1,
        totalChunks: 1,
        chunkSize: 1024,
        currentChunkSize: 1024,
        totalSize: 1024,
        identifier: 'id',
        fileName: 'a.bin',
        relativePath: 'a.bin',
      );
      expect(params.toFields()['resumableType'], '');
    });

    test('merges extra parameters verbatim', () {
      final params = ResumableParameters(
        chunkNumber: 1,
        totalChunks: 1,
        chunkSize: 1024,
        currentChunkSize: 1024,
        totalSize: 1024,
        identifier: 'id',
        fileName: 'a.bin',
        relativePath: 'a.bin',
        extra: const {'folder_id': '99', 'token': 'xyz'},
      );
      final fields = params.toFields();
      expect(fields['folder_id'], '99');
      expect(fields['token'], 'xyz');
    });
  });
}
