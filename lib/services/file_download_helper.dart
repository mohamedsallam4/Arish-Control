// lib/services/file_download_helper.dart
// يقوم هذا الملف بتوجيه الدوال الخمس (downloadFile, printHtmlDocument, pickTextFile, pickJsonFile, pickImageBase64)
// تلقائياً إلى ملف الويب (file_download_web.dart) عند التشغيل على المتصفح،
// وإلى ملف الويندوز (file_download_io.dart) عند بناء نسخة سطح المكتب (.exe).
export 'file_download_io.dart'
    if (dart.library.html) 'file_download_web.dart';