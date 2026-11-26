// lib/dialogs/control_dialogs.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/file_download_helper.dart';
import '../services/report_service.dart';
import '../services/supabase_service.dart';
import '../theme/premium_theme.dart';
import '../widgets/control_ui_widgets.dart';

/// 1. نافذة سجل التدقيق والرقابة الأمني (Audit Trail)
void showAuditTrailDialog({
  required BuildContext context,
  required bool isDark,
}) {
  final List<AuditLogEntry> allLogs = DatabaseService.getAuditLogs();
  List<AuditLogEntry> filteredLogs = List.from(allLogs);

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFB45309).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.security_update_good_rounded,
                    color: Color(0xFFB45309), size: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'سجل التدقيق والرقابة الأمني (Audit Trail)',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    Text(
                      'توثيق لحظي زمني لكافة عمليات الرصد، التعديل، الرأفة، التشميع، والأرشفة',
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 720,
            height: 480,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: InputDecoration(
                          hintText:
                              'بحث في السجل (برقم الطالب، المقرر، أو نوع العملية)...',
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 18),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onChanged: (val) {
                          final q = val.trim().toLowerCase();
                          setModalState(() {
                            filteredLogs = allLogs.where((l) {
                              return l.action.toLowerCase().contains(q) ||
                                  l.details.toLowerCase().contains(q) ||
                                  l.actor.toLowerCase().contains(q) ||
                                  l.timestamp.contains(q);
                            }).toList();
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E)),
                      onPressed: () {
                        final html = ReportService.buildAuditTrailExcelHtml(
                          logs: allLogs,
                          academicYear: DatabaseService.academicYear,
                          semesterName: DatabaseService.semesterName,
                          isLocked: DatabaseService.isResultLocked,
                          lockedAt: DatabaseService.lockedAt,
                          lockedBy: DatabaseService.lockedBy,
                        );
                        ReportService.downloadDocument(
                          content: html,
                          fileName:
                              'سجل_التدقيق_الرقابي_${DateTime.now().millisecondsSinceEpoch}.xls',
                          mimeType: 'application/vnd.ms-excel',
                        );
                      },
                      icon: const Icon(Icons.file_download_rounded, size: 17),
                      label: const Text('تصدير السجل (Excel)'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: filteredLogs.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد عمليات مطابقة في سجل التدقيق حالياً.',
                            style: TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filteredLogs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final log = filteredLogs[i];
                            final isLockAction = log.action.contains('تشميع');
                            final isMercy = log.action.contains('رأفة');

                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isLockAction
                                    ? PremiumColors.dangerRuby.withOpacity(0.08)
                                    : (isMercy
                                        ? const Color(0xFF7C3AED)
                                            .withOpacity(0.08)
                                        : (isDark
                                            ? const Color(0xFF152238)
                                            : const Color(0xFFF8FAFC))),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isLockAction
                                      ? PremiumColors.dangerRuby
                                          .withOpacity(0.5)
                                      : (isDark
                                          ? PremiumColors.darkBorder
                                          : const Color(0xFFE2E8F0)),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isLockAction
                                          ? PremiumColors.dangerRuby
                                          : (isMercy
                                              ? const Color(0xFF7C3AED)
                                              : PremiumColors.csBlue),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      log.action,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          log.details,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${log.timestamp}  •  ${log.actor}',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              color: Colors.grey.shade500),
                                        ),
                                      ],
                                    ),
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
              child: const Text('إغلاق'),
            ),
          ],
        );
      },
    ),
  );
}

/// 2. الفاحص الذكي قبل التشميع وتأكيد القفل النهائي (Pre-Lock Anomaly Detector)
void showPreLockAnomalyDialog({
  required BuildContext context,
  required bool isDark,
  required VoidCallback onLockedSuccess,
}) {
  final anomalies = DatabaseService.runPreLockAnomalyAudit();
  final criticalCount =
      anomalies.where((a) => a.severity == 'CRITICAL').length;
  final warningCount = anomalies.where((a) => a.severity == 'WARNING').length;

  showDialog(
    context: context,
    builder: (ctx) => _PreLockAuditDialogBody(
      isDark: isDark,
      anomalies: anomalies,
      criticalCount: criticalCount,
      warningCount: warningCount,
      onLockedSuccess: onLockedSuccess,
    ),
  );
}

class _PreLockAuditDialogBody extends StatefulWidget {
  final bool isDark;
  final List<PreLockAnomaly> anomalies;
  final int criticalCount;
  final int warningCount;
  final VoidCallback onLockedSuccess;

