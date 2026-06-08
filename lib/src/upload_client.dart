import 'dart:io';
import 'dart:math';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import 'filename_sanitizer.dart';
import 'identifiers.dart';
import 'persistence/in_memory_state_store.dart';
import 'persistence/upload_state_store.dart';
import 'transport/dio_upload_transport.dart';
import 'transport/upload_transport.dart';
import 'upload_config.dart';
import 'upload_file_info.dart';
import 'upload_task.dart';

/// The entry point of the package.
///
/// Holds the [config], the [transport] (defaults to [DioUploadTransport]) and
/// the [store] (defaults to [InMemoryUploadStateStore]), and creates an
/// [UploadTask] per file.
///
/// ```dart
/// final client = UploadClient(
///   config: UploadConfig(uploadUrl: Uri.parse('https://api.example.com/upload')),
/// );
/// final task = client.createTask(File('/path/to/video.mp4'));
/// task.progress.listen((p) => print('${p.percentage.toStringAsFixed(1)}%'));
/// await task.start();
/// await client.close();
/// ```
class UploadClient {
  /// Creates a client.
  ///
  /// If [transport] is omitted, a [DioUploadTransport] is created from [config]
  /// and owned by the client (closed by [close]). If [store] is omitted, an
  /// [InMemoryUploadStateStore] is used.
  UploadClient({
    required this.config,
    UploadTransport? transport,
    UploadStateStore? store,
    Random? random,
  })  : transport = transport ?? DioUploadTransport(config: config),
        store = store ?? InMemoryUploadStateStore(),
        _ownsTransport = transport == null,
        _random = random;

  /// The configuration shared by all tasks created by this client.
  final UploadConfig config;

  /// The transport used to perform requests.
  final UploadTransport transport;

  /// The store used to persist resume state.
  final UploadStateStore store;

  final bool _ownsTransport;
  final Random? _random;

  /// Creates an [UploadTask] for [file].
  ///
  /// [relativePath] defaults to the file name and is sanitized the same way.
  /// [mimeType] overrides automatic MIME detection (sent as `resumableType`).
  ///
  /// Reads the file's size and modification time synchronously, so the file
  /// must exist when this is called.
  UploadTask createTask(
    File file, {
    String? relativePath,
    String? mimeType,
  }) {
    if (!file.existsSync()) {
      throw FileSystemException('File does not exist', file.path);
    }
    final stat = file.statSync();
    final sanitize = config.filenameSanitizer ?? defaultFilenameSanitizer;
    final rawName = p.basename(file.path);
    final fileName = sanitize(rawName);
    final sanitizedRelativePath = sanitize(relativePath ?? rawName);
    final resolvedMime = mimeType ?? lookupMimeType(file.path);

    final fileInfo = UploadFileInfo(
      fileName: fileName,
      size: stat.size,
      relativePath: sanitizedRelativePath,
      mimeType: resolvedMime,
      lastModified: stat.modified,
    );
    final generateIdentifier =
        config.identifierGenerator ?? defaultIdentifierGenerator;
    final identifier = generateIdentifier(fileInfo);

    return UploadTask(
      file: file,
      config: config,
      transport: transport,
      store: store,
      fileInfo: fileInfo,
      identifier: identifier,
      random: _random,
    );
  }

  /// Releases resources. Closes the [transport] only if this client created it.
  Future<void> close() async {
    if (_ownsTransport) {
      await transport.close();
    }
  }
}
