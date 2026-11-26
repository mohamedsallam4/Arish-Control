// lib/services/supabase_service.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/control_models.dart';
import 'database_service.dart';

/// محرك المزامنة السحابية الحية وتعدد الأجهزة عبر Supabase (PostgreSQL + Realtime WebSockets)
/// يعمل بمعمارية Offline-First لضمان استمرارية العمل أوفلاين والمزامنة الفورية عند الاتصال
class SupabaseService {
  // إعدادات الربط الافتراضية لمشروعك السحابي (Zero-Config Auto Connection)
  static const String defaultProjectUrl =
      'https://jhdyabwghggiydgpatej.supabase.co';
  static const String defaultAnonKey =
      'sb_publishable_84AVrD9qJQkdw7ItcTtDWw_FHqpyTkn';

  static const String _kUrlKey = 'arish_control_supabase_url_v1';
  static const String _kAnonKey = 'arish_control_supabase_anon_v1';
  static const String _kAutoSyncKey = 'arish_control_supabase_autosync_v1';
  static const String _kRealtimeKey = 'arish_control_supabase_realtime_v1';
  static const String _kLastSyncKey = 'arish_control_supabase_last_sync_v1';

  static SupabaseClient? _client;
  static RealtimeChannel? _realtimeChannel;
  static Timer? _debouncePushTimer;

  static String _projectUrl = defaultProjectUrl;
  static String _anonKey = defaultAnonKey;
  static bool _isConnected = false;
  static bool _autoSyncEnabled = true;
  static bool _realtimeEnabled = true;
  static String? _lastSyncTimestamp;
  static String? _lastError;
  static bool _isSyncing = false;

  static final String _deviceSessionId =
      'dev_${DateTime.now().millisecondsSinceEpoch % 100000}';

  static VoidCallback? _onRemoteDataUpdated;

  // ==================== Getters ====================
  static bool get isConnected => _isConnected && _client != null;
  static String get projectUrl => _projectUrl;
  static String get anonKey => _anonKey;
  static bool get autoSyncEnabled => _autoSyncEnabled;
  static bool get realtimeEnabled => _realtimeEnabled;
  static String? get lastSyncTimestamp => _lastSyncTimestamp;
  static String? get lastError => _lastError;

  static void setOnRemoteDataUpdatedCallback(VoidCallback? callback) {
    _onRemoteDataUpdated = callback;
  }

