// lib/models/control_models.dart

/// 1. نموذج بيانات المقرر الدراسي (Course Metadata)
class CourseMetadata {
  final String id;
  final String name;
  final String code;
  final int creditHours;
  final String instructor;
  final String examDate;
  final String courseType; // 'CORE', 'ELECTIVE', 'GENERAL'
  final bool isGeneralRequirement;
  final List<String> departments;
  final String portalPin; // رمز دخول أستاذ المادة لبوابة الرصد السحابية

  CourseMetadata({
    required this.id,
    required this.name,
    required this.code,
    required this.creditHours,
    required this.instructor,
    this.examDate = '2026 / 01 / 15',
    this.courseType = 'CORE',
    this.isGeneralRequirement = false,
    required this.departments,
    this.portalPin = '2026',
  });

  String get courseTypeLabel {
    if (isGeneralRequirement || courseType == 'GENERAL') {
      return 'متطلب عام (P/F)';
    }
    if (courseType == 'ELECTIVE') {
      return 'مقرر اختياري';
    }
    return 'مقرر أساسي (إجباري)';
  }

  String get departmentLabel {
    if (departments.isEmpty || departments.contains('GENERAL')) {
      return 'عام';
    }
    if (departments.length >= 3) {
      return 'جميع الشعب (${departments.join(" + ")})';
    }
    return departments.join(' + ');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'creditHours': creditHours,
        'instructor': instructor,
        'examDate': examDate,
        'courseType': courseType,
        'isGeneralRequirement': isGeneralRequirement,
        'departments': departments,
        'portalPin': portalPin,
      };

