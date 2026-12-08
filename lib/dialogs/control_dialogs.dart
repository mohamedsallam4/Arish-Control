// lib/dialogs/control_dialogs.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/file_download_helper.dart';
import '../services/google_drive_service.dart';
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

/// 2. نافذة استعادة نسخة احتياطية JSON أو تحديث المقررات والدكاترة
void showRestoreBackupDialog({
  required BuildContext context,
  required VoidCallback onRestored,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final jsonCtrl = TextEditingController();
  String? previewMessage;
  bool isPreviewValid = false;

  void analyzeInput(String raw, void Function(void Function()) setModalState) {
    final clean = raw.trim();
    if (clean.isEmpty) {
      setModalState(() {
        previewMessage = null;
        isPreviewValid = false;
      });
      return;
    }
    try {
      final decoded = jsonDecode(clean);
      if (decoded is List) {
        setModalState(() {
          isPreviewValid = true;
          previewMessage =
              '✅ تم التعرف على قائمة مقررات (${decoded.length} مقرر) لتحديث المواد والدكاترة مع الحفاظ على الطلاب والدرجات.';
        });
        return;
      }
      if (decoded is Map) {
        var map = Map<String, dynamic>.from(decoded);
        if (!map.containsKey('students') &&
            !map.containsKey('courses') &&
            map['payload'] is Map) {
          map = Map<String, dynamic>.from(map['payload'] as Map);
        }
        if (map['courses'] is List &&
            (!map.containsKey('students') || map['coursesOnly'] == true)) {
          final cLen = (map['courses'] as List).length;
          setModalState(() {
            isPreviewValid = true;
            previewMessage =
                '✅ ملف تحديث مقررات ودكاترة فقط ($cLen مقرر) — سيتم التحديث دون المساس ببيانات الطلاب أو الدرجات.';
          });
          return;
        }
        if (map['students'] is List && map['courses'] is List) {
          final sLen = (map['students'] as List).length;
          final cLen = (map['courses'] as List).length;
          final yr = map['academicYear']?.toString() ?? '';
          setModalState(() {
            isPreviewValid = true;
            previewMessage =
                '✅ نسخة قاعدة بيانات كاملة صالحة: الطلاب ($sLen طالب) • المقررات ($cLen مقرر) ${yr.isNotEmpty ? "• العام: $yr" : ""}';
          });
          return;
        }
      }
      setModalState(() {
        isPreviewValid = false;
        previewMessage =
            '⚠️ الملف لا يحتوي على بنية بيانات الكنترول المطلوبة.';
      });
    } catch (e) {
      setModalState(() {
        isPreviewValid = false;
        previewMessage = '❌ صيغة JSON غير مكتملة أو غير صالحة.';
      });
    }
  }

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.settings_backup_restore_rounded,
                color: PremiumColors.csBlue, size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'استعادة نسخة قاعدة البيانات أو تحديث المقررات (JSON)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'يمكنك استرجاع نسخة احتياطية كاملة (.json) أو رفع ملف JSON مخصص لتحديث أسماء المواد والأكواد والدكاترة فقط دون المساس بالطلاب والدرجات:',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: PremiumColors.csBlue),
                      onPressed: () async {
                        final content = await pickJsonFile();
                        if (content != null && content.isNotEmpty) {
                          jsonCtrl.text = content;
                          analyzeInput(content, setModalState);
                        }
                      },
                      icon: const Icon(Icons.folder_open_rounded, size: 17),
                      label: const Text('اختيار ملف النسخة الاحتياطية (.json)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: () => DatabaseService.exportCoursesOnlyJson(),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('تنزيل JSON المقررات فقط',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                ],
              ),
              if (previewMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isPreviewValid
                            ? PremiumColors.successEmerald
                            : PremiumColors.dangerRuby)
                        .withOpacity(0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isPreviewValid
                          ? PremiumColors.successEmerald
                          : PremiumColors.dangerRuby,
                    ),
                  ),
                  child: Text(
                    previewMessage!,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: isPreviewValid
                          ? PremiumColors.successEmerald
                          : PremiumColors.dangerRuby,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: jsonCtrl,
                maxLines: 7,
                decoration: const InputDecoration(
                  hintText: 'أو الصق محتوى ملف الـ JSON هنا مباشرة...',
                ),
                onChanged: (v) => analyzeInput(v, setModalState),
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
            onPressed: jsonCtrl.text.trim().isEmpty
                ? null
                : () {
                    final res =
                        DatabaseService.restoreDatabaseFromJson(jsonCtrl.text);
                    if (res['success'] == true) {
                      Navigator.pop(ctx);
                      onRestored();
                      final isCoursesOnly = res['mode'] == 'courses_only';
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(isCoursesOnly
                              ? '✅ تم تحديث (${res['updatedCount']}) مقرر وإضافة (${res['addedCount']}) مقرر بنجاح!'
                              : '♻️ تم استرجاع (${res['studentsCount']}) طالب و(${res['coursesCount']}) مقرر بنجاح!'),
                          backgroundColor: PremiumColors.successEmerald,
                        ),
                      );
                    } else {
                      setModalState(() {
                        isPreviewValid = false;
                        previewMessage =
                            res['message']?.toString() ?? 'تعذر الاسترجاع';
                      });
                    }
                  },
            icon: const Icon(Icons.check_circle_rounded, size: 18),
            label: const Text('تأكيد الاسترجاع'),
          ),
        ],
      ),
    ),
  ).whenComplete(() => jsonCtrl.dispose());
}

