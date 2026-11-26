// lib/services/database_service.dart
import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/control_models.dart';
import '../data/seed_level3_data.dart';
import 'storage_helper.dart';
import 'file_download_helper.dart';
import 'supabase_service.dart';

class DatabaseService {
  static const String _profilesIndexKey = 'arish_control_profiles_index_v1';
  static const String _activeProfileIdKey = 'arish_control_active_profile_id_v1';

  static List<ControlProfile> _profiles = [];
  static ControlProfile? _activeProfile;
  static ControlRole _activeRole = ControlRole.head;
  static String _storageKey = 'arish_control_db_state';

  static InstitutionSettings _settings = InstitutionSettings.defaultSettings();
  static List<CourseMetadata> _courses = [];
  static List<StudentRecord> _students = [];
  static Map<String, Map<int, GradeEntry>> _gradesMap = {};
  static List<GradeAppealEntry> _appeals = [];

  static String _academicYear = '2025/2026';
  static String _semesterName = 'الفصل الدراسي الأول (الخريف)';

  static bool _isResultLocked = false;
  static String? _lockedAt;
  static String? _lockedBy;
  static String? _lockReason;
  static List<AuditLogEntry> _auditLogs = [];

  // ==================== Getters ====================
  static String get academicYear => _academicYear;
  static String get semesterName => _semesterName;
  static InstitutionSettings get settings => _settings;
  static List<ControlProfile> getControlProfiles() =>
      List.unmodifiable(_profiles);
  static ControlProfile? get activeProfile => _activeProfile;
  static ControlRole get activeRole => _activeRole;
  static bool get isResultLocked => _isResultLocked;
  static String? get lockedAt => _lockedAt;
  static String? get lockedBy => _lockedBy;
  static String? get lockReason => _lockReason;

  static int get activeMercyGrantsCount {
    int count = 0;
    _gradesMap.forEach((_, grades) {
      grades.forEach((_, g) {
        if (g.hasGraceMarks || g.writtenGraceApplied) count++;
      });
    });
    return count;
  }

  // ==================== التهيئة وإدارة الكنترولات ====================
  static Future<void> initializeDatabase() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawIndex =
          prefs.getString(_profilesIndexKey) ?? retrieveData(_profilesIndexKey);

      if (rawIndex != null && rawIndex.isNotEmpty) {
        final decoded = jsonDecode(rawIndex);
        if (decoded is List) {
          _profiles = decoded
              .map((e) =>
                  ControlProfile.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      }
    } catch (_) {}

    if (_profiles.isEmpty) {
      _profiles = [
        ControlProfile(
          id: 'level_3_default',
          title: 'كنترول الفرقة الثالثة',
          levelName: 'الفرقة الثالثة',
          levelNumber: 3,
          username: 'admin',
          pin: '2026',
          storageKey: 'arish_control_db_state',
          createdAt: '2026/01/01',
          useSeedData: true,
        ),
        ControlProfile(
          id: 'level_1_default',
          title: 'كنترول الفرقة الأولى',
          levelName: 'الفرقة الأولى',
          levelNumber: 1,
          username: 'level1',
          pin: '2026',
          storageKey: 'arish_control_db_level_1',
          createdAt: '2026/01/01',
          useSeedData: false,
        ),
        ControlProfile(
          id: 'level_2_default',
          title: 'كنترول الفرقة الثانية',
          levelName: 'الفرقة الثانية',
          levelNumber: 2,
          username: 'level2',
          pin: '2026',
          storageKey: 'arish_control_db_level_2',
          createdAt: '2026/01/01',
          useSeedData: false,
        ),
        ControlProfile(
          id: 'level_4_default',
          title: 'كنترول الفرقة الرابعة',
          levelName: 'الفرقة الرابعة',
          levelNumber: 4,
          username: 'level4',
          pin: '2026',
          storageKey: 'arish_control_db_level_4',
          createdAt: '2026/01/01',
          useSeedData: false,
        ),
      ];
      await _saveProfilesIndex();
    } else if (_deduplicateProfiles()) {
      await _saveProfilesIndex();
    }

    _activeProfile = _profiles.first;
    await _loadProfileStorage(_activeProfile!);
  }

  /// إزالة أي حسابات كنترول مكررة تشترك في نفس storageKey أو id مع الحفاظ على الحسابات المخصصة
  static bool _deduplicateProfiles() {
    final int beforeCount = _profiles.length;
    final Map<String, ControlProfile> uniqueByKey = {};

    for (final p in _profiles) {
      final key = p.storageKey.trim().isNotEmpty ? p.storageKey.trim() : p.id;
      if (!uniqueByKey.containsKey(key)) {
        uniqueByKey[key] = p;
      } else {
        final existing = uniqueByKey[key]!;
        // تفضيل المعرّف القياسي المعتمد (*_default) لتوحيد الربط مع بوابة الطلاب
        if (!existing.id.endsWith('_default') && p.id.endsWith('_default')) {
          uniqueByKey[key] = p;
        }
      }
    }

    _profiles = uniqueByKey.values.toList();
    return _profiles.length != beforeCount;
  }

