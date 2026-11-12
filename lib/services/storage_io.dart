// lib/services/storage_io.dart
import 'dart:io';

void persistData(String key, String value) {
  try {
    final file = File('$key.json');
    file.writeAsStringSync(value, flush: true);
  } catch (_) {}
}

String? retrieveData(String key) {
  try {
    final file = File('$key.json');
    if (file.existsSync()) {
      return file.readAsStringSync();
    }
  } catch (_) {}
  return null;
}

void clearPersistedData(String key) {
  try {
    final file = File('$key.json');
    if (file.existsSync()) {
      file.deleteSync();
    }
  } catch (_) {}
}