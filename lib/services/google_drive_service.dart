// lib/services/google_drive_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:shared_preferences/shared_preferences.dart';

import 'google_drive_platform_helper.dart';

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
  static const String _kClientSecretKey = 'arish_control_drive_client_secret';
  static const String _kUserEmailKey = 'arish_control_drive_user_email';
  static const String _kUserNameKey = 'arish_control_drive_user_name';
  static const String _kUserPhotoKey = 'arish_control_drive_user_photo';
  static const String _kAccessTokenKey = 'arish_control_drive_access_token';
  static const String _kRefreshTokenKey = 'arish_control_drive_refresh_token';
  static const String _kLastSyncKey = 'arish_control_drive_last_sync';

  static String? _accessToken;
  static String? _refreshToken;
  static String? _userEmail;
  static String? _userName;
  static String? _userPhotoUrl;
  static bool _autoSyncEnabled = false;
  static String _targetFolderName = 'كنترول_حاسبات_العريش_الفرقة_الثالثة';
  static String _clientId = '';
  static String _clientSecret = '';
  static String? _lastSyncTimestamp;
  static String? _lastError;
  static Timer? _autoUploadDebounceTimer;

  /// فتح مجلد Google Drive مباشرة في المتصفح
  static void openGoogleDriveInBrowser({String? searchFolder}) {
    try {
      final target = (searchFolder ?? _targetFolderName).trim();
      final uri = target.isNotEmpty
          ? 'https://drive.google.com/drive/search?q=${Uri.encodeComponent(target)}'
          : 'https://drive.google.com/drive/my-drive';
      openExternalUrl(uri);
    } catch (e) {
      debugPrint('Error opening Google Drive URL: $e');
    }
  }

  /// تهيئة الخدمة وقراءة البيانات المحفوظة والتأكد من توفر مكتبة الويب
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoSyncEnabled = prefs.getBool(_kAutoSyncKey) ?? false;
      _targetFolderName = prefs.getString(_kFolderNameKey) ??
          'كنترول_حاسبات_العريش_الفرقة_الثالثة';
      _clientId = prefs.getString(_kClientIdKey) ?? '';
      _clientSecret = prefs.getString(_kClientSecretKey) ?? '';
      _userEmail = prefs.getString(_kUserEmailKey);
      _userName = prefs.getString(_kUserNameKey);
      _userPhotoUrl = prefs.getString(_kUserPhotoKey);
      _accessToken = prefs.getString(_kAccessTokenKey);
      _refreshToken = prefs.getString(_kRefreshTokenKey);
      _lastSyncTimestamp = prefs.getString(_kLastSyncKey);

      if (_clientId.isEmpty) {
        _clientId = readMetaClientId();
      }

      ensureWebHelperInjected();
    } catch (e) {
      debugPrint('Google Drive Service init note: $e');
    }
  }

  // ==================== Getters المتوافقة مع كافة الشاشات ====================
  static bool get isConnected =>
      ((_accessToken != null && _accessToken!.isNotEmpty) ||
          (_refreshToken != null && _refreshToken!.isNotEmpty)) &&
      _userEmail != null;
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
  static String get clientSecret => _clientSecret;
  static String? get lastSyncTimestamp => _lastSyncTimestamp;
  static String? get lastError => _lastError;

  /// تفعيل أو إيقاف الرفع التلقائي في الخلفية
  static Future<void> setAutoSync(bool enabled) async {
    _autoSyncEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoSyncKey, enabled);
  }

  /// حفظ اسم المجلد المستهدف داخل Google Drive
  static Future<void> setFolderName(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _targetFolderName = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kFolderNameKey, clean);
  }

  /// حفظ وتحديث معرف العميل (Google Client ID) والـ Client Secret الاختياري
  static Future<void> setClientId(String id, {String? secret}) async {
    _clientId = id.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kClientIdKey, _clientId);
    if (secret != null) {
      _clientSecret = secret.trim();
      await prefs.setString(_kClientSecretKey, _clientSecret);
    }
  }

  /// تسجيل دخول حقيقي يفتح نافذة Google الرسمية ويحصل على Access Token و Refresh Token
  static Future<bool> signIn({
    String? customClientId,
    String? customClientSecret,
  }) async {
    _lastError = null;
    final activeId = (customClientId != null && customClientId.trim().isNotEmpty)
        ? customClientId.trim()
        : _clientId.trim();
    final activeSecret = customClientSecret != null
        ? customClientSecret.trim()
        : _clientSecret.trim();

    if (activeId.isEmpty || activeId.contains('ضع_هنا')) {
      _lastError =
          'يرجى إدخال معرف العميل (Client ID) من Google Cloud Console أولاً.';
      return false;
    }

    if (activeId != _clientId || activeSecret != _clientSecret) {
      await setClientId(activeId, secret: activeSecret);
    }

    final result = await requestGoogleOAuthSession(
      activeId,
      clientSecret: activeSecret,
    );
    final token = result.token;
    if (token == null || token.isEmpty) {
      _lastError = result.error;
      return false;
    }

    _accessToken = token;
    if (result.refreshToken != null && result.refreshToken!.isNotEmpty) {
      _refreshToken = result.refreshToken;
    }

    try {
      final res = await http.get(
        Uri.parse('https://www.googleapis.com/oauth2/v3/userinfo'),
        headers: {'Authorization': 'Bearer $token'},
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAccessTokenKey, _accessToken!);
      if (_refreshToken != null) {
        await prefs.setString(_kRefreshTokenKey, _refreshToken!);
      }

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _userEmail = data['email']?.toString() ?? 'حساب Google';
        _userName = data['name']?.toString() ?? '';
        _userPhotoUrl = data['picture']?.toString();

        await prefs.setString(_kUserEmailKey, _userEmail!);
        if (_userName != null) {
          await prefs.setString(_kUserNameKey, _userName!);
        }
        if (_userPhotoUrl != null) {
          await prefs.setString(_kUserPhotoKey, _userPhotoUrl!);
        }
      } else {
        _userEmail = 'حساب Google متصل';
        await prefs.setString(_kUserEmailKey, _userEmail!);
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
    _refreshToken = null;
    _userEmail = null;
    _userName = null;
    _userPhotoUrl = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccessTokenKey);
    await prefs.remove(_kRefreshTokenKey);
    await prefs.remove(_kUserEmailKey);
    await prefs.remove(_kUserNameKey);
    await prefs.remove(_kUserPhotoKey);
  }

  /// جدولة رفع تلقائي مجمّع في الخلفية بعد 10 ثوانٍ من آخر تعديل لتفادي تكرار الملفات
  static void scheduleAutoUploadToDrive({
    required String jsonContent,
    required String academicYear,
    required String semesterName,
  }) {
    if (!_autoSyncEnabled || !isConnected) return;
    _autoUploadDebounceTimer?.cancel();
    _autoUploadDebounceTimer = Timer(const Duration(seconds: 10), () {
      uploadBackupToDrive(
        jsonContent: jsonContent,
        academicYear: academicYear,
        semesterName: semesterName,
      );
    });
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
      if ((_accessToken == null || _accessToken!.isEmpty) &&
          _refreshToken != null &&
          _refreshToken!.isNotEmpty) {
        _accessToken = await refreshDesktopAccessToken(
          clientId: _clientId,
          clientSecret: _clientSecret,
          refreshToken: _refreshToken!,
        );
      }

      if (!isConnected || _accessToken == null) {
        final ok = await signIn();
        if (!ok || _accessToken == null) return false;
      }

      final authClient = _GoogleAuthClient({
        'Authorization': 'Bearer $_accessToken',
      });
      final driveApi = drive.DriveApi(authClient);

      final targetFolder =
          (customFolderName != null && customFolderName.trim().isNotEmpty)
              ? customFolderName.trim()
              : _targetFolderName;

      final folderId = await _getOrCreateFolder(driveApi, targetFolder);

      final dateStr = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final safeYear = academicYear.replaceAll('/', '_');
      final fileName = 'كنترول_العريش_${safeYear}_$dateStr.json';

      final driveFile = drive.File()
        ..name = fileName
        ..parents = [folderId]
        ..description =
            'نسخة احتياطية لقاعدة بيانات الكنترول - $semesterName ($academicYear)';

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
      if (e.toString().contains('401') ||
          e.toString().contains('Unauthorized')) {
        if (_refreshToken != null && _refreshToken!.isNotEmpty) {
          final refreshed = await refreshDesktopAccessToken(
            clientId: _clientId,
            clientSecret: _clientSecret,
            refreshToken: _refreshToken!,
          );
          if (refreshed != null && refreshed.isNotEmpty) {
            _accessToken = refreshed;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_kAccessTokenKey, refreshed);
            return uploadBackupToDrive(
              jsonContent: jsonContent,
              academicYear: academicYear,
              semesterName: semesterName,
              customFolderName: customFolderName,
            );
          }
        }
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

  static Future<String> _getOrCreateFolder(
      drive.DriveApi driveApi, String folderName) async {
    final query =
        "mimeType = 'application/vnd.google-apps.folder' and name = '$folderName' and trashed = false";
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
}