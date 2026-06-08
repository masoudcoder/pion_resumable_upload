@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:pion_resumable_upload/pion_resumable_upload.dart';
import 'package:test/test.dart';

typedef _Multipart = ({Map<String, String> fields, List<int> fileBytes});

/// A minimal local server that emulates the resumable.js endpoints exposed by
/// the Laravel `pion/laravel-chunk-upload` backend, so the real Dio transport
/// can be exercised end-to-end without a PHP server.
class FakeChunkServer {
  late final HttpServer _server;

  /// Stored chunk bytes, keyed by 1-based chunk number.
  final Map<int, List<int>> received = {};
  int getCount = 0;
  int postCount = 0;

  Uri get uploadUrl =>
      Uri.parse('http://${_server.address.host}:${_server.port}/upload');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.method == 'GET') {
        getCount++;
        final number =
            int.parse(request.uri.queryParameters['resumableChunkNumber']!);
        // 200 => already uploaded (skip); 204 => not present (upload it).
        request.response.statusCode = received.containsKey(number) ? 200 : 204;
      } else {
        postCount++;
        final parsed = await _parseMultipart(request);
        final number = int.parse(parsed.fields['resumableChunkNumber']!);
        received[number] = parsed.fileBytes;
        request.response.statusCode = 200;
      }
    } catch (_) {
      request.response.statusCode = 500;
    } finally {
      await request.response.close();
    }
  }

  Future<_Multipart> _parseMultipart(HttpRequest request) async {
    final boundary = request.headers.contentType!.parameters['boundary']!;
    final fields = <String, String>{};
    var fileBytes = <int>[];
    await for (final part in MimeMultipartTransformer(boundary).bind(request)) {
      final disposition = part.headers['content-disposition'] ?? '';
      final name =
          RegExp(r'name="([^"]*)"').firstMatch(disposition)?.group(1) ?? '';
      final isFile = disposition.contains('filename=');
      final bytes = <int>[];
      await for (final data in part) {
        bytes.addAll(data);
      }
      if (isFile) {
        fileBytes = bytes;
      } else {
        fields[name] = utf8.decode(bytes);
      }
    }
    return (fields: fields, fileBytes: fileBytes);
  }
}

void main() {
  late Directory tempDir;
  late FakeChunkServer server;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('integration_test');
    server = FakeChunkServer();
    await server.start();
  });

  tearDown(() async {
    await server.stop();
    tempDir.deleteSync(recursive: true);
  });

  File makeFile(int size) {
    final file = File(p.join(tempDir.path, 'video.bin'));
    file.writeAsBytesSync(
      Uint8List.fromList([for (var i = 0; i < size; i++) (i * 7) % 256]),
    );
    return file;
  }

  test('uploads end-to-end and the server reconstructs the exact bytes',
      () async {
    final original = makeFile(2500).readAsBytesSync();
    final client = UploadClient(
      config: UploadConfig(uploadUrl: server.uploadUrl, chunkSize: 1000),
    );
    final task = client.createTask(File(p.join(tempDir.path, 'video.bin')));

    await task.start();
    await client.close();

    expect(task.state, UploadTaskState.completed);
    expect(task.totalChunks, 2);

    final assembled = <int>[];
    for (var n = 1; n <= task.totalChunks; n++) {
      assembled.addAll(server.received[n]!);
    }
    expect(Uint8List.fromList(assembled), equals(original));
  });

  test('a second run skips chunks already present (testChunks)', () async {
    makeFile(3000);
    final cfg = UploadConfig(uploadUrl: server.uploadUrl, chunkSize: 1000);

    final first = UploadClient(config: cfg);
    await first.createTask(File(p.join(tempDir.path, 'video.bin'))).start();
    await first.close();
    final postsAfterFirst = server.postCount;
    expect(postsAfterFirst, 3);

    // A fresh client (fresh in-memory store) re-tests every chunk; the server
    // already has them all, so no new POSTs are made.
    final second = UploadClient(config: cfg);
    final task = second.createTask(File(p.join(tempDir.path, 'video.bin')));
    await task.start();
    await second.close();

    expect(task.state, UploadTaskState.completed);
    expect(server.postCount, postsAfterFirst); // nothing re-uploaded
  });
}