  const _PreLockAuditDialogBody({
    required this.isDark,
    required this.anomalies,
    required this.criticalCount,
    required this.warningCount,
    required this.onLockedSuccess,
  });

  @override
  State<_PreLockAuditDialogBody> createState() =>
      _PreLockAuditDialogBodyState();
}

class _PreLockAuditDialogBodyState extends State<_PreLockAuditDialogBody> {
  final _pinCtrl = TextEditingController();
  final _notesCtrl = TextEditingController(text: 'اعتماد وتشميع رسمي');
  String? _pinError;

  @override
  void dispose() {
    _pinCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasAnyAnomalies = widget.anomalies.isNotEmpty;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (hasAnyAnomalies
                      ? PremiumColors.goldBright
                      : PremiumColors.successEmerald)
                  .withOpacity(0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              hasAnyAnomalies
                  ? Icons.rule_folder_rounded
                  : Icons.verified_rounded,
              color: hasAnyAnomalies
                  ? PremiumColors.goldBright
                  : PremiumColors.successEmerald,
              size: 26,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الفاحص الذكي قبل التشميع واعتماد النتيجة (Pre-Lock Audit)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                Text(
                  hasAnyAnomalies
                      ? 'تم اكتشاف ${widget.criticalCount} ملاحظة حرجة و ${widget.warningCount} تنبيه للمراجعة قبل القفل'
                      : '✅ جميع الدرجات والأرقام السرية مكتملة ومتوافقة 100% وجاهزة للتشميع',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: hasAnyAnomalies
                        ? PremiumColors.goldBright
                        : PremiumColors.successEmerald,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasAnyAnomalies)
                Container(
                  constraints: const BoxConstraints(maxHeight: 250),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: widget.isDark
                        ? const Color(0xFF0B1324)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: PremiumColors.goldBright.withOpacity(0.45),
                    ),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: widget.anomalies.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final item = widget.anomalies[i];
                      final isCrit = item.severity == 'CRITICAL';
                      final isWarn = item.severity == 'WARNING';
                      final c = isCrit
                          ? PremiumColors.dangerRuby
                          : (isWarn
                              ? PremiumColors.goldBright
                              : PremiumColors.csBlue);

                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: c.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: c.withOpacity(0.45)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isCrit
                                  ? Icons.error_rounded
                                  : (isWarn
                                      ? Icons.warning_amber_rounded
                                      : Icons.info_rounded),
                              color: c,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '[${item.category}] ${item.title}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: c,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.details,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظات / رقم محضر الاعتماد',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _pinCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'الرمز السري لرئيس الكنترول',
                        prefixIcon: Icon(Icons.lock_rounded),
                      ),
                    ),
                  ),
                ],
              ),
              if (_pinError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _pinError!,
                  style: const TextStyle(
                      color: PremiumColors.dangerRuby,
                      fontWeight: FontWeight.bold,
                      fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('تراجع للمراجعة'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: PremiumColors.dangerRuby),
          onPressed: () {
            final ok = DatabaseService.lockResult(
              actor: DatabaseService.settings.controlHeadName,
              pin: _pinCtrl.text,
              notes: _notesCtrl.text,
            );
            if (ok) {
              widget.onLockedSuccess();
              Navigator.pop(context);
            } else {
              setState(() {
                _pinError = '❌ الرمز السري غير صحيح! يرجى إدخال رمز رئيس الكنترول.';
              });
            }
          },
          icon: const Icon(Icons.lock_rounded, size: 18),
          label: Text(hasAnyAnomalies
              ? 'تجاوز التحذيرات وتأكيد التشميع'
              : 'تأكيد تشميع النتيجة نهائياً'),
        ),
      ],
    );
  }
}

