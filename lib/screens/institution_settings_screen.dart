// lib/screens/institution_settings_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/file_download_helper.dart';
import '../theme/premium_theme.dart';

/// شاشة إعدادات المؤسسة والهيكل الأكاديمي والشعارات والقاعات والتوقيعات والصلاحيات
class InstitutionSettingsScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onSettingsSaved;

  const InstitutionSettingsScreen({
    super.key,
    required this.isDark,
    required this.onSettingsSaved,
  });

  @override
  State<InstitutionSettingsScreen> createState() =>
      _InstitutionSettingsScreenState();
}

class _InstitutionSettingsScreenState extends State<InstitutionSettingsScreen> {
  late TextEditingController _univArCtrl;
  late TextEditingController _univEnCtrl;
  late TextEditingController _facArCtrl;
  late TextEditingController _facEnCtrl;
  late TextEditingController _levelNameCtrl;
  late TextEditingController _academicYearCtrl;
  late String _selectedSemester;
  late TextEditingController _gradHoursCtrl;
  late TextEditingController _gradCgpaCtrl;
  late TextEditingController _writtenThresholdCtrl;
  late TextEditingController _minPassTotalCtrl;
  late TextEditingController _probationCgpaCtrl;
  late TextEditingController _honorCgpaCtrl;
  late TextEditingController _maxHrsProbCtrl;
  late TextEditingController _maxHrsRegCtrl;
  late TextEditingController _maxHrsHonorCtrl;
  late List<GradeScaleBand> _gradingScale;
  late int _levelNumber;
  late bool _hasSpecialization;

  late TextEditingController _presidentCtrl;
  late TextEditingController _deanCtrl;
  late TextEditingController _viceDeanCtrl;
  late TextEditingController _controlHeadCtrl;
  late TextEditingController _member1Ctrl;
  late TextEditingController _member2Ctrl;

  late TextEditingController _profileTitleCtrl;
  late TextEditingController _headUserCtrl;
  late TextEditingController _headPinCtrl;
  late TextEditingController _opUserCtrl;
  late TextEditingController _opPinCtrl;
  late TextEditingController _audUserCtrl;
  late TextEditingController _audPinCtrl;

  late List<DepartmentConfig> _departments;
  late List<ExamHallConfig> _examHalls;
  String? _univLogoBase64;
  String? _facLogoBase64;

  @override
  void initState() {
    super.initState();
    _loadCurrentSettings();
  }

