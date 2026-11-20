// lib/models/control_models.dart

/// 1. نموذج بيانات المقرر الدراسي
class CourseMetadata {
  String id;
  String name;
  String code;
  int creditHours;
  String instructor;
  String examDate;
  int defaultCommitteeSize;

  /// تصنيف المقرر:
  /// 'CORE' = مقرر أساسي (إجباري)
  /// 'ELECTIVE' = مقرر اختياري
  /// 'GENERAL' = متطلب عام / جامعة
  String courseType;

  bool isGeneralRequirement;
  List<String> departments;

  CourseMetadata({
    required this.id,
    required this.name,
    required this.code,
    required this.creditHours,
    required this.instructor,
    this.examDate = '2026 / 01 / 15',
    this.defaultCommitteeSize = 20,
    this.courseType = 'CORE',
    this.isGeneralRequirement = false,
    required this.departments,
  }) {
    if (courseType == 'GENERAL') {
      isGeneralRequirement = true;
    }
  }

  String get departmentLabel => departments.length > 1
      ? 'عام (${departments.join(" + ")})'
      : (departments.isNotEmpty ? departments.first : 'عام');

  String get courseTypeLabel {
    switch (courseType) {
      case 'ELECTIVE':
        return 'مقرر اختياري';
      case 'GENERAL':
        return 'متطلب عام (جامعة)';
      case 'CORE':
      default:
        return 'مقرر أساسي (إجباري)';
    }
  }
}

/// 2. نموذج بيانات الطالب الأكاديمية وضوابط لائحة الساعات المعتمدة
class StudentRecord {
  final int id; // رقم الجلوس / الكود الجامعي
  final String name;
  final String department; // رمز القسم أو GENERAL
  final String status; // مستجد / باقي للاعادة
  final String levelLabel;
  final int previousEarnedHours;
  final double previousCgpa;
  final int registeredHours;
  final List<String> enrolledCourses;
  final int consecutiveProbationCount; // عدد الإنذارات الأكاديمية المتتالية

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

  /// الحد الأقصى للساعات المسموح بتسجيلها للطالب حسب معدله التراكمي (لائحة الساعات المعتمدة)
  int get maxAllowedHours {
    if (previousEarnedHours > 0 && previousCgpa < 2.0) {
      return 14; // عبء مخفض للطلاب الواقعين تحت الإنذار الأكاديمي
    }
    if (previousCgpa >= 3.0) {
      return 21; // حد أقصى موسع للمتفوقين (مرتبة الشرف)
    }
    return 18; // العبء القياسي للطالب المنتظم
  }

  /// تصنيف الموقف الأكاديمي المبدئي للطالب
  String get academicStandingLabel {
    if (previousEarnedHours > 0 && previousCgpa < 2.0) {
      return consecutiveProbationCount >= 2
          ? 'إنذار أكاديمي حرج (${consecutiveProbationCount + 1})'
          : 'إنذار أكاديمي (CGPA < 2.0)';
    }
    if (previousCgpa >= 3.4) return 'ممتاز (مرتبة شرف)';
    if (previousCgpa >= 3.0) return 'جيد جداً';
    return 'وضع أكاديمي منتظم';
  }
}

/// 3. نموذج الرصد وقواعد لائحة الساعات المعتمدة ومحرك الرأفة
class GradeEntry {
  double? attendance5; // الحضور والغياب (5)
  int? secretNumber; // الرقم السري المخصص لكراسة إجابة المادة
  double? practical10; // الامتحان العملي (10)
  double? midterm15; // اختبار منتصف الفصل - الميدترم (15)
  double? oral10; // الاختبار الشفهي (10)
  double? directCoursework40; // أعمال السنة المباشرة (40)
  double? written60; // الامتحان التحريري النهائي الخام (60)
  String? specialStatus; // 'غ' (غياب), 'عذر', 'حرمان'

  /// درجات الرأفة المضافة بقرار لجنة الكنترول (محفوظة بشكل مستقل للشفافية والرقابة)
  double graceMarksAdded;

