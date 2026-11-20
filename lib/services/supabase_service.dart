// lib/services/supabase_service.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/control_models.dart';
import 'database_service.dart';

/// محرك المزامنة السحابية الحية وتعدد الأجهزة (Supabase PostgreSQL + Realtime)
/// يعمل بمعمارية Offline-First لضمان استمرارية العمل أوفلاين والمزامنة الفورية عند الاتصال
class SupabaseService {
  static const String _kUrlKey = 'arish_control_supabase_url_v1';
  static const String _kAnonKey = 'arish_control_supabase_anon_v1';
  static const String _kAutoSyncKey = 'arish_control_supabase_auto_sync_v1';
  static const String _kRealtimeKey = 'arish_control_supabase_realtime_v1';
  static const String _kLastSyncKey = 'arish_control_supabase_last_sync_v1';

  static SupabaseClient? _client;
  static RealtimeChannel? _realtimeChannel;
  static Timer? _debounceTimer;
  static VoidCallback? _onRemoteDataUpdated;

  static final String _deviceSessionId =
      'dev_${Random().nextInt(999999)}_${DateTime.now().millisecondsSinceEpoch}';

  static String _projectUrl = '';
  static String _anonKey = '';
  static bool _isConnected = false;
  static bool _autoSyncEnabled = true;
  static bool _realtimeEnabled = true;
  static bool _isSyncing = false;
  static String? _lastSyncTimestamp;
  static String? _lastError;

  // ==================== Getters ====================
  static String get projectUrl => _projectUrl;
  static String get anonKey => _anonKey;
  static bool get isConnected => _isConnected && _client != null;
  static bool get autoSyncEnabled => _autoSyncEnabled;
  static bool get realtimeEnabled => _realtimeEnabled;
  static bool get isSyncing => _isSyncing;
  static String? get lastSyncTimestamp => _lastSyncTimestamp;
  static String? get lastError => _lastError;

  static void setOnRemoteDataUpdatedCallback(VoidCallback? callback) {
    _onRemoteDataUpdated = callback;
  }

  /// استخراج الرابط الأساسي النظيف للمشروع (https://xxxx.supabase.co) وحذف أي مسارات إضافية مثل /rest/v1
  static String normalizeProjectUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final match = RegExp(
      r'https:\/\/[a-zA-Z0-9-]+\.supabase\.co',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (match != null) {
      return match.group(0)!.toLowerCase();
    }
    return trimmed.replaceAll(RegExp(r'^\/+|\/+$'), '');
  }

