// lib/services/supabase_service.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/control_models.dart';
import 'database_service.dart';

/// محرك المزامنة السحابية الحية وتعدد الأجهزة عبر Supabase (PostgreSQL + Realtime WebSockets)
class SupabaseService {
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
  static Timer? _periodicPollTimer;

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
            'تعذر الوصول للجدول (42501): يرجى تشغيل كود SQL المحدث لمنح صلاحيات الوصول.';
      } else if (errStr.contains('42P01') ||
          errStr.contains('does not exist') ||
          errStr.contains('PGRST205')) {
        _lastError =
            'تم الاتصال بالسيرفر، ولكن جداول الكنترول غير منشأة بعد! اضغط على "نسخ كود SQL" وشغّله في SQL Editor.';
      } else {
        _lastError = 'تعذر الاتصال بسيرفر Supabase: $e';
      }
      debugPrint(_lastError);
      return false;
    }
  }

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

  static void _subscribeToRealtimeChanges() {
    if (_client == null) return;
    _startPeriodicSyncPoll();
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

  static void _startPeriodicSyncPoll() {
    _periodicPollTimer?.cancel();
    if (!_realtimeEnabled || !isConnected) return;
    _periodicPollTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (!isConnected || !_realtimeEnabled || _isSyncing) return;
      try {
        final profile = DatabaseService.activeProfile;
        if (profile == null) return;
        final row = await _client!
            .from('control_states')
            .select('profile_id, updated_by, payload')
            .eq('profile_id', profile.id)
            .maybeSingle();
        if (row != null) {
          final updatedBy = row['updated_by']?.toString() ?? '';
          if (updatedBy.endsWith('@$_deviceSessionId')) return;
          if (row['payload'] is Map) {
            await _handleRemoteStateChange({
              'profile_id': row['profile_id'],
              'updated_by': updatedBy,
              'payload': row['payload'],
            });
          }
        }
      } catch (_) {}
    });
  }

  static Future<void> _disposeRealtimeChannel() async {
    _periodicPollTimer?.cancel();
    _periodicPollTimer = null;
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

    final List<dynamic> rArchives =
        remote['archives'] is List ? (remote['archives'] as List) : [];
    final List<dynamic> lArchives =
        local['archives'] is List ? (local['archives'] as List) : [];
    final Map<String, Map<String, dynamic>> archivesById = {};
    for (final item in [...lArchives, ...rArchives]) {
      if (item is Map && item['id'] != null) {
        archivesById[item['id'].toString()] = Map<String, dynamic>.from(item);
      }
    }
    final combinedArchives = archivesById.values.toList()
      ..sort((a, b) => (b['id']?.toString() ?? '')
          .compareTo(a['id']?.toString() ?? ''));
    merged['archives'] = combinedArchives;

    return merged;
  }

  static void scheduleAutoPush() {
    if (!isConnected || !_autoSyncEnabled) return;
    _debouncePushTimer?.cancel();
    _debouncePushTimer = Timer(const Duration(milliseconds: 800), () {
      pushActiveControlState();
    });
  }

  static Future<void> syncControlProfiles() async {
    if (!isConnected || _client == null) return;
    try {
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
          final grd = (g != null && (g.written60 != null || g.hasSpecialStatus))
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
        final grd = (g != null && (g.written60 != null || g.hasSpecialStatus))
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

  /// جلب طلبات الرصد المعلقة الواردة من بوابة أعضاء هيئة التدريس (doctor_submissions)
  static Future<List<Map<String, dynamic>>> fetchPendingDoctorSubmissions() async {
    if (!isConnected || _client == null) return [];
    final profile = DatabaseService.activeProfile;
    if (profile == null) return [];

    try {
      final rows = await _client!
          .from('doctor_submissions')
          .select()
          .eq('profile_id', profile.id)
          .eq('status', 'PENDING')
          .order('submitted_at', ascending: false);
      return rows.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      debugPrint('fetchPendingDoctorSubmissions note: $e');
      return [];
    }
  }

  /// اعتماد ودمج رصد أستاذ المادة في قاعدة بيانات الكنترول
  static Future<int> approveAndMergeDoctorSubmission(
      Map<String, dynamic> submission) async {
    if (DatabaseService.isResultLocked) return 0;
    final courseName = submission['course_name']?.toString() ?? '';
    final mode = submission['grading_mode']?.toString() ?? 'COURSEWORK';
    final entries = submission['entries'] is List
        ? (submission['entries'] as List)
        : <dynamic>[];

    if (courseName.isEmpty || entries.isEmpty) return 0;

    final existingCourseGrades = DatabaseService.getGradesForCourse(courseName);
    int mergedCount = 0;

    if (mode == 'SECRET_WRITTEN') {
      final Map<int, double> secretMap = {};
      for (final item in entries) {
        if (item is Map) {
          final sec = int.tryParse(item['secret']?.toString() ?? '');
          final wr = double.tryParse(item['written']?.toString() ?? '');
          if (sec != null && wr != null) {
            secretMap[sec] = wr;
          }
        }
      }
      mergedCount = DatabaseService.applySecretGradesBatch(
        courseName: courseName,
        secretToScoreMap: secretMap,
      );
    } else {
      final Map<int, GradeEntry> cwBatch = {};
      for (final item in entries) {
        if (item is Map) {
          final sid = int.tryParse(item['student_id']?.toString() ?? '');
          final cw = double.tryParse(item['cw40']?.toString() ?? '');
          if (sid != null && cw != null) {
            final prev = existingCourseGrades[sid] ?? GradeEntry();
            cwBatch[sid] = GradeEntry(
              secretNumber: prev.secretNumber,
              directCoursework40: cw.clamp(0, 40).toDouble(),
              written60: prev.written60,
              specialStatus: prev.specialStatus,
              graceMarksAdded: prev.graceMarksAdded,
              writtenGraceApplied: prev.writtenGraceApplied,
            );
            mergedCount++;
          }
        }
      }
      if (cwBatch.isNotEmpty) {
        DatabaseService.saveBatchGrades(
            courseName: courseName, newGrades: cwBatch);
      }
    }

    if (isConnected && _client != null && submission['id'] != null) {
      try {
        await _client!
            .from('doctor_submissions')
            .update({'status': 'APPROVED'})
            .eq('id', submission['id']);
      } catch (_) {}
    }

    DatabaseService.logAudit(
      action: '👨‍🏫 اعتماد رصد بوابة الأساتذة',
      details:
          'تم اعتماد ودمج ($mergedCount) درجة لمقرر [$courseName] (نوع الرصد: $mode) من د/ ${submission['instructor_name'] ?? "عضو هيئة التدريس"}.',
    );
    return mergedCount;
  }

  static Future<void> rejectDoctorSubmission(String submissionId) async {
    if (!isConnected || _client == null) return;
    try {
      await _client!
          .from('doctor_submissions')
          .update({'status': 'REJECTED'})
          .eq('id', submissionId);
    } catch (_) {}
  }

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

  /// توليد ملف HTML تفاعلي مستقل لأعضاء هيئة التدريس مربوط تلقائياً بسيرفر Supabase الحالي
  static String buildDoctorPortalHtml() {
    final activeUrl =
        _projectUrl.isNotEmpty ? _projectUrl : defaultProjectUrl;
    final activeKey = _anonKey.isNotEmpty ? _anonKey : defaultAnonKey;
    final univ = DatabaseService.settings.universityNameAr;
    final fac = DatabaseService.settings.facultyNameAr;

    return '''<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>بوابة أعضاء هيئة التدريس — رصد الدرجات السحابي | $univ</title>
  <style>
    * { box-sizing: border-box; font-family: "Segoe UI", Tahoma, Arial, sans-serif; }
    body { margin: 0; min-height: 100vh; background: linear-gradient(135deg, #060B14 0%, #0F172A 55%, #0F766E 100%); color: #F8FAFC; display: flex; align-items: center; justify-content: center; padding: 20px; }
    .card { width: 100%; max-width: 900px; background: #111C33; border: 1.5px solid rgba(20, 184, 166, 0.5); border-radius: 22px; padding: 26px; box-shadow: 0 20px 50px rgba(0, 0, 0, 0.45); }
    .header { text-align: center; border-bottom: 1px solid #233554; padding-bottom: 14px; margin-bottom: 18px; }
    .header h1 { margin: 0; font-size: 20px; color: #5EEAD4; }
    .header p { margin: 5px 0 0; font-size: 13px; color: #94A3B8; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; margin-bottom: 14px; }
    label { display: block; font-size: 12px; color: #CBD5E1; margin-bottom: 5px; font-weight: bold; }
    select, input, textarea { width: 100%; padding: 10px 12px; border-radius: 10px; border: 1px solid #233554; background: #0A1120; color: #FFFFFF; font-size: 13.5px; }
    input[type="number"] { text-align: center; font-weight: bold; color: #5EEAD4; }
    .table-wrap { max-height: 360px; overflow-y: auto; border: 1px solid #233554; border-radius: 12px; margin-top: 12px; background: #0B1324; }
    table { width: 100%; border-collapse: collapse; }
    th, td { border-bottom: 1px solid #1E293B; padding: 9px 10px; text-align: center; font-size: 13px; }
    th { background: #0F766E; color: #FFFFFF; position: sticky; top: 0; z-index: 2; }
    .btn-submit { width: 100%; padding: 14px; border-radius: 12px; border: none; background: #0D9488; color: #FFFFFF; font-weight: bold; font-size: 15px; cursor: pointer; margin-top: 14px; }
    .badge-info { background: rgba(56, 189, 248, 0.12); border: 1px solid #0284C7; color: #7DD3FC; padding: 10px 12px; border-radius: 10px; font-size: 12.5px; margin-bottom: 12px; }
    .msg { margin-top: 14px; padding: 12px; border-radius: 10px; font-size: 13px; font-weight: bold; display: none; }
    .msg-ok { background: rgba(16, 185, 129, 0.16); border: 1px solid #10B981; color: #6EE7B7; }
    .msg-err { background: rgba(239, 68, 68, 0.16); border: 1px solid #EF4444; color: #FCA5A5; }
  </style>
</head>
<body>
  <div class="card">
    <div class="header">
      <h1>بوابة أعضاء هيئة التدريس — رصد وإرسال الدرجات للكنترول</h1>
      <p>$fac — $univ (ربط سحابي مباشر مع لجنة الكنترول)</p>
    </div>
    <div class="badge-info" id="syncBanner">⏳ جاري تحميل قائمة المقررات والطلاب تلقائياً من سيرفر الكنترول...</div>
    <div class="grid">
      <div><label>1. اختر الفرقة الدراسية</label><select id="profileSelect" onchange="loadLevelFromCloud()"><option value="level_1_default">الفرقة الأولى</option><option value="level_2_default">الفرقة الثانية</option><option value="level_3_default" selected>الفرقة الثالثة</option><option value="level_4_default">الفرقة الرابعة</option></select></div>
      <div><label>2. اختر المقرر الدراسي</label><select id="courseSelect" onchange="renderStudentsTable()"><option value="">-- جاري التحميل --</option></select></div>
      <div><label>3. نوع الرصد المرسل</label><select id="gradingMode" onchange="renderStudentsTable()"><option value="COURSEWORK">أعمال السنة (من 40 درجة) — برقم الجلوس</option><option value="SECRET_WRITTEN">الامتحان التحريري (من 60 درجة) — بالرقم السري</option></select></div>
      <div><label>4. رمز التفويض السري للمقرر</label><input type="password" id="portalPin" placeholder="الرمز الافتراضي: 2026" /></div>
    </div>
    <div id="tableContainer" class="table-wrap" style="display:none;"><table><thead id="tableHead"></thead><tbody id="tableBody"></tbody></table></div>
    <button class="btn-submit" onclick="submitGradesToControl()">🚀 إرسال كشف الدرجات لاعتماده في الكنترول</button>
    <div id="statusMsg" class="msg"></div>
  </div>
  <script>
    const SUPABASE_URL = '$activeUrl';
    const SUPABASE_KEY = '$activeKey';
    let currentPayload = null;
    async function loadLevelFromCloud() {
      const profileId = document.getElementById('profileSelect').value;
      const banner = document.getElementById('syncBanner');
      const courseSelect = document.getElementById('courseSelect');
      const tableContainer = document.getElementById('tableContainer');
      banner.textContent = '⏳ جاري جلب المقررات وكشوف الطلاب من سيرفر الكنترول...';
      courseSelect.innerHTML = '<option value="">-- جاري التحميل --</option>';
      tableContainer.style.display = 'none';
      try {
        const res = await fetch(`\${SUPABASE_URL}/rest/v1/control_states?profile_id=eq.\${encodeURIComponent(profileId)}&select=payload`, {
          headers: { 'apikey': SUPABASE_KEY, 'Authorization': `Bearer \${SUPABASE_KEY}` }
        });
        const rows = await res.json();
        if (!Array.isArray(rows) || rows.length === 0 || !rows[0].payload) {
          currentPayload = null;
          banner.textContent = '⚠️ لم يتم مزامنة بيانات هذه الفرقة بعد.';
          return;
        }
        currentPayload = rows[0].payload;
        const courses = currentPayload.courses || [];
        courseSelect.innerHTML = '';
        courses.forEach((c, idx) => {
          const opt = document.createElement('option');
          opt.value = c.name;
          opt.textContent = `\${c.code} — \${c.name} (\${c.instructor || 'هيئة التدريس'})`;
          if (idx === 0) opt.selected = true;
          courseSelect.appendChild(opt);
        });
        banner.textContent = `✅ متصل بسيرفر الكنترول | تم تحميل (\${courses.length}) مقرر و (\${(currentPayload.students || []).length}) طالب.`;
        renderStudentsTable();
      } catch (e) { banner.textContent = '❌ تعذر الاتصال بالسيرفر.'; }
    }
    function renderStudentsTable() {
      const courseName = document.getElementById('courseSelect').value;
      const mode = document.getElementById('gradingMode').value;
      const tableContainer = document.getElementById('tableContainer');
      const thead = document.getElementById('tableHead');
      const tbody = document.getElementById('tableBody');
      if (!currentPayload || !courseName) { tableContainer.style.display = 'none'; return; }
      const students = (currentPayload.students || []).filter(s => Array.isArray(s.enrolledCourses) && s.enrolledCourses.includes(courseName)).sort((a, b) => a.id - b.id);
      const courseGrades = (currentPayload.grades && currentPayload.grades[courseName]) || {};
      tbody.innerHTML = '';
      if (mode === 'SECRET_WRITTEN') {
        thead.innerHTML = '<tr><th>م</th><th>الرقم السري لكراسة الإجابة</th><th>الدرجة التحريري (من 60)</th></tr>';
        const secretRows = [];
        students.forEach(st => {
          const g = courseGrades[String(st.id)];
          if (g && g.secretNumber != null) secretRows.push({ secret: g.secretNumber, written: g.written60 ?? '' });
        });
        secretRows.sort((a, b) => a.secret - b.secret);
        secretRows.forEach((r, i) => {
          tbody.innerHTML += `<tr><td>\${i + 1}</td><td style="font-weight:900; color:#F59E0B;">\${r.secret}</td><td><input type="number" class="grade-input" data-key="\${r.secret}" min="0" max="60" step="0.5" value="\${r.written}" placeholder="0 - 60" /></td></tr>`;
        });
      } else {
        thead.innerHTML = '<tr><th>م</th><th>رقم الجلوس</th><th>اسم الطالب</th><th>الشعبة</th><th>درجة أعمال السنة (من 40)</th></tr>';
        students.forEach((st, i) => {
          const g = courseGrades[String(st.id)];
          let cw = g && g.directCoursework40 != null ? g.directCoursework40 : '';
          tbody.innerHTML += `<tr><td>\${i + 1}</td><td style="font-weight:900; color:#38BDF8;">\${st.id}</td><td style="text-align:right; font-weight:bold;">\${st.name}</td><td>\${st.department}</td><td><input type="number" class="grade-input" data-key="\${st.id}" min="0" max="40" step="0.5" value="\${cw}" placeholder="0 - 40" /></td></tr>`;
        });
      }
      tableContainer.style.display = 'block';
    }
    async function submitGradesToControl() {
      const profileId = document.getElementById('profileSelect').value;
      const courseName = document.getElementById('courseSelect').value;
      const gradingMode = document.getElementById('gradingMode').value;
      const pin = document.getElementById('portalPin').value.trim();
      const msgBox = document.getElementById('statusMsg');
      msgBox.style.display = 'none';
      if (pin !== '2026') { msgBox.className = 'msg msg-err'; msgBox.textContent = '❌ رمز التفويض السري غير صحيح (الافتراضي: 2026).'; msgBox.style.display = 'block'; return; }
      const entries = [];
      document.querySelectorAll('.grade-input').forEach(inp => {
        const val = inp.value.trim();
        if (val !== '') {
          const k = parseInt(inp.getAttribute('data-key'), 10);
          const sc = parseFloat(val);
          if (!isNaN(k) && !isNaN(sc)) entries.push(gradingMode === 'SECRET_WRITTEN' ? { secret: k, written: sc } : { student_id: k, cw40: sc });
        }
      });
      if (entries.length === 0) { msgBox.className = 'msg msg-err'; msgBox.textContent = 'يرجى إدخال درجة واحدة على الأقل.'; msgBox.style.display = 'block'; return; }
      const courseObj = (currentPayload && currentPayload.courses || []).find(c => c.name === courseName);
      const res = await fetch(`\${SUPABASE_URL}/rest/v1/doctor_submissions`, {
        method: 'POST',
        headers: { 'apikey': SUPABASE_KEY, 'Authorization': `Bearer \${SUPABASE_KEY}`, 'Content-Type': 'application/json', 'Prefer': 'return=minimal' },
        body: JSON.stringify({ id: 'sub_' + Date.now(), profile_id: profileId, course_code: courseObj ? courseObj.code : courseName, course_name: courseName, instructor_name: courseObj ? courseObj.instructor : 'هيئة التدريس', grading_mode: gradingMode, entries: entries, status: 'PENDING' })
      });
      if (res.ok) { msgBox.className = 'msg msg-ok'; msgBox.textContent = `✅ تم إرسال (\${entries.length}) درجة لمقرر [\${courseName}] للكنترول بنجاح!`; msgBox.style.display = 'block'; }
    }
    window.addEventListener('DOMContentLoaded', loadLevelFromCloud);
  </script>
</body>
</html>''';
  }

  /// كود SQL الجاهز لإنشاء الجداول وتفعيل الصلاحيات وبوابة الأساتذة والطلاب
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

-- 4. جدول رصد أعضاء هيئة التدريس المعلق للمراجعة (بوابة الأساتذة)
create table if not exists public.doctor_submissions (
  id text primary key,
  profile_id text not null,
  course_code text not null,
  course_name text not null,
  instructor_name text,
  grading_mode text default 'COURSEWORK',
  entries jsonb not null,
  status text default 'PENDING',
  submitted_at timestamptz default now()
);

-- 5. تفعيل الصلاحيات والبث اللحظي (Realtime)
grant usage on schema public to anon, authenticated;
grant all privileges on table public.control_profiles to anon, authenticated;
grant all privileges on table public.control_states to anon, authenticated;
grant all privileges on table public.published_results to anon, authenticated;
grant all privileges on table public.doctor_submissions to anon, authenticated;

alter table public.control_profiles enable row level security;
alter table public.control_states enable row level security;
alter table public.published_results enable row level security;
alter table public.doctor_submissions enable row level security;

drop policy if exists "Allow all access to control_profiles" on public.control_profiles;
create policy "Allow all access to control_profiles" on public.control_profiles for all using (true) with check (true);

drop policy if exists "Allow all access to control_states" on public.control_states;
create policy "Allow all access to control_states" on public.control_states for all using (true) with check (true);

drop policy if exists "Allow all access to published_results" on public.published_results;
create policy "Allow all access to published_results" on public.published_results for all using (true) with check (true);

drop policy if exists "Allow all access to doctor_submissions" on public.doctor_submissions;
create policy "Allow all access to doctor_submissions" on public.doctor_submissions for all using (true) with check (true);

alter publication supabase_realtime add table public.control_states;
''';
}