  /// هل استُخدمت درجات الرأفة لجبر عتبة التحريري (30% = 18/60)؟
  bool writtenGraceApplied;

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
  });

  double get courseworkTotal40 {
    if (directCoursework40 != null) return directCoursework40!.clamp(0, 40);
    final sum = (attendance5 ?? 0) +
        (practical10 ?? 0) +
        (midterm15 ?? 0) +
        (oral10 ?? 0);
    return sum.clamp(0, 40);
  }

  bool get hasCoursework =>
      directCoursework40 != null ||
      attendance5 != null ||
      practical10 != null ||
      midterm15 != null ||
      oral10 != null;

  bool get isAbsent =>
      specialStatus == 'غ' ||
      specialStatus == 'غياب' ||
      specialStatus == 'Abs';

  bool get hasGraceMarks => graceMarksAdded > 0;

  /// المجموع النهائي من 100 شامل درجات الرأفة إن وجدت
  double get total100 {
    if (isAbsent) return courseworkTotal40;
    return (courseworkTotal40 + (written60 ?? 0) + graceMarksAdded)
        .clamp(0, 100);
  }

  /// عتبة اللائحة: الحصول على نسبة لا تقل عن 30% في التحريري (18 من 60) مع مراعاة جبر العتبة بالرأفة
  bool get passedWrittenThreshold {
    if (isAbsent) return false;
    final effectiveWritten =
        (written60 ?? 0) + (writtenGraceApplied ? graceMarksAdded : 0);
    return effectiveWritten >= 18.0;
  }

  /// جدول نقاط اللائحة الرسمية المعتمدة (Grade Points - 4.0 Scale)
  double get gradePoints {
    if (isAbsent || !passedWrittenThreshold) return 0.0;
    final t = total100;
    if (t >= 97) return 4.00;
    if (t >= 93) return 4.00; // A
    if (t >= 89) return 3.70; // A-
    if (t >= 84) return 3.30; // B+
    if (t >= 80) return 3.00; // B
    if (t >= 76) return 2.70; // B-
    if (t >= 73) return 2.30; // C+
    if (t >= 70) return 2.00; // C
    if (t >= 67) return 1.70; // C-
    if (t >= 64) return 1.30; // D+
    if (t >= 60) return 1.00; // D
    return 0.00; // F
  }

  /// التقدير اللفظي والرموز المعتمدة باللائحة
  String get letterGrade {
    if (isAbsent) return 'Abs';
    if (specialStatus != null && specialStatus!.isNotEmpty) {
      return specialStatus!;
    }
    if (!passedWrittenThreshold) return 'F';
    final t = total100;
    if (t >= 97) return 'A+';
    if (t >= 93) return 'A';
    if (t >= 89) return 'A-';
    if (t >= 84) return 'B+';
    if (t >= 80) return 'B';
    if (t >= 76) return 'B-';
    if (t >= 73) return 'C+';
    if (t >= 70) return 'C';
    if (t >= 67) return 'C-';
    if (t >= 64) return 'D+';
    if (t >= 60) return 'D';
    return 'F';
  }

  int earnedHours(int courseCreditHours) {
    return gradePoints > 0 ? courseCreditHours : 0;
  }

  double courseWeight(int courseCreditHours) {
    if (!passedWrittenThreshold) return 0.0;
    return gradePoints * earnedHours(courseCreditHours);
  }
}

/// 3-ب. نموذج حالة مرشحة للرأفة والرفع التلقائي (Mercy Simulation Candidate)
class MercyCandidate {
  final int studentId;
  final String studentName;
  final String department;
  final String courseName;
  final String courseCode;
  final String rescueType;
  final double currentTotal;
  final double currentWritten;
  final int requiredGraceMarks;
  final bool applyToWrittenThreshold;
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
    required this.courseCode,
    required this.rescueType,
    required this.currentTotal,
    required this.currentWritten,
    required this.requiredGraceMarks,
    this.applyToWrittenThreshold = false,
    required this.beforeGrade,
    required this.afterGrade,
    required this.beforeCgpa,
    required this.afterCgpa,
    this.isSelected = true,
  });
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
    this.actor = 'لجنة الكنترول',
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
        name: json['name']?.toString() ?? 'قسم عام',
        colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF2563EB,
      );
}