/// 3. نافذة إدارة الأرقام السرية وفك الشفرة (Blind Grading)
void showFullSecretNumbersDialog({
  required BuildContext context,
  required CourseMetadata course,
  required List<StudentRecord> enrolledStudents,
  required VoidCallback onUpdated,
}) {
  final startNumCtrl = TextEditingController(text: '1001');
  final pasteSecretsCtrl = TextEditingController();
  bool randomize = true;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final grades = DatabaseService.getGradesForCourse(course.name);
        final hasSecrets = DatabaseService.hasSecretNumbers(course.name);

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.vpn_key_rounded,
                  color: Color(0xFFB45309), size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'الأرقام السرية وفك الشفرة — ${course.name} (${course.code})',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15.5),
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
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFB45309).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFB45309)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '1. توليد الأرقام السرية لكراسات الإجابة:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SizedBox(
                              width: 150,
                              child: TextFormField(
                                controller: startNumCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'بداية الترقيم السري'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            FilterChip(
                              label: Text(randomize
                                  ? 'توزيع عشوائي مشفر'
                                  : 'ترقيم متسلسل'),
                              selected: randomize,
                              onSelected: (v) =>
                                  setModalState(() => randomize = v),
                            ),
                            const Spacer(),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFB45309)),
                              onPressed: () {
                                final start =
                                    int.tryParse(startNumCtrl.text.trim()) ??
                                        1001;
                                DatabaseService.generateSecretNumbersForCourse(
                                  courseName: course.name,
                                  startingNumber: start,
                                  randomize: randomize,
                                );
                                setModalState(() {});
                                onUpdated();
                              },
                              icon: const Icon(Icons.shuffle_rounded, size: 17),
                              label: Text(hasSecrets
                                  ? 'إعادة توليد الأرقام السرية'
                                  : 'توليد الأرقام السرية الآن'),
                            ),
                          ],
                        ),
                        if (hasSecrets) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    final html = ReportService
                                        .buildSecretGradingSheetExcelHtml(
                                      course: course,
                                      enrolledStudents: enrolledStudents,
                                      gradesMap: grades,
                                      academicYear:
                                          DatabaseService.academicYear,
                                      semesterName:
                                          DatabaseService.semesterName,
                                    );
                                    ReportService.downloadDocument(
                                      content: html,
                                      fileName:
                                          'كشف_رصد_سري_${course.code}.xls',
                                      mimeType: 'application/vnd.ms-excel',
                                    );
                                  },
                                  icon: const Icon(Icons.description_rounded,
                                      size: 16),
                                  label: const Text(
                                      'تنزيل كشف الرصد السري للدكتور (Excel)'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: PremiumColors.dangerRuby,
                                    side: const BorderSide(
                                        color: PremiumColors.dangerRuby),
                                  ),
                                  onPressed: () {
                                    final html = ReportService
                                        .buildSecretDecryptionKeyExcelHtml(
                                      course: course,
                                      enrolledStudents: enrolledStudents,
                                      gradesMap: grades,
                                      academicYear:
                                          DatabaseService.academicYear,
                                      semesterName:
                                          DatabaseService.semesterName,
                                    );
                                    ReportService.downloadDocument(
                                      content: html,
                                      fileName:
                                          'كشف_فك_الشفرة_${course.code}.xls',
                                      mimeType: 'application/vnd.ms-excel',
                                    );
                                  },
                                  icon: const Icon(Icons.lock_person_rounded,
                                      size: 16),
                                  label: const Text(
                                      'كشف فك الشفرة للكنترول (سري)'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '2. فك الشفرة واستيراد درجات التحريري (الرقم السري ثم الدرجة من 60):',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          final txt = await ReportService.pickFileContent();
                          if (txt != null && txt.isNotEmpty) {
                            pasteSecretsCtrl.text = txt;
                          }
                        },
                        icon: const Icon(Icons.upload_file_rounded, size: 16),
                        label: const Text('استيراد ملف كشف الرصد السري'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: pasteSecretsCtrl,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText:
                          'الصق عمودي (الرقم السري ثم الدرجة من 60) من Excel هنا:\n1001\t48\n1002\t53',
                    ),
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
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: PremiumColors.successEmerald),
              onPressed: () {
                final map = ReportService.parseSecretGradesText(
                    pasteSecretsCtrl.text);
                if (map.isNotEmpty) {
                  final count = DatabaseService.applySecretGradesBatch(
                    courseName: course.name,
                    secretToScoreMap: map,
                  );
                  onUpdated();
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '🔓 تم فك الشفرة ورصد درجات التحريري لعدد ($count) طالب بنجاح!'),
                      backgroundColor: PremiumColors.successEmerald,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.lock_open_rounded, size: 17),
              label: const Text('فك الشفرة وحفظ الدرجات'),
            ),
          ],
        );
      },
    ),
  ).whenComplete(() {
    startNumCtrl.dispose();
    pasteSecretsCtrl.dispose();
  });
}