  /// تنظيف وتصحيح رابط مشروع Supabase تلقائياً لمنع أخطاء اللصق
  static String normalizeProjectUrl(String raw) {
    var clean = raw.trim();
    while (clean.startsWith('/')) {
      clean = clean.substring(1).trim();
    }
    if (clean.isNotEmpty && !clean.startsWith('http')) {
      clean = 'https://$clean';
    }
    final uri = Uri.tryParse(clean);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      return '${uri.scheme}://${uri.host}';
    }
    clean = clean.replaceAll(RegExp(r'/rest/v1.*$'), '');
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return clean;
  }

  /// تهيئة الخدمة عند تشغيل التطبيق واستعادة الإعدادات المحفوظة أو الافتراضية
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_kUrlKey) ?? '';
      final savedKey = prefs.getString(_kAnonKey) ?? '';

      _projectUrl = savedUrl.isNotEmpty
          ? normalizeProjectUrl(savedUrl)
          : defaultProjectUrl;
      _anonKey = savedKey.isNotEmpty ? savedKey : defaultAnonKey;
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
          'يرجى إدخال رابط مشروع Supabase الأساسي فقط (مثال: https://xxxx.supabase.co) بدون /rest/v1';
      return false;
    }
    if (cleanKey.isEmpty) {
      _lastError = 'يرجى إدخال مفتاح Anon Public Key الخاص بمشروع Supabase.';
      return false;
    }

    final ok = await _connectClient(
      url: cleanUrl,
      key: cleanKey,
      verifyQuery: true,
    );

    if (ok) {
      _projectUrl = cleanUrl;
      _anonKey = cleanKey;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kUrlKey, cleanUrl);
      await prefs.setString(_kAnonKey, cleanKey);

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
      await _disposeRealtimeChannel();
      _client = SupabaseClient(url, key);

      if (verifyQuery) {
        await _client!.from('control_states').select('profile_id').limit(1);
      }

      _isConnected = true;
      if (_realtimeEnabled) {
        _subscribeToRealtimeChanges();
      }
      return true;
    } catch (e) {
      _isConnected = false;
      final errStr = e.toString();
      if (errStr.contains('42501') || errStr.contains('permission denied')) {
        _lastError =
            'تعذر الوصول للجدول (42501): يرجى تشغيل كود SQL المحدث لمنح صلاحيات الوصول (GRANT ALL ON control_profiles, control_states, published_results TO anon).';
      } else if (errStr.contains('42P01') ||
          errStr.contains('does not exist') ||
          errStr.contains('PGRST205')) {
        _lastError =
            'تم الاتصال بالسيرفر، ولكن جداول الكنترول غير منشأة بعد! اضغط على "نسخ كود SQL" وشغّله في SQL Editor داخل Supabase.';
      } else {
        _lastError = 'تعذر الاتصال بسيرفر Supabase: $e';
      }
      debugPrint(_lastError);
      return false;
    }
  }

  /// قطع الاتصال وحذف الإعدادات المحفوظة
  static Future<void> disconnect({bool clearSavedCredentials = false}) async {
    await _disposeRealtimeChannel();
    _client = null;
    _isConnected = false;
    _lastError = null;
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
    if (enabled && isConnected) {
      _subscribeToRealtimeChanges();
    } else {
      await _disposeRealtimeChannel();
    }
  }

  /// الاستماع اللحظي لتعديلات الأجهزة الأخرى عبر WebSockets مع الدمج الذكي العميق
  static void _subscribeToRealtimeChanges() {
    if (_client == null) return;
    try {
      _realtimeChannel = _client!
          .channel('arish_control_live_sync')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'control_states',
            callback: (payload) async {
              await _handleRemoteStateChange(payload.newRecord);
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Supabase Realtime subscription note: $e');
    }
  }

  static Future<void> _disposeRealtimeChannel() async {
    try {
      if (_realtimeChannel != null && _client != null) {
        await _client!.removeChannel(_realtimeChannel!);
      }
    } catch (_) {}
    _realtimeChannel = null;
  }

  static Future<void> _handleRemoteStateChange(
      Map<String, dynamic> newRec) async {
    try {
      if (newRec.isEmpty) return;
      final remoteProfileId = newRec['profile_id']?.toString();
      final updatedBy = newRec['updated_by']?.toString() ?? '';

      if (updatedBy.endsWith('@$_deviceSessionId')) return;

      final activeProf = DatabaseService.activeProfile;
      if (activeProf == null || activeProf.id != remoteProfileId) return;

      final payloadData = newRec['payload'];
      if (payloadData is Map) {
        final localPayload = DatabaseService.buildExportPayloadMap(
          DatabaseService.academicYear,
          DatabaseService.semesterName,
        );
        final mergedPayload = _deepMergePayloads(
          Map<String, dynamic>.from(payloadData),
          localPayload,
          preferRemoteOnTie: true,
        );
        await DatabaseService.applyRemoteStateFromCloud(mergedPayload);
        await _markSyncedNow();
        _onRemoteDataUpdated?.call();
      }
    } catch (e) {
      debugPrint('Realtime payload processing error: $e');
    }
  }

  /// دمج ذكي عميق (Smart Deep-Merge) يمنع فقدان أي درجة رُصدت على جهاز آخر في نفس اللحظة
  static Map<String, dynamic> _deepMergePayloads(
    Map<String, dynamic> remote,
    Map<String, dynamic> local, {
    bool preferRemoteOnTie = false,
  }) {
    final merged = Map<String, dynamic>.from(local);

    final Map<String, dynamic> mergedGrades = {};
    final remoteGrades = remote['grades'] is Map
        ? Map<String, dynamic>.from(remote['grades'] as Map)
        : <String, dynamic>{};
    final localGrades = local['grades'] is Map
        ? Map<String, dynamic>.from(local['grades'] as Map)
        : <String, dynamic>{};

    final allCourseNames = <String>{
      ...remoteGrades.keys,
      ...localGrades.keys,
    };

    for (final cName in allCourseNames) {
      final rCourse = remoteGrades[cName] is Map
          ? Map<String, dynamic>.from(remoteGrades[cName] as Map)
          : <String, dynamic>{};
      final lCourse = localGrades[cName] is Map
          ? Map<String, dynamic>.from(localGrades[cName] as Map)
          : <String, dynamic>{};

      final mergedCourseGrades = Map<String, dynamic>.from(lCourse);
      rCourse.forEach((sidStr, rEntryRaw) {
        if (rEntryRaw is Map) {
          final rEntry = Map<String, dynamic>.from(rEntryRaw);
          final lEntryRaw = lCourse[sidStr];
          if (lEntryRaw is Map) {
            final lEntry = Map<String, dynamic>.from(lEntryRaw);
            final rTs = (rEntry['updatedAtMs'] as num?)?.toInt() ?? 0;
            final lTs = (lEntry['updatedAtMs'] as num?)?.toInt() ?? 0;
            if (rTs > lTs || (rTs == lTs && preferRemoteOnTie)) {
              mergedCourseGrades[sidStr] = rEntry;
            }
          } else {
            mergedCourseGrades[sidStr] = rEntry;
          }
        }
      });
      mergedGrades[cName] = mergedCourseGrades;
    }
    merged['grades'] = mergedGrades;

    final List<dynamic> rLogs =
        remote['auditLogs'] is List ? (remote['auditLogs'] as List) : [];
    final List<dynamic> lLogs =
        local['auditLogs'] is List ? (local['auditLogs'] as List) : [];
    final Map<String, Map<String, dynamic>> logById = {};
    for (final item in [...lLogs, ...rLogs]) {
      if (item is Map && item['id'] != null) {
        logById[item['id'].toString()] = Map<String, dynamic>.from(item);
      }
    }
    final combinedLogs = logById.values.toList()
      ..sort((a, b) => (b['id']?.toString() ?? '')
          .compareTo(a['id']?.toString() ?? ''));
    merged['auditLogs'] = combinedLogs.take(300).toList();

    final List<dynamic> rAppeals =
        remote['appeals'] is List ? (remote['appeals'] as List) : [];
    final List<dynamic> lAppeals =
        local['appeals'] is List ? (local['appeals'] as List) : [];
    final Map<String, Map<String, dynamic>> appealsById = {};
    for (final item in [...rAppeals, ...lAppeals]) {
      if (item is Map && item['id'] != null) {
        appealsById[item['id'].toString()] = Map<String, dynamic>.from(item);
      }
    }
    merged['appeals'] = appealsById.values.toList();

    return merged;
  }

  /// إشعار محرك السحابة بحدوث تعديل محلي لرفعه تلقائياً بعد 800 مللي ثانية
  static void scheduleAutoPush() {
    if (!isConnected || !_autoSyncEnabled) return;
    _debouncePushTimer?.cancel();
    _debouncePushTimer = Timer(const Duration(milliseconds: 800), () {
      pushActiveControlState();
    });
  }

  /// مزامنة قائمة حسابات الكنترول والفرق بين السحابة والجهاز المحلي
  static Future<void> syncControlProfiles() async {
    if (!isConnected || _client == null) return;
    try {
      // حذف المعرّفات القديمة المكررة من السحابة إن وجدت (قبل توحيد *_default)
      try {
        await _client!
            .from('control_profiles')
            .delete()
            .inFilter('id', ['level_1', 'level_2', 'level_3', 'level_4']);
      } catch (_) {}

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
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }

      final rows = await _client!.from('control_profiles').select();
      final List<ControlProfile> remoteList = [];
      for (final r in rows) {
        remoteList.add(ControlProfile(
          id: r['id']?.toString() ?? '',
          title: r['title']?.toString() ?? '',
          levelName: r['level_name']?.toString() ?? '',
          levelNumber: (r['level_number'] as num?)?.toInt() ?? 3,
          username: r['username']?.toString() ?? 'admin',
          pin: r['pin']?.toString() ?? '2026',
          storageKey: r['storage_key']?.toString() ?? '',
          createdAt: r['created_at']?.toString() ?? '2026/01/01',
          useSeedData: r['use_seed_data'] == true,
        ));
      }
      if (remoteList.isNotEmpty) {
        await DatabaseService.importCloudProfiles(remoteList);
      }
    } catch (e) {
      debugPrint('Supabase syncControlProfiles note: $e');
    }
  }

  /// رفع حالة الكنترول النشط بالكامل إلى سحابة Supabase مع الدمج الذكي
  static Future<bool> pushActiveControlState() async {
    if (!isConnected || _client == null || _isSyncing) return false;
    final profile = DatabaseService.activeProfile;
    if (profile == null) return false;

    _isSyncing = true;
    try {
      var payloadMap = DatabaseService.buildExportPayloadMap(
        DatabaseService.academicYear,
        DatabaseService.semesterName,
      );

      try {
        final existing = await _client!
            .from('control_states')
            .select('payload')
            .eq('profile_id', profile.id)
            .maybeSingle();
        if (existing != null && existing['payload'] is Map) {
          payloadMap = _deepMergePayloads(
            Map<String, dynamic>.from(existing['payload'] as Map),
            payloadMap,
            preferRemoteOnTie: false,
          );
          await DatabaseService.applyRemoteStateFromCloud(payloadMap);
        }
      } catch (_) {}

      final actorTag =
          '${profile.username}(${DatabaseService.activeRole.code})@$_deviceSessionId';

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

  /// نشر كشف النتيجة النظيف للطلاب على السحابة (بدون أرقام سرية أو بيانات حساسة)
  static Future<({bool success, int count, String message})>
      publishResultsToCloud() async {
    if (!isConnected || _client == null) {
      return (
        success: false,
        count: 0,
        message: 'يرجى الاتصال بسيرفر Supabase أولاً لنشر النتيجة.'
      );
    }
    final profile = DatabaseService.activeProfile;
    if (profile == null) {
      return (success: false, count: 0, message: 'لا يوجد كنترول نشط حالياً.');
    }

    try {
      final students = DatabaseService.getStudents();
      final courses = DatabaseService.getCourses();
      final gradesMap = DatabaseService.getAllGradesMap();
      final nowIso = DateTime.now().toUtc().toIso8601String();

      final List<Map<String, dynamic>> rows = [];
      for (final st in students) {
        final summary = DatabaseService.calculateStudentAcademicSummary(st);
        final List<Map<String, String>> courseResults = [];

        for (final cName in st.enrolledCourses) {
          final courseObj = courses.isNotEmpty
              ? courses.firstWhere((c) => c.name == cName,
                  orElse: () => courses.first)
              : null;
          final g = gradesMap[cName]?[st.id];
          final grd = (g != null && (g.written60 != null || g.isAbsent))
              ? g.letterGrade
              : '-';
          courseResults.add({
            'code': courseObj?.code ?? cName,
            'name': cName,
            'grade': grd,
          });
        }

        rows.add({
          'record_key': '${profile.id}_${st.id}',
          'profile_id': profile.id,
          'student_id': st.id,
          'student_name': st.name,
          'department': st.department,
          'level_name': DatabaseService.settings.levelNameAr,
          'academic_year': DatabaseService.academicYear,
          'semester_name': DatabaseService.semesterName,
          'sem_gpa': double.parse(summary.semGpa.toStringAsFixed(3)),
          'cgpa': double.parse(summary.liveCgpa.toStringAsFixed(3)),
          'standing': summary.standingLabel,
          'courses_summary': courseResults,
          'published_at': nowIso,
        });
      }

      if (rows.isNotEmpty) {
        await _client!.from('published_results').upsert(rows);
      }

      DatabaseService.logAudit(
        action: '🌐 نشر النتيجة سحابياً للطلاب',
        details:
            'تم نشر نتائج عدد (${rows.length}) طالب إلى بوابة الاستعلام السحابية (Supabase Public Results).',
      );

      return (
        success: true,
        count: rows.length,
        message:
            '✅ تم نشر نتائج (${rows.length}) طالب بنجاح على بوابة الاستعلام السحابية!'
      );
    } catch (e) {
      return (
        success: false,
        count: 0,
        message:
            'تعذر النشر (تأكد من تشغيل كود SQL المحدث لإنشاء جدول published_results): $e'
      );
    }
  }

  /// استعلام الطالب عن نتيجته المعلنة برقم الجلوس (سحابياً من Supabase مع دعم البحث المحلي)
  static Future<({bool found, Map<String, dynamic>? data, String message})>
      fetchPublishedStudentResult({
    required int studentId,
    String? profileId,
  }) async {
    if (isConnected && _client != null) {
      try {
        var query = _client!
            .from('published_results')
            .select()
            .eq('student_id', studentId);
        if (profileId != null && profileId.isNotEmpty) {
          query = query.eq('profile_id', profileId);
        }
        final rows = await query.limit(1);
        if (rows.isNotEmpty) {
          return (
            found: true,
            data: Map<String, dynamic>.from(rows.first),
            message: 'تم جلب النتيجة المعتمدة من السحابة بنجاح.'
          );
        }
      } catch (e) {
        debugPrint('Cloud student lookup note: $e');
      }
    }

    // في حال عدم توفر الاتصال أو عدم الرفع السحابي بعد، نفحص قاعدة البيانات المحلية إذا كانت النتيجة معتمدة
    final localStudents = DatabaseService.getStudents();
    final foundLocal = localStudents.where((s) => s.id == studentId).toList();
    if (foundLocal.isNotEmpty && DatabaseService.isResultLocked) {
      final st = foundLocal.first;
      final summary = DatabaseService.calculateStudentAcademicSummary(st);
      final courses = DatabaseService.getCourses();
      final gradesMap = DatabaseService.getAllGradesMap();
      final List<Map<String, String>> courseResults = [];

      for (final cName in st.enrolledCourses) {
        final courseObj = courses.isNotEmpty
            ? courses.firstWhere((c) => c.name == cName,
                orElse: () => courses.first)
            : null;
        final g = gradesMap[cName]?[st.id];
        final grd = (g != null && (g.written60 != null || g.isAbsent))
            ? g.letterGrade
            : '-';
        courseResults.add({
          'code': courseObj?.code ?? cName,
          'name': cName,
          'grade': grd,
        });
      }

      return (
        found: true,
        data: {
          'student_id': st.id,
          'student_name': st.name,
          'department': st.department,
          'level_name': DatabaseService.settings.levelNameAr,
          'academic_year': DatabaseService.academicYear,
          'semester_name': DatabaseService.semesterName,
          'sem_gpa': double.parse(summary.semGpa.toStringAsFixed(3)),
          'cgpa': double.parse(summary.liveCgpa.toStringAsFixed(3)),
          'standing': summary.standingLabel,
          'courses_summary': courseResults,
        },
        message: 'تم جلب النتيجة المعتمدة من قاعدة البيانات المحلية.'
      );
    }

    return (
      found: false,
      data: null,
      message:
          'لم يتم العثور على نتيجة منشورة لرقم الجلوس ($studentId) في هذه الفرقة، أو لم يتم نشر النتيجة للطلاب بعد.'
    );
  }

  /// جلب أحدث نسخة للكنترول النشط من السحابة وتحديث الجهاز الحالي فوراً
  static Future<bool> pullActiveControlState() async {
    if (!isConnected || _client == null) return false;
    final profile = DatabaseService.activeProfile;
    if (profile == null) return false;

    try {
      final res = await _client!
          .from('control_states')
          .select()
          .eq('profile_id', profile.id)
          .maybeSingle();

      if (res != null && res['payload'] is Map) {
        final remotePayload = Map<String, dynamic>.from(res['payload'] as Map);
        final localPayload = DatabaseService.buildExportPayloadMap(
          DatabaseService.academicYear,
          DatabaseService.semesterName,
        );
        final merged = _deepMergePayloads(
          remotePayload,
          localPayload,
          preferRemoteOnTie: true,
        );
        await DatabaseService.applyRemoteStateFromCloud(merged);
        await _markSyncedNow();
        return true;
      }
      return false;
    } catch (e) {
      _lastError = 'فشل سحب البيانات من السحابة: $e';
      debugPrint(_lastError);
      return false;
    }
  }

  static Future<void> _markSyncedNow() async {
    final now = DateTime.now();
    _lastSyncTimestamp =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastSyncKey, _lastSyncTimestamp!);
  }

  /// كود SQL الجاهز لإنشاء الجداول وتفعيل الصلاحيات والبث اللحظي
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

-- 2. جدول بيانات ونتائج كل كنترول (المزامنة الحية)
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

-- 3. جدول النتائج المعلنة للطلاب (بوابة الاستعلام الإلكتروني النظيفة)
create table if not exists public.published_results (
  record_key text primary key,
  profile_id text not null,
  student_id int not null,
  student_name text not null,
  department text,
  level_name text,
  academic_year text,
  semester_name text,
  sem_gpa numeric(4,3),
  cgpa numeric(4,3),
  standing text,
  courses_summary jsonb,
  published_at timestamptz default now()
);

-- 4. تفعيل الصلاحيات والبث اللحظي (Realtime)
grant usage on schema public to anon, authenticated;
grant all privileges on table public.control_profiles to anon, authenticated;
grant all privileges on table public.control_states to anon, authenticated;
grant all privileges on table public.published_results to anon, authenticated;

alter table public.control_profiles enable row level security;
alter table public.control_states enable row level security;
alter table public.published_results enable row level security;

drop policy if exists "Allow all access to control_profiles" on public.control_profiles;
create policy "Allow all access to control_profiles" on public.control_profiles for all using (true) with check (true);

drop policy if exists "Allow all access to control_states" on public.control_states;
create policy "Allow all access to control_states" on public.control_states for all using (true) with check (true);

drop policy if exists "Allow all access to published_results" on public.published_results;
create policy "Allow all access to published_results" on public.published_results for all using (true) with check (true);

alter publication supabase_realtime add table public.control_states;
''';
}