/// 6. نموذج إعدادات المؤسسة والهيكل الأكاديمي والتوقيعات الرسمية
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
  List<DepartmentConfig> departments;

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
    required this.departments,
    required this.presidentName,
    required this.deanName,
    required this.viceDeanName,
    required this.controlHeadName,
    required this.controlMember1Name,
    required this.controlMember2Name,
  });

  factory InstitutionSettings.defaultSettings({
    String levelName = 'الفرقة الثالثة',
    int levelNum = 3,
    bool? enableSpec,
  }) {
    final specEnabled = enableSpec ?? (levelNum >= 3);
    return InstitutionSettings(
      universityNameAr: 'جامعة العريش',
      universityNameEn: 'Arish University',
      facultyNameAr: 'كلية الحاسبات والمعلومات',
      facultyNameEn: 'Faculty of Computers & Information',
      universityLogoBase64: null,
      facultyLogoBase64: null,
      levelNameAr: levelName,
      levelNumber: levelNum,
      hasSpecialization: specEnabled,
      specializationStartLevel: 3,
      departments: specEnabled
          ? [
              DepartmentConfig(
                  code: 'CS', name: 'علوم الحاسب', colorValue: 0xFF2563EB),
              DepartmentConfig(
                  code: 'IS', name: 'نظم المعلومات', colorValue: 0xFF0D9488),
              DepartmentConfig(
                  code: 'IT',
                  name: 'تكنولوجيا المعلومات',
                  colorValue: 0xFFD97706),
            ]
          : [
              DepartmentConfig(
                  code: 'GENERAL', name: 'شعبة عامة', colorValue: 0xFF2563EB),
            ],
      presidentName: 'أ.د/ حسن عبدالمنعم الدمرداش',
      deanName: 'أ.د/ أحمد سلمي أرناؤوط',
      viceDeanName: 'أ.م.د/ محمد أحمد شمس',
      controlHeadName: 'د/ جابر حسن السيد',
      controlMember1Name: 'د/ أحمد سعيد المسلماني',
      controlMember2Name: 'د/ محمد مهدي الشربيني',
    );
  }

  List<DepartmentConfig> get activeDepartments {
    if (!hasSpecialization || departments.isEmpty) {
      return [
        DepartmentConfig(
          code: 'GENERAL',
          name: 'عام (بدون تشعيب)',
          colorValue: 0xFF2563EB,
        ),
      ];
    }
    return departments;
  }

  String getDepartmentDisplayName(String code) {
    if (code == 'ALL') return 'كل الشعب';
    if (code == 'GENERAL') return 'عام (بدون تشعيب)';
    final found = departments.where((d) => d.code == code);
    if (found.isNotEmpty) return '${found.first.name} ($code)';
    return code;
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
        'departments': departments.map((d) => d.toJson()).toList(),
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
      departments: parsedDepts,
      presidentName:
          json['presidentName']?.toString() ?? 'أ.د/ حسن عبدالمنعم الدمرداش',
      deanName: json['deanName']?.toString() ?? 'أ.د/ أحمد سلمي أرناؤوط',
      viceDeanName:
          json['viceDeanName']?.toString() ?? 'أ.م.د/ محمد أحمد شمس',
      controlHeadName:
          json['controlHeadName']?.toString() ?? 'د/ جابر حسن السيد',
      controlMember1Name:
          json['controlMember1Name']?.toString() ?? 'د/ أحمد سعيد المسلماني',
      controlMember2Name:
          json['controlMember2Name']?.toString() ?? 'د/ محمد مهدي الشربيني',
    );
  }
}

/// 7. نموذج حساب/ملف كنترول مستقل
class ControlProfile {
  String id;
  String title;
  String levelName;
  int levelNumber;
  String username;
  String pin;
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
        storageKey: json['storageKey']?.toString() ?? 'arish_control_db_state',
        createdAt: json['createdAt']?.toString() ?? '2026/01/01',
        useSeedData: json['useSeedData'] == true,
      );
}