/// 3. نافذة مدقق متطلبات التخرج وإخلاء الطرف الأكاديمي (Graduation Audit)
void showGraduationAuditDialog({
  required BuildContext context,
  required bool isDark,
  required String departmentFilter,
}) {
  final results =
      DatabaseService.runGraduationAudit(department: departmentFilter);
  final eligibleCount = results.where((r) => r.isEligible).length;
  final notEligibleCount = results.length - eligibleCount;

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: PremiumColors.successEmerald.withOpacity(0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.school_rounded,
                color: PremiumColors.successEmerald, size: 26),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مدقق متطلبات التخرج وإخلاء الطرف الأكاديمي ($departmentFilter)',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                Text(
                  'شرط التخرج: ${DatabaseService.settings.requiredGraduationHours} ساعة معتمدة + معدل تراكمي ≥ ${DatabaseService.settings.minGraduationCgpa.toStringAsFixed(2)} + اجتياز كافة المقررات',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 780,
        height: 470,
        child: Column(
          children: [
            Row(
              children: [
                ControlDialogKpiChip(
                  label: 'إجمالي المفحوصين',
                  value: '${results.length} طالب',
                  color: PremiumColors.csBlue,
                ),
                const SizedBox(width: 8),
                ControlDialogKpiChip(
                  label: 'مؤهلون للتخرج',
                  value: '$eligibleCount خريج',
                  color: PremiumColors.successEmerald,
                ),
                const SizedBox(width: 8),
                ControlDialogKpiChip(
                  label: 'غير مستوفين للشروط',
                  value: '$notEligibleCount طالب',
                  color: PremiumColors.dangerRuby,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: results.isEmpty
                  ? const Center(child: Text('لا يوجد طلاب في الشعبة المختارة.'))
                  : ListView.separated(
                      itemCount: results.length,
                      separatorBuilder: (_, __) => const Divider(height: 6),
                      itemBuilder: (context, i) {
                        final r = results[i];
                        final color = r.isEligible
                            ? PremiumColors.successEmerald
                            : PremiumColors.dangerRuby;
                        return ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            backgroundColor: color.withOpacity(0.16),
                            child: Icon(
                              r.isEligible
                                  ? Icons.check_circle_rounded
                                  : Icons.pending_actions_rounded,
                              color: color,
                              size: 18,
                            ),
                          ),
                          title: Text(
                            '[${r.student.id}] ${r.student.name} (${r.student.department})',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                          subtitle: Text(
                            'الساعات: ${r.totalEarnedHours}/${r.requiredHours} س • ${r.statusLabel}',
                            style: TextStyle(fontSize: 11, color: color),
                          ),
                          trailing: Text(
                            'CGPA: ${r.liveCgpa.toStringAsFixed(3)}',
                            style: TextStyle(
                                fontWeight: FontWeight.w900, color: color),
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
            onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        OutlinedButton.icon(
          onPressed: () {
            final html = ReportService.buildGraduationAuditExcelHtml(
              academicYear: DatabaseService.academicYear,
              semesterName: DatabaseService.semesterName,
              department: departmentFilter,
            );
            ReportService.downloadDocument(
              content: html,
              fileName: 'كشف_تدقيق_التخرج_$departmentFilter.xls',
              mimeType: 'application/vnd.ms-excel',
            );
          },
          icon: const Icon(Icons.grid_on_rounded, size: 17),
          label: const Text('تصدير Excel'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: PremiumColors.successEmerald),
          onPressed: () {
            final html = ReportService.buildGraduationAuditPrintHtml(
              academicYear: DatabaseService.academicYear,
              semesterName: DatabaseService.semesterName,
              department: departmentFilter,
            );
            ReportService.printDocument(html);
          },
          icon: const Icon(Icons.print_rounded, size: 17),
          label: const Text('طباعة كشف الخريجين الرسمي'),
        ),
      ],
    ),
  );
}

/// 4. نافذة مراجعة واعتماد رصد أعضاء هيئة التدريس الوارد من بوابة الأساتذة السحابية
void showDoctorPortalSubmissionsDialog({
  required BuildContext context,
  required bool isDark,
  required VoidCallback onMerged,
}) {
  showDialog(
    context: context,
    builder: (ctx) => _DoctorSubmissionsDialogBody(
      isDark: isDark,
      onMerged: onMerged,
    ),
  );
}

class _DoctorSubmissionsDialogBody extends StatefulWidget {
  final bool isDark;
  final VoidCallback onMerged;

  const _DoctorSubmissionsDialogBody({
    required this.isDark,
    required this.onMerged,
  });

  @override
  State<_DoctorSubmissionsDialogBody> createState() =>
      _DoctorSubmissionsDialogBodyState();
}

class _DoctorSubmissionsDialogBodyState
    extends State<_DoctorSubmissionsDialogBody> {
  bool _loading = true;
  List<Map<String, dynamic>> _submissions = [];

  @override
  void initState() {
    super.initState();
    _loadSubmissions();
  }

  Future<void> _loadSubmissions() async {
    setState(() => _loading = true);
    final list = await SupabaseService.fetchPendingDoctorSubmissions();
    if (!mounted) return;
    setState(() {
      _submissions = list;
      _loading = false;
    });
  }

  void _downloadDoctorPortalFile() {
    ReportService.downloadDocument(
      content: SupabaseService.buildDoctorPortalHtml(),
      fileName: 'doctor_portal.html',
      mimeType: 'text/html;charset=utf-8',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            '✅ تم تنزيل ملف (doctor_portal.html)! أرسله لأي دكتور مادة عبر واتساب أو الإيميل ليفتح به كشف طلابه ويرصد الدرجات مباشرة.'),
        backgroundColor: PremiumColors.successEmerald,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = !DatabaseService.isResultLocked &&
        DatabaseService.activeRole.canEditGrades;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: PremiumColors.isTeal.withOpacity(0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.co_present_rounded,
                color: PremiumColors.isTeal, size: 26),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'بوابة أعضاء هيئة التدريس — كشوف الرصد المعلقة للمراجعة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                Text(
                  'استقبال ومراجعة درجات أعمال السنة والتحريري المرسلة من الأساتذة عبر Supabase',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: _downloadDoctorPortalFile,
            icon: const Icon(Icons.download_rounded, size: 17),
            label: const Text('تنزيل ملف بوابة الأساتذة (.html)',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'تحديث القائمة',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadSubmissions,
          ),
        ],
      ),
      content: SizedBox(
        width: 780,
        height: 450,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _submissions.isEmpty
                ? Center(
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF0B1324)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: PremiumColors.isTeal.withOpacity(0.45)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.co_present_rounded,
                              size: 46, color: PremiumColors.isTeal),
                          const SizedBox(height: 10),
                          const Text(
                            'لا توجد كشوف رصد معلقة من أعضاء هيئة التدريس حالياً',
                            style: TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 14.5),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'كيف يرسل دكتور المادة درجاته للكنترول؟\n'
                            '1. اضغط زر «تنزيل ملف بوابة الأساتذة (.html)» وأرسله للدكتور (على واتساب أو الإيميل).\n'
                            '2. يفتح الدكتور الملف على موبايله أو اللابتوب، ويختار الفرقة والمادة فيظهر له طلابه تلقائياً.\n'
                            '3. يرصد الدرجات ويضغط «إرسال للكنترول» — فتصل هنا فوراً لتعتمدها بضغطة زر!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                                height: 1.6),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                                backgroundColor: PremiumColors.isTeal),
                            onPressed: _downloadDoctorPortalFile,
                            icon: const Icon(Icons.file_download_rounded,
                                size: 18),
                            label: const Text(
                                'تنزيل ملف بوابة الأساتذة الآن (doctor_portal.html)'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: _submissions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final sub = _submissions[i];
                      final entries = (sub['entries'] as List?) ?? [];
                      final modeLabel = sub['grading_mode'] == 'SECRET_WRITTEN'
                          ? 'تحريري سري (60)'
                          : 'أعمال السنة (40)';

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: widget.isDark
                              ? const Color(0xFF0B1324)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: PremiumColors.isTeal.withOpacity(0.45)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${sub['course_code']} — ${sub['course_name']} ($modeLabel)',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'أستاذ المادة: ${sub['instructor_name'] ?? "غير محدد"} • عدد السجلات: ${entries.length} طالب',
                                    style: const TextStyle(
                                        fontSize: 11.5, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton(
                              onPressed: canEdit
                                  ? () async {
                                      await SupabaseService
                                          .rejectDoctorSubmission(
                                              sub['id'].toString());
                                      await _loadSubmissions();
                                    }
                                  : null,
                              child: const Text('رفض',
                                  style: TextStyle(
                                      color: PremiumColors.dangerRuby)),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor:
                                      PremiumColors.successEmerald),
                              onPressed: canEdit
                                  ? () async {
                                      final count = await SupabaseService
                                          .approveAndMergeDoctorSubmission(sub);
                                      widget.onMerged();
                                      await _loadSubmissions();
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                                '✅ تم اعتماد ودمج ($count) درجة في الكنترول بنجاح!'),
                                            backgroundColor:
                                                PremiumColors.successEmerald,
                                          ),
                                        );
                                      }
                                    }
                                  : null,
                              icon: const Icon(Icons.check_circle_rounded,
                                  size: 16),
                              label: const Text('اعتماد ودمج'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق')),
      ],
    );
  }
}

