// lib/screens/reports_center_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/report_service.dart';
import '../services/supabase_service.dart';
import '../theme/premium_theme.dart';
import '../widgets/control_ui_widgets.dart';

/// مركز التقارير والشهادات الرسمية الكامل (14 تقرير معتمد + Excel + Word + PDF)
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
  final VoidCallback? onGradesImported;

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
    this.onGradesImported,
  });

  @override
  State<ReportsCenterScreen> createState() => _ReportsCenterScreenState();
}

class _ReportsCenterScreenState extends State<ReportsCenterScreen> {
  final TextEditingController _academicYearController =
      TextEditingController(text: DatabaseService.academicYear);

  int _selectedCommitteeNumber = 0;
  int _selectedStudentId = 0;
  bool _publicSheetIncludeNames = true;
  bool _restartSequencePerCommittee = false;

  String get _activeAcademicYear {
    final val = _academicYearController.text.trim();
    return val.isEmpty ? DatabaseService.academicYear : val;
  }

  @override
  void didUpdateWidget(covariant ReportsCenterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_academicYearController.text.trim() != DatabaseService.academicYear) {
      _academicYearController.text = DatabaseService.academicYear;
    }
  }

  @override
  void dispose() {
    _academicYearController.dispose();
    super.dispose();
  }

  void _openImportFinalSheet100Dialog() {
    final textCtrl = TextEditingController();
    int previewCount = 0;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PremiumColors.goldBright.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.upload_file_rounded,
                    color: PremiumColors.goldBright, size: 25),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'استلام وتخزين كشف رصد الدرجات النهائي (100) — ${_activeCourse.name}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اختر ملف Excel الخاص بكشف رصد الدرجات النهائي (100) بعد تعبئة عمودي (أعمال السنة 40) و(التحريري 60) وحفظه، أو الصق الصفوف من Excel مباشرة:',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: PremiumColors.csBlue,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () async {
                          final content =
                              await ReportService.pickFileContent();
                          if (content != null && content.isNotEmpty) {
                            textCtrl.text = content;
                            final parsed =
                                ReportService.parseGradesFromText(content);
                            setModalState(() => previewCount = parsed.length);
                          }
                        },
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
                        label: const Text('اختيار ملف Excel (.xls / .csv)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        final html = ReportService.buildFinalGradingSheetHtml(
                          course: _activeCourse,
                          enrolledStudents: _activeCourseStudents,
                          courseGrades: DatabaseService.getGradesForCourse(
                              _activeCourse.name),
                          academicYear: _activeAcademicYear,
                          semesterName: DatabaseService.semesterName,
                          departmentFilter: widget.selectedDepartmentFilter,
                        );
                        ReportService.downloadDocument(
                          content: ReportService.wrapForExcelXls(html,
                              sheetName: 'شيت الرصد 100'),
                          fileName:
                              'شيت_الدرجات_النهائي_${_activeCourse.code}.xls',
                          mimeType: 'application/vnd.ms-excel',
                        );
                      },
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('تنزيل الشيت للتعبئة'),
                    ),
                  ],
                ),
                if (previewCount > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: PremiumColors.successEmerald.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PremiumColors.successEmerald),
                    ),
                    child: Text(
                      '✅ تم التعرف بنجاح على درجات ($previewCount) طالب وجاهزة للحفظ والربط بكافة التقارير.',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: PremiumColors.successEmerald,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: textCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: 'أو الصق صفوف الجدول من Excel هنا (Ctrl + V)...',
                  ),
                  onChanged: (v) {
                    final parsed = ReportService.parseGradesFromText(v);
                    setModalState(() => previewCount = parsed.length);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: PremiumColors.successEmerald),
              onPressed: () {
                final parsed =
                    ReportService.parseGradesFromText(textCtrl.text);
                if (parsed.isNotEmpty) {
                  DatabaseService.saveBatchGrades(
                    courseName: _activeCourse.name,
                    newGrades: parsed,
                  );
                  if (SupabaseService.isConnected) {
                    SupabaseService.pushActiveControlState();
                  }
                  widget.onGradesImported?.call();
                  setState(() {});
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '✅ تم استلام وحفظ درجات (${parsed.length}) طالب في مقرر [${_activeCourse.name}] وربطها بكافة التقارير والشهادات!'),
                      backgroundColor: PremiumColors.successEmerald,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.save_rounded, size: 18),
              label: const Text('حفظ الدرجات في السيستم'),
            ),
          ],
        ),
      ),
    ).whenComplete(() => textCtrl.dispose());
  }

  void _openVariableCommitteesDialog(List<StudentRecord> enrolledStudents) {
    final existingHalls = DatabaseService.settings.examHalls;
    final List<
        ({
          String id,
          TextEditingController nameCtrl,
          TextEditingController capCtrl,
          TextEditingController buildingCtrl,
          String supervisorName,
          bool restartFromOne,
        })> rows = existingHalls.isNotEmpty
        ? existingHalls
            .map((h) => (
                  id: h.id,
                  nameCtrl: TextEditingController(text: h.name),
                  capCtrl: TextEditingController(text: h.capacity.toString()),
                  buildingCtrl: TextEditingController(text: h.building),
                  supervisorName: h.supervisorName,
                  restartFromOne: h.restartSequenceFromOne,
                ))
            .toList()
        : [
            (
              id: 'hall_1',
              nameCtrl: TextEditingController(text: 'لجنة رقم (1)'),
              capCtrl: TextEditingController(text: '25'),
              buildingCtrl: TextEditingController(text: 'مبنى الكلية الرئيسي'),
              supervisorName: 'هيئة الإشراف والملاحظة',
              restartFromOne: true,
            ),
          ];

    int calcTotalCapacity() {
      int sum = 0;
      for (final r in rows) {
        final v = int.tryParse(r.capCtrl.text.trim()) ?? 0;
        sum += v < 0 ? 0 : v;
      }
      return sum;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final totalStudents = enrolledStudents.length;
          final totalCap = calcTotalCapacity();
          final diff = totalStudents - totalCap;

          // حساب المعاينة الفعلية لكل صف في القائمة
          int runningCursor = 0;
          final List<({int count, int startSeq, int endSeq})> previews = [];
          for (final r in rows) {
            final cap = (int.tryParse(r.capCtrl.text.trim()) ?? 0).clamp(0, 9999);
            if (runningCursor >= totalStudents || cap == 0) {
              previews.add((count: 0, startSeq: 0, endSeq: 0));
            } else {
              final end = (runningCursor + cap > totalStudents)
                  ? totalStudents
                  : runningCursor + cap;
              final count = end - runningCursor;
              previews.add((
                count: count,
                startSeq: r.restartFromOne ? 1 : (runningCursor + 1),
                endSeq: r.restartFromOne ? count : end,
              ));
              runningCursor = end;
            }
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PremiumColors.csBlue.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.meeting_room_rounded,
                      color: PremiumColors.csBlue, size: 26),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'توزيع اللجان المخصص (تحديد اسم وسعة كل لجنة على حدة)',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15.5),
                      ),
                      Text(
                        'يمكنك إعطاء كل لجنة اسماً مختلفاً وعدد طلاب مختلفاً حسب سعة القاعات والمدرجات الفعلية',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 840,
              height: 500,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // شريط مؤشرات المطابقة الحية
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: widget.isDark
                          ? const Color(0xFF0B1324)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: diff == 0
                            ? PremiumColors.successEmerald
                            : (diff > 0
                                ? PremiumColors.goldBright
                                : PremiumColors.csBlue),
                      ),
                    ),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'طلاب المقرر (${_activeCourse.code}): $totalStudents طالب',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 13),
                        ),
                        Text(
                          'مجموع سعات اللجان: $totalCap مقعد',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: PremiumColors.csBlue),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (diff == 0
                                    ? PremiumColors.successEmerald
                                    : (diff > 0
                                        ? PremiumColors.goldBright
                                        : PremiumColors.csBlue))
                                .withOpacity(0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            diff == 0
                                ? '✅ التوزيع مطابق لعدد الطلاب 100%'
                                : (diff > 0
                                    ? '⚠️ متبقي $diff طالب لم يُسكّنوا بعد'
                                    : 'ℹ️ يوجد ${diff.abs()} مقعد إضافي'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: diff == 0
                                  ? PremiumColors.successEmerald
                                  : (diff > 0
                                      ? PremiumColors.goldBright
                                      : PremiumColors.csBlue),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // أزرار التحكم السريع
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.successEmerald),
                        onPressed: () {
                          final nextCap = diff > 0 ? diff : 20;
                          setModalState(() {
                            rows.add((
                              id: 'hall_${DateTime.now().millisecondsSinceEpoch}_${rows.length}',
                              nameCtrl: TextEditingController(
                                  text: 'لجنة رقم (${rows.length + 1})'),
                              capCtrl:
                                  TextEditingController(text: '$nextCap'),
                              buildingCtrl: TextEditingController(
                                  text: 'مبنى الكلية الرئيسي'),
                              supervisorName: 'هيئة الإشراف والملاحظة',
                              restartFromOne: _restartSequencePerCommittee,
                            ));
                          });
                        },
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('إضافة لجنة جديدة'),
                      ),
                      FilterChip(
                        avatar: Icon(
                          _restartSequencePerCommittee
                              ? Icons.looks_one_rounded
                              : Icons.format_list_numbered_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _restartSequencePerCommittee
                              ? 'ترقيم الكل: يبدأ من 1 في كل لجنة'
                              : 'ترقيم الكل: يكمل متسلسلاً',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                        selected: _restartSequencePerCommittee,
                        onSelected: (v) {
                          setModalState(() {
                            _restartSequencePerCommittee = v;
                            for (int i = 0; i < rows.length; i++) {
                              rows[i] = (
                                id: rows[i].id,
                                nameCtrl: rows[i].nameCtrl,
                                capCtrl: rows[i].capCtrl,
                                buildingCtrl: rows[i].buildingCtrl,
                                supervisorName: rows[i].supervisorName,
                                restartFromOne: v,
                              );
                            }
                          });
                        },
                      ),
                      if (diff > 0 && rows.isNotEmpty)
                        FilledButton.tonalIcon(
                          onPressed: () {
                            setModalState(() {
                              final lastCap = int.tryParse(
                                      rows.last.capCtrl.text.trim()) ??
                                  0;
                              rows.last.capCtrl.text = '${lastCap + diff}';
                            });
                          },
                          icon: const Icon(Icons.auto_fix_high_rounded,
                              size: 17),
                          label: Text(
                              'تسكين الـ ($diff) طالب المتبقين في اللجنة الأخيرة'),
                        ),
                      if (rows.isNotEmpty && totalStudents > 0)
                        OutlinedButton.icon(
                          onPressed: () {
                            setModalState(() {
                              final base = totalStudents ~/ rows.length;
                              final rem = totalStudents % rows.length;
                              for (int i = 0; i < rows.length; i++) {
                                rows[i].capCtrl.text =
                                    '${base + (i < rem ? 1 : 0)}';
                              }
                            });
                          },
                          icon: const Icon(Icons.balance_rounded, size: 16),
                          label: const Text('تقسيم بالتساوي على اللجان'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // قائمة اللجان القابلة للتعديل
                  Expanded(
                    child: ListView.separated(
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final r = rows[idx];
                        final pv = previews[idx];

                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: widget.isDark
                                ? const Color(0xFF152238)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: widget.isDark
                                  ? PremiumColors.darkBorder
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          child: Row(
                            children: [
                              // رقم اللجنة وأزرار الترتيب
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  InkWell(
                                    onTap: idx > 0
                                        ? () => setModalState(() {
                                              final temp = rows[idx - 1];
                                              rows[idx - 1] = rows[idx];
                                              rows[idx] = temp;
                                            })
                                        : null,
                                    child: Icon(Icons.keyboard_arrow_up_rounded,
                                        size: 18,
                                        color: idx > 0
                                            ? PremiumColors.csBlue
                                            : Colors.grey.withOpacity(0.3)),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: PremiumColors.csBlue
                                          .withOpacity(0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '#${idx + 1}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 12,
                                          color: PremiumColors.csBlue),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: idx < rows.length - 1
                                        ? () => setModalState(() {
                                              final temp = rows[idx + 1];
                                              rows[idx + 1] = rows[idx];
                                              rows[idx] = temp;
                                            })
                                        : null,
                                    child: Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 18,
                                        color: idx < rows.length - 1
                                            ? PremiumColors.csBlue
                                            : Colors.grey.withOpacity(0.3)),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 10),

                              // اسم اللجنة
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: r.nameCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'اسم اللجنة / القاعة *',
                                    hintText: 'مثال: مدرج (1) / لجنة الدمج',
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // عدد الطلاب (سعة اللجنة)
                              SizedBox(
                                width: 115,
                                child: TextField(
                                  controller: r.capCtrl,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly
                                  ],
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5),
                                  decoration: const InputDecoration(
                                    labelText: 'عدد الطلاب *',
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 8),
                                  ),
                                  onChanged: (_) => setModalState(() {}),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // المقر / المبنى
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: r.buildingCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'المقر / المبنى',
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // اختيار بداية الترقيم لهذه اللجنة (يبدأ من 1 أم يكمل)
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  setModalState(() {
                                    rows[idx] = (
                                      id: r.id,
                                      nameCtrl: r.nameCtrl,
                                      capCtrl: r.capCtrl,
                                      buildingCtrl: r.buildingCtrl,
                                      supervisorName: r.supervisorName,
                                      restartFromOne: !r.restartFromOne,
                                    );
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: (r.restartFromOne
                                            ? PremiumColors.goldBright
                                            : PremiumColors.csBlue)
                                        .withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: r.restartFromOne
                                          ? PremiumColors.goldBright
                                          : PremiumColors.csBlue,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        r.restartFromOne
                                            ? 'يبدأ م من 1'
                                            : 'يكمل المسلسل',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                          color: r.restartFromOne
                                              ? PremiumColors.goldBright
                                              : PremiumColors.csBlue,
                                        ),
                                      ),
                                      const Text(
                                        '(اضغط للتبديل)',
                                        style: TextStyle(
                                            fontSize: 9, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // المعاينة الفعلية لنطاق الطلاب
                              Container(
                                width: 135,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: (pv.count > 0
                                          ? PremiumColors.isTeal
                                          : Colors.grey)
                                      .withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      'الفعلي: ${pv.count} طالب',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11.5,
                                        color: pv.count > 0
                                            ? PremiumColors.isTeal
                                            : Colors.grey,
                                      ),
                                    ),
                                    Text(
                                      pv.count > 0
                                          ? '(من م ${pv.startSeq} إلى ${pv.endSeq})'
                                          : '(احتياطي)',
                                      style: const TextStyle(
                                          fontSize: 10, color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),

                              IconButton(
                                tooltip: 'حذف هذه اللجنة',
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: PremiumColors.dangerRuby),
                                onPressed: rows.length > 1
                                    ? () {
                                        setModalState(() {
                                          final removed = rows.removeAt(idx);
                                          removed.nameCtrl.dispose();
                                          removed.capCtrl.dispose();
                                          removed.buildingCtrl.dispose();
                                        });
                                      }
                                    : null,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: PremiumColors.royalNavy),
                onPressed: () async {
                  final List<ExamHallConfig> updatedList = [];
                  for (int i = 0; i < rows.length; i++) {
                    final r = rows[i];
                    final cleanName = r.nameCtrl.text.trim().isEmpty
                        ? 'لجنة رقم (${i + 1})'
                        : r.nameCtrl.text.trim();
                    final cap = int.tryParse(r.capCtrl.text.trim()) ?? 20;
                    updatedList.add(
                      ExamHallConfig(
                        id: r.id,
                        name: cleanName,
                        capacity: cap < 1 ? 1 : cap,
                        building: r.buildingCtrl.text.trim(),
                        supervisorName: r.supervisorName,
                        restartSequenceFromOne: r.restartFromOne,
                      ),
                    );
                  }
                  await DatabaseService.updateExamHalls(updatedList);
                  if (!mounted) return;
                  setState(() {
                    _selectedCommitteeNumber = 0;
                  });
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '🏫 تم حفظ وتطبيق توزيع (${updatedList.length}) لجنة بسعات وأسماء مخصصة بنجاح!'),
                      backgroundColor: PremiumColors.successEmerald,
                    ),
                  );
                },
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: const Text('حفظ وتطبيق توزيع اللجان'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() {
      for (final r in rows) {
        r.nameCtrl.dispose();
        r.capCtrl.dispose();
        r.buildingCtrl.dispose();
      }
    });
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
    final configuredCommittees = DatabaseService.settings.examHalls;
    final slices = ReportService.computeCommitteeSlices(
      students: enrolled,
      committees: configuredCommittees,
    );
    final totalComm = slices.length;
    final validComm =
        _selectedCommitteeNumber <= totalComm ? _selectedCommitteeNumber : 0;

    final studentChoices = widget.filteredStudents.isNotEmpty
        ? widget.filteredStudents
        : widget.allStudents;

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
                  const Text('العام الجامعي:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 110,
                    height: 36,
                    child: TextField(
                      controller: _academicYearController,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                      ),
                      decoration: InputDecoration(
                        hintText: '2026/2027',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onChanged: (val) {
                        if (val.trim().isNotEmpty) {
                          DatabaseService.updateAcademicTerm(
                            newAcademicYear: val.trim(),
                            newSemesterName: DatabaseService.semesterName,
                          );
                        }
                        setState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.tonalIcon(
                    onPressed: () => _openVariableCommitteesDialog(enrolled),
                    icon: const Icon(Icons.meeting_room_rounded, size: 17),
                    label: Text(
                      'توزيع اللجان ($totalComm لجان — سعات وأسماء مخصصة)',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(width: 10),
                  DropdownButton<int>(
                    value: validComm,
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(
                          'كل اللجان ($totalComm لجان — ${enrolled.length} طالب)',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      for (final sl in slices)
                        DropdownMenuItem(
                          value: sl.committeeNumber,
                          child: Text(
                            '${sl.committeeNumber}. ${sl.name} (${sl.students.length} طالب)',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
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
                  FilterChip(
                    label: Text(
                      _restartSequencePerCommittee
                          ? 'مسلسل اللجان: يبدأ من 1'
                          : 'مسلسل اللجان: متسلسل متصل',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: _restartSequencePerCommittee,
                    onSelected: (v) =>
                        setState(() => _restartSequencePerCommittee = v),
                  ),
                  const SizedBox(width: 10),
                  FilterChip(
                    label: Text(
                      _publicSheetIncludeNames
                          ? 'إعلان النتيجة: بالأسماء'
                          : 'إعلان النتيجة: أرقام الجلوس فقط',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: _publicSheetIncludeNames,
                    onSelected: (v) =>
                        setState(() => _publicSheetIncludeNames = v),
                  ),
                  const SizedBox(width: 10),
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
            childAspectRatio: 1.42,
            children: [
              // 1. كشف حضور وانصراف اللجان
              ControlReportActionCard(
                title: '1. كشف حضور وانصراف اللجان',
                subtitle:
                    'توزيع مخصص ($totalComm لجان): ${slices.map((s) => "${s.name} [${s.students.length}]").join(" • ")}.',
                icon: Icons.fact_check_rounded,
                accentColor: PremiumColors.csBlue,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildAttendanceCommitteeHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committeeIndex: validComm,
                    committees: configuredCommittees,
                    restartSequencePerCommittee: _restartSequencePerCommittee,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildAttendanceCommitteeHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committeeIndex: validComm,
                    committees: configuredCommittees,
                    restartSequencePerCommittee: _restartSequencePerCommittee,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'كشف_حضور_${_activeCourse.code}.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildAttendanceCommitteeHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committeeIndex: validComm,
                    committees: configuredCommittees,
                    restartSequencePerCommittee: _restartSequencePerCommittee,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'كشف حضور اللجان'),
                    fileName: 'كشف_حضور_${_activeCourse.code}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 2. بيان رصد أعمال السنة (40)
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
                    academicYear: _activeAcademicYear,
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
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'اعمال_السنة_${_activeCourse.code}.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildCoursework40Html(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    courseGrades: courseGrades,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'أعمال السنة 40'),
                    fileName: 'اعمال_السنة_${_activeCourse.code}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 3. كشف رصد الدرجات النهائي (100)
              Stack(
                children: [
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
                        academicYear: _activeAcademicYear,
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
                        academicYear: _activeAcademicYear,
                        semesterName: DatabaseService.semesterName,
                        departmentFilter: widget.selectedDepartmentFilter,
                      );
                      ReportService.downloadDocument(
                        content: html,
                        fileName:
                            'شيت_الدرجات_النهائي_${_activeCourse.code}.doc',
                        mimeType: 'application/msword',
                      );
                    },
                    onDownloadExcel: () {
                      final html = ReportService.buildFinalGradingSheetHtml(
                        course: _activeCourse,
                        enrolledStudents: enrolled,
                        courseGrades: courseGrades,
                        academicYear: _activeAcademicYear,
                        semesterName: DatabaseService.semesterName,
                        departmentFilter: widget.selectedDepartmentFilter,
                      );
                      ReportService.downloadDocument(
                        content: ReportService.wrapForExcelXls(html,
                            sheetName: 'شيت الرصد 100'),
                        fileName:
                            'شيت_الدرجات_النهائي_${_activeCourse.code}.xls',
                        mimeType: 'application/vnd.ms-excel',
                      );
                    },
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            PremiumColors.goldBright.withOpacity(0.18),
                        foregroundColor: PremiumColors.goldBright,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                      ),
                      onPressed: (!DatabaseService.isResultLocked &&
                              DatabaseService.activeRole.canEditGrades)
                          ? _openImportFinalSheet100Dialog
                          : null,
                      icon: const Icon(Icons.upload_rounded, size: 14),
                      label: const Text('استلام بعد الملء',
                          style: TextStyle(
                              fontSize: 10.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),

              // 4. بطاقات أرقام الجلوس (QR Code)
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
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committees: configuredCommittees,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildDeskSeatingSlipsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committees: configuredCommittees,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'بطاقات_أرقام_جلوس.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildDeskSeatingSlipsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    committees: configuredCommittees,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'بطاقات أرقام الجلوس'),
                    fileName: 'بطاقات_أرقام_جلوس.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 5. بيان درجات الطالب الفردي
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
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildStudentTranscriptHtml(
                    student: _activeStudent,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'بيان_درجات_${_activeStudent.id}.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildStudentTranscriptHtml(
                    student: _activeStudent,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'بيان درجات طالب'),
                    fileName: 'بيان_درجات_${_activeStudent.id}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 6. جميع شهادات الطلاب دفعة واحدة
              ControlReportActionCard(
                title: '6. جميع شهادات الطلاب دفعة واحدة',
                subtitle:
                    'توليد شهادات بيان الدرجات لكافة طلاب الشعبة (${widget.filteredStudents.length} طالب).',
                icon: Icons.collections_bookmark_rounded,
                accentColor: const Color(0xFF0284C7),
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildAllStudentsTranscriptsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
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
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'جميع_شهادات_الطلاب.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildAllStudentsTranscriptsHtml(
                    students: widget.filteredStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'شهادات طلاب الدفعة'),
                    fileName: 'جميع_شهادات_الطلاب.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 7. كشف أوائل الدفعة ولوحة الشرف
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
                    academicYear: _activeAcademicYear,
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
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'أوائل_الدفعة_${widget.selectedDepartmentFilter}.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildTopStudentsExcelHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'أوائل الدفعة'),
                    fileName:
                        'أوائل_الدفعة_${widget.selectedDepartmentFilter}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 8. تقرير الجودة والاعتماد للمقررات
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
                    academicYear: _activeAcademicYear,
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
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'تقرير_جودة_المقررات.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildCourseQualityAuditExcelHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'تقرير جودة المقررات'),
                    fileName: 'تقرير_جودة_المقررات.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 9. كشف إعلان النتيجة الرسمي للطلاب
              ControlReportActionCard(
                title: _publicSheetIncludeNames
                    ? '9. كشف إعلان النتيجة (بالأسماء)'
                    : '9. كشف إعلان النتيجة (أرقام الجلوس)',
                subtitle:
                    'كشف لوحة إعلانات الكلية الرسمي بالتقديرات والمعدلات.',
                icon: Icons.campaign_rounded,
                accentColor: const Color(0xFF7C3AED),
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildPublicAnnouncementHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    showStudentNames: _publicSheetIncludeNames,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildPublicAnnouncementHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    showStudentNames: _publicSheetIncludeNames,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'إعلان_النتيجة_${widget.selectedDepartmentFilter}.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildPublicAnnouncementHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    departmentFilter: widget.selectedDepartmentFilter,
                    showStudentNames: _publicSheetIncludeNames,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'إعلان النتيجة'),
                    fileName:
                        'إعلان_النتيجة_${widget.selectedDepartmentFilter}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 10. كشف الإرشاد الأكاديمي والمتعثرين
              ControlReportActionCard(
                title: '10. كشف الإرشاد الأكاديمي والمتعثرين',
                subtitle:
                    'حصر حالات الإنذار الأكاديمي والحد الأقصى للساعات ومواد الرسوب.',
                icon: Icons.support_agent_rounded,
                accentColor: PremiumColors.dangerRuby,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildProbationFollowUpPrintHtml(
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildProbationFollowUpPrintHtml(
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'كشف_الارشاد_الاكاديمي_والمتعثرين.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildProbationFollowUpPrintHtml(
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'الإرشاد الأكاديمي'),
                    fileName: 'كشف_الارشاد_الاكاديمي_والمتعثرين.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 11. التقرير الختامي لمجلس الكلية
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
                    academicYear: _activeAcademicYear,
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
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'التقرير_الختامي_لمجلس_الكلية.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html =
                      ReportService.buildFacultyCouncilExecutiveSummaryHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'ملخص مجلس الكلية'),
                    fileName: 'التقرير_الختامي_لمجلس_الكلية.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 12. دليل المقررات وشيتات الطلاب
              ControlReportActionCard(
                title: '12. دليل المقررات وشيتات الطلاب',
                subtitle:
                    'خريطة المقررات الدراسية المعتمدة وأعداد الطلاب المقيدين بكل مقرر.',
                icon: Icons.table_view_rounded,
                accentColor: PremiumColors.isTeal,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildCoursesCatalogPdfStyledHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final safeYear = _activeAcademicYear.replaceAll('/', '_');
                  final html = ReportService.buildCoursesCatalogPdfStyledHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'دليل_المقررات_${widget.selectedDepartmentFilter}_$safeYear.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final safeYear = _activeAcademicYear.replaceAll('/', '_');
                  final html = ReportService.buildCoursesCatalogPdfStyledHtml(
                    courses: widget.courses,
                    students: widget.allStudents,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'دليل المقررات'),
                    fileName:
                        'دليل_المقررات_${widget.selectedDepartmentFilter}_$safeYear.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 13. كشف تدقيق التخرج وإخلاء الطرف
              ControlReportActionCard(
                title: '13. كشف تدقيق التخرج وإخلاء الطرف',
                subtitle:
                    'مراجعة استيفاء ساعات التخرج (${DatabaseService.settings.requiredGraduationHours}س) والمعدل التراكمي للخريجين.',
                icon: Icons.school_rounded,
                accentColor: PremiumColors.successEmerald,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildGraduationAuditPrintHtml(
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildGraduationAuditPrintHtml(
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'كشف_تدقيق_التخرج_${widget.selectedDepartmentFilter}.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: () {
                  final html = ReportService.buildGraduationAuditPrintHtml(
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: ReportService.wrapForExcelXls(html,
                        sheetName: 'تدقيق التخرج'),
                    fileName:
                        'كشف_تدقيق_التخرج_${widget.selectedDepartmentFilter}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),

              // 14. شيت النتيجة النهائي الشامل (Master Result Sheet)
              ControlReportActionCard(
                title: '14. شيت النتيجة النهائي الشامل',
                subtitle:
                    'شيت النتيجة المجمع لكافة المقررات والأعمدة التفصيلية والـ GPA و CGPA.',
                icon: Icons.table_chart_rounded,
                accentColor: PremiumColors.academicGold,
                isDark: widget.isDark,
                onPrintPreview: () {
                  final html = ReportService.buildMasterResultExcelHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildMasterResultExcelHtml(
                    students: widget.allStudents,
                    courses: widget.courses,
                    gradesMap: widget.gradesMap,
                    academicYear: _activeAcademicYear,
                    semesterName: DatabaseService.semesterName,
                    department: widget.selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'شيت_النتيجة_النهائي_${widget.selectedDepartmentFilter}.doc',
                    mimeType: 'application/msword',
                  );
                },
                onDownloadExcel: widget.onExportMasterExcel,
              ),
            ],
          ),
        ),
      ],
    );
  }
}