// test/control_system_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arish_control/models/control_models.dart';
import 'package:arish_control/services/database_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initializeDatabase();
    await DatabaseService.loginToControl(
      profileId: 'level_3_default',
      username: 'admin',
      pin: '2026',
      role: ControlRole.head,
    );
  });

  group('1. اختبارات معادلات الساعات المعتمدة والحالات الاستثنائية (IC / W / م.غ)', () {
    test('استبعاد IC و W من مقام حساب المعدل وحظر م.غ من الرأفة والتظلمات', () {
      final c1 = CourseMetadata(
        id: 'cs301',
        name: 'Algorithms',
        code: 'CS 301',
        creditHours: 3,
        instructor: 'د/ أحمد',
        departments: ['CS'],
      );
      final c2 = CourseMetadata(
        id: 'cs302',
        name: 'Compilers',
        code: 'CS 302',
        creditHours: 3,
        instructor: 'د/ علي',
        departments: ['CS'],
      );
      final c3 = CourseMetadata(
        id: 'cs303',
        name: 'Security',
        code: 'CS 303',
        creditHours: 3,
        instructor: 'د/ سامي',
        departments: ['CS'],
      );

      final st = StudentRecord(
        id: 8801,
        name: 'طالب اختبار الحالات',
        department: 'CS',
        status: 'مستجد',
        levelLabel: 'الفرقة الثالثة CS',
        previousEarnedHours: 0,
        previousCgpa: 0.0,
        registeredHours: 9,
        enrolledCourses: ['Algorithms', 'Compilers', 'Security'],
      );

      DatabaseService.addCourse(c1);
      DatabaseService.addCourse(c2);
      DatabaseService.addCourse(c3);
      DatabaseService.addStudent(st);

      // Algorithms: A (4.0)
      DatabaseService.saveGrade(
        courseName: 'Algorithms',
        studentId: 8801,
        grade: GradeEntry(directCoursework40: 36, written60: 58),
      );
      // Compilers: IC (غير مكتمل بعذر - يُستبعد من المقام)
      DatabaseService.saveGrade(
        courseName: 'Compilers',
        studentId: 8801,
        grade: GradeEntry(specialStatus: 'IC'),
      );
      // Security: م.غ (محضر غش - 0.0 ويُمنع من الرأفة والتظلم)
      DatabaseService.saveGrade(
        courseName: 'Security',
        studentId: 8801,
        grade: GradeEntry(directCoursework40: 39, written60: 20, specialStatus: 'م.غ'),
      );

      final summary = DatabaseService.calculateStudentAcademicSummary(st);
      // المقام = 3 ساعات (Algorithms) + 3 ساعات (Security) = 6 ساعات، والنقاط = 12 + 0 = 12 -> GPA = 2.000
      expect(summary.semGpa, 2.0);
      expect(summary.semEarnedHours, 3);

      // التأكد من حظر م.غ من الرأفة والتظلمات
      final mercyList = DatabaseService.simulateMercyRules();
      expect(mercyList.any((m) => m.studentId == 8801 && m.courseName == 'Security'), isFalse);

      final appeal = DatabaseService.submitGradeAppeal(
        receiptNumber: '999',
        student: st,
        course: c3,
      );
      expect(appeal, isNull);
    });
  });

  group('2. اختبارات الأمان SHA-256 والفاحص الذكي ومدقق التخرج', () {
    test('تشفير كلمة المرور بـ SHA-256 وإلغاء الرمز القديم 2026 فور التغيير', () async {
      await DatabaseService.updateActiveProfileCredentials(
        newTitle: 'كنترول الفرقة الثالثة',
        newUsername: 'admin',
        newPin: '987654',
      );

      expect(DatabaseService.verifyActiveUserPin('2026'), isFalse);
      expect(DatabaseService.verifyActiveUserPin('987654'), isTrue);
    });

    test('الفاحص الذكي قبل التشميع يكتشف الدرجات غير المرصودة والتضارب المنطقي', () {
      final c = CourseMetadata(
        id: 'cs310',
        name: 'AI',
        code: 'CS 310',
        creditHours: 3,
        instructor: 'د/ طارق',
        departments: ['CS'],
      );
      final s1 = StudentRecord(
        id: 8810,
        name: 'طالب غير مرصود',
        department: 'CS',
        status: 'مستجد',
        levelLabel: 'CS',
        previousEarnedHours: 0,
        previousCgpa: 0,
        registeredHours: 3,
        enrolledCourses: ['AI'],
      );
      final s2 = StudentRecord(
        id: 8811,
        name: 'طالب تحريري مرتفع وأعمال صفر',
        department: 'CS',
        status: 'مستجد',
        levelLabel: 'CS',
        previousEarnedHours: 0,
        previousCgpa: 0,
        registeredHours: 3,
        enrolledCourses: ['AI'],
      );

      DatabaseService.addCourse(c);
      DatabaseService.addStudent(s1);
      DatabaseService.addStudent(s2);
      DatabaseService.saveGrade(
        courseName: 'AI',
        studentId: 8811,
        grade: GradeEntry(directCoursework40: 0, written60: 50),
      );

      final anomalies = DatabaseService.runPreLockAnomalyAudit();
      expect(anomalies.any((a) => a.severity == 'CRITICAL'), isTrue);
      expect(anomalies.any((a) => a.category == 'تضارب منطقي'), isTrue);
    });

    test('مدقق التخرج يفحص إتمام الساعات المطلوبة (144س) والمعدل التراكمي', () {
      final gradStudent = StudentRecord(
        id: 8820,
        name: 'خريج مستوفٍ',
        department: 'CS',
        status: 'مستجد',
        levelLabel: 'الفرقة الرابعة CS',
        previousEarnedHours: 144,
        previousCgpa: 3.100,
        registeredHours: 0,
        enrolledCourses: [],
      );
      DatabaseService.addStudent(gradStudent);

      final audit = DatabaseService.runGraduationAudit(department: 'CS');
      final res = audit.firstWhere((r) => r.student.id == 8820);
      expect(res.isEligible, isTrue);
    });
  });
}