/// 5. نافذة استعادة قاعدة البيانات من ملف JSON
void showRestoreBackupDialog({
  required BuildContext context,
  required VoidCallback onRestored,
}) {
  final textController = TextEditingController();
  String? statusMessage;
  bool isSuccess = false;
  bool isProcessing = false;

  showDialog(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          void processJson(String content) {
            if (content.trim().isEmpty) return;
            setDialogState(() => isProcessing = true);

            final result = DatabaseService.restoreDatabaseFromJson(content);
            setDialogState(() {
              isProcessing = false;
              if (result['success'] == true) {
                isSuccess = true;
                statusMessage =
                    '✅ تم التعرف بنجاح على النسخة:\n'
                    '• الطلاب: ${result['studentsCount']} طالب\n'
                    '• المقررات: ${result['coursesCount']} مقرراً\n'
                    '• العام الجامعي: ${result['year']} (${result['semester']})';
              } else {
                isSuccess = false;
                statusMessage = '❌ ${result['message']}';
              }
            });
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PremiumColors.csBlue.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.settings_backup_restore_rounded,
                      color: PremiumColors.csBlue),
                ),
                const SizedBox(width: 12),
                const Text('استعادة قاعدة بيانات الكنترول (JSON Backup)',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            content: SizedBox(
              width: 580,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: isProcessing
                          ? null
                          : () async {
                              final content = await pickJsonFile();
                              if (content != null && content.isNotEmpty) {
                                textController.text = content;
                                processJson(content);
                              }
                            },
                      icon: const Icon(Icons.file_open_rounded),
                      label: const Text(
                          '📂 اختيار ملف النسخة الاحتياطية من الجهاز (.json)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: textController,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText:
                            'أو الصق محتوى ملف النسخة هنا مباشرة (Ctrl + V)...',
                      ),
                      onChanged: (txt) => processJson(txt),
                    ),
                    const SizedBox(height: 12),
                    if (statusMessage != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isSuccess
                              ? PremiumColors.successEmerald.withOpacity(0.12)
                              : Colors.red.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSuccess
                                ? PremiumColors.successEmerald
                                : Colors.red,
                          ),
                        ),
                        child: Text(statusMessage!,
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('إلغاء'),
              ),
              FilledButton.icon(
                onPressed: isSuccess
                    ? () {
                        Navigator.pop(dialogCtx);
                        onRestored();
                      }
                    : null,
                icon: const Icon(Icons.check_circle_rounded),
                label: const Text('تأكيد الاسترجاع'),
                style: FilledButton.styleFrom(
                    backgroundColor: PremiumColors.successEmerald),
              ),
            ],
          );
        },
      );
    },
  );
}

