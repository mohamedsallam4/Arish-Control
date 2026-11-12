// lib/services/google_drive_platform_io.dart
import 'dart:io';

void openExternalUrl(String uri) {
  try {
    Process.run('cmd', ['/c', 'start', '', uri]);
  } catch (_) {}
}

String readMetaClientId() => '';

void ensureWebHelperInjected() {}

Future<({String? token, String? error})> requestWebAccessToken(
    String activeId) async {
  return (
    token: null,
    error:
        'في نسخة سطح المكتب (Windows)، استخدم زر "تنزيل النسخة وفتح Google Drive الآن" لتنزيل النسخة الاحتياطية ورفعها مباشرة.'
  );
}