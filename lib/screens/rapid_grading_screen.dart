// lib/screens/rapid_grading_screen.dart
import 'package:flutter/material.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../theme/premium_theme.dart';
import '../widgets/rapid_grade_cell.dart';

enum GradingFilterMode {
  all,
  ungraded,
  failed,
  absent,
  mercy,
}

/// شاشة الرصد الذكي السريع بنمط الجداول (Spreadsheet-Style Rapid Grading)
class RapidGradingScreen extends StatefulWidget {
  final bool isDark;
  final List<CourseMetadata> courses;
  final String selectedCourseName;
  final String selectedDepartmentFilter;
  final List<StudentRecord> allCourseStudents;
  final int totalAllStudentsCount;
  final ValueChanged<String> onCourseChanged;
  final ValueChanged<String> onDepartmentFilterChanged;
  final VoidCallback onDataMutated;
  final VoidCallback onOpenMercyDialog;
  final VoidCallback onOpenSecretNumbersDialog;
  final VoidCallback onDownloadTemplateCsv;
  final VoidCallback onOpenSmartImportDialog;
  final VoidCallback onOpenUnlockDialog;

  const RapidGradingScreen({
    super.key,
    required this.isDark,
    required this.courses,
    required this.selectedCourseName,
    required this.selectedDepartmentFilter,
    required this.allCourseStudents,
    required this.totalAllStudentsCount,
    required this.onCourseChanged,
    required this.onDepartmentFilterChanged,
    required this.onDataMutated,
    required this.onOpenMercyDialog,
    required this.onOpenSecretNumbersDialog,
    required this.onDownloadTemplateCsv,
    required this.onOpenSmartImportDialog,
    required this.onOpenUnlockDialog,
  });

  @override
  State<RapidGradingScreen> createState() => _RapidGradingScreenState();
}

