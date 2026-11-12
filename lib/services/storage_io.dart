// lib/services/storage_io.dart
import 'dart:io';

/// حفظ ملف قاعدة البيانات في مجلد المستندات (Documents) لتفادي قيود صلاحيات Program Files عند التثبيت
File _getDatabaseFile(String key) {
  final userProfile = Platform.environment['USERPROFILE'];
  if (userProfile != null && userProfile.isNotEmpty) {
    final dbDir = Directory('$userProfile\\Documents\\ArishControl_Database');
    if (!dbDir.existsSync()) {
      dbDir.createSync(recursive: true);
    }
    return File('${dbDir.path}\\$key.json');
  }
  return File('$key.json');
}

void persistData(String key, String value) {
  try {
    final file = _getDatabaseFile(key);
    file.writeAsStringSync(value, flush: true);
  } catch (_) {}
}

String? retrieveData(String key) {
  try {
    final file = _getDatabaseFile(key);
    if (file.existsSync()) {
      return file.readAsStringSync();
    }
  } catch (_) {}
  return null;
}

void clearPersistedData(String key) {
  try {
    final file = _getDatabaseFile(key);
    if (file.existsSync()) {
      file.deleteSync();
    }
  } catch (_) {}
}