/// A strategy that sanitizes an original file name into one that is safe to
/// send to the server as `resumableFilename`.
///
/// See [defaultFilenameSanitizer] for the shipped implementation.
typedef FilenameSanitizer = String Function(String filename);

/// The maximum file name length produced by [defaultFilenameSanitizer].
///
/// The Laravel `pion/laravel-chunk-upload` backend concatenates the file name
/// with a UUID to build temporary `.part` file names. On an ext4 filesystem the
/// 255-byte file name limit can be exceeded by long names, raising a fatal
/// "Could not move the file" error. Truncating to 100 characters leaves ample
/// room for the appended UUID and chunk suffix.
const int kDefaultMaxFilenameLength = 100;

final RegExp _unsafeFilenameChars = RegExp(r'[^A-Za-z0-9._-]');

/// The default [FilenameSanitizer].
///
/// Replaces every character outside `[A-Za-z0-9._-]` with `_` and truncates the
/// result to [kDefaultMaxFilenameLength] characters, preserving the file
/// extension when possible.
String defaultFilenameSanitizer(String filename) => sanitizeFilename(filename);

/// Sanitizes [filename] by replacing unsafe characters and truncating to
/// [maxLength] characters while preserving the file extension when possible.
String sanitizeFilename(
  String filename, {
  int maxLength = kDefaultMaxFilenameLength,
}) {
  final cleaned = filename.replaceAll(_unsafeFilenameChars, '_');
  if (cleaned.length <= maxLength) {
    return cleaned.isEmpty ? '_' : cleaned;
  }
  final dot = cleaned.lastIndexOf('.');
  if (dot > 0 && dot < cleaned.length - 1) {
    final ext = cleaned.substring(dot); // includes the dot
    final baseMax = maxLength - ext.length;
    if (baseMax > 0) {
      return cleaned.substring(0, baseMax) + ext;
    }
  }
  return cleaned.substring(0, maxLength);
}
