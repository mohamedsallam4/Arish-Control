// lib/services/report_service.dart
import 'package:arish_control/services/database_service.dart';

import '../models/control_models.dart';
import 'file_download_helper.dart';
import '../theme/control_logos.dart';

class ReportService {
  // =========================================================================
  // 1. كشف حضور وانصراف اللجان (Executive Committee Attendance & Exit Sheet)
  // =========================================================================
  static String buildAttendanceCommitteeHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
    int committeeSize = 20,
    int committeeIndex = 0, // 0 = كل اللجان دفعة واحدة بفاصل صفحات، 1..N = لجنة محددة
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? enrolledStudents
            : enrolledStudents.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final int totalCommittees =
        filtered.isEmpty ? 1 : ((filtered.length - 1) ~/ committeeSize) + 1;

    // تحديد اللجان المطلوبة (كل اللجان أو لجنة واحدة)
    final List<int> targetCommittees = committeeIndex == 0
        ? List.generate(totalCommittees, (i) => i + 1)
        : [committeeIndex.clamp(1, totalCommittees)];

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>كشف حضور وانصراف - ${course.name}</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 10mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", "Tahoma", "Cairo", sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; background-color: #FFFFFF; }');
    sb.writeln(
        '.report-wrapper { border: 2pt solid #1E3A8A; border-radius: 8px; padding: 14px; background: #FFFFFF; box-sizing: border-box; }');
    sb.writeln(
        '.page-break { page-break-after: always; margin-bottom: 25px; }');
    sb.writeln(
        '.meta-panel { display: flex; justify-content: space-between; background: #F8FAFC; border: 1pt solid #CBD5E1; border-radius: 6px; padding: 8px 12px; margin-bottom: 12px; font-size: 10pt; }');
    sb.writeln('.meta-item { font-weight: bold; color: #1E293B; }');
    sb.writeln('.meta-item span { color: #1E3A8A; font-weight: 900; }');
    sb.writeln(
        '.main-table { width: 100%; border-collapse: collapse; margin-top: 4px; }');
    sb.writeln(
        '.main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9.5pt; }');
    sb.writeln(
        '.main-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.col-seq { width: 3.5%; background-color: #F1F5F9; font-weight: bold; }');
    sb.writeln(
        '.col-id { width: 8.5%; font-weight: 900; color: #1E3A8A; font-size: 10.5pt; }');
    sb.writeln(
        '.main-table td.col-name, .col-name { width: 35%; text-align: right !important; padding-right: 8px !important; font-weight: bold; white-space: nowrap; }');
    sb.writeln('.col-level { width: 11%; color: #475569; font-weight: 600; white-space: nowrap; }');
    sb.writeln('.col-sign { width: 10%; }');
    sb.writeln('.col-model { width: 9%; }');
    sb.writeln('.col-notes { width: 13%; }');
    sb.writeln('tr:nth-child(even) td { background-color: #F8FAFC; }');
    sb.writeln(
        '.stats-bar { display: flex; justify-content: space-around; background: #F1F5F9; border: 1pt solid #94A3B8; border-radius: 6px; padding: 8px; margin-top: 14px; font-weight: bold; font-size: 10pt; color: #1E293B; }');
    sb.writeln('.stats-item span { color: #1E3A8A; font-weight: 900; }');
    sb.writeln(
        '.signatures-grid { display: flex; justify-content: space-between; margin-top: 22px; text-align: center; font-size: 10pt; font-weight: bold; color: #0F172A; }');
    sb.writeln('.sig-box { flex: 1; padding: 6px; }');
    sb.writeln(
        '.sig-line { margin-top: 25px; border-top: 1pt dotted #475569; width: 80%; margin-left: auto; margin-right: auto; }');
    sb.writeln(
        '@media print { button { display: none; } body { padding: 0; } }');
    sb.writeln('</style></head><body>');

