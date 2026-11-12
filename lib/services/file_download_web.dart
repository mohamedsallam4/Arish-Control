import 'dart:convert';
import 'dart:html' as html;

void downloadFile({
  required String content,
  required String fileName,
  required String mimeType,
}) {
  final bytes = utf8.encode(content);
  final blob = html.Blob([bytes], mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..setAttribute("download", fileName)
    ..click();
  html.Url.revokeObjectUrl(url);
}

void printHtmlDocument({required String htmlContent}) {
  final printableHtml = htmlContent.contains('</body>')
      ? htmlContent.replaceFirst(
          '</body>',
          '<script>window.onload = function() { window.focus(); window.print(); };</script></body>',
        )
      : '$htmlContent<script>window.onload = function() { window.focus(); window.print(); };</script>';

  final blob = html.Blob([utf8.encode(printableHtml)], 'text/html;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
}

Future<String?> pickTextFile() async {
  final uploadInput = html.FileUploadInputElement()..accept = '.csv,.txt';
  uploadInput.click();
  await uploadInput.onChange.first;
  if (uploadInput.files != null && uploadInput.files!.isNotEmpty) {
    final file = uploadInput.files![0];
    final reader = html.FileReader();
    reader.readAsText(file);
    await reader.onLoadEnd.first;
    return reader.result as String?;
  }
  return null;
}
// أضف هذه الدالة في نهاية lib/services/file_download_web.dart
Future<String?> pickJsonFile() async {
  final uploadInput = html.FileUploadInputElement()..accept = '.json';
  uploadInput.click();
  await uploadInput.onChange.first;
  if (uploadInput.files != null && uploadInput.files!.isNotEmpty) {
    final file = uploadInput.files![0];
    final reader = html.FileReader();
    reader.readAsText(file);
    await reader.onLoadEnd.first;
    return reader.result as String?;
  }
  return null;
}