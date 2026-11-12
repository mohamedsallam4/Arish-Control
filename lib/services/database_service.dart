// lib/services/database_service.dart
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/control_models.dart';
import '../data/seed_level3_data.dart';
import 'file_download_helper.dart';
import 'storage_helper.dart';
import 'report_service.dart';

/// كلاس إدارة وتخزين بيانات الكنترول والطلاب والمقررات والدرجات مع الحفظ التلقائي الدائم ومحرك التشميع والرقابة
class DatabaseService {
  static const String _storageKey = 'arish_control_db_state';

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

  /// تهيئة قاعدة البيانات واسترجاع آخر حالة محفوظة تلقائياً
  static Future<void> initializeDatabase() async {
    if (_isInitialized) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson =
          prefs.getString(_storageKey) ?? retrieveData(_storageKey);
      if (savedJson != null && savedJson.isNotEmpty) {
        _restoreFromJson(savedJson);
        _isInitialized = true;
        return;
      }
    } catch (e) {
      debugPrint('Database load error, loading seed data: $e');
    }

    // التحميل المبدئي لأول تشغيل
    _courses = List.from(SeedLevel3Data.initialCourses);
    _students = List.from(SeedLevel3Data.initialStudents);
    _gradesMap = {};
    for (final c in _courses) {
      _gradesMap[c.name] = {};
    }