/// 4. نافذة استيراد الطلاب بالجملة من Excel (يدعم حتى 15 مادة مسجلة)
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
        title: const Row(
          children: [
            Icon(Icons.upload_file_rounded,
                color: PremiumColors.csBlue, size: 26),
            SizedBox(width: 10),
            Text(
              'استيراد وقيد الطلاب والمقررات المسجلة من Excel (حتى 15 مادة)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
            ),
          ],
        ),
        content: SizedBox(
          width: 660,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'نزّل نموذج شيت التسجيل (يدعم 15 مادة مسجلة لكل طالب) واملأه في Excel ثم ارفعه هنا أو الصق الصفوف مباشرة:',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final html =
                            ReportService.buildStudentsImportTemplateExcelHtml(
                          academicYear: DatabaseService.academicYear,
                          semesterName: DatabaseService.semesterName,
                        );
                        ReportService.downloadDocument(
                          content: html,
                          fileName: 'نموذج_قيد_الطلاب_15_مادة.xls',
                          mimeType: 'application/vnd.ms-excel',
                        );
                      },
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('تنزيل شيت التسجيل (15 مادة)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: PremiumColors.csBlue),
                      onPressed: () async {
                        final content = await ReportService.pickFileContent();
                        if (content != null && content.isNotEmpty) {
                          textCtrl.text = content;
                        }
                      },
                      icon: const Icon(Icons.file_open_rounded, size: 16),
                      label: const Text('اختيار ملف Excel (.xls / .csv)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: replaceAll,
                title: const Text(
                  'إحلال كامل للدفعة الحالية (حذف الطلاب السابقين واستبدالهم بالملف)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'عند الإيقاف: يتم دمج الطلاب الجدد وتحديث مقررات الطلاب الموجودين.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                onChanged: (v) => setModalState(() => replaceAll = v),
              ),
              TextField(
                controller: textCtrl,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText: 'أو الصق بيانات شيت الطلاب من Excel هنا (Ctrl + V)...',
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
                backgroundColor: PremiumColors.successEmerald),
            onPressed: () {
              final mutableCourses = List<CourseMetadata>.from(allCourses);
              final parsed = ReportService.parseStudentsFromText(
                rawText: textCtrl.text,
                allCourses: mutableCourses,
              );
              if (parsed.isNotEmpty) {
                DatabaseService.importStudentsBatch(parsed,
                    replaceAll: replaceAll);
                onImported();
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        '✅ تم استيراد وقيد (${parsed.length}) طالب ومقرراتهم بنجاح!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              }
            },
            icon: const Icon(Icons.check_circle_rounded, size: 18),
            label: const Text('استيراد وحفظ الطلاب'),
          ),
        ],
      ),
    ),
  ).whenComplete(() => textCtrl.dispose());
}

