// lib/services/file_download_helper.dart
import 'dart:async';
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// دالة تنزيل الملفات محلياً على جهاز المستخدم
void downloadFile({
  required String content,
  required String fileName,
  required String mimeType,
}) {
  final bytes = utf8.encode(content);
  final blob = html.Blob([bytes], mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', fileName)
    ..click();
  html.Url.revokeObjectUrl(url);
}

/// فتح نافذة الطباعة والمعاينة الخاصة بالمتصفح بشكل سليم وآمن دون أخطاء WindowBase
void printHtmlDocument({required String htmlContent}) {
  // دمج سكريبت لتشغيل أمر الطباعة التلقائي فور اكتمال تحميل المستند في نافذة المعاينة
  const printScript = '''
<script>
  window.addEventListener('load', function() {
    setTimeout(function() {
      window.print();
    }, 400);
  });
</script>
''';

  final formattedContent = htmlContent.contains('</body>')
      ? htmlContent.replaceFirst('</body>', '$printScript</body>')
      : '$htmlContent$printScript';

  final bytes = utf8.encode(formattedContent);
  final blob = html.Blob([bytes], 'text/html;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);

  // فتح المستند في تبويب جديد مستقل للعرض والمعاينة والطباعة
  html.window.open(url, '_blank');

  // تحرير الرابط المؤقت من ذاكرة المتصفح بعد تحميل الصفحة
  Future.delayed(const Duration(seconds: 15), () {
    html.Url.revokeObjectUrl(url);
  });
}

/// فتح نافذة اختيار الملفات مع إتاحة كافة صيغ الإكسيل بما فيها .xlsx
Future<String?> pickTextFile() async {
  final completer = Completer<String?>();
  final uploadInput = html.FileUploadInputElement();

  // السماح بظهور جميع امتدادات الإكسيل والنصوص في نافذة الويندوز
  uploadInput.accept = '.xlsx, .xls, .csv, .tsv, .txt, *';
  uploadInput.click();

  uploadInput.onChange.listen((e) {
    final files = uploadInput.files;
    if (files != null && files.isNotEmpty) {
      final file = files[0];
      final reader = html.FileReader();

      reader.onLoadEnd.listen((e) {
        completer.complete(reader.result as String?);
      });

      reader.onError.listen((e) {
        completer.complete(null);
      });

      // قراءة محتوى الملف كنص
      reader.readAsText(file);
    } else {
      completer.complete(null);
    }
  });

  return completer.future;
}

/// فتح نافذة اختيار ملفات النسخ الاحتياطي JSON واسترجاع محتواها
Future<String?> pickJsonFile() async {
  final completer = Completer<String?>();
  final uploadInput = html.FileUploadInputElement()..accept = '.json, application/json';
  uploadInput.click();

  uploadInput.onChange.listen((e) {
    final files = uploadInput.files;
    if (files != null && files.isNotEmpty) {
      final file = files[0];
      final reader = html.FileReader();

      reader.onLoadEnd.listen((e) {
        completer.complete(reader.result as String?);
      });

      reader.onError.listen((e) {
        completer.complete(null);
      });

      reader.readAsText(file);
    } else {
      completer.complete(null);
    }
  });

  return completer.future;
}