/// 6. نافذة إضافة أو تعديل طالب بالكامل
void showFullStudentEditDialog({
  required BuildContext context,
  required List<CourseMetadata> allCourses,
  StudentRecord? studentToEdit,
  required VoidCallback onSaved,
}) {
  final isNew = studentToEdit == null;
  final settings = DatabaseService.settings;
  final activeDepts = settings.activeDepartments;

  final idCtrl =
      TextEditingController(text: isNew ? '' : studentToEdit.id.toString());
  final nameCtrl =
      TextEditingController(text: isNew ? '' : studentToEdit.name);
  final prevHoursCtrl = TextEditingController(
      text: isNew ? '0' : studentToEdit.previousEarnedHours.toString());
  final prevCgpaCtrl = TextEditingController(
      text: isNew ? '2.500' : studentToEdit.previousCgpa.toStringAsFixed(3));
  final probCountCtrl = TextEditingController(
      text: isNew ? '0' : studentToEdit.consecutiveProbationCount.toString());

  String department = isNew
      ? activeDepts.first.code
      : (activeDepts.any((d) => d.code == studentToEdit.department)
          ? studentToEdit.department
          : activeDepts.first.code);
  String status = isNew ? 'مستجد' : studentToEdit.status;
  final Set<String> selectedCourses = isNew
      ? allCourses
          .where((c) => c.departments.contains(department))
          .map((c) => c.name)
          .toSet()
      : studentToEdit.enrolledCourses.toSet();

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        int currentRegHours = 0;
        for (final cName in selectedCourses) {
          final found = allCourses.where((c) => c.name == cName);
          if (found.isNotEmpty) currentRegHours += found.first.creditHours;
        }

        final prevHrs = int.tryParse(prevHoursCtrl.text.trim()) ?? 0;
        final prevGpa = double.tryParse(prevCgpaCtrl.text.trim()) ?? 2.0;
        final int maxAllowed = (prevHrs > 0 && prevGpa < 2.0)
            ? 14
            : ((prevHrs > 0 && prevGpa >= 3.0) ? 21 : 18);
        final bool isOverload = currentRegHours > maxAllowed;

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            isNew
                ? 'قيد طالب جديد في الكنترول'
                : 'تعديل سجل ومقررات الطالب [${studentToEdit.id}]',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: idCtrl,
                          enabled: isNew,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'رقم الجلوس (ID) *'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 4,
                        child: TextFormField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                              labelText: 'اسم الطالب رباعي *'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (settings.hasSpecialization) ...[
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: department,
                            decoration:
                                const InputDecoration(labelText: 'الشعبة'),
                            items: activeDepts
                                .map((d) => DropdownMenuItem(
                                      value: d.code,
                                      child: Text('${d.name} (${d.code})'),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => department = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: status,
                          decoration:
                              const InputDecoration(labelText: 'حالة القيد'),
                          items: const [
                            DropdownMenuItem(
                                value: 'مستجد', child: Text('مستجد')),
                            DropdownMenuItem(
                                value: 'باقي للاعادة',
                                child: Text('باقي للإعادة')),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => status = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: prevHoursCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setModalState(() {}),
                          decoration: const InputDecoration(
                              labelText: 'الساعات المكتسبة السابقة'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: prevCgpaCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setModalState(() {}),
                          decoration: const InputDecoration(
                              labelText: 'المعدل التراكمي السابق (CGPA)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: probCountCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'الإنذارات المتتالية'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isOverload
                          ? PremiumColors.dangerRuby.withOpacity(0.14)
                          : PremiumColors.isTeal.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isOverload
                            ? PremiumColors.dangerRuby
                            : PremiumColors.isTeal,
                      ),
                    ),
                    child: Text(
                      'الساعات المسجلة: $currentRegHours ساعة (الحد الأقصى المسموح: $maxAllowed ساعة)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: isOverload
                            ? PremiumColors.dangerRuby
                            : PremiumColors.isTeal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: allCourses.map((c) {
                      final isSel = selectedCourses.contains(c.name);
                      return FilterChip(
                        label: Text('${c.code} - ${c.name} (${c.creditHours}س)',
                            style: const TextStyle(fontSize: 11.5)),
                        selected: isSel,
                        onSelected: (val) {
                          setModalState(() {
                            if (val) {
                              selectedCourses.add(c.name);
                            } else {
                              selectedCourses.remove(c.name);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (!isNew)
              TextButton.icon(
                onPressed: () {
                  DatabaseService.deleteStudent(studentToEdit.id);
                  onSaved();
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.delete_outline_rounded,
                    color: PremiumColors.dangerRuby),
                label: const Text('حذف الطالب',
                    style: TextStyle(color: PremiumColors.dangerRuby)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: PremiumColors.successEmerald),
              onPressed: () {
                final sid = int.tryParse(idCtrl.text.trim());
                final sName = nameCtrl.text.trim();
                if (sid == null || sName.isEmpty) return;

                final rec = StudentRecord(
                  id: sid,
                  name: sName,
                  department: department,
                  status: status,
                  levelLabel: status == 'مستجد'
                      ? '${settings.levelNameAr} $department'
                      : '${settings.levelNameAr} باقي $department',
                  previousEarnedHours: prevHrs,
                  previousCgpa: prevGpa,
                  registeredHours: currentRegHours,
                  enrolledCourses: selectedCourses.toList(),
                  consecutiveProbationCount:
                      int.tryParse(probCountCtrl.text.trim()) ?? 0,
                );

                if (isNew) {
                  DatabaseService.addStudent(rec);
                } else {
                  DatabaseService.updateStudent(rec);
                }
                onSaved();
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.save_rounded),
              label: const Text('حفظ بيانات الطالب'),
            ),
          ],
        );
      },
    ),
  );
}

/// 7. نافذة الاستيراد الجماعي للطلاب والمقررات من Excel
void showFullBulkStudentsImportDialog({
  required BuildContext context,
  required List<CourseMetadata> allCourses,
  required VoidCallback onImported,
}) {
  final textCtrl = TextEditingController();
  bool replaceAll = false;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('الاستيراد الجماعي لقيد الطلاب والمقررات من Excel',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final html = ReportService
                              .buildStudentsImportTemplateExcelHtml(
                            academicYear: DatabaseService.academicYear,
                            semesterName: DatabaseService.semesterName,
                          );
                          ReportService.downloadDocument(
                            content: html,
                            fileName: 'نموذج_قيد_الطلاب_والمقررات.xls',
                            mimeType: 'application/vnd.ms-excel',
                          );
                        },
                        icon: const Icon(Icons.download_rounded, size: 17),
                        label: const Text('1. تنزيل نموذج الإكسيل الفارغ'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.isTeal),
                        onPressed: () async {
                          final content = await ReportService.pickFileContent();
                          if (content != null && content.isNotEmpty) {
                            textCtrl.text = content;
                          }
                        },
                        icon: const Icon(Icons.file_open_rounded, size: 17),
                        label: const Text('2. اختيار ملف الإكسيل (.xls)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: textCtrl,
                  maxLines: 7,
                  decoration: const InputDecoration(
                    hintText:
                        'أو انسخ الصفوف من Excel والصقها هنا مباشرة (Ctrl + V)...',
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: replaceAll,
                  activeColor: PremiumColors.dangerRuby,
                  title: const Text(
                    'استبدال الدفعة الحالية بالكامل (Replace All)',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  onChanged: (v) => setModalState(() => replaceAll = v),
                ),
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
              final coursesCopy = List<CourseMetadata>.from(allCourses);
              final parsed = ReportService.parseStudentsFromText(
                rawText: textCtrl.text,
                allCourses: coursesCopy,
              );
              if (parsed.isNotEmpty) {
                DatabaseService.importStudentsBatch(parsed,
                    replaceAll: replaceAll);
                onImported();
                Navigator.pop(ctx);
              }
            },
            icon: const Icon(Icons.check_circle_rounded),
            label: const Text('اعتماد واستيراد الطلاب'),
          ),
        ],
      ),
    ),
  );
}

/// 8. الإدارة الكاملة للأرقام السرية وفك الشفرة
void showFullSecretNumbersDialog({
  required BuildContext context,
  required CourseMetadata course,
  required List<StudentRecord> enrolledStudents,
  required VoidCallback onUpdated,
}) {
  final startCtrl = TextEditingController(text: '1001');
  final secretScoresCtrl = TextEditingController();
  bool randomize = true;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final hasSecrets = DatabaseService.hasSecretNumbers(course.name);
        final gradesMap = DatabaseService.getGradesForCourse(course.name);

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'نظام الترقيم السري وفك الشفرة — ${course.name} (${course.code})',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
          ),
          content: SizedBox(
            width: 660,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 150,
                        child: TextFormField(
                          controller: startCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'بداية الترقيم السري'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: randomize,
                          title: const Text('توزيع عشوائي (موصى به)',
                              style: TextStyle(fontSize: 12.5)),
                          onChanged: (v) =>
                              setModalState(() => randomize = v ?? true),
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFB45309)),
                        onPressed: () {
                          DatabaseService.generateSecretNumbersForCourse(
                            courseName: course.name,
                            startingNumber:
                                int.tryParse(startCtrl.text.trim()) ?? 1001,
                            randomize: randomize,
                          );
                          setModalState(() {});
                          onUpdated();
                        },
                        icon: const Icon(Icons.shuffle_rounded, size: 17),
                        label: Text(
                            hasSecrets ? 'إعادة توليد الشفرة' : 'توليد الشفرة'),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: hasSecrets
                              ? () {
                                  final html = ReportService
                                      .buildSecretGradingSheetExcelHtml(
                                    course: course,
                                    enrolledStudents: enrolledStudents,
                                    gradesMap: gradesMap,
                                    academicYear: DatabaseService.academicYear,
                                    semesterName: DatabaseService.semesterName,
                                  );
                                  ReportService.downloadDocument(
                                    content: html,
                                    fileName:
                                        'كشف_الرصد_السري_للدكتور_${course.code}.xls',
                                    mimeType: 'application/vnd.ms-excel',
                                  );
                                }
                              : null,
                          icon: const Icon(Icons.visibility_off_rounded,
                              size: 17),
                          label: const Text('كشف الرصد السري (بدون أسماء)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: PremiumColors.dangerRuby),
                          onPressed: hasSecrets
                              ? () {
                                  final html = ReportService
                                      .buildSecretDecryptionKeyExcelHtml(
                                    course: course,
                                    enrolledStudents: enrolledStudents,
                                    gradesMap: gradesMap,
                                    academicYear: DatabaseService.academicYear,
                                    semesterName: DatabaseService.semesterName,
                                  );
                                  ReportService.downloadDocument(
                                    content: html,
                                    fileName:
                                        'سري_جدا_مفتاح_فك_الشفرة_${course.code}.xls',
                                    mimeType: 'application/vnd.ms-excel',
                                  );
                                }
                              : null,
                          icon: const Icon(Icons.lock_person_rounded, size: 17),
                          label: const Text('مفتاح فك الشفرة (خاص بالكنترول)'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  TextField(
                    controller: secretScoresCtrl,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText:
                          'الصق عمودي [الرقم السري] و [الدرجة من 60] من Excel هنا...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: PremiumColors.successEmerald),
                    onPressed: hasSecrets
                        ? () {
                            final parsed = ReportService.parseSecretGradesText(
                                secretScoresCtrl.text);
                            final matched =
                                DatabaseService.applySecretGradesBatch(
                              courseName: course.name,
                              secretToScoreMap: parsed,
                            );
                            onUpdated();
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    '🔓 تم فك شفرة ورصد درجات التحريري لعدد ($matched) طالب بنجاح!'),
                                backgroundColor: PremiumColors.successEmerald,
                              ),
                            );
                          }
                        : null,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: const Text('فك الشفرة وترحيل الدرجات لأرقام الجلوس'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
          ],
        );
      },
    ),
  );
}

