// lib/services/file_download_io.dart
import 'dart:io';

void downloadFile({
  required String content,
  required String fileName,
  required String mimeType,
}) {
  final file = File(fileName);
  file.writeAsStringSync(content, flush: true);
}

void printHtmlDocument({required String htmlContent}) {
  final file = File('temp_report_print.html');
  file.writeAsStringSync(htmlContent, flush: true);
  Process.run('cmd', ['/c', 'start', file.path]);
}

Future<String?> pickTextFile() async {
  return null;
}
// أضف هذه الدالة في نهاية lib/services/file_download_io.dart
Future<String?> pickJsonFile() async {
  return null; // على الويندوز يتم الاعتماد على اللصق المباشر أو الـ file_picker
}