import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:pion_resumable_upload/pion_resumable_upload.dart';
import 'package:test/test.dart';

/// A fake [UploadTransport] that records calls and can inject failures, with an
/// optional artificial delay to exercise concurrency / pause / cancel timing.
class FakeTransport implements UploadTransport {
  FakeTransport({this.delay = Duration.zero});

  final Duration delay;

  /// Chunk numbers the "server" already has (testChunk returns true for these).
  final Set<int> existing = {};

  /// Chunk numbers successfully uploaded, in order.
  final List<int> sent = [];

  /// Chunk numbers that were GET-tested.
  final List<int> tested = [];

  int maxConcurrent = 0;
  int _current = 0;
  bool closed = false;

  // Failure injection.
  int? failChunk;
  int failTimes = 0;
  bool fatal = false;
  final Map<int, int> _failCounts = {};

  @override
  Future<bool> testChunk({
    required ResumableParameters params,
    CancellationToken? cancellation,
  }) async {
    tested.add(params.chunkNumber);
    if (cancellation?.isCancelled ?? false) {
      throw const UploadCancelledException();
    }
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    return existing.contains(params.chunkNumber);
  }

  @override
  Future<void> sendChunk({
    required ResumableParameters params,
    required Uint8List bytes,
    CancellationToken? cancellation,
  }) async {
    _current++;
    if (_current > maxConcurrent) {
      maxConcurrent = _current;
    }
    try {
      if (cancellation?.isCancelled ?? false) {
        throw const UploadCancelledException();
      }
      if (delay > Duration.zero) {
        await Future<void>.delayed(delay);
      }
      if (cancellation?.isCancelled ?? false) {
        throw const UploadCancelledException();
      }
      final n = params.chunkNumber;
      if (failChunk == n && (_failCounts[n] ?? 0) < failTimes) {
        _failCounts[n] = (_failCounts[n] ?? 0) + 1;
        throw ChunkUploadException(
          'injected failure on chunk $n',
          chunkNumber: n,
          statusCode: fatal ? 400 : 503,
          isRetryable: !fatal,
        );
      }
      sent.add(n);
      existing.add(n);
    } finally {
      _current--;
    }
  }

  @override
  Future<void> close() async => closed = true;
}