/// 5. نافذة إضافة أو تعديل بيانات طالب ومقرراته المسجلة
void showFullStudentEditDialog({
  required BuildContext context,
  required List<CourseMetadata> allCourses,
  StudentRecord? studentToEdit,
  required VoidCallback onSaved,
}) {
  final isNew = studentToEdit == null;
  final activeDepts = DatabaseService.settings.activeDepartments;

  final idCtrl =
      TextEditingController(text: isNew ? '' : studentToEdit.id.toString());
  final nameCtrl =
      TextEditingController(text: isNew ? '' : studentToEdit.name);
  final prevHoursCtrl = TextEditingController(
      text: isNew ? '0' : studentToEdit.previousEarnedHours.toString());
  final prevCgpaCtrl = TextEditingController(
      text: isNew ? '2.000' : studentToEdit.previousCgpa.toStringAsFixed(3));

  String selectedDept = (!isNew &&
          activeDepts.any((d) => d.code == studentToEdit.department))
      ? studentToEdit.department
      : activeDepts.first.code;
  const validStatuses = ['مستجد', 'باقي للاعادة', 'باقي لائحة قديمة'];
  String selectedStatus =
      (!isNew && validStatuses.contains(studentToEdit.status))
          ? studentToEdit.status
          : 'مستجد';
  final Set<String> selectedCourses =
      isNew ? <String>{} : studentToEdit.enrolledCourses.toSet();

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final int regHours = allCourses
            .where((c) => selectedCourses.contains(c.name))
            .fold<int>(0, (sum, c) => sum + c.creditHours);

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(isNew ? Icons.person_add_rounded : Icons.edit_note_rounded,
                  color: PremiumColors.csBlue, size: 25),
              const SizedBox(width: 10),
              Text(
                isNew
                    ? 'قيد طالب جديد'
                    : 'تعديل سجل الطالب: ${studentToEdit.name}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
              ),
            ],
          ),
          content: SizedBox(
            width: 640,
            height: 480,
            child: Column(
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
                        decoration:
                            const InputDecoration(labelText: 'رقم الجلوس *'),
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: selectedDept,
                        decoration: const InputDecoration(labelText: 'الشعبة'),
                        items: activeDepts
                            .map((d) => DropdownMenuItem(
                                value: d.code,
                                child: Text('${d.name} (${d.code})')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => selectedDept = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: selectedStatus,
                        decoration:
                            const InputDecoration(labelText: 'حالة القيد'),
                        items: const [
                          DropdownMenuItem(
                              value: 'مستجد', child: Text('مستجد')),
                          DropdownMenuItem(
                              value: 'باقي للاعادة',
                              child: Text('باقي للإعادة')),
                          DropdownMenuItem(
                              value: 'باقي لائحة قديمة',
                              child: Text('باقي لائحة قديمة')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setModalState(() => selectedStatus = v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: prevHoursCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'ساعات مكتسبة سابقة'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: prevCgpaCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'CGPA السابق'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'المقررات المسجلة للطالب هذا الفصل:',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: PremiumColors.csBlue.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'الساعات المسجلة: $regHours ساعة (${selectedCourses.length} مقرر)',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: PremiumColors.csBlue),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.builder(
                    itemCount: allCourses.length,
                    itemBuilder: (context, i) {
                      final c = allCourses[i];
                      final checked = selectedCourses.contains(c.name);
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Text('${c.code} — ${c.name}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12)),
                        subtitle: Text(
                            '${c.creditHours} ساعات • ${c.instructor}',
                            style: const TextStyle(fontSize: 11)),
                        onChanged: (v) {
                          setModalState(() {
                            if (v == true) {
                              selectedCourses.add(c.name);
                            } else {
                              selectedCourses.remove(c.name);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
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
                final nameInput = nameCtrl.text.trim();
                if (nameInput.isEmpty) return;

                int? sid = int.tryParse(idCtrl.text.trim());
                if (sid == null) {
                  final existingIds =
                      DatabaseService.getStudents().map((s) => s.id).toSet();
                  int autoId = 9001;
                  while (existingIds.contains(autoId)) {
                    autoId++;
                  }
                  sid = autoId;
                }

                final levelAr = DatabaseService.settings.levelNameAr;
                final rec = StudentRecord(
                  id: sid,
                  name: nameInput,
                  department: selectedDept,
                  status: selectedStatus,
                  levelLabel: selectedStatus == 'مستجد'
                      ? '$levelAr $selectedDept'
                      : '$levelAr $selectedStatus $selectedDept',
                  previousEarnedHours:
                      int.tryParse(prevHoursCtrl.text.trim()) ?? 0,
                  previousCgpa:
                      double.tryParse(prevCgpaCtrl.text.trim()) ?? 2.0,
                  registeredHours: regHours,
                  enrolledCourses: selectedCourses.toList(),
                  consecutiveProbationCount:
                      studentToEdit?.consecutiveProbationCount ?? 0,
                );

                if (isNew) {
                  DatabaseService.addStudent(rec);
                } else {
                  DatabaseService.updateStudent(rec);
                }
                onSaved();
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.save_rounded, size: 18),
              label: const Text('حفظ بيانات الطالب'),
            ),
          ],
        );
      },
    ),
  ).whenComplete(() {
    idCtrl.dispose();
    nameCtrl.dispose();
    prevHoursCtrl.dispose();
    prevCgpaCtrl.dispose();
  });
}

/// نافذة استيراد ودمج طلاب مقرر محدد (يدعم تنزيل شيت المقرر، إضافة طلاب جدد بالاسم فقط أو بكود، وإعادة رفعه)
void showCourseRosterImportDialog({
  required BuildContext context,
  required CourseMetadata course,
  required List<StudentRecord> allStudents,
  required VoidCallback onImported,
}) {
  final textCtrl = TextEditingController();
  int previewCount = 0;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: PremiumColors.isTeal.withOpacity(0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.group_add_rounded,
                  color: PremiumColors.isTeal, size: 25),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إدارة ورفع طلاب مقرر: ${course.name} (${course.code})',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const Text(
                    'إضافة طلاب محولين من مستويات أخرى بالاسم فقط أو ببياناتهم الكاملة وتسجيلهم في هذا المقرر',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 650,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PremiumColors.csBlue.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: PremiumColors.csBlue.withOpacity(0.4)),
                ),
                child: const Text(
                  '💡 مرونة كاملة: يمكنك تنزيل شيت طلاب المقرر، كتابة أسماء الطلاب الجدد في الصفوف الفارغة (حتى لو كتبت الاسم فقط بدون رقم جلوس أو قسم)، ثم رفع الشيت هنا ليُحفظوا ضمن طلاب المستوى ومسجلين في هذه المادة تلقائياً.',
                  style: TextStyle(fontSize: 11.5, height: 1.5),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final html = ReportService.buildSingleCourseRosterExcel(
                          course: course,
                          allStudents: allStudents,
                          academicYear: DatabaseService.academicYear,
                          semesterName: DatabaseService.semesterName,
                        );
                        ReportService.downloadDocument(
                          content: html,
                          fileName: 'كشف_طلاب_${course.code}.xls',
                          mimeType: 'application/vnd.ms-excel',
                        );
                      },
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('1. تنزيل شيت طلاب المقرر'),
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
                          final parsed =
                              ReportService.parseCourseRosterStudentsFromText(
                            rawText: content,
                            targetCourse: course,
                            existingStudents: allStudents,
                          );
                          setModalState(() => previewCount = parsed.length);
                        }
                      },
                      icon: const Icon(Icons.upload_file_rounded, size: 17),
                      label: const Text('2. رفع شيت المقرر بعد الإضافة'),
                    ),
                  ),
                ],
              ),
              if (previewCount > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: PremiumColors.successEmerald.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PremiumColors.successEmerald),
                  ),
                  child: Text(
                    '✅ تم التعرف على ($previewCount) طالب في كشف مقرر [${course.name}] وجاهزون للحفظ والربط.',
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
                  hintText:
                      'أو اكتب/الصق أسماء الطلاب الجدد هنا مباشرة (سطر لكل طالب — الاسم فقط أو الاسم ورقم الجلوس)...',
                ),
                onChanged: (v) {
                  final parsed =
                      ReportService.parseCourseRosterStudentsFromText(
                    rawText: v,
                    targetCourse: course,
                    existingStudents: allStudents,
                  );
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
              final parsed = ReportService.parseCourseRosterStudentsFromText(
                rawText: textCtrl.text,
                targetCourse: course,
                existingStudents: allStudents,
              );
              if (parsed.isNotEmpty) {
                DatabaseService.importStudentsBatch(parsed, replaceAll: false);
                onImported();
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        '✅ تم تسجيل وربط (${parsed.length}) طالب بمقرر [${course.name}] بنجاح!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              }
            },
            icon: const Icon(Icons.check_circle_rounded, size: 18),
            label: const Text('حفظ وربط الطلاب بالمقرر'),
          ),
        ],
      ),
    ),
  ).whenComplete(() => textCtrl.dispose());
}

