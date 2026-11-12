// lib/services/google_drive_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:shared_preferences/shared_preferences.dart';

// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// عميل HTTP مخصص لتمرير توكن المصادقة مباشرة إلى Google Drive API
class _GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  _GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _client.send(request..headers.addAll(_headers));
  }

  @override
  void close() {
    _client.close();
    super.close();
  }
}

class GoogleDriveService {
  static const String _kAutoSyncKey = 'arish_control_drive_auto_sync';
  static const String _kFolderNameKey = 'arish_control_drive_folder_name';
  static const String _kClientIdKey = 'arish_control_drive_client_id';
  static const String _kUserEmailKey = 'arish_control_drive_user_email';
  static const String _kUserNameKey = 'arish_control_drive_user_name';
  static const String _kUserPhotoKey = 'arish_control_drive_user_photo';
  static const String _kAccessTokenKey = 'arish_control_drive_access_token';
  static const String _kLastSyncKey = 'arish_control_drive_last_sync';

  static String? _accessToken;
  static String? _userEmail;
  static String? _userName;
  static String? _userPhotoUrl;
  static bool _autoSyncEnabled = false;
  static String _targetFolderName = 'كنترول_حاسبات_العريش_الفرقة_الثالثة';
  static String _clientId = '';
  static String? _lastSyncTimestamp;
  static String? _lastError;

  /// فتح مجلد Google Drive في تبويب جديد لسحب وإفلات النسخة الاحتياطية مباشرة
  static void openGoogleDriveInBrowser({String? searchFolder}) {
    try {
      final target = searchFolder ?? _targetFolderName;
      final uri = target.isNotEmpty
          ? 'https://drive.google.com/drive/search?q=${Uri.encodeComponent(target)}'
          : 'https://drive.google.com/drive/my-drive';
      html.window.open(uri, '_blank');
    } catch (e) {
      debugPrint('Error opening Google Drive URL: $e');
    }
  }

  /// تهيئة الخدمة وقراءة البيانات المحفوظة والتأكد من توفر مكتبة الويب
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoSyncEnabled = prefs.getBool(_kAutoSyncKey) ?? false;
      _targetFolderName = prefs.getString(_kFolderNameKey) ?? 'كنترول_حاسبات_العريش_الفرقة_الثالثة';
      _clientId = prefs.getString(_kClientIdKey) ?? '';
      _userEmail = prefs.getString(_kUserEmailKey);
      _userName = prefs.getString(_kUserNameKey);
      _userPhotoUrl = prefs.getString(_kUserPhotoKey);
      _accessToken = prefs.getString(_kAccessTokenKey);
      _lastSyncTimestamp = prefs.getString(_kLastSyncKey);

      // فحص هل الـ Client ID موجود في وسم meta داخل الصفحة
      if (_clientId.isEmpty) {
        final metaElement = html.document.querySelector('meta[name="google-signin-client_id"]');
        final metaVal = metaElement?.getAttribute('content') ?? '';
        if (metaVal.isNotEmpty && !metaVal.contains('ضع_هنا')) {
          _clientId = metaVal.trim();
        }
      }

