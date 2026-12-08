// lib/screens/courses_config_screen.dart
import 'package:flutter/material.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/report_service.dart';
import '../theme/premium_theme.dart';
import '../dialogs/control_dialogs.dart';
/// شاشة إعدادات المقررات الدراسية والفصول (إضافة، تعديل كامل التفاصيل، حذف، وفتح فصل جديد)
class CoursesConfigScreen extends StatefulWidget {
  final bool isDark;
  final List<CourseMetadata> courses;
  final List<StudentRecord> students;
  final VoidCallback onDatabaseChanged;

  const CoursesConfigScreen({
    super.key,
    required this.isDark,
    required this.courses,
    required this.students,
    required this.onDatabaseChanged,
  });

  @override
  State<CoursesConfigScreen> createState() => _CoursesConfigScreenState();
}

class _CoursesConfigScreenState extends State<CoursesConfigScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openCourseFormDialog({CourseMetadata? courseToEdit}) {
    final isNew = courseToEdit == null;
    final settings = DatabaseService.settings;
    final activeDepts = settings.activeDepartments;

    final nameCtrl =
        TextEditingController(text: isNew ? '' : courseToEdit.name);
    final codeCtrl = TextEditingController(
      text: isNew
          ? '${activeDepts.first.code} ${(settings.levelNumber * 100) + widget.courses.length + 1}'
          : courseToEdit.code,
    );
    final instructorCtrl = TextEditingController(
        text: isNew ? 'أ.د/ ' : courseToEdit.instructor);
    final examDateCtrl = TextEditingController(
        text: isNew ? '2026 / 01 / 15' : courseToEdit.examDate);

