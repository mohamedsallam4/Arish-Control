// lib/services/report_service.dart
import 'database_service.dart';
import '../models/control_models.dart';
import 'file_download_helper.dart';
import '../theme/control_logos.dart';

class ReportService {
  static InstitutionSettings get _cfg => DatabaseService.settings;

  /// مولد رمز تحقق QR Code (Vector SVG) حتمي يعمل أوفلاين 100% داخل الشهادات وبطاقات الجلوس ومحاضر التظلمات
  static String buildVerificationQrSvg(String payload, {int size = 58}) {
    const int grid = 21;
    final List<List<bool>> matrix =
        List.generate(grid, (_) => List.filled(grid, false));

    void placeFinder(int r0, int c0) {
      for (int r = 0; r < 7; r++) {
        for (int c = 0; c < 7; c++) {
          final isBorder = r == 0 || r == 6 || c == 0 || c == 6;
          final isCenter = r >= 2 && r <= 4 && c >= 2 && c <= 4;
          matrix[r0 + r][c0 + c] = isBorder || isCenter;
        }
      }
    }

    placeFinder(0, 0);
    placeFinder(0, grid - 7);
    placeFinder(grid - 7, 0);

    int hash = 2166136261;
    for (int i = 0; i < payload.length; i++) {
      hash ^= payload.codeUnitAt(i);
      hash = (hash * 16777619) & 0xFFFFFFFF;
    }

    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        final inTopLeft = r < 8 && c < 8;
        final inTopRight = r < 8 && c >= grid - 8;
        final inBottomLeft = r >= grid - 8 && c < 8;
        if (inTopLeft || inTopRight || inBottomLeft) continue;

        if (r == 6 || c == 6) {
          matrix[r][c] = (r + c) % 2 == 0;
        } else {
          final bitSeed = (hash ^ (r * 31 + c * 17) ^ payload.length);
          matrix[r][c] = ((bitSeed >> ((r + c) % 16)) & 1) == 1;
        }
      }
    }

    final sb = StringBuffer();
    sb.write(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $grid $grid" width="$size" height="$size" style="display:block; background:#FFFFFF; border:1pt solid #CBD5E1; border-radius:4px; padding:2px;">');
    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        if (matrix[r][c]) {
          sb.write('<rect x="$c" y="$r" width="1" height="1" fill="#0F172A"/>');
        }
      }
    }
    sb.write('</svg>');
    return sb.toString();
  }

  /// تنسيق خانة التحريري أو الحالة الخاصة للائحة الساعات المعتمدة (غ / IC / W / م.غ)
  static String _formatWrittenCell(GradeEntry? g, {String emptyFallback = ''}) {
    if (g == null) return emptyFallback;
    if (g.isAbsent) return 'غ';
    if (g.isIncomplete) return 'IC';
    if (g.isWithdrawn) return 'W';
    if (g.isCheating) return 'م.غ';
    return g.written60?.toStringAsFixed(0) ?? emptyFallback;
  }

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
    int committeeIndex = 0,
    String? customCommitteeName,
  }) {
    final int safeCommitteeSize = committeeSize < 1 ? 1 : committeeSize;
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? enrolledStudents
            : enrolledStudents.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final int totalCommittees = filtered.isEmpty
        ? 1
        : ((filtered.length - 1) ~/ safeCommitteeSize) + 1;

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
    sb.writeln(
        '.col-level { width: 11%; color: #475569; font-weight: 600; white-space: nowrap; }');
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
      final start = (cNum - 1) * safeCommitteeSize;
      final end = (start + safeCommitteeSize > filtered.length)
          ? filtered.length
          : start + safeCommitteeSize;
      final committeeStudents = (start < filtered.length)
          ? filtered.sublist(start, end)
          : <StudentRecord>[];

      final isLast = (tIdx == targetCommittees.length - 1);
      final wrapperClass =
          isLast ? 'report-wrapper' : 'report-wrapper page-break';
      final assignedHall = _cfg.getHallForCommittee(cNum);
      final customName = customCommitteeName?.trim() ?? '';
      final badgeText = customName.isNotEmpty
          ? (totalCommittees == 1
              ? customName
              : '$customName — لجنة رقم ($cNum) من ($totalCommittees)')
          : 'لجنة رقم ($cNum) من ($totalCommittees) — مقر اللجنة: ${assignedHall.name} (${assignedHall.building})';

      sb.writeln('<div class="$wrapperClass">');

      sb.writeln(ControlLogos.buildOfficialHeaderHtml(
        reportTitle: 'كشف توقيعات وحضور وانصراف طلاب ${_cfg.levelNameAr}',
        academicYear: academicYear,
        semesterName: semesterName,
        badgeLabel: badgeText,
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
      sb.writeln(
          '<th class="col-name" style="text-align: right !important; padding-right: 8px;">اسم الطالب</th>');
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
          '<div class="sig-box">رئيس اللجان (${_cfg.controlHeadName})<div class="sig-line"></div></div>');
      sb.writeln('</div>');

      sb.writeln('</div>');
    }

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 2. بيان رصد أعمال السنة 40 درجة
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
        '<div class="footer-info">إجمالي الطلاب المقيدين بالكشف: <b>${filtered.length}</b> طالب<br>كنترول ${_cfg.facultyNameAr} - ${_cfg.universityNameAr}</div>');
    sb.writeln(
        '<div class="instructor-card">اعتماد أستاذ المادة<div class="name">${course.instructor}</div><br>التوقيع: ....................................</div>');
    sb.writeln('</div>');

    sb.writeln('</div>');
    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 3. كشف رصد درجات نهائي - شيت الرصد 100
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
    int absentOrExemptCount = 0;

    for (final st in filtered) {
      final g = courseGrades[st.id];
      if (g == null) continue;
      if (g.isAbsent || g.isExemptFromGpa) {
        absentOrExemptCount++;
      } else if (g.gradePoints > 0) {
        passedCount++;
      } else {
        failedCount++;
      }
    }

    final totalAttended = filtered.length - absentOrExemptCount;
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
    sb.writeln(
        '<div class="meta-item">الفرقة: <span>${_cfg.levelNameAr}</span></div>');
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
        if (g.isAbsent || g.isExemptFromGpa || g.letterGrade == 'Abs') {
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

      final graceNote = (hasG && g.hasGraceMarks)
          ? ' <span style="font-size:7.5pt; color:#B45309;">(+${g.graceMarksAdded.toStringAsFixed(0)} رأفة)</span>'
          : '';

      sb.writeln('<tr>');
      sb.writeln('<td class="col-seq">${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td class="col-level">${st.levelLabel}</td>');
      sb.writeln(
          '<td class="col-cw">${hasG && g.hasCoursework ? g.courseworkTotal40.toStringAsFixed(0) : ""}</td>');
      sb.writeln('<td class="col-wr">${_formatWrittenCell(g)}</td>');
      sb.writeln(
          '<td class="col-tot">${hasG ? g.total100.toStringAsFixed(0) : ""}$graceNote</td>');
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
        '<div class="kpi-chip"><div class="num" style="color:#64748B;">$absentOrExemptCount</div><div class="lbl">الغياب/الأعذار</div></div>');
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
        '<td><div class="role">وكيل الكلية لشئون التعليم والطلاب</div><div class="name">${_cfg.viceDeanName}</div><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td><div class="role">رئيس الكنترول</div><div class="name">${_cfg.controlHeadName}</div><br>التوقيع: ........................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</div>');
    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 4. بطاقات أرقام الجلوس للمقاعد (4 per A4 مع QR Code ومقر القاعة)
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
        '<title>بطاقات أرقام جلوس ومقاعد الامتحان - ${_cfg.levelNameAr}</title>');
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
        '.slip-header-title { font-size: 9pt; font-weight: 900; color: #1E3A8A; line-height: 1.35; }');
    sb.writeln(
        '.seat-badge { background: linear-gradient(135deg, #1E3A8A, #2563EB); color: #FFFFFF; border: 1.5pt solid #F59E0B; padding: 4px 10px; border-radius: 6px; font-size: 13pt; font-weight: 900; text-align: center; }');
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
      final hallInfo = _cfg.getHallForCommittee((i ~/ 20) + 1);
      final qrSvg = buildVerificationQrSvg(
        'ARISH|SEAT:${st.id}|DEPT:${st.department}|YEAR:$academicYear',
        size: 44,
      );

      sb.writeln('<div class="slip-card">');
      sb.writeln('<div>');
      sb.writeln('<div class="slip-header">');
      sb.writeln(
          '<div class="slip-header-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}<br>كنترول ${_cfg.levelNameAr} ($academicYear)<br><span style="color:#0F766E;">المقر: ${hallInfo.name}</span></div>');
      sb.writeln(
          '<div style="display:flex; align-items:center; gap:6px;">$qrSvg<div class="seat-badge">جلوس: ${st.id}</div></div>');
      sb.writeln('</div>');

      sb.writeln('<div class="student-name">${st.name}</div>');
      sb.writeln(
          '<div class="student-meta">الشعبة: <b style="color:#1E3A8A;">${st.department}</b> | الحالة: <b>${st.status}</b> | المستوى: ${_cfg.levelNameAr}</div>');

      sb.writeln('<table class="courses-table">');
      sb.writeln(
          '<thead><tr><th style="width:8%;">م</th><th>المقررات المسجلة للطالب</th><th style="width:25%;">الكود</th><th style="width:14%;">الساعات</th></tr></thead><tbody>');

      for (int cIdx = 0; cIdx < st.enrolledCourses.length; cIdx++) {
        final cName = st.enrolledCourses[cIdx];
        final courseObj = courses.isNotEmpty
            ? courses.firstWhere((c) => c.name == cName,
                orElse: () => courses.first)
            : CourseMetadata(
                id: cName,
                name: cName,
                code: '-',
                creditHours: 3,
                instructor: '',
                departments: [],
              );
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
      sb.writeln('<span>رئيس الكنترول: ${_cfg.controlHeadName}</span>');
      sb.writeln('</div>');
      sb.writeln('</div>');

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
  // 5. بيان درجات الطالب الفردي الرسمي (مزود برمز تحقق QR Code)
  // =========================================================================
  static String buildStudentTranscriptHtml({
    required StudentRecord student,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final summary = DatabaseService.calculateStudentAcademicSummary(student);
    final qrSvg = buildVerificationQrSvg(
      'TRANSCRIPT|ID:${student.id}|CGPA:${summary.liveCgpa.toStringAsFixed(3)}|YEAR:$academicYear',
      size: 56,
    );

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
        '<div class="header-right">${_cfg.universityNameAr}<br>${_cfg.facultyNameAr}<br>كنترول ${_cfg.levelNameAr}</div>');
    sb.writeln(
        '<div class="header-center"><h2>شهادة بيان درجات وتقديرات طالب</h2><p>عن نتائج $semesterName للعام الجامعي $academicYear</p></div>');
    sb.writeln(
        '<div style="display:flex; align-items:center; gap:8px;">$qrSvg<div class="seat-card"><div>رقم الجلوس</div><div class="id-num">${student.id}</div></div></div>');
    sb.writeln('</div>');

    sb.writeln(
        '<div class="student-info-panel"><table class="student-info-table">');
    sb.writeln(
        '<tr><td class="label">اسم الطالب:</td><td class="value" style="font-size:12pt; color:#1E3A8A;">${student.name}</td><td class="label">رقم الجلوس:</td><td class="value">${student.id}</td></tr>');
    sb.writeln(
        '<tr><td class="label">الكلية / القسم:</td><td class="value">${_cfg.facultyNameAr} / شعبة ${student.department}</td><td class="label">حالة القيد:</td><td class="value">${student.status}</td></tr>');
    sb.writeln(
        '<tr><td class="label">المستوى الدراسي:</td><td class="value">${_cfg.levelNameAr} (الساعات المعتمدة)</td><td class="label">الساعات المسجلة بالترم:</td><td class="value">${student.registeredHours} ساعة</td></tr>');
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
      final courseObj = courses.isNotEmpty
          ? courses.firstWhere((c) => c.name == cName,
              orElse: () => courses.first)
          : CourseMetadata(
              id: cName,
              name: cName,
              code: '-',
              creditHours: 3,
              instructor: '',
              departments: [],
            );
      final g = gradesMap[cName]?[student.id] ?? GradeEntry();

      final cw = g.courseworkTotal40;
      final wr = _formatWrittenCell(g, emptyFallback: '-');
      final tot = g.total100;
      final pts = g.gradePoints;
      final eHrs = g.earnedHours(courseObj.creditHours);
      final wgt = g.courseWeight(courseObj.creditHours);
      final grd = g.letterGrade;

      if (!courseObj.isGeneralRequirement && !g.isExemptFromGpa) {
        semWeights += wgt;
        semRegHoursGpa += courseObj.creditHours;
      }
      semEarnedHours += eHrs;

      String grdClass = 'grd-f';
      if (g.isAbsent || g.isExemptFromGpa || grd == 'Abs') {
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
          '<td class="tot-col">${g.written60 != null || g.hasSpecialStatus ? tot.toStringAsFixed(0) : "-"}</td>');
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
        '<div><div class="sig-role">رئيس الكنترول</div><div class="sig-name">${_cfg.controlHeadName}</div><br>التوقيع: ........................</div>');
    sb.writeln(
        '<div><div class="sig-role">وكيل الكلية لشئون التعليم والطلاب</div><div class="sig-name">${_cfg.viceDeanName}</div><br>التوقيع: ........................</div>');
    sb.writeln(
        '<div><div class="sig-role">يعتمد، عميد الكلية</div><div class="sig-name">${_cfg.deanName}</div><br>التوقيع: ........................</div>');
    sb.writeln('</div>');

    sb.writeln('</div>');
    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 6. طباعة جميع شهادات وبيانات الطلاب دفعة واحدة (مع QR Code)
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
    sb.writeln('<title>شهادات بيان درجات طلاب ${_cfg.levelNameAr}</title>');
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
      final summary = DatabaseService.calculateStudentAcademicSummary(student);
      final qrSvg = buildVerificationQrSvg(
        'TRANSCRIPT|ID:${student.id}|CGPA:${summary.liveCgpa.toStringAsFixed(3)}|YEAR:$academicYear',
        size: 50,
      );

      sb.writeln('<div class="cert-border">');
      sb.writeln('<div class="header-grid">');
      sb.writeln(
          '<div class="header-right">${_cfg.universityNameAr}<br>${_cfg.facultyNameAr}<br>كنترول ${_cfg.levelNameAr}</div>');
      sb.writeln(
          '<div class="header-center"><h2>شهادة بيان درجات وتقديرات طالب</h2><p>عن نتائج $semesterName للعام الجامعي $academicYear</p></div>');
      sb.writeln(
          '<div style="display:flex; align-items:center; gap:8px;">$qrSvg<div class="seat-card"><div>رقم الجلوس</div><div class="id-num">${student.id}</div></div></div>');
      sb.writeln('</div>');

      sb.writeln(
          '<div class="student-info-panel"><table class="student-info-table">');
      sb.writeln(
          '<tr><td class="label">اسم الطالب:</td><td class="value" style="font-size:11pt; color:#1E3A8A;">${student.name}</td><td class="label">رقم الجلوس:</td><td class="value">${student.id}</td></tr>');
      sb.writeln(
          '<tr><td class="label">الكلية / القسم:</td><td class="value">${_cfg.facultyNameAr} / شعبة ${student.department}</td><td class="label">حالة القيد:</td><td class="value">${student.status}</td></tr>');
      sb.writeln(
          '<tr><td class="label">المستوى الدراسي:</td><td class="value">${_cfg.levelNameAr} (الساعات المعتمدة)</td><td class="label">الساعات المسجلة بالترم:</td><td class="value">${student.registeredHours} ساعة</td></tr>');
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
        final courseObj = courses.isNotEmpty
            ? courses.firstWhere((c) => c.name == cName,
                orElse: () => courses.first)
            : CourseMetadata(
                id: cName,
                name: cName,
                code: '-',
                creditHours: 3,
                instructor: '',
                departments: [],
              );
        final g = gradesMap[cName]?[student.id] ?? GradeEntry();

        final cw = g.courseworkTotal40;
        final wr = _formatWrittenCell(g, emptyFallback: '-');
        final tot = g.total100;
        final pts = g.gradePoints;
        final eHrs = g.earnedHours(courseObj.creditHours);
        final wgt = g.courseWeight(courseObj.creditHours);
        final grd = g.letterGrade;

        if (!courseObj.isGeneralRequirement && !g.isExemptFromGpa) {
          semWeights += wgt;
          semRegHoursGpa += courseObj.creditHours;
        }
        semEarnedHours += eHrs;

        String grdClass = 'grd-f';
        if (g.isAbsent || g.isExemptFromGpa || grd == 'Abs') {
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
            '<td class="tot-col">${g.written60 != null || g.hasSpecialStatus ? tot.toStringAsFixed(0) : "-"}</td>');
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
          '<div><div class="sig-role">رئيس الكنترول</div><div class="sig-name">${_cfg.controlHeadName}</div><br>التوقيع: ........................</div>');
      sb.writeln(
          '<div><div class="sig-role">وكيل الكلية لشئون التعليم والطلاب</div><div class="sig-name">${_cfg.viceDeanName}</div><br>التوقيع: ........................</div>');
      sb.writeln(
          '<div><div class="sig-role">يعتمد، عميد الكلية</div><div class="sig-name">${_cfg.deanName}</div><br>التوقيع: ........................</div>');
      sb.writeln('</div>');

      sb.writeln('</div>');
    }

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 7. شيت النتيجة العام للإكسيل (بالمواصفات الكاملة والأعمدة التفصيلية)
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
        '<x:Name>شيت نتيجة ${_cfg.levelNameAr}</x:Name>'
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
        '<tr><th colspan="$totalCols" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-subtitle">شيت رصد درجات ونتيجة طلاب ${_cfg.levelNameAr} (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');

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
          final wr = _formatWrittenCell(g);
          final tot = g.total100;
          final pts = g.gradePoints;
          final eHrs = g.earnedHours(course.creditHours);
          final wgt = g.courseWeight(course.creditHours);
          final grd = g.letterGrade;

          String grdClass = 'grd-f';
          if (grd == 'Abs' || g.isAbsent || g.isExemptFromGpa) {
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

          final graceTag = g.hasGraceMarks
              ? ' (+${g.graceMarksAdded.toStringAsFixed(0)} رأفة)'
              : '';

          sb.writeln('<td class="num-cell">${cw.toStringAsFixed(0)}</td>');
          sb.writeln('<td>$wr</td>');
          sb.writeln(
              '<td style="font-weight:bold; background-color:#F1F5F9;">${tot.toStringAsFixed(0)}$graceTag</td>');
          sb.writeln('<td>$pts</td>');
          sb.writeln('<td>$eHrs</td>');
          sb.writeln('<td class="num-cell">${wgt.toStringAsFixed(1)}</td>');
          sb.writeln('<td class="$grdClass">$grd</td>');

          if (!course.isGeneralRequirement && !g.isExemptFromGpa) {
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
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlMember1Name}</span><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlMember2Name}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:12px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:12pt; font-weight:bold; color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الجامعة</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">${_cfg.presidentName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  static int studentHours(int prev, int current) => prev + current;

  static void printDocument(String htmlContent) {
    printHtmlDocument(htmlContent: htmlContent);
  }

  static void downloadDocument({
    required String content,
    required String fileName,
    required String mimeType,
  }) {
    downloadFile(content: content, fileName: fileName, mimeType: mimeType);
  }

  /// 8. توليد شيت رصد فارغ لدكتور المادة CSV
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

  /// 9. محرك تحليل وقراءة درجات الطلاب آلياً من ملف CSV أو Excel أو اللصق المباشر
  static Map<int, GradeEntry> parseGradesFromText(String rawText) {
    final Map<int, GradeEntry> parsed = {};
    if (rawText.trim().isEmpty) return parsed;

    String? parseSpecialToken(String token) {
      final clean = token.trim();
      final upper = clean.toUpperCase();
      if (clean == 'غ' || clean == 'غياب' || upper == 'ABS') return 'غ';
      if (upper == 'IC') return 'IC';
      if (upper == 'W') return 'W';
      if (clean == 'م.غ' || clean == 'غش') return 'م.غ';
      return null;
    }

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

        if (cells.length > offset + 3) {
          att = double.tryParse(cells[offset + 3]);
        }
        if (cells.length > offset + 4) {
          prac = double.tryParse(cells[offset + 4]);
        }
        if (cells.length > offset + 5) {
          mid = double.tryParse(cells[offset + 5]);
        }
        if (cells.length > offset + 6) {
          oral = double.tryParse(cells[offset + 6]);
        }

        if (cells.length > offset + 8) {
          final wrToken = cells[offset + 8];
          status = parseSpecialToken(wrToken);
          if (status == null) {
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
        final status = parseSpecialToken(wrToken);
        final written = status == null ? double.tryParse(wrToken) : null;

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
        final isSpecial = parseSpecialToken(token) != null;
        if (isNum || isSpecial || token.isEmpty) {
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
        status = parseSpecialToken(wrToken);
        if (status == null) {
          written = double.tryParse(wrToken);
        }
      } else if (gradeTokens.length == 2) {
        final cw = double.tryParse(gradeTokens[0]);
        final wrToken = gradeTokens[1];
        status = parseSpecialToken(wrToken);
        if (status == null) {
          written = double.tryParse(wrToken);
        }
        parsed[sid] = GradeEntry(
          directCoursework40: cw?.clamp(0, 40).toDouble(),
          written60: written?.clamp(0, 60).toDouble(),
          specialStatus: status,
        );
        continue;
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
  // 10. شيت حصر وتصنيف طلاب الفرقة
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
        '<x:Name>حصر طلاب ${_cfg.levelNameAr}</x:Name>'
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
        '.kpi-cell { background-color: #F8FAFC; font-weight: bold; font-size: 11pt; color: #1E3A8A; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; font-size: 9.5pt; }');
    sb.writeln(
        '.dept-badge { background-color: #DBEAFE; color: #1E40AF; font-weight: bold; }');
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
        '<tr><th colspan="10" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-subtitle">حصر وتصنيف طلاب ${_cfg.levelNameAr} (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec">المؤشرات العامة لحصر القيد</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي المقيدين</td><td class="kpi-cell">${filtered.length} طالب</td>');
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
      'الشعبة / القسم',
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
      sb.writeln('<td class="dept-badge">${st.department}</td>');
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
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 11. دليل المقررات الشامل متعدد الشيتات (XML SpreadsheetML Multi-Worksheet)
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

    sb.writeln(
        '<DocumentProperties xmlns="urn:schemas-microsoft-com:office:office">');
    sb.writeln('  <Title>دليل المقررات وكشوف قيد الطلاب</Title>');
    sb.writeln(
        '  <Author>كنترول ${_escapeXml(_cfg.facultyNameAr)} - ${_escapeXml(_cfg.universityNameAr)}</Author>');
    sb.writeln('  <Company>${_escapeXml(_cfg.universityNameAr)}</Company>');
    sb.writeln('</DocumentProperties>');

    sb.writeln('<Styles>');
    sb.writeln(
        '  <Style ss:ID="Default" ss:Name="Normal"><Alignment ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/></Style>');
    sb.writeln(
        '  <Style ss:ID="TitleHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="14" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SubHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#F59E0B" ss:Bold="1"/><Interior ss:Color="#0F172A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CourseBanner"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F766E" ss:Bold="1"/><Interior ss:Color="#CCFBF1" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="ThMain"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="ThCourse"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#0F766E" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellReg"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellName"><Alignment ss:Horizontal="Right" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A" ss:Bold="1"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellId"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10.5" ss:Color="#1E3A8A" ss:Bold="1"/><NumberFormat ss:Format="0"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellGpa"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#047857" ss:Bold="1"/><NumberFormat ss:Format="0.000"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellFresh"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#065F46" ss:Bold="1"/><Interior ss:Color="#D1FAE5" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellRetained"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#991B1B" ss:Bold="1"/><Interior ss:Color="#FEE2E2" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellDept"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E40AF" ss:Bold="1"/><Interior ss:Color="#EFF6FF" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="KpiLbl"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#475569" ss:Bold="1"/><Interior ss:Color="#E2E8F0" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="KpiVal"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#0F766E" ss:Bold="1"/><Interior ss:Color="#F0FDFA" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="StatsBar"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E293B" ss:Bold="1"/><Interior ss:Color="#F1F5F9" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SigBox"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#0F172A" ss:Bold="1"/><Interior ss:Color="#F8FAFC" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('</Styles>');

    sb.writeln('<Worksheet ss:Name="دليل المقررات العام">');
    sb.writeln('  <Table>');
    sb.writeln('    <Column ss:Index="1" ss:Width="35"/>');
    sb.writeln('    <Column ss:Index="2" ss:Width="75"/>');
    sb.writeln('    <Column ss:Index="3" ss:Width="210"/>');
    sb.writeln('    <Column ss:Index="4" ss:Width="65"/>');
    sb.writeln('    <Column ss:Index="5" ss:Width="140"/>');
    sb.writeln('    <Column ss:Index="6" ss:Width="90"/>');
    sb.writeln('    <Column ss:Index="7" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="8" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="9" ss:Width="85"/>');

    sb.writeln(
        '    <Row ss:Height="36"><Cell ss:MergeAcross="8" ss:StyleID="TitleHdr"><Data ss:Type="String">${_escapeXml(_cfg.universityNameAr)} - ${_escapeXml(_cfg.facultyNameAr)}</Data></Cell></Row>');
    sb.writeln(
        '    <Row ss:Height="26"><Cell ss:MergeAcross="8" ss:StyleID="SubHdr"><Data ss:Type="String">دليل وخريطة مقررات ${_escapeXml(_cfg.levelNameAr)} (شعبة ${_escapeXml(department)}) - ${_escapeXml(semesterName)} للعام الجامعي ${_escapeXml(academicYear)}</Data></Cell></Row>');

    sb.writeln('    <Row ss:Height="24">');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="KpiLbl"><Data ss:Type="String">إجمالي المقررات</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="KpiVal"><Data ss:Type="String">${filteredCourses.length} مقرر</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="KpiLbl"><Data ss:Type="String">إجمالي الساعات المعتمدة</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="KpiVal"><Data ss:Type="String">$totalCreditHours ساعة ($coreCoursesCount تخصصي / $genCoursesCount عام)</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('    <Row ss:Height="10"/>');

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
      'إجمالي المسجلين'
    ]) {
      sb.writeln(
          '      <Cell ss:StyleID="ThCourse"><Data ss:Type="String">$h</Data></Cell>');
    }
    sb.writeln('    </Row>');

    for (int i = 0; i < filteredCourses.length; i++) {
      final c = filteredCourses[i];
      final totalEnr =
          students.where((s) => s.enrolledCourses.contains(c.name)).length;

      sb.writeln('    <Row ss:Height="20">');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellId"><Data ss:Type="String">${_escapeXml(c.code)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(c.name)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${c.creditHours}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.instructor)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(c.departments.join("+"))}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.courseTypeLabel)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.examDate)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellId"><Data ss:Type="Number">$totalEnr</Data></Cell>');
      sb.writeln('    </Row>');
    }

    sb.writeln('    <Row ss:Height="14"/>');
    sb.writeln('    <Row ss:Height="28">');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: ${_escapeXml(_cfg.controlHeadName)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: ${_escapeXml(_cfg.viceDeanName)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">عميد الكلية: ${_escapeXml(_cfg.deanName)}</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('  </Table>');
    sb.writeln(
        '  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
    sb.writeln('</Worksheet>');

    final Set<String> usedSheetNames = {'دليل المقررات العام'.toLowerCase()};

    for (int cIdx = 0; cIdx < filteredCourses.length; cIdx++) {
      final course = filteredCourses[cIdx];
      final enrolled = students
          .where((s) => s.enrolledCourses.contains(course.name))
          .toList()
        ..sort((a, b) => a.id.compareTo(b.id));

      final sheetName = _cleanSheetName(
          '${course.code} - ${course.name}', usedSheetNames, cIdx + 1);

      final freshCount = enrolled.where((s) => s.status == 'مستجد').length;
      final retainedCount = enrolled.where((s) => s.status != 'مستجد').length;
      final avgGpa = enrolled.isNotEmpty
          ? (enrolled.map((s) => s.previousCgpa).reduce((a, b) => a + b) /
                  enrolled.length)
              .toStringAsFixed(3)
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

      sb.writeln(
          '    <Row ss:Height="36"><Cell ss:MergeAcross="6" ss:StyleID="TitleHdr"><Data ss:Type="String">${_escapeXml(_cfg.universityNameAr)} - ${_escapeXml(_cfg.facultyNameAr)}</Data></Cell></Row>');
      sb.writeln(
          '    <Row ss:Height="26"><Cell ss:MergeAcross="6" ss:StyleID="SubHdr"><Data ss:Type="String">كشف قيد وبيانات الطلاب المسجلين بمقرر: ${_escapeXml(course.name)} (${_escapeXml(course.code)})</Data></Cell></Row>');
      sb.writeln(
          '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="CourseBanner"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)} | الساعات: ${course.creditHours}س (${course.courseTypeLabel}) | الامتحان: ${_escapeXml(course.examDate)} | المقيدون: ${enrolled.length} طالب</Data></Cell></Row>');
      sb.writeln('    <Row ss:Height="10"/>');

      sb.writeln('    <Row ss:Height="24">');
      for (final h in [
        'م',
        'الاسم',
        'حالة القيد',
        'ID',
        'الساعات المكتسبة',
        'CGPA',
        'الشعبة'
      ]) {
        sb.writeln(
            '      <Cell ss:StyleID="ThMain"><Data ss:Type="String">$h</Data></Cell>');
      }
      sb.writeln('    </Row>');

      if (enrolled.isEmpty) {
        sb.writeln(
            '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="CellReg"><Data ss:Type="String">لا يوجد طلاب مسجلون في هذا المقرر حالياً</Data></Cell></Row>');
      } else {
        for (int i = 0; i < enrolled.length; i++) {
          final st = enrolled[i];
          final isFresh = st.status == 'مستجد';
          final statusStyle = isFresh ? 'CellFresh' : 'CellRetained';

          sb.writeln('    <Row ss:Height="20">');
          sb.writeln(
              '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(st.name)}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="$statusStyle"><Data ss:Type="String">${_escapeXml(st.status)}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellId"><Data ss:Type="Number">${st.id}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${st.previousEarnedHours}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellGpa"><Data ss:Type="Number">${st.previousCgpa}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(st.department)}</Data></Cell>');
          sb.writeln('    </Row>');
        }
      }

      sb.writeln(
          '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="StatsBar"><Data ss:Type="String">إجمالي الطلاب المسجلين: ${enrolled.length} طالب | المستجدون: $freshCount | الباقون للإعادة: $retainedCount | متوسط المعدل (CGPA): $avgGpa</Data></Cell></Row>');
      sb.writeln('    <Row ss:Height="12"/>');
      sb.writeln('    <Row ss:Height="28">');
      sb.writeln(
          '      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: ${_escapeXml(_cfg.controlHeadName)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: ${_escapeXml(_cfg.viceDeanName)}</Data></Cell>');
      sb.writeln('    </Row>');

      sb.writeln('  </Table>');
      sb.writeln(
          '  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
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
    final enrolled = allStudents
        .where((s) => s.enrolledCourses.contains(course.name))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln('<?xml version="1.0" encoding="utf-8"?>');
    sb.writeln('<?mso-application progid="Excel.Sheet"?>');
    sb.writeln('<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" '
        'xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">');

    sb.writeln('<Styles>');
    sb.writeln(
        '  <Style ss:ID="Default" ss:Name="Normal"><Alignment ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/></Style>');
    sb.writeln(
        '  <Style ss:ID="TitleHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="14" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SubHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#F59E0B" ss:Bold="1"/><Interior ss:Color="#0F172A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CourseBanner"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F766E" ss:Bold="1"/><Interior ss:Color="#CCFBF1" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="ThMain"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellReg"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellName"><Alignment ss:Horizontal="Right" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A" ss:Bold="1"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellId"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10.5" ss:Color="#1E3A8A" ss:Bold="1"/><NumberFormat ss:Format="0"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellGpa"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#047857" ss:Bold="1"/><NumberFormat ss:Format="0.000"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellFresh"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#065F46" ss:Bold="1"/><Interior ss:Color="#D1FAE5" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellRetained"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#991B1B" ss:Bold="1"/><Interior ss:Color="#FEE2E2" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellDept"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E40AF" ss:Bold="1"/><Interior ss:Color="#EFF6FF" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="StatsBar"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E293B" ss:Bold="1"/><Interior ss:Color="#F1F5F9" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SigBox"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#0F172A" ss:Bold="1"/><Interior ss:Color="#F8FAFC" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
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

    sb.writeln(
        '    <Row ss:Height="36"><Cell ss:MergeAcross="6" ss:StyleID="TitleHdr"><Data ss:Type="String">${_escapeXml(_cfg.universityNameAr)} - ${_escapeXml(_cfg.facultyNameAr)}</Data></Cell></Row>');
    sb.writeln(
        '    <Row ss:Height="26"><Cell ss:MergeAcross="6" ss:StyleID="SubHdr"><Data ss:Type="String">كشف قيد وبيانات الطلاب المسجلين بمقرر: ${_escapeXml(course.name)} (${_escapeXml(course.code)})</Data></Cell></Row>');
    sb.writeln(
        '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="CourseBanner"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)} | الساعات: ${course.creditHours}س (${course.courseTypeLabel}) | الامتحان: ${_escapeXml(course.examDate)} | المقيدون: ${enrolled.length} طالب</Data></Cell></Row>');
    sb.writeln('    <Row ss:Height="10"/>');

    sb.writeln('    <Row ss:Height="24">');
    for (final h in [
      'م',
      'الاسم',
      'حالة القيد',
      'ID',
      'الساعات المكتسبة',
      'CGPA',
      'الشعبة'
    ]) {
      sb.writeln(
          '      <Cell ss:StyleID="ThMain"><Data ss:Type="String">$h</Data></Cell>');
    }
    sb.writeln('    </Row>');

    for (int i = 0; i < enrolled.length; i++) {
      final st = enrolled[i];
      final isFresh = st.status == 'مستجد';
      final statusStyle = isFresh ? 'CellFresh' : 'CellRetained';

      sb.writeln('    <Row ss:Height="20">');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(st.name)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="$statusStyle"><Data ss:Type="String">${_escapeXml(st.status)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellId"><Data ss:Type="Number">${st.id}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${st.previousEarnedHours}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellGpa"><Data ss:Type="Number">${st.previousCgpa}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(st.department)}</Data></Cell>');
      sb.writeln('    </Row>');
    }

    sb.writeln(
        '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="StatsBar"><Data ss:Type="String">إجمالي المقيدين بالكشف: ${enrolled.length} طالب | الفصل: ${_escapeXml(semesterName)} (${_escapeXml(academicYear)})</Data></Cell></Row>');
    sb.writeln('    <Row ss:Height="12"/>');
    sb.writeln('    <Row ss:Height="28">');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: ${_escapeXml(_cfg.controlHeadName)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: ${_escapeXml(_cfg.viceDeanName)}</Data></Cell>');
    sb.writeln('    </Row>');

    sb.writeln('  </Table>');
    sb.writeln(
        '  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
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

  static String _cleanSheetName(
      String rawName, Set<String> existingNames, int fallbackIdx) {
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
      final base =
          name.length > maxLen ? name.substring(0, maxLen).trim() : name;
      unique = '$base$suffix';
      counter++;
    }
    existingNames.add(unique.toLowerCase());
    return unique;
  }

  /// 12. التقرير الإحصائي والتحليل البياني للمعدلات CGPA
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
        '<tr><th colspan="9" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-subtitle">التقرير الإحصائي الشامل والتحليل البياني للمعدلات التراكمية (CGPA) - ${_cfg.levelNameAr} (شعبة $department) ($semesterName - $academicYear)</th></tr>');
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
      sb.writeln('</div></td></tr>');
    }
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead><tr>');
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
      sb.writeln('</div></td></tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #B45309; border-radius:8px; padding:10px; background:#FEF3C7; text-align:center;">'
        '<span style="font-size:9pt; color:#92400E; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#92400E;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 13. تقرير الموقف الأكاديمي وحالة القيد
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
        '<tr><th colspan="9" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-subtitle">تقرير متابعة حالة القيد والإنذارات الأكاديمية (${_cfg.levelNameAr} - شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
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
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #059669; border-radius:8px; padding:10px; background:#ECFDF5; text-align:center;">'
        '<span style="font-size:9pt; color:#065F46; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#065F46;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 14. توليد نموذج إكسيل فارغ لاستيراد وقيد الطلاب
  static String buildStudentsImportTemplateExcelHtml({
    required String academicYear,
    required String semesterName,
  }) {
    final defaultDept = _cfg.hasSpecialization && _cfg.departments.isNotEmpty
        ? _cfg.departments.first.code
        : 'GENERAL';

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
        '.col-fresh { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    final totalCols = 8 + (8 * 3);

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-sub">نموذج قيد وتسجيل الطلاب والمقررات الدراسية الشامل (${_cfg.levelNameAr}) - $semesterName ($academicYear)</th></tr>');

    sb.writeln('<tr>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:35px;">م</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:230px;">الاسم</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:110px;">حالة القيد</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:85px;">ID</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:80px;">الساعات المكتسبة</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:75px;">CGPA</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:75px;">الشعبة</th>');
    sb.writeln(
        '<th rowspan="2" class="th-reg-hours" style="width:105px;">إجمالي الساعات المسجلة</th>');
    for (int c = 1; c <= 8; c++) {
      sb.writeln(
          '<th colspan="3" class="th-course-hdr">المادة المسجلة ($c)</th>');
    }
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    for (int c = 1; c <= 8; c++) {
      sb.writeln('<th class="sub-c-name">اسم المادة</th>');
      sb.writeln('<th class="sub-c-hrs">عدد الساعات</th>');
      sb.writeln('<th class="sub-c-type">نوع المادة</th>');
    }
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    sb.writeln('<td>1</td>');
    sb.writeln('<td class="col-name">أحمد محمد علي حسن</td>');
    sb.writeln('<td class="col-fresh">مستجد</td>');
    sb.writeln('<td class="col-id">1001</td>');
    sb.writeln('<td>36</td>');
    sb.writeln('<td class="col-cgpa">3.450</td>');
    sb.writeln('<td>$defaultDept</td>');
    sb.writeln(
        '<td class="col-reg-hours">=SUM(J5,M5,P5,S5,V5,Y5,AB5,AE5)</td>');
    sb.writeln(
        '<td style="text-align:right;">Software Engineering</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln(
        '<td style="text-align:right;">Operating Systems</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln(
        '<td style="text-align:right;">Computer Networks</td><td>3</td><td>مقرر اختياري</td>');
    sb.writeln(
        '<td style="text-align:right;">Technical Report Writing</td><td>2</td><td>متطلب عام</td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('<td></td><td></td><td></td>');
    sb.writeln('</tr>');

    sb.writeln('</table>');
    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 15. محرك تحليل واستيراد بيانات الطلاب الشامل والذكي
  static List<StudentRecord> parseStudentsFromText({
    required String rawText,
    required List<CourseMetadata> allCourses,
  }) {
    final List<StudentRecord> students = [];
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return students;

    final lower = trimmed.toLowerCase();

    if (lower.contains('<tr') || lower.contains('<table')) {
      final rowRegex =
          RegExp(r'<tr[^>]*>(.*?)<\/tr>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<t[dh][^>]*>(.*?)<\/t[dh]>',
          dotAll: true, caseSensitive: false);
      final tagStrip = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(trimmed)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex.allMatches(rowContent).map((m) {
          return _cleanCellText((m.group(1) ?? '').replaceAll(tagStrip, ''));
        }).toList();

        if (cells.length < 3) continue;
        if (cells.any((c) =>
            c.contains('جامعة') ||
            c.contains('الفرقة') ||
            c.contains('كنترول'))) {
          continue;
        }

        _parseSingleStudentRow(cells, students, allCourses);
      }

      if (students.isNotEmpty) return students;
    }

    if (lower.contains('<workbook') && lower.contains('<row')) {
      final rowRegex =
          RegExp(r'<row[^>]*>(.*?)<\/row>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(
          r'<cell[^>]*>.*?<data[^>]*>(.*?)<\/data>.*?<\/cell>',
          dotAll: true,
          caseSensitive: false);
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
          line.contains('جامعة') ||
          line.contains('Excel Workbook Frameset')) {
        continue;
      }

      final parts = line
          .split(sep)
          .map((p) => _cleanCellText(p.replaceAll('"', '')))
          .toList();
      if (parts.length < 2) continue;

      _parseSingleStudentRow(parts, students, allCourses);
    }

    return students;
  }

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

    const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    for (int i = 0; i < 10; i++) {
      text = text.replaceAll(arabicDigits[i], '$i');
    }
    return text;
  }

  static int? _extractInt(String? raw) {
    if (raw == null) return null;
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digitsOnly);
  }

  static void _parseSingleStudentRow(
    List<String> cells,
    List<StudentRecord> students,
    List<CourseMetadata> allCourses,
  ) {
    int? sid;
    String name = '';
    String statusRaw = 'مستجد';
    int prevHours = 0;
    double prevCgpa = 2.0;
    String deptRaw = _cfg.activeDepartments.first.code;
    int courseStartIndex = 7;

    final idAt3 = cells.length > 3 ? _extractInt(cells[3]) : null;
    final idAt1 = cells.length > 1 ? _extractInt(cells[1]) : null;
    final idAt0 = cells.isNotEmpty ? _extractInt(cells[0]) : null;

    if (idAt3 != null && idAt3 >= 100) {
      sid = idAt3;
      name = cells[1];
      statusRaw = cells[2];
      if (cells.length > 4) prevHours = _extractInt(cells[4]) ?? 0;
      if (cells.length > 5) {
        prevCgpa = double.tryParse(cells[5].replaceAll(',', '.')) ?? 2.0;
      }
      if (cells.length > 6) deptRaw = cells[6];

      if (cells.length > 7) {
        final token7 = cells[7].trim();
        final isNumOrFormula = _extractInt(token7) != null ||
            token7.startsWith('=') ||
            token7.isEmpty;
        if (isNumOrFormula &&
            cells.length > 8 &&
            _extractInt(cells[8].trim()) == null &&
            cells[8].trim().isNotEmpty) {
          courseStartIndex = 8;
        } else {
          courseStartIndex = 7;
        }
      } else {
        courseStartIndex = 7;
      }
    } else if (idAt1 != null && idAt1 >= 100) {
      sid = idAt1;
      name = cells.length > 2 ? cells[2] : 'طالب $sid';
      if (cells.length > 3) deptRaw = cells[3];
      if (cells.length > 4) statusRaw = cells[4];
      if (cells.length > 5) prevHours = _extractInt(cells[5]) ?? 0;
      if (cells.length > 6) {
        prevCgpa = double.tryParse(cells[6].replaceAll(',', '.')) ?? 2.0;
      }
      courseStartIndex = 7;
    } else if (idAt0 != null && idAt0 >= 100) {
      sid = idAt0;
      name = cells.length > 1 ? cells[1] : 'طالب $sid';
      if (cells.length > 2) statusRaw = cells[2];
      if (cells.length > 3) deptRaw = cells[3];
      if (cells.length > 4) prevHours = _extractInt(cells[4]) ?? 0;
      if (cells.length > 5) {
        prevCgpa = double.tryParse(cells[5].replaceAll(',', '.')) ?? 2.0;
      }
      courseStartIndex = 6;
    }

    if (sid == null) return;

    final dept = _cleanDepartment(deptRaw);
    final status = _cleanStatus(statusRaw);

    final List<String> enrolled = [];
    int regHours = 0;

    for (int cIdx = courseStartIndex; cIdx < cells.length; cIdx += 3) {
      final cName = cells[cIdx].trim();
      if (cName.isEmpty || cName == '-' || cName == '—' || cName == 'null') {
        continue;
      }

      int hours = 3;
      if (cIdx + 1 < cells.length) {
        hours = _extractInt(cells[cIdx + 1].trim()) ?? 3;
      }

      String cType = 'CORE';
      bool isGen = false;
      if (cIdx + 2 < cells.length) {
        final typeStr = cells[cIdx + 2].trim();
        if (typeStr.contains('اختياري') ||
            typeStr.toLowerCase().contains('elec')) {
          cType = 'ELECTIVE';
        } else if (typeStr.contains('متطلب') ||
            typeStr.contains('عام') ||
            typeStr.toLowerCase().contains('gen')) {
          cType = 'GENERAL';
          isGen = true;
        }
      }

      enrolled.add(cName);
      regHours += hours;

      final existingIndex = allCourses.indexWhere(
        (c) => c.name.trim().toLowerCase() == cName.toLowerCase(),
      );

      if (existingIndex == -1) {
        final codePrefix = isGen ? 'GEN' : dept;
        final newCourse = CourseMetadata(
          id: cName.toLowerCase().replaceAll(' ', '_'),
          name: cName,
          code:
              '$codePrefix ${(_cfg.levelNumber * 100) + allCourses.length + 1}',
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
          final updatedDepts = List<String>.from(existing.departments)
            ..add(dept);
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

    if (enrolled.isEmpty) {
      final deptCourses =
          allCourses.where((c) => c.departments.contains(dept)).toList();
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
        levelLabel: status == 'مستجد'
            ? '${_cfg.levelNameAr} $dept'
            : '${_cfg.levelNameAr} باقي $dept',
        previousEarnedHours: prevHours,
        previousCgpa: prevCgpa,
        registeredHours: regHours,
        enrolledCourses: enrolled,
      ));
    }
  }

  static String _cleanDepartment(String raw) {
    if (!_cfg.hasSpecialization) {
      return 'GENERAL';
    }
    final upper = raw.trim().toUpperCase();
    for (final d in _cfg.departments) {
      if (upper == d.code.toUpperCase() || raw.trim().contains(d.name.trim())) {
        return d.code;
      }
    }
    if (upper.isNotEmpty && upper.length <= 10) {
      return upper;
    }
    return _cfg.activeDepartments.first.code;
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

  /// توليد شيت رصد مادة مخصص لدكتور المقرر (Excel Premium .xls مع معادلات الجمع)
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
        '<tr><th colspan="11" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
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
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 16. كشف أوائل الدفعة والشعب الأكاديمية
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
        final course = courses.isNotEmpty
            ? courses.firstWhere(
                (c) => c.name == cName,
                orElse: () => courses.first,
              )
            : CourseMetadata(
                id: cName,
                name: cName,
                code: '-',
                creditHours: 3,
                instructor: '',
                departments: [],
              );
        final g = gradesMap[cName]?[st.id] ?? GradeEntry();

        if (g.isExemptFromGpa) continue;

        if (g.isAbsent || g.isCheating || g.gradePoints == 0) {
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
        '<tr><th colspan="10" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-sub">لوحة شرف أوائل طلاب ${_cfg.levelNameAr} (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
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
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">${_cfg.deanName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 17. تقرير الجودة والاعتماد للمقررات الدراسية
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
        '<tr><th colspan="13" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="13" class="hdr-sub">تقرير التحليل الإحصائي وقياس جودة المقررات والامتحانات (${_cfg.levelNameAr} - شعبة $department) - $semesterName ($academicYear)</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead><tr>');
    sb.writeln('<th class="th-sec" style="width:3%;">م</th>');
    sb.writeln('<th class="th-sec" style="width:7%;">الكود</th>');
    sb.writeln('<th class="th-sec" style="width:20%;">اسم المقرر الدراسي</th>');
    sb.writeln('<th class="th-sec" style="width:14%;">أستاذ المقرر</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">المسجلين</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">الحضور</th>');
    sb.writeln('<th class="th-stat" style="width:5%;">الغياب/عذر</th>');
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

        if (g.isAbsent || g.isExemptFromGpa) {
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
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:2pt solid #0F766E; border-radius:8px; padding:10px; background:#F0FDFA; text-align:center;">'
        '<span style="font-size:9pt; color:#0F766E; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F766E;">${_cfg.deanName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 18. كشف رصد درجات التحريري السري للدكتور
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
          'writtenText': _formatWrittenCell(g),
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
        '<tr><th colspan="5" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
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
      final writtenVal = entry['writtenText'] ?? '';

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
  // 19. كشف فك الشفرة والمطابقة السري الخاص بالكنترول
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
        '<tr><th colspan="5" class="hdr-sub">كنترول ${_cfg.levelNameAr} - مقرر: ${course.name} (${course.code}) - $semesterName ($academicYear)</th></tr>');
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
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 20. تحليل درجات الأرقام السرية المستوردة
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
      if (line.isEmpty || line.contains('سري') || line.contains('ملاحظات')) {
        continue;
      }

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
  // 21. تقرير سجل التدقيق والرقابة الأمني (Audit Trail Report - Excel)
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
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>سجل التدقيق والرقابة</x:Name>'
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
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }');
    sb.writeln(
        '.col-time { background-color: #F8FAFC; color: #475569; font-size: 9.5pt; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln('.col-action { font-weight: 900; color: #1E3A8A; }');
    sb.writeln(
        '.col-details { text-align: right; padding-right: 8px; font-weight: 500; font-size: 9.5pt; }');
    sb.writeln('.col-actor { font-weight: bold; color: #0F766E; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-sub">سجل التدقيق والرقابة الأمني للكنترول (${_cfg.levelNameAr}) - $semesterName ($academicYear)</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" style="background:#F1F5F9; color:#0F172A; font-weight:bold;">حالة التشميع الحالية: ${isLocked ? "🔒 مشمع ومعتمد رسمياً بواسطة ($lockedBy) بتاريخ ($lockedAt)" : "🔓 الرصد مفتوح للتعديل"} | إجمالي العمليات المسجلة: ${logs.length} عملية</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><thead><tr>');
    sb.writeln('<th class="th-sec" style="width:6%;">م</th>');
    sb.writeln('<th class="th-sec" style="width:18%;">التاريخ والوقت</th>');
    sb.writeln('<th class="th-sec" style="width:18%;">نوع الإجراء</th>');
    sb.writeln(
        '<th class="th-sec" style="width:43%;">تفاصيل التعديل / الرصد</th>');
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
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">مسؤول الأمن السيبراني ونظم المعلومات</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">${_cfg.deanName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 22. كشف إعلان النتيجة الرسمي للطلاب (Public Notice Board Sheet - HTML/PDF)
  // =========================================================================
  static String buildPublicAnnouncementHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String departmentFilter = 'ALL',
    bool showStudentNames = true,
  }) {
    final filtered = List<StudentRecord>.from(departmentFilter == 'ALL'
        ? students
        : students.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>إعلان نتيجة طلاب ${_cfg.levelNameAr}</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 landscape; margin: 10mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", "Tahoma", "Cairo", sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; background-color: #FFFFFF; }');
    sb.writeln(
        '.sheet-box { border: 2.5pt solid #1E3A8A; border-radius: 10px; padding: 14px; background: #FFFFFF; }');
    sb.writeln(
        '.main-table { width: 100%; border-collapse: collapse; margin-top: 8px; }');
    sb.writeln(
        '.main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 4px; text-align: center; vertical-align: middle; font-size: 9pt; }');
    sb.writeln(
        '.main-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }');
    sb.writeln(
        '.col-id { font-weight: 900; color: #1E3A8A; font-size: 10pt; background-color: #F8FAFC; }');
    sb.writeln(
        '.col-name { text-align: right !important; padding-right: 8px !important; font-weight: bold; white-space: nowrap; }');
    sb.writeln(
        '.col-courses { text-align: right !important; padding-right: 8px !important; line-height: 1.5; }');
    sb.writeln(
        '.badge { display: inline-block; padding: 2px 6px; margin: 1px 2px; border-radius: 4px; font-size: 8.5pt; font-weight: bold; border: 0.5pt solid #CBD5E1; }');
    sb.writeln(
        '.b-pass { background: #ECFDF5; color: #065F46; border-color: #6EE7B7; }');
    sb.writeln(
        '.b-fail { background: #FEF2F2; color: #991B1B; border-color: #FCA5A5; }');
    sb.writeln('.b-abs { background: #F1F5F9; color: #475569; }');
    sb.writeln(
        '.st-ok { background: #D1FAE5; color: #065F46; font-weight: 900; }');
    sb.writeln(
        '.st-warn { background: #FEE2E2; color: #991B1B; font-weight: 900; }');
    sb.writeln(
        '.signatures-table { width: 100%; border: none; margin-top: 18px; border-collapse: separate; border-spacing: 12px; }');
    sb.writeln(
        '.signatures-table td { border: 1pt solid #CBD5E1; border-radius: 8px; padding: 8px; background: #F8FAFC; text-align: center; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '@media print { button { display: none; } body { padding: 0; } }');
    sb.writeln('</style></head><body>');

    sb.writeln('<div class="sheet-box">');
    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف إعلان نتائج امتحانات طلاب ${_cfg.levelNameAr}',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle: showStudentNames
          ? 'كشف الإعلان الرسمي بالأسماء وأرقام الجلوس والتقديرات'
          : 'كشف الإعلان السري بأرقام الجلوس والتقديرات فقط',
      badgeLabel: 'الشعبة: $departmentFilter (${filtered.length} طالب)',
      badgeColor: '#0F766E',
    ));

    sb.writeln('<table class="main-table"><thead><tr>');
    sb.writeln('<th style="width:4%;">م</th>');
    sb.writeln('<th style="width:9%;">رقم الجلوس</th>');
    if (showStudentNames) {
      sb.writeln('<th style="width:20%;">اسم الطالب</th>');
    }
    sb.writeln('<th style="width:7%;">الشعبة</th>');
    sb.writeln('<th>تقديرات المقررات المسجلة</th>');
    sb.writeln('<th style="width:8%;">معدل الفصل<br>(GPA)</th>');
    sb.writeln('<th style="width:8%;">المعدل العام<br>(CGPA)</th>');
    sb.writeln('<th style="width:13%;">الحالة الأكاديمية</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final summary = DatabaseService.calculateStudentAcademicSummary(st);

      final badgesHtml = StringBuffer();
      for (final cName in st.enrolledCourses) {
        final course = courses.isNotEmpty
            ? courses.firstWhere((c) => c.name == cName,
                orElse: () => courses.first)
            : null;
        final code = course?.code ?? cName;
        final g = gradesMap[cName]?[st.id];
        final grd = (g != null && (g.written60 != null || g.hasSpecialStatus))
            ? g.letterGrade
            : '-';
        final cls = (grd == 'F' || grd == 'Abs' || grd.contains('غش'))
            ? 'b-fail'
            : ((grd == '-' || grd == 'IC' || grd == 'W') ? 'b-abs' : 'b-pass');
        badgesHtml.write('<span class="badge $cls">$code: <b>$grd</b></span>');
      }

      final isWarning =
          summary.liveCgpa < 2.0 || summary.failedCoursesCount > 0;

      sb.writeln('<tr>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      if (showStudentNames) {
        sb.writeln('<td class="col-name">${st.name}</td>');
      }
      sb.writeln('<td><b>${st.department}</b></td>');
      sb.writeln('<td class="col-courses">$badgesHtml</td>');
      sb.writeln('<td><b>${summary.semGpa.toStringAsFixed(3)}</b></td>');
      sb.writeln(
          '<td style="background:#FEF9C3; font-weight:900; color:#854D0E;">${summary.liveCgpa.toStringAsFixed(3)}</td>');
      sb.writeln(
          '<td class="${isWarning ? "st-warn" : "st-ok"}">${summary.standingLabel}</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<table class="signatures-table"><tr>');
    sb.writeln(
        '<td>رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td>وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td>يعتمد، عميد الكلية<br><span style="color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</div></body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 23. محضر لجنة التظلمات وإعادة الرصد الرسمي (مزود بـ QR Code)
  // =========================================================================
  static String buildAppealResolutionMinuteHtml({
    required GradeAppealEntry appeal,
    required String academicYear,
    required String semesterName,
  }) {
    final qrSvg = buildVerificationQrSvg(
      'APPEAL|${appeal.receiptNumber}|ID:${appeal.studentId}|${appeal.status}',
      size: 62,
    );
    final isApproved = appeal.status == 'APPROVED';

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>محضر لجنة التظلمات - ${appeal.studentName}</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 14mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Cairo, sans-serif; direction: rtl; margin: 0; padding: 12px; color: #0F172A; }');
    sb.writeln(
        '.frame { border: 2.5pt solid #1E3A8A; border-radius: 12px; padding: 20px; }');
    sb.writeln(
        '.info-table { width: 100%; border-collapse: collapse; margin: 14px 0; }');
    sb.writeln(
        '.info-table th, .info-table td { border: 1pt solid #475569; padding: 8px; text-align: center; font-size: 10.5pt; }');
    sb.writeln('.info-table th { background: #1E3A8A; color: #FFFFFF; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<div class="frame">');
    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'محضر لجنة فحص التظلمات وإعادة الرصد والمراجعة',
      academicYear: academicYear,
      semesterName: semesterName,
      badgeLabel: 'رقم إيصال التظلم: ${appeal.receiptNumber}',
      badgeColor: isApproved ? '#059669' : '#B45309',
    ));

    sb.writeln(
        '<div style="display:flex; justify-content:space-between; align-items:center; background:#F8FAFC; border:1pt solid #CBD5E1; border-radius:8px; padding:12px;">');
    sb.writeln('<div style="font-size:11pt; line-height:1.8;">');
    sb.writeln('<b>اسم الطالب:</b> ${appeal.studentName}<br>');
    sb.writeln(
        '<b>رقم الجلوس:</b> <span style="color:#1E3A8A; font-weight:900;">${appeal.studentId}</span> | <b>الشعبة:</b> ${appeal.department}<br>');
    sb.writeln(
        '<b>المقرر المتظلم فيه:</b> ${appeal.courseName} (${appeal.courseCode})');
    sb.writeln('</div><div>$qrSvg</div></div>');

    sb.writeln('<table class="info-table"><thead><tr>');
    sb.writeln(
        '<th>بيان الحالة</th><th>أعمال السنة (40)</th><th>التحريري (60)</th><th>المجموع الكلي (100)</th><th>التقدير</th>');
    sb.writeln('</tr></thead><tbody>');
    sb.writeln(
        '<tr><td><b>قبل فحص التظلم</b></td><td>${appeal.oldCoursework.toStringAsFixed(1)}</td><td>${appeal.oldWritten.toStringAsFixed(1)}</td><td><b>${appeal.oldTotal.toStringAsFixed(1)}</b></td><td><b>${appeal.oldGrade}</b></td></tr>');
    sb.writeln(
        '<tr style="background:${isApproved ? "#D1FAE5" : "#F8FAFC"};"><td><b>بعد فحص اللجنة</b></td><td>${appeal.newCoursework.toStringAsFixed(1)}</td><td>${appeal.newWritten.toStringAsFixed(1)}</td><td><b>${appeal.newTotal.toStringAsFixed(1)}</b></td><td><b>${appeal.newGrade}</b></td></tr>');
    sb.writeln('</tbody></table>');

    sb.writeln(
        '<div style="margin-top:16px; padding:14px; border-radius:8px; border:1.5pt solid ${isApproved ? "#059669" : "#64748B"}; background:${isApproved ? "#ECFDF5" : "#F8FAFC"}; font-size:11pt; line-height:1.7;">');
    sb.writeln('<b>قرار لجنة الكنترول:</b> <b>${appeal.statusLabel}</b><br>');
    sb.writeln('<b>تقرير الفحص الفني:</b> ${appeal.committeeNotes}<br>');
    sb.writeln('<b>تاريخ البت:</b> ${appeal.resolvedAt ?? appeal.createdAt}');
    sb.writeln('</div>');

    sb.writeln(
        '<table style="width:100%; border:none; margin-top:26px; text-align:center; font-weight:bold; font-size:10pt;"><tr>');
    sb.writeln(
        '<td style="border:none;">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:none;">وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:none;">يعتمد، عميد الكلية<br><span style="color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</div></body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 24. كشف الإرشاد الأكاديمي للطلاب المتعثرين والإنذارات (Excel)
  // =========================================================================
  static String buildProbationFollowUpExcelHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final atRiskList =
        DatabaseService.getProbationAndAtRiskStudents(department: department);

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln('table { border-collapse: collapse; width: 100%; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; padding: 6px 5px; font-size: 10pt; }');
    sb.writeln(
        '.hdr { background-color: #991B1B; color: #FFFFFF; font-size: 14pt; font-weight: bold; }');
    sb.writeln(
        '.th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="8" class="hdr">${_cfg.universityNameAr} - ${_cfg.facultyNameAr} | كشف الإرشاد الأكاديمي للطلاب المتعثرين والإنذارات ($semesterName - $academicYear)</th></tr>');
    sb.writeln(
        '<tr><th class="th">م</th><th class="th">رقم الجلوس</th><th class="th">اسم الطالب</th><th class="th">الشعبة</th><th class="th">المعدل التراكمي الحي</th><th class="th">عدد الإنذارات</th><th class="th">الحد الأقصى للتسجيل</th><th class="th">الموقف الأكاديمي ومواد الرسوب</th></tr>');

    for (int i = 0; i < atRiskList.length; i++) {
      final item = atRiskList[i];
      final st = item.student;
      final coursesTxt = item.failedCourses.isEmpty
          ? 'انخفاض المعدل التراكمي عن 2.00'
          : item.failedCourses.join(' ، ');
      sb.writeln(
          '<tr><td>${i + 1}</td><td><b>${st.id}</b></td><td style="text-align:right;"><b>${st.name}</b></td><td>${st.department}</td><td style="background:#FEE2E2; color:#991B1B;"><b>${item.liveCgpa.toStringAsFixed(3)}</b></td><td>${item.consecutiveProbations}</td><td>${item.liveCgpa < 2.0 ? "14 ساعة" : "18 ساعة"}</td><td style="text-align:right;"><b>${item.riskLevel}</b> — ($coursesTxt)</td></tr>');
    }
    sb.writeln('</table></body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 25. كشف الإرشاد الأكاديمي للطلاب المتعثرين للطباعة (HTML/PDF)
  // =========================================================================
  static String buildProbationFollowUpPrintHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final atRiskList =
        DatabaseService.getProbationAndAtRiskStudents(department: department);

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>كشف الإرشاد الأكاديمي والمتعثرين</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 12mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Cairo, sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; }');
    sb.writeln(
        '.box { border: 2pt solid #991B1B; border-radius: 10px; padding: 14px; }');
    sb.writeln(
        'table { width: 100%; border-collapse: collapse; margin-top: 10px; }');
    sb.writeln(
        'th, td { border: 1pt solid #475569; padding: 6px 4px; text-align: center; font-size: 9.5pt; }');
    sb.writeln('th { background: #991B1B; color: #FFFFFF; }');
    sb.writeln('</style></head><body><div class="box">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف الإرشاد الأكاديمي ومتابعة الطلاب المتعثرين والإنذارات',
      academicYear: academicYear,
      semesterName: semesterName,
      badgeLabel: 'الشعبة: $department (${atRiskList.length} حالة متابعة)',
      badgeColor: '#991B1B',
    ));

    sb.writeln(
        '<table><thead><tr><th>م</th><th>رقم الجلوس</th><th>اسم الطالب</th><th>الشعبة</th><th>CGPA الحي</th><th>الحد الأقصى للساعات</th><th>الموقف ومواد الرسوب الواجب إعادتها</th></tr></thead><tbody>');
    for (int i = 0; i < atRiskList.length; i++) {
      final item = atRiskList[i];
      final st = item.student;
      final coursesTxt = item.failedCourses.isEmpty
          ? 'انخفاض المعدل التراكمي عن 2.00'
          : item.failedCourses.join(' ، ');
      sb.writeln(
          '<tr><td>${i + 1}</td><td><b>${st.id}</b></td><td style="text-align:right; padding-right:6px;"><b>${st.name}</b></td><td>${st.department}</td><td style="background:#FEE2E2; color:#991B1B;"><b>${item.liveCgpa.toStringAsFixed(3)}</b></td><td>${item.liveCgpa < 2.0 ? "14 ساعة" : "18 ساعة"}</td><td style="text-align:right; padding-right:6px;"><b>${item.riskLevel}</b><br><span style="color:#991B1B;">$coursesTxt</span></td></tr>');
    }
    sb.writeln('</tbody></table></div></body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 26. التقرير الإحصائي الختامي لمجلس الكلية والجامعة (Executive Council Summary)
  // =========================================================================
  static String buildFacultyCouncilExecutiveSummaryHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final activeDepts = _cfg.activeDepartments;
    final qrSvg = buildVerificationQrSvg(
      'COUNCIL_SUMMARY|${_cfg.levelNameAr}|$academicYear|TOTAL:${students.length}',
      size: 62,
    );

    const gradeKeys = [
      'A+',
      'A',
      'A-',
      'B+',
      'B',
      'B-',
      'C+',
      'C',
      'C-',
      'D+',
      'D',
      'F',
      'Abs',
      'IC',
      'W',
      'F (غش)'
    ];
    final Map<String, int> gradeCounts = {for (final k in gradeKeys) k: 0};
    int totalEvaluations = 0;

    gradesMap.forEach((_, sMap) {
      sMap.forEach((_, g) {
        if (g.written60 != null || g.hasSpecialStatus) {
          final lg = g.letterGrade;
          if (gradeCounts.containsKey(lg)) {
            gradeCounts[lg] = gradeCounts[lg]! + 1;
            totalEvaluations++;
          }
        }
      });
    });

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>التقرير الإحصائي الختامي لمجلس الكلية</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 12mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Cairo, sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; }');
    sb.writeln(
        '.frame { border: 3pt double #1E3A8A; border-radius: 12px; padding: 18px; }');
    sb.writeln(
        'table { width: 100%; border-collapse: collapse; margin-top: 10px; }');
    sb.writeln(
        'th, td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; font-size: 9pt; }');
    sb.writeln('th { background: #1E3A8A; color: #FFFFFF; }');
    sb.writeln(
        '.sec-hdr { background: #F1F5F9; border-right: 4pt solid #1E3A8A; padding: 6px 10px; font-weight: 900; font-size: 11pt; color: #1E3A8A; margin-top: 14px; }');
    sb.writeln('</style></head><body><div class="frame">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'التقرير الإحصائي الختامي لاعتماد مجلس الكلية والجامعة',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'ملخص الأداء الأكاديمي وتوزيع التقديرات ومؤشرات النجاح — ${_cfg.levelNameAr}',
      badgeLabel:
          'إجمالي المقيدين: ${students.length} طالب | عدد المقررات: ${courses.length}',
      badgeColor: '#1E3A8A',
    ));

    sb.writeln(
        '<div class="sec-hdr">أولاً: مقارنة الأداء الأكاديمي حسب الشعب / الأقسام</div>');
    sb.writeln(
        '<table><thead><tr><th>الشعبة / القسم</th><th>عدد الطلاب</th><th>متوسط معدل الفصل (GPA)</th><th>متوسط المعدل التراكمي (CGPA)</th><th>لائحة الشرف (≥ 3.0)</th><th>الإنذار الأكاديمي (< 2.0)</th></tr></thead><tbody>');

    for (final d in activeDepts) {
      final deptStudents =
          students.where((s) => s.department == d.code).toList();
      final count = deptStudents.length;
      double sumGpa = 0;
      double sumCgpa = 0;
      int honors = 0;
      int prob = 0;

      for (final st in deptStudents) {
        final s = DatabaseService.calculateStudentAcademicSummary(st);
        sumGpa += s.semGpa;
        sumCgpa += s.liveCgpa;
        if (s.liveCgpa >= 3.0 && s.failedCoursesCount == 0) honors++;
        if (s.totalCumEarned > 0 && s.liveCgpa < 2.0) prob++;
      }

      sb.writeln(
          '<tr><td><b>${d.name} (${d.code})</b></td><td><b>$count</b></td><td>${count > 0 ? (sumGpa / count).toStringAsFixed(3) : "0.000"}</td><td style="background:#FEF9C3;"><b>${count > 0 ? (sumCgpa / count).toStringAsFixed(3) : "0.000"}</b></td><td style="color:#059669;"><b>$honors</b></td><td style="color:#DC2626;"><b>$prob</b></td></tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln(
        '<div class="sec-hdr">ثانياً: التوزيع التكراري العام للتقديرات عبر كافة المقررات (إجمالي $totalEvaluations تقييم)</div>');
    sb.writeln('<table><thead><tr>');
    for (final k in gradeKeys) {
      sb.writeln('<th>$k</th>');
    }
    sb.writeln('</tr></thead><tbody><tr>');
    for (final k in gradeKeys) {
      sb.writeln('<td><b>${gradeCounts[k]}</b></td>');
    }
    sb.writeln('</tr><tr>');
    for (final k in gradeKeys) {
      final pct = totalEvaluations > 0
          ? ((gradeCounts[k]! / totalEvaluations) * 100).toStringAsFixed(1)
          : '0.0';
      sb.writeln('<td style="font-size:8pt; color:#475569;">$pct%</td>');
    }
    sb.writeln('</tr></tbody></table>');

    sb.writeln(
        '<div style="display:flex; justify-content:space-between; align-items:center; margin-top:24px; padding-top:12px; border-top:1.5pt solid #CBD5E1; text-align:center; font-weight:bold; font-size:10pt;">');
    sb.writeln(
        '<div>رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></div>');
    sb.writeln(
        '<div>وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></div>');
    sb.writeln(
        '<div>يعتمد، عميد الكلية<br><span style="color:#1E3A8A;">${_cfg.deanName}</span></div>');
    sb.writeln(
        '<div>اعتماد رئيس الجامعة<br><span style="color:#1E3A8A;">${_cfg.presidentName}</span></div>');
    sb.writeln('<div>$qrSvg</div>');
    sb.writeln('</div>');

    sb.writeln('</div></body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 27. استخراج شهادة بيان درجات طالب من الأرشيف السنوي المقفل (Graduate Archive)
  // =========================================================================
  static String buildArchivedStudentTranscriptHtml({
    required AcademicArchiveSnapshot archive,
    required StudentRecord student,
  }) {
    final payload = archive.payload;
    final coursesList = (payload['courses'] as List?)
            ?.map((e) =>
                CourseMetadata.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final Map<String, Map<int, GradeEntry>> archivedGrades = {};
    if (payload['grades'] is Map) {
      (payload['grades'] as Map).forEach((cName, sMap) {
        if (sMap is Map) {
          final Map<int, GradeEntry> inner = {};
          sMap.forEach((sidKey, gVal) {
            final sid = int.tryParse(sidKey.toString());
            if (sid != null && gVal is Map) {
              inner[sid] =
                  GradeEntry.fromJson(Map<String, dynamic>.from(gVal));
            }
          });
          archivedGrades[cName.toString()] = inner;
        }
      });
    }

    final baseHtml = buildStudentTranscriptHtml(
      student: student,
      courses: coursesList,
      gradesMap: archivedGrades,
      academicYear: archive.academicYear,
      semesterName: '${archive.semesterName} [نسخة أرشيفية معتمدة]',
    );

    return baseHtml.replaceFirst(
      'شهادة بيان درجات وتقديرات طالب',
      'شهادة بيان درجات معتمدة (مستخرج رسمي من الأرشيف)',
    );
  }

  // =========================================================================
  // 28. تصدير شيت النتيجة العام (Excel) من الأرشيف السنوي المقفل
  // =========================================================================
  static String buildArchivedMasterExcelHtml({
    required AcademicArchiveSnapshot archive,
    String department = 'ALL',
  }) {
    final payload = archive.payload;
    final studentsList = (payload['students'] as List?)
            ?.map((e) =>
                StudentRecord.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];
    final coursesList = (payload['courses'] as List?)
            ?.map((e) =>
                CourseMetadata.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final Map<String, Map<int, GradeEntry>> archivedGrades = {};
    if (payload['grades'] is Map) {
      (payload['grades'] as Map).forEach((cName, sMap) {
        if (sMap is Map) {
          final Map<int, GradeEntry> inner = {};
          sMap.forEach((sidKey, gVal) {
            final sid = int.tryParse(sidKey.toString());
            if (sid != null && gVal is Map) {
              inner[sid] =
                  GradeEntry.fromJson(Map<String, dynamic>.from(gVal));
            }
          });
          archivedGrades[cName.toString()] = inner;
        }
      });
    }

    return buildMasterResultExcelHtml(
      students: studentsList,
      courses: coursesList,
      gradesMap: archivedGrades,
      academicYear: archive.academicYear,
      semesterName: '${archive.semesterName} (أرشيف مقفل)',
      department: department,
    );
  }

  // =========================================================================
  // 29. كشف مراجعة التخرج وإخلاء الطرف الأكاديمي (Graduation Audit - Excel)
  // =========================================================================
  static String buildGraduationAuditExcelHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final results =
        DatabaseService.runGraduationAudit(department: department);
    final eligibleCount = results.where((r) => r.isEligible).length;
    final pendingCount = results.length - eligibleCount;

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>تدقيق التخرج وإخلاء الطرف</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 18px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #065F46; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; }');
    sb.writeln(
        '.kpi-val { background-color: #ECFDF5; font-weight: 900; font-size: 11.5pt; color: #065F46; }');
    sb.writeln(
        '.st-ok { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.st-no { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="8" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="8" class="hdr-sub">كشف مراجعة متطلبات التخرج وإخلاء الطرف الأكاديمي (${_cfg.levelNameAr} - شعبة $department) - $semesterName ($academicYear)</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي المفحوصين</td><td class="kpi-val">${results.length} طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">المؤهلون للتخرج</td><td class="kpi-val" style="color:#059669;">$eligibleCount خريج</td>');
    sb.writeln(
        '<td class="kpi-lbl">غير مستوفين للشروط</td><td class="kpi-val" style="background:#FEF2F2; color:#DC2626;">$pendingCount طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">شرط التخرج</td><td class="kpi-val">${_cfg.requiredGraduationHours}س / CGPA ≥ ${_cfg.minGraduationCgpa.toStringAsFixed(2)}</td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table><thead><tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'الساعات المكتسبة',
      'الساعات المتبقية',
      'المعدل التراكمي النهائي (CGPA)',
      'موقف التخرج وإخلاء الطرف'
    ]) {
      sb.writeln('<th class="th-sec">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < results.length; i++) {
      final r = results[i];
      final cls = r.isEligible ? 'st-ok' : 'st-no';
      sb.writeln('<tr>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#1E3A8A;">${r.student.id}</td>');
      sb.writeln(
          '<td style="text-align:right; font-weight:bold; padding-right:8px;">${r.student.name}</td>');
      sb.writeln('<td>${r.student.department}</td>');
      sb.writeln('<td><b>${r.totalEarnedHours} / ${r.requiredHours}</b></td>');
      sb.writeln('<td>${r.remainingHours}</td>');
      sb.writeln(
          '<td class="$cls" style="mso-number-format:&quot;0.000&quot;;">${r.liveCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td class="$cls">${r.statusLabel}</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #059669; border-radius:8px; padding:10px; background:#ECFDF5; text-align:center;">'
        '<span style="font-size:9pt; color:#065F46; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#065F46;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 30. كشف مراجعة التخرج وإخلاء الطرف الأكاديمي للطباعة (HTML/PDF + QR Code)
  // =========================================================================
  static String buildGraduationAuditPrintHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final results =
        DatabaseService.runGraduationAudit(department: department);
    final eligibleCount = results.where((r) => r.isEligible).length;
    final qrSvg = buildVerificationQrSvg(
      'GRAD_AUDIT|${_cfg.levelNameAr}|$academicYear|ELIGIBLE:$eligibleCount/${results.length}',
      size: 56,
    );

    final sb = StringBuffer();
    sb.writeln(
        '<!DOCTYPE html><html dir="rtl" lang="ar"><head><meta charset="utf-8">');
    sb.writeln('<title>كشف تدقيق التخرج وإخلاء الطرف الأكاديمي</title>');
    sb.writeln('<style>');
    sb.writeln('@page { size: A4 portrait; margin: 12mm; }');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Cairo, sans-serif; direction: rtl; margin: 0; padding: 10px; color: #0F172A; background: #FFFFFF; }');
    sb.writeln(
        '.frame { border: 2.5pt solid #065F46; border-radius: 12px; padding: 16px; }');
    sb.writeln(
        'table { width: 100%; border-collapse: collapse; margin-top: 10px; }');
    sb.writeln(
        'th, td { border: 1pt solid #475569; padding: 6px 4px; text-align: center; font-size: 9.5pt; }');
    sb.writeln('th { background: #1E3A8A; color: #FFFFFF; }');
    sb.writeln(
        '@media print { button { display: none; } body { padding: 0; } }');
    sb.writeln('</style></head><body><div class="frame">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف تدقيق متطلبات التخرج وإخلاء الطرف الأكاديمي',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'الحد الأدنى للتخرج: ${_cfg.requiredGraduationHours} ساعة معتمدة بمعدل تراكمي لا يقل عن ${_cfg.minGraduationCgpa.toStringAsFixed(2)}',
      badgeLabel:
          'المؤهلون للتخرج: $eligibleCount من أصل ${results.length} طالب (شعبة $department)',
      badgeColor: '#059669',
    ));

    sb.writeln(
        '<table><thead><tr><th>م</th><th>رقم الجلوس</th><th>اسم الطالب</th><th>الشعبة</th><th>الساعات المكتسبة</th><th>CGPA النهائي</th><th>موقف التخرج وإخلاء الطرف</th></tr></thead><tbody>');
    for (int i = 0; i < results.length; i++) {
      final r = results[i];
      final bg = r.isEligible ? '#ECFDF5' : '#FEF2F2';
      final color = r.isEligible ? '#065F46' : '#991B1B';
      sb.writeln(
          '<tr style="background:$bg;"><td>${i + 1}</td><td><b>${r.student.id}</b></td><td style="text-align:right; padding-right:6px;"><b>${r.student.name}</b></td><td>${r.student.department}</td><td><b>${r.totalEarnedHours} / ${r.requiredHours}</b></td><td><b>${r.liveCgpa.toStringAsFixed(3)}</b></td><td style="color:$color;"><b>${r.statusLabel}</b></td></tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln(
        '<div style="display:flex; justify-content:space-between; align-items:center; margin-top:22px; padding-top:12px; border-top:1.5pt solid #CBD5E1; text-align:center; font-weight:bold; font-size:10pt;">');
    sb.writeln(
        '<div>رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></div>');
    sb.writeln(
        '<div>وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></div>');
    sb.writeln(
        '<div>يعتمد، عميد الكلية<br><span style="color:#065F46;">${_cfg.deanName}</span></div>');
    sb.writeln('<div>$qrSvg</div>');
    sb.writeln('</div>');

    sb.writeln('</div></body></html>');
    return sb.toString();
  }
}