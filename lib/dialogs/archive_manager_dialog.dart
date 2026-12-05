// lib/dialogs/archive_manager_dialog.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/report_service.dart';
import '../theme/premium_theme.dart';

/// نافذة إدارة واستعراض الأرشيف السنوي المقفل للقراءة فقط (Multi-Year Immutable Archive)
void showMultiYearArchiveDialog({
  required BuildContext context,
  required bool isDark,
  required VoidCallback onArchiveCreated,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final titleCtrl = TextEditingController(
    text:
        'أرشيف ${DatabaseService.academicYear} — ${DatabaseService.semesterName} (${DatabaseService.settings.levelNameAr})',
  );
  final actorCtrl =
      TextEditingController(text: DatabaseService.settings.controlHeadName);
  String? selectedArchiveId;
  String studentSearch = '';

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final archives = DatabaseService.getArchives();
        if (archives.isNotEmpty &&
            (selectedArchiveId == null ||
                !archives.any((a) => a.id == selectedArchiveId))) {
          selectedArchiveId = archives.first.id;
        }
        final activeArchive = archives.isEmpty
            ? null
            : archives.firstWhere((a) => a.id == selectedArchiveId);

        final archivedStudents = activeArchive == null
            ? <StudentRecord>[]
            : ((activeArchive.payload['students'] as List?)
                    ?.map((e) => StudentRecord.fromJson(
                        Map<String, dynamic>.from(e as Map)))
                    .where((st) {
                      if (studentSearch.isEmpty) return true;
                      return st.id.toString().contains(studentSearch) ||
                          st.name
                              .toLowerCase()
                              .contains(studentSearch.toLowerCase());
                    })
                    .toList() ??
                <StudentRecord>[]);

        final canArchive = DatabaseService.activeRole.canLockOrUnlock;

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PremiumColors.royalNavy.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.inventory_2_rounded,
                    color: PremiumColors.goldBright, size: 26),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الأرشيف السنوي المقفل للقراءة فقط (Multi-Year Immutable Archive)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15.5),
                    ),
                    Text(
                      'حفظ الأعوام والفصول المعتمدة كسجلات تاريخية ثابتة لاستخراج شهادات الخريجين وكشوف الدرجات في أي وقت',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 880,
            height: 540,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // قسم إنشاء أرشيف جديد للعام/الفصل الحالي
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0B1324)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: PremiumColors.goldBright.withOpacity(0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: TextFormField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'مسمى السجل الأرشيفي للعام/الفصل الحالي',
                            prefixIcon: Icon(Icons.archive_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: actorCtrl,
                          decoration: const InputDecoration(
                            labelText: 'المسؤول عن الأرشفة',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: PremiumColors.royalNavy,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 15),
                        ),
                        onPressed: canArchive
                            ? () {
                                final created = DatabaseService
                                    .archiveCurrentTermSnapshot(
                                  archiveTitle: titleCtrl.text,
                                  actor: actorCtrl.text,
                                );
                                if (created != null) {
                                  setModalState(() {
                                    selectedArchiveId = created.id;
                                  });
                                  onArchiveCreated();
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          '🗄️ تم حفظ [${created.archiveTitle}] في الأرشيف المقفل بنجاح!'),
                                      backgroundColor:
                                          PremiumColors.successEmerald,
                                    ),
                                  );
                                }
                              }
                            : null,
                        icon: const Icon(Icons.lock_clock_rounded, size: 18),
                        label: const Text('أرشفة الفصل الحالي'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // المحتوى الرئيسي: قائمة السجلات الأرشيفية على اليمين + تفاصيل وطلاب الأرشيف على اليسار
                Expanded(
                  child: archives.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.folder_special_outlined,
                                  size: 52, color: Colors.grey),
                              SizedBox(height: 10),
                              Text(
                                'لا توجد سجلات مؤرشفة لهذا الكنترول بعد.',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'بعد اعتماد وتشميع نتيجة الفصل، اضغط "أرشفة الفصل الحالي" للاحتفاظ بنسخة تاريخية ثابتة قبل فتح فصل جديد.',
                                style:
                                    TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        )
                      : Row(
                          children: [
                            // قائمة السجلات المؤرشفة
                            Expanded(
                              flex: 2,
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: isDark
                                        ? PremiumColors.darkBorder
                                        : const Color(0xFFCBD5E1),
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: ListView.separated(
                                  padding: const EdgeInsets.all(8),
                                  itemCount: archives.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 6),
                                  itemBuilder: (context, i) {
                                    final item = archives[i];
                                    final isSel =
                                        item.id == selectedArchiveId;
                                    return ListTile(
                                      key: ValueKey('archive_${item.id}'),
                                      selected: isSel,
                                      selectedTileColor: PremiumColors
                                          .goldBright
                                          .withOpacity(0.15),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        side: BorderSide(
                                          color: isSel
                                              ? PremiumColors.goldBright
                                              : Colors.transparent,
                                        ),
                                      ),
                                      leading: const Icon(Icons.lock_rounded,
                                          color: PremiumColors.goldBright),
                                      title: Text(
                                        item.archiveTitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12),
                                      ),
                                      subtitle: Text(
                                        'بتاريخ: ${item.archivedAt}\n${item.studentsCount} طالب • ${item.coursesCount} مقرر',
                                        style: const TextStyle(fontSize: 10.5),
                                      ),
                                      trailing: canArchive
                                          ? IconButton(
                                              icon: const Icon(
                                                Icons.delete_outline_rounded,
                                                color: PremiumColors.dangerRuby,
                                                size: 19,
                                              ),
                                              onPressed: () =>
                                                  _confirmDeleteArchive(
                                                context: context,
                                                messenger: messenger,
                                                archive: item,
                                                onDeleted: () {
                                                  setModalState(() {
                                                    if (selectedArchiveId ==
                                                        item.id) {
                                                      selectedArchiveId = null;
                                                    }
                                                  });
                                                  onArchiveCreated();
                                                },
                                              ),
                                            )
                                          : null,
                                      onTap: () => setModalState(() {
                                        selectedArchiveId = item.id;
                                        studentSearch = '';
                                      }),
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),

                            // تفاصيل الأرشيف المختار واستخراج الشهادات
                            if (activeArchive != null)
                              Expanded(
                                flex: 3,
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: isDark
                                          ? PremiumColors.darkBorder
                                          : const Color(0xFFCBD5E1),
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  activeArchive.archiveTitle,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontSize: 13.5),
                                                ),
                                                Text(
                                                  'مقفل للقراءة فقط • أُرشِف بواسطة: ${activeArchive.archivedBy}',
                                                  style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.grey),
                                                ),
                                              ],
                                            ),
                                          ),
                                          FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  PremiumColors.academicGold,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 8),
                                            ),
                                            onPressed: () {
                                              final html = ReportService
                                                  .buildArchivedMasterExcelHtml(
                                                archive: activeArchive,
                                              );
                                              ReportService.downloadDocument(
                                                content: html,
                                                fileName:
                                                    'شيت_نتيجة_مؤرشف_${activeArchive.academicYear.replaceAll("/", "_")}.xls',
                                                mimeType:
                                                    'application/vnd.ms-excel',
                                              );
                                            },
                                            icon: const Icon(
                                                Icons.grid_on_rounded,
                                                size: 15),
                                            label: const Text(
                                                'شيت النتيجة (Excel)',
                                                style: TextStyle(fontSize: 11)),
                                          ),
                                          const SizedBox(width: 6),
                                          OutlinedButton.icon(
                                            onPressed: () {
                                              final jsonStr =
                                                  const JsonEncoder.withIndent(
                                                          '  ')
                                                      .convert(activeArchive
                                                          .toJson());
                                              ReportService.downloadDocument(
                                                content: jsonStr,
                                                fileName:
                                                    'سجل_أرشيفي_${activeArchive.academicYear.replaceAll("/", "_")}.json',
                                                mimeType: 'application/json',
                                              );
                                            },
                                            icon: const Icon(
                                                Icons.download_rounded,
                                                size: 15),
                                            label: const Text('JSON',
                                                style: TextStyle(fontSize: 11)),
                                          ),
                                          const SizedBox(width: 6),
                                          FilledButton.tonalIcon(
                                            onPressed: () {
                                              if (DatabaseService
                                                  .restoreFromArchiveSnapshot(
                                                      activeArchive)) {
                                                onArchiveCreated();
                                                Navigator.pop(ctx);
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                        '♻️ تمت استعادة [${activeArchive.archiveTitle}] بنجاح!'),
                                                    backgroundColor:
                                                        PremiumColors
                                                            .successEmerald,
                                                  ),
                                                );
                                              }
                                            },
                                            icon: const Icon(
                                                Icons.restore_page_rounded,
                                                size: 15),
                                            label: const Text('استرجاع للعمل',
                                                style: TextStyle(fontSize: 11)),
                                          ),
                                          if (canArchive) ...[
                                            const SizedBox(width: 6),
                                            IconButton(
                                              style: IconButton.styleFrom(
                                                backgroundColor: PremiumColors
                                                    .dangerRuby
                                                    .withOpacity(0.12),
                                              ),
                                              icon: const Icon(
                                                Icons.delete_forever_rounded,
                                                color: PremiumColors.dangerRuby,
                                                size: 18,
                                              ),
                                              onPressed: () =>
                                                  _confirmDeleteArchive(
                                                context: context,
                                                messenger: messenger,
                                                archive: activeArchive,
                                                onDeleted: () {
                                                  setModalState(() {
                                                    selectedArchiveId = null;
                                                  });
                                                  onArchiveCreated();
                                                },
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        decoration: const InputDecoration(
                                          hintText:
                                              'بحث عن طالب/خريج في هذا الأرشيف لاستخراج بيان درجات...',
                                          prefixIcon: Icon(Icons.search_rounded,
                                              size: 17),
                                        ),
                                        onChanged: (v) => setModalState(
                                            () => studentSearch = v.trim()),
                                      ),
                                      const SizedBox(height: 8),
                                      Expanded(
                                        child: ListView.separated(
                                          itemCount: archivedStudents.length,
                                          separatorBuilder: (_, __) =>
                                              const Divider(height: 6),
                                          itemBuilder: (context, idx) {
                                            final st = archivedStudents[idx];
                                            return ListTile(
                                              dense: true,
                                              title: Text(
                                                '[${st.id}] ${st.name} (${st.department})',
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12),
                                              ),
                                              subtitle: Text(
                                                'الحالة: ${st.status} | الساعات: ${st.registeredHours}س',
                                                style: const TextStyle(
                                                    fontSize: 10.5),
                                              ),
                                              trailing: FilledButton.tonalIcon(
                                                onPressed: () {
                                                  final html = ReportService
                                                      .buildArchivedStudentTranscriptHtml(
                                                    archive: activeArchive,
                                                    student: st,
                                                  );
                                                  ReportService.printDocument(
                                                      html);
                                                },
                                                icon: const Icon(
                                                    Icons.print_rounded,
                                                    size: 15),
                                                label: const Text(
                                                    'استخراج شهادة',
                                                    style: TextStyle(
                                                        fontSize: 11)),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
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
  ).whenComplete(() {
    titleCtrl.dispose();
    actorCtrl.dispose();
  });
}

void _confirmDeleteArchive({
  required BuildContext context,
  required ScaffoldMessengerState messenger,
  required AcademicArchiveSnapshot archive,
  required VoidCallback onDeleted,
}) {
  showDialog(
    context: context,
    builder: (delCtx) => _DeleteArchiveConfirmDialog(
      archive: archive,
      messenger: messenger,
      onDeleted: onDeleted,
    ),
  );
}

class _DeleteArchiveConfirmDialog extends StatefulWidget {
  final AcademicArchiveSnapshot archive;
  final ScaffoldMessengerState messenger;
  final VoidCallback onDeleted;

  const _DeleteArchiveConfirmDialog({
    required this.archive,
    required this.messenger,
    required this.onDeleted,
  });

  @override
  State<_DeleteArchiveConfirmDialog> createState() =>
      _DeleteArchiveConfirmDialogState();
}

class _DeleteArchiveConfirmDialogState
    extends State<_DeleteArchiveConfirmDialog> {
  final TextEditingController _pinCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  void _submitDelete() {
    final ok = DatabaseService.deleteArchiveSnapshot(
      archiveId: widget.archive.id,
      pin: _pinCtrl.text,
    );
    if (ok) {
      Navigator.of(context).pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onDeleted();
        widget.messenger.showSnackBar(
          SnackBar(
            content: Text(
                '🗑️ تم حذف السجل الأرشيفي [${widget.archive.archiveTitle}] بنجاح.'),
            backgroundColor: PremiumColors.dangerRuby,
          ),
        );
      });
    } else {
      setState(() {
        _errorText = '❌ الرمز السري لرئيس الكنترول غير صحيح!';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.delete_forever_rounded,
              color: PremiumColors.dangerRuby, size: 26),
          SizedBox(width: 10),
          Text(
            'تأكيد حذف السجل الأرشيفي',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'أنت على وشك حذف: "${widget.archive.archiveTitle}" نهائياً.\nيرجى إدخال الرمز السري لرئيس الكنترول لتأكيد الحذف:',
              style: const TextStyle(fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pinCtrl,
              obscureText: true,
              onSubmitted: (_) => _submitDelete(),
              decoration: const InputDecoration(
                labelText: 'الرمز السري لرئيس الكنترول',
                prefixIcon: Icon(Icons.lock_rounded),
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: const TextStyle(
                  color: PremiumColors.dangerRuby,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          style:
              FilledButton.styleFrom(backgroundColor: PremiumColors.dangerRuby),
          onPressed: _submitDelete,
          icon: const Icon(Icons.delete_rounded, size: 17),
          label: const Text('تأكيد الحذف النهائي'),
        ),
      ],
    );
  }
}