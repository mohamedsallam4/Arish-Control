// lib/services/file_download_io.dart
import 'dart:convert';
import 'dart:io';

/// تحديد مجلد التنزيلات (Downloads) أو سطح المكتب لحفظ الملفات تلقائياً على جهاز العميل
Directory _getDesktopExportDirectory() {
  final userProfile = Platform.environment['USERPROFILE'];
  if (userProfile != null && userProfile.isNotEmpty) {
    final downloadsDir = Directory('$userProfile\\Downloads');
    if (downloadsDir.existsSync()) {
      return downloadsDir;
    }
    final desktopDir = Directory('$userProfile\\Desktop');
    if (desktopDir.existsSync()) {
      return desktopDir;
    }
  }
  return Directory.current;
}

/// دالة تنزيل الملفات (Excel / Word / JSON) وحفظها في Downloads ثم فتحها تلقائياً على ويندوز
void downloadFile({
  required String content,
  required String fileName,
  required String mimeType,
}) {
  try {
    final exportDir = _getDesktopExportDirectory();
    final safePath = '${exportDir.path}${Platform.pathSeparator}$fileName';
    final file = File(safePath);
    file.writeAsStringSync(content, flush: true);

    // فتح الملف مباشرة عبر البرنامج الافتراضي في ويندوز (Excel / Word)
    Process.run('cmd', ['/c', 'start', '', file.path]);
  } catch (_) {
    final fallbackFile = File(fileName);
    fallbackFile.writeAsStringSync(content, flush: true);
  }
}

/// فتح نافذة الطباعة والمعاينة في المتصفح الافتراضي على نظام ويندوز
void printHtmlDocument({required String htmlContent}) {
  try {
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

    final tempDir = Directory.systemTemp;
    final file = File(
      '${tempDir.path}${Platform.pathSeparator}arish_control_print_${DateTime.now().millisecondsSinceEpoch}.html',
    );
    file.writeAsStringSync(formattedContent, flush: true);
    Process.run('cmd', ['/c', 'start', '', file.path]);
  } catch (_) {}
}

/// فتح نافذة اختيار ملفات الإكسيل والنصوص الأصلية في ويندوز
Future<String?> pickTextFile() async {
  return _pickNativeWindowsFile(
    filter:
        'Excel & CSV Files (*.xls;*.xlsx;*.csv;*.tsv;*.txt)|*.xls;*.xlsx;*.csv;*.tsv;*.txt|All Files (*.*)|*.*',
  );
}

/// فتح نافذة اختيار ملفات النسخ الاحتياطي JSON في ويندوز
Future<String?> pickJsonFile() async {
  return _pickNativeWindowsFile(
    filter: 'JSON Backup Files (*.json)|*.json|All Files (*.*)|*.*',
  );
}

/// اختيار صورة شعار (PNG / JPG / SVG) وتحويلها إلى Base64 Data URI لحفظها في الإعدادات
Future<String?> pickImageBase64() async {
  final path = await _pickNativeWindowsFilePath(
    filter: 'Image Files (*.png;*.jpg;*.jpeg;*.svg;*.webp)|*.png;*.jpg;*.jpeg;*.svg;*.webp',
  );
  if (path == null || path.isEmpty) return null;
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final lower = path.toLowerCase();
    String mime = 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      mime = 'image/jpeg';
    } else if (lower.endsWith('.svg')) {
      mime = 'image/svg+xml';
    } else if (lower.endsWith('.webp')) {
      mime = 'image/webp';
    }
    return 'data:$mime;base64,${base64Encode(bytes)}';
  } catch (_) {
    return null;
  }
}

/// استدعاء مربع حوار اختيار الملفات الأصلي في Windows (OpenFileDialog) وإرجاع محتواه النصي
Future<String?> _pickNativeWindowsFile({required String filter}) async {
  final selectedPath = await _pickNativeWindowsFilePath(filter: filter);
  if (selectedPath != null && selectedPath.isNotEmpty) {
    final file = File(selectedPath);
    if (await file.exists()) {
      return await file.readAsString();
    }
  }
  return null;
}

Future<String?> _pickNativeWindowsFilePath({required String filter}) async {
  try {
    final script = '''
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.Filter = "$filter"
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
    Write-Output \$dlg.FileName
}
''';
    final result = await Process.run(
      'powershell',
      ['-NoProfile', '-STA', '-Command', script],
    );
    final selectedPath = result.stdout.toString().trim();
    if (selectedPath.isNotEmpty) {
      return selectedPath;
    }
  } catch (_) {}
  return null;
}