/// 6. نافذة الفاحص الذكي وتشميع النتيجة (Pre-Lock Anomaly Audit & Lock)
void showPreLockAnomalyDialog({
  required BuildContext context,
  required bool isDark,
  required VoidCallback onLockedSuccess,
}) {
  final anomalies = DatabaseService.runPreLockAnomalyAudit();
  final actorCtrl =
      TextEditingController(text: DatabaseService.settings.controlHeadName);
  final notesCtrl =
      TextEditingController(text: 'تمت المراجعة والاعتماد من لجنة الكنترول');
  final pinCtrl = TextEditingController();
  String? pinError;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.lock_rounded, color: PremiumColors.dangerRuby, size: 26),
            SizedBox(width: 10),
            Text(
              'الفاحص الذكي وتشميع واعتماد النتيجة نهائياً',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
            ),
          ],
        ),
        content: SizedBox(
          width: 680,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (anomalies.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: PremiumColors.successEmerald.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PremiumColors.successEmerald),
                    ),
                    child: const Text(
                      '✅ الفاحص الذكي: لم يتم رصد أي تضارب أو نقص في درجات الطلاب والأرقام السرية.',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: PremiumColors.successEmerald),
                    ),
                  )
                else ...[
                  Text(
                    '⚠️ تنبيهات الفاحص الذكي قبل التشميع (${anomalies.length} ملاحظة):',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: PremiumColors.goldBright),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 160,
                    child: ListView.separated(
                      itemCount: anomalies.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        final a = anomalies[i];
                        final col = a.severity == 'CRITICAL'
                            ? PremiumColors.dangerRuby
                            : PremiumColors.goldBright;
                        return Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: col.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: col.withOpacity(0.5)),
                          ),
                          child: Text(
                            '• ${a.title}: ${a.details}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: actorCtrl,
                  decoration: const InputDecoration(
                      labelText: 'اسم المسؤول عن الاعتماد والتشميع'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: notesCtrl,
                  decoration:
                      const InputDecoration(labelText: 'ملاحظات قرار التشميع'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: pinCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'الرمز السري لرئيس لجنة الكنترول *',
                    prefixIcon: Icon(Icons.key_rounded),
                  ),
                ),
                if (pinError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    pinError!,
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
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.dangerRuby),
            onPressed: () {
              final ok = DatabaseService.lockResult(
                actor: actorCtrl.text,
                pin: pinCtrl.text,
                notes: notesCtrl.text,
              );
              if (ok) {
                Navigator.pop(ctx);
                onLockedSuccess();
              } else {
                setModalState(() {
                  pinError = '❌ الرمز السري لرئيس الكنترول غير صحيح!';
                });
              }
            },
            icon: const Icon(Icons.lock_rounded, size: 17),
            label: const Text('تأكيد وتشميع النتيجة'),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    actorCtrl.dispose();
    notesCtrl.dispose();
    pinCtrl.dispose();
  });
}