  void _loadCurrentSettings() {
    final s = DatabaseService.settings;
    final p = DatabaseService.activeProfile;

    _univArCtrl = TextEditingController(text: s.universityNameAr);
    _univEnCtrl = TextEditingController(text: s.universityNameEn);
    _facArCtrl = TextEditingController(text: s.facultyNameAr);
    _facEnCtrl = TextEditingController(text: s.facultyNameEn);
    _levelNameCtrl = TextEditingController(text: s.levelNameAr);
    _academicYearCtrl =
        TextEditingController(text: DatabaseService.academicYear);
    const validSemesters = [
      'الفصل الدراسي الأول (الخريف)',
      'الفصل الدراسي الثاني (الربيع)',
      'الفصل الدراسي الصيفي (Summer)',
    ];
    _selectedSemester = validSemesters.contains(DatabaseService.semesterName)
        ? DatabaseService.semesterName
        : validSemesters.first;
    _gradHoursCtrl =
        TextEditingController(text: s.requiredGraduationHours.toString());
    _gradCgpaCtrl =
        TextEditingController(text: s.minGraduationCgpa.toStringAsFixed(2));
    _writtenThresholdCtrl =
        TextEditingController(text: s.writtenPassThreshold.toStringAsFixed(0));
    _minPassTotalCtrl =
        TextEditingController(text: s.minCoursePassTotal.toStringAsFixed(0));
    _probationCgpaCtrl = TextEditingController(
        text: s.probationCgpaThreshold.toStringAsFixed(2));
    _honorCgpaCtrl =
        TextEditingController(text: s.honorCgpaThreshold.toStringAsFixed(2));
    _maxHrsProbCtrl =
        TextEditingController(text: s.maxHoursProbation.toString());
    _maxHrsRegCtrl = TextEditingController(text: s.maxHoursRegular.toString());
    _maxHrsHonorCtrl = TextEditingController(text: s.maxHoursHonor.toString());
    _gradingScale = s.gradingScale
        .map((g) => GradeScaleBand(
            letter: g.letter, minScore: g.minScore, points: g.points))
        .toList();
    _levelNumber = s.levelNumber;
    _hasSpecialization = s.hasSpecialization;

    _presidentCtrl = TextEditingController(text: s.presidentName);
    _deanCtrl = TextEditingController(text: s.deanName);
    _viceDeanCtrl = TextEditingController(text: s.viceDeanName);
    _controlHeadCtrl = TextEditingController(text: s.controlHeadName);
    _member1Ctrl = TextEditingController(text: s.controlMember1Name);
    _member2Ctrl = TextEditingController(text: s.controlMember2Name);

    _profileTitleCtrl =
        TextEditingController(text: p?.title ?? 'كنترول ${s.levelNameAr}');
    _headUserCtrl = TextEditingController(text: p?.username ?? 'admin');
    _headPinCtrl = TextEditingController(text: '');
    _opUserCtrl = TextEditingController(text: p?.operatorUsername ?? 'entry');
    _opPinCtrl = TextEditingController(text: '');
    _audUserCtrl = TextEditingController(text: p?.auditorUsername ?? 'dean');
    _audPinCtrl = TextEditingController(text: '');

    _departments = s.departments
        .map((d) =>
            DepartmentConfig(code: d.code, name: d.name, colorValue: d.colorValue))
        .toList();
    _examHalls = s.examHalls
        .map((h) => ExamHallConfig(
              id: h.id,
              name: h.name,
              capacity: h.capacity,
              building: h.building,
              supervisorName: h.supervisorName,
            ))
        .toList();
    _univLogoBase64 = s.universityLogoBase64;
    _facLogoBase64 = s.facultyLogoBase64;
  }

  @override
  void dispose() {
    _univArCtrl.dispose();
    _univEnCtrl.dispose();
    _facArCtrl.dispose();
    _facEnCtrl.dispose();
    _levelNameCtrl.dispose();
    _academicYearCtrl.dispose();
    _gradHoursCtrl.dispose();
    _gradCgpaCtrl.dispose();
    _writtenThresholdCtrl.dispose();
    _minPassTotalCtrl.dispose();
    _probationCgpaCtrl.dispose();
    _honorCgpaCtrl.dispose();
    _maxHrsProbCtrl.dispose();
    _maxHrsRegCtrl.dispose();
    _maxHrsHonorCtrl.dispose();
    _presidentCtrl.dispose();
    _deanCtrl.dispose();
    _viceDeanCtrl.dispose();
    _controlHeadCtrl.dispose();
    _member1Ctrl.dispose();
    _member2Ctrl.dispose();
    _profileTitleCtrl.dispose();
    _headUserCtrl.dispose();
    _headPinCtrl.dispose();
    _opUserCtrl.dispose();
    _opPinCtrl.dispose();
    _audUserCtrl.dispose();
    _audPinCtrl.dispose();
    super.dispose();
  }

  Widget _buildLogoPreview(String? dataUri) {
    if (dataUri == null || dataUri.isEmpty) {
      return const Icon(Icons.account_balance_rounded,
          size: 36, color: PremiumColors.goldBright);
    }
    try {
      final commaIdx = dataUri.indexOf(',');
      if (commaIdx != -1) {
        final b64 = dataUri.substring(commaIdx + 1);
        final bytes = base64Decode(b64);
        return Image.memory(bytes, width: 48, height: 48, fit: BoxFit.contain);
      }
    } catch (_) {}
    return const Icon(Icons.image_rounded,
        size: 36, color: PremiumColors.isTeal);
  }

