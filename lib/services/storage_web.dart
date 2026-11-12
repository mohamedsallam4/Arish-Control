// lib/services/storage_web.dart
import 'dart:html' as html;

void persistData(String key, String value) {
  html.window.localStorage[key] = value;
}

String? retrieveData(String key) {
  return html.window.localStorage[key];
}

void clearPersistedData(String key) {
  html.window.localStorage.remove(key);
}