/// 7. نافذة مدقق متطلبات التخرج وإخلاء الطرف الأكاديمي (Graduation Audit)
void showGraduationAuditDialog({
  required BuildContext context,
  required bool isDark,
  required String departmentFilter,
}) {
  final results =
      DatabaseService.runGraduationAudit(department: departmentFilter);
  final eligibleCount = results.where((r) => r.isEligible).length;

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          const Icon(Icons.school_rounded,
              color: PremiumColors.successEmerald, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'تدقيق متطلبات التخرج وإخلاء الطرف ($departmentFilter)',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 760,
        height: 460,
        child: Column(
          children: [
            Row(
              children: [
                ControlDialogKpiChip(
                  label: 'إجمالي الطلاب',
                  value: '${results.length} طالب',
                  color: PremiumColors.csBlue,
                ),
                const SizedBox(width: 8),
                ControlDialogKpiChip(
                  label: 'مؤهلون للتخرج',
                  value: '$eligibleCount طالب',
                  color: PremiumColors.successEmerald,
                ),
                const SizedBox(width: 8),
                ControlDialogKpiChip(
                  label: 'الساعات المطلوبة',
                  value:
                      '${DatabaseService.settings.requiredGraduationHours} س',
                  color: PremiumColors.goldBright,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: results.length,
                separatorBuilder: (_, __) => const Divider(height: 6),
                itemBuilder: (context, i) {
                  final r = results[i];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      r.isEligible
                          ? Icons.verified_rounded
                          : Icons.pending_actions_rounded,
                      color: r.isEligible
                          ? PremiumColors.successEmerald
                          : PremiumColors.dangerRuby,
                    ),
                    title: Text(
                      '[${r.student.id}] ${r.student.name} (${r.student.department})',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                    subtitle: Text(
                      '${r.statusLabel} • المكتسب: ${r.totalEarnedHours}/${r.requiredHours} س',
                      style: TextStyle(
                        fontSize: 11,
                        color: r.isEligible
                            ? PremiumColors.successEmerald
                            : PremiumColors.dangerRuby,
                      ),
                    ),
                    trailing: Text(
                      'CGPA: ${r.liveCgpa.toStringAsFixed(3)}',
                      style: const TextStyle(fontWeight: FontWeight.w900),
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
        OutlinedButton.icon(
          onPressed: () {
            final html = ReportService.buildGraduationAuditPrintHtml(
              academicYear: DatabaseService.academicYear,
              semesterName: DatabaseService.semesterName,
              department: departmentFilter,
            );
            ReportService.printDocument(html);
          },
          icon: const Icon(Icons.print_rounded, size: 16),
          label: const Text('طباعة كشف التخرج'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: PremiumColors.successEmerald),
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
          icon: const Icon(Icons.download_rounded, size: 16),
          label: const Text('تصدير Excel'),
        ),
      ],
    ),
  );
}

/// 8. نافذة بوابة أعضاء هيئة التدريس واستلام الدرجات المرسلة سحابياً
void showDoctorPortalSubmissionsDialog({
  required BuildContext context,
  required bool isDark,
  required VoidCallback onMerged,
}) {
  bool isLoading = true;
  List<Map<String, dynamic>> submissions = [];
  bool initialized = false;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        Future<void> loadSubmissions() async {
          setModalState(() => isLoading = true);
          final list = await SupabaseService.fetchPendingDoctorSubmissions();
          setModalState(() {
            submissions = list;
            isLoading = false;
          });
        }

        if (!initialized) {
          initialized = true;
          loadSubmissions();
        }

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.co_present_rounded,
                  color: PremiumColors.isTeal, size: 26),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'بوابة أعضاء هيئة التدريس — كشوف الدرجات المعلقة للاعتماد',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  final html = SupabaseService.buildDoctorPortalHtml();
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'بوابة_أعضاء_هيئة_التدريس_للرصد.html',
                    mimeType: 'text/html',
                  );
                },
                icon: const Icon(Icons.download_rounded, size: 15),
                label: const Text('تنزيل بوابة الدكاترة',
                    style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          content: SizedBox(
            width: 720,
            height: 400,
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : submissions.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد كشوف درجات مرسلة من أعضاء هيئة التدريس بانتظار المراجعة حالياً.',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        itemCount: submissions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final sub = submissions[i];
                          final entries =
                              (sub['entries'] as List?)?.length ?? 0;
                          final isSecret =
                              sub['grading_mode'] == 'SECRET_WRITTEN';

                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF152238)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: PremiumColors.isTeal.withOpacity(0.5)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${sub['course_code']} — ${sub['course_name']}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13),
                                      ),
                                      Text(
                                        'الدكتور: ${sub['instructor_name']} • النوع: ${isSecret ? "تحريري سري (60)" : "أعمال سنة (40)"} • العدد: $entries درجة',
                                        style: const TextStyle(
                                            fontSize: 11.5, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor:
                                          PremiumColors.successEmerald),
                                  onPressed: () async {
                                    await SupabaseService
                                        .approveAndMergeDoctorSubmission(sub);
                                    onMerged();
                                    await loadSubmissions();
                                  },
                                  icon: const Icon(Icons.check_rounded,
                                      size: 16),
                                  label: const Text('اعتماد ودمج'),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'رفض الكشف',
                                  icon: const Icon(Icons.close_rounded,
                                      color: PremiumColors.dangerRuby),
                                  onPressed: () async {
                                    await SupabaseService
                                        .rejectDoctorSubmission(
                                            sub['id']?.toString() ?? '');
                                    await loadSubmissions();
                                  },
                                ),
                              ],
                            ),
                          );
                        },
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