    for (int tIdx = 0; tIdx < targetCommittees.length; tIdx++) {
      final cNum = targetCommittees[tIdx];
      final start = (cNum - 1) * committeeSize;
      final end = (start + committeeSize > filtered.length)
          ? filtered.length
          : start + committeeSize;
      final committeeStudents = (start < filtered.length)
          ? filtered.sublist(start, end)
          : <StudentRecord>[];

      final isLast = (tIdx == targetCommittees.length - 1);
      final wrapperClass =
          isLast ? 'report-wrapper' : 'report-wrapper page-break';

      sb.writeln('<div class="$wrapperClass">');

      // الترويسة المعتمدة المدمجة مع شعاري جامعة العريش وكلية الحاسبات والمعلومات
      sb.writeln(ControlLogos.buildOfficialHeaderHtml(
        reportTitle: 'كشف توقيعات وحضور وانصراف طلاب المستوى الثالث',
        academicYear: academicYear,
        semesterName: semesterName,
        badgeLabel: 'لجنة رقم ($cNum) من ($totalCommittees)',
        badgeColor: '#1E3A8A',
      ));

      sb.writeln('<div class="meta-panel">');
      sb.writeln(
          '<div class="meta-item">المقرر: <span>${course.name}</span> (${course.code})</div>');
      sb.writeln(
          '<div class="meta-item">أستاذ المادة: <span>${course.instructor}</span></div>');
      sb.writeln(
          '<div class="meta-item">تاريخ الامتحان: <span>${course.examDate}</span></div>');
      sb.writeln(
          '<div class="meta-item">طلاب اللجنة: <span>${committeeStudents.length}</span> طالب</div>');
      sb.writeln('</div>');

      sb.writeln('<table class="main-table"><thead><tr>');
      sb.writeln('<th class="col-seq">م</th>');
      sb.writeln('<th class="col-id">رقم الجلوس</th>');
      sb.writeln('<th class="col-name" style="text-align: right !important; padding-right: 8px;">اسم الطالب</th>');
      sb.writeln('<th class="col-level">المستوى / الشعبة</th>');
      sb.writeln('<th class="col-sign">حضور</th>');
      sb.writeln('<th class="col-sign">انصراف</th>');
      sb.writeln('<th class="col-model">رقم النموذج</th>');
      sb.writeln('<th class="col-notes">ملاحظات</th>');
      sb.writeln('</tr></thead><tbody>');

      for (int i = 0; i < committeeStudents.length; i++) {
        final st = committeeStudents[i];
        final overallSeq = start + i + 1;
        sb.writeln('<tr>');
        sb.writeln('<td class="col-seq">$overallSeq</td>');
        sb.writeln('<td class="col-id">${st.id}</td>');
        sb.writeln('<td class="col-name">${st.name}</td>');
        sb.writeln('<td class="col-level">${st.levelLabel}</td>');
        sb.writeln('<td></td><td></td><td></td><td></td>');
        sb.writeln('</tr>');
      }
      sb.writeln('</tbody></table>');

      sb.writeln('<div class="stats-bar">');
      sb.writeln('<div class="stats-item">حضور: .................</div>');
      sb.writeln('<div class="stats-item">غياب: .................</div>');
      sb.writeln('<div class="stats-item">غش/شغب: .................</div>');
      sb.writeln(
          '<div class="stats-item">إجمالي اللجنة: <span>${committeeStudents.length}</span> طالب</div>');
      sb.writeln('</div>');

      sb.writeln('<div class="signatures-grid">');
      sb.writeln(
          '<div class="sig-box">توقيع الملاحظين<div class="sig-line"></div></div>');
      sb.writeln(
          '<div class="sig-box">المراقب<div class="sig-line"></div></div>');
      sb.writeln(
          '<div class="sig-box">رئيس اللجان<div class="sig-line"></div></div>');
      sb.writeln('</div>');

      sb.writeln('</div>'); // end report-wrapper
    }

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 2. بيان رصد أعمال السنة 40 درجة (Executive Coursework Breakdown Sheet)
  // =========================================================================
  static String buildCoursework40Html({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> courseGrades,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
    bool includeGrades = true,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? enrolledStudents
            : enrolledStudents.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>بيان رصد أعمال السنة - ${course.name}</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 12mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", "Tahoma", "Cairo", sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; background-color: #FFFFFF; }');
    sb.writeln(
        '.report-wrapper { border: 2pt solid #0D9488; border-radius: 8px; padding: 14px; background: #FFFFFF; }');
    sb.writeln('.main-table { width: 100%; border-collapse: collapse; }');
    sb.writeln(
        '.main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9.5pt; }');
    sb.writeln(
        '.main-table th { background-color: #0F766E; color: #FFFFFF; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '.th-tot { background-color: #D97706 !important; color: #FFFFFF !important; font-size: 10pt; font-weight: 900; }');
    sb.writeln(
        '.col-seq { width: 5%; background-color: #F1F5F9; font-weight: bold; }');
    sb.writeln('.col-id { width: 11%; font-weight: 900; color: #0F766E; }');
    sb.writeln(
        '.main-table td.col-name, .col-name { width: 28%; text-align: right !important; padding-right: 8px !important; font-weight: bold; white-space: nowrap; }');
    sb.writeln('.col-level { width: 16%; color: #475569; font-weight: 600; }');
    sb.writeln('.col-mark { width: 8.5%; }');
    sb.writeln(
        '.col-tot { width: 11.5%; background-color: #FEF3C7; font-weight: 900; color: #92400E; font-size: 10.5pt; }');
    sb.writeln(
        'tr:nth-child(even) td:not(.col-tot) { background-color: #F8FAFC; }');
    sb.writeln(
        '.footer-panel { display: flex; justify-content: space-between; align-items: flex-end; margin-top: 25px; padding-top: 10px; border-top: 1.5pt solid #CBD5E1; }');
    sb.writeln(
        '.footer-info { font-size: 10pt; font-weight: bold; color: #475569; }');
    sb.writeln(
        '.instructor-card { border: 1.5pt solid #0D9488; background: #F0FDFA; padding: 10px 20px; border-radius: 8px; text-align: center; font-size: 10.5pt; font-weight: bold; }');
    sb.writeln(
        '.instructor-card .name { color: #0F766E; font-size: 11.5pt; font-weight: 900; margin-top: 4px; }');
    sb.writeln(
        '@media print { button { display: none; } body { padding: 0; } }');
    sb.writeln('</style></head><body>');

    sb.writeln('<div class="report-wrapper">');

    // الترويسة المعتمدة المدمجة مع شعاري جامعة العريش وكلية الحاسبات والمعلومات
    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'بيان رصد تفصيلي لدرجات أعمال السنة (40 درجة)',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'مقرر: ${course.name} (${course.code}) - ${course.courseTypeLabel}',
      badgeLabel:
          'القسم: ${departmentFilter == null || departmentFilter == "ALL" ? course.departmentLabel : departmentFilter}',
      badgeColor: '#0F766E',
    ));

    sb.writeln(
        '<div style="display:flex; justify-content:space-between; background:#F0FDFA; border:1pt solid #0D9488; border-radius:6px; padding:8px 12px; margin-bottom:12px; font-size:10pt; font-weight:bold;">');
    sb.writeln(
        '<div>القائم بالتدريس: <span style="color:#0F766E;">${course.instructor}</span></div>');
    sb.writeln(
        '<div>تاريخ الامتحان: <span style="color:#0F766E;">${course.examDate}</span></div>');
    sb.writeln(
        '<div>عدد الطلاب بالكشف: <span style="color:#0F766E;">${filtered.length} طالب</span></div>');
    sb.writeln('</div>');

    sb.writeln('<table class="main-table"><thead><tr>');
    sb.writeln('<th class="col-seq">م</th>');
    sb.writeln('<th class="col-name">اسم الطالب</th>');
    sb.writeln('<th class="col-level">المستوى</th>');
    sb.writeln('<th class="col-id">رقم الطالب</th>');
    sb.writeln('<th class="col-mark">الحضور<br>(5)</th>');
    sb.writeln('<th class="col-mark">عملي وتقييم<br>(10)</th>');
    sb.writeln('<th class="col-mark">منتصف الفصل<br>(15)</th>');
    sb.writeln('<th class="col-mark">الشفهي<br>(10)</th>');
    sb.writeln('<th class="th-tot">المجموع الكلي<br>(40)</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final g = courseGrades[st.id];
      final hasCw = g != null && g.hasCoursework;
      sb.writeln('<tr>');
      sb.writeln('<td class="col-seq">${i + 1}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td class="col-level">${st.levelLabel}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln(
          '<td class="col-mark">${includeGrades && g?.attendance5 != null ? g!.attendance5!.toStringAsFixed(1) : ""}</td>');
      sb.writeln(
          '<td class="col-mark">${includeGrades && g?.practical10 != null ? g!.practical10!.toStringAsFixed(1) : ""}</td>');
      sb.writeln(
          '<td class="col-mark">${includeGrades && g?.midterm15 != null ? g!.midterm15!.toStringAsFixed(1) : ""}</td>');
      sb.writeln(
          '<td class="col-mark">${includeGrades && g?.oral10 != null ? g!.oral10!.toStringAsFixed(1) : ""}</td>');
      sb.writeln(
          '<td class="col-tot">${includeGrades && hasCw ? g.courseworkTotal40.toStringAsFixed(1) : ""}</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<div class="footer-panel">');
    sb.writeln(
        '<div class="footer-info">إجمالي الطلاب المقيدين بالكشف: <b>${filtered.length}</b> طالب<br>كنترول كلية الحاسبات والمعلومات - جامعة العريش</div>');
    sb.writeln(
        '<div class="instructor-card">اعتماد أستاذ المادة<div class="name">${course.instructor}</div><br>التوقيع: ....................................</div>');
    sb.writeln('</div>');

    sb.writeln('</div>'); // end report-wrapper
    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 3. كشف رصد درجات نهائي - شيت الرصد 100 (Executive Final Grading Sheet)
  // =========================================================================
  static String buildFinalGradingSheetHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> courseGrades,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? enrolledStudents
            : enrolledStudents.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    int passedCount = 0;
    int failedCount = 0;
    int absentCount = 0;

    for (final st in filtered) {
      final g = courseGrades[st.id];
      if (g == null) continue;
      if (g.isAbsent) {
        absentCount++;
      } else if (g.gradePoints > 0) {
        passedCount++;
      } else {
        failedCount++;
      }
    }

    final totalAttended = filtered.length - absentCount;
    final passRate = totalAttended > 0
        ? ((passedCount / totalAttended) * 100).toStringAsFixed(1)
        : '0.0';

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>كشف رصد الدرجات النهائي - ${course.name}</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 12mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", "Tahoma", "Cairo", sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; background-color: #FFFFFF; }');
    sb.writeln(
        '.report-wrapper { border: 2pt solid #1E3A8A; border-radius: 8px; padding: 14px; background: #FFFFFF; }');
    sb.writeln(
        '.meta-panel { display: flex; justify-content: space-between; background: #F8FAFC; border: 1pt solid #CBD5E1; border-radius: 6px; padding: 8px 12px; margin-bottom: 12px; font-size: 10pt; font-weight: bold; }');
    sb.writeln('.meta-item span { color: #1E3A8A; font-weight: 900; }');
    sb.writeln('.main-table { width: 100%; border-collapse: collapse; }');
    sb.writeln(
        '.main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9.5pt; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-dept { background-color: #0369A1; color: #FFFFFF; font-size: 9.5pt; font-weight: bold; }');
    sb.writeln(
        '.th-ctrl { background-color: #B45309; color: #FFFFFF; font-size: 9.5pt; font-weight: bold; }');
    sb.writeln(
        '.sub-dept { background-color: #E0F2FE; color: #0369A1; font-weight: 800; font-size: 9.5pt; }');
    sb.writeln(
        '.sub-ctrl { background-color: #FEF3C7; color: #92400E; font-weight: 800; font-size: 9.5pt; }');
    sb.writeln(
        '.col-seq { width: 5%; background-color: #F1F5F9; font-weight: bold; }');
    sb.writeln(
        '.col-id { width: 12%; font-weight: 900; color: #1E3A8A; font-size: 10.5pt; }');
    sb.writeln(
        '.main-table td.col-name, .col-name { width: 29%; text-align: right !important; padding-right: 8px !important; font-weight: bold; white-space: nowrap; }');
    sb.writeln('.col-level { width: 16%; color: #475569; font-weight: 600; }');
    sb.writeln(
        '.col-cw { width: 12%; background-color: #F0F9FF; font-weight: bold; }');
    sb.writeln('.col-wr { width: 10%; }');
    sb.writeln(
        '.col-tot { width: 10%; background-color: #FEF9C3; font-weight: 900; color: #854D0E; font-size: 10.5pt; }');
    sb.writeln('.col-grd { width: 8%; font-weight: 900; }');
    sb.writeln(
        'tr:nth-child(even) td:not(.col-tot):not(.col-cw) { background-color: #F8FAFC; }');
    sb.writeln('.grd-a { background-color: #D1FAE5; color: #065F46; }');
    sb.writeln('.grd-b { background-color: #DBEAFE; color: #1E40AF; }');
    sb.writeln('.grd-c { background-color: #E0E7FF; color: #3730A3; }');
    sb.writeln('.grd-d { background-color: #FEF3C7; color: #92400E; }');
    sb.writeln('.grd-f { background-color: #FEE2E2; color: #991B1B; }');
    sb.writeln('.grd-abs { background-color: #F1F5F9; color: #64748B; }');
    sb.writeln(
        '.stats-panel { display: flex; justify-content: space-around; background: #F8FAFC; border: 1.5pt solid #1E3A8A; border-radius: 6px; padding: 10px; margin-top: 14px; font-weight: bold; font-size: 10pt; }');
    sb.writeln('.kpi-chip { text-align: center; }');
    sb.writeln(
        '.kpi-chip .num { font-size: 13pt; font-weight: 900; color: #1E3A8A; }');
    sb.writeln('.kpi-chip .lbl { font-size: 9pt; color: #64748B; }');
    sb.writeln(
        '.signatures-table { width: 100%; border: none; margin-top: 25px; border-collapse: separate; border-spacing: 12px; }');
    sb.writeln(
        '.signatures-table td { border: 1pt solid #CBD5E1; border-radius: 8px; padding: 10px; background: #F8FAFC; text-align: center; vertical-align: top; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.signatures-table .role { font-size: 9pt; color: #64748B; margin-bottom: 6px; }');
    sb.writeln(
        '.signatures-table .name { font-size: 11pt; color: #0F172A; font-weight: 900; }');
    sb.writeln(
        '@media print { button { display: none; } body { padding: 0; } }');
    sb.writeln('</style></head><body>');

    sb.writeln('<div class="report-wrapper">');

    // الترويسة المعتمدة المدمجة مع شعاري جامعة العريش وكلية الحاسبات والمعلومات
    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف رصد الدرجات النهائي (شيت الرصد 100 درجة)',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'مقرر: ${course.name} (${course.code}) - ${course.courseTypeLabel}',
      badgeLabel:
          'القسم: ${departmentFilter == null || departmentFilter == "ALL" ? course.departmentLabel : departmentFilter}',
      badgeColor: '#1E3A8A',
    ));

    sb.writeln('<div class="meta-panel">');
    sb.writeln('<div class="meta-item">الفرقة: <span>الثالثة</span></div>');
    sb.writeln(
        '<div class="meta-item">المادة: <span>${course.name}</span> (${course.code})</div>');
    sb.writeln(
        '<div class="meta-item">القسم: <span>${departmentFilter == null || departmentFilter == "ALL" ? course.departmentLabel : departmentFilter}</span></div>');
    sb.writeln(
        '<div class="meta-item">القائم بالتدريس: <span>${course.instructor}</span></div>');
    sb.writeln('</div>');

    sb.writeln('<table class="main-table"><thead>');
    sb.writeln('<tr>');
    sb.writeln('<th rowspan="2" class="th-sec col-seq">م</th>');
    sb.writeln('<th rowspan="2" class="th-sec col-id">رقم الجلوس</th>');
    sb.writeln('<th rowspan="2" class="th-sec col-name">اسم الطالب</th>');
    sb.writeln('<th rowspan="2" class="th-sec col-level">المستوى</th>');
    sb.writeln('<th class="th-dept">بيانات خاصة بالقسم</th>');
    sb.writeln('<th colspan="2" class="th-ctrl">بيانات خاصة بالكنترول</th>');
    sb.writeln('<th rowspan="2" class="th-sec col-grd">التقدير</th>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln('<th class="sub-dept">أعمال السنة: 40</th>');
    sb.writeln('<th class="sub-ctrl">التحريري: 60</th>');
    sb.writeln('<th class="sub-ctrl">المجموع: 100</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final g = courseGrades[st.id];
      final hasG = g != null;

      String grdClass = 'grd-f';
      if (hasG) {
        if (g.isAbsent || g.letterGrade == 'Abs') {
          grdClass = 'grd-abs';
        } else if (g.letterGrade.startsWith('A')) {
          grdClass = 'grd-a';
        } else if (g.letterGrade.startsWith('B')) {
          grdClass = 'grd-b';
        } else if (g.letterGrade.startsWith('C')) {
          grdClass = 'grd-c';
        } else if (g.letterGrade.startsWith('D')) {
          grdClass = 'grd-d';
        }
      }

      sb.writeln('<tr>');
      sb.writeln('<td class="col-seq">${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td class="col-level">${st.levelLabel}</td>');
      sb.writeln(
          '<td class="col-cw">${hasG && g.hasCoursework ? g.courseworkTotal40.toStringAsFixed(0) : ""}</td>');
      sb.writeln(
          '<td class="col-wr">${hasG ? (g.isAbsent ? "غ" : (g.written60?.toStringAsFixed(0) ?? "")) : ""}</td>');
      sb.writeln(
          '<td class="col-tot">${hasG ? g.total100.toStringAsFixed(0) : ""}</td>');
      sb.writeln(
          '<td class="col-grd $grdClass">${hasG ? g.letterGrade : ""}</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<div class="stats-panel">');
    sb.writeln(
        '<div class="kpi-chip"><div class="num">${filtered.length}</div><div class="lbl">المقيدون</div></div>');
    sb.writeln(
        '<div class="kpi-chip"><div class="num">$totalAttended</div><div class="lbl">الحضور</div></div>');
    sb.writeln(
        '<div class="kpi-chip"><div class="num" style="color:#64748B;">$absentCount</div><div class="lbl">الغياب</div></div>');
    sb.writeln(
        '<div class="kpi-chip"><div class="num" style="color:#059669;">$passedCount</div><div class="lbl">الناجحون</div></div>');
    sb.writeln(
        '<div class="kpi-chip"><div class="num" style="color:#DC2626;">$failedCount</div><div class="lbl">الراسبون</div></div>');
    sb.writeln(
        '<div class="kpi-chip"><div class="num" style="color:#D97706;">$passRate%</div><div class="lbl">نسبة النجاح</div></div>');
    sb.writeln('</div>');

    sb.writeln('<table class="signatures-table"><tr>');
    sb.writeln(
        '<td><div class="role">أستاذ المادة</div><div class="name">${course.instructor}</div><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td><div class="role">وكيل الكلية لشئون التعليم والطلاب</div><div class="name">أ.م.د/ محمد أحمد شمس</div><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td><div class="role">رئيس الكنترول</div><div class="name">د/ جابر حسن السيد</div><br>التوقيع: ........................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</div>'); // end report-wrapper
    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 4. بطاقات أرقام الجلوس للمقاعد (Executive Desk Seating Slips - 4 per A4)
  // =========================================================================
  static String buildDeskSeatingSlipsHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? students
            : students.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln(
        '<title>بطاقات أرقام جلوس ومقاعد الامتحان - الفرقة الثالثة</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 8mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", "Tahoma", "Cairo", sans-serif; direction: rtl; margin: 0; padding: 0; color: #0F172A; background-color: #FFFFFF; }');
    sb.writeln(
        '.cards-grid { display: grid; grid-template-columns: 1fr 1fr; grid-gap: 12px; }');
    sb.writeln(
        '.slip-card { border: 2pt solid #1E3A8A; border-radius: 10px; padding: 12px; background: #FFFFFF; box-sizing: border-box; min-height: 255px; display: flex; flex-direction: column; justify-content: space-between; page-break-inside: avoid; box-shadow: 0 1px 3px rgba(0,0,0,0.08); position: relative; }');
    sb.writeln(
        '.slip-header { display: flex; justify-content: space-between; align-items: center; border-bottom: 1.5pt solid #1E3A8A; padding-bottom: 6px; margin-bottom: 8px; }');
    sb.writeln(
        '.slip-header-title { font-size: 9.5pt; font-weight: 900; color: #1E3A8A; line-height: 1.3; }');
    sb.writeln(
        '.seat-badge { background: linear-gradient(135deg, #1E3A8A, #2563EB); color: #FFFFFF; border: 1.5pt solid #F59E0B; padding: 4px 12px; border-radius: 6px; font-size: 15pt; font-weight: 900; text-align: center; }');
    sb.writeln(
        '.student-name { font-size: 12pt; font-weight: 900; color: #0F172A; margin-bottom: 3px; }');
    sb.writeln(
        '.student-meta { font-size: 9pt; color: #475569; font-weight: bold; margin-bottom: 6px; }');
    sb.writeln(
        '.courses-table { width: 100%; border-collapse: collapse; margin-top: 4px; }');
    sb.writeln(
        '.courses-table th, .courses-table td { border: 0.5pt solid #94A3B8; padding: 2.5px 3px; text-align: center; font-size: 8.5pt; }');
    sb.writeln(
        '.courses-table th { background: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 8.5pt; }');
    sb.writeln(
        '.slip-footer { display: flex; justify-content: space-between; align-items: center; margin-top: 6px; padding-top: 4px; border-top: 1pt solid #CBD5E1; font-size: 8.5pt; font-weight: bold; color: #334155; }');
    sb.writeln('.page-break { page-break-after: always; }');
    sb.writeln('@media print { button { display: none; } }');
    sb.writeln('</style></head><body>');

    sb.writeln('<div class="cards-grid">');
    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];

      sb.writeln('<div class="slip-card">');
      sb.writeln('<div>');
      sb.writeln('<div class="slip-header">');
      sb.writeln(
          '<div class="slip-header-title">جامعة العريش - كلية الحاسبات والمعلومات<br>كنترول المستوى الثالث ($academicYear)</div>');
      sb.writeln('<div class="seat-badge">جلوس: ${st.id}</div>');
      sb.writeln('</div>');

      sb.writeln('<div class="student-name">${st.name}</div>');
      sb.writeln(
          '<div class="student-meta">الشعبة: <b style="color:#1E3A8A;">${st.department}</b> | الحالة: <b>${st.status}</b> | المستوى: الثالث</div>');

      sb.writeln('<table class="courses-table">');
      sb.writeln(
          '<thead><tr><th style="width:8%;">م</th><th>المقررات المسجلة للطالب</th><th style="width:25%;">الكود</th><th style="width:14%;">الساعات</th></tr></thead><tbody>');

      for (int cIdx = 0; cIdx < st.enrolledCourses.length; cIdx++) {
        final cName = st.enrolledCourses[cIdx];
        final courseObj = courses.firstWhere((c) => c.name == cName,
            orElse: () => courses.first);
        sb.writeln('<tr>');
        sb.writeln(
            '<td style="background:#F1F5F9; font-weight:bold;">${cIdx + 1}</td>');
        sb.writeln(
            '<td style="text-align:right; padding-right:4px; font-weight:bold;">$cName</td>');
        sb.writeln('<td>${courseObj.code}</td>');
        sb.writeln('<td>${courseObj.creditHours}</td>');
        sb.writeln('</tr>');
      }

      sb.writeln('</tbody></table>');
      sb.writeln('</div>');

      sb.writeln('<div class="slip-footer">');
      sb.writeln(
          '<span>إجمالي الساعات المسجلة: <b style="color:#1E3A8A;">${st.registeredHours} س</b></span>');
      sb.writeln('<span>رئيس الكنترول: د/ جابر حسن السيد</span>');
      sb.writeln('</div>');
      sb.writeln('</div>'); // end slip-card

      if ((i + 1) % 4 == 0 && (i + 1) < filtered.length) {
        sb.writeln(
            '</div><div class="page-break"></div><div class="cards-grid" style="margin-top:10px;">');
      }
    }
    sb.writeln('</div>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 5. بيان درجات الطالب الفردي الرسمي (Official Academic Transcript Certificate)
  // =========================================================================
  static String buildStudentTranscriptHtml({
    required StudentRecord student,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>شهادة بيان درجات - ${student.name}</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 12mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", "Tahoma", "Cairo", sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; background-color: #FFFFFF; }');
    sb.writeln(
        '.cert-border { border: 3pt double #1E3A8A; padding: 20px; border-radius: 12px; background: #FFFFFF; position: relative; }');
    sb.writeln(
        '.header-grid { display: flex; justify-content: space-between; align-items: center; border-bottom: 2pt solid #1E3A8A; padding-bottom: 12px; margin-bottom: 14px; }');
    sb.writeln(
        '.header-right { text-align: right; font-weight: 900; font-size: 11pt; color: #1E3A8A; line-height: 1.4; }');
    sb.writeln('.header-center { text-align: center; }');
    sb.writeln(
        '.header-center h2 { margin: 0; font-size: 16pt; font-weight: 900; color: #0F172A; }');
    sb.writeln(
        '.header-center p { margin: 4px 0 0; font-size: 11pt; color: #64748B; font-weight: bold; }');
    sb.writeln(
        '.seat-card { background: #F8FAFC; border: 1.5pt solid #1E3A8A; border-radius: 8px; padding: 8px 14px; text-align: center; font-weight: bold; font-size: 10pt; color: #64748B; }');
    sb.writeln(
        '.seat-card .id-num { font-size: 16pt; font-weight: 900; color: #1E3A8A; margin-top: 2px; }');
    sb.writeln(
        '.student-info-panel { background: #F8FAFC; border: 1pt solid #CBD5E1; border-radius: 8px; padding: 10px 16px; margin-bottom: 14px; }');
    sb.writeln('.student-info-table { width: 100%; border: none; }');
    sb.writeln(
        '.student-info-table td { border: none; padding: 4px 6px; font-size: 10.5pt; }');
    sb.writeln(
        '.student-info-table .label { color: #64748B; font-weight: bold; width: 15%; }');
    sb.writeln(
        '.student-info-table .value { color: #0F172A; font-weight: 900; width: 35%; }');
    sb.writeln(
        '.grades-table { width: 100%; border-collapse: collapse; margin-top: 8px; }');
    sb.writeln(
        '.grades-table th, .grades-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9.5pt; }');
    sb.writeln(
        '.grades-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '.tot-col { background-color: #FEF9C3; font-weight: 900; color: #854D0E; }');
    sb.writeln(
        'tr:nth-child(even) td:not(.tot-col) { background-color: #F8FAFC; }');
    sb.writeln(
        '.grd-a { background-color: #D1FAE5; color: #065F46; font-weight: 900; }');
    sb.writeln(
        '.grd-b { background-color: #DBEAFE; color: #1E40AF; font-weight: 900; }');
    sb.writeln(
        '.grd-c { background-color: #E0E7FF; color: #3730A3; font-weight: 900; }');
    sb.writeln(
        '.grd-d { background-color: #FEF3C7; color: #92400E; font-weight: 900; }');
    sb.writeln(
        '.grd-f { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }');
    sb.writeln(
        '.grd-abs { background-color: #F1F5F9; color: #64748B; font-weight: 900; }');
    sb.writeln(
        '.summary-container { display: flex; justify-content: space-between; margin-top: 14px; background: #F8FAFC; border: 1.5pt solid #1E3A8A; border-radius: 8px; padding: 10px; }');
    sb.writeln(
        '.summary-box { text-align: center; flex: 1; border-left: 1pt solid #CBD5E1; }');
    sb.writeln('.summary-box:last-child { border-left: none; }');
    sb.writeln(
        '.summary-box .num { font-size: 13pt; font-weight: 900; color: #1E3A8A; margin-top: 2px; }');
    sb.writeln(
        '.summary-box .lbl { font-size: 9pt; color: #64748B; font-weight: bold; }');
    sb.writeln(
        '.cgpa-box { background: linear-gradient(135deg, #FEF9C3, #FEF08A); border-radius: 6px; }');
    sb.writeln('.cgpa-box .num { color: #854D0E; }');
    sb.writeln(
        '.signatures-box { display: flex; justify-content: space-between; margin-top: 30px; text-align: center; font-weight: bold; font-size: 10.5pt; color: #0F172A; }');
    sb.writeln(
        '.sig-role { color: #64748B; font-size: 9pt; margin-bottom: 6px; }');
    sb.writeln('.sig-name { font-size: 11pt; font-weight: 900; }');
    sb.writeln(
        '@media print { button { display: none; } body { padding: 0; } }');
    sb.writeln('</style></head><body>');

    sb.writeln('<div class="cert-border">');
    sb.writeln('<div class="header-grid">');
    sb.writeln(
        '<div class="header-right">جامعة العريش<br>كلية الحاسبات والمعلومات<br>كنترول المستوى الثالث</div>');
    sb.writeln(
        '<div class="header-center"><h2>شهادة بيان درجات وتقديرات طالب</h2><p>عن نتائج $semesterName للعام الجامعي $academicYear</p></div>');
    sb.writeln(
        '<div class="seat-card"><div>رقم الجلوس</div><div class="id-num">${student.id}</div></div>');
    sb.writeln('</div>');

    sb.writeln(
        '<div class="student-info-panel"><table class="student-info-table">');
    sb.writeln(
        '<tr><td class="label">اسم الطالب:</td><td class="value" style="font-size:12pt; color:#1E3A8A;">${student.name}</td><td class="label">رقم الجلوس:</td><td class="value">${student.id}</td></tr>');
    sb.writeln(
        '<tr><td class="label">الكلية / القسم:</td><td class="value">حاسبات ومعلومات / شعبة ${student.department}</td><td class="label">حالة القيد:</td><td class="value">${student.status}</td></tr>');
    sb.writeln(
        '<tr><td class="label">المستوى الدراسي:</td><td class="value">المستوى الثالث (الساعات المعتمدة)</td><td class="label">الساعات المسجلة بالترم:</td><td class="value">${student.registeredHours} ساعة</td></tr>');
    sb.writeln('</table></div>');

    sb.writeln('<table class="grades-table"><thead><tr>');
    sb.writeln(
        '<th style="width:5%;">م</th><th>اسم المقرر الدراسي</th><th style="width:12%;">الكود</th><th style="width:8%;">الساعات</th>');
    sb.writeln(
        '<th style="width:11%;">أعمال سنة (40)</th><th style="width:11%;">تحريري (60)</th><th style="width:11%;">المجموع (100)</th>');
    sb.writeln(
        '<th style="width:8%;">النقاط</th><th style="width:9%;">التقدير</th><th style="width:9%;">الوزن</th>');
    sb.writeln('</tr></thead><tbody>');

    double semWeights = 0.0;
    int semRegHoursGpa = 0;
    int semEarnedHours = 0;

    for (int i = 0; i < student.enrolledCourses.length; i++) {
      final cName = student.enrolledCourses[i];
      final courseObj = courses.firstWhere((c) => c.name == cName,
          orElse: () => courses.first);
      final g = gradesMap[cName]?[student.id] ?? GradeEntry();

      final cw = g.courseworkTotal40;
      final wr = g.isAbsent ? 'غ' : (g.written60?.toStringAsFixed(0) ?? '-');
      final tot = g.total100;
      final pts = g.gradePoints;
      final eHrs = g.earnedHours(courseObj.creditHours);
      final wgt = g.courseWeight(courseObj.creditHours);
      final grd = g.letterGrade;

      if (!courseObj.isGeneralRequirement) {
        semWeights += wgt;
        semRegHoursGpa += courseObj.creditHours;
      }
      semEarnedHours += eHrs;

      String grdClass = 'grd-f';
      if (g.isAbsent || grd == 'Abs') {
        grdClass = 'grd-abs';
      } else if (grd.startsWith('A')) {
        grdClass = 'grd-a';
      } else if (grd.startsWith('B')) {
        grdClass = 'grd-b';
      } else if (grd.startsWith('C')) {
        grdClass = 'grd-c';
      } else if (grd.startsWith('D')) {
        grdClass = 'grd-d';
      }

      sb.writeln('<tr>');
      sb.writeln(
          '<td style="background:#F1F5F9; font-weight:bold;">${i + 1}</td>');
      sb.writeln(
          '<td style="text-align:right; padding-right:8px; font-weight:bold;">$cName</td>');
      sb.writeln('<td>${courseObj.code}</td>');
      sb.writeln('<td>${courseObj.creditHours}</td>');
      sb.writeln('<td>${g.hasCoursework ? cw.toStringAsFixed(0) : "-"}</td>');
      sb.writeln('<td>$wr</td>');
      sb.writeln(
          '<td class="tot-col">${g.written60 != null || g.isAbsent ? tot.toStringAsFixed(0) : "-"}</td>');
      sb.writeln('<td>$pts</td>');
      sb.writeln('<td class="$grdClass">$grd</td>');
      sb.writeln('<td>${wgt.toStringAsFixed(1)}</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
    final totalCumPoints = student.estimatedPreviousPoints + semWeights;
    final totalCumHoursGpa = student.previousEarnedHours + semRegHoursGpa;
    final totalCumEarned = student.previousEarnedHours + semEarnedHours;
    final newCgpa =
        totalCumHoursGpa > 0 ? (totalCumPoints / totalCumHoursGpa) : 0.0;

    sb.writeln('<div class="summary-container">');
    sb.writeln(
        '<div class="summary-box"><div class="lbl">ساعات الفصل المسجلة</div><div class="num">$semRegHoursGpa س</div></div>');
    sb.writeln(
        '<div class="summary-box"><div class="lbl">ساعات الفصل المكتسبة</div><div class="num">$semEarnedHours س</div></div>');
    sb.writeln(
        '<div class="summary-box"><div class="lbl">معدل الفصل (GPA)</div><div class="num">${semGpa.toStringAsFixed(3)}</div></div>');
    sb.writeln(
        '<div class="summary-box"><div class="lbl">إجمالي الساعات المكتسبة</div><div class="num">$totalCumEarned س</div></div>');
    sb.writeln(
        '<div class="summary-box cgpa-box"><div class="lbl" style="color:#854D0E;">المعدل التراكمي العام (CGPA)</div><div class="num">${newCgpa.toStringAsFixed(3)}</div></div>');
    sb.writeln('</div>');

    sb.writeln('<div class="signatures-box">');
    sb.writeln(
        '<div><div class="sig-role">رئيس الكنترول</div><div class="sig-name">د/ جابر حسن السيد</div><br>التوقيع: ........................</div>');
    sb.writeln(
        '<div><div class="sig-role">وكيل الكلية لشئون التعليم والطلاب</div><div class="sig-name">أ.م.د/ محمد أحمد شمس</div><br>التوقيع: ........................</div>');
    sb.writeln(
        '<div><div class="sig-role">يعتمد، عميد الكلية</div><div class="sig-name">أ.د/ أحمد سلمي أرناؤوط</div><br>التوقيع: ........................</div>');
    sb.writeln('</div>');

    sb.writeln('</div>'); // end cert-border
    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 6. طباعة جميع شهادات وبيانات الطلاب دفعة واحدة (Batch Transcripts)
  // =========================================================================
  static String buildAllStudentsTranscriptsHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? students
            : students.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>شهادات بيان درجات طلاب الفرقة الثالثة</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 12mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", "Tahoma", "Cairo", sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; background-color: #FFFFFF; }');
    sb.writeln(
        '.cert-border { border: 3pt double #1E3A8A; padding: 18px; border-radius: 12px; background: #FFFFFF; page-break-after: always; margin-bottom: 20px; }');
    sb.writeln('.cert-border:last-child { page-break-after: auto; }');
    sb.writeln(
        '.header-grid { display: flex; justify-content: space-between; align-items: center; border-bottom: 2pt solid #1E3A8A; padding-bottom: 10px; margin-bottom: 12px; }');
    sb.writeln(
        '.header-right { text-align: right; font-weight: 900; font-size: 10.5pt; color: #1E3A8A; line-height: 1.3; }');
    sb.writeln('.header-center { text-align: center; }');
    sb.writeln(
        '.header-center h2 { margin: 0; font-size: 15pt; font-weight: 900; color: #0F172A; }');
    sb.writeln(
        '.header-center p { margin: 3px 0 0; font-size: 10pt; color: #64748B; font-weight: bold; }');
    sb.writeln(
        '.seat-card { background: #F8FAFC; border: 1.5pt solid #1E3A8A; border-radius: 8px; padding: 6px 12px; text-align: center; font-weight: bold; font-size: 9.5pt; color: #64748B; }');
    sb.writeln(
        '.seat-card .id-num { font-size: 15pt; font-weight: 900; color: #1E3A8A; }');
    sb.writeln(
        '.student-info-panel { background: #F8FAFC; border: 1pt solid #CBD5E1; border-radius: 8px; padding: 8px 14px; margin-bottom: 12px; }');
    sb.writeln('.student-info-table { width: 100%; border: none; }');
    sb.writeln(
        '.student-info-table td { border: none; padding: 3px 6px; font-size: 10pt; }');
    sb.writeln(
        '.student-info-table .label { color: #64748B; font-weight: bold; width: 15%; }');
    sb.writeln(
        '.student-info-table .value { color: #0F172A; font-weight: 900; width: 35%; }');
    sb.writeln(
        '.grades-table { width: 100%; border-collapse: collapse; margin-top: 6px; }');
    sb.writeln(
        '.grades-table th, .grades-table td { border: 1pt solid #475569; padding: 4px 3px; text-align: center; vertical-align: middle; font-size: 9pt; }');
    sb.writeln(
        '.grades-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }');
    sb.writeln(
        '.tot-col { background-color: #FEF9C3; font-weight: 900; color: #854D0E; }');
    sb.writeln(
        'tr:nth-child(even) td:not(.tot-col) { background-color: #F8FAFC; }');
    sb.writeln(
        '.grd-a { background-color: #D1FAE5; color: #065F46; font-weight: 900; }');
    sb.writeln(
        '.grd-b { background-color: #DBEAFE; color: #1E40AF; font-weight: 900; }');
    sb.writeln(
        '.grd-c { background-color: #E0E7FF; color: #3730A3; font-weight: 900; }');
    sb.writeln(
        '.grd-d { background-color: #FEF3C7; color: #92400E; font-weight: 900; }');
    sb.writeln(
        '.grd-f { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }');
    sb.writeln(
        '.grd-abs { background-color: #F1F5F9; color: #64748B; font-weight: 900; }');
    sb.writeln(
        '.summary-container { display: flex; justify-content: space-between; margin-top: 12px; background: #F8FAFC; border: 1.5pt solid #1E3A8A; border-radius: 8px; padding: 8px; }');
    sb.writeln(
        '.summary-box { text-align: center; flex: 1; border-left: 1pt solid #CBD5E1; }');
    sb.writeln('.summary-box:last-child { border-left: none; }');
    sb.writeln(
        '.summary-box .num { font-size: 12pt; font-weight: 900; color: #1E3A8A; margin-top: 1px; }');
    sb.writeln(
        '.summary-box .lbl { font-size: 8.5pt; color: #64748B; font-weight: bold; }');
    sb.writeln(
        '.cgpa-box { background: linear-gradient(135deg, #FEF9C3, #FEF08A); border-radius: 6px; }');
    sb.writeln('.cgpa-box .num { color: #854D0E; }');
    sb.writeln(
        '.signatures-box { display: flex; justify-content: space-between; margin-top: 25px; text-align: center; font-weight: bold; font-size: 10pt; color: #0F172A; }');
    sb.writeln(
        '.sig-role { color: #64748B; font-size: 8.5pt; margin-bottom: 4px; }');
    sb.writeln('.sig-name { font-size: 10.5pt; font-weight: 900; }');
    sb.writeln(
        '@media print { button { display: none; } body { padding: 0; } }');
    sb.writeln('</style></head><body>');

    for (final student in filtered) {
      sb.writeln('<div class="cert-border">');
      sb.writeln('<div class="header-grid">');
      sb.writeln(
          '<div class="header-right">جامعة العريش<br>كلية الحاسبات والمعلومات<br>كنترول المستوى الثالث</div>');
      sb.writeln(
          '<div class="header-center"><h2>شهادة بيان درجات وتقديرات طالب</h2><p>عن نتائج $semesterName للعام الجامعي $academicYear</p></div>');
      sb.writeln(
          '<div class="seat-card"><div>رقم الجلوس</div><div class="id-num">${student.id}</div></div>');
      sb.writeln('</div>');

      sb.writeln(
          '<div class="student-info-panel"><table class="student-info-table">');
      sb.writeln(
          '<tr><td class="label">اسم الطالب:</td><td class="value" style="font-size:11pt; color:#1E3A8A;">${student.name}</td><td class="label">رقم الجلوس:</td><td class="value">${student.id}</td></tr>');
      sb.writeln(
          '<tr><td class="label">الكلية / القسم:</td><td class="value">حاسبات ومعلومات / شعبة ${student.department}</td><td class="label">حالة القيد:</td><td class="value">${student.status}</td></tr>');
      sb.writeln(
          '<tr><td class="label">المستوى الدراسي:</td><td class="value">المستوى الثالث (الساعات المعتمدة)</td><td class="label">الساعات المسجلة بالترم:</td><td class="value">${student.registeredHours} ساعة</td></tr>');
      sb.writeln('</table></div>');

      sb.writeln('<table class="grades-table"><thead><tr>');
      sb.writeln(
          '<th style="width:5%;">م</th><th>اسم المقرر الدراسي</th><th style="width:12%;">الكود</th><th style="width:8%;">الساعات</th>');
      sb.writeln(
          '<th style="width:11%;">أعمال سنة (40)</th><th style="width:11%;">تحريري (60)</th><th style="width:11%;">المجموع (100)</th>');
      sb.writeln(
          '<th style="width:8%;">النقاط</th><th style="width:9%;">التقدير</th><th style="width:9%;">الوزن</th>');
      sb.writeln('</tr></thead><tbody>');

      double semWeights = 0.0;
      int semRegHoursGpa = 0;
      int semEarnedHours = 0;

      for (int i = 0; i < student.enrolledCourses.length; i++) {
        final cName = student.enrolledCourses[i];
        final courseObj = courses.firstWhere((c) => c.name == cName,
            orElse: () => courses.first);
        final g = gradesMap[cName]?[student.id] ?? GradeEntry();

        final cw = g.courseworkTotal40;
        final wr = g.isAbsent ? 'غ' : (g.written60?.toStringAsFixed(0) ?? '-');
        final tot = g.total100;
        final pts = g.gradePoints;
        final eHrs = g.earnedHours(courseObj.creditHours);
        final wgt = g.courseWeight(courseObj.creditHours);
        final grd = g.letterGrade;

        if (!courseObj.isGeneralRequirement) {
          semWeights += wgt;
          semRegHoursGpa += courseObj.creditHours;
        }
        semEarnedHours += eHrs;

        String grdClass = 'grd-f';
        if (g.isAbsent || grd == 'Abs') {
          grdClass = 'grd-abs';
        } else if (grd.startsWith('A')) {
          grdClass = 'grd-a';
        } else if (grd.startsWith('B')) {
          grdClass = 'grd-b';
        } else if (grd.startsWith('C')) {
          grdClass = 'grd-c';
        } else if (grd.startsWith('D')) {
          grdClass = 'grd-d';
        }

        sb.writeln('<tr>');
        sb.writeln(
            '<td style="background:#F1F5F9; font-weight:bold;">${i + 1}</td>');
        sb.writeln(
            '<td style="text-align:right; padding-right:6px; font-weight:bold;">$cName</td>');
        sb.writeln('<td>${courseObj.code}</td>');
        sb.writeln('<td>${courseObj.creditHours}</td>');
        sb.writeln('<td>${g.hasCoursework ? cw.toStringAsFixed(0) : "-"}</td>');
        sb.writeln('<td>$wr</td>');
        sb.writeln(
            '<td class="tot-col">${g.written60 != null || g.isAbsent ? tot.toStringAsFixed(0) : "-"}</td>');
        sb.writeln('<td>$pts</td>');
        sb.writeln('<td class="$grdClass">$grd</td>');
        sb.writeln('<td>${wgt.toStringAsFixed(1)}</td>');
        sb.writeln('</tr>');
      }
      sb.writeln('</tbody></table>');

      final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
      final totalCumPoints = student.estimatedPreviousPoints + semWeights;
      final totalCumHoursGpa = student.previousEarnedHours + semRegHoursGpa;
      final totalCumEarned = student.previousEarnedHours + semEarnedHours;
      final newCgpa =
          totalCumHoursGpa > 0 ? (totalCumPoints / totalCumHoursGpa) : 0.0;

      sb.writeln('<div class="summary-container">');
      sb.writeln(
          '<div class="summary-box"><div class="lbl">ساعات الفصل</div><div class="num">$semRegHoursGpa س</div></div>');
      sb.writeln(
          '<div class="summary-box"><div class="lbl">مكتسب الفصل</div><div class="num">$semEarnedHours س</div></div>');
      sb.writeln(
          '<div class="summary-box"><div class="lbl">معدل الفصل GPA</div><div class="num">${semGpa.toStringAsFixed(3)}</div></div>');
      sb.writeln(
          '<div class="summary-box"><div class="lbl">مكتسب تراكمي</div><div class="num">$totalCumEarned س</div></div>');
      sb.writeln(
          '<div class="summary-box cgpa-box"><div class="lbl" style="color:#854D0E;">المعدل التراكمي CGPA</div><div class="num">${newCgpa.toStringAsFixed(3)}</div></div>');
      sb.writeln('</div>');

      sb.writeln('<div class="signatures-box">');
      sb.writeln(
          '<div><div class="sig-role">رئيس الكنترول</div><div class="sig-name">د/ جابر حسن السيد</div><br>التوقيع: ........................</div>');
      sb.writeln(
        '<div><div class="sig-role">وكيل الكلية لشئون التعليم والطلاب</div><div class="sig-name">أ.م.د/ محمد أحمد شمس</div><br>التوقيع: ........................</div>');
      sb.writeln(
          '<div><div class="sig-role">يعتمد، عميد الكلية</div><div class="sig-name">أ.د/ أحمد سلمي أرناؤوط</div><br>التوقيع: ........................</div>');
      sb.writeln('</div>');

      sb.writeln('</div>'); // end cert-border
    }

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 7. شيت النتيجة العام للإكسيل (Master Result Sheet - Excel Premium .xls)
  // =========================================================================
  static String buildMasterResultExcelHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final deptCourses = department == 'ALL'
        ? courses
        : courses.where((c) => c.departments.contains(department)).toList();

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>شيت نتيجة الفرقة الثالثة</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln('table { border-collapse: collapse; table-layout: fixed; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 3px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 12pt; font-weight: bold; height: 30px; }');
    sb.writeln(
        '.hdr-student { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 11pt; border: 1pt solid #0F172A; }');
    sb.writeln(
        '.hdr-prev { background-color: #334155; color: #FFFFFF; font-weight: bold; font-size: 11pt; border: 1pt solid #1E293B; }');
    sb.writeln(
        '.hdr-course-cs { background-color: #1D4ED8; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #1E3A8A; }');
    sb.writeln(
        '.hdr-course-is { background-color: #0D9488; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #0F766E; }');
    sb.writeln(
        '.hdr-course-it { background-color: #D97706; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #B45309; }');
    sb.writeln(
        '.hdr-course-gen { background-color: #475569; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #334155; }');
    sb.writeln(
        '.hdr-final { background-color: #B45309; color: #FFFFFF; font-weight: bold; font-size: 11pt; border: 1pt solid #78350F; }');
    sb.writeln(
        '.sub-hdr { background-color: #F1F5F9; color: #1E293B; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '.sub-hdr-tot { background-color: #E2E8F0; color: #0F172A; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '.grd-a { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.grd-b { background-color: #DBEAFE; color: #1E40AF; font-weight: bold; }');
    sb.writeln(
        '.grd-c { background-color: #E0E7FF; color: #3730A3; font-weight: bold; }');
    sb.writeln(
        '.grd-d { background-color: #FEF3C7; color: #92400E; font-weight: bold; }');
    sb.writeln(
        '.grd-f { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln(
        '.grd-abs { background-color: #F1F5F9; color: #64748B; font-weight: bold; }');
    sb.writeln(
        '.cgpa-cell { background-color: #FEF9C3; color: #854D0E; font-weight: 900; font-size: 11pt; border: 1.5pt solid #CA8A04; mso-number-format: "0\\.000"; }');
    sb.writeln(
        '.gpa-cell { background-color: #F8FAFC; color: #1E3A8A; font-weight: bold; mso-number-format: "0\\.000"; }');
    sb.writeln('.num-cell { mso-number-format: "0\\.0"; }');
    sb.writeln('.int-cell { mso-number-format: "0"; }');
    sb.writeln(
        '.text-cell { mso-number-format: "\\@"; text-align: right; padding-right: 6px; }');
    sb.writeln('</style></head><body>');

    final totalCols = 8 + (deptCourses.length * 7) + 7;

    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-subtitle">شيت رصد درجات ونتيجة طلاب الفرقة الثالثة (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');

    sb.writeln('<tr>');
    sb.writeln('<th colspan="4" class="hdr-student">بيانات الطالب</th>');
    sb.writeln(
        '<th colspan="4" class="hdr-prev">الموقف الأكاديمي التراكمي السابق</th>');
    for (final c in deptCourses) {
      final courseHdrClass = c.isGeneralRequirement
          ? 'hdr-course-gen'
          : (c.departments.contains('CS') && c.departments.length == 1
              ? 'hdr-course-cs'
              : (c.departments.contains('IS') && c.departments.length == 1
                  ? 'hdr-course-is'
                  : (c.departments.contains('IT') && c.departments.length == 1
                      ? 'hdr-course-it'
                      : 'hdr-student')));
      sb.writeln(
          '<th colspan="7" class="$courseHdrClass">${c.name} (${c.code})</th>');
    }
    sb.writeln(
        '<th colspan="7" class="hdr-final">الموقف الفصلي والمجمع النهائي بعد الترم</th>');
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'حالة القيد',
      'نقاط سابقة',
      'ساعات مسجلة',
      'ساعات مكتسبة',
      'المعدل السابق'
    ]) {
      sb.writeln('<th class="sub-hdr">$h</th>');
    }

    for (final c in deptCourses) {
      for (final h in [
        'أعمال (40)',
        'تحريري (60)',
        'المجموع (100)',
        'النقاط',
        'ساعات (${c.creditHours})',
        'الوزن',
        'التقدير'
      ]) {
        final isTot = h.contains('المجموع');
        sb.writeln('<th class="${isTot ? "sub-hdr-tot" : "sub-hdr"}">$h</th>');
      }
    }

    for (final h in [
      'أوزان الفصل',
      'ساعات الفصل',
      'مكتسب الفصل',
      'معدل الفصل (GPA)',
      'نقاط تراكمية',
      'مكتسب تراكمي',
      'المعدل العام (CGPA)'
    ]) {
      final isFinalCgpa = h.contains('CGPA');
      sb.writeln(
          '<th class="${isFinalCgpa ? "hdr-final" : "sub-hdr-tot"}">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      sb.writeln('<tr $rowBg>');
      sb.writeln('<td class="int-cell">${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#1E3A8A;">${st.id}</td>');
      sb.writeln(
          '<td class="text-cell" style="font-weight:bold;">${st.name}</td>');
      sb.writeln('<td>${st.status}</td>');
      sb.writeln(
          '<td class="num-cell">${st.estimatedPreviousPoints.toStringAsFixed(1)}</td>');
      sb.writeln('<td class="int-cell">${st.previousEarnedHours}</td>');
      sb.writeln('<td class="int-cell">${st.previousEarnedHours}</td>');
      sb.writeln(
          '<td class="gpa-cell">${st.previousCgpa.toStringAsFixed(3)}</td>');

      double semWeights = 0.0;
      int semRegHoursGpa = 0;
      int semEarnedHours = 0;

      for (final course in deptCourses) {
        final isEnrolled = st.enrolledCourses.contains(course.name);
        if (isEnrolled) {
          final g = gradesMap[course.name]?[st.id] ?? GradeEntry();
          final cw = g.courseworkTotal40;
          final wr = g.isAbsent ? 'غ' : (g.written60?.toStringAsFixed(0) ?? '');
          final tot = g.total100;
          final pts = g.gradePoints;
          final eHrs = g.earnedHours(course.creditHours);
          final wgt = g.courseWeight(course.creditHours);
          final grd = g.letterGrade;

          String grdClass = 'grd-f';
          if (grd == 'Abs' || g.isAbsent) {
            grdClass = 'grd-abs';
          } else if (grd.startsWith('A')) {
            grdClass = 'grd-a';
          } else if (grd.startsWith('B')) {
            grdClass = 'grd-b';
          } else if (grd.startsWith('C')) {
            grdClass = 'grd-c';
          } else if (grd.startsWith('D')) {
            grdClass = 'grd-d';
          }

          sb.writeln('<td class="num-cell">${cw.toStringAsFixed(0)}</td>');
          sb.writeln('<td>$wr</td>');
          sb.writeln(
              '<td style="font-weight:bold; background-color:#F1F5F9;">${tot.toStringAsFixed(0)}</td>');
          sb.writeln('<td>$pts</td>');
          sb.writeln('<td>$eHrs</td>');
          sb.writeln('<td class="num-cell">${wgt.toStringAsFixed(1)}</td>');
          sb.writeln('<td class="$grdClass">$grd</td>');

          if (!course.isGeneralRequirement) {
            semWeights += wgt;
            semRegHoursGpa += course.creditHours;
          }
          semEarnedHours += eHrs;
        } else {
          sb.writeln('<td style="color:#CBD5E1;">-</td>' * 7);
        }
      }

      final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
      final totalCumPoints = st.estimatedPreviousPoints + semWeights;
      final totalCumHoursGpa =
          studentHours(st.previousEarnedHours, semRegHoursGpa);
      final totalCumEarned = st.previousEarnedHours + semEarnedHours;
      final newCgpa =
          totalCumHoursGpa > 0 ? (totalCumPoints / totalCumHoursGpa) : 0.0;

      sb.writeln(
          '<td class="num-cell" style="font-weight:bold;">${semWeights.toStringAsFixed(1)}</td>');
      sb.writeln('<td class="int-cell">$semRegHoursGpa</td>');
      sb.writeln('<td class="int-cell">$semEarnedHours</td>');
      sb.writeln('<td class="gpa-cell">${semGpa.toStringAsFixed(3)}</td>');
      sb.writeln(
          '<td class="num-cell">${totalCumPoints.toStringAsFixed(1)}</td>');
      sb.writeln(
          '<td class="int-cell" style="font-weight:bold;">$totalCumEarned</td>');
      sb.writeln('<td class="cgpa-cell">${newCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">أعضاء الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ أحمد سعيد المسلماني</span><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ محمد مهدي الشربيني</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">أ.م.د/ محمد أحمد شمس</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:12px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:12pt; font-weight:bold; color:#1E3A8A;">أ.د/ أحمد سلمي أرناؤوط</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الجامعة</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">أ.د/ حسن عبدالمنعم الدمرداش</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  static int studentHours(int prev, int current) => prev + current;

  /// تنفيذ الطباعة الفورية / حفظ PDF
  static void printDocument(String htmlContent) {
    printHtmlDocument(htmlContent: htmlContent);
  }

  /// تنفيذ التنزيل لـ Word (.doc) أو Excel (.xls)
  static void downloadDocument({
    required String content,
    required String fileName,
    required String mimeType,
  }) {
    downloadFile(content: content, fileName: fileName, mimeType: mimeType);
  }

  /// 8. توليد شيت رصد فارغ لدكتور المادة (CSV مفتوح للإكسيل بترميز عربي سليم UTF-8 BOM)
  static String generateCourseGradingTemplateCsv({
    required CourseMetadata course,
    required List<StudentRecord> students,
  }) {
    final sb = StringBuffer();
    sb.write('\uFEFF');
    sb.writeln(
        'رقم الجلوس,اسم الطالب,الشعبة,حضور (5),عملي (10),ميدترم (15),شفهي (10),تحريري (60)');
    for (final st in students) {
      sb.writeln('${st.id},"${st.name}",${st.department},,,,,');
    }
    return sb.toString();
  }

  /// 9. محرك تحليل وقراءة درجات الطلاب آلياً من ملف CSV أو اللصق المباشر من Excel
  static Map<int, GradeEntry> parseGradesFromText(String rawText) {
    final Map<int, GradeEntry> parsed = {};
    if (rawText.trim().isEmpty) return parsed;

    // 1. إذا كان الملف المرفوع هو ملف Excel HTML (.xls) الذي تم تصديره من السيستم
    if (rawText.contains('<tr') || rawText.contains('<table')) {
      final rowRegex =
          RegExp(r'<tr[^>]*>(.*?)<\/tr>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<t[dh][^>]*>(.*?)<\/t[dh]>',
          dotAll: true, caseSensitive: false);
      final tagStripRegex = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(rawText)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex
            .allMatches(rowContent)
            .map((m) => (m.group(1) ?? '').replaceAll(tagStripRegex, '').trim())
            .toList();

        if (cells.length < 5) continue;

        // تجاهل صفوف العناوين والترويسة
        if (cells.any((c) =>
            c.contains('الجلوس') ||
            c.contains('الطالب') ||
            c.contains('المقرر'))) {
          continue;
        }

        int? sid = int.tryParse(cells[0]);
        int offset = 0;
        if (cells.length > 1) {
          final maybeId = int.tryParse(cells[1]);
          if (maybeId != null && maybeId >= 100) {
            sid = maybeId;
            offset = 1;
          }
        }

        if (sid == null || sid < 100) continue;

        double? att;
        double? prac;
        double? mid;
        double? oral;
        double? written;
        String? status;

        if (cells.length > offset + 3) att = double.tryParse(cells[offset + 3]);
        if (cells.length > offset + 4)
          prac = double.tryParse(cells[offset + 4]);
        if (cells.length > offset + 5) mid = double.tryParse(cells[offset + 5]);
        if (cells.length > offset + 6)
          oral = double.tryParse(cells[offset + 6]);

        if (cells.length > offset + 8) {
          final wrToken = cells[offset + 8];
          if (wrToken == 'غ' ||
              wrToken == 'غياب' ||
              wrToken.toLowerCase() == 'abs') {
            status = 'غ';
          } else {
            written = double.tryParse(wrToken);
          }
        }

        parsed[sid] = GradeEntry(
          attendance5: att,
          practical10: prac,
          midterm15: mid,
          oral10: oral,
          written60: written,
          specialStatus: status,
        );
      }

      if (parsed.isNotEmpty) return parsed;
    }

    // 2. إذا تم نسخ الخلايا مباشرة من الإكسيل (Ctrl+C) أو ملف CSV عادي
    final lines = rawText.split('\n');
    String sep = ',';
    if (lines.first.contains('\t')) {
      sep = '\t';
    } else if (lines.first.contains(';')) {
      sep = ';';
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.contains('جلوس') ||
          line.contains('ID') ||
          line.contains('اسم') ||
          line.contains('حضور') ||
          line.contains('تحريري')) {
        continue;
      }

      final parts =
          line.split(sep).map((p) => p.trim().replaceAll('"', '')).toList();
      if (parts.length < 2) continue;

      int? sid = int.tryParse(parts[0]);
      int dataStartIndex = 1;

      if (sid == null || sid < 100) {
        if (parts.length > 2) {
          final maybeId = int.tryParse(parts[1]);
          if (maybeId != null && maybeId >= 100) {
            sid = maybeId;
            dataStartIndex = 2;
          }
        }
      }

      if (sid == null) continue;

      if (parts.length >= 10 && sid >= 100) {
        final att = double.tryParse(parts[4]);
        final prac = double.tryParse(parts[5]);
        final mid = double.tryParse(parts[6]);
        final oral = double.tryParse(parts[7]);
        final wrToken = parts[9];
        String? status;
        double? written;
        if (wrToken == 'غ' ||
            wrToken == 'غياب' ||
            wrToken.toLowerCase() == 'abs') {
          status = 'غ';
        } else {
          written = double.tryParse(wrToken);
        }

        parsed[sid] = GradeEntry(
          attendance5: att,
          practical10: prac,
          midterm15: mid,
          oral10: oral,
          written60: written,
          specialStatus: status,
        );
        continue;
      }

      final List<String> gradeTokens = [];
      for (int i = dataStartIndex; i < parts.length; i++) {
        final token = parts[i];
        final isNum = double.tryParse(token) != null;
        final isAbsent =
            token == 'غ' || token == 'غياب' || token.toLowerCase() == 'abs';
        if (isNum || isAbsent || token.isEmpty) {
          gradeTokens.add(token);
        }
      }

      if (gradeTokens.isEmpty) continue;

      double? att;
      double? prac;
      double? mid;
      double? oral;
      double? written;
      String? status;

      if (gradeTokens.length >= 5) {
        att = double.tryParse(gradeTokens[0]);
        prac = double.tryParse(gradeTokens[1]);
        mid = double.tryParse(gradeTokens[2]);
        oral = double.tryParse(gradeTokens[3]);
        final wrToken = gradeTokens[4];
        if (wrToken == 'غ' ||
            wrToken == 'غياب' ||
            wrToken.toLowerCase() == 'abs') {
          status = 'غ';
        } else {
          written = double.tryParse(wrToken);
        }
      }

      parsed[sid] = GradeEntry(
        attendance5: att,
        practical10: prac,
        midterm15: mid,
        oral10: oral,
        written60: written,
        specialStatus: status,
      );
    }
    return parsed;
  }

  static Future<String?> pickFileContent() async {
    return await pickTextFile();
  }

  // =========================================================================
  // 10. شيت حصر وتصنيف طلاب الفرقة الثالثة (Student Census & Enrollment Sheet)
  // =========================================================================
  static String buildStudentsCensusExcelHtml({
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final csCount = filtered.where((s) => s.department == 'CS').length;
    final isCount = filtered.where((s) => s.department == 'IS').length;
    final itCount = filtered.where((s) => s.department == 'IT').length;
    final freshCount = filtered.where((s) => s.status == 'مستجد').length;
    final retainedCount = filtered.where((s) => s.status != 'مستجد').length;
    final totalEarnedHours =
        filtered.fold<int>(0, (sum, s) => sum + s.previousEarnedHours);
    final avgEarnedHours = filtered.isNotEmpty
        ? (totalEarnedHours / filtered.length).toStringAsFixed(1)
        : '0';

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>حصر طلاب الفرقة الثالثة</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.sub-hdr { background-color: #F1F5F9; color: #1E293B; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '.kpi-cell { background-color: #F8FAFC; font-weight: bold; font-size: 11pt; color: #1E3A8A; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; font-size: 9.5pt; }');
    sb.writeln(
        '.dept-cs { background-color: #DBEAFE; color: #1E40AF; font-weight: bold; }');
    sb.writeln(
        '.dept-is { background-color: #CCFBF1; color: #0F766E; font-weight: bold; }');
    sb.writeln(
        '.dept-it { background-color: #FEF3C7; color: #B45309; font-weight: bold; }');
    sb.writeln(
        '.status-fresh { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.status-retained { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln(
        '.gpa-safe { background-color: #ECFDF5; color: #047857; font-weight: bold; }');
    sb.writeln(
        '.gpa-prob { background-color: #FEF2F2; color: #B91C1C; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-subtitle">حصر وتصنيف طلاب الفرقة الثالثة (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec">المؤشرات العامة لحصر القيد</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي المقيدين</td><td class="kpi-cell">${filtered.length} طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">علوم الحاسب (CS)</td><td class="kpi-cell">$csCount طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">نظم المعلومات (IS)</td><td class="kpi-cell">$isCount طالب</td>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">تكنولوجيا المعلومات (IT)</td><td class="kpi-cell">$itCount طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">المستجدون</td><td class="kpi-cell" style="color:#059669;">$freshCount طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">الباقون للإعادة</td><td class="kpi-cell" style="color:#DC2626;">$retainedCount طالب</td>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي الساعات المكتسبة</td><td class="kpi-cell">$totalEarnedHours س</td>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط الساعات المكتسبة</td><td class="kpi-cell">$avgEarnedHours س/طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">الفصل الدراسي</td><td class="kpi-cell">$semesterName</td>');
    sb.writeln('</tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'حالة القيد',
      'المستوى الأكاديمي',
      'الساعات المكتسبة',
      'الساعات المسجلة',
      'المعدل التراكمي السابق (CGPA)',
      'الموقف الأكاديمي'
    ]) {
      sb.writeln('<th class="th-sec">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final deptClass = st.department == 'CS'
          ? 'dept-cs'
          : (st.department == 'IS' ? 'dept-is' : 'dept-it');
      final statusClass =
          st.status == 'مستجد' ? 'status-fresh' : 'status-retained';
      final gpaClass = st.previousCgpa >= 2.0 ? 'gpa-safe' : 'gpa-prob';
      final standingText =
          st.previousCgpa >= 2.0 ? 'وضع أكاديمي منتظم' : 'إنذار أكاديمي';

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#1E3A8A;">${st.id}</td>');
      sb.writeln(
          '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
      sb.writeln('<td class="$deptClass">${st.department}</td>');
      sb.writeln('<td class="$statusClass">${st.status}</td>');
      sb.writeln('<td>${st.levelLabel}</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${st.previousEarnedHours}</td>');
      sb.writeln('<td>${st.registeredHours}</td>');
      sb.writeln(
          '<td class="$gpaClass" style="mso-number-format:&quot;0.000&quot;;">${st.previousCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td class="$gpaClass">$standingText</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">أ.م.د/ محمد أحمد شمس</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">أ.د/ أحمد سلمي أرناؤوط</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 11. دليل المقررات الشامل متعدد الشيتات (Multi-Sheet Excel Workbook)
  // شيت عام للمقررات + شيت مستقل لكل مادة يضم الطلاب المسجلين بالبيانات المطلوبة
  // =========================================================================
  static String buildCoursesCatalogExcelHtml({
    required List<CourseMetadata> courses,
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filteredCourses = department == 'ALL'
        ? courses
        : courses.where((c) => c.departments.contains(department)).toList();

    final totalCreditHours =
        filteredCourses.fold<int>(0, (sum, c) => sum + c.creditHours);
    final coreCoursesCount =
        filteredCourses.where((c) => !c.isGeneralRequirement).length;
    final genCoursesCount =
        filteredCourses.where((c) => c.isGeneralRequirement).length;

    final sb = StringBuffer();
    sb.writeln('<?xml version="1.0" encoding="utf-8"?>');
    sb.writeln('<?mso-application progid="Excel.Sheet"?>');
    sb.writeln('<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" '
        'xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet" '
        'xmlns:html="http://www.w3.org/TR/REC-html40">');

    sb.writeln('<DocumentProperties xmlns="urn:schemas-microsoft-com:office:office">');
    sb.writeln('  <Title>دليل المقررات وكشوف قيد الطلاب</Title>');
    sb.writeln('  <Author>كنترول كلية الحاسبات والمعلومات - جامعة العريش</Author>');
    sb.writeln('  <Company>جامعة العريش</Company>');
    sb.writeln('</DocumentProperties>');

    sb.writeln('<Styles>');
    sb.writeln('  <Style ss:ID="Default" ss:Name="Normal">');
    sb.writeln('    <Alignment ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="TitleHdr">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="14" ss:Color="#FFFFFF" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="SubHdr">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#F59E0B" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#0F172A" ss:Pattern="Solid"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CourseBanner">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F766E" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#CCFBF1" ss:Pattern="Solid"/>');
    sb.writeln('    <Borders><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#0D9488"/></Borders>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="ThMain">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="ThCourse">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#0F766E" ss:Pattern="Solid"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CellReg">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CellName">');
    sb.writeln('    <Alignment ss:Horizontal="Right" ss:Vertical="Center"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A" ss:Bold="1"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CellId">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10.5" ss:Color="#1E3A8A" ss:Bold="1"/>');
    sb.writeln('    <NumberFormat ss:Format="0"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CellGpa">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#047857" ss:Bold="1"/>');
    sb.writeln('    <NumberFormat ss:Format="0.000"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CellFresh">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#065F46" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#D1FAE5" ss:Pattern="Solid"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CellRetained">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#991B1B" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#FEE2E2" ss:Pattern="Solid"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="CellDept">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E40AF" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#EFF6FF" ss:Pattern="Solid"/>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="KpiLbl">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#475569" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#E2E8F0" ss:Pattern="Solid"/>');
    sb.writeln('    <Borders><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="KpiVal">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#0F766E" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#F0FDFA" ss:Pattern="Solid"/>');
    sb.writeln('    <Borders><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="StatsBar">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E293B" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#F1F5F9" ss:Pattern="Solid"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#94A3B8"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#94A3B8"/>');
    sb.writeln('    </Borders>');
    sb.writeln('  </Style>');
    sb.writeln('  <Style ss:ID="SigBox">');
    sb.writeln('    <Alignment ss:Horizontal="Center" ss:Vertical="Center"/>');
    sb.writeln('    <Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#0F172A" ss:Bold="1"/>');
    sb.writeln('    <Interior ss:Color="#F8FAFC" ss:Pattern="Solid"/>');
    sb.writeln('    <Borders>');
    sb.writeln('      <Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('      <Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/>');
    sb.writeln('    </Borders>');
    sb.writeln('  </Style>');
    sb.writeln('</Styles>');

    // -------------------------------------------------------------
    // الشيت الأول: دليل المقررات العام (General Catalog Matrix)
    // -------------------------------------------------------------
    sb.writeln('<Worksheet ss:Name="دليل المقررات العام">');
    sb.writeln('  <Table>');
    sb.writeln('    <Column ss:Index="1" ss:Width="35"/>');
    sb.writeln('    <Column ss:Index="2" ss:Width="75"/>');
    sb.writeln('    <Column ss:Index="3" ss:Width="210"/>');
    sb.writeln('    <Column ss:Index="4" ss:Width="65"/>');
    sb.writeln('    <Column ss:Index="5" ss:Width="140"/>');
    sb.writeln('    <Column ss:Index="6" ss:Width="80"/>');
    sb.writeln('    <Column ss:Index="7" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="8" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="9" ss:Width="65"/>');
    sb.writeln('    <Column ss:Index="10" ss:Width="65"/>');
    sb.writeln('    <Column ss:Index="11" ss:Width="65"/>');
    sb.writeln('    <Column ss:Index="12" ss:Width="80"/>');

    sb.writeln('    <Row ss:Height="36">');
    sb.writeln('      <Cell ss:MergeAcross="11" ss:StyleID="TitleHdr"><Data ss:Type="String">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('    <Row ss:Height="26">');
    sb.writeln('      <Cell ss:MergeAcross="11" ss:StyleID="SubHdr"><Data ss:Type="String">دليل وخريطة مقررات الفرقة الثالثة (شعبة ${_escapeXml(department)}) - ${_escapeXml(semesterName)} للعام الجامعي ${_escapeXml(academicYear)}</Data></Cell>');
    sb.writeln('    </Row>');

    // ملخص الهيكل الإحصائي
    sb.writeln('    <Row ss:Height="24">');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiLbl"><Data ss:Type="String">إجمالي المقررات المطروحة</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiVal"><Data ss:Type="String">${filteredCourses.length} مقرر</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiLbl"><Data ss:Type="String">إجمالي الساعات المعتمدة</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiVal"><Data ss:Type="String">$totalCreditHours ساعة</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('    <Row ss:Height="24">');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiLbl"><Data ss:Type="String">مقررات تخصصية</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiVal"><Data ss:Type="String">$coreCoursesCount مقرر</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiLbl"><Data ss:Type="String">متطلبات عامة (P/F)</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="KpiVal"><Data ss:Type="String">$genCoursesCount مقرر</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('    <Row ss:Height="12"/>');

    sb.writeln('    <Row ss:Height="24">');
    for (final h in [
      'م',
      'كود المقرر',
      'اسم المقرر الدراسي',
      'الساعات',
      'أستاذ المادة',
      'الشعب',
      'نوع المقرر',
      'تاريخ الامتحان',
      'مسجلين CS',
      'مسجلين IS',
      'مسجلين IT',
      'إجمالي المسجلين'
    ]) {
      sb.writeln('      <Cell ss:StyleID="ThCourse"><Data ss:Type="String">$h</Data></Cell>');
    }
    sb.writeln('    </Row>');

    for (int i = 0; i < filteredCourses.length; i++) {
      final c = filteredCourses[i];
      final csEnr = students.where((s) => s.department == 'CS' && s.enrolledCourses.contains(c.name)).length;
      final isEnr = students.where((s) => s.department == 'IS' && s.enrolledCourses.contains(c.name)).length;
      final itEnr = students.where((s) => s.department == 'IT' && s.enrolledCourses.contains(c.name)).length;
      final totalEnr = csEnr + isEnr + itEnr;

      sb.writeln('    <Row ss:Height="20">');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellId"><Data ss:Type="String">${_escapeXml(c.code)}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(c.name)}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${c.creditHours}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.instructor)}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(c.departments.join("+"))}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.courseTypeLabel)}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.examDate)}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">$csEnr</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">$isEnr</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">$itEnr</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellId"><Data ss:Type="Number">$totalEnr</Data></Cell>');
      sb.writeln('    </Row>');
    }

    sb.writeln('    <Row ss:Height="14"/>');
    sb.writeln('    <Row ss:Height="28">');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: د/ جابر حسن السيد</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: أ.م.د/ محمد أحمد شمس</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">يعتمد، عميد الكلية: أ.د/ أحمد سلمي أرناؤوط</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الجامعة: أ.د/ حسن عبدالمنعم الدمرداش</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('  </Table>');
    sb.writeln('  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
    sb.writeln('</Worksheet>');

    // -------------------------------------------------------------------------------------
    // الشيتات الفرعية: شيت مستقل لكل مادة دراسية يحتوي على الطلاب المسجلين بالهيكل المطلوب
    // (الاسم / حالة القيد / ID / الساعات المكتسبة / CGPA / الشعبة)
    // -------------------------------------------------------------------------------------
    final Set<String> usedSheetNames = {'دليل المقررات العام'.toLowerCase()};

    for (int cIdx = 0; cIdx < filteredCourses.length; cIdx++) {
      final course = filteredCourses[cIdx];
      final enrolled = students.where((s) => s.enrolledCourses.contains(course.name)).toList()
        ..sort((a, b) => a.id.compareTo(b.id));

      final sheetName = _cleanSheetName('${course.code} - ${course.name}', usedSheetNames, cIdx + 1);

      final freshCount = enrolled.where((s) => s.status == 'مستجد').length;
      final retainedCount = enrolled.where((s) => s.status != 'مستجد').length;
      final avgGpa = enrolled.isNotEmpty
          ? (enrolled.map((s) => s.previousCgpa).reduce((a, b) => a + b) / enrolled.length).toStringAsFixed(3)
          : '0.000';

      sb.writeln('<Worksheet ss:Name="${_escapeXml(sheetName)}">');
      sb.writeln('  <Table>');
      sb.writeln('    <Column ss:Index="1" ss:Width="35"/>');
      sb.writeln('    <Column ss:Index="2" ss:Width="220"/>');
      sb.writeln('    <Column ss:Index="3" ss:Width="95"/>');
      sb.writeln('    <Column ss:Index="4" ss:Width="80"/>');
      sb.writeln('    <Column ss:Index="5" ss:Width="85"/>');
      sb.writeln('    <Column ss:Index="6" ss:Width="75"/>');
      sb.writeln('    <Column ss:Index="7" ss:Width="65"/>');

      // العنوان الاحترافي المعتمد
      sb.writeln('    <Row ss:Height="36">');
      sb.writeln('      <Cell ss:MergeAcross="6" ss:StyleID="TitleHdr"><Data ss:Type="String">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</Data></Cell>');
      sb.writeln('    </Row>');
      sb.writeln('    <Row ss:Height="26">');
      sb.writeln('      <Cell ss:MergeAcross="6" ss:StyleID="SubHdr"><Data ss:Type="String">كشف قيد وبيانات الطلاب المسجلين بمقرر: ${_escapeXml(course.name)} (${_escapeXml(course.code)})</Data></Cell>');
      sb.writeln('    </Row>');
      sb.writeln('    <Row ss:Height="24">');
      sb.writeln('      <Cell ss:MergeAcross="6" ss:StyleID="CourseBanner"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)} | الساعات: ${course.creditHours}س (${course.courseTypeLabel}) | الامتحان: ${_escapeXml(course.examDate)} | المقيدون: ${enrolled.length} طالب</Data></Cell>');
      sb.writeln('    </Row>');
      sb.writeln('    <Row ss:Height="10"/>');

      // أعمدة الجدول المحددة تماماً
      sb.writeln('    <Row ss:Height="24">');
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">م</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">الاسم</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">حالة القيد</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">ID</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">الساعات المكتسبة</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">CGPA</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">الشعبة</Data></Cell>');
      sb.writeln('    </Row>');

      if (enrolled.isEmpty) {
        sb.writeln('    <Row ss:Height="24">');
        sb.writeln('      <Cell ss:MergeAcross="6" ss:StyleID="CellReg"><Data ss:Type="String">لا يوجد طلاب مسجلون في هذا المقرر حالياً</Data></Cell>');
        sb.writeln('    </Row>');
      } else {
        for (int i = 0; i < enrolled.length; i++) {
          final st = enrolled[i];
          final isFresh = st.status == 'مستجد';
          final statusStyle = isFresh ? 'CellFresh' : 'CellRetained';

          sb.writeln('    <Row ss:Height="20">');
          sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
          sb.writeln('      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(st.name)}</Data></Cell>');
          sb.writeln('      <Cell ss:StyleID="$statusStyle"><Data ss:Type="String">${_escapeXml(st.status)}</Data></Cell>');
          sb.writeln('      <Cell ss:StyleID="CellId"><Data ss:Type="Number">${st.id}</Data></Cell>');
          sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${st.previousEarnedHours}</Data></Cell>');
          sb.writeln('      <Cell ss:StyleID="CellGpa"><Data ss:Type="Number">${st.previousCgpa}</Data></Cell>');
          sb.writeln('      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(st.department)}</Data></Cell>');
          sb.writeln('    </Row>');
        }
      }

      // شريط الإحصائية السفلي والتوقيعات
      sb.writeln('    <Row ss:Height="24">');
      sb.writeln('      <Cell ss:MergeAcross="6" ss:StyleID="StatsBar"><Data ss:Type="String">إجمالي الطلاب المسجلين: ${enrolled.length} طالب | المستجدون: $freshCount | الباقون للإعادة: $retainedCount | متوسط المعدل (CGPA): $avgGpa</Data></Cell>');
      sb.writeln('    </Row>');
      sb.writeln('    <Row ss:Height="12"/>');
      sb.writeln('    <Row ss:Height="28">');
      sb.writeln('      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)}</Data></Cell>');
      sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: د/ جابر حسن السيد</Data></Cell>');
      sb.writeln('      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: أ.م.د/ محمد أحمد شمس</Data></Cell>');
      sb.writeln('    </Row>');

      sb.writeln('  </Table>');
      sb.writeln('  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
      sb.writeln('</Worksheet>');
    }

    sb.writeln('</Workbook>');
    return sb.toString();
  }

  /// 11-ب. تنزيل كشف إكسيل مخصص لطلاب مقرر محدد بمفرده
  static String buildSingleCourseRosterExcel({
    required CourseMetadata course,
    required List<StudentRecord> allStudents,
    required String academicYear,
    required String semesterName,
  }) {
    final enrolled = allStudents.where((s) => s.enrolledCourses.contains(course.name)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln('<?xml version="1.0" encoding="utf-8"?>');
    sb.writeln('<?mso-application progid="Excel.Sheet"?>');
    sb.writeln('<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" '
        'xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">');

    sb.writeln('<Styles>');
    sb.writeln('  <Style ss:ID="Default" ss:Name="Normal"><Alignment ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/></Style>');
    sb.writeln('  <Style ss:ID="TitleHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="14" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/></Style>');
    sb.writeln('  <Style ss:ID="SubHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#F59E0B" ss:Bold="1"/><Interior ss:Color="#0F172A" ss:Pattern="Solid"/></Style>');
    sb.writeln('  <Style ss:ID="CourseBanner"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F766E" ss:Bold="1"/><Interior ss:Color="#CCFBF1" ss:Pattern="Solid"/></Style>');
    sb.writeln('  <Style ss:ID="ThMain"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="CellReg"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="CellName"><Alignment ss:Horizontal="Right" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A" ss:Bold="1"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="CellId"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10.5" ss:Color="#1E3A8A" ss:Bold="1"/><NumberFormat ss:Format="0"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="CellGpa"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#047857" ss:Bold="1"/><NumberFormat ss:Format="0.000"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="CellFresh"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#065F46" ss:Bold="1"/><Interior ss:Color="#D1FAE5" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="CellRetained"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#991B1B" ss:Bold="1"/><Interior ss:Color="#FEE2E2" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="CellDept"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E40AF" ss:Bold="1"/><Interior ss:Color="#EFF6FF" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="StatsBar"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E293B" ss:Bold="1"/><Interior ss:Color="#F1F5F9" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#94A3B8"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#94A3B8"/></Borders></Style>');
    sb.writeln('  <Style ss:ID="SigBox"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#0F172A" ss:Bold="1"/><Interior ss:Color="#F8FAFC" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('</Styles>');

    sb.writeln('<Worksheet ss:Name="كشف الطلاب المسجلين">');
    sb.writeln('  <Table>');
    sb.writeln('    <Column ss:Index="1" ss:Width="35"/>');
    sb.writeln('    <Column ss:Index="2" ss:Width="220"/>');
    sb.writeln('    <Column ss:Index="3" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="4" ss:Width="80"/>');
    sb.writeln('    <Column ss:Index="5" ss:Width="85"/>');
    sb.writeln('    <Column ss:Index="6" ss:Width="75"/>');
    sb.writeln('    <Column ss:Index="7" ss:Width="65"/>');

    sb.writeln('    <Row ss:Height="36"><Cell ss:MergeAcross="6" ss:StyleID="TitleHdr"><Data ss:Type="String">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</Data></Cell></Row>');
    sb.writeln('    <Row ss:Height="26"><Cell ss:MergeAcross="6" ss:StyleID="SubHdr"><Data ss:Type="String">كشف قيد وبيانات الطلاب المسجلين بمقرر: ${_escapeXml(course.name)} (${_escapeXml(course.code)})</Data></Cell></Row>');
    sb.writeln('    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="CourseBanner"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)} | الساعات: ${course.creditHours}س (${course.courseTypeLabel}) | الامتحان: ${_escapeXml(course.examDate)} | المقيدون: ${enrolled.length} طالب</Data></Cell></Row>');
    sb.writeln('    <Row ss:Height="10"/>');

    sb.writeln('    <Row ss:Height="24">');
    for (final h in ['م', 'الاسم', 'حالة القيد', 'ID', 'الساعات المكتسبة', 'CGPA', 'الشعبة']) {
      sb.writeln('      <Cell ss:StyleID="ThMain"><Data ss:Type="String">$h</Data></Cell>');
    }
    sb.writeln('    </Row>');

    for (int i = 0; i < enrolled.length; i++) {
      final st = enrolled[i];
      final isFresh = st.status == 'مستجد';
      final statusStyle = isFresh ? 'CellFresh' : 'CellRetained';

      sb.writeln('    <Row ss:Height="20">');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(st.name)}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="$statusStyle"><Data ss:Type="String">${_escapeXml(st.status)}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellId"><Data ss:Type="Number">${st.id}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${st.previousEarnedHours}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellGpa"><Data ss:Type="Number">${st.previousCgpa}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(st.department)}</Data></Cell>');
      sb.writeln('    </Row>');
    }

    sb.writeln('    <Row ss:Height="24">');
    sb.writeln('      <Cell ss:MergeAcross="6" ss:StyleID="StatsBar"><Data ss:Type="String">إجمالي المقيدين بالكشف: ${enrolled.length} طالب | الفصل: ${_escapeXml(semesterName)} (${_escapeXml(academicYear)})</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('    <Row ss:Height="12"/>');
    sb.writeln('    <Row ss:Height="28">');
    sb.writeln('      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)}</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: د/ جابر حسن السيد</Data></Cell>');
    sb.writeln('      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: أ.م.د/ محمد أحمد شمس</Data></Cell>');
    sb.writeln('    </Row>');

    sb.writeln('  </Table>');
    sb.writeln('  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
    sb.writeln('</Worksheet>');
    sb.writeln('</Workbook>');
    return sb.toString();
  }

  static String _escapeXml(Object? value) {
    if (value == null) return '';
    return value
        .toString()
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _cleanSheetName(String rawName, Set<String> existingNames, int fallbackIdx) {
    var name = rawName
        .replaceAll(RegExp(r'[\/\\?*\[\]:]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.isEmpty) name = 'مقرر $fallbackIdx';
    if (name.length > 28) {
      name = name.substring(0, 28).trim();
    }
    var unique = name;
    int counter = 2;
    while (existingNames.contains(unique.toLowerCase())) {
      final suffix = ' ($counter)';
      final maxLen = 31 - suffix.length;
      final base = name.length > maxLen ? name.substring(0, maxLen).trim() : name;
      unique = '$base$suffix';
      counter++;
    }
    existingNames.add(unique.toLowerCase());
    return unique;
  }

  /// 12. التقرير الإحصائي والتحليل البياني للمعدلات CGPA مع شارت بياني احترافي
  static String buildCgpaAnalyticsExcelHtml({
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => b.previousCgpa.compareTo(a.previousCgpa));

    final total = filtered.length;
    final avgCgpa = total > 0
        ? filtered.map((s) => s.previousCgpa).reduce((a, b) => a + b) / total
        : 0.0;
    final maxCgpa = total > 0 ? filtered.first.previousCgpa : 0.0;
    final minCgpa = total > 0 ? filtered.last.previousCgpa : 0.0;
    final topStudent = total > 0 ? filtered.first : null;

    final t1 = filtered.where((s) => s.previousCgpa >= 3.4).toList();
    final t2 = filtered
        .where((s) => s.previousCgpa >= 3.0 && s.previousCgpa < 3.4)
        .toList();
    final t3 = filtered
        .where((s) => s.previousCgpa >= 2.4 && s.previousCgpa < 3.0)
        .toList();
    final t4 = filtered
        .where((s) => s.previousCgpa >= 2.0 && s.previousCgpa < 2.4)
        .toList();
    final t5 = filtered.where((s) => s.previousCgpa < 2.0).toList();

    final p1 = total > 0 ? (t1.length / total) * 100 : 0.0;
    final p2 = total > 0 ? (t2.length / total) * 100 : 0.0;
    final p3 = total > 0 ? (t3.length / total) * 100 : 0.0;
    final p4 = total > 0 ? (t4.length / total) * 100 : 0.0;
    final p5 = total > 0 ? (t5.length / total) * 100 : 0.0;

    final safeCount = filtered.where((s) => s.previousCgpa >= 2.0).length;
    final safePercent =
        total > 0 ? ((safeCount / total) * 100).toStringAsFixed(1) : '0';
    final probPercent =
        total > 0 ? ((t5.length / total) * 100).toStringAsFixed(1) : '0';

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>التحليل الإحصائي للمعدلات</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #B45309; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.kpi-cell { background-color: #FEF3C7; font-weight: 900; font-size: 12pt; color: #92400E; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; font-size: 9.5pt; }');
    sb.writeln(
        '.tier-t1 { background-color: #D1FAE5; color: #065F46; font-weight: 900; }');
    sb.writeln(
        '.tier-t2 { background-color: #DBEAFE; color: #1E40AF; font-weight: 900; }');
    sb.writeln(
        '.tier-t3 { background-color: #CCFBF1; color: #0F766E; font-weight: 900; }');
    sb.writeln(
        '.tier-t4 { background-color: #FEF3C7; color: #92400E; font-weight: 900; }');
    sb.writeln(
        '.tier-t5 { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-subtitle">التقرير الإحصائي الشامل والتحليل البياني للمعدلات التراكمية (CGPA) - شعبة $department ($semesterName - $academicYear)</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec">المؤشرات الإحصائية العامة للمعدل التراكمي (CGPA Analytics)</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط المعدل التراكمي</td><td class="kpi-cell">${avgCgpa.toStringAsFixed(3)}</td>');
    sb.writeln(
        '<td class="kpi-lbl">أعلى معدل مسجل</td><td class="kpi-cell" style="color:#059669;">${maxCgpa.toStringAsFixed(3)} (${topStudent != null ? topStudent.name : ""})</td>');
    sb.writeln(
        '<td class="kpi-lbl">أدنى معدل مسجل</td><td class="kpi-cell" style="color:#DC2626;">${minCgpa.toStringAsFixed(3)}</td>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي الطلاب المفحوصين</td><td class="kpi-cell">$total طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">في الوضع الآمن (≥ 2.0)</td><td class="kpi-cell" style="color:#059669;">$safeCount طالب ($safePercent%)</td>');
    sb.writeln(
        '<td class="kpi-lbl">دائرة الإنذار الأكاديمي (< 2.0)</td><td class="kpi-cell" style="color:#DC2626;">${t5.length} طالب ($probPercent%)</td>');
    sb.writeln('</tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec" style="background-color:#B45309;">التوزيع البياني والتكراري لشرائح التقديرات (CGPA Distribution Visual Chart)</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:18%;">الشريحة الأكاديمية</th>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:14%;">نطاق المعدل</th>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:10%;">عدد الطلاب</th>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:10%;">النسبة المئوية</th>');
    sb.writeln(
        '<th colspan="2" style="background:#F1F5F9; color:#1E293B; width:48%;">التمثيل البياني للشريحة (Visual Bar Chart)</th>');
    sb.writeln('</tr>');

    final tiersData = [
      (
        'ممتاز (Excellent)',
        '3.400 - 4.000',
        t1.length,
        p1,
        'tier-t1',
        '#10B981'
      ),
      (
        'جيد جداً (Very Good)',
        '3.000 - 3.399',
        t2.length,
        p2,
        'tier-t2',
        '#2563EB'
      ),
      ('جيد (Good)', '2.400 - 2.999', t3.length, p3, 'tier-t3', '#0D9488'),
      ('مقبول (Pass)', '2.000 - 2.399', t4.length, p4, 'tier-t4', '#F59E0B'),
      (
        'إنذار أكاديمي (Probation)',
        'أقل من 2.000',
        t5.length,
        p5,
        'tier-t5',
        '#EF4444'
      ),
    ];

    for (final item in tiersData) {
      final name = item.$1;
      final range = item.$2;
      final count = item.$3;
      final pct = item.$4;
      final cssClass = item.$5;
      final barColor = item.$6;
      final barWidthPct = pct.clamp(2.0, 100.0).toStringAsFixed(1);

      sb.writeln('<tr>');
      sb.writeln('<td class="$cssClass">$name</td>');
      sb.writeln('<td style="font-weight:bold;">$range</td>');
      sb.writeln('<td style="font-weight:900; font-size:11pt;">$count</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${pct.toStringAsFixed(1)}%</td>');
      sb.writeln(
          '<td colspan="2" style="text-align:right; padding:4px 8px; background:#F8FAFC;">');
      sb.writeln(
          '<div style="background:#E2E8F0; border-radius:6px; height:22px; width:100%; overflow:hidden; display:flex;">');
      if (pct > 0) {
        sb.writeln(
            '<div style="background:$barColor; height:22px; width:$barWidthPct%; text-align:center; color:#FFFFFF; font-size:9pt; line-height:22px; font-weight:bold; border-radius:5px;">');
        sb.writeln('${pct.toStringAsFixed(1)}% ($count)');
        sb.writeln('</div>');
      } else {
        sb.writeln(
            '<span style="color:#94A3B8; font-size:8.5pt; line-height:22px; padding-right:8px;">0.0% (لا يوجد طلاب)</span>');
      }
      sb.writeln('</div>');
      sb.writeln('</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln('<tr>');
    for (final h in [
      'الترتيب',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'حالة القيد',
      'الساعات المكتسبة',
      'المعدل التراكمي (CGPA)',
      'التقدير الأكاديمي',
      'المؤشر البياني للمعدل'
    ]) {
      sb.writeln('<th class="th-sec">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';

      String standingLabel = 'إنذار أكاديمي';
      String standingClass = 'tier-t5';
      String meterColor = '#EF4444';
      if (st.previousCgpa >= 3.4) {
        standingLabel = 'ممتاز';
        standingClass = 'tier-t1';
        meterColor = '#10B981';
      } else if (st.previousCgpa >= 3.0) {
        standingLabel = 'جيد جداً';
        standingClass = 'tier-t2';
        meterColor = '#2563EB';
      } else if (st.previousCgpa >= 2.4) {
        standingLabel = 'جيد';
        standingClass = 'tier-t3';
        meterColor = '#0D9488';
      } else if (st.previousCgpa >= 2.0) {
        standingLabel = 'مقبول';
        standingClass = 'tier-t4';
        meterColor = '#F59E0B';
      }

      final gpaPercent =
          ((st.previousCgpa / 4.0) * 100).clamp(0.0, 100.0).toStringAsFixed(1);

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td style="font-weight:bold;">${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#1E3A8A;">${st.id}</td>');
      sb.writeln(
          '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln('<td>${st.status}</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${st.previousEarnedHours}</td>');
      sb.writeln(
          '<td class="$standingClass" style="mso-number-format:&quot;0.000&quot;; font-size:10.5pt;">${st.previousCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td class="$standingClass">$standingLabel</td>');
      sb.writeln(
          '<td style="padding:4px 6px; text-align:right; background:#F8FAFC;">');
      sb.writeln(
          '<div style="background:#E2E8F0; border-radius:4px; height:16px; width:100%; overflow:hidden;">');
      sb.writeln(
          '<div style="background:$meterColor; height:16px; width:$gpaPercent%; border-radius:4px;"></div>');
      sb.writeln('</div>');
      sb.writeln('</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">أ.م.د/ محمد أحمد شمس</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #B45309; border-radius:8px; padding:10px; background:#FEF3C7; text-align:center;">'
        '<span style="font-size:9pt; color:#92400E; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#92400E;">أ.د/ أحمد سلمي أرناؤوط</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 13. تقرير الموقف الأكاديمي وحالة القيد (مستجد / باقي للإعادة والإنذارات)
  // =========================================================================
  static String buildAcademicStatusExcelHtml({
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final freshmen = filtered.where((s) => s.status == 'مستجد').toList();
    final retained = filtered.where((s) => s.status != 'مستجد').toList();

    final avgFreshCgpa = freshmen.isNotEmpty
        ? (freshmen.map((s) => s.previousCgpa).reduce((a, b) => a + b) /
                freshmen.length)
            .toStringAsFixed(3)
        : '0.000';
    final avgRetainedCgpa = retained.isNotEmpty
        ? (retained.map((s) => s.previousCgpa).reduce((a, b) => a + b) /
                retained.length)
            .toStringAsFixed(3)
        : '0.000';

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>الموقف الأكاديمي وحالة القيد</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #059669; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec-fresh { background-color: #065F46; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.th-sec-ret { background-color: #991B1B; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.kpi-cell { background-color: #ECFDF5; font-weight: 900; font-size: 11.5pt; color: #065F46; }');
    sb.writeln(
        '.kpi-cell-ret { background-color: #FEF2F2; font-weight: 900; font-size: 11.5pt; color: #991B1B; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; font-size: 9.5pt; }');
    sb.writeln(
        '.badge-safe { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.badge-prob { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-subtitle">تقرير متابعة حالة القيد والإنذارات الأكاديمية (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec-fresh" style="background:#0F172A;">مؤشرات حالة القيد المقارنة</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي المستجدين</td><td class="kpi-cell">${freshmen.length} طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">نسبة المستجدين</td><td class="kpi-cell">${filtered.isNotEmpty ? ((freshmen.length / filtered.length) * 100).toStringAsFixed(1) : 0}%</td>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط معدل المستجدين</td><td class="kpi-cell">$avgFreshCgpa</td>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي الباقين للإعادة</td><td class="kpi-cell-ret">${retained.length} طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">نسبة الباقين للإعادة</td><td class="kpi-cell-ret">${filtered.isNotEmpty ? ((retained.length / filtered.length) * 100).toStringAsFixed(1) : 0}%</td>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط معدل الباقين</td><td class="kpi-cell-ret">$avgRetainedCgpa</td>');
    sb.writeln('</tr>');
    sb.writeln('</table>');

    // Section 1: Retained students table
    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln(
        '<tr><th colspan="8" class="th-sec-ret">أولاً: حصر الطلاب الباقين للإعادة (متابعة حالات التعثر وخطة الساعات)</th></tr>');
    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'الساعات المكتسبة',
      'الساعات المسجلة',
      'المعدل التراكمي (CGPA)',
      'الموقف الأكاديمي والإنذار'
    ]) {
      sb.writeln('<th style="background:#FEE2E2; color:#991B1B;">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    if (retained.isEmpty) {
      sb.writeln(
          '<tr><td colspan="8" style="padding:15px; color:#065F46; font-weight:bold; background:#ECFDF5;">لا يوجد طلاب باقين للإعادة في هذه الشعبة (جميع الطلاب مقيدون بحالة مستجد)</td></tr>');
    } else {
      for (int i = 0; i < retained.length; i++) {
        final st = retained[i];
        final gpaClass = st.previousCgpa >= 2.0 ? 'badge-safe' : 'badge-prob';
        final standingText = st.previousCgpa >= 2.0
            ? 'مقبول (دون إنذار)'
            : 'إنذار أكاديمي (CGPA < 2.0)';
        sb.writeln('<tr>');
        sb.writeln('<td>${i + 1}</td>');
        sb.writeln(
            '<td style="font-weight:bold; color:#991B1B;">${st.id}</td>');
        sb.writeln(
            '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
        sb.writeln('<td>${st.department}</td>');
        sb.writeln(
            '<td style="font-weight:bold;">${st.previousEarnedHours}</td>');
        sb.writeln('<td>${st.registeredHours}</td>');
        sb.writeln(
            '<td class="$gpaClass" style="mso-number-format:&quot;0.000&quot;; font-weight:bold;">${st.previousCgpa.toStringAsFixed(3)}</td>');
        sb.writeln('<td class="$gpaClass">$standingText</td>');
        sb.writeln('</tr>');
      }
    }
    sb.writeln('</tbody></table>');

    // Section 2: Freshmen table
    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln(
        '<tr><th colspan="8" class="th-sec-fresh">ثانياً: حصر الطلاب المستجدين</th></tr>');
    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'الساعات المكتسبة',
      'الساعات المسجلة',
      'المعدل التراكمي (CGPA)',
      'الموقف الأكاديمي'
    ]) {
      sb.writeln('<th style="background:#D1FAE5; color:#065F46;">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < freshmen.length; i++) {
      final st = freshmen[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final gpaClass = st.previousCgpa >= 2.0 ? 'badge-safe' : 'badge-prob';
      final standingText = st.previousCgpa >= 2.0 ? 'منتظم' : 'إنذار أكاديمي';
      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#065F46;">${st.id}</td>');
      sb.writeln(
          '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${st.previousEarnedHours}</td>');
      sb.writeln('<td>${st.registeredHours}</td>');
      sb.writeln(
          '<td class="$gpaClass" style="mso-number-format:&quot;0.000&quot;; font-weight:bold;">${st.previousCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td class="$gpaClass">$standingText</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">أ.م.د/ محمد أحمد شمس</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #059669; border-radius:8px; padding:10px; background:#ECFDF5; text-align:center;">'
        '<span style="font-size:9pt; color:#065F46; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#065F46;">أ.د/ أحمد سلمي أرناؤوط</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 14. توليد نموذج إكسيل فارغ لاستيراد وقيد الطلاب (Student Cohort Import Template)
  static String buildStudentsImportTemplateExcelHtml({
    required String academicYear,
    required String semesterName,
  }) {
    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>نموذج قيد الطلاب والمقررات</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 14.5pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 26px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-reg-hours { background-color: #D97706; color: #FFFFFF; font-weight: bold; font-size: 9.5pt; border: 1pt solid #78350F; }');
    sb.writeln(
        '.col-reg-hours { background-color: #FEF9C3; color: #92400E; font-weight: 900; font-size: 10.5pt; text-align: center; mso-number-format: "0"; }');
    sb.writeln(
        '.th-course-hdr { background-color: #0F766E; color: #FFFFFF; font-weight: bold; font-size: 10pt; border: 1pt solid #042F2E; }');
    sb.writeln(
        '.sub-c-name { background-color: #CCFBF1; color: #0F766E; font-weight: bold; font-size: 9pt; width: 190px; }');
    sb.writeln(
        '.sub-c-hrs { background-color: #E0F2FE; color: #0369A1; font-weight: bold; font-size: 9pt; width: 60px; }');
    sb.writeln(
        '.sub-c-type { background-color: #FEF3C7; color: #92400E; font-weight: bold; font-size: 9pt; width: 110px; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.col-cgpa { mso-number-format: "0\\.000"; font-weight: bold; color: #047857; }');
    sb.writeln(
        '.col-retained { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln(
        '.col-fresh { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    final totalCols = 8 + (8 * 3); // 8 أعمدة أساسية للطلاب + 8 مقررات × 3 خلايا = 32 عمود

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-sub">نموذج قيد وتسجيل الطلاب والمقررات الدراسية الشامل (Excel Master Import) - $semesterName ($academicYear)</th></tr>');

    // الصف الأول من العناوين: الأعمدة الأساسية ومن ضمنها إجمالي الساعات المسجلة
    sb.writeln('<tr>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:35px;">م</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:230px;">الاسم</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:110px;">حالة القيد</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:85px;">ID</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:80px;">الساعات المكتسبة</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:75px;">CGPA</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:75px;">الشعبة</th>');
    sb.writeln('<th rowspan="2" class="th-reg-hours" style="width:105px;">إجمالي الساعات المسجلة</th>');
    for (int c = 1; c <= 8; c++) {
      sb.writeln('<th colspan="3" class="th-course-hdr">المادة المسجلة ($c)</th>');
    }
    sb.writeln('</tr>');

    // الصف الثاني من العناوين: تفريغ خلايا كل مادة (اسم المادة / عدد الساعات / نوع المادة)
    sb.writeln('<tr>');
    for (int c = 1; c <= 8; c++) {
      sb.writeln('<th class="sub-c-name">اسم المادة</th>');
      sb.writeln('<th class="sub-c-hrs">عدد الساعات</th>');
      sb.writeln('<th class="sub-c-type">نوع المادة</th>');
    }
    sb.writeln('</tr>');

    // نموذج توضيحي 1: طالب مستجد (CS) - مع معادلة الجمع التلقائي لساعات المواد المسجلة
    sb.writeln('<tr>');
    sb.writeln('<td>1</td>');
    sb.writeln('<td class="col-name">أحمد محمد علي حسن</td>');
    sb.writeln('<td class="col-fresh">مستجد</td>');
    sb.writeln('<td class="col-id">3001</td>');
    sb.writeln('<td>76</td>');
    sb.writeln('<td class="col-cgpa">3.450</td>');
    sb.writeln('<td>CS</td>');
    sb.writeln('<td class="col-reg-hours">=SUM(J5,M5,P5,S5,V5,Y5,AB5,AE5)</td>');
    sb.writeln('<td style="text-align:right;">Computer Architecture and Organization</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Software Engineering</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Artificial Intelligence</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Operating Systems</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Computer Networks</td><td>3</td><td>مقرر اختياري</td>');
    sb.writeln('<td style="text-align:right;">Technical Report Writing</td><td>2</td><td>متطلب عام</td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('</tr>');

    // نموذج توضيحي 2: طالب باقي للإعادة مسجل مواد من أكثر من شعبة
    sb.writeln('<tr style="background:#F8FAFC;">');
    sb.writeln('<td>2</td>');
    sb.writeln('<td class="col-name">يوسف إبراهيم خليل السيد</td>');
    sb.writeln('<td class="col-retained">باقي للاعادة</td>');
    sb.writeln('<td class="col-id">3002</td>');
    sb.writeln('<td>62</td>');
    sb.writeln('<td class="col-cgpa" style="color:#B91C1C;">1.850</td>');
    sb.writeln('<td>IT</td>');
    sb.writeln('<td class="col-reg-hours">=SUM(J6,M6,P6,S6,V6,Y6,AB6,AE6)</td>');
    sb.writeln('<td style="text-align:right;">Wireless and Mobile Networks</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Computer Architecture and Organization</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Advanced Databases</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Web Development Technologies</td><td>3</td><td>مقرر اختياري</td>');
    sb.writeln('<td style="text-align:right;">Human Computer Interaction</td><td>2</td><td>متطلب عام</td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('</tr>');

    // نموذج توضيحي 3: طالبة مستجدة (IS)
    sb.writeln('<tr>');
    sb.writeln('<td>3</td>');
    sb.writeln('<td class="col-name">سارة إبراهيم حسن خليل</td>');
    sb.writeln('<td class="col-fresh">مستجد</td>');
    sb.writeln('<td class="col-id">3003</td>');
    sb.writeln('<td>76</td>');
    sb.writeln('<td class="col-cgpa">3.820</td>');
    sb.writeln('<td>IS</td>');
    sb.writeln('<td class="col-reg-hours">=SUM(J7,M7,P7,S7,V7,Y7,AB7,AE7)</td>');
    sb.writeln('<td style="text-align:right;">Enterprise Resource Planning (ERP)</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Information Systems Analysis and Design</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Data Mining and Business Intelligence</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln('<td style="text-align:right;">Electronic Commerce Systems</td><td>3</td><td>مقرر اختياري</td>');
    sb.writeln('<td style="text-align:right;">Professional Ethics in Computing</td><td>2</td><td>متطلب عام</td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('</tr>');

    sb.writeln('</table>');
    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 15. محرك تحليل واستيراد بيانات الطلاب الشامل والذكي
  /// يدعم كافة صيغ الإكسيل: HTML Tables, SpreadsheetML XML, TSV (Clipboard), و CSV
  static List<StudentRecord> parseStudentsFromText({
    required String rawText,
    required List<CourseMetadata> allCourses,
  }) {
    final List<StudentRecord> students = [];
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return students;

    final lower = trimmed.toLowerCase();

    // 1. فحص إذا كان الملف جدول HTML خاص بالإكسيل (سواء بحروف كبيرة أو صغيرة)
    if (lower.contains('<tr') || lower.contains('<table')) {
      final rowRegex = RegExp(r'<tr[^>]*>(.*?)<\/tr>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<t[dh][^>]*>(.*?)<\/t[dh]>', dotAll: true, caseSensitive: false);
      final tagStrip = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(trimmed)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex.allMatches(rowContent).map((m) {
          return _cleanCellText((m.group(1) ?? '').replaceAll(tagStrip, ''));
        }).toList();

        if (cells.length < 3) continue;

        // تجاهل صفوف العناوين المجمعة أو الترويسة الرئيسية
        if (cells.any((c) => c.contains('جامعة') || c.contains('الفرقة') || c.contains('كنترول'))) {
          continue;
        }

        _parseSingleStudentRow(cells, students, allCourses);
      }

      if (students.isNotEmpty) return students;
    }

    // 2. فحص إذا كان الملف مصنف XML من الإكسيل (SpreadsheetML)
    if (lower.contains('<workbook') && lower.contains('<row')) {
      final rowRegex = RegExp(r'<row[^>]*>(.*?)<\/row>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<cell[^>]*>.*?<data[^>]*>(.*?)<\/data>.*?<\/cell>', dotAll: true, caseSensitive: false);
      final tagStrip = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(trimmed)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex.allMatches(rowContent).map((m) {
          return _cleanCellText((m.group(1) ?? '').replaceAll(tagStrip, ''));
        }).toList();

        if (cells.length < 3) continue;
        _parseSingleStudentRow(cells, students, allCourses);
      }

      if (students.isNotEmpty) return students;
    }

    // 3. تحليل النص السطري (نسخ ولصق مباشر من Excel عبر الحافظة أو ملف CSV / TSV)
    final lines = trimmed.split('\n');
    String sep = '\t';
    if (!lines.first.contains('\t')) {
      if (lines.first.contains(';')) {
        sep = ';';
      } else {
        sep = ',';
      }
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.contains('الجلوس') && line.contains('الاسم') ||
          line.contains('جامعة العريش') ||
          line.contains('Excel Workbook Frameset')) {
        continue;
      }

      final parts = line.split(sep).map((p) => _cleanCellText(p.replaceAll('"', ''))).toList();
      if (parts.length < 2) continue;

      _parseSingleStudentRow(parts, students, allCourses);
    }

    return students;
  }

  /// تنظيف نصوص الخلايا من المسافات المخفية ورموز HTML وتحويل الأرقام العربية
  static String _cleanCellText(String raw) {
    var text = raw
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#160;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('\u00A0', ' ')
        .trim();

    // تحويل الأرقام المكتوبة بالرسم المشرقي (١٢٣) إلى أرقام قياسية (123)
    const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    for (int i = 0; i < 10; i++) {
      text = text.replaceAll(arabicDigits[i], '$i');
    }
    return text;
  }

  /// استخراج رقم صحيح من نص الخلية حتى لو احتوت على فواصل عشرية أو مسافات
  static int? _extractInt(String? raw) {
    if (raw == null) return null;
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digitsOnly);
  }

  /// دالة مساعدة ذكية لاستخراج الطالب والمقررات الثلاثية سواء كان النموذج الجديد أو القديم
  static void _parseSingleStudentRow(
    List<String> cells,
    List<StudentRecord> students,
    List<CourseMetadata> allCourses,
  ) {
    int? sid;
    String name = '';
    String statusRaw = 'مستجد';
    int prevHours = 76;
    double prevCgpa = 2.0;
    String deptRaw = 'CS';
    int courseStartIndex = 7;

    // استخراج رقم الجلوس بمرونة (سواء في العمود الرابع أو الثاني أو الأول)
    final idAt3 = cells.length > 3 ? _extractInt(cells[3]) : null;
    final idAt1 = cells.length > 1 ? _extractInt(cells[1]) : null;
    final idAt0 = cells.isNotEmpty ? _extractInt(cells[0]) : null;

    if (idAt3 != null && idAt3 >= 100) {
      // الهيكل الرسمي المعتمد: [0: م] [1: الاسم] [2: حالة القيد] [3: ID] [4: الساعات] [5: CGPA] [6: الشعبة]
      sid = idAt3;
      name = cells[1];
      statusRaw = cells[2];
      if (cells.length > 4) prevHours = _extractInt(cells[4]) ?? 76;
      if (cells.length > 5) prevCgpa = double.tryParse(cells[5].replaceAll(',', '.')) ?? 2.0;
      if (cells.length > 6) deptRaw = cells[6];

      // فحص هل العمود رقم 7 هو "إجمالي الساعات المسجلة" أم أول مادة مسجلة
      if (cells.length > 7) {
        final token7 = cells[7].trim();
        final isNumOrFormula = _extractInt(token7) != null || token7.startsWith('=') || token7.isEmpty;
        if (isNumOrFormula && cells.length > 8 && _extractInt(cells[8].trim()) == null && cells[8].trim().isNotEmpty) {
          courseStartIndex = 8;
        } else {
          courseStartIndex = 7;
        }
      } else {
        courseStartIndex = 7;
      }
    } else if (idAt1 != null && idAt1 >= 100) {
      // الهيكل البديل: [0: م] [1: ID] [2: الاسم] ...
      sid = idAt1;
      name = cells.length > 2 ? cells[2] : 'طالب $sid';
      if (cells.length > 3) deptRaw = cells[3];
      if (cells.length > 4) statusRaw = cells[4];
      if (cells.length > 5) prevHours = _extractInt(cells[5]) ?? 76;
      if (cells.length > 6) prevCgpa = double.tryParse(cells[6].replaceAll(',', '.')) ?? 2.0;
      courseStartIndex = 7;
    } else if (idAt0 != null && idAt0 >= 100) {
      // بدون عمود تسلسل: [0: ID] [1: الاسم] ...
      sid = idAt0;
      name = cells.length > 1 ? cells[1] : 'طالب $sid';
      if (cells.length > 2) statusRaw = cells[2];
      if (cells.length > 3) deptRaw = cells[3];
      if (cells.length > 4) prevHours = _extractInt(cells[4]) ?? 76;
      if (cells.length > 5) prevCgpa = double.tryParse(cells[5].replaceAll(',', '.')) ?? 2.0;
      courseStartIndex = 6;
    }

    // إذا لم نجد رقم جلوس صالح، نتخطى هذا الصف (مثل صفوف العناوين)
    if (sid == null) return;

    final dept = _cleanDepartment(deptRaw);
    final status = _cleanStatus(statusRaw);

    // استخراج المواد المسجلة وقراءة الخلايا الثلاث لكل مقرر (اسم المادة | عدد الساعات | نوع المادة)
    final List<String> enrolled = [];
    int regHours = 0;

    for (int cIdx = courseStartIndex; cIdx < cells.length; cIdx += 3) {
      final cName = cells[cIdx].trim();
      if (cName.isEmpty || cName == '-' || cName == '—' || cName == 'null') continue;

      int hours = 3;
      if (cIdx + 1 < cells.length) {
        hours = _extractInt(cells[cIdx + 1].trim()) ?? 3;
      }

      String cType = 'CORE';
      bool isGen = false;
      if (cIdx + 2 < cells.length) {
        final typeStr = cells[cIdx + 2].trim();
        if (typeStr.contains('اختياري') || typeStr.toLowerCase().contains('elec')) {
          cType = 'ELECTIVE';
        } else if (typeStr.contains('متطلب') || typeStr.contains('عام') || typeStr.toLowerCase().contains('gen')) {
          cType = 'GENERAL';
          isGen = true;
        }
      }

      enrolled.add(cName);
      regHours += hours;

      // فحص هل المقرر موجود مسبقاً بالنظام، وإذا لم يكن موجوداً يتم إنشاؤه آلياً وإضافته للكنترول
      final existingIndex = allCourses.indexWhere(
        (c) => c.name.trim().toLowerCase() == cName.toLowerCase(),
      );

      if (existingIndex == -1) {
        final codePrefix = isGen ? 'GEN' : dept;
        final newCourse = CourseMetadata(
          id: cName.toLowerCase().replaceAll(' ', '_'),
          name: cName,
          code: '$codePrefix ${300 + allCourses.length + 1}',
          creditHours: hours,
          instructor: 'هيئة التدريس',
          examDate: '2026 / 01 / 15',
          courseType: cType,
          isGeneralRequirement: isGen,
          departments: [dept],
        );
        allCourses.add(newCourse);
        DatabaseService.addCourse(newCourse);
      } else {
        final existing = allCourses[existingIndex];
        if (!existing.departments.contains(dept)) {
          final updatedDepts = List<String>.from(existing.departments)..add(dept);
          final updatedCourse = CourseMetadata(
            id: existing.id,
            name: existing.name,
            code: existing.code,
            creditHours: existing.creditHours,
            instructor: existing.instructor,
            examDate: existing.examDate,
            courseType: existing.courseType,
            isGeneralRequirement: existing.isGeneralRequirement,
            departments: updatedDepts,
          );
          allCourses[existingIndex] = updatedCourse;
          DatabaseService.updateCourse(updatedCourse);
        }
      }
    }

    // إذا لم يحدد الشيت مواد مخصصة للطالب يتم تسكينه تلقائياً على مواد شعبته
    if (enrolled.isEmpty) {
      final deptCourses = allCourses.where((c) => c.departments.contains(dept)).toList();
      enrolled.addAll(deptCourses.map((c) => c.name));
      regHours = deptCourses.fold<int>(0, (sum, c) => sum + c.creditHours);
    }

    final existingStudentIdx = students.indexWhere((s) => s.id == sid);
    if (existingStudentIdx != -1) {
      final existingSt = students[existingStudentIdx];
      final mergedCourses = List<String>.from(existingSt.enrolledCourses);
      int mergedHours = existingSt.registeredHours;

      for (final c in enrolled) {
        if (!mergedCourses.contains(c)) {
          mergedCourses.add(c);
          final courseObj = allCourses.firstWhere(
            (x) => x.name == c,
            orElse: () => allCourses.first,
          );
          mergedHours += courseObj.creditHours;
        }
      }

      students[existingStudentIdx] = StudentRecord(
        id: existingSt.id,
        name: existingSt.name,
        department: existingSt.department,
        status: existingSt.status,
        levelLabel: existingSt.levelLabel,
        previousEarnedHours: existingSt.previousEarnedHours,
        previousCgpa: existingSt.previousCgpa,
        registeredHours: mergedHours,
        enrolledCourses: mergedCourses,
      );
    } else {
      students.add(StudentRecord(
        id: sid,
        name: name.isNotEmpty ? name : 'طالب $sid',
        department: dept,
        status: status,
        levelLabel: status == 'مستجد' ? 'الثالثة $dept' : 'الثالثة باقي $dept',
        previousEarnedHours: prevHours,
        previousCgpa: prevCgpa,
        registeredHours: regHours,
        enrolledCourses: enrolled,
      ));
    }
  }

  static String _cleanDepartment(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('it') ||
        raw.contains('تكنولوجيا') ||
        raw.contains('معلومات')) {
      return 'IT';
    } else if (lower.contains('is') || raw.contains('نظم')) {
      return 'IS';
    }
    return 'CS';
  }

  static String _cleanStatus(String raw) {
    if (raw.contains('باقي') ||
        raw.contains('إعادة') ||
        raw.contains('اعادة') ||
        raw.toLowerCase().contains('ret')) {
      return 'باقي للاعادة';
    }
    return 'مستجد';
  }

  /// توليد شيت رصد مادة مخصص لدكتور المقرر (Excel Premium .xls) مدعوم بمعادلات الجمع التلقائي
  static String buildCourseGradingTemplateExcelHtml({
    required CourseMetadata course,
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
  }) {
    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف درجات المقرر</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 3px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-main { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-cw { background-color: #0F766E; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-wr { background-color: #B45309; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.sub-cw { background-color: #CCFBF1; color: #0F766E; font-weight: bold; }');
    sb.writeln(
        '.sub-wr { background-color: #FEF3C7; color: #92400E; font-weight: bold; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; font-size: 10.5pt; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.col-cw-tot { background-color: #F0FDFA; color: #0F766E; font-weight: bold; }');
    sb.writeln(
        '.col-tot { background-color: #FEF9C3; color: #854D0E; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table><thead>');
    sb.writeln(
        '<tr><th colspan="11" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="11" class="hdr-sub">كشف رصد درجات أعمال السنة والامتحان التحريري لمقرر: ${course.name} (${course.code})</th></tr>');

    sb.writeln('<tr>');
    sb.writeln('<th colspan="4" class="th-main">بيانات الطالب الأكاديمية</th>');
    sb.writeln(
        '<th colspan="5" class="th-cw">أعمال السنة والتقييم المستمر (40 درجة)</th>');
    sb.writeln('<th class="th-wr">التحريري</th>');
    sb.writeln('<th class="th-main">المجموع</th>');
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    sb.writeln('<th class="th-main" style="width:4%;">م</th>');
    sb.writeln('<th class="th-main" style="width:11%;">رقم الجلوس</th>');
    sb.writeln('<th class="th-main" style="width:27%;">اسم الطالب</th>');
    sb.writeln('<th class="th-main" style="width:8%;">الشعبة</th>');
    sb.writeln('<th class="sub-cw" style="width:7%;">حضور (5)</th>');
    sb.writeln('<th class="sub-cw" style="width:8%;">عملي (10)</th>');
    sb.writeln('<th class="sub-cw" style="width:8%;">ميدترم (15)</th>');
    sb.writeln('<th class="sub-cw" style="width:8%;">شفهي (10)</th>');
    sb.writeln('<th class="th-cw" style="width:10%;">أعمال السنة (40)</th>');
    sb.writeln('<th class="sub-wr" style="width:9%;">تحريري (60)</th>');
    sb.writeln('<th class="col-tot" style="width:8%;">المجموع (100)</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < students.length; i++) {
      final st = students[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final excelRow = i + 5;

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln('<td class="col-cw-tot">=SUM(E$excelRow:H$excelRow)</td>');
      sb.writeln('<td></td>');
      sb.writeln('<td class="col-tot">=SUM(I$excelRow,J$excelRow)</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #0D9488; border-radius:8px; padding:10px; background:#F0FDFA; text-align:center;">'
        '<span style="font-size:9pt; color:#0F766E; font-weight:bold;">القائم بالتدريس / أستاذ المقرر</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F766E;">${course.instructor}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 16. كشف أوائل الدفعة والشعب الأكاديمية (Top Students & Honors List - Excel .xls)
  // =========================================================================
  static String buildTopStudentsExcelHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
    int topCount = 10,
  }) {
    final List<Map<String, dynamic>> rankedList = [];

    final targetStudents = department == 'ALL'
        ? students
        : students.where((s) => s.department == department).toList();

    for (final st in targetStudents) {
      double semWeights = 0.0;
      int semRegHoursGpa = 0;
      int semEarnedHours = 0;
      bool hasFailedCourse = false;

      for (final cName in st.enrolledCourses) {
        final course = courses.firstWhere(
          (c) => c.name == cName,
          orElse: () => courses.first,
        );
        final g = gradesMap[cName]?[st.id] ?? GradeEntry();

        if (g.isAbsent || g.gradePoints == 0) {
          hasFailedCourse = true;
        }

        final eHrs = g.earnedHours(course.creditHours);
        final wgt = g.courseWeight(course.creditHours);

        if (!course.isGeneralRequirement) {
          semWeights += wgt;
          semRegHoursGpa += course.creditHours;
        }
        semEarnedHours += eHrs;
      }

      final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
      final totalCumPoints = st.estimatedPreviousPoints + semWeights;
      final totalCumHoursGpa = st.previousEarnedHours + semRegHoursGpa;
      final totalCumEarned = st.previousEarnedHours + semEarnedHours;
      final newCgpa = totalCumHoursGpa > 0
          ? (totalCumPoints / totalCumHoursGpa)
          : st.previousCgpa;

      final isHonor =
          newCgpa >= 3.0 && !hasFailedCourse && st.status == 'مستجد';

      rankedList.add({
        'student': st,
        'semGpa': semGpa,
        'newCgpa': newCgpa,
        'semEarned': semEarnedHours,
        'totalEarned': totalCumEarned,
        'isHonor': isHonor,
      });
    }

    rankedList.sort((a, b) {
      final cmp = (b['newCgpa'] as double).compareTo(a['newCgpa'] as double);
      if (cmp != 0) return cmp;
      return (b['semGpa'] as double).compareTo(a['semGpa'] as double);
    });

    final finalList = rankedList.take(topCount).toList();

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف أوائل الطلاب</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.rank-1 { background-color: #FEF9C3; font-weight: 900; color: #854D0E; font-size: 12pt; }');
    sb.writeln(
        '.rank-2 { background-color: #F1F5F9; font-weight: 900; color: #334155; font-size: 11pt; }');
    sb.writeln(
        '.rank-3 { background-color: #FFEDD5; font-weight: 900; color: #9A3412; font-size: 11pt; }');
    sb.writeln(
        '.honor-badge { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.col-cgpa { background-color: #FEF3C7; font-weight: 900; color: #92400E; mso-number-format: "0\\.000"; font-size: 11pt; }');
    sb.writeln(
        '.col-gpa { mso-number-format: "0\\.000"; font-weight: bold; color: #1E3A8A; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-sub">لوحة شرف أوائل طلاب الفرقة الثالثة (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead><tr>');
    for (final h in [
      'الترتيب',
      'رقم الجلوس',
      'اسم الطالب رباعي',
      'الشعبة',
      'حالة القيد',
      'مكتسب الفصل',
      'معدل الفصل (GPA)',
      'إجمالي الساعات',
      'المعدل التراكمي (CGPA)',
      'مرتبة الشرف'
    ]) {
      sb.writeln('<th class="th-sec">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < finalList.length; i++) {
      final item = finalList[i];
      final StudentRecord st = item['student'];
      final double semGpa = item['semGpa'];
      final double newCgpa = item['newCgpa'];
      final int semEarned = item['semEarned'];
      final int totalEarned = item['totalEarned'];
      final bool isHonor = item['isHonor'];

      String rankClass = '';
      String medalIcon = '';
      if (i == 0) {
        rankClass = 'rank-1';
        medalIcon = '🥇 الأول';
      } else if (i == 1) {
        rankClass = 'rank-2';
        medalIcon = '🥈 الثاني';
      } else if (i == 2) {
        rankClass = 'rank-3';
        medalIcon = '🥉 الثالث';
      } else {
        medalIcon = 'المركز ${i + 1}';
      }

      final rowBg =
          (i % 2 == 1 && i > 2) ? 'style="background-color: #F8FAFC;"' : '';

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td class="$rankClass">$medalIcon</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td><b>${st.department}</b></td>');
      sb.writeln('<td>${st.status}</td>');
      sb.writeln('<td>$semEarned س</td>');
      sb.writeln('<td class="col-gpa">${semGpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td><b>$totalEarned س</b></td>');
      sb.writeln('<td class="col-cgpa">${newCgpa.toStringAsFixed(3)}</td>');
      sb.writeln(
          '<td class="${isHonor ? "honor-badge" : ""}"><b>${isHonor ? "مرشح لمرتبة الشرف" : "-"}</b></td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">أ.م.د/ محمد أحمد شمس</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">أ.د/ أحمد سلمي أرناؤوط</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 17. تقرير الجودة والاعتماد للمقررات الدراسية (Course Quality Audit Report - Excel .xls)
  // =========================================================================
  static String buildCourseQualityAuditExcelHtml({
    required List<CourseMetadata> courses,
    required List<StudentRecord> students,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filteredCourses = department == 'ALL'
        ? courses
        : courses.where((c) => c.departments.contains(department)).toList();

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>تقرير جودة المقررات والامتحانات</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 9.5pt; padding: 5px 3px; }');
    sb.writeln(
        '.hdr-title { background-color: #0F766E; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #0F766E; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-stat { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 6px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.rate-excel { background-color: #D1FAE5; color: #065F46; font-weight: 900; }');
    sb.writeln(
        '.rate-good { background-color: #ECFDF5; color: #047857; font-weight: bold; }');
    sb.writeln(
        '.rate-warn { background-color: #FEF3C7; color: #92400E; font-weight: bold; }');
    sb.writeln(
        '.rate-danger { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="13" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="13" class="hdr-sub">تقرير التحليل الإحصائي وقياس جودة المقررات والامتحانات (شعبة $department) - $semesterName ($academicYear)</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead><tr>');
    sb.writeln('<th class="th-sec" style="width:3%;">م</th>');
    sb.writeln('<th class="th-sec" style="width:7%;">الكود</th>');
    sb.writeln('<th class="th-sec" style="width:20%;">اسم المقرر الدراسي</th>');
    sb.writeln('<th class="th-sec" style="width:14%;">أستاذ المقرر</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">المسجلين</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">الحضور</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">الغياب</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">الناجحين</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">الراسبين</th>');
    sb.writeln('<th class="th-stat" style="width:7%;">نسبة النجاح</th>');
    sb.writeln('<th class="th-sec" style="width:7%;">متوسط أعمال (40)</th>');
    sb.writeln('<th class="th-sec" style="width:7%;">متوسط تحريري (60)</th>');
    sb.writeln('<th class="th-sec" style="width:10%;">مؤشر جودة الامتحان</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filteredCourses.length; i++) {
      final c = filteredCourses[i];
      final enrolledSt =
          students.where((s) => s.enrolledCourses.contains(c.name)).toList();
      final courseGrades = gradesMap[c.name] ?? {};

      int attended = 0;
      int absent = 0;
      int passed = 0;
      int failed = 0;
      double totalCw = 0.0;
      double totalWr = 0.0;

      for (final st in enrolledSt) {
        final g = courseGrades[st.id];
        if (g == null) continue;

        if (g.isAbsent) {
          absent++;
        } else {
          attended++;
          totalCw += g.courseworkTotal40;
          if (g.written60 != null) totalWr += g.written60!;

          if (g.gradePoints > 0) {
            passed++;
          } else {
            failed++;
          }
        }
      }

      final double passRate = attended > 0 ? (passed / attended) * 100 : 0.0;
      final double avgCw = attended > 0 ? (totalCw / attended) : 0.0;
      final double avgWr = attended > 0 ? (totalWr / attended) : 0.0;

      String qualityIndex = 'متوازن (مطابق للجودة)';
      String rateClass = 'rate-good';
      if (passRate >= 95) {
        qualityIndex = 'امتحان ميسر جداً';
        rateClass = 'rate-excel';
      } else if (passRate >= 80) {
        qualityIndex = 'قياسي / متوازن';
        rateClass = 'rate-good';
      } else if (passRate >= 60) {
        qualityIndex = 'متوسط الصعوبة';
        rateClass = 'rate-warn';
      } else if (attended > 0) {
        qualityIndex = 'صعوبة مرتفعة (يتطلب مراجعة)';
        rateClass = 'rate-danger';
      } else {
        qualityIndex = 'لم تُرصد الدرجات';
        rateClass = '';
      }

      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td><b>${c.code}</b></td>');
      sb.writeln('<td class="col-name">${c.name}</td>');
      sb.writeln('<td>${c.instructor}</td>');
      sb.writeln('<td>${enrolledSt.length}</td>');
      sb.writeln('<td>$attended</td>');
      sb.writeln('<td style="color:#64748B;">$absent</td>');
      sb.writeln('<td style="color:#059669; font-weight:bold;">$passed</td>');
      sb.writeln('<td style="color:#DC2626; font-weight:bold;">$failed</td>');
      sb.writeln('<td class="$rateClass">${passRate.toStringAsFixed(1)}%</td>');
      sb.writeln('<td>${avgCw.toStringAsFixed(1)}</td>');
      sb.writeln('<td>${avgWr.toStringAsFixed(1)}</td>');
      sb.writeln('<td class="$rateClass">$qualityIndex</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">مدير وحدة ضمان الجودة بالكلية</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:2pt solid #0F766E; border-radius:8px; padding:10px; background:#F0FDFA; text-align:center;">'
        '<span style="font-size:9pt; color:#0F766E; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F766E;">أ.د/ أحمد سلمي أرناؤوط</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 18. كشف رصد درجات التحريري السري للدكتور (Blind Grading Sheet - Excel)
  // =========================================================================
  static String buildSecretGradingSheetExcelHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final List<Map<String, dynamic>> secretEntries = [];
    for (final st in enrolledStudents) {
      final g = gradesMap[st.id];
      if (g != null && g.secretNumber != null) {
        secretEntries.add({
          'secret': g.secretNumber!,
          'written': g.written60,
          'isAbsent': g.isAbsent,
        });
      }
    }

    secretEntries
        .sort((a, b) => (a['secret'] as int).compareTo(b['secret'] as int));

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف الرصد السري</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10.5pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #B45309; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #B45309; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.col-secret { font-weight: 900; color: #B45309; font-size: 12pt; background-color: #FEF3C7; mso-number-format: "0"; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-sub">كشف رصد أوراق الإجابة التحريرية (أرقام سرية) لمقرر: ${course.name} (${course.code})</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" style="background:#F8FAFC; color:#334155;">القائم بالتصحيح: <b>${course.instructor}</b> | النهاية العظمى: <b>(60 درجة)</b> | تاريخ الامتحان: <b>${course.examDate}</b></th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><thead><tr>');
    sb.writeln('<th class="th-sec" style="width:8%;">م</th>');
    sb.writeln(
        '<th class="th-sec" style="width:22%;">الرقم السري لكراسة الإجابة</th>');
    sb.writeln(
        '<th class="th-sec" style="width:20%;">الدرجة بالأرقام (60)</th>');
    sb.writeln(
        '<th class="th-sec" style="width:30%;">الدرجة بالحروف (فقط وقدره)</th>');
    sb.writeln('<th class="th-sec" style="width:20%;">ملاحظات المصحح</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < secretEntries.length; i++) {
      final entry = secretEntries[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final writtenVal = entry['isAbsent'] == true
          ? 'غ'
          : (entry['written'] != null
              ? (entry['written'] as double).toStringAsFixed(0)
              : '');

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-secret">${entry['secret']}</td>');
      sb.writeln(
          '<td style="font-weight:bold; font-size:11pt;">$writtenVal</td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">المصحح / أستاذ المادة</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${course.instructor}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">المراجع</span><br><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 19. كشف فك الشفرة والمطابقة السري الخاص بالكنترول (Secret Decryption Key)
  // =========================================================================
  static String buildSecretDecryptionKeyExcelHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final sortedStudents = List<StudentRecord>.from(enrolledStudents)
      ..sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف فك الشفرة</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #991B1B; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #991B1B; color: #FFFFFF; font-weight: bold; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.col-secret { font-weight: 900; color: #991B1B; font-size: 11.5pt; background-color: #FEE2E2; mso-number-format: "0"; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-title">سري جداً ومغلق - كشف فك شفرة الأرقام السرية</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-sub">كنترول الفرقة الثالثة - مقرر: ${course.name} (${course.code}) - $semesterName ($academicYear)</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><thead><tr>');
    sb.writeln('<th class="th-sec" style="width:8%;">م</th>');
    sb.writeln('<th class="th-sec" style="width:20%;">رقم الجلوس</th>');
    sb.writeln('<th class="th-sec" style="width:40%;">اسم الطالب</th>');
    sb.writeln('<th class="th-sec" style="width:12%;">الشعبة</th>');
    sb.writeln(
        '<th class="th-sec" style="width:20%;">الرقم السري المقابل</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < sortedStudents.length; i++) {
      final st = sortedStudents[i];
      final secret = gradesMap[st.id]?.secretNumber ?? 'غير محدد';
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln('<td class="col-secret">$secret</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #991B1B; border-radius:8px; padding:10px; background:#FEF2F2; text-align:center;">'
        '<span style="font-size:9pt; color:#991B1B; font-weight:bold;">رئيس لجنة الكنترول (حامل الختم السري)</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 20. تحليل درجات الأرقام السرية المستوردة (الرقم السري والدرجة التحريرية)
  static Map<int, double> parseSecretGradesText(String rawText) {
    final Map<int, double> results = {};
    final lines = rawText.trim().split('\n');
    if (lines.isEmpty) return results;

    String sep = ',';
    if (lines.first.contains('\t')) {
      sep = '\t';
    } else if (lines.first.contains(';')) {
      sep = ';';
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.contains('سري') || line.contains('ملاحظات'))
        continue;

      final parts =
          line.split(sep).map((p) => p.trim().replaceAll('"', '')).toList();
      if (parts.length < 2) continue;

      int? secret;
      double? score;

      final p0 = int.tryParse(parts[0]);
      if (p0 != null && p0 >= 100) {
        secret = p0;
        score = double.tryParse(parts[1]);
      } else if (parts.length > 2) {
        final p1 = int.tryParse(parts[1]);
        if (p1 != null && p1 >= 100) {
          secret = p1;
          score = double.tryParse(parts[2]);
        }
      }

      if (secret != null && score != null && score >= 0 && score <= 60) {
        results[secret] = score;
      }
    }
    return results;
  }

  // =========================================================================
  // 21. تقرير سجل التدقيق والرقابة الأمني (Official Audit Trail Report - Excel)
  // =========================================================================
  static String buildAuditTrailExcelHtml({
    required List<AuditLogEntry> logs,
    required String academicYear,
    required String semesterName,
    required bool isLocked,
    String? lockedAt,
    String? lockedBy,
  }) {
    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln('<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln('<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>سجل التدقيق والرقابة</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln('body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln('table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln('th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln('.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln('.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln('.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }');
    sb.writeln('.col-time { background-color: #F8FAFC; color: #475569; font-size: 9.5pt; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln('.col-action { font-weight: 900; color: #1E3A8A; }');
    sb.writeln('.col-details { text-align: right; padding-right: 8px; font-weight: 500; font-size: 9.5pt; }');
    sb.writeln('.col-actor { font-weight: bold; color: #0F766E; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln('<tr><th colspan="5" class="hdr-title">جــامــعــة الــعــريــش - كــلــيــة الــحــاســبــات والــمــعــلــومــات</th></tr>');
    sb.writeln('<tr><th colspan="5" class="hdr-sub">سجل التدقيق والرقابة الأمني للكنترول (Audit Trail) - $semesterName ($academicYear)</th></tr>');
    sb.writeln('<tr><th colspan="5" style="background:#F1F5F9; color:#0F172A; font-weight:bold;">حالة التشميع الحالية: ${isLocked ? "🔒 مشمع ومعتمد رسمياً بواسطة ($lockedBy) بتاريخ ($lockedAt)" : "🔓 الرصد مفتوح للتعديل"} | إجمالي العمليات المسجلة: ${logs.length} عملية</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><thead><tr>');
    sb.writeln('<th class="th-sec" style="width:6%;">م</th>');
    sb.writeln('<th class="th-sec" style="width:18%;">التاريخ والوقت</th>');
    sb.writeln('<th class="th-sec" style="width:18%;">نوع الإجراء</th>');
    sb.writeln('<th class="th-sec" style="width:43%;">تفاصيل التعديل / الرصد</th>');
    sb.writeln('<th class="th-sec" style="width:15%;">القائم بالإجراء</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < logs.length; i++) {
      final log = logs[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-time">${log.timestamp}</td>');
      sb.writeln('<td class="col-action">${log.action}</td>');
      sb.writeln('<td class="col-details">${log.details}</td>');
      sb.writeln('<td class="col-actor">${log.actor}</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln('<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln('<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">مسؤول الأمن السيبراني ونظم المعلومات</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">د/ جابر حسن السيد</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">أ.د/ أحمد سلمي أرناؤوط</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }
}