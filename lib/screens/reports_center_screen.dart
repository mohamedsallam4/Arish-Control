// lib/screens/reports_center_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/report_service.dart';
import '../theme/premium_theme.dart';
import '../widgets/control_ui_widgets.dart';

/// مركز التقارير والشهادات الرسمية الكامل (13 تقرير معتمد + Excel + Word + PDF)
class ReportsCenterScreen extends StatefulWidget {
  final bool isDark;
  final List<CourseMetadata> courses;
  final List<StudentRecord> allStudents;
  final List<StudentRecord> filteredStudents;
  final Map<String, Map<int, GradeEntry>> gradesMap;
  final String selectedCourseName;
  final String selectedDepartmentFilter;
  final ValueChanged<String> onCourseChanged;
  final VoidCallback onExportMasterExcel;
  final VoidCallback onOpenArchiveDialog;

  const ReportsCenterScreen({
    super.key,
    required this.isDark,
    required this.courses,
    required this.allStudents,
    required this.filteredStudents,
    required this.gradesMap,
    required this.selectedCourseName,
    required this.selectedDepartmentFilter,
    required this.onCourseChanged,
    required this.onExportMasterExcel,
    required this.onOpenArchiveDialog,
  });

  @override
  State<ReportsCenterScreen> createState() => _ReportsCenterScreenState();
}

class _ReportsCenterScreenState extends State<ReportsCenterScreen> {
  final TextEditingController _committeeCapacityController =
      TextEditingController(text: '20');
  final TextEditingController _committeeNameController =
      TextEditingController();

  int _selectedCommitteeNumber = 0;
  int _selectedStudentId = 0;
  bool _publicSheetIncludeNames = true;

  int get _parsedCommitteeCapacity {
    final val = int.tryParse(_committeeCapacityController.text.trim()) ?? 20;
    return val < 1 ? 1 : val;
  }

  @override
  void dispose() {
    _committeeCapacityController.dispose();
    _committeeNameController.dispose();
    super.dispose();
  }

  CourseMetadata get _activeCourse => widget.courses.firstWhere(
        (c) => c.name == widget.selectedCourseName,
        orElse: () => widget.courses.isNotEmpty
            ? widget.courses.first
            : CourseMetadata(
                id: 'default',
                name: 'لا توجد مقررات',
                code: 'GEN',
                creditHours: 3,
                instructor: '',
                departments: [],
              ),
      );