class _RapidGradingScreenState extends State<RapidGradingScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  GradingFilterMode _filterMode = GradingFilterMode.all;
  bool _directCourseworkMode = false;

  final Map<String, List<FocusNode>> _rowFocusNodes = {};
  final Map<String, List<TextEditingController>> _rowControllers = {};
  final Map<int, ValueNotifier<int>> _rowRevisionNotifiers = {};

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

  @override
  void initState() {
    super.initState();
    _syncDirectModeWithCourseGrades();
  }

  @override
  void didUpdateWidget(covariant RapidGradingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCourseName != widget.selectedCourseName ||
        oldWidget.allCourseStudents.length != widget.allCourseStudents.length) {
      _syncDirectModeWithCourseGrades();
    }
  }

  void _syncDirectModeWithCourseGrades() {
    final grades = DatabaseService.getGradesForCourse(_activeCourse.name);
    final hasDirect40 = grades.values.any((g) =>
        g.directCoursework40 != null &&
        g.attendance5 == null &&
        g.practical10 == null &&
        g.midterm15 == null &&
        g.oral10 == null);
    if (hasDirect40 && !_directCourseworkMode) {
      _directCourseworkMode = true;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _disposeAllCellControllers();
    super.dispose();
  }

  void _disposeAllCellControllers() {
    for (final nodes in _rowFocusNodes.values) {
      for (final n in nodes) {
        n.dispose();
      }
    }
    _rowFocusNodes.clear();

    for (final ctrls in _rowControllers.values) {
      for (final c in ctrls) {
        c.dispose();
      }
    }
    _rowControllers.clear();

    for (final notifier in _rowRevisionNotifiers.values) {
      notifier.dispose();
    }
    _rowRevisionNotifiers.clear();
  }

  String _cellKey(String courseName, int studentId) =>
      '${courseName}_$studentId';

  List<FocusNode> _getFocusNodesForStudent(String courseName, int studentId) {
    final k = _cellKey(courseName, studentId);
    return _rowFocusNodes.putIfAbsent(
      k,
      () => List.generate(6, (_) => FocusNode()),
    );
  }

  List<TextEditingController> _getControllersForStudent(
      String courseName, int studentId, GradeEntry g) {
    final k = _cellKey(courseName, studentId);
    final nodes = _getFocusNodesForStudent(courseName, studentId);
    final existing = _rowControllers[k];
    if (existing != null) {
      if (!nodes[0].hasFocus) existing[0].text = _fmtNum(g.attendance5);
      if (!nodes[1].hasFocus) existing[1].text = _fmtNum(g.practical10);
      if (!nodes[2].hasFocus) existing[2].text = _fmtNum(g.midterm15);
      if (!nodes[3].hasFocus) existing[3].text = _fmtNum(g.oral10);
      if (!nodes[4].hasFocus) existing[4].text = _fmtNum(g.written60);
      if (!nodes[5].hasFocus) {
        existing[5].text =
            g.hasCoursework ? _fmtNum(g.courseworkTotal40) : '';
      }
      return existing;
    }

    final created = [
      TextEditingController(text: _fmtNum(g.attendance5)),
      TextEditingController(text: _fmtNum(g.practical10)),
      TextEditingController(text: _fmtNum(g.midterm15)),
      TextEditingController(text: _fmtNum(g.oral10)),
      TextEditingController(text: _fmtNum(g.written60)),
      TextEditingController(
          text: g.hasCoursework ? _fmtNum(g.courseworkTotal40) : ''),
    ];
    _rowControllers[k] = created;
    return created;
  }

  String _fmtNum(double? val) {
    if (val == null) return '';
    if (val == val.roundToDouble()) return val.toInt().toString();
    return val.toString();
  }

  ValueNotifier<int> _getRowNotifier(int studentId) {
    return _rowRevisionNotifiers.putIfAbsent(
        studentId, () => ValueNotifier<int>(0));
  }

  List<StudentRecord> _applySearchAndFilter(
    List<StudentRecord> students,
    Map<int, GradeEntry> courseGrades,
  ) {
    return students.where((st) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchId = st.id.toString().contains(q);
        final matchName = st.name.toLowerCase().contains(q);
        if (!matchId && !matchName) return false;
      }

      final g = courseGrades[st.id];
      switch (_filterMode) {
        case GradingFilterMode.all:
          return true;
        case GradingFilterMode.ungraded:
          return g == null || (!g.hasSpecialStatus && g.written60 == null);
        case GradingFilterMode.failed:
          return g != null &&
              !g.isExemptFromGpa &&
              !g.isAbsent &&
              (g.isCheating || (g.written60 != null && g.gradePoints == 0));
        case GradingFilterMode.absent:
          return g != null && g.hasSpecialStatus;
        case GradingFilterMode.mercy:
          return g != null && (g.hasGraceMarks || g.writtenGraceApplied);
      }
    }).toList();
  }

  void _navigateGrid(
    List<StudentRecord> visibleStudents,
    int rowIdx,
    int colIdx,
  ) {
    if (visibleStudents.isEmpty) return;
    int targetRow = rowIdx;
    int targetCol = colIdx;

    if (_directCourseworkMode) {
      if (targetCol != 5 && targetCol != 4) {
        targetCol = 5;
      }
      if (targetRow >= visibleStudents.length) {
        targetRow = 0;
        targetCol = (targetCol == 5) ? 4 : 5;
      } else if (targetRow < 0) {
        targetRow = visibleStudents.length - 1;
      }
    } else {
      if (targetCol >= 5) {
        targetCol = 0;
        targetRow += 1;
      } else if (targetCol < 0) {
        targetCol = 4;
        targetRow -= 1;
      }

      if (targetRow >= visibleStudents.length) {
        targetRow = 0;
        targetCol = (targetCol + 1) % 5;
      } else if (targetRow < 0) {
        targetRow = visibleStudents.length - 1;
      }
    }

    final targetStudent = visibleStudents[targetRow];
    final nodes =
        _getFocusNodesForStudent(_activeCourse.name, targetStudent.id);
    nodes[targetCol].requestFocus();
  }

  void _handleBulkFillAttendance(List<StudentRecord> targetStudents) {
    if (targetStudents.isEmpty) return;
    final ids = targetStudents.map((s) => s.id).toList();
    final updatedCount = DatabaseService.bulkFillAttendanceForCourse(
      courseName: _activeCourse.name,
      attendanceMark: 5.0,
      targetStudentIds: ids,
    );

    if (updatedCount > 0) {
      final courseGrades =
          DatabaseService.getGradesForCourse(_activeCourse.name);
      for (final st in targetStudents) {
        final g = courseGrades[st.id];
        if (g != null && !g.hasSpecialStatus) {
          final ctrls =
              _getControllersForStudent(_activeCourse.name, st.id, g);
          ctrls[0].text = '5';
          _getRowNotifier(st.id).value++;
        }
      }
      widget.onDataMutated();
      setState(() {});

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '⚡ تم رصد درجة الحضور الكاملة (5/5) لعدد ($updatedCount) طالب حاضر بنجاح!'),
          backgroundColor: PremiumColors.successEmerald,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final enrolled = widget.allCourseStudents;
    final courseGrades =
        DatabaseService.getGradesForCourse(_activeCourse.name);
    final isCourseAvailableInDept = widget.selectedDepartmentFilter == 'ALL' ||
        _activeCourse.departments.contains(widget.selectedDepartmentFilter);
    final isLocked = DatabaseService.isResultLocked ||
        !DatabaseService.activeRole.canEditGrades;
    final role = DatabaseService.activeRole;

    int ungradedCount = 0;
    int failedCount = 0;
    int specialCount = 0;
    int mercyCount = 0;
    for (final st in enrolled) {
      final g = courseGrades[st.id];
      if (g == null || (!g.hasSpecialStatus && g.written60 == null)) {
        ungradedCount++;
      }
      if (g != null &&
          !g.isExemptFromGpa &&
          !g.isAbsent &&
          (g.isCheating || (g.written60 != null && g.gradePoints == 0))) {
        failedCount++;
      }
      if (g != null && g.hasSpecialStatus) specialCount++;
      if (g != null && (g.hasGraceMarks || g.writtenGraceApplied)) mercyCount++;
    }

    final visibleStudents = _applySearchAndFilter(enrolled, courseGrades);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isLocked)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      PremiumColors.dangerRuby.withOpacity(0.18),
                      PremiumColors.dangerRuby.withOpacity(0.06),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: PremiumColors.dangerRuby, width: 1.5),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_rounded,
                        color: PremiumColors.dangerRuby, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        DatabaseService.isResultLocked
                            ? '🔒 النتيجة مشمعة ومعتمدة رسمياً — خانات الرصد للقراءة والطباعة فقط.'
                            : '👁️ وضع المراجعة والتدقيق — حسابك بصلاحية قراءة فقط.',
                        style: const TextStyle(
                          color: PremiumColors.dangerRuby,
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    if (DatabaseService.isResultLocked &&
                        role.canLockOrUnlock)
                      TextButton.icon(
                        onPressed: widget.onOpenUnlockDialog,
                        icon: const Icon(Icons.key_rounded, size: 16),
                        label: const Text('فك التشميع',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.bold)),
                        style: TextButton.styleFrom(
                            foregroundColor: PremiumColors.dangerRuby),
                      ),
                  ],
                ),
              ),

            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'المقرر الجاري رصده:',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                            const SizedBox(width: 10),
                            if (widget.courses.isNotEmpty)
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 320),
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  value: widget.courses.any((c) =>
                                          c.name == widget.selectedCourseName)
                                      ? widget.selectedCourseName
                                      : widget.courses.first.name,
                                  items: widget.courses
                                      .map((c) => DropdownMenuItem(
                                            value: c.name,
                                            child: Text(
                                              '${c.name} (${c.departments.join("+")}) [${c.courseTypeLabel}]',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 12.5),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() {
                                        _searchCtrl.clear();
                                        _searchQuery = '';
                                        _filterMode = GradingFilterMode.all;
                                      });
                                      widget.onCourseChanged(val);
                                    }
                                  },
                                ),
                              )
                            else
                              const Text('لا توجد مقررات مضافة',
                                  style: TextStyle(color: Colors.grey)),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: PremiumColors.goldBright.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: PremiumColors.goldBright),
                              ),
                              child: Text(
                                'المقيدون: ${enrolled.length} طالب',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: PremiumColors.goldBright,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 16),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton.icon(
                              onPressed: (visibleStudents.isNotEmpty && !isLocked)
                                  ? () =>
                                      _handleBulkFillAttendance(visibleStudents)
                                  : null,
                              icon: const Icon(Icons.bolt_rounded, size: 17),
                              label: const Text('رصد الحضور 5/5 للجميع',
                                  style: TextStyle(fontSize: 12)),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0F766E),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: role.canApplyMercy
                                  ? widget.onOpenMercyDialog
                                  : null,
                              icon: const Icon(Icons.auto_fix_high_rounded,
                                  size: 17),
                              label: const Text('قواعد الرأفة',
                                  style: TextStyle(fontSize: 12)),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF7C3AED),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: (enrolled.isNotEmpty &&
                                      !isLocked &&
                                      role.canManageSecrets)
                                  ? widget.onOpenSecretNumbersDialog
                                  : null,
                              icon:
                                  const Icon(Icons.vpn_key_rounded, size: 17),
                              label: const Text('الأرقام السرية وفك الشفرة',
                                  style: TextStyle(fontSize: 12)),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFB45309),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: enrolled.isNotEmpty
                                  ? widget.onDownloadTemplateCsv
                                  : null,
                              icon: const Icon(Icons.file_download_rounded,
                                  size: 17),
                              label: const Text('شيت فارغ للدكتور',
                                  style: TextStyle(fontSize: 12)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: PremiumColors.csBlue,
                                side: const BorderSide(
                                    color: PremiumColors.csBlue),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 10),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: (enrolled.isNotEmpty && !isLocked)
                                  ? widget.onOpenSmartImportDialog
                                  : null,
                              icon: const Icon(Icons.upload_file_rounded,
                                  size: 17),
                              label: const Text('رفع شيت الدرجات',
                                  style: TextStyle(fontSize: 12)),
                              style: FilledButton.styleFrom(
                                backgroundColor: PremiumColors.successEmerald,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 10),

            if (enrolled.isNotEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: widget.isDark
                      ? const Color(0xFF0B1324).withOpacity(0.75)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: widget.isDark
                        ? PremiumColors.darkBorder
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 240,
                      height: 36,
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          hintText: 'بحث برقم الجلوس أو اسم الطالب...',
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
                              horizontal: 8, vertical: 6),
                        ),
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                      ),
                    ),
                    ChoiceChip(
                      label: Text('الكل (${enrolled.length})',
                          style: const TextStyle(fontSize: 11.5)),
                      selected: _filterMode == GradingFilterMode.all,
                      onSelected: (_) =>
                          setState(() => _filterMode = GradingFilterMode.all),
                    ),
                    ChoiceChip(
                      label: Text('غير مرصود ($ungradedCount)',
                          style: const TextStyle(fontSize: 11.5)),
                      selected: _filterMode == GradingFilterMode.ungraded,
                      onSelected: (_) => setState(
                          () => _filterMode = GradingFilterMode.ungraded),
                    ),
                    ChoiceChip(
                      label: Text('راسبون ($failedCount)',
                          style: const TextStyle(fontSize: 11.5)),
                      selected: _filterMode == GradingFilterMode.failed,
                      selectedColor:
                          PremiumColors.dangerRuby.withOpacity(0.22),
                      onSelected: (_) => setState(
                          () => _filterMode = GradingFilterMode.failed),
                    ),
                    ChoiceChip(
                      label: Text('حالات خاصة غ/IC/W/غش ($specialCount)',
                          style: const TextStyle(fontSize: 11.5)),
                      selected: _filterMode == GradingFilterMode.absent,
                      onSelected: (_) => setState(
                          () => _filterMode = GradingFilterMode.absent),
                    ),
                    ChoiceChip(
                      label: Text('رأفة ($mercyCount)',
                          style: const TextStyle(fontSize: 11.5)),
                      selected: _filterMode == GradingFilterMode.mercy,
                      selectedColor:
                          const Color(0xFF7C3AED).withOpacity(0.22),
                      onSelected: (_) =>
                          setState(() => _filterMode = GradingFilterMode.mercy),
                    ),
                    FilterChip(
                      avatar: Icon(
                        _directCourseworkMode
                            ? Icons.speed_rounded
                            : Icons.view_column_rounded,
                        size: 15,
                      ),
                      label: Text(
                        _directCourseworkMode
                            ? 'أعمال السنة: مباشر (من 40)'
                            : 'أعمال السنة: تفصيلي (5+10+15+10)',
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                      selected: _directCourseworkMode,
                      selectedColor: PremiumColors.isTeal.withOpacity(0.22),
                      onSelected: (v) =>
                          setState(() => _directCourseworkMode = v),
                    ),
                  ],
                ),
              ),

            const Divider(height: 16),

            if (widget.courses.isEmpty ||
                !isCourseAvailableInDept ||
                enrolled.isEmpty)
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: PremiumColors.royalNavy.withOpacity(0.08),
                      border: Border.all(
                          color: PremiumColors.goldBright, width: 1.5),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: PremiumColors.goldBright,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.courses.isEmpty
                              ? 'لا توجد مقررات مضافة لهذا الكنترول بعد'
                              : 'مقرر ${_activeCourse.name} مطروح لشعبة (${_activeCourse.departments.join(" و ")}) فقط',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: () =>
                              widget.onDepartmentFilterChanged('ALL'),
                          child: Text(
                              'عرض كل الشعب (${widget.totalAllStudentsCount})'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (visibleStudents.isEmpty)
              const Expanded(
                child: Center(
                  child: Text(
                    'لا يوجد طلاب مطابقون للبحث أو الفلتر المختار حالياً.',
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                ),
              )
            else
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: 1180,
                    child: ListView.separated(
                      itemCount: visibleStudents.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final st = visibleStudents[idx];
                        final g =
                            courseGrades.putIfAbsent(st.id, () => GradeEntry());
                        final focusNodes =
                            _getFocusNodesForStudent(_activeCourse.name, st.id);
                        final controllers = _getControllersForStudent(
                            _activeCourse.name, st.id, g);
                        final rowNotifier = _getRowNotifier(st.id);

                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: widget.isDark
                                ? const Color(0xFF0B1324).withOpacity(0.75)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: widget.isDark
                                  ? PremiumColors.darkBorder
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 225,
                                child: Text(
                                  '[${st.id}] ${st.name} (${st.department})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12),
                                ),
                              ),
                              if (_directCourseworkMode) ...[
                                RapidSpreadsheetCell(
                                  label: 'أعمال السنة (40)',
                                  controller: controllers[5],
                                  focusNode: focusNodes[5],
                                  maxVal: 40,
                                  isReadOnly: isLocked,
                                  onValidChanged: (v) {
                                    g.directCoursework40 = v;
                                    g.attendance5 = null;
                                    g.practical10 = null;
                                    g.midterm15 = null;
                                    g.oral10 = null;
                                    DatabaseService.saveGrade(
                                      courseName: _activeCourse.name,
                                      studentId: st.id,
                                      grade: g,
                                    );
                                    rowNotifier.value++;
                                    widget.onDataMutated();
                                  },
                                  onNavigateDown: () => _navigateGrid(
                                      visibleStudents, idx + 1, 5),
                                  onNavigateUp: () => _navigateGrid(
                                      visibleStudents, idx - 1, 5),
                                  onNavigateNextCol: () =>
                                      _navigateGrid(visibleStudents, idx, 4),
                                  onNavigatePrevCol: () =>
                                      _navigateGrid(visibleStudents, idx, 4),
                                ),
                              ] else ...[
                                RapidSpreadsheetCell(
                                  label: 'حضور (5)',
                                  controller: controllers[0],
                                  focusNode: focusNodes[0],
                                  maxVal: 5,
                                  isReadOnly: isLocked,
                                  onValidChanged: (v) {
                                    g.attendance5 = v;
                                    g.directCoursework40 = null;
                                    controllers[5].text =
                                        _fmtNum(g.courseworkTotal40);
                                    DatabaseService.saveGrade(
                                      courseName: _activeCourse.name,
                                      studentId: st.id,
                                      grade: g,
                                    );
                                    rowNotifier.value++;
                                    widget.onDataMutated();
                                  },
                                  onNavigateDown: () => _navigateGrid(
                                      visibleStudents, idx + 1, 0),
                                  onNavigateUp: () => _navigateGrid(
                                      visibleStudents, idx - 1, 0),
                                  onNavigateNextCol: () =>
                                      _navigateGrid(visibleStudents, idx, 1),
                                  onNavigatePrevCol: () =>
                                      _navigateGrid(visibleStudents, idx, -1),
                                ),
                                const SizedBox(width: 6),
                                RapidSpreadsheetCell(
                                  label: 'عملي (10)',
                                  controller: controllers[1],
                                  focusNode: focusNodes[1],
                                  maxVal: 10,
                                  isReadOnly: isLocked,
                                  onValidChanged: (v) {
                                    g.practical10 = v;
                                    g.directCoursework40 = null;
                                    controllers[5].text =
                                        _fmtNum(g.courseworkTotal40);
                                    DatabaseService.saveGrade(
                                      courseName: _activeCourse.name,
                                      studentId: st.id,
                                      grade: g,
                                    );
                                    rowNotifier.value++;
                                    widget.onDataMutated();
                                  },
                                  onNavigateDown: () => _navigateGrid(
                                      visibleStudents, idx + 1, 1),
                                  onNavigateUp: () => _navigateGrid(
                                      visibleStudents, idx - 1, 1),
                                  onNavigateNextCol: () =>
                                      _navigateGrid(visibleStudents, idx, 2),
                                  onNavigatePrevCol: () =>
                                      _navigateGrid(visibleStudents, idx, 0),
                                ),
                                const SizedBox(width: 6),
                                RapidSpreadsheetCell(
                                  label: 'ميدترم (15)',
                                  controller: controllers[2],
                                  focusNode: focusNodes[2],
                                  maxVal: 15,
                                  isReadOnly: isLocked,
                                  onValidChanged: (v) {
                                    g.midterm15 = v;
                                    g.directCoursework40 = null;
                                    controllers[5].text =
                                        _fmtNum(g.courseworkTotal40);
                                    DatabaseService.saveGrade(
                                      courseName: _activeCourse.name,
                                      studentId: st.id,
                                      grade: g,
                                    );
                                    rowNotifier.value++;
                                    widget.onDataMutated();
                                  },
                                  onNavigateDown: () => _navigateGrid(
                                      visibleStudents, idx + 1, 2),
                                  onNavigateUp: () => _navigateGrid(
                                      visibleStudents, idx - 1, 2),
                                  onNavigateNextCol: () =>
                                      _navigateGrid(visibleStudents, idx, 3),
                                  onNavigatePrevCol: () =>
                                      _navigateGrid(visibleStudents, idx, 1),
                                ),
                                const SizedBox(width: 6),
                                RapidSpreadsheetCell(
                                  label: 'شفهي (10)',
                                  controller: controllers[3],
                                  focusNode: focusNodes[3],
                                  maxVal: 10,
                                  isReadOnly: isLocked,
                                  onValidChanged: (v) {
                                    g.oral10 = v;
                                    g.directCoursework40 = null;
                                    controllers[5].text =
                                        _fmtNum(g.courseworkTotal40);
                                    DatabaseService.saveGrade(
                                      courseName: _activeCourse.name,
                                      studentId: st.id,
                                      grade: g,
                                    );
                                    rowNotifier.value++;
                                    widget.onDataMutated();
                                  },
                                  onNavigateDown: () => _navigateGrid(
                                      visibleStudents, idx + 1, 3),
                                  onNavigateUp: () => _navigateGrid(
                                      visibleStudents, idx - 1, 3),
                                  onNavigateNextCol: () =>
                                      _navigateGrid(visibleStudents, idx, 4),
                                  onNavigatePrevCol: () =>
                                      _navigateGrid(visibleStudents, idx, 2),
                                ),
                              ],
                              const SizedBox(width: 10),
                              ValueListenableBuilder<int>(
                                valueListenable: rowNotifier,
                                builder: (context, _, __) {
                                  return Container(
                                    width: 86,
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: Colors.blueGrey.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'أعمال: ${g.courseworkTotal40.toStringAsFixed(0)}/40',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 10),
                              RapidSpreadsheetCell(
                                label: 'تحريري (60)',
                                controller: controllers[4],
                                focusNode: focusNodes[4],
                                maxVal: 60,
                                isReadOnly: isLocked,
                                onValidChanged: (v) {
                                  g.written60 = v;
                                  g.specialStatus = null;
                                  DatabaseService.saveGrade(
                                    courseName: _activeCourse.name,
                                    studentId: st.id,
                                    grade: g,
                                  );
                                  rowNotifier.value++;
                                  widget.onDataMutated();
                                },
                                onNavigateDown: () =>
                                    _navigateGrid(visibleStudents, idx + 1, 4),
                                onNavigateUp: () =>
                                    _navigateGrid(visibleStudents, idx - 1, 4),
                                onNavigateNextCol: () =>
                                    _navigateGrid(visibleStudents, idx, 5),
                                onNavigatePrevCol: () =>
                                    _navigateGrid(visibleStudents, idx, 3),
                              ),
                              const SizedBox(width: 8),
                              ValueListenableBuilder<int>(
                                valueListenable: rowNotifier,
                                builder: (context, _, __) {
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // قائمة الحالات الاستثنائية للائحة الساعات المعتمدة
                                      SizedBox(
                                        width: 125,
                                        height: 38,
                                        child: DropdownButtonFormField<String?>(
                                          isExpanded: true,
                                          value: g.specialStatus,
                                          decoration: const InputDecoration(
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 4),
                                          ),
                                          items: const [
                                            DropdownMenuItem<String?>(
                                              value: null,
                                              child: Text('رصد عادي',
                                                  style:
                                                      TextStyle(fontSize: 11)),
                                            ),
                                            DropdownMenuItem<String?>(
                                              value: 'غ',
                                              child: Text('غ (غياب)',
                                                  style:
                                                      TextStyle(fontSize: 11)),
                                            ),
                                            DropdownMenuItem<String?>(
                                              value: 'IC',
                                              child: Text('IC (غير مكتمل)',
                                                  style:
                                                      TextStyle(fontSize: 11)),
                                            ),
                                            DropdownMenuItem<String?>(
                                              value: 'W',
                                              child: Text('W (منسحب)',
                                                  style:
                                                      TextStyle(fontSize: 11)),
                                            ),
                                            DropdownMenuItem<String?>(
                                              value: 'م.غ',
                                              child: Text('م.غ (محضر غش)',
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.red)),
                                            ),
                                          ],
                                          onChanged: isLocked
                                              ? null
                                              : (val) {
                                                  g.specialStatus = val;
                                                  DatabaseService.saveGrade(
                                                    courseName:
                                                        _activeCourse.name,
                                                    studentId: st.id,
                                                    grade: g,
                                                  );
                                                  rowNotifier.value++;
                                                  widget.onDataMutated();
                                                },
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: g.gradePoints > 0
                                              ? PremiumColors.successEmerald
                                                  .withOpacity(0.15)
                                              : (g.isExemptFromGpa
                                                  ? Colors.blueGrey
                                                      .withOpacity(0.18)
                                                  : PremiumColors.dangerRuby
                                                      .withOpacity(0.15)),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'المجموع: ${g.total100.toStringAsFixed(0)} | التقدير: ${g.letterGrade} (${g.gradePoints})',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 11.5,
                                                color: g.gradePoints > 0
                                                    ? PremiumColors
                                                        .successEmerald
                                                    : (g.isExemptFromGpa
                                                        ? Colors.blueGrey
                                                        : PremiumColors
                                                            .dangerRuby),
                                              ),
                                            ),
                                            if (g.hasGraceMarks) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFF7C3AED),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  '+${g.graceMarksAdded.toStringAsFixed(0)} رأفة',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}