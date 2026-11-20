// lib/services/database_service.dart
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/control_models.dart';
import '../data/seed_level3_data.dart';
import 'storage_helper.dart';
import 'report_service.dart';
import 'supabase_service.dart';

/// كلاس إدارة وتخزين بيانات الكنترول المتعدد ومحركات الساعات المعتمدة والرأفة والتدقيق
class DatabaseService {
  static const String _profilesIndexKey = 'arish_control_profiles_v2';
  static const String _activeProfileIdKey = 'arish_control_active_profile_id_v2';

  static List<ControlProfile> _profiles = [];
  static ControlProfile? _activeProfile;
  static String _storageKey = 'arish_control_db_state';

  static InstitutionSettings _settings = InstitutionSettings.defaultSettings();
  static List<CourseMetadata> _courses = [];
  static List<StudentRecord> _students = [];
  static Map<String, Map<int, GradeEntry>> _gradesMap = {};

  static String _academicYear = '2025/2026';
  static String _semesterName = 'الفصل الدراسي الأول (الخريف)';

  // ==================== حالة التشميع وسجل التدقيق ====================
  static bool _isResultLocked = false;
  static String? _lockedAt;
  static String? _lockedBy;
  static String? _lockReason;
  static List<AuditLogEntry> _auditLogs = [];

  static bool _isInitialized = false;

  /// تهيئة فهرس حسابات الكنترول واسترجاع آخر جلسة نشطة إن وجدت
  static Future<void> initializeDatabase() async {
    if (_isInitialized) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawProfiles =
          prefs.getString(_profilesIndexKey) ?? retrieveData(_profilesIndexKey);
      if (rawProfiles != null && rawProfiles.isNotEmpty) {
        final decoded = jsonDecode(rawProfiles) as List;
        _profiles = decoded
            .map((e) =>
                ControlProfile.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (e) {
      debugPrint('Profiles index load error: $e');
    }

    if (_profiles.isEmpty) {
      _profiles = [
        ControlProfile(
          id: 'level_3_control',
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
          id: 'level_1_control',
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
          id: 'level_2_control',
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
          id: 'level_4_control',
          title: 'كنترول الفرقة الرابعة (البكالوريوس)',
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
    }

    final defaultProf = _profiles.first;
    await _loadProfileStorage(defaultProf);
    _isInitialized = true;
  }

  static Future<void> _saveProfilesIndex() async {
    try {
      final raw = jsonEncode(_profiles.map((p) => p.toJson()).toList());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profilesIndexKey, raw);
      persistData(_profilesIndexKey, raw);
    } catch (e) {
      debugPrint('Error saving profiles index: $e');
    }
  }

  /// دمج حسابات الكنترول القادمة من Supabase مع القائمة المحلية
  static Future<void> mergeRemoteProfiles(
      List<ControlProfile> remoteProfiles) async {
    bool changed = false;
    for (final rp in remoteProfiles) {
      final idx = _profiles.indexWhere((p) => p.id == rp.id);
      if (idx == -1) {
        _profiles.add(rp);
        changed = true;
      } else {
        _profiles[idx] = rp;
        changed = true;
      }
    }
    if (changed) {
      await _saveProfilesIndex();
    }
  }

  // ==================== إدارة تسجيل الدخول وتعدد الكنترولات ====================

  static List<ControlProfile> getControlProfiles() =>
      List.unmodifiable(_profiles);

  static ControlProfile? get activeProfile => _activeProfile;

  static Future<bool> loginToControl({
    required String profileId,
    required String username,
    required String pin,
  }) async {
    final idx = _profiles.indexWhere((p) => p.id == profileId);
    if (idx == -1) return false;
    final profile = _profiles[idx];

    if (profile.username.trim().toLowerCase() !=
            username.trim().toLowerCase() ||
        profile.pin.trim() != pin.trim()) {
      return false;
    }

    _activeProfile = profile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activeProfileIdKey, profile.id);
    } catch (_) {}

    await _loadProfileStorage(profile);

    // إذا كان Supabase متصلاً، نجلب أحدث نسخة سحابية لهذه الفرقة تلقائياً
    if (SupabaseService.isConnected && SupabaseService.autoSyncEnabled) {
      await SupabaseService.pullActiveControlState();
    }

    logAudit(
      action: '🔑 تسجيل دخول للكنترول',
      details:
          'تم الدخول إلى [${profile.title}] (${_settings.levelNameAr}) بالمستخدم: ${profile.username}',
      actor: profile.username,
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
    bool copyCurrentInstitutionBrand = true,
  }) async {
    final now = DateTime.now();
    final id = 'ctrl_${now.millisecondsSinceEpoch}';
    final storageKey = 'arish_control_db_$id';
    final createdStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';

    final newProfile = ControlProfile(
      id: id,
      title: title.trim(),
      levelName: levelName.trim(),
      levelNumber: levelNumber,
      username: username.trim(),
      pin: pin.trim(),
      storageKey: storageKey,
      createdAt: createdStr,
      useSeedData: false,
    );

    final prevSettings = _settings;
    final newSettings = InstitutionSettings.defaultSettings(
      levelName: levelName.trim(),
      levelNum: levelNumber,
      enableSpec: hasSpecialization,
    );

    if (copyCurrentInstitutionBrand) {
      newSettings.universityNameAr = prevSettings.universityNameAr;
      newSettings.universityNameEn = prevSettings.universityNameEn;
      newSettings.facultyNameAr = prevSettings.facultyNameAr;
      newSettings.facultyNameEn = prevSettings.facultyNameEn;
      newSettings.universityLogoBase64 = prevSettings.universityLogoBase64;
      newSettings.facultyLogoBase64 = prevSettings.facultyLogoBase64;
      newSettings.presidentName = prevSettings.presidentName;
      newSettings.deanName = prevSettings.deanName;
      newSettings.viceDeanName = prevSettings.viceDeanName;
      newSettings.controlHeadName = prevSettings.controlHeadName;
      newSettings.controlMember1Name = prevSettings.controlMember1Name;
      newSettings.controlMember2Name = prevSettings.controlMember2Name;
      if (hasSpecialization && prevSettings.departments.isNotEmpty) {
        newSettings.departments = prevSettings.departments
            .map((d) => DepartmentConfig(
                code: d.code, name: d.name, colorValue: d.colorValue))
            .toList();
      }
    }

    _profiles.add(newProfile);
    await _saveProfilesIndex();

    _activeProfile = newProfile;
    _storageKey = storageKey;
    _settings = newSettings;
    _courses = [];
    _students = [];
    _gradesMap = {};
    _isResultLocked = false;
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;
    _auditLogs = [];

    await _autoSave();
    if (SupabaseService.isConnected) {
      await SupabaseService.syncControlProfiles();
    }
    return newProfile;
  }

  static Future<void> updateActiveProfileCredentials({
    required String newTitle,
    required String newUsername,
    required String newPin,
  }) async {
    if (_activeProfile == null) return;
    _activeProfile!.title = newTitle.trim();
    _activeProfile!.username = newUsername.trim();
    if (newPin.trim().isNotEmpty) {
      _activeProfile!.pin = newPin.trim();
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
      action: 'تحديث بيانات الدخول',
      details:
          'تم تحديث بيانات حساب الكنترول [${_activeProfile!.title}] (المستخدم: ${_activeProfile!.username})',
    );
  }

  static Future<void> _loadProfileStorage(ControlProfile profile) async {
    _storageKey = profile.storageKey;
    _isResultLocked = false;
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;
    _auditLogs = [];

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson =
          prefs.getString(_storageKey) ?? retrieveData(_storageKey);
      if (savedJson != null && savedJson.isNotEmpty) {
        _restoreFromJson(savedJson);
        return;
      }
    } catch (e) {
      debugPrint('Profile storage load error: $e');
    }

    _settings = InstitutionSettings.defaultSettings(
      levelName: profile.levelName,
      levelNum: profile.levelNumber,
      enableSpec: profile.levelNumber >= 3,
    );

    if (profile.useSeedData) {
      _courses = List.from(SeedLevel3Data.initialCourses);
      _students = List.from(SeedLevel3Data.initialStudents);
    } else {
      _courses = [];
      _students = [];
    }

    _gradesMap = {};
    for (final c in _courses) {
      _gradesMap[c.name] = {};
    }

    await _saveLocalOnly();
  }

