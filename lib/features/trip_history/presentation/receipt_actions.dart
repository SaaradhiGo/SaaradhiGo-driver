import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Device side of the receipt viewer: the cache file, Share and Download.
/// A seam so tests need no platform channels.
class ReceiptActions {
  const ReceiptActions();

  /// Writes the PDF into the app cache (not user storage).
  Future<File> stash(String fileName, Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/receipt-${bytes.length}-$fileName');
    return file.writeAsBytes(bytes, flush: true);
  }

  Future<void> share(File file, String fileName) => SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf', name: fileName)],
    ),
  );

  /// System save dialog (Storage Access Framework); no storage permission.
  /// True when the driver picked a place and the file was written.
  Future<bool> save(String fileName, Uint8List bytes) async {
    final path = await FilePicker.platform.saveFile(
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      bytes: bytes,
    );
    return path != null;
  }

  Future<void> deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

final receiptActionsProvider = Provider<ReceiptActions>(
  (ref) => const ReceiptActions(),
);
