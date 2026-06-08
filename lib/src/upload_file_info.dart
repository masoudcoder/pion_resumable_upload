import 'package:meta/meta.dart';

/// Immutable metadata describing the file being uploaded.
///
/// The [fileName] and [relativePath] are already sanitized (the values that
/// will be sent to the server as `resumableFilename` / `resumableRelativePath`).
/// [IdentifierGenerator]s receive this object to derive the deterministic
/// `resumableIdentifier`.
@immutable
class UploadFileInfo {
  /// Creates file metadata.
  const UploadFileInfo({
    required this.fileName,
    required this.size,
    required this.relativePath,
    this.mimeType,
    this.lastModified,
  });

  /// The sanitized file name sent as `resumableFilename`.
  final String fileName;

  /// The total file size in bytes.
  final int size;

  /// The sanitized relative path sent as `resumableRelativePath`.
  final String relativePath;

  /// The detected or provided MIME type, sent as `resumableType` (optional).
  final String? mimeType;

  /// The file's last-modified timestamp, captured when the task was created.
  ///
  /// Used to detect that the source file changed between runs.
  final DateTime? lastModified;

  @override
  String toString() => 'UploadFileInfo(fileName: $fileName, size: $size, '
      'relativePath: $relativePath, mimeType: $mimeType)';
}