void main() {
  late Directory tempDir;

  setUp(() => tempDir = Directory.systemTemp.createTempSync('task_test'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  File makeFile(int size, [String name = 'data.bin']) {
    final file = File(p.join(tempDir.path, name));
    file.writeAsBytesSync(
      Uint8List.fromList([for (var i = 0; i < size; i++) i % 256]),
    );
    return file;
  }

  UploadConfig config({
    bool testChunks = true,
    int simultaneousUploads = 3,
    int chunkSize = 1000,
    int maxChunkRetries = 5,
  }) =>
      UploadConfig(
        uploadUrl: Uri.parse('https://example.com/upload'),
        chunkSize: chunkSize,
        testChunks: testChunks,
        simultaneousUploads: simultaneousUploads,
        maxChunkRetries: maxChunkRetries,
        baseRetryDelay: const Duration(milliseconds: 1),
        maxRetryDelay: const Duration(milliseconds: 4),
        maxRetryJitter: Duration.zero,
      );

  test('uploads all chunks and completes', () async {
    final fake = FakeTransport();
    final client = UploadClient(config: config(), transport: fake);
    final task = client.createTask(makeFile(3000));

    await task.start();

    expect(task.state, UploadTaskState.completed);
    expect(fake.sent.toSet(), {1, 2, 3});
    expect(task.totalChunks, 3);
  });

  test('skips chunks already present on the server', () async {
    final fake = FakeTransport()..existing.add(2);
    final client = UploadClient(config: config(), transport: fake);
    final task = client.createTask(makeFile(3000));

    final progress = <UploadProgress>[];
    task.progress.listen(progress.add);

    await task.start();

    expect(fake.sent.toSet(), {1, 3}); // chunk 2 skipped
    expect(fake.tested.toSet(), {1, 2, 3});
    expect(task.state, UploadTaskState.completed);
    expect(progress.last.fraction, 1.0); // all bytes accounted for
  });

  test('retries a transient failure and then succeeds', () async {
    final fake = FakeTransport()
      ..failChunk = 2
      ..failTimes = 2;
    final client = UploadClient(
      config: config(testChunks: false, simultaneousUploads: 1),
      transport: fake,
    );
    final task = client.createTask(makeFile(3000));

    await task.start();

    expect(task.state, UploadTaskState.completed);
    expect(fake.sent.toSet(), {1, 2, 3});
  });

  test('fails permanently on a non-retryable error', () async {
    final fake = FakeTransport()
      ..failChunk = 2
      ..failTimes = 99
      ..fatal = true;
    final client = UploadClient(
      config: config(testChunks: false, simultaneousUploads: 1),
      transport: fake,
    );
    final task = client.createTask(makeFile(3000));

    await expectLater(task.start(), throwsA(isA<ChunkUploadException>()));
    expect(task.state, UploadTaskState.failed);
  });

  test('gives up after exhausting retries', () async {
    final fake = FakeTransport()
      ..failChunk = 1
      ..failTimes = 99;
    final client = UploadClient(
      config: config(
        testChunks: false,
        simultaneousUploads: 1,
        maxChunkRetries: 2,
      ),
      transport: fake,
    );
    final task = client.createTask(makeFile(2000));

    await expectLater(
      task.start(),
      throwsA(isA<MaxRetriesExceededException>()),
    );
    expect(task.state, UploadTaskState.failed);
  });

  test('cancel aborts an in-flight upload', () async {
    final fake = FakeTransport(delay: const Duration(milliseconds: 30));
    final client = UploadClient(
      config: config(testChunks: false, simultaneousUploads: 1),
      transport: fake,
    );
    final task = client.createTask(makeFile(6000));

    final started = task.start();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    task.cancel();

    await expectLater(started, throwsA(isA<UploadCancelledException>()));
    expect(task.state, UploadTaskState.cancelled);
    expect(fake.sent.length, lessThan(6));
  });

  test('respects the concurrency limit', () async {
    final fake = FakeTransport(delay: const Duration(milliseconds: 15));
    final client = UploadClient(
      config: config(testChunks: false, simultaneousUploads: 2),
      transport: fake,
    );
    final task = client.createTask(makeFile(6000));

    await task.start();

    expect(task.state, UploadTaskState.completed);
    expect(fake.maxConcurrent, 2);
    expect(fake.sent.toSet(), {1, 2, 3, 4, 5, 6});
  });

  test('pause then resume completes the upload', () async {
    final fake = FakeTransport(delay: const Duration(milliseconds: 20));
    final client = UploadClient(
      config: config(testChunks: false, simultaneousUploads: 1),
      transport: fake,
    );
    final task = client.createTask(makeFile(6000));

    final started = task.start();
    await Future<void>.delayed(const Duration(milliseconds: 25));
    task.pause();

    while (task.state != UploadTaskState.paused) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(fake.sent.length, lessThan(6));

    await task.resume();
    await started;

    expect(task.state, UploadTaskState.completed);
    expect(fake.sent.toSet(), {1, 2, 3, 4, 5, 6});
  });

  test('re-uploads chunks purged from the server on resume', () async {
    final store = InMemoryUploadStateStore();
    final fake = FakeTransport();
    final client = UploadClient(
      config: config(),
      transport: fake,
      store: store,
    );
    final file = makeFile(3000);

    // First upload: everything lands on the "server".
    await client.createTask(file).start();
    expect(fake.sent.toSet(), {1, 2, 3});

    // Simulate the backend cleanup cron purging the chunks.
    fake.existing.clear();
    fake.sent.clear();
    fake.tested.clear();

    // A new task for the same file re-tests every chunk and re-uploads them.
    await client.createTask(file).start();
    expect(fake.tested.toSet(), {1, 2, 3});
    expect(fake.sent.toSet(), {1, 2, 3});
  });

  test('uploads a zero-byte file as one empty chunk', () async {
    final fake = FakeTransport();
    final client = UploadClient(config: config(), transport: fake);
    final task = client.createTask(makeFile(0, 'empty.bin'));

    await task.start();

    expect(task.totalChunks, 1);
    expect(fake.sent, [1]);
    expect(task.state, UploadTaskState.completed);
  });

  test('createTask throws when the file does not exist', () {
    final client = UploadClient(config: config(), transport: FakeTransport());
    expect(
      () => client.createTask(File(p.join(tempDir.path, 'nope.bin'))),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('close() closes a client-owned transport', () async {
    final fake = FakeTransport();
    final client = UploadClient(config: config(), transport: fake);
    await client.close();
    // The transport was supplied by the caller, so the client does not own it.
    expect(fake.closed, isFalse);

    final owning = UploadClient(config: config());
    await owning.close(); // owns its Dio transport; must not throw.
  });
}