/// 9. نافذة المزامنة السحابية الحية ونشر النتائج للطلاب (Supabase Manager)
void showFullSupabaseSyncDialog({
  required BuildContext context,
  required VoidCallback onStateUpdated,
}) {
  final urlCtrl = TextEditingController(text: SupabaseService.projectUrl);
  final keyCtrl = TextEditingController(text: SupabaseService.anonKey);
  bool isBusy = false;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final connected = SupabaseService.isConnected;
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(
                connected ? Icons.bolt_rounded : Icons.cloud_sync_rounded,
                color: connected ? const Color(0xFF10B981) : Colors.amber,
                size: 26,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'المزامنة السحابية الحية ونشر النتائج للطلاب (Supabase)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (connected
                              ? PremiumColors.successEmerald
                              : Colors.amber)
                          .withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: connected
                            ? PremiumColors.successEmerald
                            : Colors.amber,
                      ),
                    ),
                    child: Text(
                      connected
                          ? '✅ متصل بالسيرفر السحابي | آخر مزامنة: ${SupabaseService.lastSyncTimestamp ?? "الآن"}'
                          : '⚠️ غير متصل بالسيرفر السحابي حالياً (يعمل أوفلاين محلياً)',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  if (SupabaseService.lastError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      SupabaseService.lastError!,
                      style: const TextStyle(
                          color: PremiumColors.dangerRuby, fontSize: 11.5),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Supabase Project URL'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: keyCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Supabase Anon Public Key'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.successEmerald),
                        onPressed: isBusy
                            ? null
                            : () async {
                                setModalState(() => isBusy = true);
                                await SupabaseService.connectAndVerify(
                                  url: urlCtrl.text,
                                  key: keyCtrl.text,
                                );
                                setModalState(() => isBusy = false);
                                onStateUpdated();
                              },
                        icon: const Icon(Icons.check_circle_rounded, size: 17),
                        label: const Text('حفظ والاتصال بالسيرفر'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: (!connected || isBusy)
                            ? null
                            : () async {
                                setModalState(() => isBusy = true);
                                await SupabaseService.pushActiveControlState();
                                setModalState(() => isBusy = false);
                                onStateUpdated();
                              },
                        icon: const Icon(Icons.cloud_upload_rounded, size: 17),
                        label: const Text('رفع ومزامنة الآن'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: (!connected || isBusy)
                            ? null
                            : () async {
                                setModalState(() => isBusy = true);
                                await SupabaseService.pullActiveControlState();
                                setModalState(() => isBusy = false);
                                onStateUpdated();
                              },
                        icon:
                            const Icon(Icons.cloud_download_rounded, size: 17),
                        label: const Text('سحب من السحابة'),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.csBlue),
                        onPressed: (!connected || isBusy)
                            ? null
                            : () async {
                                setModalState(() => isBusy = true);
                                final res = await SupabaseService
                                    .publishResultsToCloud();
                                setModalState(() => isBusy = false);
                                onStateUpdated();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(res.message),
                                      backgroundColor: res.success
                                          ? PremiumColors.successEmerald
                                          : PremiumColors.dangerRuby,
                                    ),
                                  );
                                }
                              },
                        icon: const Icon(Icons.public_rounded, size: 17),
                        label: const Text('نشر النتيجة للطلاب'),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: SupabaseService.autoSyncEnabled,
                    title: const Text('المزامنة التلقائية في الخلفية عند التعديل',
                        style: TextStyle(fontSize: 12.5)),
                    onChanged: (v) async {
                      await SupabaseService.setAutoSync(v);
                      setModalState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: SupabaseService.realtimeEnabled,
                    title: const Text(
                        'استقبال تحديثات الأجهزة الأخرى لحظياً (Realtime)',
                        style: TextStyle(fontSize: 12.5)),
                    onChanged: (v) async {
                      await SupabaseService.setRealtimeEnabled(v);
                      setModalState(() {});
                    },
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(
                          text: SupabaseService.setupSqlScript));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              '📋 تم نسخ كود SQL المحدث إلى الحافظة! الصقه في SQL Editor داخل Supabase.'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text(
                        'نسخ كود SQL (شامل بوابة الأساتذة والطلاب)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
          ],
        );
      },
    ),
  );
}