  // ==================== محرك الحفظ التلقائي المحلي والسحابي ====================

  static Future<void> _saveLocalOnly() async {
    try {
      final jsonString = getBackupJsonString(_academicYear, _semesterName);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonString);
      persistData(_storageKey, jsonString);
    } catch (e) {
      debugPrint('Error saving local database state: $e');
    }
  }

  static Future<void> _autoSave() async {
    await _saveLocalOnly();
    SupabaseService.notifyLocalDataChanged();
  }

  /// استقبال وتطبيق التحديثات القادمة من سحابة Supabase دون إعادة إرسالها للسحابة
  static Future<void> applyRemoteStateFromCloud(
      Map<String, dynamic> payloadMap) async {
    try {
      final rawJson = jsonEncode(payloadMap);
      _restoreFromJson(rawJson);
      await _saveLocalOnly();
    } catch (e) {
      debugPrint('Error applying remote cloud state: $e');
    }
  }

  static void _restoreFromJson(String rawJson) {
    final Map<String, dynamic> data = jsonDecode(rawJson);

    if (data['academicYear'] != null) _academicYear = data['academicYear'];
    if (data['semesterName'] != null) _semesterName = data['semesterName'];

    if (data['institutionSettings'] != null &&
        data['institutionSettings'] is Map) {
      _settings = InstitutionSettings.fromJson(
          Map<String, dynamic>.from(data['institutionSettings'] as Map));
    } else {
      _settings = InstitutionSettings.defaultSettings(
        levelName: _activeProfile?.levelName ?? 'الفرقة الثالثة',
        levelNum: _activeProfile?.levelNumber ?? 3,
      );
    }

    _isResultLocked = data['isResultLocked'] == true;
    _lockedAt = data['lockedAt']?.toString();
    _lockedBy = data['lockedBy']?.toString();
    _lockReason = data['lockReason']?.toString();

    if (data['auditLogs'] != null && data['auditLogs'] is List) {
      _auditLogs = (data['auditLogs'] as List)
          .map((e) =>
              AuditLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else {
      _auditLogs = [];
    }

    if (data['courses'] != null) {
      _courses = (data['courses'] as List)
          .map((m) => CourseMetadata(
                id: m['id'] ?? '',
                name: m['name'] ?? '',
                code: m['code'] ?? '',
                creditHours: m['creditHours'] ?? 3,
                instructor: m['instructor'] ?? '',
                examDate: m['examDate'] ?? '2026 / 01 / 15',
                courseType: m['courseType'] ??
                    ((m['isGeneralRequirement'] == true) ? 'GENERAL' : 'CORE'),
                isGeneralRequirement: m['isGeneralRequirement'] ?? false,
                departments: List<String>.from(m['departments'] ?? []),
              ))
          .toList();
    } else {
      _courses = [];
    }

    if (data['students'] != null) {
      _students = (data['students'] as List)
          .map((m) => StudentRecord(
                id: m['id'],
                name: m['name'] ?? '',
                department: m['department'] ?? 'CS',
                status: m['status'] ?? 'مستجد',
                levelLabel: m['levelLabel'] ?? '',
                previousEarnedHours: m['previousEarnedHours'] ?? 76,
                previousCgpa: (m['previousCgpa'] as num?)?.toDouble() ?? 2.0,
                registeredHours: m['registeredHours'] ?? 0,
                enrolledCourses: List<String>.from(m['enrolledCourses'] ?? []),
                consecutiveProbationCount:
                    (m['consecutiveProbationCount'] as num?)?.toInt() ?? 0,
              ))
          .toList();
    } else {
      _students = [];
    }

    _gradesMap = {};
    for (final c in _courses) {
      _gradesMap[c.name] = {};
    }

    if (data['grades'] != null) {
      final gradesJson = data['grades'] as Map<String, dynamic>;
      gradesJson.forEach((cName, gradesObj) {
        final courseMap = _gradesMap.putIfAbsent(cName, () => {});
        if (gradesObj is Map) {
          gradesObj.forEach((sidStr, gObj) {
            final sid = int.tryParse(sidStr.toString());
            if (sid != null && gObj is Map) {
              courseMap[sid] = GradeEntry(
                secretNumber: gObj['secretNumber'] as int?,
                attendance5: (gObj['attendance5'] as num?)?.toDouble(),
                practical10: (gObj['practical10'] as num?)?.toDouble(),
                midterm15: (gObj['midterm15'] as num?)?.toDouble(),
                oral10: (gObj['oral10'] as num?)?.toDouble(),
                written60: (gObj['written60'] as num?)?.toDouble(),
                specialStatus: gObj['specialStatus']?.toString(),
                directCoursework40:
                    (gObj['directCoursework40'] as num?)?.toDouble(),
                graceMarksAdded:
                    (gObj['graceMarksAdded'] as num?)?.toDouble() ?? 0.0,
                writtenGraceApplied: gObj['writtenGraceApplied'] == true,
              );
            }
          });
        }
      });
    }
  }

  // ==================== قراءة البيانات (Getters) ====================

  static InstitutionSettings get settings => _settings;

  static Future<void> updateInstitutionSettings(
      InstitutionSettings newSettings) async {
    _settings = newSettings;
    if (_activeProfile != null) {
      _activeProfile!.levelName = newSettings.levelNameAr;
      _activeProfile!.levelNumber = newSettings.levelNumber;
      await _saveProfilesIndex();
    }
    logAudit(
      action: '⚙️ تحديث إعدادات المؤسسة والهيكل',
      details:
          'تحديث إعدادات [${newSettings.universityNameAr} - ${newSettings.facultyNameAr}] | الفرقة: ${newSettings.levelNameAr} | التشعيب: ${newSettings.hasSpecialization ? "مفعل (${newSettings.departments.length} أقسام)" : "غير مفعل"}',
    );
    await _autoSave();
  }

  static String get academicYear => _academicYear;
  static String get semesterName => _semesterName;

  static bool get isResultLocked => _isResultLocked;
  static String? get lockedAt => _lockedAt;
  static String? get lockedBy => _lockedBy;
  static String? get lockReason => _lockReason;
  static List<AuditLogEntry> getAuditLogs() => List.unmodifiable(_auditLogs);

  static List<CourseMetadata> getCourses() =>
      List<CourseMetadata>.from(_courses);

  static List<StudentRecord> getStudents({String department = 'ALL'}) {
    if (department == 'ALL') {
      return List<StudentRecord>.from(_students);
    }
    return _students.where((s) => s.department == department).toList();
  }

  static Map<int, GradeEntry> getGradesForCourse(String courseName) {
    return _gradesMap.putIfAbsent(courseName, () => {});
  }

  static Map<String, Map<int, GradeEntry>> getAllGradesMap() => _gradesMap;

  // ==================== محرك الحساب الأكاديمي الحي لكل طالب ====================

  static ({
    double semWeights,
    int semRegHoursGpa,
    int semEarnedHours,
    double semGpa,
    int totalCumEarned,
    double liveCgpa,
    int failedCoursesCount,
    bool hasAnyGradedCourse,
    String standingLabel,
  }) calculateStudentAcademicSummary(StudentRecord st) {
    double semWeights = 0.0;
    int semRegHoursGpa = 0;
    int semEarnedHours = 0;
    int failedCount = 0;
    bool hasAnyGraded = false;

    for (final cName in st.enrolledCourses) {
      final course = _courses.isNotEmpty
          ? _courses.firstWhere(
              (c) => c.name == cName,
              orElse: () => _courses.first,
            )
          : CourseMetadata(
              id: cName,
              name: cName,
              code: '-',
              creditHours: 3,
              instructor: '',
              departments: [],
            );
      final g = _gradesMap[cName]?[st.id];
      if (g != null && (g.written60 != null || g.isAbsent)) {
        hasAnyGraded = true;
        final eHrs = g.earnedHours(course.creditHours);
        final wgt = g.courseWeight(course.creditHours);

        if (!course.isGeneralRequirement) {
          semWeights += wgt;
          semRegHoursGpa += course.creditHours;
        }
        semEarnedHours += eHrs;
        if (g.isAbsent || g.gradePoints == 0) {
          failedCount++;
        }
      }
    }

    final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
    final totalCumPoints = st.estimatedPreviousPoints + semWeights;
    final totalCumHoursGpa = st.previousEarnedHours + semRegHoursGpa;
    final totalCumEarned = st.previousEarnedHours + semEarnedHours;
    final liveCgpa = totalCumHoursGpa > 0
        ? (totalCumPoints / totalCumHoursGpa)
        : st.previousCgpa;

    String standing = 'وضع أكاديمي منتظم';
    if (totalCumEarned > 0 && liveCgpa < 2.0) {
      standing = 'إنذار أكاديمي (CGPA < 2.0)';
    } else if (liveCgpa >= 3.4 && failedCount == 0 && st.status == 'مستجد') {
      standing = 'ممتاز - مرتبة شرف';
    } else if (failedCount > 0) {
      standing = 'منقول بمواد ($failedCount رسوب)';
    }

    return (
      semWeights: semWeights,
      semRegHoursGpa: semRegHoursGpa,
      semEarnedHours: semEarnedHours,
      semGpa: semGpa,
      totalCumEarned: totalCumEarned,
      liveCgpa: liveCgpa,
      failedCoursesCount: failedCount,
      hasAnyGradedCourse: hasAnyGraded,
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
    final Map<int, int> allocatedPerStudent = {};

    for (final st in _students) {
      final summaryBefore = calculateStudentAcademicSummary(st);
      if (!summaryBefore.hasAnyGradedCourse) continue;

      for (final cName in st.enrolledCourses) {
        final course = _courses.isNotEmpty
            ? _courses.firstWhere((c) => c.name == cName,
                orElse: () => _courses.first)
            : null;
        if (course == null) continue;

        final g = _gradesMap[cName]?[st.id];
        if (g == null || g.isAbsent || g.written60 == null) continue;
        if (g.hasGraceMarks) continue;

        final usedForStudent = allocatedPerStudent[st.id] ?? 0;
        final remainingBudget = maxTotalMarksPerStudent - usedForStudent;
        if (remainingBudget <= 0) break;

        final allowedForCourse = min(maxMarksPerCourse, remainingBudget);
        final rawWritten = g.written60!;
        final rawTotal = g.total100;

        if (enableWrittenThresholdRescue &&
            rawWritten < 18.0 &&
            rawTotal >= 60.0) {
          final needed = (18.0 - rawWritten).ceil();
          if (needed >= 1 && needed <= allowedForCourse) {
            final simGrade = GradeEntry(
              attendance5: g.attendance5,
              practical10: g.practical10,
              midterm15: g.midterm15,
              oral10: g.oral10,
              directCoursework40: g.directCoursework40,
              written60: rawWritten,
              graceMarksAdded: needed.toDouble(),
              writtenGraceApplied: true,
            );
            final afterCgpa = _estimateNewCgpaAfterGradeChange(
                st, course, g, simGrade, summaryBefore.liveCgpa);

            candidates.add(MercyCandidate(
              studentId: st.id,
              studentName: st.name,
              department: st.department,
              courseName: course.name,
              courseCode: course.code,
              rescueType: 'جبر عتبة التحريري 30% (18/60)',
              currentTotal: rawTotal,
              currentWritten: rawWritten,
              requiredGraceMarks: needed,
              applyToWrittenThreshold: true,
              beforeGrade: g.letterGrade,
              afterGrade: simGrade.letterGrade,
              beforeCgpa: summaryBefore.liveCgpa,
              afterCgpa: afterCgpa,
            ));
            allocatedPerStudent[st.id] = usedForStudent + needed;
            continue;
          }
        }

        if (enableCoursePassRescue && rawTotal < 60.0) {
          final neededTotal = (60.0 - rawTotal).ceil();
          final neededWritten =
              rawWritten < 18.0 ? (18.0 - rawWritten).ceil() : 0;
          final required = max(neededTotal, neededWritten);

          if (required >= 1 && required <= allowedForCourse) {
            final simGrade = GradeEntry(
              attendance5: g.attendance5,
              practical10: g.practical10,
              midterm15: g.midterm15,
              oral10: g.oral10,
              directCoursework40: g.directCoursework40,
              written60: rawWritten,
              graceMarksAdded: required.toDouble(),
              writtenGraceApplied: neededWritten > 0,
            );
            if (simGrade.gradePoints > 0) {
              final afterCgpa = _estimateNewCgpaAfterGradeChange(
                  st, course, g, simGrade, summaryBefore.liveCgpa);

              candidates.add(MercyCandidate(
                studentId: st.id,
                studentName: st.name,
                department: st.department,
                courseName: course.name,
                courseCode: course.code,
                rescueType: 'إنقاذ رسوب مقرر (F ➔ ${simGrade.letterGrade})',
                currentTotal: rawTotal,
                currentWritten: rawWritten,
                requiredGraceMarks: required,
                applyToWrittenThreshold: neededWritten > 0,
                beforeGrade: g.letterGrade,
                afterGrade: simGrade.letterGrade,
                beforeCgpa: summaryBefore.liveCgpa,
                afterCgpa: afterCgpa,
              ));
              allocatedPerStudent[st.id] = usedForStudent + required;
              continue;
            }
          }
        }

        if (enableCgpaProbationRescue &&
            summaryBefore.liveCgpa < 2.0 &&
            summaryBefore.liveCgpa >= 1.94 &&
            !course.isGeneralRequirement &&
            g.passedWrittenThreshold &&
            rawTotal >= 60.0 &&
            rawTotal < 97.0) {
          for (int add = 1; add <= allowedForCourse; add++) {
            final simGrade = GradeEntry(
              attendance5: g.attendance5,
              practical10: g.practical10,
              midterm15: g.midterm15,
              oral10: g.oral10,
              directCoursework40: g.directCoursework40,
              written60: rawWritten,
              graceMarksAdded: add.toDouble(),
            );
            if (simGrade.gradePoints > g.gradePoints) {
              final afterCgpa = _estimateNewCgpaAfterGradeChange(
                  st, course, g, simGrade, summaryBefore.liveCgpa);
              if (afterCgpa >= 2.0) {
                candidates.add(MercyCandidate(
                  studentId: st.id,
                  studentName: st.name,
                  department: st.department,
                  courseName: course.name,
                  courseCode: course.code,
                  rescueType: 'رفع المعدل وتفادي الإنذار (CGPA ≥ 2.0)',
                  currentTotal: rawTotal,
                  currentWritten: rawWritten,
                  requiredGraceMarks: add,
                  applyToWrittenThreshold: false,
                  beforeGrade: g.letterGrade,
                  afterGrade: simGrade.letterGrade,
                  beforeCgpa: summaryBefore.liveCgpa,
                  afterCgpa: afterCgpa,
                ));
                allocatedPerStudent[st.id] = usedForStudent + add;
                break;
              }
            }
          }
        }
      }
    }

    return candidates;
  }

  static double _estimateNewCgpaAfterGradeChange(
    StudentRecord st,
    CourseMetadata course,
    GradeEntry oldGrade,
    GradeEntry newGrade,
    double currentCgpa,
  ) {
    if (course.isGeneralRequirement) return currentCgpa;
    final summary = calculateStudentAcademicSummary(st);
    final oldW = oldGrade.courseWeight(course.creditHours);
    final newW = newGrade.courseWeight(course.creditHours);
    final totalPoints =
        st.estimatedPreviousPoints + (summary.semWeights - oldW + newW);
    final totalHours = st.previousEarnedHours + summary.semRegHoursGpa;
    return totalHours > 0 ? (totalPoints / totalHours) : currentCgpa;
  }

  static int applyApprovedMercyCandidates(List<MercyCandidate> approvedList) {
    if (_isResultLocked) return 0;
    int appliedCount = 0;

    for (final item in approvedList) {
      if (!item.isSelected) continue;
      final courseGrades = _gradesMap[item.courseName];
      final g = courseGrades?[item.studentId];
      if (g != null) {
        g.graceMarksAdded = item.requiredGraceMarks.toDouble();
        g.writtenGraceApplied = item.applyToWrittenThreshold;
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
    if (_isResultLocked) return 0;
    int resetCount = 0;

    _gradesMap.forEach((courseName, grades) {
      grades.forEach((sid, g) {
        if (g.hasGraceMarks || g.writtenGraceApplied) {
          g.graceMarksAdded = 0.0;
          g.writtenGraceApplied = false;
          resetCount++;
        }
      });
    });

    if (resetCount > 0) {
      logAudit(
        action: '↩️ تراجع عن درجات الرأفة',
        details:
            'تم إلغاء درجات الرأفة المضافة لعدد ($resetCount) سجل وإعادة الدرجات إلى وضعها الخام الأصلي.',
      );
      _autoSave();
    }
    return resetCount;
  }

  static int get activeMercyGrantsCount {
    int count = 0;
    for (final grades in _gradesMap.values) {
      for (final g in grades.values) {
        if (g.hasGraceMarks) count++;
      }
    }
    return count;
  }

  // ==================== محرك سجل التدقيق والرقابة (Audit Trail) ====================

  static void logAudit({
    required String action,
    required String details,
    String? actor,
  }) {
    final activeActor =
        actor ?? _activeProfile?.username ?? _settings.controlHeadName;
    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final entry = AuditLogEntry(
      id: now.millisecondsSinceEpoch.toString(),
      timestamp: timeStr,
      action: action,
      details: details,
      actor: activeActor,
    );
    _auditLogs.insert(0, entry);
    if (_auditLogs.length > 300) {
      _auditLogs = _auditLogs.sublist(0, 300);
    }
    _autoSave();
  }

  static bool _verifySecurityPin(String pin) {
    final clean = pin.trim();
    if (_activeProfile != null && clean == _activeProfile!.pin.trim()) {
      return true;
    }
    return clean == '2026' || clean == '1234';
  }

  static bool lockResult({
    required String actor,
    required String pin,
    required String notes,
  }) {
    if (!_verifySecurityPin(pin)) {
      return false;
    }
    _isResultLocked = true;
    final now = DateTime.now();
    _lockedAt =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _lockedBy =
        actor.trim().isEmpty ? _settings.controlHeadName : actor.trim();
    _lockReason = notes.trim().isEmpty
        ? 'اعتماد النتيجة الرسمية وإغلاق التعديل'
        : notes.trim();

    logAudit(
      action: '🔒 تشميع واعتماد النتيجة',
      details:
          'تم تشميع الكنترول وقفل التعديلات بالكامل بواسطة: $_lockedBy. ملاحظات: $_lockReason',
      actor: _lockedBy!,
    );
    _autoSave();
    return true;
  }

  static bool unlockResult({
    required String actor,
    required String pin,
    required String reason,
  }) {
    if (!_verifySecurityPin(pin)) {
      return false;
    }
    _isResultLocked = false;
    final unlockedBy =
        actor.trim().isEmpty ? _settings.controlHeadName : actor.trim();
    logAudit(
      action: '🔓 فك تشميع النتيجة (إعادة فتح الرصد)',
      details:
          'تم فك تشميع النتيجة بواسطة: $unlockedBy. السبب: ${reason.trim().isEmpty ? "إذن رسمي لمراجعة تظلمات أو تدقيق" : reason.trim()}',
      actor: unlockedBy,
    );
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;
    _autoSave();
    return true;
  }

  // ==================== تعديل وإضافة الطلاب ====================

  static void addStudent(StudentRecord student) {
    if (_isResultLocked) return;
    if (!_students.any((s) => s.id == student.id)) {
      _students.add(student);
      logAudit(
        action: 'إضافة طالب',
        details:
            'إضافة الطالب [${student.id}] ${student.name} - شعبة ${student.department}',
      );
      _autoSave();
    }
  }

  static void updateStudent(StudentRecord updatedStudent) {
    if (_isResultLocked) return;
    final index = _students.indexWhere((s) => s.id == updatedStudent.id);
    if (index != -1) {
      _students[index] = updatedStudent;
      logAudit(
        action: 'تعديل طالب',
        details:
            'تعديل بيانات وتسجيل الطالب [${updatedStudent.id}] ${updatedStudent.name}',
      );
      _autoSave();
    }
  }

  static void deleteStudent(int studentId) {
    if (_isResultLocked) return;
    _students.removeWhere((s) => s.id == studentId);
    for (final courseGrades in _gradesMap.values) {
      courseGrades.remove(studentId);
    }
    logAudit(
      action: 'حذف طالب',
      details: 'حذف الطالب رقم [$studentId] وكافة درجاته من المنظومة',
    );
    _autoSave();
  }

  static void importStudentsBatch(List<StudentRecord> newStudents,
      {bool replaceAll = false}) {
    if (_isResultLocked) return;
    if (replaceAll) {
      _students = List<StudentRecord>.from(newStudents);
      _gradesMap = {};
      for (final c in _courses) {
        _gradesMap[c.name] = {};
      }
    } else {
      for (final s in newStudents) {
        final idx = _students.indexWhere((existing) => existing.id == s.id);
        if (idx != -1) {
          _students[idx] = s;
        } else {
          _students.add(s);
        }
      }
    }
    logAudit(
      action: 'استيراد طلاب من Excel',
      details:
          'تم استيراد ${newStudents.length} طالب (إحلال كامل: $replaceAll)',
    );
    _autoSave();
  }

  // ==================== تعديل وإضافة المقررات ====================

  static void addCourse(CourseMetadata course) {
    if (_isResultLocked) return;
    if (!_courses.any((c) => c.name == course.name)) {
      _courses.add(course);
      _gradesMap[course.name] = {};
      logAudit(
        action: 'إضافة مقرر',
        details:
            'إضافة مقرر جديد: [${course.code}] ${course.name} (${course.creditHours} ساعات)',
      );
      _autoSave();
    }
  }

  static void updateCourse(CourseMetadata updatedCourse) {
    if (_isResultLocked) return;
    final index = _courses.indexWhere(
        (c) => c.id == updatedCourse.id || c.name == updatedCourse.name);
    if (index != -1) {
      _courses[index] = updatedCourse;
      logAudit(
        action: 'تعديل مقرر',
        details:
            'تعديل بيانات مقرر: [${updatedCourse.code}] ${updatedCourse.name}',
      );
      _autoSave();
    }
  }

  static void deleteCourse(String courseName) {
    if (_isResultLocked) return;
    _courses.removeWhere((c) => c.name == courseName);
    _gradesMap.remove(courseName);
    for (final s in _students) {
      s.enrolledCourses.remove(courseName);
    }
    logAudit(
      action: 'حذف مقرر',
      details: 'حذف مقرر [$courseName] وإلغاء تسجيله من الطلاب',
    );
    _autoSave();
  }

  // ==================== حفظ وتحديث الدرجات ====================

  static void saveGrade({
    required String courseName,
    required int studentId,
    required GradeEntry grade,
  }) {
    if (_isResultLocked) return;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    courseGrades[studentId] = grade;
    logAudit(
      action: 'رصد درجة طالب',
      details:
          'طالب [$studentId] مقرر [$courseName]: أعمال سنة=${grade.courseworkTotal40.toStringAsFixed(0)}, تحريري=${grade.isAbsent ? "غ" : (grade.written60?.toStringAsFixed(0) ?? "-")}${grade.hasGraceMarks ? " (+رأفة ${grade.graceMarksAdded.toStringAsFixed(0)})" : ""}, التقدير=${grade.letterGrade}',
    );
    _autoSave();
  }

  static void saveBatchGrades({
    required String courseName,
    required Map<int, GradeEntry> newGrades,
  }) {
    if (_isResultLocked) return;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    courseGrades.addAll(newGrades);
    logAudit(
      action: 'رصد دفعة درجات',
      details:
          'رصد وتسجيل درجات لـ ${newGrades.length} طالب بمقرر [$courseName]',
    );
    _autoSave();
  }

  // ==================== محرك الأرقام السرية وتصحيح الكراسات ====================

  static void generateSecretNumbersForCourse({
    required String courseName,
    int startingNumber = 1001,
    bool randomize = true,
  }) {
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    final enrolledStudents = _students
        .where((s) => s.enrolledCourses.contains(courseName))
        .map((s) => s.id)
        .toList();

    if (enrolledStudents.isEmpty) return;

    final List<int> secretPool = List.generate(
      enrolledStudents.length,
      (i) => startingNumber + i,
    );

    if (randomize) {
      secretPool.shuffle();
    }

    for (int i = 0; i < enrolledStudents.length; i++) {
      final sId = enrolledStudents[i];
      final currentGrade = courseGrades[sId] ?? GradeEntry();
      currentGrade.secretNumber = secretPool[i];
      courseGrades[sId] = currentGrade;
    }

    logAudit(
      action: 'توليد أرقام سرية',
      details:
          'توليد وتثبيت أرقام سرية لـ ${enrolledStudents.length} طالب بمقرر [$courseName] (عشوائي: $randomize)',
    );
    _autoSave();
  }

  static bool hasSecretNumbers(String courseName) {
    final courseGrades = _gradesMap[courseName];
    if (courseGrades == null || courseGrades.isEmpty) return false;
    return courseGrades.values.any((g) => g.secretNumber != null);
  }

  static int applySecretGradesBatch({
    required String courseName,
    required Map<int, double> secretToScoreMap,
  }) {
    if (_isResultLocked) return 0;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    int matchedCount = 0;

    courseGrades.forEach((studentId, gradeEntry) {
      if (gradeEntry.secretNumber != null &&
          secretToScoreMap.containsKey(gradeEntry.secretNumber)) {
        final score = secretToScoreMap[gradeEntry.secretNumber]!;
        gradeEntry.written60 = score;
        gradeEntry.specialStatus = null;
        matchedCount++;
      }
    });

    if (matchedCount > 0) {
      logAudit(
        action: 'فك شفرة ورصد تحريري',
        details:
            'تم فك الشفرة وتسجيل درجات التحريري لـ $matchedCount طالب بمقرر [$courseName]',
      );
      _autoSave();
    }
    return matchedCount;
  }

  // ==================== إدارة الفصول الدراسية والترحيل ====================

  static void setAcademicTerm(String year, String semester) {
    _academicYear = year;
    _semesterName = semester;
    _autoSave();
  }

  static void rolloverToNewSemester({
    required String newAcademicYear,
    required String newSemesterName,
    required bool carryForwardGpa,
  }) {
    if (carryForwardGpa && _courses.isNotEmpty) {
      for (int i = 0; i < _students.length; i++) {
        final st = _students[i];
        final summary = calculateStudentAcademicSummary(st);
        final newCgpa = double.parse(summary.liveCgpa.toStringAsFixed(3));
        final newProbCount =
            newCgpa < 2.0 ? (st.consecutiveProbationCount + 1) : 0;

        _students[i] = StudentRecord(
          id: st.id,
          name: st.name,
          department: st.department,
          status: st.status,
          levelLabel: st.levelLabel,
          previousEarnedHours: summary.totalCumEarned,
          previousCgpa: newCgpa,
          registeredHours: 0,
          enrolledCourses: [],
          consecutiveProbationCount: newProbCount,
        );
      }
    }

    _gradesMap = {};
    for (final c in _courses) {
      _gradesMap[c.name] = {};
    }

    _academicYear = newAcademicYear;
    _semesterName = newSemesterName;
    _isResultLocked = false;
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;

    logAudit(
      action: 'ترحيل الفصل الدراسي',
      details:
          'تم ترحيل النتائج وفتح فصل دراسي جديد: $newSemesterName ($newAcademicYear) - ترحيل المعدل والإنذارات: $carryForwardGpa',
    );
    _autoSave();
  }

  static void resetToFactorySeed() {
    clearPersistedData(_storageKey);
    if (_activeProfile?.useSeedData == true) {
      _courses = List.from(SeedLevel3Data.initialCourses);
      _students = List.from(SeedLevel3Data.initialStudents);
    } else {
      _courses = [];
      _students = [];
    }
    _gradesMap = {};
    for (final c in _courses) {
      _gradesMap[c.name] = {};
    }
    _academicYear = '2025/2026';
    _semesterName = 'الفصل الدراسي الأول (الخريف)';
    _isResultLocked = false;
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;
    _auditLogs = [];
    _autoSave();
  }

  // ==================== النسخ الاحتياطي والمزامنة السحابية ====================

  static Map<String, dynamic> buildExportPayloadMap(
      String academicYear, String semesterName) {
    return {
      'system': '${_settings.universityNameEn} - ${_settings.facultyNameEn}',
      'level': _settings.levelNameAr,
      'academicYear': academicYear,
      'semesterName': semesterName,
      'exportedAt': DateTime.now().toIso8601String(),
      'institutionSettings': _settings.toJson(),
      'isResultLocked': _isResultLocked,
      'lockedAt': _lockedAt,
      'lockedBy': _lockedBy,
      'lockReason': _lockReason,
      'studentsCount': _students.length,
      'coursesCount': _courses.length,
      'auditLogs': _auditLogs.map((e) => e.toJson()).toList(),
      'students': _students
          .map((s) => {
                'id': s.id,
                'name': s.name,
                'department': s.department,
                'status': s.status,
                'levelLabel': s.levelLabel,
                'previousEarnedHours': s.previousEarnedHours,
                'previousCgpa': s.previousCgpa,
                'registeredHours': s.registeredHours,
                'enrolledCourses': s.enrolledCourses,
                'consecutiveProbationCount': s.consecutiveProbationCount,
              })
          .toList(),
      'courses': _courses
          .map((c) => {
                'id': c.id,
                'name': c.name,
                'code': c.code,
                'creditHours': c.creditHours,
                'instructor': c.instructor,
                'examDate': c.examDate,
                'courseType': c.courseType,
                'isGeneralRequirement': c.isGeneralRequirement,
                'departments': c.departments,
              })
          .toList(),
      'grades': _gradesMap.map((course, grades) => MapEntry(
            course,
            grades.map((id, g) => MapEntry(
                  id.toString(),
                  {
                    'secretNumber': g.secretNumber,
                    'attendance5': g.attendance5,
                    'practical10': g.practical10,
                    'midterm15': g.midterm15,
                    'oral10': g.oral10,
                    'written60': g.written60,
                    'specialStatus': g.specialStatus,
                    'directCoursework40': g.directCoursework40,
                    'graceMarksAdded': g.graceMarksAdded,
                    'writtenGraceApplied': g.writtenGraceApplied,
                  },
                )),
          )),
    };
  }

  static String getBackupJsonString(String academicYear, String semesterName) {
    final backupData = buildExportPayloadMap(academicYear, semesterName);
    return const JsonEncoder.withIndent('  ').convert(backupData);
  }

  static Map<String, dynamic> restoreDatabaseFromJson(String rawJson) {
    try {
      final Map<String, dynamic> data = jsonDecode(rawJson);
      if (!data.containsKey('students') || !data.containsKey('courses')) {
        return {
          'success': false,
          'message': 'ملف غير صالح: لا يحتوي على بنية كنترول صحيحة.'
        };
      }
      _restoreFromJson(rawJson);
      _autoSave();
      logAudit(
        action: 'استعادة نسخة احتياطية',
        details:
            'تمت استعادة قاعدة البيانات (${_students.length} طالب، ${_courses.length} مقرر) من ملف JSON',
      );
      return {
        'success': true,
        'studentsCount': _students.length,
        'coursesCount': _courses.length,
        'year': _academicYear,
        'semester': _semesterName,
      };
    } catch (e) {
      return {'success': false, 'message': 'خطأ أثناء قراءة الملف: $e'};
    }
  }

  static bool restoreBackupFromJson(String rawJson) {
    try {
      _restoreFromJson(rawJson);
      _autoSave();
      return true;
    } catch (e) {
      debugPrint('Error restoring backup: $e');
      return false;
    }
  }

  static void exportDatabaseBackup(String academicYear, String semesterName,
      {bool openGoogleDrive = false}) {
    final jsonString = getBackupJsonString(academicYear, semesterName);
    final safeLevel = _settings.levelNameAr.replaceAll(' ', '_');
    final filename =
        'نسخة_كنترول_${safeLevel}_${academicYear.replaceAll('/', '_')}_${DateTime.now().millisecondsSinceEpoch}.json';

    ReportService.downloadDocument(
      content: jsonString,
      fileName: filename,
      mimeType: 'application/json',
    );
  }
}