    int creditHours = isNew ? 3 : courseToEdit.creditHours.clamp(1, 6);
    String courseType = isNew ? 'CORE' : courseToEdit.courseType;
    final Set<String> selectedDepts = isNew
        ? activeDepts.map((d) => d.code).toSet()
        : courseToEdit.departments.toSet();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PremiumColors.csBlue.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isNew ? Icons.library_add_rounded : Icons.edit_note_rounded,
                    color: PremiumColors.csBlue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  isNew
                      ? 'إضافة مقرر دراسي جديد'
                      : 'تعديل تفاصيل المقرر: ${courseToEdit.name}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            content: SizedBox(
              width: 580,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'اسم المقرر الدراسي *',
                              hintText: 'مثال: Software Engineering',
                              prefixIcon: Icon(Icons.menu_book_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: codeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'كود المقرر *',
                              hintText: 'مثال: CS 315',
                              prefixIcon: Icon(Icons.tag_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: instructorCtrl,
                            decoration: const InputDecoration(
                              labelText: 'أستاذ / دكتور المادة *',
                              hintText: 'مثال: أ.د/ محمد أحمد',
                              prefixIcon: Icon(Icons.person_pin_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: examDateCtrl,
                            decoration: const InputDecoration(
                              labelText: 'تاريخ الامتحان',
                              hintText: '2026 / 01 / 15',
                              prefixIcon: Icon(Icons.calendar_today_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: creditHours,
                            decoration: const InputDecoration(
                              labelText: 'عدد الساعات المعتمدة',
                              prefixIcon: Icon(Icons.schedule_rounded),
                            ),
                            items: [1, 2, 3, 4, 5, 6]
                                .map((h) => DropdownMenuItem(
                                      value: h,
                                      child: Text('$h ساعات معتمدة'),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => creditHours = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: courseType,
                            decoration: const InputDecoration(
                              labelText: 'تصنيف / نوع المقرر',
                              prefixIcon: Icon(Icons.category_rounded),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'CORE',
                                child: Text('مقرر أساسي (إجباري)'),
                              ),
                              DropdownMenuItem(
                                value: 'ELECTIVE',
                                child: Text('مقرر اختياري'),
                              ),
                              DropdownMenuItem(
                                value: 'GENERAL',
                                child: Text('متطلب عام (P/F خارج المعدل)'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => courseType = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    if (settings.hasSpecialization) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'الشعب / الأقسام المطروح لها المقرر:',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: activeDepts.map((dept) {
                          final isSelected = selectedDepts.contains(dept.code);
                          return FilterChip(
                            label: Text('${dept.name} (${dept.code})'),
                            selected: isSelected,
                            selectedColor:
                                Color(dept.colorValue).withOpacity(0.22),
                            onSelected: (val) {
                              setModalState(() {
                                if (val) {
                                  selectedDepts.add(dept.code);
                                } else if (selectedDepts.length > 1) {
                                  selectedDepts.remove(dept.code);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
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
                  final cleanName = nameCtrl.text.trim();
                  final cleanCode = codeCtrl.text.trim();
                  if (cleanName.isEmpty || cleanCode.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('يرجى إدخال اسم المقرر وكود المقرر.'),
                        backgroundColor: PremiumColors.dangerRuby,
                      ),
                    );
                    return;
                  }

                  final deptsList = settings.hasSpecialization
                      ? (selectedDepts.isEmpty
                          ? [activeDepts.first.code]
                          : selectedDepts.toList())
                      : ['GENERAL'];

                  final updatedCourse = CourseMetadata(
                    id: isNew
                        ? 'crs_${DateTime.now().millisecondsSinceEpoch}'
                        : courseToEdit.id,
                    name: cleanName,
                    code: cleanCode,
                    creditHours: creditHours,
                    instructor: instructorCtrl.text.trim().isEmpty
                        ? 'هيئة التدريس'
                        : instructorCtrl.text.trim(),
                    examDate: examDateCtrl.text.trim().isEmpty
                        ? '2026 / 01 / 15'
                        : examDateCtrl.text.trim(),
                    courseType: courseType,
                    isGeneralRequirement: courseType == 'GENERAL',
                    departments: deptsList,
                  );

                  if (isNew) {
                    DatabaseService.addCourse(updatedCourse);
                  } else {
                    DatabaseService.updateCourse(updatedCourse);
                  }

                  widget.onDatabaseChanged();
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(isNew
                          ? '✅ تم إضافة مقرر [$cleanName] بنجاح!'
                          : '✅ تم حفظ تعديلات مقرر [$cleanName] بنجاح!'),
                      backgroundColor: PremiumColors.successEmerald,
                    ),
                  );
                },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: Text(isNew ? 'إضافة المقرر' : 'حفظ التعديلات'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openEditCurrentTermDialog() {
    final yearCtrl =
        TextEditingController(text: DatabaseService.academicYear);
    const semesters = [
      'الفصل الدراسي الأول (الخريف)',
      'الفصل الدراسي الثاني (الربيع)',
      'الفصل الدراسي الصيفي (Summer)',
    ];
    String currentSem = semesters.contains(DatabaseService.semesterName)
        ? DatabaseService.semesterName
        : semesters.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.edit_calendar_rounded,
                  color: PremiumColors.goldBright, size: 25),
              SizedBox(width: 10),
              Text('تحديد العام الجامعي والفصل الدراسي الحالي',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'سيتم اعتماد العام الجامعي والفصل الدراسي المحددين هنا في ترويسة كافة التقارير والشهادات دون المساس بالدرجات المرصودة.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: yearCtrl,
                  decoration: const InputDecoration(
                    labelText: 'العام الجامعي *',
                    hintText: 'مثال: 2025/2026 أو 2026/2027',
                    prefixIcon: Icon(Icons.calendar_today_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: currentSem,
                  decoration: const InputDecoration(
                    labelText: 'الفصل الدراسي',
                    prefixIcon: Icon(Icons.date_range_rounded),
                  ),
                  items: semesters
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => currentSem = v);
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
                final y = yearCtrl.text.trim();
                if (y.isEmpty) return;
                DatabaseService.updateAcademicTerm(
                  newAcademicYear: y,
                  newSemesterName: currentSem,
                );
                widget.onDatabaseChanged();
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        '📅 تم تحديث العام الجامعي إلى [$y — $currentSem] بنجاح!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('حفظ العام الجامعي'),
            ),
          ],
        ),
      ),
    ).whenComplete(() => yearCtrl.dispose());
  }

  void _openRolloverSemesterDialog() {
    final yearCtrl =
        TextEditingController(text: DatabaseService.academicYear);
    String selectedSem =
        DatabaseService.semesterName.contains('الأول')
            ? 'الفصل الدراسي الثاني (الربيع)'
            : 'الفصل الدراسي الأول (الخريف)';
    bool carryForward = true;
    bool autoArchive = true;
    bool clearOldCourses = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.auto_mode_rounded,
                  color: PremiumColors.csBlue, size: 26),
              SizedBox(width: 10),
              Text('فتح فصل دراسي جديد وترحيل المعدلات',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
            ],
          ),
          content: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.shade700),
                  ),
                  child: const Text(
                    '💡 نصيحة: يُفضّل أرشفة الفصل الحالي من زر "الأرشيف السنوي" في الشريط العلوي قبل بدء فصل دراسي جديد.',
                    style:
                        TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: yearCtrl,
                  decoration: const InputDecoration(
                    labelText: 'العام الجامعي الجديد',
                    hintText: 'مثال: 2025/2026 أو 2026/2027',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedSem,
                  decoration:
                      const InputDecoration(labelText: 'الفصل الدراسي الجديد'),
                  items: const [
                    DropdownMenuItem(
                      value: 'الفصل الدراسي الأول (الخريف)',
                      child: Text('الفصل الدراسي الأول (الخريف)'),
                    ),
                    DropdownMenuItem(
                      value: 'الفصل الدراسي الثاني (الربيع)',
                      child: Text('الفصل الدراسي الثاني (الربيع)'),
                    ),
                    DropdownMenuItem(
                      value: 'الفصل الدراسي الصيفي (Summer)',
                      child: Text('الفصل الدراسي الصيفي (Summer)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedSem = v);
                  },
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: autoArchive,
                  activeColor: PremiumColors.goldBright,
                  title: const Text(
                    'أرشفة الفصل الحالي تلقائياً قبل تصفير بياناته للترم الجديد',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  subtitle: const Text(
                    'يحفظ كافة بيانات ودرجات ومقررات الترم الحالي في الأرشيف السنوي المقفل للرجوع إليه في أي وقت، ثم يفتح الترم الجديد نظيفاً.',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  onChanged: (v) => setModalState(() => autoArchive = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: clearOldCourses,
                  activeColor: PremiumColors.itAmber,
                  title: const Text(
                    'إزالة مقررات الترم السابق وبدء مقررات الترم الجديد نظيفة',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  subtitle: const Text(
                    'تظل مقررات الترم السابق محفوظة بالكامل داخل الأرشيف السنوي.',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  onChanged: (v) => setModalState(() => clearOldCourses = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: carryForward,
                  activeColor: PremiumColors.successEmerald,
                  title: const Text(
                    'ترحيل الساعات المكتسبة والمعدل التراكمي (CGPA)',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  subtitle: const Text(
                    'يُحدّث الساعات المكتسبة والمعدل التراكمي لكل طالب تلقائياً ويُصفر درجات الفصل الجديد.',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  onChanged: (v) => setModalState(() => carryForward = v),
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
              onPressed: () {
                DatabaseService.rolloverToNewSemester(
                  newAcademicYear: yearCtrl.text.trim().isEmpty
                      ? DatabaseService.academicYear
                      : yearCtrl.text.trim(),
                  newSemesterName: selectedSem,
                  carryForwardGpa: carryForward,
                  autoArchivePreviousTerm: autoArchive,
                  clearPreviousCourses: clearOldCourses,
                );
                widget.onDatabaseChanged();
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        '🔄 تمت أرشفة الفصل السابق وفتح [$selectedSem - ${yearCtrl.text.trim()}] بنجاح!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('تأكيد الأرشفة وفتح الفصل الجديد'),
            ),
          ],
        ),
      ),
    );
  }

  /// نافذة تأكيد حذف المقرر الدراسي وإزالته من جداول تسجيل الطلاب
  void _confirmDeleteCourse(CourseMetadata course) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: PremiumColors.dangerRuby, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'تأكيد حذف المقرر: ${course.name} (${course.code})',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ],
        ),
        content: const Text(
          'سيتم حذف هذا المقرر وجميع درجاته المرصودة وإزالته من جداول تسجيل الطلاب.\nهل أنت متأكد من المتابعة؟',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.dangerRuby),
            onPressed: () {
              DatabaseService.deleteCourse(course.name);
              widget.onDatabaseChanged();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('🗑️ تم حذف مقرر [${course.name}] بنجاح.'),
                  backgroundColor: PremiumColors.dangerRuby,
                ),
              );
            },
            icon: const Icon(Icons.delete_forever_rounded, size: 18),
            label: const Text('تأكيد الحذف'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = !DatabaseService.isResultLocked &&
        DatabaseService.activeRole.canEditStructure;

    final filteredCourses = widget.courses.where((c) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          c.code.toLowerCase().contains(q) ||
          c.instructor.toLowerCase().contains(q);
    }).toList();

    final totalHours =
        widget.courses.fold<int>(0, (sum, c) => sum + c.creditHours);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // شريط العنوان والأزرار الرئيسية
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'إدارة المقررات والفصول (${DatabaseService.semesterName} — ${DatabaseService.academicYear})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 15.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'إجمالي المقررات المطروحة: ${widget.courses.length} مقرر | إجمالي الساعات المعتمدة: $totalHours ساعة',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 240,
                      height: 38,
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'بحث باسم المقرر أو الدكتور...',
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 17),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon:
                                      const Icon(Icons.close_rounded, size: 15),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                        ),
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: canEdit ? () => _openCourseFormDialog() : null,
                      icon: const Icon(Icons.library_add_rounded, size: 18),
                      label: const Text('إضافة مقرر جديد'),
                      style: FilledButton.styleFrom(
                        backgroundColor: PremiumColors.successEmerald,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () {
                        final safeYear =
                            DatabaseService.academicYear.replaceAll('/', '_');
                        final html = ReportService.buildCoursesCatalogExcelHtml(
                          courses: widget.courses,
                          students: widget.students,
                          academicYear: DatabaseService.academicYear,
                          semesterName: DatabaseService.semesterName,
                          department: 'ALL',
                        );
                        ReportService.downloadDocument(
                          content: html,
                          fileName:
                              'دليل_المقررات_الشامل_وشيتات_الطلابALL_$safeYear.xls',
                          mimeType: 'application/vnd.ms-excel',
                        );
                      },
                      icon: const Icon(Icons.table_view_rounded, size: 18),
                      label: const Text('دليل المقررات وشيتات الطلاب (Excel)'),
                      style: FilledButton.styleFrom(
                        backgroundColor: PremiumColors.isTeal,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: canEdit ? _openEditCurrentTermDialog : null,
                      icon: const Icon(Icons.edit_calendar_rounded, size: 17),
                      label: const Text('تعديل العام / الفصل'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: canEdit ? _openRolloverSemesterDialog : null,
                      icon: const Icon(Icons.auto_mode_rounded, size: 18),
                      label: const Text('فتح فصل دراسي جديد'),
                      style: FilledButton.styleFrom(
                        backgroundColor: PremiumColors.royalNavy,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const Divider(height: 20),

            if (filteredCourses.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.menu_book_outlined,
                          size: 52, color: Colors.grey),
                      const SizedBox(height: 10),
                      const Text(
                        'لا توجد مقررات مطابقة لعبارة البحث أو لم تُضف مقررات بعد.',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 12),
                      if (canEdit)
                        FilledButton.icon(
                          onPressed: () => _openCourseFormDialog(),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('إضافة أول مقرر الآن'),
                        ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: filteredCourses.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final c = filteredCourses[idx];
                    final enrolledCount = widget.students
                        .where((s) => s.enrolledCourses.contains(c.name))
                        .length;

                    final Color typeColor = c.isGeneralRequirement
                        ? Colors.blueGrey
                        : (c.courseType == 'ELECTIVE'
                            ? PremiumColors.itAmber
                            : PremiumColors.csBlue);

                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF0B1324).withOpacity(0.75)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: widget.isDark
                              ? PremiumColors.darkBorder
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: typeColor.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: typeColor.withOpacity(0.5)),
                            ),
                            child: Text(
                              c.code,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12.5,
                                color: typeColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        c.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: typeColor.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        c.courseTypeLabel,
                                        style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                            color: typeColor),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 14,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      '👨‍🏫 دكتور المادة: ${c.instructor}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      '⏱️ الساعات: ${c.creditHours} س',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.grey),
                                    ),
                                    Text(
                                      '📅 الامتحان: ${c.examDate}',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.grey),
                                    ),
                                    Text(
                                      '🎓 الشعب: ${c.departments.join(" + ")}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: PremiumColors.isTeal,
                                          fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      '👥 المقيدون: $enrolledCount طالب',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: PremiumColors.goldBright,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () {
                              final html =
                                  ReportService.buildSingleCourseRosterExcel(
                                course: c,
                                allStudents: widget.students,
                                academicYear: DatabaseService.academicYear,
                                semesterName: DatabaseService.semesterName,
                              );
                              ReportService.downloadDocument(
                                content: html,
                                fileName: 'كشف_طلاب_${c.code}.xls',
                                mimeType: 'application/vnd.ms-excel',
                              );
                            },
                            icon: const Icon(Icons.grid_on_rounded, size: 15),
                            label: const Text('تنزيل كشف الطلاب',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          const SizedBox(width: 6),
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  PremiumColors.isTeal.withOpacity(0.16),
                              foregroundColor: PremiumColors.isTeal,
                            ),
                            onPressed: canEdit
                                ? () => showCourseRosterImportDialog(
                                      context: context,
                                      course: c,
                                      allStudents: widget.students,
                                      onImported: widget.onDatabaseChanged,
                                    )
                                : null,
                            icon: const Icon(Icons.group_add_rounded, size: 16),
                            label: const Text('رفع / إضافة طلاب للمقرر',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            onPressed: canEdit
                                ? () => _openCourseFormDialog(courseToEdit: c)
                                : null,
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: const Text('تعديل التفاصيل',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'حذف المقرر',
                            icon: const Icon(Icons.delete_outline_rounded,
                                color: PremiumColors.dangerRuby),
                            onPressed:
                                canEdit ? () => _confirmDeleteCourse(c) : null,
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
    );
  }
}