  List<StudentRecord> get _activeCourseStudents {
    if (widget.courses.isEmpty) return [];
    return widget.filteredStudents
        .where((s) => s.enrolledCourses.contains(_activeCourse.name))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  StudentRecord get _activeStudent {
    final list = widget.filteredStudents.isNotEmpty
        ? widget.filteredStudents
        : widget.allStudents;
    if (list.isEmpty) {
      return StudentRecord(
        id: 0,
        name: 'لا يوجد طلاب',
        department: 'CS',
        status: 'مستجد',
        levelLabel: '',
        previousEarnedHours: 0,
        previousCgpa: 0,
        registeredHours: 0,
        enrolledCourses: [],
      );
    }
    return list.firstWhere(
      (s) => s.id == _selectedStudentId,
      orElse: () => list.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final enrolled = _activeCourseStudents;
    final courseGrades =
        DatabaseService.getGradesForCourse(_activeCourse.name);
    final capacity = _parsedCommitteeCapacity;
    final totalComm =
        enrolled.isEmpty ? 1 : ((enrolled.length - 1) ~/ capacity) + 1;
    final validComm =
        _selectedCommitteeNumber <= totalComm ? _selectedCommitteeNumber : 0;

    final studentChoices = widget.filteredStudents.isNotEmpty
        ? widget.filteredStudents
        : widget.allStudents;

    final customCommName = _committeeNameController.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text('المقرر:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 6),
                  if (widget.courses.isNotEmpty)
                    DropdownButton<String>(
                      value: widget.courses
                              .any((c) => c.name == widget.selectedCourseName)
                          ? widget.selectedCourseName
                          : widget.courses.first.name,
                      items: widget.courses
                          .map((c) => DropdownMenuItem(
                                value: c.name,
                                child: Text('${c.code} - ${c.name}',
                                    style: const TextStyle(fontSize: 12.5)),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedCommitteeNumber = 0);
                          widget.onCourseChanged(val);
                        }
                      },
                    ),
                  const SizedBox(width: 14),
                  const Text('عدد طلاب اللجنة:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 82,
                    height: 36,
                    child: TextField(
                      controller: _committeeCapacityController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        hintText: '20',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onChanged: (_) {
                        setState(() {
                          _selectedCommitteeNumber = 0;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text('اسم اللجنة:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 190,
                    height: 36,
                    child: TextField(
                      controller: _committeeNameController,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      decoration: InputDecoration(
                        hintText: 'مثال: مدرج 1 / لجنة الدمج',
                        hintStyle: const TextStyle(fontSize: 11.5),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  DropdownButton<int>(
                    value: validComm,
                    items: [
                      DropdownMenuItem(
                          value: 0, child: Text('كل اللجان ($totalComm)')),
                      for (int i = 1; i <= totalComm; i++)
                        DropdownMenuItem(value: i, child: Text('لجنة رقم $i')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _selectedCommitteeNumber = v);
                      }
                    },
                  ),
                  const SizedBox(width: 14),
                  if (studentChoices.isNotEmpty) ...[
                    const Text('طالب الشهادة:',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 6),
                    DropdownButton<int>(
                      value: studentChoices
                              .any((s) => s.id == _selectedStudentId)
                          ? _selectedStudentId
                          : studentChoices.first.id,
                      items: studentChoices
                          .map((s) => DropdownMenuItem(
                                value: s.id,
                                child: Text('[${s.id}] ${s.name}',
                                    style: const TextStyle(fontSize: 12)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedStudentId = v);
                      },
                    ),
                    const SizedBox(width: 14),
                  ],
                  FilledButton.icon(
                    onPressed: widget.onExportMasterExcel,
                    icon: const Icon(Icons.grid_on_rounded, size: 16),
                    label: const Text('شيت النتيجة العام (Excel)'),
                    style: FilledButton.styleFrom(
                        backgroundColor: PremiumColors.academicGold),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: widget.onOpenArchiveDialog,
                    icon: const Icon(Icons.inventory_2_rounded, size: 16),
                    label: const Text('الأرشيف السنوي'),
                    style: FilledButton.styleFrom(
                        backgroundColor: PremiumColors.royalNavy),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.count(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.48,
            children: [
              ControlReportActionCard(
                title: '1. كشف حضور وانصراف اللجان',
                subtitle: customCommName.isNotEmpty
                    ? '$customCommName ($totalComm لجان × $capacity طالب).'
                    : 'طباعة كشوف التوقيعات ($totalComm لجان × $capacity طالب).',
                icon: Icons.fact_check_rounded,
                accentColor: PremiumColors.csBlue,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildAttendanceCommitteeHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committeeSize: capacity,
                    committeeIndex: validComm,
                    customCommitteeName: customCommName,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildAttendanceCommitteeHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committeeSize: capacity,
                    committeeIndex: validComm,
                    customCommitteeName: customCommName,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'كشف_حضور_${_activeCourse.code}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              ControlReportActionCard(
                title: '2. بيان رصد أعمال السنة (40)',
                subtitle: 'نموذج أستاذ المادة التفصيلي لأعمال السنة (40 درجة).',
                icon: Icons.assignment_turned_in_rounded,
                accentColor: PremiumColors.isTeal,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildCoursework40Html(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    courseGrades: courseGrades,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildCoursework40Html(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    courseGrades: courseGrades,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'اعمال_السنة_${_activeCourse.code}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              ControlReportActionCard(
                title: '3. كشف رصد الدرجات النهائي (100)',
                subtitle: 'شيت الرصد النهائي شامل الرأفة ونسب النجاح.',
                icon: Icons.workspace_premium_rounded,
                accentColor: PremiumColors.goldBright,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildFinalGradingSheetHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    courseGrades: courseGrades,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildFinalGradingSheetHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    courseGrades: courseGrades,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'شيت_الدرجات_النهائي_${_activeCourse.code}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              ControlReportActionCard(
                title: '4. بطاقات أرقام الجلوس (QR Code)',
                subtitle: '4 بطاقات لكل صفحة A4 مع مقر القاعة ورمز التحقق.',
                icon: Icons.badge_rounded,
                accentColor: Colors.deepPurple,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildDeskSeatingSlipsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildDeskSeatingSlipsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'بطاقات_أرقام_جلوس.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              ControlReportActionCard(
                title: '5. بيان درجات الطالب الفردي',
                subtitle:
                    'شهادة تقديرات رسمية بـ QR Code للطالب [${_activeStudent.id}].',
                icon: Icons.person_pin_rounded,
                accentColor: PremiumColors.successEmerald,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildStudentTranscriptHtml(
                    student: _activeStudent,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildStudentTranscriptHtml(
                    student: _activeStudent,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'بيان_درجات_${_activeStudent.id}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              ControlReportActionCard(
                title: '6. جميع شهادات الطلاب دفعة واحدة',
                subtitle:
                    'طباعة وتوليد شهادات بيان الدرجات لكافة طلاب الشعبة (${widget.filteredStudents.length} طالب).',
                icon: Icons.collections_bookmark_rounded,
                accentColor: const Color(0xFF0284C7),
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildAllStudentsTranscriptsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildAllStudentsTranscriptsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'جميع_شهادات_الطلاب.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              ControlReportActionCard(
                title: '7. كشف أوائل الدفعة ولوحة الشرف',
                subtitle:
                    'ترتيب الأوائل حسب المعدل التراكمي CGPA مع مرشحي مرتبة الشرف.',
                icon: Icons.emoji_events_rounded,
                accentColor: PremiumColors.academicGold,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildTopStudentsExcelHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildTopStudentsExcelHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'أوائل_الدفعة_${widget.selectedDepartmentFilter}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),
              ControlReportActionCard(
                title: '8. تقرير الجودة والاعتماد للمقررات',
                subtitle:
                    'قياس نسب النجاح ومتوسط أعمال السنة والتحريري ومؤشر جودة الامتحان.',
                icon: Icons.analytics_rounded,
                accentColor: const Color(0xFF0F766E),
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildCourseQualityAuditExcelHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildCourseQualityAuditExcelHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'تقرير_جودة_المقررات.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),
              ControlReportActionCard(
                title: _publicSheetIncludeNames
                    ? '9. كشف إعلان النتيجة (بالأسماء)'
                    : '9. كشف إعلان النتيجة (أرقام الجلوس)',
                subtitle:
                    'كشف لوحة إعلانات الكلية الأفقي (اضغط Excel لتبديل إظهار الأسماء).',
                icon: Icons.campaign_rounded,
                accentColor: const Color(0xFF7C3AED),
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildPublicAnnouncementHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    showStudentNames: _publicSheetIncludeNames,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  setState(() =>
                      _publicSheetIncludeNames = !_publicSheetIncludeNames);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(_publicSheetIncludeNames
                          ? 'تم ضبط كشف الإعلان على: إظهار الأسماء وأرقام الجلوس'
                          : 'تم ضبط كشف الإعلان على: أرقام الجلوس فقط للخصوصية'),
                    ),
                  );
                },
              ),
              ControlReportActionCard(
                title: '10. كشف الإرشاد الأكاديمي والمتعثرين',
                subtitle:
                    'حصر حالات الإنذار الأكاديمي والحد الأقصى للساعات ومواد الرسوب.',
                icon: Icons.support_agent_rounded,
                accentColor: PremiumColors.dangerRuby,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildProbationFollowUpPrintHtml(
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildProbationFollowUpExcelHtml(
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'كشف_الارشاد_الاكاديمي_والمتعثرين.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),
              ControlReportActionCard(
                title: '11. التقرير الختامي لمجلس الكلية',
                subtitle:
                    'ملخص تنفيذي شامل توزيع التقديرات ومقارنة الشعب بختم QR Code.',
                icon: Icons.account_balance_wallet_rounded,
                accentColor: PremiumColors.royalNavy,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html =
                      ReportService.buildFacultyCouncilExecutiveSummaryHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html =
                      ReportService.buildFacultyCouncilExecutiveSummaryHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'التقرير_الختامي_لمجلس_الكلية.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              ControlReportActionCard(
                title: '12. دليل المقررات وشيتات الطلاب',
                subtitle:
                    'ملف Excel متعدد الشيتات (دليل عام + شيت مستقل لكل مقرر بطلابه).',
                icon: Icons.table_view_rounded,
                accentColor: PremiumColors.isTeal,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildCoursesCatalogExcelHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final safeYear =
                      DatabaseService.academicYear.replaceAll('/', '_');
                  final html = ReportService.buildCoursesCatalogExcelHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'دليل_المقررات_الشامل_وشيتات_الطلاب${widget.selectedDepartmentFilter}_$safeYear.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),
              ControlReportActionCard(
                title: '13. كشف تدقيق التخرج وإخلاء الطرف',
                subtitle:
                    'مراجعة استيفاء ساعات التخرج (${DatabaseService.settings.requiredGraduationHours}س) والمعدل التراكمي للخريجين.',
                icon: Icons.school_rounded,
                accentColor: PremiumColors.successEmerald,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildGraduationAuditPrintHtml(
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildGraduationAuditExcelHtml(
                    academicYear: DatabaseService.academicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'كشف_تدقيق_التخرج_${widget.selectedDepartmentFilter}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}