    _isInitialized = true;
    _autoSave();
  }

  // ==================== محرك الحفظ التلقائي الفوري ====================

  static Future<void> _autoSave() async {
    try {
      final jsonString = getBackupJsonString(_academicYear, _semesterName);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonString);
      persistData(_storageKey, jsonString);
    } catch (e) {
      debugPrint('Error autosaving database state: $e');
    }
  }

  static void _restoreFromJson(String rawJson) {
    final Map<String, dynamic> data = jsonDecode(rawJson);

    if (data['academicYear'] != null) _academicYear = data['academicYear'];
    if (data['semesterName'] != null) _semesterName = data['semesterName'];

    // استعادة حالة التشميع وسجل التدقيق الأمني
    _isResultLocked = data['isResultLocked'] == true;
    _lockedAt = data['lockedAt']?.toString();
    _lockedBy = data['lockedBy']?.toString();
    _lockReason = data['lockReason']?.toString();

    if (data['auditLogs'] != null && data['auditLogs'] is List) {
      _auditLogs = (data['auditLogs'] as List)
          .map((e) => AuditLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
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
              ))
          .toList();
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
              );
            }
          });
        }
      });
    }
  }

  // ==================== قراءة البيانات (Getters) ====================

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

  // ==================== محرك سجل التدقيق والرقابة (Audit Trail) ====================

  static void logAudit({
    required String action,
    required String details,
    String actor = 'لجنة الكنترول',
  }) {
    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final entry = AuditLogEntry(
      id: now.millisecondsSinceEpoch.toString(),
      timestamp: timeStr,
      action: action,
      details: details,
      actor: actor,
    );
    _auditLogs.insert(0, entry);
    if (_auditLogs.length > 300) {
      _auditLogs = _auditLogs.sublist(0, 300);
    }
    _autoSave();
  }

  /// تشميع وقفل النتيجة رسمياً لمنع أي تعديل لاحق
  static bool lockResult({
    required String actor,
    required String pin,
    required String notes,
  }) {
    if (pin.trim() != '2026' && pin.trim() != '1234') {
      return false;
    }
    _isResultLocked = true;
    final now = DateTime.now();
    _lockedAt =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _lockedBy = actor.trim().isEmpty ? 'رئيس لجنة الكنترول' : actor.trim();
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

  /// فك التشميع بموجب إذن رسمي ورمز أمان
  static bool unlockResult({
    required String actor,
    required String pin,
    required String reason,
  }) {
    if (pin.trim() != '2026' && pin.trim() != '1234') {
      return false;
    }
    _isResultLocked = false;
    final unlockedBy =
        actor.trim().isEmpty ? 'رئيس لجنة الكنترول' : actor.trim();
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
          'طالب [$studentId] مقرر [$courseName]: أعمال سنة=${grade.courseworkTotal40.toStringAsFixed(0)}, تحريري=${grade.isAbsent ? "غ" : (grade.written60?.toStringAsFixed(0) ?? "-")}, التقدير=${grade.letterGrade}',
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

  /// توليد وتوزيع أرقام سرية عشوائية أو متسلسلة للطلاب المسجلين بالمقرر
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

  /// فحص هل المقرر يمتلك أرقاماً سرية مولدة مسبقاً
  static bool hasSecretNumbers(String courseName) {
    final courseGrades = _gradesMap[courseName];
    if (courseGrades == null || courseGrades.isEmpty) return false;
    return courseGrades.values.any((g) => g.secretNumber != null);
  }

  /// استيراد درجات التحريري عبر الأرقام السرية ومطابقتها برقم الجلوس الحقيقي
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

  /// ترحيل الفصل الدراسي وبدء فصل جديد مع تحديث الساعات والمعدل التراكمي للطلاب
  static void rolloverToNewSemester({
    required String newAcademicYear,
    required String newSemesterName,
    required bool carryForwardGpa,
  }) {
    if (carryForwardGpa) {
      for (int i = 0; i < _students.length; i++) {
        final st = _students[i];
        double semWeights = 0.0;
        int semRegHoursGpa = 0;
        int semEarnedHours = 0;

        for (final cName in st.enrolledCourses) {
          final course = _courses.firstWhere(
            (c) => c.name == cName,
            orElse: () => _courses.first,
          );
          final g = _gradesMap[cName]?[st.id];
          if (g != null && g.passedWrittenThreshold) {
            final eHrs = g.earnedHours(course.creditHours);
            final wgt = g.courseWeight(course.creditHours);
            if (!course.isGeneralRequirement) {
              semWeights += wgt;
              semRegHoursGpa += course.creditHours;
            }
            semEarnedHours += eHrs;
          }
        }

        final totalCumPoints = st.estimatedPreviousPoints + semWeights;
        final totalCumHoursGpa = st.previousEarnedHours + semRegHoursGpa;
        final totalCumEarned = st.previousEarnedHours + semEarnedHours;
        final newCgpa = totalCumHoursGpa > 0
            ? (totalCumPoints / totalCumHoursGpa)
            : st.previousCgpa;

        _students[i] = StudentRecord(
          id: st.id,
          name: st.name,
          department: st.department,
          status: st.status,
          levelLabel: st.levelLabel,
          previousEarnedHours: totalCumEarned,
          previousCgpa: double.parse(newCgpa.toStringAsFixed(3)),
          registeredHours: 0,
          enrolledCourses: [],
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
          'تم ترحيل النتائج وفتح فصل دراسي جديد: $newSemesterName ($newAcademicYear) - ترحيل المعدل: $carryForwardGpa',
    );
    _autoSave();
  }

  /// إعادة ضبط المصنع لحالة البداية
  static void resetToFactorySeed() {
    clearPersistedData(_storageKey);
    _courses = List.from(SeedLevel3Data.initialCourses);
    _students = List.from(SeedLevel3Data.initialStudents);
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

  /// توليد نص النسخة الاحتياطية JSON شاملاً التشميع وسجل الرقابة
  static String getBackupJsonString(String academicYear, String semesterName) {
    final backupData = {
      'system': 'Arish University - Faculty of Computers and Information',
      'level': 'Level 3 Control System',
      'academicYear': academicYear,
      'semesterName': semesterName,
      'exportedAt': DateTime.now().toIso8601String(),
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
                  },
                )),
          )),
    };

    return const JsonEncoder.withIndent('  ').convert(backupData);
  }

  /// استعادة وتسكين قاعدة البيانات بالكامل من نص الـ JSON مع إرجاع تقرير الفحص الفوري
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

  /// استرجاع قاعدة البيانات فورياً من ملف نسخة احتياطية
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
    final filename =
        'نسخة_كنترول_العريش_${academicYear.replaceAll('/', '_')}_${DateTime.now().millisecondsSinceEpoch}.json';

    ReportService.downloadDocument(
      content: jsonString,
      fileName: filename,
      mimeType: 'application/json',
    );
  }
}