import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'upload_file_info.dart';

/// A strategy that derives the deterministic `resumableIdentifier` for a file.
///
/// The identifier groups all chunks of one file into the same temporary
/// directory on the server, so it must be stable across runs and unique per
/// file. See [defaultIdentifierGenerator] and [resumableJsIdentifierGenerator].
typedef IdentifierGenerator = String Function(UploadFileInfo info);

final RegExp _nonIdentifierChars = RegExp('[^0-9a-zA-Z_-]');

/// Builds the raw, unhashed identifier exactly the way the resumable.js library
/// does by default: `"<size>-<name with non [0-9a-zA-Z_-] stripped>"`.
String resumableJsIdentifierGenerator(UploadFileInfo info) {
  final cleanedName = info.fileName.replaceAll(_nonIdentifierChars, '');
  return '${info.size}-$cleanedName';
}

/// The default [IdentifierGenerator].
///
/// Returns the MD5 hex digest of [resumableJsIdentifierGenerator]'s output. A
/// fixed-length, purely alphanumeric digest avoids any edge cases with long or
/// exotic file names when the backend uses the identifier to build temporary
/// directory and file names.
String defaultIdentifierGenerator(UploadFileInfo info) {
  final raw = resumableJsIdentifierGenerator(info);
  return md5.convert(utf8.encode(raw)).toString();
}