      // حقن كود المساعد إذا لم يكن موجوداً في الصفحة
      _ensureWebHelperInjected();
    } catch (e) {
      debugPrint('Google Drive Service init note: $e');
    }
  }

  // ==================== Getters المتوافقة مع كافة الشاشات ====================
  static bool get isConnected => _accessToken != null && _accessToken!.isNotEmpty && _userEmail != null;
  static bool get isSignedIn => isConnected;
  static String get userEmail => _userEmail ?? 'غير متصل';
  static String get connectedEmail => userEmail;
  static String get userName => _userName ?? '';
  static String get connectedDisplayName => userName;
  static String? get userPhotoUrl => _userPhotoUrl;
  static bool get autoSyncEnabled => _autoSyncEnabled;
  static set autoSyncEnabled(bool v) => setAutoSync(v);
  static String get targetFolderName => _targetFolderName;
  static set targetFolderName(String v) => setFolderName(v);
  static String get clientId => _clientId;
  static String? get lastSyncTimestamp => _lastSyncTimestamp;
  static String? get lastError => _lastError;

  /// حفظ وتحديث معرف العميل (Google Client ID)
  static Future<void> setClientId(String id) async {
    _clientId = id.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kClientIdKey, _clientId);
  }

  /// تفعيل أو تعطيل المزامنة التلقائية
  static Future<void> setAutoSync(bool enabled) async {
    _autoSyncEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoSyncKey, enabled);
  }

  /// تعديل وتخصيص اسم المجلد السحابي
  static Future<void> setFolderName(String name) async {
    if (name.trim().isEmpty) return;
    _targetFolderName = name.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kFolderNameKey, _targetFolderName);
  }

  /// تسجيل دخول حقيقي يفتح نافذة Google الرسمية ويحصل على Access Token
  static Future<bool> signIn({String? customClientId}) async {
    _lastError = null;
    final activeId = (customClientId != null && customClientId.trim().isNotEmpty)
        ? customClientId.trim()
        : _clientId.trim();

    if (activeId.isEmpty || activeId.contains('ضع_هنا')) {
      _lastError = 'يرجى إدخال معرف العميل (Client ID) من Google Cloud Console أولاً.';
      return false;
    }

    if (activeId != _clientId) {
      await setClientId(activeId);
    }

    _ensureWebHelperInjected();

    final completer = Completer<String?>();
    StreamSubscription? sub;

    // الاستماع لنتيجة تسجيل الدخول عبر أحداث DOM الرسمية
    sub = html.window.on['arish_gdrive_result'].listen((html.Event event) {
      if (event is html.CustomEvent) {
        sub?.cancel();
        try {
          final detailStr = event.detail?.toString() ?? '{}';
          final data = jsonDecode(detailStr);
          if (data['success'] == true) {
            completer.complete(data['token']?.toString());
          } else {
            _lastError = data['error']?.toString() ?? 'تعذر الحصول على توكن المصادقة من Google';
            completer.complete(null);
          }
        } catch (e) {
          _lastError = e.toString();
          completer.complete(null);
        }
      }
    });

    try {
      html.window.dispatchEvent(html.CustomEvent('arish_request_token', detail: activeId));
    } catch (e) {
      sub.cancel();
      _lastError = e.toString();
      completer.complete(null);
    }

    final token = await completer.future.timeout(
      const Duration(minutes: 2),
      onTimeout: () {
        sub?.cancel();
        _lastError = 'انتهت مهلة تسجيل الدخول. إذا تم حظر النافذة المنبثقة من المتصفح (Pop-up Blocked)، يرجى السماح بها.';
        return null;
      },
    );

    if (token == null || token.isEmpty) {
      return false;
    }

    _accessToken = token;

    // جلب بيانات الحساب (الاسم والبريد والصورة) من خوادم Google
    try {
      final res = await http.get(
        Uri.parse('https://www.googleapis.com/oauth2/v3/userinfo'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _userEmail = data['email']?.toString() ?? 'حساب Google';
        _userName = data['name']?.toString() ?? '';
        _userPhotoUrl = data['picture']?.toString();

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kAccessTokenKey, _accessToken!);
        await prefs.setString(_kUserEmailKey, _userEmail!);
        if (_userName != null) await prefs.setString(_kUserNameKey, _userName!);
        if (_userPhotoUrl != null) await prefs.setString(_kUserPhotoKey, _userPhotoUrl!);
      }
      return true;
    } catch (e) {
      debugPrint('Error fetching user info: $e');
      _userEmail = 'تم الاتصال بـ Google';
      return true;
    }
  }

  /// تسجيل الخروج وحذف التوكن المحلي
  static Future<void> signOut() async {
    _accessToken = null;
    _userEmail = null;
    _userName = null;
    _userPhotoUrl = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccessTokenKey);
    await prefs.remove(_kUserEmailKey);
    await prefs.remove(_kUserNameKey);
    await prefs.remove(_kUserPhotoKey);
  }

  /// رفع النسخة الاحتياطية فعلياً إلى مجلد مخصص على Google Drive
  static Future<bool> uploadBackupToDrive({
    required String jsonContent,
    required String academicYear,
    required String semesterName,
    String? customFolderName,
  }) async {
    _lastError = null;
    try {
      if (!isConnected || _accessToken == null) {
        final ok = await signIn();
        if (!ok || _accessToken == null) return false;
      }

      final authClient = _GoogleAuthClient({
        'Authorization': 'Bearer $_accessToken',
      });
      final driveApi = drive.DriveApi(authClient);

      final targetFolder = (customFolderName != null && customFolderName.trim().isNotEmpty)
          ? customFolderName.trim()
          : _targetFolderName;

      final folderId = await _getOrCreateFolder(driveApi, targetFolder);

      final dateStr = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
      final safeYear = academicYear.replaceAll('/', '_');
      final fileName = 'كنترول_العريش_الفرقة_الثالثة_${safeYear}_$dateStr.json';

      final driveFile = drive.File()
        ..name = fileName
        ..parents = [folderId]
        ..description = 'نسخة احتياطية لقاعدة بيانات الكنترول - $semesterName ($academicYear)';

      final bytes = utf8.encode(jsonContent);
      final mediaStream = Stream.value(bytes);
      final media = drive.Media(
        mediaStream,
        bytes.length,
        contentType: 'application/json',
      );

      await driveApi.files.create(driveFile, uploadMedia: media);

      final now = DateTime.now();
      _lastSyncTimestamp =
          '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLastSyncKey, _lastSyncTimestamp!);

      return true;
    } catch (e) {
      debugPrint('Google Drive Upload Error: $e');
      _lastError = e.toString();
      // إذا كان التوكن منتهي الصلاحية نحاول التجديد لمرة واحدة
      if (e.toString().contains('401') || e.toString().contains('Unauthorized')) {
        final reAuth = await signIn();
        if (reAuth) {
          return uploadBackupToDrive(
            jsonContent: jsonContent,
            academicYear: academicYear,
            semesterName: semesterName,
            customFolderName: customFolderName,
          );
        }
      }
      return false;
    }
  }

  static Future<bool> syncWithDrive({
    required String jsonContent,
    required String academicYear,
    required String semesterName,
  }) =>
      uploadBackupToDrive(
        jsonContent: jsonContent,
        academicYear: academicYear,
        semesterName: semesterName,
      );

  static Future<String> _getOrCreateFolder(drive.DriveApi driveApi, String folderName) async {
    final query = "mimeType = 'application/vnd.google-apps.folder' and name = '$folderName' and trashed = false";
    final fileList = await driveApi.files.list(q: query, spaces: 'drive');

    if (fileList.files != null && fileList.files!.isNotEmpty) {
      return fileList.files!.first.id!;
    }

    final folderMetadata = drive.File()
      ..name = folderName
      ..mimeType = 'application/vnd.google-apps.folder';

    final createdFolder = await driveApi.files.create(folderMetadata);
    return createdFolder.id!;
  }

  /// ضمان حقن كود الـ JavaScript تلقائياً ليعمل في أي وقت
  static void _ensureWebHelperInjected() {
    try {
      if (html.document.getElementById('arish-gdrive-helper') != null) return;

      final script = html.ScriptElement()
        ..id = 'arish-gdrive-helper'
        ..innerHtml = '''
          window.addEventListener('arish_request_token', function(event) {
            try {
              var clientId = event.detail;
              if (!clientId || clientId.trim() === '' || clientId.indexOf('ضع_هنا') !== -1) {
                window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                  detail: JSON.stringify({ success: false, error: 'يرجى إدخال معرف العميل (Google Client ID) من Google Cloud Console أولاً.' })
                }));
                return;
              }
              function launchClient() {
                if (!window.google || !window.google.accounts || !window.google.accounts.oauth2) {
                  window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                    detail: JSON.stringify({ success: false, error: 'لم يتم تحميل مكتبة Google بعد، يرجى التأكد من الاتصال بالإنترنت.' })
                  }));
                  return;
                }
                var client = window.google.accounts.oauth2.initTokenClient({
                  client_id: clientId.trim(),
                  scope: 'https://www.googleapis.com/auth/drive.file https://www.googleapis.com/auth/userinfo.email https://www.googleapis.com/auth/userinfo.profile',
                  callback: function(resp) {
                    if (resp && resp.access_token) {
                      window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                        detail: JSON.stringify({ success: true, token: resp.access_token })
                      }));
                    } else {
                      window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                        detail: JSON.stringify({ success: false, error: (resp && resp.error_description) ? resp.error_description : 'خطأ في المصادقة' })
                      }));
                    }
                  },
                  error_callback: function(err) {
                    window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                      detail: JSON.stringify({ success: false, error: err ? (err.message || 'تم إلغاء النافذة') : 'تم إلغاء النافذة' })
                    }));
                  }
                });
                client.requestAccessToken({prompt: 'consent'});
              }
              if (!window.google || !window.google.accounts) {
                var gis = document.createElement('script');
                gis.src = 'https://accounts.google.com/gsi/client';
                gis.onload = launchClient;
                document.head.appendChild(gis);
              } else {
                launchClient();
              }
            } catch(e) {
              window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                detail: JSON.stringify({ success: false, error: e.toString() })
              }));
            }
          });
        ''';
      html.document.head?.append(script);
    } catch (_) {}
  }
}