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

  bool isGeneralRequirement; // للتوافق العكسي
  List<String> departments; // الأقسام المسجلة في المادة (CS, IS, IT)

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
    // مزامنة حالة المتطلب العام
    if (courseType == 'GENERAL') {
      isGeneralRequirement = true;
    }
  }

  String get departmentLabel => departments.length > 1
      ? 'عام (${departments.join(" + ")})'
      : departments.first;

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

/// 2. نموذج بيانات الطالب الأكاديمية
class StudentRecord {
  final int id; // رقم الجلوس / الكود الجامعي
  final String name;
  final String department; // CS, IS, IT
  final String status; // مستجد / باقي للاعادة
  final String levelLabel;
  final int previousEarnedHours;
  final double previousCgpa;
  final int registeredHours;
  final List<String> enrolledCourses;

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
  });

  double get estimatedPreviousPoints => previousEarnedHours * previousCgpa;
}

/// 3. نموذج الرصد وقواعد لائحة الساعات المعتمدة الموحدة
class GradeEntry {
  double? attendance5; // الحضور والغياب (5)
  int? secretNumber; // الرقم السري المخصص لكراسة إجابة المادة
  double? practical10; // الامتحان العملي (10)
  double? midterm15; // اختبار منتصف الفصل - الميدترم (15)
  double? oral10; // الاختبار الشفهي (10)
  double? directCoursework40; // أعمال السنة المباشرة (40)
  double? written60; // الامتحان التحريري النهائي (60)
  String? specialStatus; // 'غ' (غياب), 'عذر', 'حرمان'

  GradeEntry({
    this.secretNumber,
    this.attendance5,
    this.practical10,
    this.midterm15,
    this.oral10,
    this.directCoursework40,
    this.written60,
    this.specialStatus,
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

  double get total100 {
    if (isAbsent) return courseworkTotal40;
    return (courseworkTotal40 + (written60 ?? 0)).clamp(0, 100);
  }

  /// عتبة اللائحة: الحصول على نسبة لا تقل عن 30% في التحريري (18 من 60)
  bool get passedWrittenThreshold => !isAbsent && (written60 ?? 0) >= 18.0;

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