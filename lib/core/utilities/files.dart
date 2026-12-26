import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../repositories/backup_repository.dart';
import 'day.dart';

/// Saving and opening files through the system's own dialogs, so the app needs
/// no storage permission.
class FileService {
  static const _maxImportBytes = 64 * 1024 * 1024;

  /// Returns false when the user cancels.
  Future<bool> save(String name, String text) async {
    final extension = name.split('.').last;
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save $name',
      fileName: name,
      // The mark makes spreadsheets read accented letters correctly.
      bytes: Uint8List.fromList(
        utf8.encode(extension == 'csv' ? '\uFEFF$text' : text),
      ),
      mimeType: extension == 'csv' ? 'text/csv' : 'application/json',
    );
    return uri != null;
  }

  /// Text of the chosen file, or null when the user cancels.
  Future<String?> open() async {
    // Any type is offered because Android often reports .json files as unknown
    // and would grey them out. The contents are validated instead.
    final file = await FilePicker.pickFile(dialogTitle: 'Choose a backup');
    if (file == null) return null;
    final size = await file.length();
    if (size != null && size > _maxImportBytes) {
      throw const BackupException(
        'This file is too large to be an IRONLOG backup.',
      );
    }
    try {
      return utf8.decode(await file.readAsBytes());
    } on FormatException {
      throw const BackupException('This file is not an IRONLOG backup.');
    }
  }

  /// Written before a replace restore. Keeps the five newest.
  Future<File> saveSafetyCopy(String json) async {
    final root = await getApplicationSupportDirectory();
    final folder = Directory('${root.path}/safety-copies');
    await folder.create(recursive: true);
    final now = DateTime.now();
    final file = File(
      '${folder.path}/before-restore-${dayKey(now)}-'
      '${now.millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(json, flush: true);
    final old = (await folder.list().where((f) => f is File).toList())
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final f in old.skip(5)) {
      await f.delete();
    }
    return file;
  }
}