  static Future<void> _saveProfilesIndex() async {
    try {
      final encoded = jsonEncode(_profiles.map((p) => p.toJson()).toList());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profilesIndexKey, encoded);
      persistData(_profilesIndexKey, encoded);
    } catch (_) {}
  }

  static Future<void> importCloudProfiles(
      List<ControlProfile> cloudProfiles) async {
    bool changed = false;
    for (final cp in cloudProfiles) {
      if (cp.id.isEmpty) continue;
      final sameIdIdx = _profiles.indexWhere((p) => p.id == cp.id);
      final sameStorageIdx = cp.storageKey.trim().isNotEmpty
          ? _profiles.indexWhere((p) => p.storageKey == cp.storageKey)
          : -1;

      if (sameIdIdx == -1 && sameStorageIdx == -1) {
        _profiles.add(cp);
        changed = true;
      }
    }
    if (_deduplicateProfiles()) {
      changed = true;
    }
    if (changed) {
      await _saveProfilesIndex();
    }
  }

  static Future<bool> loginToControl({
    required String profileId,
    required String username,
    required String pin,
    ControlRole role = ControlRole.head,
  }) async {
    final idx = _profiles.indexWhere((p) => p.id == profileId);
    if (idx == -1) return false;
    final profile = _profiles[idx];

    final cleanUser = username.trim().toLowerCase();
    final cleanPin = pin.trim();

    bool valid = false;
    switch (role) {
      case ControlRole.head:
        valid = profile.username.trim().toLowerCase() == cleanUser &&
            profile.pin.trim() == cleanPin;
        break;
      case ControlRole.operator:
        valid = profile.operatorUsername.trim().toLowerCase() == cleanUser &&
            profile.operatorPin.trim() == cleanPin;
        break;
      case ControlRole.auditor:
        valid = profile.auditorUsername.trim().toLowerCase() == cleanUser &&
            profile.auditorPin.trim() == cleanPin;
        break;
    }

    if (!valid) return false;

    _activeProfile = profile;
    _activeRole = role;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activeProfileIdKey, profile.id);
    } catch (_) {}

    await _loadProfileStorage(profile);

    if (SupabaseService.isConnected && SupabaseService.autoSyncEnabled) {
      await SupabaseService.pullActiveControlState();
    }

    logAudit(
      action: '🔑 تسجيل دخول (${role.shortBadge})',
      details:
          'تم الدخول إلى [${profile.title}] (${_settings.levelNameAr}) بصفة: ${role.arabicTitle} | المستخدم: $username',
      actor: '$username (${role.code})',
    );
    return true;
  }

  static Future<ControlProfile> createNewControlProfile({
    required String title,
    required String levelName,
    required int levelNumber,
    required bool hasSpecialization,
    required String username,
    required String pin,
  }) async {
    final now = DateTime.now();
    final id = 'ctrl_${now.millisecondsSinceEpoch}';
    final storageKey = 'arish_control_db_$id';
    final dateStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';

    final profile = ControlProfile(
      id: id,
      title: title,
      levelName: levelName,
      levelNumber: levelNumber,
      username: username,
      pin: pin,
      storageKey: storageKey,
      createdAt: dateStr,
      useSeedData: false,
    );

    _profiles.add(profile);
    await _saveProfilesIndex();

    final initSettings = InstitutionSettings.defaultSettings(
      levelNameAr: levelName,
      levelNumber: levelNumber,
      hasSpecialization: hasSpecialization,
    );
    final initPayload = {
      'academicYear': _academicYear,
      'semesterName': _semesterName,
      'settings': initSettings.toJson(),
      'students': [],
      'courses': [],
      'grades': {},
      'auditLogs': [],
      'appeals': [],
    };
    final jsonStr = jsonEncode(initPayload);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonStr);
    } catch (_) {}
    persistData(storageKey, jsonStr);

    if (SupabaseService.isConnected) {
      await SupabaseService.syncControlProfiles();
    }

    return profile;
  }

  static Future<void> updateActiveProfileCredentials({
    required String newTitle,
    required String newUsername,
    required String newPin,
    String? newOperatorUser,
    String? newOperatorPin,
    String? newAuditorUser,
    String? newAuditorPin,
  }) async {
    if (_activeProfile == null || _activeRole != ControlRole.head) return;
    _activeProfile!.title = newTitle.trim();
    _activeProfile!.username = newUsername.trim();
    if (newPin.trim().isNotEmpty) {
      _activeProfile!.pin = newPin.trim();
    }
    if (newOperatorUser != null && newOperatorUser.trim().isNotEmpty) {
      _activeProfile!.operatorUsername = newOperatorUser.trim();
    }
    if (newOperatorPin != null && newOperatorPin.trim().isNotEmpty) {
      _activeProfile!.operatorPin = newOperatorPin.trim();
    }
    if (newAuditorUser != null && newAuditorUser.trim().isNotEmpty) {
      _activeProfile!.auditorUsername = newAuditorUser.trim();
    }
    if (newAuditorPin != null && newAuditorPin.trim().isNotEmpty) {
      _activeProfile!.auditorPin = newAuditorPin.trim();
    }

    final idx = _profiles.indexWhere((p) => p.id == _activeProfile!.id);
    if (idx != -1) {
      _profiles[idx] = _activeProfile!;
    }
    await _saveProfilesIndex();

    if (SupabaseService.isConnected) {
      await SupabaseService.syncControlProfiles();
    }

    logAudit(
      action: 'تحديث بيانات الدخول والصلاحيات',
      details:
          'تم تحديث بيانات حساب الكنترول [${_activeProfile!.title}] والأدوار الوظيفية',
    );
  }

  static Future<void> _loadProfileStorage(ControlProfile profile) async {
    _storageKey = profile.storageKey;
    _isResultLocked = false;
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;
    _auditLogs = [];
    _appeals = [];

    String? raw;
    try {
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(_storageKey);
    } catch (_) {}
    raw ??= retrieveData(_storageKey);

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _applyPayloadMap(Map<String, dynamic>.from(decoded));
          return;
        }
      } catch (_) {}
    }

    // تهيئة افتراضية في حالة عدم وجود تخزين سابق
    _settings = InstitutionSettings.defaultSettings(
      levelNameAr: profile.levelName,
      levelNumber: profile.levelNumber,
      hasSpecialization: profile.levelNumber >= 3,
    );

    if (profile.useSeedData) {
      _courses = List<CourseMetadata>.from(SeedLevel3Data.initialCourses);
      _students = List<StudentRecord>.from(SeedLevel3Data.initialStudents);
    } else {
      _courses = [];
      _students = [];
    }
    _gradesMap = {};
    _autoSave();
  }

  static void _applyPayloadMap(Map<String, dynamic> data) {
    _academicYear = data['academicYear']?.toString() ?? '2025/2026';
    _semesterName =
        data['semesterName']?.toString() ?? 'الفصل الدراسي الأول (الخريف)';
    _isResultLocked = data['isResultLocked'] == true;
    _lockedAt = data['lockedAt']?.toString();
    _lockedBy = data['lockedBy']?.toString();
    _lockReason = data['lockReason']?.toString();

    if (data['settings'] is Map) {
      _settings = InstitutionSettings.fromJson(
          Map<String, dynamic>.from(data['settings'] as Map));
    }

    if (data['auditLogs'] is List) {
      _auditLogs = (data['auditLogs'] as List)
          .map((e) =>
              AuditLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else {
      _auditLogs = [];
    }

    if (data['appeals'] is List) {
      _appeals = (data['appeals'] as List)
          .map((e) =>
              GradeAppealEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else {
      _appeals = [];
    }

    if (data['courses'] is List) {
      _courses = (data['courses'] as List)
          .map((e) =>
              CourseMetadata.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else {
      _courses = [];
    }

    if (data['students'] is List) {
      _students = (data['students'] as List)
          .map((e) =>
              StudentRecord.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else {
      _students = [];
    }

    _gradesMap = {};
    if (data['grades'] is Map) {
      (data['grades'] as Map).forEach((courseName, studentGradesMap) {
        if (studentGradesMap is Map) {
          final Map<int, GradeEntry> parsedCourseGrades = {};
          studentGradesMap.forEach((sidKey, gVal) {
            final sid = int.tryParse(sidKey.toString());
            if (sid != null && gVal is Map) {
              parsedCourseGrades[sid] = GradeEntry.fromJson(
                  Map<String, dynamic>.from(gVal));
            }
          });
          _gradesMap[courseName.toString()] = parsedCourseGrades;
        }
      });
    }
  }

  static Future<void> applyRemoteStateFromCloud(
      Map<String, dynamic> payload) async {
    _applyPayloadMap(payload);
    final jsonStr = jsonEncode(
        buildExportPayloadMap(_academicYear, _semesterName));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonStr);
    } catch (_) {}
    persistData(_storageKey, jsonStr);
  }

  // ==================== قراءة البيانات (Getters) ====================
  static List<CourseMetadata> getCourses() => List.unmodifiable(_courses);

  static List<StudentRecord> getStudents({String department = 'ALL'}) {
    if (department == 'ALL' || !_settings.hasSpecialization) {
      return List.unmodifiable(_students);
    }
    return _students.where((s) => s.department == department).toList();
  }

  static Map<String, Map<int, GradeEntry>> getAllGradesMap() => _gradesMap;

  static Map<int, GradeEntry> getGradesForCourse(String courseName) {
    return _gradesMap.putIfAbsent(courseName, () => {});
  }

  static List<AuditLogEntry> getAuditLogs() => List.unmodifiable(_auditLogs);

  static List<GradeAppealEntry> getAppeals() => List.unmodifiable(_appeals);

  // ==================== تحديث إعدادات المؤسسة ====================
  static Future<void> updateInstitutionSettings(
      InstitutionSettings newSettings) async {
    if (!_activeRole.canEditStructure) return;
    _settings = newSettings;
    if (_activeProfile != null) {
      _activeProfile!.levelName = newSettings.levelNameAr;
      _activeProfile!.levelNumber = newSettings.levelNumber;
      await _saveProfilesIndex();
    }
    logAudit(
      action: '🏛️ تحديث إعدادات المؤسسة والهيكل',
      details:
          'تم تحديث هوية [${newSettings.universityNameAr} - ${newSettings.facultyNameAr}] والفرقة [${newSettings.levelNameAr}]',
    );
    _autoSave();
  }

  // ==================== محرك حساب المعدل الفصلي والتراكمي الحي ====================
  static ({
    double semGpa,
    int semEarnedHours,
    int semRegisteredHours,
    double liveCgpa,
    int totalCumEarned,
    int failedCoursesCount,
    String standingLabel,
  }) calculateStudentAcademicSummary(StudentRecord student) {
    int semRegHours = 0;
    int semEarnedHours = 0;
    int gpaWeightHours = 0;
    double semQualityPoints = 0.0;
    int failedCoursesCount = 0;

    for (final cName in student.enrolledCourses) {
      if (_courses.isEmpty) continue;
      final course = _courses.firstWhere(
        (c) => c.name == cName,
        orElse: () => _courses.first,
      );
      semRegHours += course.creditHours;

      final g = _gradesMap[cName]?[student.id];
      if (g != null && (g.written60 != null || g.isAbsent)) {
        final isGeneral =
            course.isGeneralRequirement || course.courseType == 'GENERAL';
        if (isGeneral) {
          if (!g.isAbsent && g.total100 >= 60.0 && g.passedWrittenThreshold) {
            semEarnedHours += course.creditHours;
          } else {
            failedCoursesCount++;
          }
        } else {
          gpaWeightHours += course.creditHours;
          semQualityPoints += (g.gradePoints * course.creditHours);
          if (g.gradePoints > 0) {
            semEarnedHours += course.creditHours;
          } else {
            failedCoursesCount++;
          }
        }
      }
    }

    final semGpa =
        gpaWeightHours > 0 ? (semQualityPoints / gpaWeightHours) : 0.0;

    final prevPoints = student.previousEarnedHours * student.previousCgpa;
    final totalGpaDenominator = student.previousEarnedHours + gpaWeightHours;
    final liveCgpa = totalGpaDenominator > 0
        ? ((prevPoints + semQualityPoints) / totalGpaDenominator)
        : student.previousCgpa;
    final totalCumEarned = student.previousEarnedHours + semEarnedHours;

    String standing = 'منتظم (Good Standing)';
    if (totalCumEarned > 0 && liveCgpa < 2.0) {
      standing = 'إنذار أكاديمي (CGPA < 2.00)';
    } else if (failedCoursesCount > 0) {
      standing = 'منقول بمواد ($failedCoursesCount)';
    } else if (liveCgpa >= 3.4) {
      standing = 'ممتاز مع مرتبة الشرف';
    } else if (liveCgpa >= 3.0) {
      standing = 'جيد جداً (لائحة الشرف)';
    }

    return (
      semGpa: semGpa,
      semEarnedHours: semEarnedHours,
      semRegisteredHours:
          semRegHours > 0 ? semRegHours : student.registeredHours,
      liveCgpa: liveCgpa,
      totalCumEarned: totalCumEarned,
      failedCoursesCount: failedCoursesCount,
      standingLabel: standing,
    );
  }

  // ==================== محرك قواعد الرأفة والرفع التلقائي الذكي ====================
  static List<MercyCandidate> simulateMercyRules({
    int maxMarksPerCourse = 2,
    int maxTotalMarksPerStudent = 5,
    bool enableCoursePassRescue = true,
    bool enableWrittenThresholdRescue = true,
    bool enableCgpaProbationRescue = true,
  }) {
    final List<MercyCandidate> candidates = [];

    for (final st in _students) {
      int usedForStudent = 0;
      final beforeSummary = calculateStudentAcademicSummary(st);

      for (final cName in st.enrolledCourses) {
        if (usedForStudent >= maxTotalMarksPerStudent) break;
        if (_courses.isEmpty) continue;
        final g = _gradesMap[cName]?[st.id];
        if (g == null || g.isAbsent || g.written60 == null || g.hasGraceMarks) {
          continue;
        }

        final rawTotal = g.rawTotal100;
        final rawWritten = g.written60!;
        final remainingBudget = maxTotalMarksPerStudent - usedForStudent;
        final allowedHere = min(maxMarksPerCourse, remainingBudget);
        if (allowedHere <= 0) continue;

        // القاعدة 1: جبر عتبة التحريري (30% = 18/60) لمن مجموعه الكلي >= 60
        if (enableWrittenThresholdRescue &&
            rawTotal >= 60.0 &&
            rawWritten < 18.0) {
          final neededWritten = (18.0 - rawWritten).ceil();
          if (neededWritten > 0 && neededWritten <= allowedHere) {
            final simEntry = GradeEntry(
              directCoursework40: g.courseworkTotal40,
              written60: rawWritten,
              graceMarksAdded: neededWritten.toDouble(),
              writtenGraceApplied: true,
            );
            final afterCgpa = _simulateStudentCgpaWithOverride(
                st, cName, simEntry.gradePoints);
            candidates.add(MercyCandidate(
              studentId: st.id,
              studentName: st.name,
              department: st.department,
              courseName: cName,
              requiredGraceMarks: neededWritten,
              applyToWrittenThreshold: true,
              rescueType: 'جبر عتبة التحريري (18/60)',
              currentTotal: rawTotal,
              currentWritten: rawWritten,
              beforeGrade: g.letterGrade,
              afterGrade: simEntry.letterGrade,
              beforeCgpa: beforeSummary.liveCgpa,
              afterCgpa: afterCgpa,
            ));
            usedForStudent += neededWritten;
            continue;
          }
        }

        // القاعدة 2: إنقاذ المقرر من الرسوب (F -> D)
        if (enableCoursePassRescue &&
            rawTotal < 60.0 &&
            rawWritten >= 18.0) {
          final neededPass = (60.0 - rawTotal).ceil();
          if (neededPass > 0 && neededPass <= allowedHere) {
            final simEntry = GradeEntry(
              directCoursework40: g.courseworkTotal40,
              written60: rawWritten,
              graceMarksAdded: neededPass.toDouble(),
            );
            final afterCgpa = _simulateStudentCgpaWithOverride(
                st, cName, simEntry.gradePoints);
            candidates.add(MercyCandidate(
              studentId: st.id,
              studentName: st.name,
              department: st.department,
              courseName: cName,
              requiredGraceMarks: neededPass,
              applyToWrittenThreshold: false,
              rescueType: 'إنقاذ مقرر من الرسوب (F ➔ D)',
              currentTotal: rawTotal,
              currentWritten: rawWritten,
              beforeGrade: g.letterGrade,
              afterGrade: simEntry.letterGrade,
              beforeCgpa: beforeSummary.liveCgpa,
              afterCgpa: afterCgpa,
            ));
            usedForStudent += neededPass;
            continue;
          }
        }

        // القاعدة 3: الإنقاذ من الإنذار الأكاديمي (رفع CGPA من 1.95..1.99 إلى >= 2.00)
        if (enableCgpaProbationRescue &&
            beforeSummary.totalCumEarned > 0 &&
            beforeSummary.liveCgpa >= 1.95 &&
            beforeSummary.liveCgpa < 2.00 &&
            g.passedWrittenThreshold &&
            rawTotal >= 60.0) {
          for (int add = 1; add <= allowedHere; add++) {
            final simEntry = GradeEntry(
              directCoursework40: g.courseworkTotal40,
              written60: rawWritten,
              graceMarksAdded: add.toDouble(),
            );
            if (simEntry.gradePoints > g.gradePoints) {
              final afterCgpa = _simulateStudentCgpaWithOverride(
                  st, cName, simEntry.gradePoints);
              if (afterCgpa >= 2.00) {
                candidates.add(MercyCandidate(
                  studentId: st.id,
                  studentName: st.name,
                  department: st.department,
                  courseName: cName,
                  requiredGraceMarks: add,
                  applyToWrittenThreshold: false,
                  rescueType: 'إنقاذ من الإنذار (رفع CGPA ≥ 2.0)',
                  currentTotal: rawTotal,
                  currentWritten: rawWritten,
                  beforeGrade: g.letterGrade,
                  afterGrade: simEntry.letterGrade,
                  beforeCgpa: beforeSummary.liveCgpa,
                  afterCgpa: afterCgpa,
                ));
                usedForStudent += add;
                break;
              }
            }
          }
        }
      }
    }

    return candidates;
  }

  static double _simulateStudentCgpaWithOverride(
    StudentRecord student,
    String targetCourseName,
    double newPoints,
  ) {
    int gpaWeightHours = 0;
    double semQualityPoints = 0.0;

    for (final cName in student.enrolledCourses) {
      if (_courses.isEmpty) continue;
      final course = _courses.firstWhere(
        (c) => c.name == cName,
        orElse: () => _courses.first,
      );
      final isGeneral =
          course.isGeneralRequirement || course.courseType == 'GENERAL';
      if (isGeneral) continue;

      final g = _gradesMap[cName]?[student.id];
      if (cName == targetCourseName) {
        gpaWeightHours += course.creditHours;
        semQualityPoints += newPoints * course.creditHours;
      } else if (g != null && (g.written60 != null || g.isAbsent)) {
        gpaWeightHours += course.creditHours;
        semQualityPoints += g.gradePoints * course.creditHours;
      }
    }

    final prevPoints = student.previousEarnedHours * student.previousCgpa;
    final totalDenom = student.previousEarnedHours + gpaWeightHours;
    return totalDenom > 0
        ? ((prevPoints + semQualityPoints) / totalDenom)
        : student.previousCgpa;
  }

  static int applyApprovedMercyCandidates(List<MercyCandidate> approvedList) {
    if (_isResultLocked || !_activeRole.canApplyMercy) return 0;
    int appliedCount = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    for (final item in approvedList) {
      if (!item.isSelected) continue;
      final courseGrades = _gradesMap[item.courseName];
      final g = courseGrades?[item.studentId];
      if (g != null) {
        g.graceMarksAdded = item.requiredGraceMarks.toDouble();
        g.writtenGraceApplied = item.applyToWrittenThreshold;
        g.updatedAtMs = nowMs;
        appliedCount++;

        logAudit(
          action: '✨ تطبيق درجات رأفة',
          details:
              'طالب [${item.studentId}] ${item.studentName} | مقرر [${item.courseName}]: إضافة (+${item.requiredGraceMarks}) درجة (${item.rescueType}) | التقدير: ${item.beforeGrade} ➔ ${item.afterGrade}',
        );
      }
    }

    if (appliedCount > 0) {
      _autoSave();
    }
    return appliedCount;
  }

  static int rollbackAllMercyMarks() {
    if (_isResultLocked || !_activeRole.canApplyMercy) return 0;
    int resetCount = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    _gradesMap.forEach((courseName, grades) {
      grades.forEach((sid, g) {
        if (g.hasGraceMarks || g.writtenGraceApplied) {
          g.graceMarksAdded = 0.0;
          g.writtenGraceApplied = false;
          g.updatedAtMs = nowMs;
          resetCount++;
        }
      });
    });

    if (resetCount > 0) {
      logAudit(
        action: '↩️ تراجع عن درجات الرأفة',
        details:
            'تمت إعادة تعيين درجات الرأفة لعدد ($resetCount) مقرر وإعادتها للدرجات الخام.',
      );
      _autoSave();
    }
    return resetCount;
  }

  // ==================== إدارة الأرقام السرية (Blind Grading) ====================
  static bool hasSecretNumbers(String courseName) {
    final grades = _gradesMap[courseName];
    if (grades == null || grades.isEmpty) return false;
    return grades.values.any((g) => g.secretNumber != null);
  }

  static void generateSecretNumbersForCourse({
    required String courseName,
    int startingNumber = 1001,
    bool randomize = true,
  }) {
    if (_isResultLocked || !_activeRole.canManageSecrets) return;
    final enrolled = _students
        .where((s) => s.enrolledCourses.contains(courseName))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    if (enrolled.isEmpty) return;

    final List<int> codes =
        List.generate(enrolled.length, (i) => startingNumber + i);
    if (randomize) {
      codes.shuffle(Random());
    }

    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    for (int i = 0; i < enrolled.length; i++) {
      final sid = enrolled[i].id;
      final existing = courseGrades.putIfAbsent(sid, () => GradeEntry());
      existing.secretNumber = codes[i];
      existing.updatedAtMs = nowMs;
    }

    logAudit(
      action: '🔑 توليد أرقام سرية',
      details:
          'تم توليد (${enrolled.length}) رقم سري لمقرر [$courseName] بداية من ($startingNumber) (${randomize ? "عشوائي" : "متسلسل"}).',
    );
    _autoSave();
  }

  static int applySecretGradesBatch({
    required String courseName,
    required Map<int, double> secretToScoreMap,
  }) {
    if (_isResultLocked || !_activeRole.canManageSecrets) return 0;
    final courseGrades = _gradesMap[courseName];
    if (courseGrades == null) return 0;

    int matchedCount = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    courseGrades.forEach((sid, entry) {
      if (entry.secretNumber != null &&
          secretToScoreMap.containsKey(entry.secretNumber)) {
        final score = secretToScoreMap[entry.secretNumber]!;
        entry.written60 = score.clamp(0, 60).toDouble();
        entry.specialStatus = null;
        entry.updatedAtMs = nowMs;
        matchedCount++;
      }
    });

    if (matchedCount > 0) {
      logAudit(
        action: '🔓 فك شفرة ورصد تحريري',
        details:
            'تم فك شفرة ورصد درجات التحريري لعدد ($matchedCount) طالب في مقرر [$courseName].',
      );
      _autoSave();
    }
    return matchedCount;
  }

  // ==================== سجل التدقيق والتشميع الأمني ====================
  static bool _verifySecurityPin(String pin) {
    final clean = pin.trim();
    if (clean == '2026') return true;
    if (_activeProfile != null && clean == _activeProfile!.pin.trim()) {
      return true;
    }
    return false;
  }

  static void logAudit({
    required String action,
    required String details,
    String? actor,
  }) {
    final activeActor = actor ??
        '${_activeProfile?.username ?? _settings.controlHeadName} (${_activeRole.code})';
    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    _auditLogs.insert(
      0,
      AuditLogEntry(
        id: 'log_${now.microsecondsSinceEpoch}',
        timestamp: timeStr,
        action: action,
        details: details,
        actor: activeActor,
      ),
    );
    if (_auditLogs.length > 300) {
      _auditLogs = _auditLogs.take(300).toList();
    }
  }

  static bool lockResult({
    required String actor,
    required String pin,
    required String notes,
  }) {
    if (!_activeRole.canLockOrUnlock || !_verifySecurityPin(pin)) {
      return false;
    }
    _isResultLocked = true;
    final now = DateTime.now();
    _lockedAt =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _lockedBy = actor.isEmpty ? _settings.controlHeadName : actor;
    _lockReason = notes;

    logAudit(
      action: '🔒 تشميع واعتماد النتيجة',
      details:
          'تم قفل وتشميع النتيجة نهائياً بواسطة [$_lockedBy]. الملاحظات: $notes',
      actor: _lockedBy,
    );
    _autoSave();
    return true;
  }

  static bool unlockResult({
    required String actor,
    required String pin,
    required String reason,
  }) {
    if (!_activeRole.canLockOrUnlock || !_verifySecurityPin(pin)) {
      return false;
    }
    _isResultLocked = false;
    final unlocker = actor.isEmpty ? _settings.controlHeadName : actor;

    logAudit(
      action: '🔓 فك تشميع النتيجة',
      details:
          'تمت إعادة فتح الرصد بواسطة [$unlocker]. السبب الرسمي: ${reason.isEmpty ? "مراجعة واعتماد تعديلات" : reason}',
      actor: unlocker,
    );
    _autoSave();
    return true;
  }

  // ==================== وحدة التظلمات وإعادة الرصد (Grade Appeals) ====================
  static GradeAppealEntry submitGradeAppeal({
    required String receiptNumber,
    required StudentRecord student,
    required CourseMetadata course,
    String notes = '',
  }) {
    final g = _gradesMap[course.name]?[student.id] ?? GradeEntry();
    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final appeal = GradeAppealEntry(
      id: 'app_${now.millisecondsSinceEpoch}',
      receiptNumber: receiptNumber.trim().isEmpty
          ? 'REC-${now.millisecondsSinceEpoch % 10000}'
          : receiptNumber.trim(),
      studentId: student.id,
      studentName: student.name,
      department: student.department,
      courseName: course.name,
      courseCode: course.code,
      status: 'PENDING',
      oldCoursework: g.courseworkTotal40,
      oldWritten: g.written60 ?? 0.0,
      oldTotal: g.total100,
      oldGrade: g.letterGrade,
      newCoursework: g.courseworkTotal40,
      newWritten: g.written60 ?? 0.0,
      newTotal: g.total100,
      newGrade: g.letterGrade,
      committeeNotes: notes.trim(),
      createdAt: timeStr,
    );

    _appeals.insert(0, appeal);
    logAudit(
      action: '⚖️ تسجيل طلب تظلم',
      details:
          'إيصال رقم [${appeal.receiptNumber}] للطالب [${student.id}] ${student.name} في مقرر [${course.name}] (الدرجة الحالية: ${g.total100.toStringAsFixed(0)} / ${g.letterGrade})',
    );
    _autoSave();
    return appeal;
  }

  static bool resolveGradeAppeal({
    required String appealId,
    required bool approveAdjustment,
    required double revisedCoursework40,
    required double revisedWritten60,
    required String committeeNotes,
    required String pin,
  }) {
    if (!_activeRole.canManageAppeals || !_verifySecurityPin(pin)) {
      return false;
    }

    final idx = _appeals.indexWhere((a) => a.id == appealId);
    if (idx == -1) return false;
    final appeal = _appeals[idx];

    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final actorName = _settings.controlHeadName;

    if (approveAdjustment) {
      final courseGrades = _gradesMap.putIfAbsent(appeal.courseName, () => {});
      final existing = courseGrades[appeal.studentId] ?? GradeEntry();

      final updatedEntry = GradeEntry(
        secretNumber: existing.secretNumber,
        directCoursework40: revisedCoursework40.clamp(0, 40).toDouble(),
        written60: revisedWritten60.clamp(0, 60).toDouble(),
        specialStatus: null,
        graceMarksAdded: existing.graceMarksAdded,
        writtenGraceApplied: existing.writtenGraceApplied,
        updatedAtMs: now.millisecondsSinceEpoch,
      );

      courseGrades[appeal.studentId] = updatedEntry;

      appeal.status = 'APPROVED';
      appeal.newCoursework = updatedEntry.courseworkTotal40;
      appeal.newWritten = updatedEntry.written60 ?? 0.0;
      appeal.newTotal = updatedEntry.total100;
      appeal.newGrade = updatedEntry.letterGrade;
      appeal.committeeNotes = committeeNotes.trim();
      appeal.resolvedAt = timeStr;
      appeal.resolvedBy = actorName;

      logAudit(
        action: '⚖️ اعتماد نتيجة تظلم (تعديل درجة)',
        details:
            'قبول تظلم [${appeal.receiptNumber}] للطالب [${appeal.studentId}] ${appeal.studentName} بمقرر [${appeal.courseName}]: الدرجة ${appeal.oldTotal.toStringAsFixed(0)} (${appeal.oldGrade}) ➔ ${appeal.newTotal.toStringAsFixed(0)} (${appeal.newGrade}) | ملاحظات: ${appeal.committeeNotes}',
        actor: actorName,
      );
    } else {
      appeal.status = 'REJECTED';
      appeal.committeeNotes = committeeNotes.trim().isEmpty
          ? 'تمت مراجعة كراسة الإجابة وجمع الدرجات وتأكدت مطابقتها تماماً.'
          : committeeNotes.trim();
      appeal.resolvedAt = timeStr;
      appeal.resolvedBy = actorName;

      logAudit(
        action: '⚖️ رفض تظلم (مطابقة الدرجة)',
        details:
            'رفض تظلم [${appeal.receiptNumber}] للطالب [${appeal.studentId}] ${appeal.studentName} بمقرر [${appeal.courseName}] لثبوت صحة الرصد والجمع.',
        actor: actorName,
      );
    }

    _autoSave();
    return true;
  }

  // ==================== متابعة المتعثرين والإنذارات ومواد الرسوب ====================
  static List<
      ({
        StudentRecord student,
        double liveCgpa,
        int consecutiveProbations,
        List<String> failedCourses,
        String riskLevel,
      })> getProbationAndAtRiskStudents({String department = 'ALL'}) {
    final target = getStudents(department: department);
    final List<
        ({
          StudentRecord student,
          double liveCgpa,
          int consecutiveProbations,
          List<String> failedCourses,
          String riskLevel,
        })> list = [];

    for (final st in target) {
      final summary = calculateStudentAcademicSummary(st);
      final List<String> failedNames = [];

      for (final cName in st.enrolledCourses) {
        final g = _gradesMap[cName]?[st.id];
        if (g != null &&
            (g.isAbsent || (g.written60 != null && g.gradePoints == 0))) {
          failedNames.add('$cName (${g.letterGrade})');
        }
      }

      final isProbation =
          summary.totalCumEarned > 0 && summary.liveCgpa < 2.0;
      if (isProbation || failedNames.isNotEmpty) {
        final totalProb = isProbation
            ? (st.consecutiveProbationCount + 1)
            : st.consecutiveProbationCount;
        String risk = 'متابعة مواد رسوب';
        if (totalProb >= 3) {
          risk = 'خطر الفصل لاستنفاد الفرص ($totalProb إنذارات)';
        } else if (totalProb == 2) {
          risk = 'إنذار أكاديمي ثانٍ (تخفيض العبء إلى 14س)';
        } else if (totalProb == 1) {
          risk = 'إنذار أكاديمي أول (CGPA < 2.0)';
        }

        list.add((
          student: st,
          liveCgpa: summary.liveCgpa,
          consecutiveProbations: totalProb,
          failedCourses: failedNames,
          riskLevel: risk,
        ));
      }
    }

    list.sort((a, b) => a.liveCgpa.compareTo(b.liveCgpa));
    return list;
  }

  // ==================== إدارة الطلاب (CRUD + Batch Import) ====================
  static void addStudent(StudentRecord student) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _students.removeWhere((s) => s.id == student.id);
    _students.add(student);
    _students.sort((a, b) => a.id.compareTo(b.id));
    logAudit(
      action: '👤 إضافة طالب',
      details:
          'تم قيد الطالب [${student.id}] ${student.name} (${student.department})',
    );
    _autoSave();
  }

  static void updateStudent(StudentRecord student) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    final idx = _students.indexWhere((s) => s.id == student.id);
    if (idx != -1) {
      _students[idx] = student;
    } else {
      _students.add(student);
    }
    _students.sort((a, b) => a.id.compareTo(b.id));
    logAudit(
      action: '✏️ تعديل سجل طالب',
      details:
          'تحديث بيانات وتسجيل الطالب [${student.id}] ${student.name} (${student.enrolledCourses.length} مقررات)',
    );
    _autoSave();
  }

  static void deleteStudent(int studentId) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _students.removeWhere((s) => s.id == studentId);
    _gradesMap.forEach((_, grades) => grades.remove(studentId));
    logAudit(
      action: '🗑️ حذف طالب',
      details: 'تم حذف الطالب رقم الجلوس [$studentId] من قاعدة بيانات الكنترول',
    );
    _autoSave();
  }

  static void importStudentsBatch(List<StudentRecord> imported,
      {bool replaceAll = false}) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    if (replaceAll) {
      _students = List<StudentRecord>.from(imported);
      _gradesMap.clear();
    } else {
      for (final st in imported) {
        final idx = _students.indexWhere((s) => s.id == st.id);
        if (idx != -1) {
          _students[idx] = st;
        } else {
          _students.add(st);
        }
      }
    }
    _students.sort((a, b) => a.id.compareTo(b.id));
    logAudit(
      action: '📥 استيراد طلاب (Excel)',
      details:
          'تم استيراد (${imported.length}) طالب (${replaceAll ? "إحلال كامل للدفعة" : "دمج وتحديث"})',
    );
    _autoSave();
  }

  // ==================== إدارة المقررات والفصول ====================
  static void addCourse(CourseMetadata course) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _courses.removeWhere((c) => c.name == course.name);
    _courses.add(course);
    logAudit(
      action: '📚 إضافة مقرر',
      details:
          'تمت إضافة مقرر [${course.code} - ${course.name}] (${course.creditHours} ساعات)',
    );
    _autoSave();
  }

  static void updateCourse(CourseMetadata course) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    final idx = _courses.indexWhere((c) => c.id == course.id);
    if (idx != -1) {
      final oldName = _courses[idx].name;
      _courses[idx] = course;
      if (oldName != course.name) {
        if (_gradesMap.containsKey(oldName)) {
          _gradesMap[course.name] = _gradesMap.remove(oldName)!;
        }
        for (int i = 0; i < _students.length; i++) {
          final st = _students[i];
          if (st.enrolledCourses.contains(oldName)) {
            final updatedCourses = st.enrolledCourses
                .map((c) => c == oldName ? course.name : c)
                .toList();
            _students[i] = StudentRecord(
              id: st.id,
              name: st.name,
              department: st.department,
              status: st.status,
              levelLabel: st.levelLabel,
              previousEarnedHours: st.previousEarnedHours,
              previousCgpa: st.previousCgpa,
              registeredHours: st.registeredHours,
              enrolledCourses: updatedCourses,
              consecutiveProbationCount: st.consecutiveProbationCount,
            );
          }
        }
      }
    } else {
      _courses.add(course);
    }
    logAudit(
      action: '✏️ تعديل مقرر',
      details: 'تم تحديث بيانات مقرر [${course.code} - ${course.name}]',
    );
    _autoSave();
  }

  static void deleteCourse(String courseName) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _courses.removeWhere((c) => c.name == courseName);
    _gradesMap.remove(courseName);
    for (int i = 0; i < _students.length; i++) {
      final st = _students[i];
      if (st.enrolledCourses.contains(courseName)) {
        final updatedCourses =
            st.enrolledCourses.where((c) => c != courseName).toList();
        _students[i] = StudentRecord(
          id: st.id,
          name: st.name,
          department: st.department,
          status: st.status,
          levelLabel: st.levelLabel,
          previousEarnedHours: st.previousEarnedHours,
          previousCgpa: st.previousCgpa,
          registeredHours: st.registeredHours,
          enrolledCourses: updatedCourses,
          consecutiveProbationCount: st.consecutiveProbationCount,
        );
      }
    }
    logAudit(
      action: '🗑️ حذف مقرر',
      details: 'تم حذف مقرر [$courseName] من الكنترول',
    );
    _autoSave();
  }

  static void rolloverToNewSemester({
    required String newAcademicYear,
    required String newSemesterName,
    required bool carryForwardGpa,
  }) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;

    if (carryForwardGpa) {
      for (int i = 0; i < _students.length; i++) {
        final st = _students[i];
        final summary = calculateStudentAcademicSummary(st);
        final isProbation =
            summary.totalCumEarned > 0 && summary.liveCgpa < 2.0;
        final newProbCount =
            isProbation ? (st.consecutiveProbationCount + 1) : 0;

        _students[i] = StudentRecord(
          id: st.id,
          name: st.name,
          department: st.department,
          status: st.status,
          levelLabel: st.levelLabel,
          previousEarnedHours: summary.totalCumEarned,
          previousCgpa:
              double.parse(summary.liveCgpa.toStringAsFixed(3)),
          registeredHours: 0,
          enrolledCourses: [],
          consecutiveProbationCount: newProbCount,
        );
      }
    }

    _academicYear = newAcademicYear;
    _semesterName = newSemesterName;
    _gradesMap.clear();
    _appeals.clear();

    logAudit(
      action: '🔄 ترحيل وفتح فصل دراسي جديد',
      details:
          'تم فتح [$newSemesterName] للعام الجامعي [$newAcademicYear] (${carryForwardGpa ? "مع ترحيل المعدلات التراكمية" : "بدون ترحيل"})',
    );
    _autoSave();
  }

  // ==================== حفظ وتحديث الدرجات ====================
  static void saveGrade({
    required String courseName,
    required int studentId,
    required GradeEntry grade,
  }) {
    if (_isResultLocked || !_activeRole.canEditGrades) return;
    grade.updatedAtMs = DateTime.now().millisecondsSinceEpoch;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    courseGrades[studentId] = grade;
    _autoSave();
  }

  static void saveBatchGrades({
    required String courseName,
    required Map<int, GradeEntry> newGrades,
  }) {
    if (_isResultLocked || !_activeRole.canEditGrades) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    newGrades.forEach((sid, g) {
      g.updatedAtMs = nowMs;
      final existing = courseGrades[sid];
      if (existing != null && existing.secretNumber != null) {
        g.secretNumber ??= existing.secretNumber;
      }
      courseGrades[sid] = g;
    });
    logAudit(
      action: '📊 استيراد دفعة درجات',
      details:
          'تم رصد درجات (${newGrades.length}) طالب آلياً في مقرر [$courseName]',
    );
    _autoSave();
  }

  // ==================== الحفظ المحلي والنسخ الاحتياطي JSON ====================
  static Map<String, dynamic> buildExportPayloadMap(
      String year, String semester) {
    return {
      'academicYear': year,
      'semesterName': semester,
      'isResultLocked': _isResultLocked,
      'lockedAt': _lockedAt,
      'lockedBy': _lockedBy,
      'lockReason': _lockReason,
      'settings': _settings.toJson(),
      'studentsCount': _students.length,
      'coursesCount': _courses.length,
      'auditLogs': _auditLogs.map((e) => e.toJson()).toList(),
      'appeals': _appeals.map((e) => e.toJson()).toList(),
      'students': _students.map((s) => s.toJson()).toList(),
      'courses': _courses.map((c) => c.toJson()).toList(),
      'grades': _gradesMap.map((cName, sMap) => MapEntry(
            cName,
            sMap.map((sid, g) => MapEntry(sid.toString(), g.toJson())),
          )),
    };
  }

  static String getBackupJsonString(String year, String semester) {
    return const JsonEncoder.withIndent('  ')
        .convert(buildExportPayloadMap(year, semester));
  }

  static void exportDatabaseBackup(String year, String semester) {
    final jsonStr = getBackupJsonString(year, semester);
    final safeLevel = _settings.levelNameAr.replaceAll(' ', '_');
    final safeYear = year.replaceAll('/', '_');
    final ts = DateTime.now().millisecondsSinceEpoch;
    downloadFile(
      content: jsonStr,
      fileName: 'نسخة_احتياطية_كنترول_${safeLevel}_${safeYear}_$ts.json',
      mimeType: 'application/json',
    );
  }

  static Map<String, dynamic> restoreDatabaseFromJson(String jsonStr) {
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map) {
        return {'success': false, 'message': 'صيغة ملف JSON غير صالحة.'};
      }
      final map = Map<String, dynamic>.from(decoded);
      if (!map.containsKey('students') || !map.containsKey('courses')) {
        return {
          'success': false,
          'message': 'الملف لا يحتوي على جداول الطلاب والمقررات الخاصة بالكنترول.'
        };
      }

      _applyPayloadMap(map);
      logAudit(
        action: '♻️ استعادة نسخة احتياطية (JSON)',
        details:
            'تم استرجاع (${_students.length}) طالب و(${_courses.length}) مقرر بنجاح.',
      );
      _autoSave();

      return {
        'success': true,
        'studentsCount': _students.length,
        'coursesCount': _courses.length,
        'year': _academicYear,
        'semester': _semesterName,
      };
    } catch (e) {
      return {'success': false, 'message': 'تعذر قراءة الملف: $e'};
    }
  }

  static void _autoSave() {
    try {
      final jsonStr =
          jsonEncode(buildExportPayloadMap(_academicYear, _semesterName));
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString(_storageKey, jsonStr);
      });
      persistData(_storageKey, jsonStr);
      SupabaseService.scheduleAutoPush();
    } catch (_) {}
  }
}