  void _openAddDepartmentDialog() {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    int selectedColor = 0xFF2563EB;

    final palette = [
      0xFF2563EB,
      0xFF0D9488,
      0xFFD97706,
      0xFF7C3AED,
      0xFF059669,
      0xFFDC2626,
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('إضافة شعبة / قسم أكاديمي جديد',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'رمز الشعبة المختصر (إنجليزي)',
                    hintText: 'مثال: AI أو BIO أو SE',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الشعبة / القسم بالعربية',
                    hintText: 'مثال: الذكاء الاصطناعي',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text('لون الشعبة:',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 10),
                    for (final cVal in palette)
                      GestureDetector(
                        onTap: () => setModalState(() => selectedColor = cVal),
                        child: Container(
                          width: 28,
                          height: 28,
                          margin: const EdgeInsets.only(left: 8),
                          decoration: BoxDecoration(
                            color: Color(cVal),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selectedColor == cVal
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final c = codeCtrl.text.trim().toUpperCase();
                final n = nameCtrl.text.trim();
                if (c.isNotEmpty && n.isNotEmpty) {
                  setState(() {
                    _departments.removeWhere((d) => d.code == c);
                    _departments.add(DepartmentConfig(
                        code: c, name: n, colorValue: selectedColor));
                  });
                }
                Navigator.pop(ctx);
              },
              child: const Text('إضافة الشعبة'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddHallDialog() {
    final nameCtrl = TextEditingController();
    final buildingCtrl = TextEditingController(text: 'مبنى الكلية الرئيسي');
    final capCtrl = TextEditingController(text: '40');
    final supCtrl = TextEditingController(text: 'هيئة الإشراف والملاحظة');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة قاعة / مدرج امتحاني',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم المدرج أو القاعة',
                  hintText: 'مثال: مدرج (3) أو معمل الشبكات',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: buildingCtrl,
                decoration: const InputDecoration(labelText: 'المبنى / الدور'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: capCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'سعة القاعة (طالب)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: supCtrl,
                      decoration:
                          const InputDecoration(labelText: 'المراقب / المشرف'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final hName = nameCtrl.text.trim();
              if (hName.isNotEmpty) {
                setState(() {
                  _examHalls.add(ExamHallConfig(
                    id: 'hall_${DateTime.now().millisecondsSinceEpoch}',
                    name: hName,
                    capacity: int.tryParse(capCtrl.text.trim()) ?? 40,
                    building: buildingCtrl.text.trim(),
                    supervisorName: supCtrl.text.trim(),
                  ));
                });
              }
              Navigator.pop(ctx);
            },
            child: const Text('إضافة القاعة'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveAllSettings() async {
    final updatedSettings = InstitutionSettings(
      universityNameAr: _univArCtrl.text.trim(),
      universityNameEn: _univEnCtrl.text.trim(),
      facultyNameAr: _facArCtrl.text.trim(),
      facultyNameEn: _facEnCtrl.text.trim(),
      universityLogoBase64: _univLogoBase64,
      facultyLogoBase64: _facLogoBase64,
      levelNameAr: _levelNameCtrl.text.trim(),
      levelNumber: _levelNumber,
      hasSpecialization: _hasSpecialization,
      requiredGraduationHours:
          int.tryParse(_gradHoursCtrl.text.trim()) ?? 144,
      minGraduationCgpa:
          double.tryParse(_gradCgpaCtrl.text.trim()) ?? 2.0,
      writtenPassThreshold:
          double.tryParse(_writtenThresholdCtrl.text.trim()) ?? 18.0,
      minCoursePassTotal:
          double.tryParse(_minPassTotalCtrl.text.trim()) ?? 60.0,
      probationCgpaThreshold:
          double.tryParse(_probationCgpaCtrl.text.trim()) ?? 2.0,
      honorCgpaThreshold:
          double.tryParse(_honorCgpaCtrl.text.trim()) ?? 3.0,
      maxHoursProbation: int.tryParse(_maxHrsProbCtrl.text.trim()) ?? 14,
      maxHoursRegular: int.tryParse(_maxHrsRegCtrl.text.trim()) ?? 18,
      maxHoursHonor: int.tryParse(_maxHrsHonorCtrl.text.trim()) ?? 21,
      gradingScale: _gradingScale,
      departments: _departments,
      examHalls: _examHalls,
      presidentName: _presidentCtrl.text.trim(),
      deanName: _deanCtrl.text.trim(),
      viceDeanName: _viceDeanCtrl.text.trim(),
      controlHeadName: _controlHeadCtrl.text.trim(),
      controlMember1Name: _member1Ctrl.text.trim(),
      controlMember2Name: _member2Ctrl.text.trim(),
    );

    await DatabaseService.updateInstitutionSettings(updatedSettings);
    DatabaseService.updateAcademicTerm(
      newAcademicYear: _academicYearCtrl.text,
      newSemesterName: _selectedSemester,
    );
    await DatabaseService.updateActiveProfileCredentials(
      newTitle: _profileTitleCtrl.text.trim(),
      newUsername: _headUserCtrl.text.trim(),
      newPin: _headPinCtrl.text.trim(),
      newOperatorUser: _opUserCtrl.text.trim(),
      newOperatorPin: _opPinCtrl.text.trim(),
      newAuditorUser: _audUserCtrl.text.trim(),
      newAuditorPin: _audPinCtrl.text.trim(),
    );

    _headPinCtrl.clear();
    _opPinCtrl.clear();
    _audPinCtrl.clear();

    widget.onSettingsSaved();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            '✅ تم حفظ كافة إعدادات المؤسسة والشعارات والتوقيعات والصلاحيات (مشفرة SHA-256) بنجاح!'),
        backgroundColor: PremiumColors.successEmerald,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = DatabaseService.activeRole.canEditStructure;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'إعدادات هوية المؤسسة، الشعارات، الأقسام، التخرج، والتوقيعات الرسمية',
                      style: TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 15.5),
                    ),
                    Text(
                      canEdit
                          ? 'جميع التعديلات هنا تنعكس تلقائياً على ترويسة كافة التقارير ومدقق التخرج.'
                          : '👁️ وضع قراءة فقط — تعديل الإعدادات متاح لرئيس لجنة الكنترول فقط.',
                      style: TextStyle(
                        fontSize: 12,
                        color: canEdit ? Colors.grey : PremiumColors.dangerRuby,
                      ),
                    ),
                  ],
                ),
                FilledButton.icon(
                  onPressed: canEdit ? _saveAllSettings : null,
                  icon: const Icon(Icons.save_rounded, size: 19),
                  label: const Text('حفظ كافة الإعدادات'),
                  style: FilledButton.styleFrom(
                    backgroundColor: PremiumColors.successEmerald,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 13),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            Expanded(
              child: AbsorbPointer(
                absorbing: !canEdit,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSectionHeader(
                          Icons.account_balance_rounded,
                          '1. هوية الجامعة والكلية والشعارات الرسمية',
                          PremiumColors.csBlue),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _univArCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'اسم الجامعة (بالعربية)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _univEnCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'اسم الجامعة (بالإنجليزية)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _facArCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'اسم الكلية (بالعربية)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _facEnCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'اسم الكلية (بالإنجليزية)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _buildLogoUploaderBox(
                              title: 'شعار الجامعة (University Emblem)',
                              currentUri: _univLogoBase64,
                              onPick: () async {
                                final b64 = await pickImageBase64();
                                if (b64 != null) {
                                  setState(() => _univLogoBase64 = b64);
                                }
                              },
                              onReset: () =>
                                  setState(() => _univLogoBase64 = null),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildLogoUploaderBox(
                              title: 'شعار الكلية (Faculty Emblem)',
                              currentUri: _facLogoBase64,
                              onPick: () async {
                                final b64 = await pickImageBase64();
                                if (b64 != null) {
                                  setState(() => _facLogoBase64 = b64);
                                }
                              },
                              onReset: () =>
                                  setState(() => _facLogoBase64 = null),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 22),

                      _buildSectionHeader(
                          Icons.account_tree_rounded,
                          '2. العام الجامعي، المستوى الدراسي، التشعيب، ومتطلبات التخرج',
                          PremiumColors.isTeal),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _academicYearCtrl,
                              decoration: const InputDecoration(
                                labelText: 'العام الجامعي (تحديد يدوي)',
                                hintText: 'مثال: 2025/2026 أو 2026/2027',
                                prefixIcon: Icon(Icons.calendar_month_rounded),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _selectedSemester,
                              decoration: const InputDecoration(
                                labelText: 'الفصل الدراسي الحالي',
                                prefixIcon: Icon(Icons.date_range_rounded),
                              ),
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
                                if (v != null) {
                                  setState(() => _selectedSemester = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'جدول معادلة التقديرات والنقاط (GPA Points Scale — اضغط للتعديل):',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () {
                                  final letterCtrl = TextEditingController();
                                  final minCtrl = TextEditingController();
                                  final ptsCtrl = TextEditingController();
                                  showDialog(
                                    context: context,
                                    builder: (dCtx) => AlertDialog(
                                      title: const Text(
                                          'إضافة شريحة تقدير ونقاط جديدة',
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15)),
                                      content: SizedBox(
                                        width: 360,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            TextField(
                                              controller: letterCtrl,
                                              decoration: const InputDecoration(
                                                  labelText:
                                                      'رمز التقدير (مثال: A* أو D-)'),
                                            ),
                                            const SizedBox(height: 10),
                                            TextField(
                                              controller: minCtrl,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                  labelText:
                                                      'الحد الأدنى للدرجة (من 100)'),
                                            ),
                                            const SizedBox(height: 10),
                                            TextField(
                                              controller: ptsCtrl,
                                              keyboardType: const TextInputType
                                                  .numberWithOptions(
                                                  decimal: true),
                                              decoration: const InputDecoration(
                                                  labelText:
                                                      'عدد النقاط (مثال: 4.0 أو 0.7)'),
                                            ),
                                          ],
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dCtx),
                                          child: const Text('إلغاء'),
                                        ),
                                        FilledButton(
                                          onPressed: () {
                                            final l = letterCtrl.text.trim();
                                            final m = double.tryParse(
                                                minCtrl.text.trim());
                                            final p = double.tryParse(
                                                ptsCtrl.text.trim());
                                            if (l.isNotEmpty &&
                                                m != null &&
                                                p != null) {
                                              setState(() {
                                                _gradingScale.removeWhere(
                                                    (g) => g.letter == l);
                                                _gradingScale.add(
                                                    GradeScaleBand(
                                                        letter: l,
                                                        minScore: m,
                                                        points: p));
                                                _gradingScale.sort((a, b) => b
                                                    .minScore
                                                    .compareTo(a.minScore));
                                              });
                                            }
                                            Navigator.pop(dCtx);
                                          },
                                          child: const Text('إضافة الشريحة'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.add_rounded, size: 16),
                                label: const Text('إضافة شريحة تقدير',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                              const SizedBox(width: 8),
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _gradingScale =
                                        GradeScaleBand.defaultScale();
                                  });
                                },
                                icon:
                                    const Icon(Icons.restore_rounded, size: 16),
                                label: const Text('استعادة الافتراضي',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _hasSpecialization,
                        activeColor: PremiumColors.goldBright,
                        title: const Text(
                          'تفعيل نظام التشعيب / الأقسام العلمية',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        subtitle: const Text(
                          'عند التفعيل تظهر فلاتر الشعب (CS, IS, IT...) في كافة الشاشات',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        onChanged: (v) =>
                            setState(() => _hasSpecialization = v),
                      ),
                      if (_hasSpecialization) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final d in _departments)
                              Chip(
                                avatar: CircleAvatar(
                                    backgroundColor: Color(d.colorValue)),
                                label: Text('${d.name} (${d.code})'),
                                onDeleted: _departments.length > 1
                                    ? () => setState(
                                        () => _departments.remove(d))
                                    : null,
                              ),
                            ActionChip(
                              avatar: const Icon(Icons.add_rounded, size: 16),
                              label: const Text('إضافة شعبة جديدة'),
                              onPressed: _openAddDepartmentDialog,
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 22),

                      _buildSectionHeader(
                          Icons.meeting_room_rounded,
                          '3. جدولة القاعات والمدرجات الامتحانية',
                          PremiumColors.itAmber),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final h in _examHalls)
                            Chip(
                              avatar: const Icon(Icons.location_on_rounded,
                                  size: 16, color: PremiumColors.itAmber),
                              label: Text(
                                  '${h.name} (${h.building} • سعة ${h.capacity})'),
                              onDeleted: _examHalls.length > 1
                                  ? () =>
                                      setState(() => _examHalls.remove(h))
                                  : null,
                            ),
                          ActionChip(
                            avatar: const Icon(Icons.add_business_rounded,
                                size: 16),
                            label: const Text('إضافة قاعة / مدرج'),
                            onPressed: _openAddHallDialog,
                          ),
                        ],
                      ),

                      const SizedBox(height: 22),

                      _buildSectionHeader(
                          Icons.draw_rounded,
                          '4. القيادات الأكاديمية وأعضاء لجنة الكنترول (التوقيعات على التقارير)',
                          PremiumColors.goldBright),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _presidentCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'رئيس الجامعة'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _deanCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'عميد الكلية'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _viceDeanCtrl,
                              decoration: const InputDecoration(
                                  labelText:
                                      'وكيل الكلية لشئون التعليم والطلاب'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _controlHeadCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'رئيس لجنة الكنترول'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _member1Ctrl,
                              decoration: const InputDecoration(
                                  labelText: 'عضو الكنترول الأول'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _member2Ctrl,
                              decoration: const InputDecoration(
                                  labelText: 'عضو الكنترول الثاني'),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 22),

                      _buildSectionHeader(
                          Icons.calculate_rounded,
                          '5. القواعد الأساسية للساعات المعتمدة ومعادلات حساب النقاط والـ GPA / CGPA',
                          const Color(0xFF7C3AED)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _writtenThresholdCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'عتبة النجاح في التحريري (من 60)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _minPassTotalCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'الحد الأدنى للنجاح بالمادة (من 100)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _probationCgpaCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'حد الإنذار الأكاديمي (CGPA <)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _honorCgpaCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'حد مرتبة الشرف (CGPA ≥)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _maxHrsProbCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: 'العبء الأقصى للمنذر أكاديمياً (ساعة)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _maxHrsRegCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: 'العبء القياسي للطالب المنتظم (ساعة)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _maxHrsHonorCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: 'العبء الأقصى للمتفوق (ساعة)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'جدول معادلة التقديرات والنقاط (GPA Points Scale — اضغط للتعديل):',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (int i = 0; i < _gradingScale.length; i++)
                            Container(
                              width: 175,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: widget.isDark
                                    ? const Color(0xFF0B1324)
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFF7C3AED)
                                      .withOpacity(0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 34,
                                    child: Text(
                                      _gradingScale[i].letter,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF7C3AED),
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: _gradingScale[i]
                                          .minScore
                                          .toStringAsFixed(0),
                                      keyboardType: TextInputType.number,
                                      textAlign: TextAlign.center,
                                      decoration: const InputDecoration(
                                        labelText: 'من%',
                                        contentPadding: EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 4),
                                      ),
                                      onChanged: (v) {
                                        final parsed = double.tryParse(v);
                                        if (parsed != null) {
                                          _gradingScale[i].minScore = parsed;
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: _gradingScale[i]
                                          .points
                                          .toStringAsFixed(1),
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      textAlign: TextAlign.center,
                                      decoration: const InputDecoration(
                                        labelText: 'نقاط',
                                        contentPadding: EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 4),
                                      ),
                                      onChanged: (v) {
                                        final parsed = double.tryParse(v);
                                        if (parsed != null) {
                                          _gradingScale[i].points = parsed;
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(IconData icon, String title, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border(right: BorderSide(color: color, width: 4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
                fontWeight: FontWeight.w900, fontSize: 13.5, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoUploaderBox({
    required String title,
    required String? currentUri,
    required VoidCallback onPick,
    required VoidCallback onReset,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.isDark
            ? const Color(0xFF0B1324).withOpacity(0.75)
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
          Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: _buildLogoPreview(currentUri),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12.5)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: onPick,
                      icon: const Icon(Icons.upload_rounded, size: 15),
                      label: const Text('رفع صورة الشعار',
                          style: TextStyle(fontSize: 11)),
                    ),
                    if (currentUri != null && currentUri.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      TextButton(
                        onPressed: onReset,
                        child: const Text('استعادة الافتراضي',
                            style: TextStyle(
                                fontSize: 11, color: PremiumColors.dangerRuby)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}