/// 9. نافذة إعدادات المزامنة السحابية الحية ونشر النتائج للطلاب (Supabase)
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
                Icons.bolt_rounded,
                color: connected
                    ? PremiumColors.successEmerald
                    : PremiumColors.goldBright,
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
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: (connected
                              ? PremiumColors.successEmerald
                              : Colors.amber)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: connected
                            ? PremiumColors.successEmerald
                            : Colors.amber,
                      ),
                    ),
                    child: Text(
                      connected
                          ? '✅ متصل بالسيرفر السحابي | آخر مزامنة: ${SupabaseService.lastSyncTimestamp ?? "متزامن"}'
                          : '⚠️ غير متصل بالسيرفر السحابي حالياً — التعديلات تُحفظ محلياً وتُرفع تلقائياً فور عودة الإنترنت.',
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
                  const SizedBox(height: 14),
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
                        onPressed: (connected && !isBusy)
                            ? () async {
                                setModalState(() => isBusy = true);
                                await SupabaseService.pushActiveControlState();
                                setModalState(() => isBusy = false);
                                onStateUpdated();
                              }
                            : null,
                        icon: const Icon(Icons.cloud_upload_rounded, size: 17),
                        label: const Text('رفع ومزامنة الآن'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: (connected && !isBusy)
                            ? () async {
                                setModalState(() => isBusy = true);
                                await SupabaseService.pullActiveControlState();
                                setModalState(() => isBusy = false);
                                onStateUpdated();
                              }
                            : null,
                        icon:
                            const Icon(Icons.cloud_download_rounded, size: 17),
                        label: const Text('سحب من السحابة'),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.csBlue),
                        onPressed: (connected && !isBusy)
                            ? () async {
                                setModalState(() => isBusy = true);
                                final res = await SupabaseService
                                    .publishResultsToCloud();
                                setModalState(() => isBusy = false);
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
                              }
                            : null,
                        icon: const Icon(Icons.public_rounded, size: 17),
                        label: const Text('نشر النتيجة للطلاب'),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: SupabaseService.autoSyncEnabled,
                    title: const Text(
                        'المزامنة التلقائية في الخلفية عند التعديل',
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
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(
                          text: SupabaseService.setupSqlScript));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              '📋 تم نسخ كود SQL بنجاح! الصقه في SQL Editor داخل مشروع Supabase.'),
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
  ).whenComplete(() {
    urlCtrl.dispose();
    keyCtrl.dispose();
  });
}