  factory CourseMetadata.fromJson(Map<String, dynamic> json) => CourseMetadata(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        creditHours: (json['creditHours'] as num?)?.toInt() ?? 3,
        instructor: json['instructor']?.toString() ?? 'هيئة التدريس',
        examDate: json['examDate']?.toString() ?? '2026 / 01 / 15',
        courseType: json['courseType']?.toString() ?? 'CORE',
        isGeneralRequirement: json['isGeneralRequirement'] == true,
        departments: (json['departments'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            ['CS', 'IS', 'IT'],
        portalPin: json['portalPin']?.toString() ?? '2026',
      );
}

/// 2. نموذج سجل الطالب الأكاديمي (Student Record)
class StudentRecord {
  final int id;
  final String name;
  final String department;
  final String status; // 'مستجد' | 'باقي للاعادة'
  final String levelLabel;
  final int previousEarnedHours;
  final double previousCgpa;
  final int registeredHours;
  final List<String> enrolledCourses;
  final int consecutiveProbationCount;

  StudentRecord({
    required this.id,
    required this.name,
    required this.department,
    required this.status,
    required this.levelLabel,
    required this.previousEarnedHours,
    required this.previousCgpa,
    required this.registeredHours,
    required this.enrolledCourses,
    this.consecutiveProbationCount = 0,
  });

  double get estimatedPreviousPoints => previousEarnedHours * previousCgpa;

  /// الحد الأقصى للساعات المسموح بتسجيلها وفق لائحة الساعات المعتمدة
  int get maxAllowedHours {
    final rules = GradeEntry.activeRules;
    if (previousEarnedHours > 0 &&
        previousCgpa < rules.probationCgpaThreshold) {
      return rules.maxHoursProbation;
    }
    if (previousEarnedHours > 0 && previousCgpa >= rules.honorCgpaThreshold) {
      return rules.maxHoursHonor;
    }
    return rules.maxHoursRegular;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'department': department,
        'status': status,
        'levelLabel': levelLabel,
        'previousEarnedHours': previousEarnedHours,
        'previousCgpa': previousCgpa,
        'registeredHours': registeredHours,
        'enrolledCourses': enrolledCourses,
        'consecutiveProbationCount': consecutiveProbationCount,
      };

  factory StudentRecord.fromJson(Map<String, dynamic> json) => StudentRecord(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: json['name']?.toString() ?? '',
        department: json['department']?.toString() ?? 'CS',
        status: json['status']?.toString() ?? 'مستجد',
        levelLabel: json['levelLabel']?.toString() ?? '',
        previousEarnedHours:
            (json['previousEarnedHours'] as num?)?.toInt() ?? 0,
        previousCgpa: (json['previousCgpa'] as num?)?.toDouble() ?? 0.0,
        registeredHours: (json['registeredHours'] as num?)?.toInt() ?? 0,
        enrolledCourses: (json['enrolledCourses'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        consecutiveProbationCount:
            (json['consecutiveProbationCount'] as num?)?.toInt() ?? 0,
      );
}

/// 3. نموذج رصد درجات الطالب في المقرر (40 أعمال سنة + 60 تحريري + حالات اللائحة + الرأفة)
class GradeEntry {
  static InstitutionSettings activeRules =
      InstitutionSettings.defaultSettings();

  static void configureAcademicRules(InstitutionSettings settings) {
    activeRules = settings;
  }

  int? secretNumber;
  double? attendance5;
  double? practical10;
  double? midterm15;
  double? oral10;
  double? directCoursework40;
  double? written60;

  String? specialStatus;
  double graceMarksAdded;
  bool writtenGraceApplied;
  int updatedAtMs;

  GradeEntry({
    this.secretNumber,
    this.attendance5,
    this.practical10,
    this.midterm15,
    this.oral10,
    this.directCoursework40,
    this.written60,
    this.specialStatus,
    this.graceMarksAdded = 0.0,
    this.writtenGraceApplied = false,
    this.updatedAtMs = 0,
  });

  bool get isAbsent => specialStatus == 'غ';
  bool get isIncomplete => specialStatus == 'IC';
  bool get isWithdrawn => specialStatus == 'W';
  bool get isCheating => specialStatus == 'م.غ';

  bool get isExemptFromGpa => isIncomplete || isWithdrawn;

  bool get hasSpecialStatus =>
      isAbsent || isIncomplete || isWithdrawn || isCheating;

  bool get hasGraceMarks => graceMarksAdded > 0.001;

  bool get hasCoursework =>
      directCoursework40 != null ||
      attendance5 != null ||
      practical10 != null ||
      midterm15 != null ||
      oral10 != null;

  double get courseworkTotal40 {
    if (directCoursework40 != null) {
      return directCoursework40!.clamp(0, 40).toDouble();
    }
    final sum = (attendance5 ?? 0.0) +
        (practical10 ?? 0.0) +
        (midterm15 ?? 0.0) +
        (oral10 ?? 0.0);
    return sum.clamp(0, 40).toDouble();
  }

  double get effectiveWritten60 {
    final raw = written60 ?? 0.0;
    if (writtenGraceApplied) {
      return (raw + graceMarksAdded).clamp(0, 60).toDouble();
    }
    return raw.clamp(0, 60).toDouble();
  }

  double get rawTotal100 {
    if (hasSpecialStatus) return 0.0;
    return (courseworkTotal40 + (written60 ?? 0.0)).clamp(0, 100).toDouble();
  }

  double get total100 {
    if (hasSpecialStatus) return 0.0;
    return (courseworkTotal40 + (written60 ?? 0.0) + graceMarksAdded)
        .clamp(0, 100)
        .toDouble();
  }

  bool get passedWrittenThreshold {
    if (hasSpecialStatus || written60 == null) return false;
    return effectiveWritten60 >= activeRules.writtenPassThreshold;
  }

  int earnedHours(int creditHours) {
    if (hasSpecialStatus || written60 == null) return 0;
    return (total100 >= activeRules.minCoursePassTotal &&
            passedWrittenThreshold)
        ? creditHours
        : 0;
  }

  double courseWeight(int creditHours) => gradePoints * creditHours;

  String get letterGrade {
    if (isAbsent) return 'Abs';
    if (isIncomplete) return 'IC';
    if (isWithdrawn) return 'W';
    if (isCheating) return 'F (غش)';
    if (written60 == null) return '-';
    if (!passedWrittenThreshold) return 'F';

    final t = total100;
    if (t < activeRules.minCoursePassTotal) return 'F';
    final scale = List<GradeScaleBand>.from(activeRules.gradingScale)
      ..sort((a, b) => b.minScore.compareTo(a.minScore));
    for (final band in scale) {
      if (t >= band.minScore) return band.letter;
    }
    return 'F';
  }

  double get gradePoints {
    final lg = letterGrade;
    if (lg == 'F' ||
        lg == 'Abs' ||
        lg == 'IC' ||
        lg == 'W' ||
        lg == '-' ||
        lg == 'F (غش)') {
      return 0.0;
    }
    for (final band in activeRules.gradingScale) {
      if (band.letter == lg) return band.points;
    }
    return 0.0;
  }

  Map<String, dynamic> toJson() => {
        'secretNumber': secretNumber,
        'attendance5': attendance5,
        'practical10': practical10,
        'midterm15': midterm15,
        'oral10': oral10,
        'directCoursework40': directCoursework40,
        'written60': written60,
        'specialStatus': specialStatus,
        'graceMarksAdded': graceMarksAdded,
        'writtenGraceApplied': writtenGraceApplied,
        'updatedAtMs': updatedAtMs,
      };

  factory GradeEntry.fromJson(Map<String, dynamic> json) => GradeEntry(
        secretNumber: (json['secretNumber'] as num?)?.toInt(),
        attendance5: (json['attendance5'] as num?)?.toDouble(),
        practical10: (json['practical10'] as num?)?.toDouble(),
        midterm15: (json['midterm15'] as num?)?.toDouble(),
        oral10: (json['oral10'] as num?)?.toDouble(),
        directCoursework40: (json['directCoursework40'] as num?)?.toDouble(),
        written60: (json['written60'] as num?)?.toDouble(),
        specialStatus: json['specialStatus']?.toString(),
        graceMarksAdded: (json['graceMarksAdded'] as num?)?.toDouble() ?? 0.0,
        writtenGraceApplied: json['writtenGraceApplied'] == true,
        updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      );
}

/// 4. نموذج سجل التدقيق والرقابة الأمني (Audit Trail Entry)
class AuditLogEntry {
  final String id;
  final String timestamp;
  final String action;
  final String details;
  final String actor;

  AuditLogEntry({
    required this.id,
    required this.timestamp,
    required this.action,
    required this.details,
    required this.actor,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp,
        'action': action,
        'details': details,
        'actor': actor,
      };

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
        id: json['id']?.toString() ?? '',
        timestamp: json['timestamp']?.toString() ?? '',
        action: json['action']?.toString() ?? '',
        details: json['details']?.toString() ?? '',
        actor: json['actor']?.toString() ?? 'لجنة الكنترول',
      );
}

/// 4-ب. مستويات الصلاحيات الأمنية داخل الكنترول (Role-Based Access Control - RBAC)
enum ControlRole {
  head,
  operator,
  auditor,
}

extension ControlRoleExtension on ControlRole {
  String get code {
    switch (this) {
      case ControlRole.head:
        return 'HEAD';
      case ControlRole.operator:
        return 'OPERATOR';
      case ControlRole.auditor:
        return 'AUDITOR';
    }
  }

  String get arabicTitle {
    switch (this) {
      case ControlRole.head:
        return 'رئيس لجنة الكنترول (تحكم كامل)';
      case ControlRole.operator:
        return 'عضو رصد درجات (إدخال واستيراد)';
      case ControlRole.auditor:
        return 'مراجع / عميد الكلية (قراءة وتدقيق)';
    }
  }

  String get shortBadge {
    switch (this) {
      case ControlRole.head:
        return '👑 رئيس الكنترول';
      case ControlRole.operator:
        return '⌨️ عضو رصد';
      case ControlRole.auditor:
        return '👁️ مراجع (قراءة فقط)';
    }
  }

  bool get canEditGrades =>
      this == ControlRole.head || this == ControlRole.operator;
  bool get canEditStructure => this == ControlRole.head;
  bool get canManageSecrets => this == ControlRole.head;
  bool get canApplyMercy => this == ControlRole.head;
  bool get canLockOrUnlock => this == ControlRole.head;
  bool get canManageAppeals => this == ControlRole.head;
}

/// 4-ج. نموذج طلب التظلم وإعادة الرصد بعد إعلان النتيجة (Grade Appeal Entry)
class GradeAppealEntry {
  final String id;
  final String receiptNumber;
  final int studentId;
  final String studentName;
  final String department;
  final String courseName;
  final String courseCode;
  String status; // 'PENDING', 'APPROVED', 'REJECTED'

  final double oldCoursework;
  final double oldWritten;
  final double oldTotal;
  final String oldGrade;

  double newCoursework;
  double newWritten;
  double newTotal;
  String newGrade;

  String committeeNotes;
  final String createdAt;
  String? resolvedAt;
  String? resolvedBy;

  GradeAppealEntry({
    required this.id,
    required this.receiptNumber,
    required this.studentId,
    required this.studentName,
    required this.department,
    required this.courseName,
    required this.courseCode,
    this.status = 'PENDING',
    required this.oldCoursework,
    required this.oldWritten,
    required this.oldTotal,
    required this.oldGrade,
    required this.newCoursework,
    required this.newWritten,
    required this.newTotal,
    required this.newGrade,
    this.committeeNotes = '',
    required this.createdAt,
    this.resolvedAt,
    this.resolvedBy,
  });

  String get statusLabel {
    switch (status) {
      case 'APPROVED':
        return 'مقبول (تم تعديل الدرجة)';
      case 'REJECTED':
        return 'مرفوض (الدرجة مطابقة)';
      default:
        return 'قيد الفحص والمراجعة';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'receiptNumber': receiptNumber,
        'studentId': studentId,
        'studentName': studentName,
        'department': department,
        'courseName': courseName,
        'courseCode': courseCode,
        'status': status,
        'oldCoursework': oldCoursework,
        'oldWritten': oldWritten,
        'oldTotal': oldTotal,
        'oldGrade': oldGrade,
        'newCoursework': newCoursework,
        'newWritten': newWritten,
        'newTotal': newTotal,
        'newGrade': newGrade,
        'committeeNotes': committeeNotes,
        'createdAt': createdAt,
        'resolvedAt': resolvedAt,
        'resolvedBy': resolvedBy,
      };

  factory GradeAppealEntry.fromJson(Map<String, dynamic> json) =>
      GradeAppealEntry(
        id: json['id']?.toString() ?? '',
        receiptNumber: json['receiptNumber']?.toString() ?? '',
        studentId: (json['studentId'] as num?)?.toInt() ?? 0,
        studentName: json['studentName']?.toString() ?? '',
        department: json['department']?.toString() ?? 'CS',
        courseName: json['courseName']?.toString() ?? '',
        courseCode: json['courseCode']?.toString() ?? '',
        status: json['status']?.toString() ?? 'PENDING',
        oldCoursework: (json['oldCoursework'] as num?)?.toDouble() ?? 0.0,
        oldWritten: (json['oldWritten'] as num?)?.toDouble() ?? 0.0,
        oldTotal: (json['oldTotal'] as num?)?.toDouble() ?? 0.0,
        oldGrade: json['oldGrade']?.toString() ?? 'F',
        newCoursework: (json['newCoursework'] as num?)?.toDouble() ?? 0.0,
        newWritten: (json['newWritten'] as num?)?.toDouble() ?? 0.0,
        newTotal: (json['newTotal'] as num?)?.toDouble() ?? 0.0,
        newGrade: json['newGrade']?.toString() ?? 'F',
        committeeNotes: json['committeeNotes']?.toString() ?? '',
        createdAt: json['createdAt']?.toString() ?? '',
        resolvedAt: json['resolvedAt']?.toString(),
        resolvedBy: json['resolvedBy']?.toString(),
      );
}

/// 4-د. نموذج القاعات والمدرجات الامتحانية مع خيار بداية المسلسل من 1 لكل لجنة
class ExamHallConfig {
  String id;
  String name;
  int capacity;
  String building;
  String supervisorName;
  bool restartSequenceFromOne;

  ExamHallConfig({
    required this.id,
    required this.name,
    this.capacity = 30,
    this.building = 'مبنى الكلية الرئيسي',
    this.supervisorName = 'هيئة الإشراف والملاحظة',
    this.restartSequenceFromOne = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'capacity': capacity,
        'building': building,
        'supervisorName': supervisorName,
        'restartSequenceFromOne': restartSequenceFromOne,
      };

  factory ExamHallConfig.fromJson(Map<String, dynamic> json) => ExamHallConfig(
        id: json['id']?.toString() ?? 'hall_1',
        name: json['name']?.toString() ?? 'مدرج (1)',
        capacity: (json['capacity'] as num?)?.toInt() ?? 30,
        building: json['building']?.toString() ?? 'مبنى الكلية الرئيسي',
        supervisorName:
            json['supervisorName']?.toString() ?? 'هيئة الإشراف والملاحظة',
        restartSequenceFromOne: json['restartSequenceFromOne'] == true,
      );
}

/// 5. نموذج تعريف القسم / الشعبة الأكاديمية الديناميكي
class DepartmentConfig {
  String code;
  String name;
  int colorValue;

  DepartmentConfig({
    required this.code,
    required this.name,
    required this.colorValue,
  });

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'colorValue': colorValue,
      };

  factory DepartmentConfig.fromJson(Map<String, dynamic> json) =>
      DepartmentConfig(
        code: json['code']?.toString() ?? 'CS',
        name: json['name']?.toString() ?? 'علوم الحاسب',
        colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF2563EB,
      );
}

/// 5-ب. نموذج شريحة التقدير والنقاط (قابل للتخصيص من إعدادات المؤسسة)
class GradeScaleBand {
  String letter;
  double minScore;
  double points;

  GradeScaleBand({
    required this.letter,
    required this.minScore,
    required this.points,
  });

  static List<GradeScaleBand> defaultScale() => [
        GradeScaleBand(letter: 'A+', minScore: 97, points: 4.0),
        GradeScaleBand(letter: 'A', minScore: 93, points: 4.0),
        GradeScaleBand(letter: 'A-', minScore: 89, points: 3.7),
        GradeScaleBand(letter: 'B+', minScore: 84, points: 3.3),
        GradeScaleBand(letter: 'B', minScore: 80, points: 3.0),
        GradeScaleBand(letter: 'B-', minScore: 76, points: 2.7),
        GradeScaleBand(letter: 'C+', minScore: 73, points: 2.3),
        GradeScaleBand(letter: 'C', minScore: 70, points: 2.0),
        GradeScaleBand(letter: 'C-', minScore: 67, points: 1.7),
        GradeScaleBand(letter: 'D+', minScore: 64, points: 1.3),
        GradeScaleBand(letter: 'D', minScore: 60, points: 1.0),
      ];

  Map<String, dynamic> toJson() => {
        'letter': letter,
        'minScore': minScore,
        'points': points,
      };

  factory GradeScaleBand.fromJson(Map<String, dynamic> json) => GradeScaleBand(
        letter: json['letter']?.toString() ?? 'D',
        minScore: (json['minScore'] as num?)?.toDouble() ?? 60.0,
        points: (json['points'] as num?)?.toDouble() ?? 1.0,
      );
}

/// 6. إعدادات هوية الجامعة والكلية والهيكل الأكاديمي والتشعيب والتوقيعات والتخرج وقواعد الساعات
class InstitutionSettings {
  String universityNameAr;
  String universityNameEn;
  String facultyNameAr;
  String facultyNameEn;
  String? universityLogoBase64;
  String? facultyLogoBase64;

  String levelNameAr;
  int levelNumber;
  bool hasSpecialization;
  int specializationStartLevel;
  int requiredGraduationHours;
  double minGraduationCgpa;

  double writtenPassThreshold;
  double minCoursePassTotal;
  double probationCgpaThreshold;
  double honorCgpaThreshold;
  int maxHoursProbation;
  int maxHoursRegular;
  int maxHoursHonor;
  List<GradeScaleBand> gradingScale;

  List<DepartmentConfig> departments;
  List<ExamHallConfig> examHalls;

  String presidentName;
  String deanName;
  String viceDeanName;
  String controlHeadName;
  String controlMember1Name;
  String controlMember2Name;

  InstitutionSettings({
    required this.universityNameAr,
    required this.universityNameEn,
    required this.facultyNameAr,
    required this.facultyNameEn,
    this.universityLogoBase64,
    this.facultyLogoBase64,
    required this.levelNameAr,
    this.levelNumber = 3,
    this.hasSpecialization = true,
    this.specializationStartLevel = 3,
    this.requiredGraduationHours = 144,
    this.minGraduationCgpa = 2.0,
    this.writtenPassThreshold = 18.0,
    this.minCoursePassTotal = 60.0,
    this.probationCgpaThreshold = 2.0,
    this.honorCgpaThreshold = 3.0,
    this.maxHoursProbation = 14,
    this.maxHoursRegular = 18,
    this.maxHoursHonor = 21,
    List<GradeScaleBand>? gradingScale,
    required this.departments,
    List<ExamHallConfig>? examHalls,
    required this.presidentName,
    required this.deanName,
    required this.viceDeanName,
    required this.controlHeadName,
    required this.controlMember1Name,
    required this.controlMember2Name,
  })  : gradingScale = gradingScale ?? GradeScaleBand.defaultScale(),
        examHalls = examHalls ??
            [
              ExamHallConfig(
                id: 'hall_1',
                name: 'مدرج (1) الرئيسي',
                capacity: 40,
                building: 'الدور الأرضي',
              ),
              ExamHallConfig(
                id: 'hall_2',
                name: 'مدرج (2)',
                capacity: 40,
                building: 'الدور الأول',
              ),
              ExamHallConfig(
                id: 'hall_3',
                name: 'معمل الحاسب المتقدم (A)',
                capacity: 25,
                building: 'جناح المعامل',
              ),
            ];

  List<DepartmentConfig> get activeDepartments {
    if (!hasSpecialization) {
      return [
        DepartmentConfig(code: 'GENERAL', name: 'عام', colorValue: 0xFF2563EB),
      ];
    }
    return departments.isNotEmpty
        ? departments
        : [
            DepartmentConfig(
                code: 'GENERAL', name: 'عام', colorValue: 0xFF2563EB),
          ];
  }

  ExamHallConfig getHallForCommittee(int committeeNumber) {
    if (examHalls.isEmpty) {
      return ExamHallConfig(id: 'default', name: 'لجنة رقم ($committeeNumber)');
    }
    final idx = (committeeNumber - 1).clamp(0, 999) % examHalls.length;
    return examHalls[idx];
  }

  factory InstitutionSettings.defaultSettings({
    String levelNameAr = 'الفرقة الثالثة',
    int levelNumber = 3,
    bool hasSpecialization = true,
  }) {
    return InstitutionSettings(
      universityNameAr: 'جامعة العريش',
      universityNameEn: 'Arish University',
      facultyNameAr: 'كلية الحاسبات والمعلومات',
      facultyNameEn: 'Faculty of Computers & Information',
      levelNameAr: levelNameAr,
      levelNumber: levelNumber,
      hasSpecialization: hasSpecialization,
      specializationStartLevel: 3,
      requiredGraduationHours: 144,
      minGraduationCgpa: 2.0,
      departments: [
        DepartmentConfig(
            code: 'CS', name: 'علوم الحاسب', colorValue: 0xFF2563EB),
        DepartmentConfig(
            code: 'IS', name: 'نظم المعلومات', colorValue: 0xFF0D9488),
        DepartmentConfig(
            code: 'IT', name: 'تكنولوجيا المعلومات', colorValue: 0xFFD97706),
      ],
      presidentName: 'أ.د/ حسن عبدالمنعم الدمرداش',
      deanName: 'أ.د/ عميد الكلية',
      viceDeanName: 'أ.د/ وكيل الكلية لشئون التعليم والطلاب',
      controlHeadName: 'د/ رئيس لجنة الكنترول',
      controlMember1Name: 'م.م/ عضو الكنترول الأول',
      controlMember2Name: 'م/ عضو الكنترول الثاني',
    );
  }

  Map<String, dynamic> toJson() => {
        'universityNameAr': universityNameAr,
        'universityNameEn': universityNameEn,
        'facultyNameAr': facultyNameAr,
        'facultyNameEn': facultyNameEn,
        'universityLogoBase64': universityLogoBase64,
        'facultyLogoBase64': facultyLogoBase64,
        'levelNameAr': levelNameAr,
        'levelNumber': levelNumber,
        'hasSpecialization': hasSpecialization,
        'specializationStartLevel': specializationStartLevel,
        'requiredGraduationHours': requiredGraduationHours,
        'minGraduationCgpa': minGraduationCgpa,
        'writtenPassThreshold': writtenPassThreshold,
        'minCoursePassTotal': minCoursePassTotal,
        'probationCgpaThreshold': probationCgpaThreshold,
        'honorCgpaThreshold': honorCgpaThreshold,
        'maxHoursProbation': maxHoursProbation,
        'maxHoursRegular': maxHoursRegular,
        'maxHoursHonor': maxHoursHonor,
        'gradingScale': gradingScale.map((g) => g.toJson()).toList(),
        'departments': departments.map((d) => d.toJson()).toList(),
        'examHalls': examHalls.map((h) => h.toJson()).toList(),
        'presidentName': presidentName,
        'deanName': deanName,
        'viceDeanName': viceDeanName,
        'controlHeadName': controlHeadName,
        'controlMember1Name': controlMember1Name,
        'controlMember2Name': controlMember2Name,
      };

  factory InstitutionSettings.fromJson(Map<String, dynamic> json) {
    final parsedDepts = (json['departments'] as List?)
            ?.map((e) =>
                DepartmentConfig.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [
          DepartmentConfig(
              code: 'CS', name: 'علوم الحاسب', colorValue: 0xFF2563EB),
          DepartmentConfig(
              code: 'IS', name: 'نظم المعلومات', colorValue: 0xFF0D9488),
          DepartmentConfig(
              code: 'IT', name: 'تكنولوجيا المعلومات', colorValue: 0xFFD97706),
        ];

    final parsedHalls = (json['examHalls'] as List?)
        ?.map((e) =>
            ExamHallConfig.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final parsedScale = (json['gradingScale'] as List?)
        ?.map((e) =>
            GradeScaleBand.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return InstitutionSettings(
      universityNameAr: json['universityNameAr']?.toString() ?? 'جامعة العريش',
      universityNameEn:
          json['universityNameEn']?.toString() ?? 'Arish University',
      facultyNameAr:
          json['facultyNameAr']?.toString() ?? 'كلية الحاسبات والمعلومات',
      facultyNameEn: json['facultyNameEn']?.toString() ??
          'Faculty of Computers & Information',
      universityLogoBase64: json['universityLogoBase64']?.toString(),
      facultyLogoBase64: json['facultyLogoBase64']?.toString(),
      levelNameAr: json['levelNameAr']?.toString() ?? 'الفرقة الثالثة',
      levelNumber: (json['levelNumber'] as num?)?.toInt() ?? 3,
      hasSpecialization: json['hasSpecialization'] ?? true,
      specializationStartLevel:
          (json['specializationStartLevel'] as num?)?.toInt() ?? 3,
      requiredGraduationHours:
          (json['requiredGraduationHours'] as num?)?.toInt() ?? 144,
      minGraduationCgpa:
          (json['minGraduationCgpa'] as num?)?.toDouble() ?? 2.0,
      writtenPassThreshold:
          (json['writtenPassThreshold'] as num?)?.toDouble() ?? 18.0,
      minCoursePassTotal:
          (json['minCoursePassTotal'] as num?)?.toDouble() ?? 60.0,
      probationCgpaThreshold:
          (json['probationCgpaThreshold'] as num?)?.toDouble() ?? 2.0,
      honorCgpaThreshold:
          (json['honorCgpaThreshold'] as num?)?.toDouble() ?? 3.0,
      maxHoursProbation: (json['maxHoursProbation'] as num?)?.toInt() ?? 14,
      maxHoursRegular: (json['maxHoursRegular'] as num?)?.toInt() ?? 18,
      maxHoursHonor: (json['maxHoursHonor'] as num?)?.toInt() ?? 21,
      gradingScale: (parsedScale != null && parsedScale.isNotEmpty)
          ? parsedScale
          : GradeScaleBand.defaultScale(),
      departments: parsedDepts,
      examHalls: parsedHalls,
      presidentName:
          json['presidentName']?.toString() ?? 'أ.د/ حسن عبدالمنعم الدمرداش',
      deanName: json['deanName']?.toString() ?? 'أ.د/ عميد الكلية',
      viceDeanName: json['viceDeanName']?.toString() ??
          'أ.د/ وكيل الكلية لشئون التعليم والطلاب',
      controlHeadName:
          json['controlHeadName']?.toString() ?? 'د/ رئيس لجنة الكنترول',
      controlMember1Name:
          json['controlMember1Name']?.toString() ?? 'م.م/ عضو الكنترول الأول',
      controlMember2Name:
          json['controlMember2Name']?.toString() ?? 'م/ عضو الكنترول الثاني',
    );
  }
}

/// 6-ب. نموذج حالة مرشح قواعد الرأفة والرفع التلقائي الذكي
class MercyCandidate {
  final int studentId;
  final String studentName;
  final String department;
  final String courseName;
  final int requiredGraceMarks;
  final bool applyToWrittenThreshold;
  final String rescueType;
  final double currentTotal;
  final double currentWritten;
  final String beforeGrade;
  final String afterGrade;
  final double beforeCgpa;
  final double afterCgpa;
  bool isSelected;

  MercyCandidate({
    required this.studentId,
    required this.studentName,
    required this.department,
    required this.courseName,
    required this.requiredGraceMarks,
    required this.applyToWrittenThreshold,
    required this.rescueType,
    required this.currentTotal,
    required this.currentWritten,
    required this.beforeGrade,
    required this.afterGrade,
    required this.beforeCgpa,
    required this.afterCgpa,
    this.isSelected = true,
  });
}

/// 7. نموذج حساب/ملف كنترول مستقل مع دعم تعدد الأدوار (RBAC)
class ControlProfile {
  String id;
  String title;
  String levelName;
  int levelNumber;
  String username;
  String pin;
  String operatorUsername;
  String operatorPin;
  String auditorUsername;
  String auditorPin;
  String storageKey;
  String createdAt;
  bool useSeedData;

  ControlProfile({
    required this.id,
    required this.title,
    required this.levelName,
    this.levelNumber = 3,
    required this.username,
    required this.pin,
    this.operatorUsername = 'entry',
    this.operatorPin = '1111',
    this.auditorUsername = 'dean',
    this.auditorPin = '0000',
    required this.storageKey,
    required this.createdAt,
    this.useSeedData = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'levelName': levelName,
        'levelNumber': levelNumber,
        'username': username,
        'pin': pin,
        'operatorUsername': operatorUsername,
        'operatorPin': operatorPin,
        'auditorUsername': auditorUsername,
        'auditorPin': auditorPin,
        'storageKey': storageKey,
        'createdAt': createdAt,
        'useSeedData': useSeedData,
      };

  factory ControlProfile.fromJson(Map<String, dynamic> json) => ControlProfile(
        id: json['id']?.toString() ?? 'default',
        title: json['title']?.toString() ?? 'كنترول الفرقة الثالثة',
        levelName: json['levelName']?.toString() ?? 'الفرقة الثالثة',
        levelNumber: (json['levelNumber'] as num?)?.toInt() ?? 3,
        username: json['username']?.toString() ?? 'admin',
        pin: json['pin']?.toString() ?? '2026',
        operatorUsername: json['operatorUsername']?.toString() ?? 'entry',
        operatorPin: json['operatorPin']?.toString() ?? '1111',
        auditorUsername: json['auditorUsername']?.toString() ?? 'dean',
        auditorPin: json['auditorPin']?.toString() ?? '0000',
        storageKey: json['storageKey']?.toString() ?? 'arish_control_db_state',
        createdAt: json['createdAt']?.toString() ?? '2026/01/01',
        useSeedData: json['useSeedData'] == true,
      );
}

/// 8. نموذج الأرشيف السنوي المقفل للقراءة فقط
class AcademicArchiveSnapshot {
  final String id;
  final String archiveTitle;
  final String academicYear;
  final String semesterName;
  final String levelNameAr;
  final String archivedAt;
  final String archivedBy;
  final int studentsCount;
  final int coursesCount;
  final Map<String, dynamic> payload;

  AcademicArchiveSnapshot({
    required this.id,
    required this.archiveTitle,
    required this.academicYear,
    required this.semesterName,
    required this.levelNameAr,
    required this.archivedAt,
    required this.archivedBy,
    required this.studentsCount,
    required this.coursesCount,
    required this.payload,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'archiveTitle': archiveTitle,
        'academicYear': academicYear,
        'semesterName': semesterName,
        'levelNameAr': levelNameAr,
        'archivedAt': archivedAt,
        'archivedBy': archivedBy,
        'studentsCount': studentsCount,
        'coursesCount': coursesCount,
        'payload': payload,
      };

  factory AcademicArchiveSnapshot.fromJson(Map<String, dynamic> json) =>
      AcademicArchiveSnapshot(
        id: json['id']?.toString() ?? '',
        archiveTitle: json['archiveTitle']?.toString() ?? '',
        academicYear: json['academicYear']?.toString() ?? '',
        semesterName: json['semesterName']?.toString() ?? '',
        levelNameAr: json['levelNameAr']?.toString() ?? '',
        archivedAt: json['archivedAt']?.toString() ?? '',
        archivedBy: json['archivedBy']?.toString() ?? 'رئيس الكنترول',
        studentsCount: (json['studentsCount'] as num?)?.toInt() ?? 0,
        coursesCount: (json['coursesCount'] as num?)?.toInt() ?? 0,
        payload: json['payload'] is Map
            ? Map<String, dynamic>.from(json['payload'] as Map)
            : <String, dynamic>{},
      );
}

/// 9. نموذج نتائج الفاحص الذكي قبل التشميع (Pre-Lock Anomaly Detector)
class PreLockAnomaly {
  final String severity; // 'CRITICAL', 'WARNING', 'INFO'
  final String category;
  final String title;
  final String details;

  PreLockAnomaly({
    required this.severity,
    required this.category,
    required this.title,
    required this.details,
  });
}

/// 10. نموذج نتيجة تدقيق التخرج وإخلاء الطرف الأكاديمي (Graduation Audit)
class GraduationAuditResult {
  final StudentRecord student;
  final int totalEarnedHours;
  final int requiredHours;
  final int remainingHours;
  final double liveCgpa;
  final List<String> unpassedCourses;
  final bool isEligible;
  final String statusLabel;

  GraduationAuditResult({
    required this.student,
    required this.totalEarnedHours,
    required this.requiredHours,
    required this.remainingHours,
    required this.liveCgpa,
    required this.unpassedCourses,
    required this.isEligible,
    required this.statusLabel,
  });
}