  /// تهيئة الخدمة عند تشغيل التطبيق واستعادة الإعدادات المحفوظة
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_kUrlKey) ?? '';
      _projectUrl = savedUrl.isNotEmpty ? normalizeProjectUrl(savedUrl) : '';
      _anonKey = prefs.getString(_kAnonKey) ?? '';
      _autoSyncEnabled = prefs.getBool(_kAutoSyncKey) ?? true;
      _realtimeEnabled = prefs.getBool(_kRealtimeKey) ?? true;
      _lastSyncTimestamp = prefs.getString(_kLastSyncKey);

      if (_projectUrl.isNotEmpty && _anonKey.isNotEmpty) {
        await _connectClient(
          url: _projectUrl,
          key: _anonKey,
          verifyQuery: false,
        );
      }
    } catch (e) {
      debugPrint('SupabaseService init note: $e');
    }
  }

  /// الاتصال والتحقق الفعلي من الجداول في مشروع Supabase
  static Future<bool> connectAndVerify({
    required String url,
    required String key,
  }) async {
    _lastError = null;
    final cleanUrl = normalizeProjectUrl(url);
    final cleanKey = key.trim();

    if (cleanUrl.isEmpty ||
        !cleanUrl.startsWith('https://') ||
        !cleanUrl.contains('.supabase.co')) {
      _lastError =
          'رابط المشروع غير صحيح. يجب أن يكون بالصيغة: https://jhdyabwghggiydgpatej.supabase.co';
      return false;
    }

    if (cleanKey.length < 20) {
      _lastError = 'مفتاح الـ Anon / Publishable Key غير مكتمل أو غير صحيح.';
      return false;
    }

    final ok = await _connectClient(
      url: cleanUrl,
      key: cleanKey,
      verifyQuery: true,
    );

    if (ok) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kUrlKey, cleanUrl);
      await prefs.setString(_kAnonKey, cleanKey);
      _projectUrl = cleanUrl;
      _anonKey = cleanKey;

      // مزامنة فهرس الكنترولات ورفع البيانات الحالية فور الاتصال الأول
      await syncControlProfiles();
      await pushActiveControlState();
    }

    return ok;
  }

  static Future<bool> _connectClient({
    required String url,
    required String key,
    required bool verifyQuery,
  }) async {
    try {
      await disconnect(clearSavedCredentials: false);

      final client = SupabaseClient(url, key);

      if (verifyQuery) {
        // اختبار القراءة من جدول control_states للتأكد من صحة المفتاح وإنشاء الجداول
        await client.from('control_states').select('profile_id').limit(1);
      }

      _client = client;
      _isConnected = true;
      _lastError = null;

      if (_realtimeEnabled) {
        _subscribeToRealtimeChanges();
      }
      return true;
    } catch (e) {
      _isConnected = false;
      _client = null;
      final errStr = e.toString();
      if (errStr.contains('42P01') ||
          errStr.contains('does not exist') ||
          errStr.contains('Could not find the table')) {
        _lastError =
            'تم الاتصال بالسيرفر، ولكن جداول الكنترول غير موجودة بعد! انسخ كود SQL أدناه ونفّذه في SQL Editor داخل Supabase.';
      } else if (errStr.contains('42501') ||
          errStr.contains('permission denied')) {
        _lastError =
            'تم الاتصال بالسيرفر بنجاح، ولكن يجب منح صلاحيات الوصول (GRANT) للجداول في SQL Editor داخل Supabase.';
      } else if (errStr.contains('401') ||
          errStr.contains('Invalid API key') ||
          errStr.contains('JWT')) {
        _lastError = 'مفتاح API Key غير صالح أو منتهي الصلاحية.';
      } else {
        _lastError = 'تعذر الاتصال بسيرفر Supabase: $errStr';
      }
      return false;
    }
  }

  /// قطع الاتصال وإلغاء اشتراك البث اللحظي
  static Future<void> disconnect({bool clearSavedCredentials = true}) async {
    _debounceTimer?.cancel();
    if (_realtimeChannel != null && _client != null) {
      try {
        await _client!.removeChannel(_realtimeChannel!);
      } catch (_) {}
    }
    _realtimeChannel = null;
    if (_client != null) {
      try {
        await _client!.dispose();
      } catch (_) {}
    }
    _client = null;
    _isConnected = false;

    if (clearSavedCredentials) {
      _projectUrl = '';
      _anonKey = '';
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kUrlKey);
      await prefs.remove(_kAnonKey);
    }
  }

  static Future<void> setAutoSync(bool enabled) async {
    _autoSyncEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoSyncKey, enabled);
  }

  static Future<void> setRealtimeEnabled(bool enabled) async {
    _realtimeEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRealtimeKey, enabled);

    if (isConnected) {
      if (enabled) {
        _subscribeToRealtimeChanges();
      } else if (_realtimeChannel != null) {
        await _client!.removeChannel(_realtimeChannel!);
        _realtimeChannel = null;
      }
    }
  }

  /// الاستماع اللحظي (WebSocket) لأي تعديل يتم من أي جهاز آخر متصل بنفس قاعدة البيانات
  static void _subscribeToRealtimeChanges() {
    if (_client == null) return;
    try {
      _realtimeChannel = _client!
          .channel('public:control_states')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'control_states',
            callback: (PostgresChangePayload payload) {
              _handleIncomingRealtimePayload(payload);
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Supabase Realtime subscribe error: $e');
    }
  }

  static Future<void> _handleIncomingRealtimePayload(
      PostgresChangePayload payload) async {
    try {
      final newRec = payload.newRecord;
      if (newRec.isEmpty) return;

      final activeId = DatabaseService.activeProfile?.id;
      final incomingProfileId = newRec['profile_id']?.toString();
      if (activeId == null || incomingProfileId != activeId) return;

      // تجاهل التحديث إذا كان صادراً من نفس الجلسة الحالية منعاً للتكرار
      final updatedBy = newRec['updated_by']?.toString() ?? '';
      if (updatedBy.endsWith('@$_deviceSessionId')) return;

      final payloadData = newRec['payload'];
      if (payloadData is Map) {
        await DatabaseService.applyRemoteStateFromCloud(
          Map<String, dynamic>.from(payloadData),
        );
        _markSyncedNow();
        _onRemoteDataUpdated?.call();
      }
    } catch (e) {
      debugPrint('Realtime payload processing error: $e');
    }
  }

  /// إشعار محرك السحابة بحدوث تعديل محلي لرفعه تلقائياً بعد 800 مللي ثانية (Debounce)
  static void notifyLocalDataChanged() {
    if (!isConnected || !_autoSyncEnabled) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 800), () {
      pushActiveControlState();
    });
  }

  /// رفع الحالة الكاملة للكنترول النشط حالياً إلى جدول control_states
  static Future<bool> pushActiveControlState() async {
    if (!isConnected || _client == null) return false;
    final profile = DatabaseService.activeProfile;
    if (profile == null) return false;

    _isSyncing = true;
    _lastError = null;

    try {
      final payloadMap = DatabaseService.buildExportPayloadMap(
        DatabaseService.academicYear,
        DatabaseService.semesterName,
      );

      final actorTag = '${profile.username}@$_deviceSessionId';

      await _client!.from('control_states').upsert({
        'profile_id': profile.id,
        'level_name': DatabaseService.settings.levelNameAr,
        'academic_year': DatabaseService.academicYear,
        'semester_name': DatabaseService.semesterName,
        'is_locked': DatabaseService.isResultLocked,
        'students_count': DatabaseService.getStudents().length,
        'courses_count': DatabaseService.getCourses().length,
        'payload': payloadMap,
        'updated_by': actorTag,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

      await _markSyncedNow();
      _isSyncing = false;
      return true;
    } catch (e) {
      _isSyncing = false;
      _lastError = 'فشل رفع البيانات للسحابة: $e';
      debugPrint(_lastError);
      return false;
    }
  }

  /// جلب أحدث نسخة للكنترول النشط من السحابة وتحديث الجهاز الحالي فوراً
  static Future<bool> pullActiveControlState() async {
    if (!isConnected || _client == null) return false;
    final profile = DatabaseService.activeProfile;
    if (profile == null) return false;

    _isSyncing = true;
    _lastError = null;

    try {
      final res = await _client!
          .from('control_states')
          .select('payload, updated_at')
          .eq('profile_id', profile.id)
          .maybeSingle();

      if (res != null && res['payload'] is Map) {
        await DatabaseService.applyRemoteStateFromCloud(
          Map<String, dynamic>.from(res['payload'] as Map),
        );
        await _markSyncedNow();
        _onRemoteDataUpdated?.call();
        _isSyncing = false;
        return true;
      }

      _isSyncing = false;
      return false;
    } catch (e) {
      _isSyncing = false;
      _lastError = 'فشل جلب البيانات من السحابة: $e';
      debugPrint(_lastError);
      return false;
    }
  }

  /// مزامنة قائمة حسابات الكنترول والفرق بين جميع الأجهزة المتصلة
  static Future<void> syncControlProfiles() async {
    if (!isConnected || _client == null) return;
    try {
      final localProfiles = DatabaseService.getControlProfiles();
      for (final p in localProfiles) {
        await _client!.from('control_profiles').upsert({
          'id': p.id,
          'title': p.title,
          'level_name': p.levelName,
          'level_number': p.levelNumber,
          'username': p.username,
          'pin': p.pin,
          'storage_key': p.storageKey,
          'created_at': p.createdAt,
          'use_seed_data': p.useSeedData,
        });
      }

      final rows = await _client!.from('control_profiles').select();
      final List<ControlProfile> remoteList = [];
      for (final row in rows) {
        remoteList.add(ControlProfile(
          id: row['id']?.toString() ?? 'default',
          title: row['title']?.toString() ?? 'كنترول',
          levelName: row['level_name']?.toString() ?? 'الفرقة الثالثة',
          levelNumber: (row['level_number'] as num?)?.toInt() ?? 3,
          username: row['username']?.toString() ?? 'admin',
          pin: row['pin']?.toString() ?? '2026',
          storageKey: row['storage_key']?.toString() ?? 'arish_control_db_state',
          createdAt: row['created_at']?.toString() ?? '2026/01/01',
          useSeedData: row['use_seed_data'] == true,
        ));
      }
      if (remoteList.isNotEmpty) {
        await DatabaseService.mergeRemoteProfiles(remoteList);
      }
    } catch (e) {
      debugPrint('Supabase profiles sync note: $e');
    }
  }

  static Future<void> _markSyncedNow() async {
    final now = DateTime.now();
    _lastSyncTimestamp =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastSyncKey, _lastSyncTimestamp!);
  }

  /// كود SQL الرسمي لإنشاء الجداول وتفعيل البث اللحظي في Supabase في خطوة واحدة
  static const String setupSqlScript = '''
-- 1. جدول حسابات الكنترول والفرق الدراسية
create table if not exists public.control_profiles (
  id text primary key,
  title text not null,
  level_name text not null,
  level_number int not null default 3,
  username text not null,
  pin text not null default '2026',
  storage_key text not null,
  created_at text,
  use_seed_data boolean default false,
  updated_at timestamptz default now()
);

-- 2. جدول بيانات ونتائج كل كنترول (JSONB + حقول متابعة)
create table if not exists public.control_states (
  profile_id text primary key,
  level_name text,
  academic_year text,
  semester_name text,
  is_locked boolean default false,
  students_count int default 0,
  courses_count int default 0,
  payload jsonb not null,
  updated_by text,
  updated_at timestamptz default now()
);

-- 3. تفعيل الصلاحيات والبث اللحظي (Realtime)
grant usage on schema public to anon, authenticated;
grant all privileges on table public.control_profiles to anon, authenticated;
grant all privileges on table public.control_states to anon, authenticated;

alter table public.control_profiles enable row level security;
alter table public.control_states enable row level security;

drop policy if exists "Allow all access to control_profiles" on public.control_profiles;
create policy "Allow all access to control_profiles" on public.control_profiles for all using (true) with check (true);

drop policy if exists "Allow all access to control_states" on public.control_states;
create policy "Allow all access to control_states" on public.control_states for all using (true) with check (true);

alter publication supabase_realtime add table public.control_states;
''';
}