/// 10. نافذة الرفع التلقائي والمزامنة السحابية مع Google Drive مباشرة
void showGoogleDriveSyncDialog({
  required BuildContext context,
  required bool isDark,
  VoidCallback? onStatusChanged,
}) {
  final clientIdCtrl = TextEditingController(text: GoogleDriveService.clientId);
  final clientSecretCtrl =
      TextEditingController(text: GoogleDriveService.clientSecret);
  final folderCtrl =
      TextEditingController(text: GoogleDriveService.targetFolderName);
  bool isBusy = false;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final connected = GoogleDriveService.isConnected;
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(
                Icons.add_to_drive_rounded,
                color: connected
                    ? PremiumColors.successEmerald
                    : PremiumColors.csBlue,
                size: 26,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'النسخ الاحتياطي والرفع التلقائي المباشر على Google Drive',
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
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: (connected
                              ? PremiumColors.successEmerald
                              : PremiumColors.csBlue)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: connected
                            ? PremiumColors.successEmerald
                            : PremiumColors.csBlue,
                      ),
                    ),
                    child: Text(
                      connected
                          ? '✅ متصل تلقائياً بحساب: ${GoogleDriveService.userEmail} | آخر رفع: ${GoogleDriveService.lastSyncTimestamp ?? "جاهز للرفع"}'
                          : 'ℹ️ سجّل الدخول بحساب Google مرة واحدة فقط، وسيقوم البرنامج برفع النسخة الاحتياطية مباشرة إلى مجلدك في Google Drive بدون سحب وإفلات.',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  if (GoogleDriveService.lastError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      GoogleDriveService.lastError!,
                      style: const TextStyle(
                          color: PremiumColors.dangerRuby, fontSize: 11.5),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: folderCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المجلد داخل Google Drive',
                      prefixIcon: Icon(Icons.folder_shared_rounded),
                    ),
                    onChanged: (v) => GoogleDriveService.setFolderName(v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: clientIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Google OAuth Client ID (Desktop / Web)',
                            hintText: 'xxxx.apps.googleusercontent.com',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: clientSecretCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Client Secret (اختياري لـ Desktop)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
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
                                await GoogleDriveService.setFolderName(
                                    folderCtrl.text);
                                final ok = await GoogleDriveService.signIn(
                                  customClientId: clientIdCtrl.text,
                                  customClientSecret: clientSecretCtrl.text,
                                );
                                if (ok) {
                                  final jsonStr =
                                      DatabaseService.getBackupJsonString(
                                    DatabaseService.academicYear,
                                    DatabaseService.semesterName,
                                  );
                                  await GoogleDriveService.uploadBackupToDrive(
                                    jsonContent: jsonStr,
                                    academicYear: DatabaseService.academicYear,
                                    semesterName: DatabaseService.semesterName,
                                    customFolderName: folderCtrl.text,
                                  );
                                }
                                setModalState(() => isBusy = false);
                                onStatusChanged?.call();
                              },
                        icon: Icon(
                          isBusy
                              ? Icons.hourglass_top_rounded
                              : Icons.cloud_upload_rounded,
                          size: 17,
                        ),
                        label: Text(connected
                            ? 'رفع نسخة تلقائياً على Drive الآن'
                            : 'ربط حساب Google ورفع النسخة تلقائياً'),
                      ),
                      if (connected)
                        OutlinedButton.icon(
                          onPressed: isBusy
                              ? null
                              : () async {
                                  await GoogleDriveService.signOut();
                                  setModalState(() {});
                                  onStatusChanged?.call();
                                },
                          icon: const Icon(Icons.logout_rounded, size: 16),
                          label: const Text('فصل الحساب'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () {
                          DatabaseService.exportDatabaseBackup(
                            DatabaseService.academicYear,
                            DatabaseService.semesterName,
                          );
                          GoogleDriveService.openGoogleDriveInBrowser(
                              searchFolder: folderCtrl.text);
                        },
                        icon: const Icon(Icons.open_in_browser_rounded,
                            size: 16),
                        label: const Text('فتح مجلد Drive في المتصفح'),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: GoogleDriveService.autoSyncEnabled,
                    title: const Text(
                      'رفع تلقائي في الخلفية إلى Google Drive عند كل تعديل',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'يقوم برفع نسخة JSON محدثة تلقائياً بعد 10 ثوانٍ من أي رصد أو تعديل دون تدخل منك.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    onChanged: (v) async {
                      await GoogleDriveService.setAutoSync(v);
                      setModalState(() {});
                      onStatusChanged?.call();
                    },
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
  ).whenComplete(() {
    clientIdCtrl.dispose();
    clientSecretCtrl.dispose();
    folderCtrl.dispose();
  });
}