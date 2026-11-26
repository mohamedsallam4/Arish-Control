// lib/main.dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'theme/premium_theme.dart';
import 'theme/control_logos.dart';
import 'models/control_models.dart';
import 'services/report_service.dart';
import 'services/database_service.dart';
import 'services/google_drive_service.dart';
import 'services/supabase_service.dart';
import 'services/file_download_helper.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseService.initializeDatabase();
  await ControlLogos.init();
  await GoogleDriveService.init();
  await SupabaseService.init();
  runApp(const ArishControlDesktopApp());
}

class ArishControlDesktopApp extends StatefulWidget {
  const ArishControlDesktopApp({super.key});

  @override
  State<ArishControlDesktopApp> createState() => _ArishControlDesktopAppState();
}

class _ArishControlDesktopAppState extends State<ArishControlDesktopApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  bool _isAuthenticated = false;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  void _onLoginSuccess() {
    setState(() {
      _isAuthenticated = true;
    });
  }

  void _onLogout() {
    setState(() {
      _isAuthenticated = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = DatabaseService.settings;
    return MaterialApp(
      title: 'منظومة كنترول ${settings.levelNameAr} - ${settings.facultyNameAr}',
      debugShowCheckedModeBanner: false,
      theme: PremiumTheme.lightTheme,
      darkTheme: PremiumTheme.darkTheme,
      themeMode: _themeMode,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: _isAuthenticated
          ? ControlMainShell(
              isDark: _themeMode == ThemeMode.dark,
              onToggleTheme: _toggleTheme,
              onLogout: _onLogout,
            )
          : ControlLoginScreen(
              isDark: _themeMode == ThemeMode.dark,
              onToggleTheme: _toggleTheme,
              onLoginSuccess: _onLoginSuccess,
            ),
    );
  }
}

// =============================================================================
// 0. شاشة تسجيل الدخول وبوابة استعلام الطلاب السحابية (RBAC Login + Student Portal)
// =============================================================================
class ControlLoginScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onLoginSuccess;

  const ControlLoginScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.onLoginSuccess,
  });

  @override
  State<ControlLoginScreen> createState() => _ControlLoginScreenState();
}

class _ControlLoginScreenState extends State<ControlLoginScreen> {
  late List<ControlProfile> _profiles;
  late String _selectedProfileId;
  ControlRole _selectedRole = ControlRole.head;
  final _userCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _obscurePin = true;
  bool _isLoading = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _profiles = DatabaseService.getControlProfiles();
    _selectedProfileId = _profiles.first.id;
    _userCtrl.text = _profiles.first.username;
    _syncProfilesFromCloudIfConnected();
  }

  Future<void> _syncProfilesFromCloudIfConnected() async {
    if (SupabaseService.isConnected) {
      await SupabaseService.syncControlProfiles();
      if (mounted) {
        setState(() {
          _profiles = DatabaseService.getControlProfiles();
          if (!_profiles.any((p) => p.id == _selectedProfileId) &&
              _profiles.isNotEmpty) {
            _selectedProfileId = _profiles.first.id;
            _applyRoleDefaultUser(_profiles.first, _selectedRole);
          }
        });
      }
    }
  }

  void _applyRoleDefaultUser(ControlProfile prof, ControlRole role) {
    switch (role) {
      case ControlRole.head:
        _userCtrl.text = prof.username;
        break;
      case ControlRole.operator:
        _userCtrl.text = prof.operatorUsername;
        break;
      case ControlRole.auditor:
        _userCtrl.text = prof.auditorUsername;
        break;
    }
  }

  void _onSelectProfile(String? profileId) {
    if (profileId == null) return;
    final found = _profiles.firstWhere((p) => p.id == profileId);
    setState(() {
      _selectedProfileId = profileId;
      _applyRoleDefaultUser(found, _selectedRole);
      _pinCtrl.clear();
      _errorMsg = null;
    });
  }

  Future<void> _handleLogin() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    final ok = await DatabaseService.loginToControl(
      profileId: _selectedProfileId,
      username: _userCtrl.text.trim(),
      pin: _pinCtrl.text.trim(),
      role: _selectedRole,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (ok) {
      widget.onLoginSuccess();
    } else {
      setState(() {
        _errorMsg =
            '❌ اسم المستخدم أو الرمز السري غير صحيح للدور المختار! (رئيس الكنترول: 2026 | عضو الرصد: 1111 | المراجع: 0000)';
      });
    }
  }

  /// بوابة استعلام الطلاب والتحقق من الشهادات (مربوطة بـ Supabase published_results)
  void _openStudentResultPortalDialog() {
    final seatCtrl = TextEditingController();
    String selectedProfId = _selectedProfileId;
    bool searching = false;
    Map<String, dynamic>? resultData;
    String? infoMessage;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> doSearch() async {
            final sid = int.tryParse(seatCtrl.text.trim());
            if (sid == null) {
              setModalState(() {
                resultData = null;
                infoMessage = 'يرجى إدخال رقم جلوس صحيح مكون من أرقام.';
              });
              return;
            }
            setModalState(() {
              searching = true;
              infoMessage = null;
            });
            final res = await SupabaseService.fetchPublishedStudentResult(
              studentId: sid,
              profileId: selectedProfId,
            );
            setModalState(() {
              searching = false;
              resultData = res.data;
              infoMessage = res.found ? null : res.message;
            });
          }

          final coursesList = (resultData?['courses_summary'] as List?) ?? [];

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PremiumColors.isTeal.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.school_rounded,
                      color: PremiumColors.isTeal, size: 26),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'بوابة استعلام الطلاب عن النتائج المعتمدة',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15.5),
                      ),
                      Text(
                        'استعلام مباشر برقم الجلوس عبر السحابة (Supabase Public Results)',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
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
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: selectedProfId,
                            decoration: const InputDecoration(
                                labelText: 'الفرقة الدراسية'),
                            items: _profiles
                                .map((p) => DropdownMenuItem(
                                      value: p.id,
                                      child: Text(
                                        p.levelName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => selectedProfId = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: seatCtrl,
                            keyboardType: TextInputType.number,
                            onFieldSubmitted: (_) => doSearch(),
                            decoration: const InputDecoration(
                              labelText: 'رقم الجلوس',
                              hintText: 'مثال: 2002',
                              prefixIcon: Icon(Icons.badge_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.isTeal,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 15),
                          ),
                          onPressed: searching ? null : doSearch,
                          icon: searching
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.search_rounded, size: 18),
                          label: const Text('استعلام'),
                        ),
                      ],
                    ),
                    if (infoMessage != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber.shade700),
                        ),
                        child: Text(
                          infoMessage!,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                      ),
                    ],
                    if (resultData != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: PremiumColors.royalNavy.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: PremiumColors.csBlue, width: 1.4),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        resultData!['student_name']
                                                ?.toString() ??
                                            '',
                                        style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w900),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'رقم الجلوس: ${resultData!['student_id']} | الشعبة: ${resultData!['department']} | ${resultData!['level_name']}',
                                        style: const TextStyle(
                                            fontSize: 12, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: PremiumColors.successEmerald
                                        .withOpacity(0.16),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                        color: PremiumColors.successEmerald),
                                  ),
                                  child: Text(
                                    resultData!['standing']?.toString() ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11.5,
                                        color: PremiumColors.successEmerald),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 18),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildPortalMetric(
                                    'معدل الفصل (GPA)',
                                    (resultData!['sem_gpa'] as num?)
                                            ?.toStringAsFixed(3) ??
                                        '0.000',
                                    PremiumColors.csBlue,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _buildPortalMetric(
                                    'المعدل التراكمي (CGPA)',
                                    (resultData!['cgpa'] as num?)
                                            ?.toStringAsFixed(3) ??
                                        '0.000',
                                    PremiumColors.goldBright,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Text('تقديرات المقررات:',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final c in coursesList)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: (c['grade'] == 'F' ||
                                              c['grade'] == 'Abs')
                                          ? PremiumColors.dangerRuby
                                              .withOpacity(0.14)
                                          : PremiumColors.successEmerald
                                              .withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: (c['grade'] == 'F' ||
                                                c['grade'] == 'Abs')
                                            ? PremiumColors.dangerRuby
                                            : PremiumColors.successEmerald,
                                      ),
                                    ),
                                    child: Text(
                                      '${c['name']} (${c['code']}): ${c['grade']}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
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

  Widget _buildPortalMetric(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Column(
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }

  void _openCreateNewControlDialog() {
    final titleCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '2026');
    int levelNum = 1;
    String levelName = 'الفرقة الأولى';
    bool hasSpec = false;

    final levelPresets = [
      (1, 'الفرقة الأولى'),
      (2, 'الفرقة الثانية'),
      (3, 'الفرقة الثالثة'),
      (4, 'الفرقة الرابعة'),
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.add_moderator_rounded,
                  color: PremiumColors.goldBright, size: 26),
              SizedBox(width: 10),
              Text('إنشاء حساب كنترول جديد (لأي فرقة أو برنامج)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'كل كنترول يتم إنشاؤه يمتلك قاعدة بيانات مستقلة تماماً (طلاب، مقررات، درجات، وشعارات) دون التأثير على باقي الفرق.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    value: levelNum,
                    decoration: const InputDecoration(
                        labelText: 'اختر الفرقة / المستوى الدراسي'),
                    items: levelPresets
                        .map((item) => DropdownMenuItem(
                              value: item.$1,
                              child: Text(item.$2),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        final matched =
                            levelPresets.firstWhere((e) => e.$1 == val);
                        setModalState(() {
                          levelNum = val;
                          levelName = matched.$2;
                          titleCtrl.text = 'كنترول ${matched.$2}';
                          userCtrl.text = 'level$val';
                          hasSpec = val >= 3;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'مسمى الكنترول',
                      hintText: 'مثال: كنترول الفرقة الأولى - انتظام',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: hasSpec,
                    activeColor: PremiumColors.goldBright,
                    title: const Text(
                      'تفعيل نظام التشعيب / الأقسام في هذه الفرقة',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    subtitle: Text(
                      hasSpec
                          ? 'مفعل: سيتم تقسيم الطلاب والمقررات إلى شعب (مثل CS, IS, IT)'
                          : 'غير مفعل: الفرقة تدرس كدفعة عامة موحدة بدون تشعيب',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    onChanged: (v) => setModalState(() => hasSpec = v),
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: userCtrl,
                          decoration: const InputDecoration(
                              labelText: 'اسم المستخدم للدخول'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: pinCtrl,
                          decoration: const InputDecoration(
                              labelText: 'كلمة المرور / الرمز السري'),
                        ),
                      ),
                    ],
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
              onPressed: () async {
                final title = titleCtrl.text.trim().isEmpty
                    ? 'كنترول $levelName'
                    : titleCtrl.text.trim();
                final uname = userCtrl.text.trim().isEmpty
                    ? 'level$levelNum'
                    : userCtrl.text.trim();
                final pcode =
                    pinCtrl.text.trim().isEmpty ? '2026' : pinCtrl.text.trim();

                final created = await DatabaseService.createNewControlProfile(
                  title: title,
                  levelName: levelName,
                  levelNumber: levelNum,
                  hasSpecialization: hasSpec,
                  username: uname,
                  pin: pcode,
                );

                if (!mounted) return;
                setState(() {
                  _profiles = DatabaseService.getControlProfiles();
                  _selectedProfileId = created.id;
                  _userCtrl.text = created.username;
                  _pinCtrl.text = created.pin;
                });
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        '✅ تم إنشاء [$title] بنجاح! يمكنك تسجيل الدخول إليه الآن.'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('إنشاء وحفظ الكنترول'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = DatabaseService.settings;
    final selectedProfile = _profiles.firstWhere(
      (p) => p.id == _selectedProfileId,
      orElse: () => _profiles.first,
    );

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: widget.isDark
                ? [
                    const Color(0xFF060B14),
                    const Color(0xFF0F172A),
                    const Color(0xFF1E3A8A).withOpacity(0.55),
                  ]
                : [
                    const Color(0xFFE2E8F0),
                    const Color(0xFFF8FAFC),
                    const Color(0xFFDBEAFE),
                  ],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 18,
              left: 20,
              child: Row(
                children: [
                  if (SupabaseService.isConnected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      margin: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withOpacity(0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF10B981)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.bolt_rounded,
                              color: Color(0xFF10B981), size: 16),
                          SizedBox(width: 4),
                          Text('Supabase متصل',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF10B981))),
                        ],
                      ),
                    ),
                  IconButton.filledTonal(
                    onPressed: widget.onToggleTheme,
                    icon: Icon(widget.isDark
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_rounded),
                    tooltip: 'تبديل الوضع الليلي / النهاري',
                  ),
                ],
              ),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Container(
                  width: 500,
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color:
                        widget.isDark ? PremiumColors.darkCard : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: PremiumColors.goldBright.withOpacity(0.45),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.32),
                        blurRadius: 30,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                PremiumColors.royalNavy,
                                PremiumColors.csBlue,
                              ],
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: PremiumColors.goldBright, width: 2),
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_rounded,
                            color: PremiumColors.goldBright,
                            size: 38,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'بوابة الدخول الآمن لمنظومة الكنترول',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${settings.universityNameAr} — ${settings.facultyNameAr}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: widget.isDark
                              ? const Color(0xFF93C5FD)
                              : PremiumColors.royalNavy,
                        ),
                      ),
                      const Divider(height: 28),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'اختر لجنة الكنترول / الفرقة:',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          TextButton.icon(
                            onPressed: _openCreateNewControlDialog,
                            icon: const Icon(Icons.add_circle_outline_rounded,
                                size: 16),
                            label: const Text('كنترول فرقة جديدة',
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _profiles.any((p) => p.id == _selectedProfileId)
                            ? _selectedProfileId
                            : _profiles.first.id,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.account_tree_rounded,
                              color: PremiumColors.goldBright),
                        ),
                        items: _profiles
                            .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(
                                    '${p.title} (${p.levelName})',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13),
                                  ),
                                ))
                            .toList(),
                        onChanged: _onSelectProfile,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<ControlRole>(
                        value: _selectedRole,
                        decoration: const InputDecoration(
                          labelText: 'الدور الوظيفي ومستوى الصلاحيات (RBAC)',
                          prefixIcon: Icon(Icons.verified_user_rounded,
                              color: PremiumColors.isTeal),
                        ),
                        items: ControlRole.values
                            .map((r) => DropdownMenuItem(
                                  value: r,
                                  child: Text(
                                    r.arabicTitle,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5),
                                  ),
                                ))
                            .toList(),
                        onChanged: (r) {
                          if (r != null) {
                            setState(() {
                              _selectedRole = r;
                              _applyRoleDefaultUser(selectedProfile, r);
                              _pinCtrl.clear();
                              _errorMsg = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _userCtrl,
                        decoration: const InputDecoration(
                          labelText: 'اسم المستخدم (Username)',
                          prefixIcon: Icon(Icons.person_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _pinCtrl,
                        obscureText: _obscurePin,
                        onFieldSubmitted: (_) => _handleLogin(),
                        decoration: InputDecoration(
                          labelText: 'الرمز السري للكنترول (Password / PIN)',
                          hintText: 'الرمز الافتراضي: 2026',
                          prefixIcon: const Icon(Icons.lock_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePin
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded),
                            onPressed: () =>
                                setState(() => _obscurePin = !_obscurePin),
                          ),
                        ),
                      ),
                      if (_errorMsg != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: PremiumColors.dangerRuby.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PremiumColors.dangerRuby),
                          ),
                          child: Text(
                            _errorMsg!,
                            style: const TextStyle(
                              color: PremiumColors.dangerRuby,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: PremiumColors.royalNavy,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _isLoading ? null : _handleLogin,
                        icon: const Icon(Icons.login_rounded, size: 20),
                        label: Text(
                          _isLoading
                              ? 'جاري التحقق ومزامنة قاعدة البيانات...'
                              : 'دخول إلى ${selectedProfile.title}',
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w900),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PremiumColors.isTeal,
                          side: const BorderSide(
                              color: PremiumColors.isTeal, width: 1.3),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: _openStudentResultPortalDialog,
                        icon: const Icon(Icons.school_rounded, size: 19),
                        label: const Text(
                          'بوابة استعلام الطلاب عن النتائج المعتمدة (رقم الجلوس)',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          _selectedRole == ControlRole.head
                              ? 'رئيس الكنترول: (${selectedProfile.username}) | الرمز: (2026)'
                              : (_selectedRole == ControlRole.operator
                                  ? 'عضو الرصد: (${selectedProfile.operatorUsername}) | الرمز: (1111)'
                                  : 'المراجع / العميد: (${selectedProfile.auditorUsername}) | الرمز: (0000)'),
                          style:
                              const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ),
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
}

// =============================================================================
// 1. الواجهة التنفيذية الرئيسية (ControlMainShell)
// =============================================================================
class ControlMainShell extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onLogout;

  const ControlMainShell({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.onLogout,
  });

  @override
  State<ControlMainShell> createState() => _ControlMainShellState();
}

class _ControlMainShellState extends State<ControlMainShell> {
  int _selectedNavIndex = 0;
  bool _isSidebarCollapsed = false;
  String _selectedDepartmentFilter = 'ALL';
  String _selectedCourseName = '';
  int _selectedStudentId = 0;
  int _committeeCapacity = 20;
  int _selectedCommitteeNumber = 0;
  bool _isSyncingWithDrive = false;

  late List<CourseMetadata> _courses;
  late List<StudentRecord> _students;
  late Map<String, Map<int, GradeEntry>> _gradesMap;

  String get _academicYear => DatabaseService.academicYear;
  String get _semesterName => DatabaseService.semesterName;
  InstitutionSettings get _settings => DatabaseService.settings;

  @override
  void initState() {
    super.initState();
    _refreshDataFromDatabase();

    SupabaseService.setOnRemoteDataUpdatedCallback(() {
      if (!mounted) return;
      setState(() {
        _refreshDataFromDatabase();
      });
    });
  }

  @override
  void dispose() {
    SupabaseService.setOnRemoteDataUpdatedCallback(null);
    super.dispose();
  }

  void _refreshDataFromDatabase() {
    _courses = DatabaseService.getCourses();
    _students = DatabaseService.getStudents();
    _gradesMap = DatabaseService.getAllGradesMap();

    if (_courses.isNotEmpty &&
        !_courses.any((c) => c.name == _selectedCourseName)) {
      _selectedCourseName = _courses.first.name;
    } else if (_courses.isEmpty) {
      _selectedCourseName = '';
    }

    if (_students.isNotEmpty &&
        !_students.any((s) => s.id == _selectedStudentId)) {
      _selectedStudentId = _students.first.id;
    }

    final validDepts = _settings.activeDepartments.map((d) => d.code).toList();
    if (_selectedDepartmentFilter != 'ALL' &&
        !validDepts.contains(_selectedDepartmentFilter)) {
      _selectedDepartmentFilter = 'ALL';
    }
  }

  void _triggerAutoSyncIfEnabled() {
    if (GoogleDriveService.autoSyncEnabled && GoogleDriveService.isSignedIn) {
      final jsonStr =
          DatabaseService.getBackupJsonString(_academicYear, _semesterName);
      GoogleDriveService.uploadBackupToDrive(
        academicYear: _academicYear,
        semesterName: _semesterName,
        jsonContent: jsonStr,
      );
    }
  }

  List<StudentRecord> get _filteredStudents {
    if (_selectedDepartmentFilter == 'ALL' || !_settings.hasSpecialization) {
      return _students;
    }
    return _students
        .where((s) => s.department == _selectedDepartmentFilter)
        .toList();
  }

  CourseMetadata get _activeCourse => _courses.firstWhere(
        (c) => c.name == _selectedCourseName,
        orElse: () => _courses.isNotEmpty
            ? _courses.first
            : CourseMetadata(
                id: 'default',
                name: 'لا توجد مقررات',
                code: 'GEN',
                creditHours: 3,
                instructor: '',
                departments:
                    _settings.activeDepartments.map((d) => d.code).toList(),
              ),
      );

  List<StudentRecord> get _activeCourseStudents {
    if (_courses.isEmpty) return [];
    return _filteredStudents
        .where((s) => s.enrolledCourses.contains(_activeCourse.name))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  StudentRecord get _activeStudent {
    final list = _filteredStudents.isNotEmpty ? _filteredStudents : _students;
    return list.firstWhere(
      (s) => s.id == _selectedStudentId,
      orElse: () => list.isNotEmpty
          ? list.first
          : StudentRecord(
              id: 0,
              name: 'لا يوجد طلاب',
              department: _settings.activeDepartments.first.code,
              status: 'مستجد',
              levelLabel: '',
              previousEarnedHours: 0,
              previousCgpa: 0,
              registeredHours: 0,
              enrolledCourses: [],
            ),
    );
  }

  int get _totalCommittees {
    final totalStudents = _activeCourseStudents.length;
    if (totalStudents == 0) return 1;
    return ((totalStudents - 1) ~/ _committeeCapacity) + 1;
  }

  void _onDepartmentFilterChanged(String newDept) {
    setState(() {
      _selectedDepartmentFilter = newDept;
      _selectedCommitteeNumber = 0;

      final newFiltered = newDept == 'ALL'
          ? _students
          : _students.where((s) => s.department == newDept).toList();
      if (newFiltered.isNotEmpty &&
          !newFiltered.any((s) => s.id == _selectedStudentId)) {
        _selectedStudentId = newFiltered.first.id;
      }

      if (newDept != 'ALL' && _courses.isNotEmpty) {
        final currentCourse = _courses.firstWhere(
          (c) => c.name == _selectedCourseName,
          orElse: () => _courses.first,
        );
        if (!currentCourse.departments.contains(newDept)) {
          final firstValidCourse = _courses.firstWhere(
            (c) => c.departments.contains(newDept),
            orElse: () => _courses.first,
          );
          _selectedCourseName = firstValidCourse.name;
        }
      }
    });
  }

  Color _getDeptColor(String code) {
    final found = _settings.departments.where((d) => d.code == code);
    if (found.isNotEmpty) {
      return Color(found.first.colorValue);
    }
    if (code == 'CS') return PremiumColors.csBlue;
    if (code == 'IS') return PremiumColors.isTeal;
    if (code == 'IT') return PremiumColors.itAmber;
    return PremiumColors.csBlue;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: widget.isDark
                ? [
                    const Color(0xFF060B14),
                    const Color(0xFF0B1324),
                    const Color(0xFF080F1E),
                  ]
                : [
                    const Color(0xFFEEF2F8),
                    const Color(0xFFF8FAFC),
                    const Color(0xFFE6EEF8),
                  ],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: Row(
          children: [
            _buildPremiumSidebar(),
            Expanded(
              child: Column(
                children: [
                  _buildTopExecutiveBar(),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder:
                            (Widget child, Animation<double> animation) {
                          final offsetAnimation = Tween<Offset>(
                            begin: const Offset(0.012, 0.0),
                            end: Offset.zero,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: offsetAnimation,
                              child: child,
                            ),
                          );
                        },
                        child: KeyedSubtree(
                          key: ValueKey<String>(
                              'screen_${_selectedNavIndex}_$_selectedDepartmentFilter'),
                          child: _buildActiveScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPremiumSidebar() {
    final navItems = [
      (Icons.dashboard_rounded, 'لوحة القيادة الإحصائية'),
      (Icons.edit_note_rounded, 'شاشة الرصد الذكي للدرجات'),
      (Icons.tune_rounded, 'إعدادات المقررات والفصول'),
      (Icons.picture_as_pdf_rounded, 'مركز التقارير والشهادات الرسمية'),
      (Icons.account_balance_rounded, 'إعدادات المؤسسة والهيكل'),
    ];

    final sidebarWidth = _isSidebarCollapsed ? 80.0 : 280.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOutCubic,
      width: sidebarWidth,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: widget.isDark
              ? [const Color(0xFF0B1324), const Color(0xFF070C18)]
              : [const Color(0xFF0F172A), const Color(0xFF1E3A8A)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(widget.isDark ? 0.45 : 0.18),
            blurRadius: 20,
            offset: const Offset(-4, 0),
          ),
        ],
        border: Border(
          left: BorderSide(
            color: widget.isDark
                ? PremiumColors.darkBorder
                : Colors.white.withOpacity(0.12),
            width: 1.2,
          ),
        ),
      ),
      child: ClipRect(
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: _isSidebarCollapsed ? 8 : 12,
                vertical: 18,
              ),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                border: Border(
                  bottom: BorderSide(
                    color: Colors.white.withOpacity(0.08),
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: _isSidebarCollapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                PremiumColors.goldBright.withOpacity(0.28),
                                PremiumColors.goldBright.withOpacity(0.10),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: PremiumColors.goldBright, width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    PremiumColors.goldBright.withOpacity(0.30),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.school_rounded,
                            color: PremiumColors.goldBright,
                            size: 20,
                          ),
                        ),
                        if (!_isSidebarCollapsed) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'كنترول ${_settings.levelNameAr}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_settings.facultyNameAr} - ${_settings.universityNameAr}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF93C5FD),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!_isSidebarCollapsed)
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      icon: const Icon(Icons.menu_open_rounded,
                          color: Colors.white70, size: 20),
                      tooltip: 'طي القائمة الجانبية',
                      onPressed: () =>
                          setState(() => _isSidebarCollapsed = true),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  itemCount: navItems.length,
                  itemBuilder: (context, idx) {
                    final item = navItems[idx];
                    final isSelected = _selectedNavIndex == idx;

                    if (_isSidebarCollapsed) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Tooltip(
                          message: item.$2,
                          preferBelow: false,
                          child: InkWell(
                            onTap: () =>
                                setState(() => _selectedNavIndex = idx),
                            borderRadius: BorderRadius.circular(14),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              height: 50,
                              decoration: BoxDecoration(
                                gradient: isSelected
                                    ? LinearGradient(
                                        colors: [
                                          PremiumColors.goldBright
                                              .withOpacity(0.28),
                                          PremiumColors.goldBright
                                              .withOpacity(0.10),
                                        ],
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? PremiumColors.goldBright
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Icon(
                                item.$1,
                                size: 23,
                                color: isSelected
                                    ? PremiumColors.goldBright
                                    : Colors.white60,
                              ),
                            ),
                          ),
                        ),
                      );
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: () => setState(() => _selectedNavIndex = idx),
                        borderRadius: BorderRadius.circular(14),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            gradient: isSelected
                                ? LinearGradient(
                                    colors: [
                                      PremiumColors.goldBright
                                          .withOpacity(0.24),
                                      PremiumColors.goldBright
                                          .withOpacity(0.06),
                                    ],
                                    begin: Alignment.centerRight,
                                    end: Alignment.centerLeft,
                                  )
                                : null,
                            color: isSelected
                                ? null
                                : Colors.white.withOpacity(0.02),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? PremiumColors.goldBright.withOpacity(0.65)
                                  : Colors.white.withOpacity(0.05),
                              width: isSelected ? 1.4 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                width: 4.5,
                                height: isSelected ? 22 : 0,
                                decoration: BoxDecoration(
                                  color: PremiumColors.goldBright,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              SizedBox(width: isSelected ? 10 : 0),
                              Icon(
                                item.$1,
                                size: 21,
                                color: isSelected
                                    ? PremiumColors.goldBright
                                    : Colors.white70,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.$2,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.w900
                                        : FontWeight.w600,
                                    fontSize: 13,
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.white.withOpacity(0.78),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Divider(height: 1, color: Colors.white.withOpacity(0.1)),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
              child: _isSidebarCollapsed
                  ? Column(
                      children: [
                        Tooltip(
                          message: widget.isDark
                              ? 'التحويل للوضع النهاري'
                              : 'التحويل للوضع الليلي',
                          child: InkWell(
                            onTap: widget.onToggleTheme,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Icon(
                                widget.isDark
                                    ? Icons.light_mode_rounded
                                    : Icons.dark_mode_rounded,
                                color: PremiumColors.goldBright,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Tooltip(
                          message: 'توسيع القائمة الجانبية',
                          child: IconButton(
                            onPressed: () =>
                                setState(() => _isSidebarCollapsed = false),
                            icon: const Icon(Icons.chevron_left_rounded,
                                color: Colors.white70, size: 24),
                          ),
                        ),
                      ],
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.12),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: widget.onToggleTheme,
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 4),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: PremiumColors.goldBright
                                            .withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        widget.isDark
                                            ? Icons.dark_mode_rounded
                                            : Icons.light_mode_rounded,
                                        size: 16,
                                        color: PremiumColors.goldBright,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            widget.isDark
                                                ? 'الوضع الليلي'
                                                : 'الوضع النهاري',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                          Text(
                                            widget.isDark
                                                ? 'Obsidian Dark'
                                                : 'Royal Pearl',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 9,
                                              color: Colors.white60,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Transform.scale(
                                scale: 0.85,
                                child: Switch(
                                  value: widget.isDark,
                                  activeColor: PremiumColors.goldBright,
                                  onChanged: (_) => widget.onToggleTheme(),
                                ),
                              ),
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                    minWidth: 28, minHeight: 28),
                                icon: const Icon(Icons.chevron_right_rounded,
                                    color: Colors.white70, size: 20),
                                tooltip: 'طي القائمة',
                                onPressed: () =>
                                    setState(() => _isSidebarCollapsed = true),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDepartmentPill({
    required String code,
    required String label,
    required int count,
    required Color accentColor,
  }) {
    final isSelected = _selectedDepartmentFilter == code;
    final isDark = widget.isDark;

    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _onDepartmentFilterChanged(code),
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              gradient: isSelected
                  ? LinearGradient(
                      colors: [
                        accentColor,
                        Color.alphaBlend(
                            Colors.black.withOpacity(0.18), accentColor),
                      ],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    )
                  : null,
              color: isSelected
                  ? null
                  : (isDark
                      ? const Color(0xFF152238)
                      : const Color(0xFFF1F5F9)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? accentColor
                    : (isDark
                        ? PremiumColors.darkBorder
                        : const Color(0xFFCBD5E1)),
                width: isSelected ? 1.5 : 1.1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSelected) ...[
                  const Icon(Icons.check_circle_rounded,
                      size: 15, color: Colors.white),
                  const SizedBox(width: 6),
                ] else ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white : const Color(0xFF1E293B)),
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.black.withOpacity(0.24)
                        : accentColor.withOpacity(isDark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: isSelected
                          ? Colors.white
                          : (isDark ? Colors.white : accentColor),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopExecutiveBar() {
    final activeDepts = _settings.activeDepartments;
    final mercyCount = DatabaseService.activeMercyGrantsCount;
    final appealsCount = DatabaseService.getAppeals().length;
    final isSupaConnected = SupabaseService.isConnected;
    final role = DatabaseService.activeRole;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: widget.isDark ? PremiumColors.darkSurface : Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(widget.isDark ? 0.25 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
            border: Border(
              bottom: BorderSide(
                color: widget.isDark
                    ? PremiumColors.darkBorder
                    : PremiumColors.lightBorder,
                width: 1.2,
              ),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth:
                    (constraints.maxWidth - 32).clamp(0.0, double.infinity),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: PremiumColors.csBlue.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: IconButton(
                          icon: Icon(
                            _isSidebarCollapsed
                                ? Icons.menu_rounded
                                : Icons.menu_open_rounded,
                            size: 20,
                            color: PremiumColors.csBlue,
                          ),
                          tooltip: _isSidebarCollapsed
                              ? 'توسيع القائمة'
                              : 'طي القائمة',
                          onPressed: () => setState(
                              () => _isSidebarCollapsed = !_isSidebarCollapsed),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (_settings.hasSpecialization) ...[
                        Text(
                          'فلترة الشعبة:',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: widget.isDark
                                ? Colors.white
                                : PremiumColors.deepSapphire,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _buildDepartmentPill(
                          code: 'ALL',
                          label: 'كل الشعب',
                          count: _students.length,
                          accentColor: PremiumColors.academicGold,
                        ),
                        for (final dept in activeDepts)
                          _buildDepartmentPill(
                            code: dept.code,
                            label: dept.name,
                            count: _students
                                .where((s) => s.department == dept.code)
                                .length,
                            accentColor: Color(dept.colorValue),
                          ),
                      ] else ...[
                        _buildDepartmentPill(
                          code: 'ALL',
                          label: 'دفعة عامة (بدون تشعيب)',
                          count: _students.length,
                          accentColor: PremiumColors.csBlue,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(width: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: role == ControlRole.head
                              ? PremiumColors.goldBright.withOpacity(0.16)
                              : (role == ControlRole.operator
                                  ? PremiumColors.csBlue.withOpacity(0.16)
                                  : Colors.blueGrey.withOpacity(0.18)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: role == ControlRole.head
                                ? PremiumColors.goldBright
                                : (role == ControlRole.operator
                                    ? PremiumColors.csBlue
                                    : Colors.blueGrey),
                          ),
                        ),
                        child: Text(
                          role.shortBadge,
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _openAppealsManagerDialog,
                        icon: const Icon(Icons.gavel_rounded, size: 16),
                        label: Text(
                          appealsCount > 0
                              ? 'التظلمات ($appealsCount)'
                              : 'وحدة التظلمات',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFB45309),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _showSupabaseSyncDialog,
                        icon: Icon(
                          isSupaConnected
                              ? Icons.bolt_rounded
                              : Icons.cloud_sync_rounded,
                          size: 16,
                          color: isSupaConnected
                              ? Colors.amberAccent
                              : Colors.white,
                        ),
                        label: Text(
                          isSupaConnected
                              ? 'Supabase (مباشر)'
                              : 'ربط Supabase سحابي',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: isSupaConnected
                              ? const Color(0xFF047857)
                              : const Color(0xFF334155),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed:
                            role.canApplyMercy ? _openMercyEngineDialog : null,
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                        label: Text(
                          mercyCount > 0
                              ? 'قواعد الرأفة ($mercyCount مفعّلة)'
                              : 'محرك الرأفة والرفع',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF7C3AED),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _openAuditTrailDialog,
                        icon: const Icon(Icons.security_update_good_rounded,
                            size: 16),
                        label: Text(
                          'سجل الرقابة (${DatabaseService.getAuditLogs().length})',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: widget.isDark
                              ? Colors.amber.shade300
                              : const Color(0xFFB45309),
                          side: BorderSide(
                            color: widget.isDark
                                ? Colors.amber.shade700
                                : const Color(0xFFB45309),
                            width: 1.2,
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 9),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (DatabaseService.isResultLocked)
                        FilledButton.icon(
                          onPressed: role.canLockOrUnlock
                              ? _openUnlockResultDialog
                              : null,
                          icon: const Icon(Icons.lock_rounded,
                              size: 16, color: Colors.white),
                          label: const Text(
                            'النتيجة مشمعة (فك القفل)',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.dangerRuby,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 9),
                          ),
                        )
                      else
                        FilledButton.icon(
                          onPressed: role.canLockOrUnlock
                              ? _openLockResultDialog
                              : null,
                          icon: const Icon(Icons.lock_outline_rounded,
                              size: 16, color: Colors.white),
                          label: const Text(
                            'تشميع واعتماد النتيجة',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF991B1B),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 9),
                          ),
                        ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _showGoogleDriveSyncDialog,
                        icon: Icon(
                          GoogleDriveService.isSignedIn
                              ? Icons.cloud_done_rounded
                              : Icons.cloud_upload_rounded,
                          size: 16,
                          color: GoogleDriveService.isSignedIn
                              ? Colors.white
                              : Colors.amber.shade200,
                        ),
                        label: Text(
                          GoogleDriveService.isSignedIn
                              ? (GoogleDriveService.autoSyncEnabled
                                  ? 'Drive (تلقائي)'
                                  : 'Drive (متصل)')
                              : 'Google Drive',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: GoogleDriveService.isSignedIn
                              ? const Color(0xFF0F766E)
                              : const Color(0xFF1E3A8A),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _openRestoreBackupDialog,
                        icon: const Icon(Icons.settings_backup_restore_rounded,
                            size: 16),
                        label: const Text(
                          'استعادة نسخة (JSON)',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PremiumColors.csBlue,
                          side: const BorderSide(
                              color: PremiumColors.csBlue, width: 1.3),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color:
                              PremiumColors.successEmerald.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color:
                                PremiumColors.successEmerald.withOpacity(0.6),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 14,
                              color: PremiumColors.successEmerald,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$_academicYear | $_semesterName',
                              style: const TextStyle(
                                color: PremiumColors.successEmerald,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: widget.onLogout,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                        label: const Text('تبديل الكنترول',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PremiumColors.dangerRuby,
                          side: const BorderSide(
                              color: PremiumColors.dangerRuby, width: 1.2),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 9),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ==================== نافذة المزامنة السحابية الحية وتعدد الأجهزة (Supabase) ====================
  void _showSupabaseSyncDialog() {
    final urlCtrl = TextEditingController(text: SupabaseService.projectUrl);
    final keyCtrl = TextEditingController(text: SupabaseService.anonKey);
    bool obscureKey = true;
    bool isWorking = false;
    bool showSqlBox = false;
    String? feedbackMsg;
    bool feedbackSuccess = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final isConnected = SupabaseService.isConnected;

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.bolt_rounded,
                      color: Color(0xFF059669), size: 26),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'المزامنة السحابية الحية وتعدد الأجهزة (Supabase)',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15.5),
                      ),
                      Text(
                        'مزامنة لحظية فورية بين أجهزة الكنترول (Windows & Web) مع الحفظ الأوفلاين التلقائي',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 660,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isConnected
                            ? const Color(0xFF059669).withOpacity(0.1)
                            : Colors.blueGrey.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isConnected
                              ? const Color(0xFF059669)
                              : Colors.blueGrey.shade300,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isConnected
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_off_rounded,
                            color: isConnected
                                ? const Color(0xFF059669)
                                : Colors.blueGrey,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isConnected
                                      ? '✅ متصل بسيرفر Supabase ومفعّل لتعدد الأجهزة'
                                      : 'الحالة: غير متصل بالسحابة (يعمل محلياً Offline فقط)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: isConnected
                                        ? const Color(0xFF059669)
                                        : null,
                                  ),
                                ),
                                if (SupabaseService.lastSyncTimestamp != null)
                                  Text(
                                    'آخر مزامنة ناجحة: ${SupabaseService.lastSyncTimestamp}',
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey),
                                  ),
                              ],
                            ),
                          ),
                          if (isConnected)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  foregroundColor: PremiumColors.dangerRuby),
                              onPressed: () async {
                                await SupabaseService.disconnect(
                                    clearSavedCredentials: true);
                                setModalState(() {
                                  urlCtrl.clear();
                                  keyCtrl.clear();
                                  feedbackMsg = 'تم قطع الاتصال بالسحابة.';
                                  feedbackSuccess = false;
                                });
                                setState(() {});
                              },
                              icon:
                                  const Icon(Icons.link_off_rounded, size: 16),
                              label: const Text('فصل الربط'),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (feedbackMsg != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: (feedbackSuccess
                                  ? PremiumColors.successEmerald
                                  : PremiumColors.dangerRuby)
                              .withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: feedbackSuccess
                                ? PremiumColors.successEmerald
                                : PremiumColors.dangerRuby,
                          ),
                        ),
                        child: Text(
                          feedbackMsg!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: feedbackSuccess
                                ? PremiumColors.successEmerald
                                : PremiumColors.dangerRuby,
                          ),
                        ),
                      ),
                    ],
                    const Text(
                      'بيانات الاتصال بمشروع Supabase (من Project Settings ➔ API):',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Project URL',
                        hintText: 'https://xxxxxxxxxxxx.supabase.co',
                        prefixIcon: Icon(Icons.link_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: keyCtrl,
                      obscureText: obscureKey,
                      decoration: InputDecoration(
                        labelText: 'Anon Public Key (API Key)',
                        hintText: 'sb_publishable_... أو eyJhbGciOi...',
                        prefixIcon: const Icon(Icons.vpn_key_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(obscureKey
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded),
                          onPressed: () =>
                              setModalState(() => obscureKey = !obscureKey),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF047857)),
                          onPressed: isWorking
                              ? null
                              : () async {
                                  setModalState(() {
                                    isWorking = true;
                                    feedbackMsg = null;
                                  });
                                  final ok =
                                      await SupabaseService.connectAndVerify(
                                    url: urlCtrl.text,
                                    key: keyCtrl.text,
                                  );
                                  setModalState(() {
                                    isWorking = false;
                                    feedbackSuccess = ok;
                                    feedbackMsg = ok
                                        ? '🎉 تم الربط ومزامنة بيانات الكنترول بنجاح! أي جهاز آخر يدخل بنفس البيانات سيتزامن لحظياً.'
                                        : (SupabaseService.lastError ??
                                            'فشل الاتصال');
                                    if (!ok &&
                                        (feedbackMsg?.contains('SQL') ??
                                            false)) {
                                      showSqlBox = true;
                                    }
                                  });
                                  setState(() {});
                                },
                          icon: isWorking
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.check_circle_rounded,
                                  size: 18),
                          label: Text(isWorking
                              ? 'جاري الاختبار والربط...'
                              : 'حفظ والاتصال بالسيرفر'),
                        ),
                        if (isConnected) ...[
                          OutlinedButton.icon(
                            onPressed: isWorking
                                ? null
                                : () async {
                                    setModalState(() => isWorking = true);
                                    final ok = await SupabaseService
                                        .pushActiveControlState();
                                    setModalState(() {
                                      isWorking = false;
                                      feedbackSuccess = ok;
                                      feedbackMsg = ok
                                          ? '⬆️ تم رفع أحدث بيانات الفرقة الحالية إلى Supabase بنجاح!'
                                          : SupabaseService.lastError;
                                    });
                                  },
                            icon: const Icon(Icons.cloud_upload_rounded,
                                size: 16),
                            label: const Text('رفع للسحابة الآن',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          OutlinedButton.icon(
                            onPressed: isWorking
                                ? null
                                : () async {
                                    setModalState(() => isWorking = true);
                                    final ok = await SupabaseService
                                        .pullActiveControlState();
                                    setModalState(() {
                                      isWorking = false;
                                      feedbackSuccess = ok;
                                      feedbackMsg = ok
                                          ? '⬇️ تم سحب وتحديث أحدث بيانات الفرقة من السحابة!'
                                          : (SupabaseService.lastError ??
                                              'لا توجد بيانات مرفوعة لهذه الفرقة على السحابة بعد.');
                                    });
                                    if (ok) {
                                      setState(
                                          () => _refreshDataFromDatabase());
                                    }
                                  },
                            icon: const Icon(Icons.cloud_download_rounded,
                                size: 16),
                            label: const Text('سحب من السحابة',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                                backgroundColor: PremiumColors.csBlue),
                            onPressed: isWorking
                                ? null
                                : () async {
                                    setModalState(() => isWorking = true);
                                    final pub = await SupabaseService
                                        .publishResultsToCloud();
                                    setModalState(() {
                                      isWorking = false;
                                      feedbackSuccess = pub.success;
                                      feedbackMsg = pub.message;
                                    });
                                  },
                            icon: const Icon(Icons.public_rounded, size: 16),
                            label: const Text('نشر النتيجة للطلاب',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                        ],
                      ],
                    ),
                    const Divider(height: 22),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: SupabaseService.autoSyncEnabled,
                      activeColor: const Color(0xFF047857),
                      title: const Text(
                        'مزامنة تلقائية في الخلفية عند كل تعديل أو رصد درجة',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      onChanged: (v) async {
                        await SupabaseService.setAutoSync(v);
                        setModalState(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: SupabaseService.realtimeEnabled,
                      activeColor: const Color(0xFF047857),
                      title: const Text(
                        'استقبال التحديثات الحية فوراً من الأجهزة الأخرى (Realtime Stream)',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      onChanged: (v) async {
                        await SupabaseService.setRealtimeEnabled(v);
                        setModalState(() {});
                      },
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'إعداد جداول قاعدة البيانات في Supabase (لأول مرة فقط):',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () async {
                                await Clipboard.setData(const ClipboardData(
                                    text: SupabaseService.setupSqlScript));
                                setModalState(() {
                                  feedbackSuccess = true;
                                  feedbackMsg =
                                      '📋 تم نسخ كود SQL بالكامل! الصقه في SQL Editor داخل Supabase واضغط Run.';
                                });
                              },
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: const Text('نسخ كود SQL',
                                  style: TextStyle(fontSize: 11.5)),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setModalState(() => showSqlBox = !showSqlBox),
                              child: Text(
                                showSqlBox ? 'إخفاء الكود' : 'عرض الكود',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (showSqlBox) ...[
                      const SizedBox(height: 6),
                      Container(
                        height: 140,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: SingleChildScrollView(
                          child: SelectableText(
                            SupabaseService.setupSqlScript,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFF38BDF8),
                            ),
                          ),
                        ),
                      ),
                    ],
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

  // ==================== نافذة إدارة التظلمات وإعادة الرصد (Appeals Workflow) ====================
  void _openAppealsManagerDialog() {
    final receiptCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final revCwCtrl = TextEditingController();
    final revWrCtrl = TextEditingController();

    int selectedSid = _students.isNotEmpty ? _students.first.id : 0;
    String selectedCName = _courses.isNotEmpty ? _courses.first.name : '';
    final canManage = DatabaseService.activeRole.canManageAppeals;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final appeals = DatabaseService.getAppeals();

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFB45309).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.gavel_rounded,
                      color: Color(0xFFB45309), size: 26),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'وحدة التظلمات وإعادة الرصد والمراجعة (Grade Appeals)',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15.5),
                      ),
                      Text(
                        'تسجيل وفحص التظلمات وتعديل الدرجة المستحقة بأمان دون فك تشميع الكنترول بالكامل',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 820,
              height: 520,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_students.isNotEmpty && _courses.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF0B1324)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: widget.isDark
                              ? PremiumColors.darkBorder
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('تسجيل طلب تظلم جديد:',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 12.5)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              SizedBox(
                                width: 120,
                                child: TextFormField(
                                  controller: receiptCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'رقم الإيصال',
                                    hintText: 'مثال: 4052',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: DropdownButtonFormField<int>(
                                  isExpanded: true,
                                  value:
                                      _students.any((s) => s.id == selectedSid)
                                          ? selectedSid
                                          : _students.first.id,
                                  decoration: const InputDecoration(
                                      labelText: 'الطالب المتظلم'),
                                  items: _students
                                      .map((s) => DropdownMenuItem(
                                            value: s.id,
                                            child: Text(
                                              '[${s.id}] ${s.name}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setModalState(() => selectedSid = v);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  value: _courses
                                          .any((c) => c.name == selectedCName)
                                      ? selectedCName
                                      : _courses.first.name,
                                  decoration: const InputDecoration(
                                      labelText: 'المقرر المتظلم فيه'),
                                  items: _courses
                                      .map((c) => DropdownMenuItem(
                                            value: c.name,
                                            child: Text(
                                              '${c.code} - ${c.name}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setModalState(() => selectedCName = v);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFFB45309)),
                                onPressed: canManage
                                    ? () {
                                        final st = _students.firstWhere(
                                            (s) => s.id == selectedSid);
                                        final cr = _courses.firstWhere(
                                            (c) => c.name == selectedCName);
                                        DatabaseService.submitGradeAppeal(
                                          receiptNumber: receiptCtrl.text,
                                          student: st,
                                          course: cr,
                                        );
                                        receiptCtrl.clear();
                                        setModalState(() {});
                                        setState(() {});
                                      }
                                    : null,
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: const Text('تسجيل التظلم'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: appeals.isEmpty
                        ? const Center(
                            child: Text(
                              'لا توجد طلبات تظلم مسجلة حالياً.',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            itemCount: appeals.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final ap = appeals[i];
                              final isPending = ap.status == 'PENDING';
                              final isApproved = ap.status == 'APPROVED';

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isApproved
                                      ? PremiumColors.successEmerald
                                          .withOpacity(0.08)
                                      : (isPending
                                          ? Colors.amber.withOpacity(0.08)
                                          : Colors.grey.withOpacity(0.06)),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isApproved
                                        ? PremiumColors.successEmerald
                                        : (isPending
                                            ? Colors.amber.shade700
                                            : Colors.grey.shade400),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'إيصال #${ap.receiptNumber} — [${ap.studentId}] ${ap.studentName} | مقرر: ${ap.courseName}',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12.5),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            isPending
                                                ? 'الدرجة المرصودة: أعمال ${ap.oldCoursework.toStringAsFixed(0)} + تحريري ${ap.oldWritten.toStringAsFixed(0)} = ${ap.oldTotal.toStringAsFixed(0)} (${ap.oldGrade})'
                                                : '${ap.statusLabel} | قبل: ${ap.oldTotal.toStringAsFixed(0)} (${ap.oldGrade}) ➔ بعد: ${ap.newTotal.toStringAsFixed(0)} (${ap.newGrade})',
                                            style:
                                                const TextStyle(fontSize: 11.5),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isPending && canManage)
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                            backgroundColor:
                                                PremiumColors.csBlue),
                                        onPressed: () {
                                          revCwCtrl.text = ap.oldCoursework
                                              .toStringAsFixed(0);
                                          revWrCtrl.text =
                                              ap.oldWritten.toStringAsFixed(0);
                                          notesCtrl.clear();
                                          pinCtrl.clear();

                                          showDialog(
                                            context: context,
                                            builder: (subCtx) => AlertDialog(
                                              title: Text(
                                                  'البت في تظلم [${ap.studentName}]'),
                                              content: SizedBox(
                                                width: 440,
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: TextFormField(
                                                            controller:
                                                                revCwCtrl,
                                                            keyboardType:
                                                                TextInputType
                                                                    .number,
                                                            decoration:
                                                                const InputDecoration(
                                                                    labelText:
                                                                        'أعمال السنة المعدلة (40)'),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 10),
                                                        Expanded(
                                                          child: TextFormField(
                                                            controller:
                                                                revWrCtrl,
                                                            keyboardType:
                                                                TextInputType
                                                                    .number,
                                                            decoration:
                                                                const InputDecoration(
                                                                    labelText:
                                                                        'التحريري المعدل (60)'),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 10),
                                                    TextFormField(
                                                      controller: notesCtrl,
                                                      decoration:
                                                          const InputDecoration(
                                                              labelText:
                                                                  'تقرير لجنة الفحص الفني'),
                                                    ),
                                                    const SizedBox(height: 10),
                                                    TextFormField(
                                                      controller: pinCtrl,
                                                      obscureText: true,
                                                      decoration:
                                                          const InputDecoration(
                                                              labelText:
                                                                  'الرمز التأميني لرئيس الكنترول (PIN)'),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              actions: [
                                                OutlinedButton(
                                                  onPressed: () {
                                                    final ok = DatabaseService
                                                        .resolveGradeAppeal(
                                                      appealId: ap.id,
                                                      approveAdjustment: false,
                                                      revisedCoursework40:
                                                          ap.oldCoursework,
                                                      revisedWritten60:
                                                          ap.oldWritten,
                                                      committeeNotes:
                                                          notesCtrl.text,
                                                      pin: pinCtrl.text,
                                                    );
                                                    if (ok) {
                                                      Navigator.pop(subCtx);
                                                      setModalState(() {});
                                                      setState(() {});
                                                    }
                                                  },
                                                  child: const Text(
                                                      'رفض التظلم (مطابقة)'),
                                                ),
                                                FilledButton(
                                                  style: FilledButton.styleFrom(
                                                      backgroundColor:
                                                          PremiumColors
                                                              .successEmerald),
                                                  onPressed: () {
                                                    final cw = double.tryParse(
                                                            revCwCtrl.text
                                                                .trim()) ??
                                                        ap.oldCoursework;
                                                    final wr = double.tryParse(
                                                            revWrCtrl.text
                                                                .trim()) ??
                                                        ap.oldWritten;
                                                    final ok = DatabaseService
                                                        .resolveGradeAppeal(
                                                      appealId: ap.id,
                                                      approveAdjustment: true,
                                                      revisedCoursework40: cw,
                                                      revisedWritten60: wr,
                                                      committeeNotes:
                                                          notesCtrl.text,
                                                      pin: pinCtrl.text,
                                                    );
                                                    if (ok) {
                                                      Navigator.pop(subCtx);
                                                      setModalState(() {});
                                                      setState(() {
                                                        _refreshDataFromDatabase();
                                                      });
                                                    }
                                                  },
                                                  child: const Text(
                                                      'اعتماد الدرجة الجديدة'),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                        icon: const Icon(
                                            Icons.rate_review_rounded,
                                            size: 16),
                                        label: const Text('فحص والبت'),
                                      )
                                    else if (!isPending)
                                      OutlinedButton.icon(
                                        onPressed: () {
                                          final html = ReportService
                                              .buildAppealResolutionMinuteHtml(
                                            appeal: ap,
                                            academicYear: _academicYear,
                                            semesterName: _semesterName,
                                          );
                                          ReportService.printDocument(html);
                                        },
                                        icon: const Icon(Icons.print_rounded,
                                            size: 16),
                                        label: const Text('طباعة المحضر'),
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

  // ==================== نافذة محرك قواعد الرأفة والرفع التلقائي الذكي ====================
  void _openMercyEngineDialog() {
    int maxPerCourse = 2;
    int maxPerStudent = 5;
    bool enableCoursePass = true;
    bool enableWrittenThreshold = true;
    bool enableCgpaProbation = true;
    final isLocked = DatabaseService.isResultLocked;

    List<MercyCandidate> candidates = DatabaseService.simulateMercyRules(
      maxMarksPerCourse: maxPerCourse,
      maxTotalMarksPerStudent: maxPerStudent,
      enableCoursePassRescue: enableCoursePass,
      enableWrittenThresholdRescue: enableWrittenThreshold,
      enableCgpaProbationRescue: enableCgpaProbation,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          void rerunSimulation() {
            setModalState(() {
              candidates = DatabaseService.simulateMercyRules(
                maxMarksPerCourse: maxPerCourse,
                maxTotalMarksPerStudent: maxPerStudent,
                enableCoursePassRescue: enableCoursePass,
                enableWrittenThresholdRescue: enableWrittenThreshold,
                enableCgpaProbationRescue: enableCgpaProbation,
              );
            });
          }

          final selectedCount = candidates.where((c) => c.isSelected).length;
          final activeGrants = DatabaseService.activeMercyGrantsCount;

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C3AED).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.auto_fix_high_rounded,
                      color: Color(0xFF7C3AED), size: 26),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'محرك قواعد الرأفة والرفع التلقائي الذكي (Mercy & Grace Engine)',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15.5),
                      ),
                      Text(
                        'محاكاة وتطبيق قواعد الرأفة وفق لائحة الساعات المعتمدة مع توثيق كل درجة في سجل الرقابة',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 820,
              height: 520,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isLocked)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: PremiumColors.dangerRuby.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: PremiumColors.dangerRuby),
                      ),
                      child: const Text(
                        '🔒 النتيجة مشمعة حالياً؛ يمكنك معاينة المحاكاة فقط، وللاعتماد يجب فك التشميع أولاً.',
                        style: TextStyle(
                            color: PremiumColors.dangerRuby,
                            fontWeight: FontWeight.bold,
                            fontSize: 12),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: widget.isDark
                          ? const Color(0xFF0B1324)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: widget.isDark
                            ? PremiumColors.darkBorder
                            : const Color(0xFFCBD5E1),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('الحد الأقصى للمقرر الواحد:',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 12)),
                            const SizedBox(width: 8),
                            DropdownButton<int>(
                              value: maxPerCourse,
                              items: [1, 2, 3, 4, 5]
                                  .map((m) => DropdownMenuItem(
                                      value: m, child: Text('$m درجات')))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  maxPerCourse = v;
                                  rerunSimulation();
                                }
                              },
                            ),
                            const SizedBox(width: 24),
                            const Text('الحد الأقصى للطالب بالترم:',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 12)),
                            const SizedBox(width: 8),
                            DropdownButton<int>(
                              value: maxPerStudent,
                              items: [2, 3, 4, 5, 6, 8, 10]
                                  .map((m) => DropdownMenuItem(
                                      value: m, child: Text('$m درجات')))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  maxPerStudent = v;
                                  rerunSimulation();
                                }
                              },
                            ),
                            const Spacer(),
                            if (activeGrants > 0 && !isLocked)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: PremiumColors.dangerRuby,
                                  side: const BorderSide(
                                      color: PremiumColors.dangerRuby),
                                ),
                                onPressed: () {
                                  final reset =
                                      DatabaseService.rollbackAllMercyMarks();
                                  setState(() => _refreshDataFromDatabase());
                                  rerunSimulation();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          'تم إلغاء الرأفة لـ $reset مقرر وإعادة الدرجات لوضعها الخام.'),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.undo_rounded, size: 16),
                                label: Text('تراجع عن الرأفة ($activeGrants)'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 10,
                          children: [
                            FilterChip(
                              label: const Text('إنقاذ الرسوب (F ➔ D)',
                                  style: TextStyle(fontSize: 11.5)),
                              selected: enableCoursePass,
                              onSelected: (v) {
                                enableCoursePass = v;
                                rerunSimulation();
                              },
                            ),
                            FilterChip(
                              label: const Text('جبر عتبة التحريري (18/60)',
                                  style: TextStyle(fontSize: 11.5)),
                              selected: enableWrittenThreshold,
                              onSelected: (v) {
                                enableWrittenThreshold = v;
                                rerunSimulation();
                              },
                            ),
                            FilterChip(
                              label: const Text(
                                  'إنقاذ من الإنذار (رفع CGPA ≥ 2.0)',
                                  style: TextStyle(fontSize: 11.5)),
                              selected: enableCgpaProbation,
                              onSelected: (v) {
                                enableCgpaProbation = v;
                                rerunSimulation();
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: candidates.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.check_circle_outline_rounded,
                                    size: 48, color: Colors.grey),
                                const SizedBox(height: 8),
                                const Text(
                                  'لا توجد حالات مستحقة للرأفة ضمن الحدود المختارة حالياً.',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  activeGrants > 0
                                      ? 'ملاحظة: يوجد بالفعل $activeGrants مقرر تم منحهم درجات رأفة مسبقاً.'
                                      : 'يمكنك زيادة الحد الأقصى للدرجات أو التأكد من رصد الدرجات أولاً.',
                                  style: const TextStyle(
                                      fontSize: 11.5, color: Colors.grey),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: candidates.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, i) {
                              final item = candidates[i];
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: item.isSelected
                                      ? const Color(0xFF7C3AED)
                                          .withOpacity(0.08)
                                      : Colors.grey.withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: item.isSelected
                                        ? const Color(0xFF7C3AED)
                                            .withOpacity(0.45)
                                        : Colors.grey.withOpacity(0.25),
                                  ),
                                ),
                                child: CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  value: item.isSelected,
                                  activeColor: const Color(0xFF7C3AED),
                                  onChanged: (v) => setModalState(
                                      () => item.isSelected = v ?? true),
                                  title: Text(
                                    '[${item.studentId}] ${item.studentName} (${item.department}) — مقرر: ${item.courseName}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5),
                                  ),
                                  subtitle: Text(
                                    'القاعدة: ${item.rescueType} | المجموع الخام: ${item.currentTotal.toStringAsFixed(0)} (تحريري: ${item.currentWritten.toStringAsFixed(0)}) | التقدير: ${item.beforeGrade} ➔ ${item.afterGrade} | CGPA: ${item.beforeCgpa.toStringAsFixed(3)} ➔ ${item.afterCgpa.toStringAsFixed(3)}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  secondary: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: PremiumColors.successEmerald
                                          .withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '+${item.requiredGraceMarks} درجة',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: PremiumColors.successEmerald,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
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
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED)),
                onPressed: (!isLocked && selectedCount > 0)
                    ? () {
                        final count =
                            DatabaseService.applyApprovedMercyCandidates(
                                candidates);
                        setState(() => _refreshDataFromDatabase());
                        _triggerAutoSyncIfEnabled();
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                '✨ تم اعتماد وتطبيق درجات الرأفة لعدد ($count) حالة وتوثيقها في سجل الرقابة!'),
                            backgroundColor: PremiumColors.successEmerald,
                          ),
                        );
                      }
                    : null,
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text('اعتماد وتطبيق الرأفة ($selectedCount حالة)'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ==================== نافذة استعادة قاعدة البيانات من ملف JSON ====================
  void _openRestoreBackupDialog() {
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
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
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
                      const Text(
                        'يمكنك اختيار ملف النسخة الاحتياطية (.json) الذي قمت بتنزيله سابقاً لاستعادة كافة الطلاب والمقررات والدرجات في ثانية واحدة:',
                        style: TextStyle(fontSize: 13, height: 1.5),
                      ),
                      const SizedBox(height: 16),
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
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: PremiumColors.csBlue),
                          foregroundColor: PremiumColors.csBlue,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: textController,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText:
                              'أو الصق محتوى ملف النسخة هنا مباشرة (Ctrl + V)...',
                          hintStyle: const TextStyle(fontSize: 12),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.all(12),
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
                          child: Text(
                            statusMessage!,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isSuccess
                                  ? Colors.green.shade900
                                  : Colors.red.shade900,
                              fontWeight: FontWeight.bold,
                              height: 1.4,
                            ),
                          ),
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
                          setState(() {
                            _refreshDataFromDatabase();
                            if (_students.isNotEmpty &&
                                !_students
                                    .any((s) => s.id == _selectedStudentId)) {
                              _selectedStudentId = _students.first.id;
                            }
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  '🎉 تمت استعادة قاعدة البيانات والطلاب والمقررات بنجاح كامل!'),
                              backgroundColor: PremiumColors.successEmerald,
                            ),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.check_circle_rounded),
                  label: const Text('تأكيد الاسترجاع وتحديث المنظومة فوراً'),
                  style: FilledButton.styleFrom(
                    backgroundColor: PremiumColors.successEmerald,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==================== نافذة إدارة المزامنة مع Google Drive ====================
  void _showGoogleDriveSyncDialog() {
    final folderCtrl =
        TextEditingController(text: GoogleDriveService.targetFolderName);
    final clientIdCtrl =
        TextEditingController(text: GoogleDriveService.clientId);
    bool showClientIdField = GoogleDriveService.clientId.isEmpty;
    String? localError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final isConnected = GoogleDriveService.isSignedIn;

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E3A8A).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.add_to_drive_rounded,
                      color: Color(0xFF1E3A8A), size: 26),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'النسخ الاحتياطي والمزامنة السحابية (Google Drive)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 580,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (localError != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: PremiumColors.dangerRuby.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PremiumColors.dangerRuby),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                color: PremiumColors.dangerRuby, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                localError!,
                                style: const TextStyle(
                                    color: PremiumColors.dangerRuby,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F766E).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: const Color(0xFF0F766E).withOpacity(0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.bolt_rounded,
                                  color: Color(0xFF0F766E), size: 20),
                              SizedBox(width: 6),
                              Text(
                                'النسخ السحابي المباشر (بدون مفاتيح مطورين):',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: Color(0xFF0F766E)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'يقوم بتنزيل نسخة الكنترول الاحتياطية (.json) فوراً وفتح مجلد Google Drive الخاص بك لسحب الملف وإفلاته.',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF0F766E),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                            ),
                            onPressed: () {
                              DatabaseService.exportDatabaseBackup(
                                  _academicYear, _semesterName);
                              GoogleDriveService.openGoogleDriveInBrowser(
                                  searchFolder: folderCtrl.text.trim());
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'تم تنزيل النسخة الاحتياطية وفتح Google Drive لسحب الملف وإفلاته بنجاح!'),
                                  backgroundColor: PremiumColors.successEmerald,
                                ),
                              );
                            },
                            icon:
                                const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text(
                                'تنزيل النسخة وفتح Google Drive الآن',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 24),
                    const Text(
                      'الربط الآلي والمزامنة التلقائية (Google Drive API):',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isConnected
                            ? PremiumColors.successEmerald.withOpacity(0.1)
                            : Colors.blueGrey.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isConnected
                              ? PremiumColors.successEmerald
                              : Colors.blueGrey.shade300,
                        ),
                      ),
                      child: Row(
                        children: [
                          if (GoogleDriveService.userPhotoUrl != null)
                            CircleAvatar(
                              radius: 18,
                              backgroundImage: NetworkImage(
                                  GoogleDriveService.userPhotoUrl!),
                            )
                          else
                            Icon(
                              isConnected
                                  ? Icons.check_circle_rounded
                                  : Icons.account_circle_outlined,
                              color: isConnected
                                  ? PremiumColors.successEmerald
                                  : Colors.blueGrey,
                              size: 28,
                            ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isConnected
                                      ? 'الحساب المتصل:'
                                      : 'الحالة: غير متصل',
                                  style: const TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.grey,
                                      fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  GoogleDriveService.userEmail,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: isConnected
                                        ? PremiumColors.successEmerald
                                        : Colors.blueGrey.shade800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!isConnected)
                            FilledButton.icon(
                              onPressed: _isSyncingWithDrive
                                  ? null
                                  : () async {
                                      final cid = clientIdCtrl.text.trim();
                                      if (cid.isEmpty ||
                                          cid.contains('ضع_هنا')) {
                                        setModalState(() {
                                          showClientIdField = true;
                                          localError =
                                              'يرجى إدخال معرف Google Client ID أولاً للربط الآلي، أو استخدم خيار النسخ السريع أعلاه.';
                                        });
                                        return;
                                      }

                                      setModalState(() {
                                        _isSyncingWithDrive = true;
                                        localError = null;
                                      });

                                      final ok = await GoogleDriveService.signIn(
                                          customClientId: cid);

                                      setModalState(() {
                                        _isSyncingWithDrive = false;
                                        if (!ok) {
                                          localError = GoogleDriveService
                                                  .lastError ??
                                              'فشلت المصادقة. يرجى التأكد من السماح بالنوافذ المنبثقة وصلاحية Client ID.';
                                        }
                                      });
                                      setState(() {});
                                    },
                              icon: _isSyncingWithDrive
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.login_rounded, size: 16),
                              label: Text(_isSyncingWithDrive
                                  ? 'جاري الفتح...'
                                  : 'تسجيل الدخول'),
                              style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF1E3A8A)),
                            )
                          else
                            OutlinedButton.icon(
                              onPressed: () async {
                                await GoogleDriveService.signOut();
                                setModalState(() {});
                                setState(() {});
                              },
                              icon: const Icon(Icons.logout_rounded, size: 16),
                              label: const Text('تسجيل خروج'),
                              style: OutlinedButton.styleFrom(
                                  foregroundColor: PremiumColors.dangerRuby),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'معرف العميل (Google OAuth Client ID):',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        TextButton(
                          onPressed: () => setModalState(
                              () => showClientIdField = !showClientIdField),
                          child: Text(
                            showClientIdField ? 'إخفاء' : 'تعديل المعرف',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    if (showClientIdField) ...[
                      const SizedBox(height: 4),
                      TextFormField(
                        controller: clientIdCtrl,
                        decoration: InputDecoration(
                          hintText:
                              'ألصق Client ID هنا (من Google Cloud Console)',
                          prefixIcon:
                              const Icon(Icons.vpn_key_rounded, size: 18),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        onChanged: (val) {
                          setModalState(() => localError = null);
                          GoogleDriveService.setClientId(val);
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: folderCtrl,
                      decoration: InputDecoration(
                        labelText: 'اسم المجلد في Google Drive',
                        prefixIcon: const Icon(Icons.folder_shared_rounded,
                            color: Color(0xFF1E3A8A)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (val) {
                        if (val.trim().isNotEmpty) {
                          GoogleDriveService.targetFolderName = val.trim();
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: GoogleDriveService.autoSyncEnabled
                            ? const Color(0xFF0F766E).withOpacity(0.08)
                            : Colors.grey.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: GoogleDriveService.autoSyncEnabled
                              ? const Color(0xFF0F766E)
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: CheckboxListTile(
                        value: GoogleDriveService.autoSyncEnabled,
                        activeColor: const Color(0xFF0F766E),
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'تفعيل المزامنة التلقائية الفورية (Auto-Sync)',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        subtitle: const Text(
                          'رفع نسخة سحابية لمجلد Google Drive في الخلفية عند كل حفظ للدرجات أو ترحيل للنتائج.',
                          style: TextStyle(fontSize: 10.5, color: Colors.grey),
                        ),
                        onChanged: isConnected
                            ? (val) {
                                setModalState(() {
                                  GoogleDriveService.autoSyncEnabled =
                                      val ?? false;
                                });
                                setState(() {});
                              }
                            : null,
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
                onPressed: (!isConnected || _isSyncingWithDrive)
                    ? null
                    : () async {
                        setModalState(() => _isSyncingWithDrive = true);
                        final jsonStr = DatabaseService.getBackupJsonString(
                            _academicYear, _semesterName);
                        final success =
                            await GoogleDriveService.uploadBackupToDrive(
                          academicYear: _academicYear,
                          semesterName: _semesterName,
                          jsonContent: jsonStr,
                          customFolderName: folderCtrl.text.trim(),
                        );
                        setModalState(() => _isSyncingWithDrive = false);
                        Navigator.pop(ctx);
                        setState(() {});

                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                success
                                    ? 'تم رفع النسخة الاحتياطية بنجاح إلى مجلد [${folderCtrl.text.trim()}] على Google Drive!'
                                    : 'تعذر رفع الملف: ${GoogleDriveService.lastError ?? "يرجى التحقق من الاتصال بالإنترنت"}',
                              ),
                              backgroundColor: success
                                  ? PremiumColors.successEmerald
                                  : PremiumColors.dangerRuby,
                            ),
                          );
                        }
                      },
                icon: _isSyncingWithDrive
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.cloud_upload_rounded, size: 18),
                label: Text(_isSyncingWithDrive
                    ? 'جاري الرفع السحابي...'
                    : 'مزامنة ورفع النسخة الآن إلى Drive'),
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActiveScreen() {
    switch (_selectedNavIndex) {
      case 0:
        return _buildDashboardScreen();
      case 1:
        return _buildSmartGradingGridScreen();
      case 2:
        return _buildCoursesConfigScreen();
      case 3:
        return _buildOfficialReportsCenterScreen();
      case 4:
        return _buildInstitutionSettingsScreen();
      default:
        return _buildDashboardScreen();
    }
  }

  // ==================== 1. لوحة القيادة الإحصائية (Dashboard) ====================
  Widget _buildDashboardScreen() {
    final activeDepts = _settings.activeDepartments;
    final deptSummaryText = _settings.hasSpecialization
        ? activeDepts
            .map((d) =>
                '${d.code}: ${_students.where((s) => s.department == d.code).length}')
            .join(' | ')
        : 'دفعة موحدة بدون تشعيب';

    final avgLiveCgpa = _filteredStudents.isEmpty
        ? 0.0
        : _filteredStudents
                .map((e) =>
                    DatabaseService.calculateStudentAcademicSummary(e).liveCgpa)
                .reduce((a, b) => a + b) /
            _filteredStudents.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _buildKpiCard(
              'طلاب ${_settings.levelNameAr}',
              '${_students.length} طالب',
              deptSummaryText,
              Icons.groups_rounded,
              PremiumColors.csBlue,
              tooltip: 'اضغط لعرض إحصائية وتصنيف طلاب الفرقة',
              onTap: _showStudentsCensusDialog,
            ),
            const SizedBox(width: 12),
            _buildKpiCard(
              'المقررات المطروحة',
              '${_courses.length} مقرر',
              'أساسية واختيارية ومتطلبات',
              Icons.menu_book_rounded,
              PremiumColors.isTeal,
              tooltip: 'اضغط لعرض دليل ومصفوفة المقررات',
              onTap: _showCoursesCatalogDialog,
            ),
            const SizedBox(width: 12),
            _buildKpiCard(
              'متوسط المعدل الحي (CGPA)',
              avgLiveCgpa.toStringAsFixed(3),
              'شامل نتائج الرصد والرأفة ($_selectedDepartmentFilter)',
              Icons.analytics_rounded,
              PremiumColors.goldBright,
              tooltip: 'اضغط لعرض الرسم البياني للمعدلات والتوزيع التكراري',
              onTap: _showCgpaAnalyticsDialog,
            ),
            const SizedBox(width: 12),
            _buildKpiCard(
              'حالة القيد',
              '${_filteredStudents.where((s) => s.status == "مستجد").length} مستجد',
              '${_filteredStudents.where((s) => s.status != "مستجد").length} باقي للإعادة',
              Icons.verified_user_rounded,
              PremiumColors.successEmerald,
              tooltip: 'اضغط لعرض تقرير الموقف الأكاديمي والإنذارات',
              onTap: _showAcademicStatusDialog,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: PremiumSectionPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: PremiumColors.csBlue.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.bar_chart_rounded,
                              color: PremiumColors.csBlue,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'خريطة تسجيل المقررات (${_settings.levelNameAr})',
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const Text(
                                  'توزيع كثافة الطلاب المسجلين بكل مقرر وإمكانية الانتقال المباشر للرصد',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      if (_courses.isEmpty)
                        Expanded(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.menu_book_outlined,
                                    size: 48, color: Colors.grey),
                                const SizedBox(height: 10),
                                const Text(
                                  'لا توجد مقررات مضافة لهذا الكنترول بعد',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14),
                                ),
                                const SizedBox(height: 10),
                                FilledButton.icon(
                                  onPressed: () =>
                                      setState(() => _selectedNavIndex = 2),
                                  icon: const Icon(Icons.add_rounded),
                                  label:
                                      const Text('إضافة مقررات من الإعدادات'),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView.separated(
                            itemCount: _courses.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, idx) {
                              final c = _courses[idx];
                              final totalEnr = _students
                                  .where((s) =>
                                      s.enrolledCourses.contains(c.name))
                                  .length;
                              final barColor = c.departments.length > 1
                                  ? PremiumColors.goldBright
                                  : PremiumColors.isTeal;

                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: widget.isDark
                                      ? const Color(0xFF0B1324)
                                          .withOpacity(0.65)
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
                                    Expanded(
                                      flex: 4,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            c.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${c.code} • ${c.creditHours} ساعات • ${c.instructor}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color: widget.isDark
                                                  ? PremiumColors
                                                      .darkTextSecondary
                                                  : PremiumColors
                                                      .lightTextSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 3,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: LinearProgressIndicator(
                                          value: _students.isNotEmpty
                                              ? (totalEnr /
                                                      _students.length
                                                          .toDouble())
                                                  .clamp(0.0, 1.0)
                                              : 0.0,
                                          minHeight: 9,
                                          backgroundColor: widget.isDark
                                              ? Colors.white.withOpacity(0.08)
                                              : const Color(0xFFE2E8F0),
                                          color: barColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      width: 72,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: barColor.withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'إجمالي: $totalEnr',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 11,
                                          color: widget.isDark
                                              ? Colors.white
                                              : const Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton.tonalIcon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: PremiumColors.isTeal
                                            .withOpacity(0.16),
                                        foregroundColor: PremiumColors.isTeal,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 7,
                                        ),
                                        minimumSize: Size.zero,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _selectedCourseName = c.name;
                                          _selectedNavIndex = 1;
                                        });
                                      },
                                      icon: const Icon(Icons.edit_note_rounded,
                                          size: 15),
                                      label: const Text(
                                        'رصد',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                        ),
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
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 2,
                child: PremiumSectionPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color:
                                      PremiumColors.goldBright.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.people_alt_rounded,
                                  color: PremiumColors.academicGold,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'سجل الطلاب (${_filteredStudents.length} طالب)',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 6),
                                  minimumSize: Size.zero,
                                  foregroundColor: PremiumColors.csBlue,
                                  side: const BorderSide(
                                      color: PremiumColors.csBlue),
                                ),
                                onPressed: (DatabaseService.isResultLocked ||
                                        !DatabaseService
                                            .activeRole.canEditStructure)
                                    ? null
                                    : _openBulkStudentsImportDialog,
                                icon: const Icon(Icons.upload_file_rounded,
                                    size: 14),
                                label: const Text('استيراد Excel',
                                    style: TextStyle(fontSize: 11)),
                              ),
                              const SizedBox(width: 6),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: PremiumColors.academicGold,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 6),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: (DatabaseService.isResultLocked ||
                                        !DatabaseService
                                            .activeRole.canEditStructure)
                                    ? null
                                    : () => _openStudentEditDialog(),
                                icon: const Icon(Icons.person_add_rounded,
                                    size: 14),
                                label: const Text('إضافة طالب',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      if (_filteredStudents.isEmpty)
                        Expanded(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.group_add_outlined,
                                    size: 48, color: Colors.grey),
                                const SizedBox(height: 10),
                                const Text(
                                  'قائمة طلاب هذه الفرقة فارغة حالياً',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5),
                                ),
                                const SizedBox(height: 10),
                                FilledButton.icon(
                                  onPressed: _openBulkStudentsImportDialog,
                                  icon: const Icon(Icons.upload_file_rounded),
                                  label:
                                      const Text('استيراد كشف الطلاب من Excel'),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView.separated(
                            itemCount: _filteredStudents.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, i) {
                              final st = _filteredStudents[i];
                              final deptColor = _getDeptColor(st.department);
                              final summary = DatabaseService
                                  .calculateStudentAcademicSummary(st);

                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: widget.isDark
                                      ? const Color(0xFF0B1324)
                                          .withOpacity(0.65)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: widget.isDark
                                        ? PremiumColors.darkBorder
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: deptColor.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(9),
                                        border: Border.all(
                                            color: deptColor.withOpacity(0.45)),
                                      ),
                                      child: Text(
                                        st.department == 'GENERAL'
                                            ? 'عام'
                                            : st.department,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          color: deptColor,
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
                                            '${st.id} - ${st.name}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${st.levelLabel} • مسجل: ${st.registeredHours}/${st.maxAllowedHours}س • ${summary.standingLabel}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: widget.isDark
                                                  ? PremiumColors
                                                      .darkTextSecondary
                                                  : PremiumColors
                                                      .lightTextSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: summary.liveCgpa >= 2.0
                                            ? PremiumColors.successEmerald
                                                .withOpacity(0.15)
                                            : PremiumColors.dangerRuby
                                                .withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        summary.liveCgpa.toStringAsFixed(2),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 11,
                                          color: summary.liveCgpa >= 2.0
                                              ? PremiumColors.successEmerald
                                              : PremiumColors.dangerRuby,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      icon: Icon(
                                        Icons.edit_note_rounded,
                                        size: 20,
                                        color: widget.isDark
                                            ? Colors.white70
                                            : PremiumColors.royalNavy,
                                      ),
                                      tooltip: 'تعديل القسم أو المواد المسجلة',
                                      onPressed: (DatabaseService
                                                  .isResultLocked ||
                                              !DatabaseService
                                                  .activeRole.canEditStructure)
                                          ? null
                                          : () => _openStudentEditDialog(
                                              studentToEdit: st),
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
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKpiCard(
    String title,
    String value,
    String subtitle,
    IconData icon,
    Color accent, {
    VoidCallback? onTap,
    String? tooltip,
  }) {
    return Expanded(
      child: PremiumHoverCard(
        onTap: onTap,
        accentColor: accent,
        padding: const EdgeInsets.all(14.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    accent.withOpacity(0.22),
                    accent.withOpacity(0.08),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withOpacity(0.35)),
              ),
              child: Icon(icon, color: accent, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: widget.isDark
                                ? Colors.white70
                                : const Color(0xFF475569),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (onTap != null)
                        Tooltip(
                          message: tooltip ?? 'اضغط لعرض التفاصيل',
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: accent.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              Icons.open_in_new_rounded,
                              size: 13,
                              color: accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: widget.isDark
                          ? Colors.white54
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 2. شاشة الرصد الذكي للدرجات ====================
  Widget _buildSmartGradingGridScreen() {
    final enrolled = _activeCourseStudents;
    final courseGrades =
        DatabaseService.getGradesForCourse(_activeCourse.name);
    final isCourseAvailableInDept = _selectedDepartmentFilter == 'ALL' ||
        _activeCourse.departments.contains(_selectedDepartmentFilter);
    final isLocked = DatabaseService.isResultLocked ||
        !DatabaseService.activeRole.canEditGrades;
    final role = DatabaseService.activeRole;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isLocked)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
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
                        color: PremiumColors.dangerRuby, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DatabaseService.isResultLocked
                                ? '🔒 تم تشميع واعتماد النتيجة رسمياً من لجنة الكنترول والعميد'
                                : '👁️ وضع المراجعة والتدقيق (قراءة فقط حسب صلاحيات حسابك)',
                            style: const TextStyle(
                              color: PremiumColors.dangerRuby,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            DatabaseService.isResultLocked
                                ? 'كافة خانات الدرجات وأزرار التسكين مغلقة حالياً للقراءة والطباعة فقط (معتمدة بواسطة: ${DatabaseService.lockedBy ?? _settings.controlHeadName} بتاريخ ${DatabaseService.lockedAt ?? ""}).'
                                : 'حسابك مسجل بصلاحية مراجع / عميد الكلية؛ يمكنك استعراض الدرجات وطباعة التقارير دون تعديل.',
                            style: TextStyle(
                              color: widget.isDark
                                  ? Colors.white70
                                  : const Color(0xFF475569),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (DatabaseService.isResultLocked &&
                        role.canLockOrUnlock)
                      TextButton.icon(
                        onPressed: _openUnlockResultDialog,
                        icon: const Icon(Icons.key_rounded, size: 16),
                        label: const Text('طلب فك التشميع',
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
                            if (_courses.isNotEmpty)
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 330),
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  value: _courses.any((c) =>
                                          c.name == _selectedCourseName)
                                      ? _selectedCourseName
                                      : _courses.first.name,
                                  items: _courses
                                      .map((c) => DropdownMenuItem(
                                            value: c.name,
                                            child: Text(
                                              '${c.name} (${c.departments.join("+")}) [${c.courseTypeLabel}]',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: (_selectedDepartmentFilter !=
                                                            'ALL' &&
                                                        !c.departments.contains(
                                                            _selectedDepartmentFilter))
                                                    ? Colors.grey
                                                    : null,
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(
                                          () => _selectedCourseName = val);
                                    }
                                  },
                                ),
                              )
                            else
                              const Text('لا توجد مقررات مضافة',
                                  style: TextStyle(color: Colors.grey)),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: enrolled.isNotEmpty
                                    ? PremiumColors.goldBright.withOpacity(0.15)
                                    : Colors.grey.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: enrolled.isNotEmpty
                                      ? PremiumColors.goldBright
                                      : Colors.grey,
                                ),
                              ),
                              child: Text(
                                'الطلاب المسجلين: ${enrolled.length} طالب',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: enrolled.isNotEmpty
                                      ? PremiumColors.goldBright
                                      : Colors.grey,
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
                              onPressed: role.canApplyMercy
                                  ? _openMercyEngineDialog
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
                                  ? _openSecretNumbersManagerDialog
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
                                  ? _downloadCourseTemplateCsv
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
                                  ? _openSmartImportDialog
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
            const Divider(height: 20),
            if (_courses.isEmpty || !isCourseAvailableInDept || enrolled.isEmpty)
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
                          _courses.isEmpty
                              ? 'لا توجد مقررات مضافة لهذا الكنترول بعد'
                              : 'مقرر ${_activeCourse.name} مطروح لشعبة (${_activeCourse.departments.join(" و ")}) فقط',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'لا يوجد طلاب مسجلون في هذا المقرر ضمن الفلتر المحدد حالياً.',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: () => _onDepartmentFilterChanged('ALL'),
                          child: Text('عرض كل الشعب (${_students.length})'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: 1340,
                    child: ListView.separated(
                      itemCount: enrolled.length,
                      separatorBuilder: (_, __) => const Divider(height: 6),
                      itemBuilder: (context, idx) {
                        final st = enrolled[idx];
                        final g = courseGrades.putIfAbsent(
                            st.id, () => GradeEntry());

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 250,
                                child: Text(
                                  '${idx + 1}. [${st.id}] ${st.name} (${st.department})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              _buildGradeInputBox(
                                  fieldKey: ValueKey(
                                      '${_activeCourse.name}_${st.id}_att'),
                                  label: 'حضور (5)',
                                  currentVal: g.attendance5,
                                  maxVal: 5,
                                  onChanged: isLocked
                                      ? null
                                      : (v) {
                                          setState(() {
                                            g.attendance5 = v;
                                            DatabaseService.saveGrade(
                                              courseName: _activeCourse.name,
                                              studentId: st.id,
                                              grade: g,
                                            );
                                            _triggerAutoSyncIfEnabled();
                                          });
                                        }),
                              const SizedBox(width: 6),
                              _buildGradeInputBox(
                                  fieldKey: ValueKey(
                                      '${_activeCourse.name}_${st.id}_prac'),
                                  label: 'عملي (10)',
                                  currentVal: g.practical10,
                                  maxVal: 10,
                                  onChanged: isLocked
                                      ? null
                                      : (v) {
                                          setState(() {
                                            g.practical10 = v;
                                            DatabaseService.saveGrade(
                                              courseName: _activeCourse.name,
                                              studentId: st.id,
                                              grade: g,
                                            );
                                            _triggerAutoSyncIfEnabled();
                                          });
                                        }),
                              const SizedBox(width: 6),
                              _buildGradeInputBox(
                                  fieldKey: ValueKey(
                                      '${_activeCourse.name}_${st.id}_mid'),
                                  label: 'ميدترم (15)',
                                  currentVal: g.midterm15,
                                  maxVal: 15,
                                  onChanged: isLocked
                                      ? null
                                      : (v) {
                                          setState(() {
                                            g.midterm15 = v;
                                            DatabaseService.saveGrade(
                                              courseName: _activeCourse.name,
                                              studentId: st.id,
                                              grade: g,
                                            );
                                            _triggerAutoSyncIfEnabled();
                                          });
                                        }),
                              const SizedBox(width: 6),
                              _buildGradeInputBox(
                                  fieldKey: ValueKey(
                                      '${_activeCourse.name}_${st.id}_oral'),
                                  label: 'شفهي (10)',
                                  currentVal: g.oral10,
                                  maxVal: 10,
                                  onChanged: isLocked
                                      ? null
                                      : (v) {
                                          setState(() {
                                            g.oral10 = v;
                                            DatabaseService.saveGrade(
                                              courseName: _activeCourse.name,
                                              studentId: st.id,
                                              grade: g,
                                            );
                                            _triggerAutoSyncIfEnabled();
                                          });
                                        }),
                              const SizedBox(width: 10),
                              Container(
                                width: 90,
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
                              ),
                              const SizedBox(width: 10),
                              _buildGradeInputBox(
                                  fieldKey: ValueKey(
                                      '${_activeCourse.name}_${st.id}_wr'),
                                  label: 'تحريري (60)',
                                  currentVal: g.written60,
                                  maxVal: 60,
                                  onChanged: isLocked
                                      ? null
                                      : (v) {
                                          setState(() {
                                            g.written60 = v;
                                            g.specialStatus = null;
                                            DatabaseService.saveGrade(
                                              courseName: _activeCourse.name,
                                              studentId: st.id,
                                              grade: g,
                                            );
                                            _triggerAutoSyncIfEnabled();
                                          });
                                        }),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: const Text('غ (غياب)',
                                    style: TextStyle(fontSize: 11)),
                                selected: g.isAbsent,
                                onSelected: isLocked
                                    ? null
                                    : (val) {
                                        setState(() {
                                          g.specialStatus = val ? 'غ' : null;
                                          DatabaseService.saveGrade(
                                            courseName: _activeCourse.name,
                                            studentId: st.id,
                                            grade: g,
                                          );
                                          _triggerAutoSyncIfEnabled();
                                        });
                                      },
                              ),
                              const SizedBox(width: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: g.gradePoints > 0
                                      ? PremiumColors.successEmerald
                                          .withOpacity(0.15)
                                      : PremiumColors.dangerRuby
                                          .withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'المجموع: ${g.total100.toStringAsFixed(0)} | التقدير: ${g.letterGrade} (${g.gradePoints})',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: g.gradePoints > 0
                                            ? PremiumColors.successEmerald
                                            : PremiumColors.dangerRuby,
                                      ),
                                    ),
                                    if (g.hasGraceMarks) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF7C3AED),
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

  Widget _buildGradeInputBox({
    required Key fieldKey,
    required String label,
    required double? currentVal,
    required double maxVal,
    required ValueChanged<double?>? onChanged,
  }) {
    final isReadOnly = onChanged == null;
    bool isOutOfRange = false;

    return StatefulBuilder(
      key: fieldKey,
      builder: (context, setBoxState) {
        return SizedBox(
          width: 88,
          child: TextFormField(
            initialValue: currentVal?.toString() ?? '',
            enabled: !isReadOnly,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: label,
              labelStyle: TextStyle(
                fontSize: 10.5,
                color: isOutOfRange
                    ? PremiumColors.dangerRuby
                    : (isReadOnly ? Colors.grey : null),
              ),
              enabledBorder: isOutOfRange
                  ? OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(
                          color: PremiumColors.dangerRuby, width: 2),
                    )
                  : null,
              focusedBorder: isOutOfRange
                  ? OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(
                          color: PremiumColors.dangerRuby, width: 2.2),
                    )
                  : null,
              prefixIcon: isReadOnly
                  ? const Icon(Icons.lock_outline_rounded,
                      size: 12, color: Colors.grey)
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
            onChanged: (txt) {
              if (onChanged == null) return;
              if (txt.trim().isEmpty) {
                setBoxState(() => isOutOfRange = false);
                onChanged(null);
                return;
              }
              final parsed = double.tryParse(txt.trim());
              if (parsed != null && parsed <= maxVal && parsed >= 0) {
                setBoxState(() => isOutOfRange = false);
                onChanged(parsed);
              } else {
                setBoxState(() => isOutOfRange = true);
              }
            },
          ),
        );
      },
    );
  }

  // ==================== 4. مركز التقارير والشهادات الرسمية ====================
  Widget _buildOfficialReportsCenterScreen() {
    final enrolled = _activeCourseStudents;
    final courseGrades =
        DatabaseService.getGradesForCourse(_activeCourse.name);
    final availableStudents = _filteredStudents;
    final isCourseAvailableInDept = _selectedDepartmentFilter == 'ALL' ||
        _activeCourse.departments.contains(_selectedDepartmentFilter);

    final totalComm = _totalCommittees;
    final validCommitteeNumber = _selectedCommitteeNumber <= totalComm
        ? _selectedCommitteeNumber
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text(
                    'المقرر:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(width: 8),
                  if (_courses.isNotEmpty)
                    DropdownButton<String>(
                      value: _courses.any((c) => c.name == _selectedCourseName)
                          ? _selectedCourseName
                          : _courses.first.name,
                      items: _courses
                          .map((c) => DropdownMenuItem(
                                value: c.name,
                                child: Text(
                                  '${c.name} (${c.departments.join("+")})',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: (_selectedDepartmentFilter !=
                                                'ALL' &&
                                            !c.departments.contains(
                                                _selectedDepartmentFilter))
                                        ? Colors.grey
                                        : null,
                                  ),
                                ),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedCourseName = val;
                            _selectedCommitteeNumber = 0;
                          });
                        }
                      },
                    ),
                  const SizedBox(width: 14),
                  const Text('سعة اللجنة:',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 75,
                    height: 38,
                    child: TextFormField(
                      initialValue: _committeeCapacity.toString(),
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 8),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (val) {
                        final parsed = int.tryParse(val.trim());
                        if (parsed != null && parsed > 0) {
                          setState(() {
                            _committeeCapacity = parsed;
                            _selectedCommitteeNumber = 0;
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Text(
                    'اللجنة:',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: PremiumColors.csBlue),
                  ),
                  const SizedBox(width: 6),
                  DropdownButton<int>(
                    value: validCommitteeNumber,
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(
                          'كل اللجان ($totalComm لجان)',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      for (int c = 1; c <= totalComm; c++)
                        DropdownMenuItem(
                          value: c,
                          child: Text(
                            'لجنة ($c) من ($totalComm)',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _selectedCommitteeNumber = v);
                      }
                    },
                  ),
                  const SizedBox(width: 18),
                  const Text(
                    'بحث بالطالب:',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: PremiumColors.csBlue),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 250,
                    height: 38,
                    child: Autocomplete<StudentRecord>(
                      initialValue: TextEditingValue(
                          text:
                              '[${_activeStudent.id}] ${_activeStudent.name}'),
                      displayStringForOption: (st) => '[${st.id}] ${st.name}',
                      optionsBuilder: (TextEditingValue textEditingValue) {
                        final query =
                            textEditingValue.text.trim().toLowerCase();
                        if (query.isEmpty) {
                          return availableStudents;
                        }
                        return availableStudents.where((st) {
                          return st.id.toString().contains(query) ||
                              st.name.toLowerCase().contains(query);
                        });
                      },
                      onSelected: (StudentRecord selected) {
                        setState(() {
                          _selectedStudentId = selected.id;
                        });
                      },
                      fieldViewBuilder:
                          (context, controller, focusNode, onFieldSubmitted) {
                        return TextFormField(
                          controller: controller,
                          focusNode: focusNode,
                          decoration: InputDecoration(
                            hintText: 'اكتب كود أو اسم الطالب...',
                            prefixIcon:
                                const Icon(Icons.search_rounded, size: 18),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 8),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 20),
                  FilledButton.icon(
                    onPressed: _exportFullMasterExcel,
                    icon: const Icon(Icons.grid_on_rounded, size: 16),
                    label: const Text('شيت النتيجة العام (Excel)',
                        style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      backgroundColor: PremiumColors.academicGold,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!isCourseAvailableInDept && _courses.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.12),
              border: Border.all(color: Colors.amber, width: 1.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Colors.amber, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'تنبيه: مقرر ${_activeCourse.name} مطروح لشعبة (${_activeCourse.departments.join(" و ")}) فقط.',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () => _onDepartmentFilterChanged(
                      _activeCourse.departments.first),
                  child: Text(
                      'التبديل لشعبة ${_activeCourse.departments.first}',
                      style: const TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
        Expanded(
          child: GridView.count(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.35,
            children: [
              _buildReportActionCard(
                title: '1. كشف حضور وانصراف اللجان',
                subtitle: _selectedCommitteeNumber == 0
                    ? 'طباعة كشوف كل اللجان ($totalComm لجان) دفعة واحدة مع مقر القاعة وفواصل صفحات.'
                    : 'طباعة كشف لجنة رقم ($_selectedCommitteeNumber) فقط من إجمالي $totalComm لجان.',
                icon: Icons.fact_check_rounded,
                accentColor: PremiumColors.csBlue,
                onPrintPreview: () {
                  if (enrolled.isEmpty) {
                    _showNoStudentsAlert();
                    return;
                  }
                  final html = ReportService.buildAttendanceCommitteeHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                    committeeSize: _committeeCapacity,
                    committeeIndex: _selectedCommitteeNumber,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () => _downloadWordReport(
                  'attendance',
                  'كشف حضور وانصراف طلاب ${_settings.levelNameAr}',
                ),
              ),
              _buildReportActionCard(
                title: '2. بيان رصد أعمال السنة (40)',
                subtitle:
                    'نموذج أستاذ المادة: الحضور (5) + العملي (10) + الميدترم (15) + الشفهي (10) = (40).',
                icon: Icons.assignment_turned_in_rounded,
                accentColor: PremiumColors.isTeal,
                onPrintPreview: () {
                  if (enrolled.isEmpty) {
                    _showNoStudentsAlert();
                    return;
                  }
                  final html = ReportService.buildCoursework40Html(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    courseGrades: courseGrades,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                    includeGrades: true,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () => _downloadWordReport(
                  'coursework40',
                  'بيان رصد تفصيلي لدرجات أعمال السنة (40 درجة)',
                ),
              ),
              _buildReportActionCard(
                title: '3. كشف رصد الدرجات النهائي (100)',
                subtitle:
                    'أعمال السنة (40) + التحريري (60) + الرأفة = المجموع (100) مع إحصائية النجاح وتوقيعات الكنترول.',
                icon: Icons.workspace_premium_rounded,
                accentColor: PremiumColors.goldBright,
                onPrintPreview: () {
                  if (enrolled.isEmpty) {
                    _showNoStudentsAlert();
                    return;
                  }
                  final html = ReportService.buildFinalGradingSheetHtml(
                    course: _activeCourse,
                    enrolledStudents: enrolled,
                    courseGrades: courseGrades,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () => _downloadWordReport(
                  'final100',
                  'كشف رصد درجات نهائي (شيت الرصد)',
                ),
              ),
              _buildReportActionCard(
                title: '4. بطاقات أرقام الجلوس للمقاعد',
                subtitle:
                    '4 كروت منسقة لكل صفحة A4 تلصق على الديسكات، مزودة برمز تحقق QR Code ومقر اللجنة.',
                icon: Icons.badge_rounded,
                accentColor: Colors.deepPurple,
                onPrintPreview: () {
                  final html = ReportService.buildDeskSeatingSlipsHtml(
                    students: _filteredStudents,
                    courses: _courses,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildDeskSeatingSlipsHtml(
                    students: _filteredStudents,
                    courses: _courses,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'بطاقات_أرقام_جلوس_${_selectedDepartmentFilter}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              _buildReportActionCard(
                title: '5. بيان درجات الطالب الفردي',
                subtitle:
                    'شهادة تقديرات رسمية مزودة بـ QR Code للطالب المحدد [${_activeStudent.id}] مع معدله الفصلي والتراكمي.',
                icon: Icons.person_pin_rounded,
                accentColor: PremiumColors.successEmerald,
                onPrintPreview: () {
                  final html = ReportService.buildStudentTranscriptHtml(
                    student: _activeStudent,
                    courses: _courses,
                    gradesMap: _gradesMap,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildStudentTranscriptHtml(
                    student: _activeStudent,
                    courses: _courses,
                    gradesMap: _gradesMap,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'بيان_درجات_طالب_${_activeStudent.id}_${_activeStudent.name}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              _buildReportActionCard(
                title: '6. طباعة بيانات كل الطلاب دفعة واحدة',
                subtitle:
                    'توليد وطباعة شهادات درجات جميع طلاب الشعبة (${_filteredStudents.length} طالب) مجمعة وراء بعض مع فواصل صفحات.',
                icon: Icons.print_disabled_rounded,
                accentColor: Colors.indigo,
                onPrintPreview: () {
                  final html = ReportService.buildAllStudentsTranscriptsHtml(
                    students: _filteredStudents,
                    courses: _courses,
                    gradesMap: _gradesMap,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildAllStudentsTranscriptsHtml(
                    students: _filteredStudents,
                    courses: _courses,
                    gradesMap: _gradesMap,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'بيانات_درجات_جميع_الطلاب_${_selectedDepartmentFilter}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              _buildReportActionCard(
                title: '7. كشف أوائل الطلاب ومراتب الشرف',
                subtitle:
                    'توليد كشف العشرة الأوائل لشعبة $_selectedDepartmentFilter مع تمييز الحاصلين على مرتبة الشرف وتوقيعات العميد.',
                icon: Icons.military_tech_rounded,
                accentColor: PremiumColors.academicGold,
                onPrintPreview: _showTopStudentsPreviewDialog,
                onDownloadWord: _exportTopStudentsExcel,
              ),
              _buildReportActionCard(
                title: '8. تقرير جودة المقررات وتحليل الامتحانات',
                subtitle:
                    'مصفوفة معتمدة لوحدة ضمان الجودة: نسب النجاح، الانحراف، ومتوسط درجات التحريري وأعمال السنة لكل مقرر.',
                icon: Icons.rule_folder_rounded,
                accentColor: PremiumColors.isTeal,
                onPrintPreview: _showCourseQualityPreviewDialog,
                onDownloadWord: _exportCourseQualityExcel,
              ),
              _buildReportActionCard(
                title: '9. كشف إعلان النتيجة للطلاب (لوحة الإعلانات)',
                subtitle:
                    'كشف أفقي A4 جاهز للنشر على لوحة إعلانات الكلية أو الموقع الإلكتروني بالتقديرات والمعدلات.',
                icon: Icons.campaign_rounded,
                accentColor: const Color(0xFF7C3AED),
                onPrintPreview: _openPublicAnnouncementOptionsDialog,
                onDownloadWord: () {
                  final html = ReportService.buildPublicAnnouncementHtml(
                    students: _filteredStudents,
                    courses: _courses,
                    gradesMap: _gradesMap,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    departmentFilter: _selectedDepartmentFilter,
                    showStudentNames: true,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'كشف_إعلان_النتيجة_${_selectedDepartmentFilter}.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
              _buildReportActionCard(
                title: '10. كشف الإرشاد الأكاديمي والمتعثرين والإنذارات',
                subtitle:
                    'حصر الطلاب الواقعين تحت الإنذار الأكاديمي ومواد الرسوب والحد الأقصى للساعات لتسليمه للمرشدين.',
                icon: Icons.support_agent_rounded,
                accentColor: PremiumColors.dangerRuby,
                onPrintPreview: () {
                  final html = ReportService.buildProbationFollowUpPrintHtml(
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    department: _selectedDepartmentFilter,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html = ReportService.buildProbationFollowUpExcelHtml(
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                    department: _selectedDepartmentFilter,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName:
                        'كشف_الإرشاد_الأكاديمي_للمتعثرين_${_selectedDepartmentFilter}.xls',
                    mimeType: 'application/vnd.ms-excel',
                  );
                },
              ),
              _buildReportActionCard(
                title: '11. التقرير الختامي لمجلس الكلية والجامعة',
                subtitle:
                    'ملخص تنفيذي معتمد لمجلس الكلية يوضح مقارنة الشعب وتوزيع التقديرات (A+ إلى F) مع ختم QR Code.',
                icon: Icons.account_balance_wallet_rounded,
                accentColor: PremiumColors.royalNavy,
                onPrintPreview: () {
                  final html =
                      ReportService.buildFacultyCouncilExecutiveSummaryHtml(
                    students: _students,
                    courses: _courses,
                    gradesMap: _gradesMap,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                  );
                  ReportService.printDocument(html);
                },
                onDownloadWord: () {
                  final html =
                      ReportService.buildFacultyCouncilExecutiveSummaryHtml(
                    students: _students,
                    courses: _courses,
                    gradesMap: _gradesMap,
                    academicYear: _academicYear,
                    semesterName: _semesterName,
                  );
                  ReportService.downloadDocument(
                    content: html,
                    fileName: 'التقرير_الختامي_لمجلس_الكلية.doc',
                    mimeType: 'application/msword',
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openPublicAnnouncementOptionsDialog() {
    bool showNames = true;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.campaign_rounded, color: Color(0xFF7C3AED), size: 26),
              SizedBox(width: 8),
              Text('إعدادات كشف إعلان النتيجة للطلاب',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  value: showNames,
                  activeColor: const Color(0xFF7C3AED),
                  title: const Text('إظهار أسماء الطلاب بجانب أرقام الجلوس',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text(
                    showNames
                        ? 'سيظهر رقم الجلوس + الاسم الرباعي (مناسب للوحة إعلانات الكلية)'
                        : 'سيظهر رقم الجلوس فقط بدون الاسم (مناسب للنشر الإلكتروني وحماية الخصوصية)',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  onChanged: (v) => setModalState(() => showNames = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED)),
              onPressed: () {
                Navigator.pop(ctx);
                final html = ReportService.buildPublicAnnouncementHtml(
                  students: _filteredStudents,
                  courses: _courses,
                  gradesMap: _gradesMap,
                  academicYear: _academicYear,
                  semesterName: _semesterName,
                  departmentFilter: _selectedDepartmentFilter,
                  showStudentNames: showNames,
                );
                ReportService.printDocument(html);
              },
              icon: const Icon(Icons.print_rounded, size: 17),
              label: const Text('معاينة وطباعة كشف الإعلان'),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== نافذة إضافة وتعديل الطالب مع مراقب العبء الدراسي ====================
  void _openStudentEditDialog({StudentRecord? studentToEdit}) {
    final isNew = studentToEdit == null;
    final idController =
        TextEditingController(text: isNew ? '' : studentToEdit.id.toString());
    final nameController =
        TextEditingController(text: isNew ? '' : studentToEdit.name);
    final prevHoursController = TextEditingController(
        text: isNew ? '0' : studentToEdit.previousEarnedHours.toString());
    final prevCgpaController = TextEditingController(
        text: isNew ? '2.50' : studentToEdit.previousCgpa.toString());

    final activeDepts = _settings.activeDepartments;
    String selectedDept = isNew
        ? (_selectedDepartmentFilter == 'ALL'
            ? activeDepts.first.code
            : _selectedDepartmentFilter)
        : studentToEdit.department;
    if (!activeDepts.any((d) => d.code == selectedDept)) {
      selectedDept = activeDepts.first.code;
    }

    String selectedStatus = isNew ? 'مستجد' : studentToEdit.status;
    List<String> selectedCourses = isNew
        ? _courses
            .where((c) => c.departments.contains(selectedDept))
            .map((c) => c.name)
            .toList()
        : List<String>.from(studentToEdit.enrolledCourses);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final currentRegHours = selectedCourses.fold<int>(0, (sum, cName) {
            if (_courses.isEmpty) return sum;
            final c = _courses.firstWhere((element) => element.name == cName,
                orElse: () => _courses.first);
            return sum + c.creditHours;
          });

          final parsedPrevHours =
              int.tryParse(prevHoursController.text.trim()) ?? 0;
          final parsedCgpa =
              double.tryParse(prevCgpaController.text.trim()) ?? 2.5;
          final tempStudent = StudentRecord(
            id: 0,
            name: '',
            department: selectedDept,
            status: selectedStatus,
            levelLabel: '',
            previousEarnedHours: parsedPrevHours,
            previousCgpa: parsedCgpa,
            registeredHours: currentRegHours,
            enrolledCourses: selectedCourses,
          );
          final maxAllowed = tempStudent.maxAllowedHours;
          final isOverload = currentRegHours > maxAllowed;

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Icon(
                  isNew
                      ? Icons.person_add_alt_1_rounded
                      : Icons.manage_accounts_rounded,
                  color: PremiumColors.goldBright,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Text(
                  isNew
                      ? 'إضافة طالب جديد للكنترول'
                      : 'تعديل بيانات وتسجيل الطالب [${studentToEdit.id}]',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ],
            ),
            content: SizedBox(
              width: 650,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: idController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'رقم الجلوس / الكود'),
                            enabled: isNew,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 4,
                          child: TextFormField(
                            controller: nameController,
                            decoration: const InputDecoration(
                                labelText: 'اسم الطالب رباعي'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: selectedDept,
                            decoration: const InputDecoration(
                                labelText: 'الشعبة / القسم الأكاديمي'),
                            items: activeDepts
                                .map((d) => DropdownMenuItem(
                                      value: d.code,
                                      child: Text('${d.name} (${d.code})'),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() {
                                  selectedDept = val;
                                  if (isNew) {
                                    selectedCourses = _courses
                                        .where(
                                            (c) => c.departments.contains(val))
                                        .map((c) => c.name)
                                        .toList();
                                  }
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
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
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => selectedStatus = val);
                              }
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
                            controller: prevHoursController,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setModalState(() {}),
                            decoration: const InputDecoration(
                                labelText: 'الساعات السابقة المكتسبة'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: prevCgpaController,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            onChanged: (_) => setModalState(() {}),
                            decoration: const InputDecoration(
                                labelText: 'المعدل التراكمي السابق (CGPA)'),
                          ),
                        ),
                      ],
                    ),
                    if (isOverload) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PremiumColors.dangerRuby.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PremiumColors.dangerRuby),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                color: PremiumColors.dangerRuby, size: 22),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'تنبيه لائحة الساعات المعتمدة: الطالب مسجل ($currentRegHours ساعة)، بينما الحد الأقصى المسموح به لمعدله التراكمي (${parsedCgpa.toStringAsFixed(2)}) هو ($maxAllowed ساعة) فقط!',
                                style: const TextStyle(
                                  color: PremiumColors.dangerRuby,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'المقررات الدراسية المسجلة للطالب في الترم الحالي:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (isOverload
                                    ? PremiumColors.dangerRuby
                                    : PremiumColors.csBlue)
                                .withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: isOverload
                                    ? PremiumColors.dangerRuby
                                    : PremiumColors.csBlue),
                          ),
                          child: Text(
                            'المسجل: $currentRegHours / الحد الأقصى: $maxAllowed س',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isOverload
                                    ? PremiumColors.dangerRuby
                                    : PremiumColors.csBlue),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 210,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.withOpacity(0.3)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListView.builder(
                        itemCount: _courses.length,
                        itemBuilder: (context, i) {
                          final c = _courses[i];
                          final isEnrolled = selectedCourses.contains(c.name);
                          final isDeptCourse =
                              c.departments.contains(selectedDept);

                          return CheckboxListTile(
                            dense: true,
                            title: Text(
                              '${c.code} - ${c.name}',
                              style: TextStyle(
                                fontWeight: isEnrolled
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color:
                                    isDeptCourse ? null : Colors.amber.shade800,
                              ),
                            ),
                            subtitle: Text(
                                '${c.creditHours} ساعات | ${c.courseTypeLabel} | شعب المقرر: (${c.departments.join("+")})'),
                            value: isEnrolled,
                            onChanged: (checked) {
                              setModalState(() {
                                if (checked == true) {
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
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              if (!isNew)
                TextButton(
                  style: TextButton.styleFrom(
                      foregroundColor: PremiumColors.dangerRuby),
                  onPressed: () {
                    DatabaseService.deleteStudent(studentToEdit.id);
                    _refreshDataFromDatabase();
                    _triggerAutoSyncIfEnabled();
                    setState(() {});
                    Navigator.pop(ctx);
                  },
                  child: const Text('حذف الطالب'),
                ),
              FilledButton.icon(
                onPressed: () {
                  final sid = int.tryParse(idController.text.trim());
                  final name = nameController.text.trim();
                  final prevHours =
                      int.tryParse(prevHoursController.text.trim()) ?? 0;
                  final prevCgpa =
                      double.tryParse(prevCgpaController.text.trim()) ?? 0.0;

                  if (sid == null || name.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('يرجى إدخال رقم جلوس واسم صحيحين!')),
                    );
                    return;
                  }

                  final newRecord = StudentRecord(
                    id: sid,
                    name: name,
                    department: selectedDept,
                    status: selectedStatus,
                    levelLabel: selectedStatus == 'مستجد'
                        ? '${_settings.levelNameAr} $selectedDept'
                        : '${_settings.levelNameAr} باقي $selectedDept',
                    previousEarnedHours: prevHours,
                    previousCgpa: prevCgpa,
                    registeredHours: currentRegHours,
                    enrolledCourses: selectedCourses,
                    consecutiveProbationCount:
                        isNew ? 0 : studentToEdit.consecutiveProbationCount,
                  );

                  if (isNew) {
                    DatabaseService.addStudent(newRecord);
                  } else {
                    DatabaseService.updateStudent(newRecord);
                  }

                  setState(() => _refreshDataFromDatabase());
                  _triggerAutoSyncIfEnabled();
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text(isNew ? 'إضافة الطالب فوراً' : 'حفظ التعديلات'),
                style: FilledButton.styleFrom(
                    backgroundColor: PremiumColors.successEmerald),
              ),
            ],
          );
        },
      ),
    );
  }

  // ==================== دوال الاستيراد والأرقام السرية والتشميع ====================

  void _downloadCourseTemplateCsv() {
    final content = ReportService.buildCourseGradingTemplateExcelHtml(
      course: _activeCourse,
      students: _activeCourseStudents,
      academicYear: _academicYear,
      semesterName: _semesterName,
    );
    final safeName = _activeCourse.name.replaceAll(' ', '_');
    final filename = 'كشف_رصد_درجات_${safeName}_${_activeCourse.code}.xls';

    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم تنزيل كشف رصد درجات المقرر (Excel) بنجاح: $filename'),
        backgroundColor: PremiumColors.successEmerald,
      ),
    );
  }

  void _openSmartImportDialog() {
    final textController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.auto_awesome_rounded,
                  color: PremiumColors.goldBright, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'الرصد الآلي لدرجات: ${_activeCourse.name}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'يمكنك اختيار ملف الـ Excel (.xls) المعبأ من الدكتور، أو فتح الإكسيل ونسخ الأعمدة ولصقها هنا مباشرة (Ctrl+V):',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        final content = await ReportService.pickFileContent();
                        if (content != null && content.isNotEmpty) {
                          setDialogState(() {
                            textController.text = content;
                          });
                        }
                      },
                      icon: const Icon(Icons.file_open_rounded, size: 18),
                      label: const Text('📁 اختيار ملف Excel (.xls) من جهازك'),
                      style: FilledButton.styleFrom(
                        backgroundColor: PremiumColors.csBlue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text('أو الصق البيانات أدناه:',
                        style: TextStyle(fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: textController,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: 'ألصق بيانات الإكسيل هنا...',
                    hintStyle: TextStyle(fontSize: 11.5),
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
              onPressed: () {
                final raw = textController.text.trim();
                if (raw.isNotEmpty) {
                  final parsedGrades = ReportService.parseGradesFromText(raw);
                  if (parsedGrades.isNotEmpty) {
                    setState(() {
                      DatabaseService.saveBatchGrades(
                        courseName: _activeCourse.name,
                        newGrades: parsedGrades,
                      );
                      _refreshDataFromDatabase();
                      _triggerAutoSyncIfEnabled();
                    });
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'تم رصد وحفظ درجات ${parsedGrades.length} طالب آلياً للمقرر: ${_activeCourse.name}!',
                        ),
                        backgroundColor: PremiumColors.successEmerald,
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'لم يتم العثور على أرقام جلوس مطابقة في الملف أو النص!'),
                        backgroundColor: PremiumColors.dangerRuby,
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('تطبيق وحفظ الرصد فوراً'),
              style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.successEmerald,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSecretNumbersManagerDialog() {
    final startNumCtrl = TextEditingController(text: '1001');
    final secretImportCtrl = TextEditingController();
    bool isRandom = true;
    final hasExistingSecrets =
        DatabaseService.hasSecretNumbers(_activeCourse.name);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.lock_person_rounded,
                  color: Color(0xFFB45309), size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إدارة الأرقام السرية لمقرر: ${_activeCourse.name}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: hasExistingSecrets
                          ? PremiumColors.successEmerald.withOpacity(0.1)
                          : Colors.amber.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: hasExistingSecrets
                            ? PremiumColors.successEmerald
                            : Colors.amber,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          hasExistingSecrets
                              ? Icons.verified_rounded
                              : Icons.info_outline_rounded,
                          color: hasExistingSecrets
                              ? PremiumColors.successEmerald
                              : Colors.amber.shade800,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            hasExistingSecrets
                                ? 'تم توليد وتثبيت الأرقام السرية لطلاب هذا المقرر بنجاح.'
                                : 'لم يتم توليد أرقام سرية لهذا المقرر بعد. يمكنك توليدها الآن لبدء التصحيح الأعمى.',
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('1. توليد شفرة أرقام سرية جديدة:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: TextFormField(
                          controller: startNumCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'بداية الترقيم'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilterChip(
                        label: const Text('توزيع عشوائي (Shuffled)'),
                        selected: isRandom,
                        onSelected: (v) => setModalState(() => isRandom = v),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFB45309)),
                        onPressed: () {
                          final start =
                              int.tryParse(startNumCtrl.text.trim()) ?? 1001;
                          DatabaseService.generateSecretNumbersForCourse(
                            courseName: _activeCourse.name,
                            startingNumber: start,
                            randomize: isRandom,
                          );
                          setState(() => _refreshDataFromDatabase());
                          _triggerAutoSyncIfEnabled();
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('تم توليد وتثبيت الأرقام السرية بنجاح!'),
                              backgroundColor: PremiumColors.successEmerald,
                            ),
                          );
                        },
                        icon: const Icon(Icons.bolt_rounded, size: 18),
                        label: Text(hasExistingSecrets
                            ? 'إعادة التوليد'
                            : 'توليد الشفرة الآن'),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Text('2. كشوف ومخرجات الأرقام السرية:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: hasExistingSecrets
                              ? () {
                                  final html = ReportService
                                      .buildSecretGradingSheetExcelHtml(
                                    course: _activeCourse,
                                    enrolledStudents: _activeCourseStudents,
                                    gradesMap:
                                        _gradesMap[_activeCourse.name] ?? {},
                                    academicYear: _academicYear,
                                    semesterName: _semesterName,
                                  );
                                  ReportService.downloadDocument(
                                    content: html,
                                    fileName:
                                        'كشف_الرصد_السري_${_activeCourse.code}.xls',
                                    mimeType: 'application/vnd.ms-excel',
                                  );
                                }
                              : null,
                          icon: const Icon(Icons.print_rounded, size: 16),
                          label: const Text('شيت الدكتور السري (Excel)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: PremiumColors.dangerRuby),
                          onPressed: hasExistingSecrets
                              ? () {
                                  final html = ReportService
                                      .buildSecretDecryptionKeyExcelHtml(
                                    course: _activeCourse,
                                    enrolledStudents: _activeCourseStudents,
                                    gradesMap:
                                        _gradesMap[_activeCourse.name] ?? {},
                                    academicYear: _academicYear,
                                    semesterName: _semesterName,
                                  );
                                  ReportService.downloadDocument(
                                    content: html,
                                    fileName:
                                        'كشف_فك_الشفرة_سري_كنترول_${_activeCourse.code}.xls',
                                    mimeType: 'application/vnd.ms-excel',
                                  );
                                }
                              : null,
                          icon: const Icon(Icons.key_rounded, size: 16),
                          label: const Text('كشف فك الشفرة (سري)'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Text('3. فك الشفرة ورصد التحريري آلياً:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: secretImportCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText:
                          'ألصق الدرجات بالرقم السري هنا (الرقم السري [tab/comma] الدرجة من 60)...',
                      hintStyle: TextStyle(fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: PremiumColors.successEmerald),
                      onPressed: () {
                        final raw = secretImportCtrl.text.trim();
                        if (raw.isNotEmpty) {
                          final parsed =
                              ReportService.parseSecretGradesText(raw);
                          if (parsed.isNotEmpty) {
                            final matched =
                                DatabaseService.applySecretGradesBatch(
                              courseName: _activeCourse.name,
                              secretToScoreMap: parsed,
                            );
                            setState(() => _refreshDataFromDatabase());
                            _triggerAutoSyncIfEnabled();
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'تم فك شفرة ورصد درجات التحريري لـ $matched طالباً بنجاح!'),
                                backgroundColor: PremiumColors.successEmerald,
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.check_circle_rounded, size: 17),
                      label: const Text('فك الشفرة وتسكين الدرجات فوراً'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق')),
          ],
        ),
      ),
    );
  }

  void _openLockResultDialog() {
    final nameCtrl = TextEditingController(
        text: '${_settings.controlHeadName} - رئيس الكنترول');
    final pinCtrl = TextEditingController();
    final notesCtrl = TextEditingController(
        text: 'تمت مراجعة شيت الرصد ومطابقته بدقة واعتماد النتيجة رسمياً.');
    String? localError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.lock_outline_rounded,
                  color: PremiumColors.dangerRuby, size: 28),
              SizedBox(width: 10),
              Text(
                'تشميع وقفل النتيجة النهائية رسمياً',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ],
          ),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: PremiumColors.dangerRuby.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PremiumColors.dangerRuby),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.security_rounded,
                            color: PremiumColors.dangerRuby, size: 22),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '⚠️ تنبيه أمني وقانوني:\nتشميع النتيجة يعني إغلاق كافة خانات الدرجات والتعديلات للطلاب والمقررات لتصبح للقراءة فقط والطباعة، ولا يمكن إجراء أي تعديل دون إذن فك التشميع وإدخال الرمز السري.',
                            style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (localError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        localError!,
                        style: const TextStyle(
                            color: PremiumColors.dangerRuby,
                            fontWeight: FontWeight.bold,
                            fontSize: 12),
                      ),
                    ),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'المسؤول القائم بالتشميع والاعتماد',
                      prefixIcon: Icon(Icons.person_pin_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: pinCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'الرمز التأميني للكنترول (PIN)',
                      hintText: 'الرمز الافتراضي: 2026',
                      prefixIcon: Icon(Icons.vpn_key_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات الاعتماد ومحضر الجلسة',
                    ),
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
                  backgroundColor: PremiumColors.dangerRuby),
              onPressed: () {
                final ok = DatabaseService.lockResult(
                  actor: nameCtrl.text.trim(),
                  pin: pinCtrl.text.trim(),
                  notes: notesCtrl.text.trim(),
                );
                if (ok) {
                  setState(() {});
                  _triggerAutoSyncIfEnabled();
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          '🔒 تم تشميع واعتماد النتيجة بنجاح وقفل كافة خانات الرصد والتعديل!'),
                      backgroundColor: PremiumColors.dangerRuby,
                    ),
                  );
                } else {
                  setModalState(() {
                    localError =
                        '❌ الرمز التأميني غير صحيح! (أدخل رمز الدخول للكنترول أو 2026)';
                  });
                }
              },
              icon: const Icon(Icons.lock_rounded, size: 18),
              label: const Text('تأكيد التشميع والقفل النهائي'),
            ),
          ],
        ),
      ),
    );
  }

  void _openUnlockResultDialog() {
    final nameCtrl = TextEditingController(
        text: '${_settings.controlHeadName} - رئيس الكنترول');
    final pinCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String? localError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.lock_open_rounded,
                  color: PremiumColors.successEmerald, size: 28),
              SizedBox(width: 10),
              Text(
                'طلب فك تشميع النتيجة (إعادة فتح الرصد)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'سيتم تسجيل طلب فك التشميع والسبب في سجل التدقيق والرقابة الأمني للكنترول بصورة دائمة.',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),
                  if (localError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        localError!,
                        style: const TextStyle(
                            color: PremiumColors.dangerRuby,
                            fontWeight: FontWeight.bold,
                            fontSize: 12),
                      ),
                    ),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'المسؤول الطالب لفك التشميع',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: pinCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'الرمز التأميني للكنترول (PIN)',
                      hintText: 'الرمز: 2026',
                      prefixIcon: Icon(Icons.vpn_key_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'السبب الرسمي لفك التشميع (مثل: قرار لجنة التظلمات)',
                    ),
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
                final ok = DatabaseService.unlockResult(
                  actor: nameCtrl.text.trim(),
                  pin: pinCtrl.text.trim(),
                  reason: reasonCtrl.text.trim(),
                );
                if (ok) {
                  setState(() {});
                  _triggerAutoSyncIfEnabled();
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          '🔓 تم فك تشميع النتيجة وإعادة تفعيل خانات الرصد بنجاح!'),
                      backgroundColor: PremiumColors.successEmerald,
                    ),
                  );
                } else {
                  setModalState(() {
                    localError = '❌ الرمز التأميني غير صحيح!';
                  });
                }
              },
              icon: const Icon(Icons.lock_open_rounded, size: 18),
              label: const Text('تأكيد فك التشميع وفتح الرصد'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAuditTrailDialog() {
    final searchCtrl = TextEditingController();
    List<AuditLogEntry> allLogs = DatabaseService.getAuditLogs();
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
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        'توثيق لحظي زمني لكافة عمليات الرصد، التعديل، الرأفة، التشميع، والاستيراد',
                        style: TextStyle(
                            fontSize: 11, color: Colors.grey.shade600),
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
                          controller: searchCtrl,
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
                            academicYear: _academicYear,
                            semesterName: _semesterName,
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
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'تم تصدير سجل التدقيق الرقابي كاملاً (Excel) بنجاح!'),
                              backgroundColor: PremiumColors.successEmerald,
                            ),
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
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredLogs.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final log = filteredLogs[i];
                              final isLockAction =
                                  log.action.contains('تشميع');
                              final isMercy = log.action.contains('رأفة');
                              final isBatch = log.action.contains('دفعة') ||
                                  log.action.contains('استيراد');

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isLockAction
                                      ? PremiumColors.dangerRuby
                                          .withOpacity(0.08)
                                      : (isMercy
                                          ? const Color(0xFF7C3AED)
                                              .withOpacity(0.08)
                                          : (isBatch
                                              ? const Color(0xFF0F766E)
                                                  .withOpacity(0.08)
                                              : (widget.isDark
                                                  ? const Color(0xFF152238)
                                                  : const Color(0xFFF8FAFC)))),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isLockAction
                                        ? PremiumColors.dangerRuby
                                            .withOpacity(0.5)
                                        : (widget.isDark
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
                                                : (isBatch
                                                    ? const Color(0xFF0F766E)
                                                    : PremiumColors.csBlue)),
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
                                          Row(
                                            children: [
                                              Icon(Icons.access_time_rounded,
                                                  size: 13,
                                                  color: Colors.grey.shade500),
                                              const SizedBox(width: 4),
                                              Text(
                                                log.timestamp,
                                                style: TextStyle(
                                                    fontSize: 10.5,
                                                    color:
                                                        Colors.grey.shade500),
                                              ),
                                              const SizedBox(width: 14),
                                              Icon(Icons.person_rounded,
                                                  size: 13,
                                                  color: Colors.grey.shade500),
                                              const SizedBox(width: 4),
                                              Text(
                                                log.actor,
                                                style: const TextStyle(
                                                    fontSize: 10.5,
                                                    color: Color(0xFF0F766E),
                                                    fontWeight:
                                                        FontWeight.bold),
                                              ),
                                            ],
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

  // ==================== 3. شاشة إدارة الفصول والمقررات ديناميكياً ====================
  Widget _buildCoursesConfigScreen() {
    final totalHours = _courses.fold<int>(0, (sum, c) => sum + c.creditHours);
    final coreCount = _courses.where((c) => c.courseType == 'CORE').length;
    final electiveCount =
        _courses.where((c) => c.courseType == 'ELECTIVE').length;
    final genCount = _courses
        .where((c) => c.courseType == 'GENERAL' || c.isGeneralRequirement)
        .length;
    final isLocked = DatabaseService.isResultLocked ||
        !DatabaseService.activeRole.canEditStructure;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PremiumColors.goldBright.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.date_range_rounded,
                      color: PremiumColors.goldBright, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'الفصل النشط حالياً: $_semesterName',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 14.5),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: PremiumColors.successEmerald
                                  .withOpacity(0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'العام الجامعي: $_academicYear',
                              style: const TextStyle(
                                color: PremiumColors.successEmerald,
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'إجمالي المقررات: ${_courses.length} مقرر ($totalHours ساعة معتمدة) | $coreCount أساسي | $electiveCount اختياري | $genCount متطلب عام',
                        style:
                            const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: isLocked ? null : _openNewSemesterDialog,
                  icon: const Icon(Icons.auto_mode_rounded, size: 17),
                  label: const Text('فتح فصل دراسي جديد / ترحيل النتيجة',
                      style: TextStyle(fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PremiumColors.goldBright,
                    side: const BorderSide(color: PremiumColors.goldBright),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: isLocked ? null : () => _openCourseEditDialog(),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                  label: const Text('إضافة مقرر جديد',
                      style: TextStyle(fontSize: 12)),
                  style: FilledButton.styleFrom(
                    backgroundColor: PremiumColors.successEmerald,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'دليل مقررات الكنترول (مع إمكانية التعديل، الحذف، وتصنيف المقررات):',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          minimumSize: Size.zero,
                        ),
                        onPressed: _exportCoursesCatalogKpiReport,
                        icon: const Icon(Icons.file_download_outlined, size: 15),
                        label: const Text('تصدير دليل المقررات (Excel)',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  Expanded(
                    child: ListView.separated(
                      itemCount: _courses.length,
                      separatorBuilder: (_, __) => const Divider(height: 8),
                      itemBuilder: (context, idx) {
                        final course = _courses[idx];
                        final enrolledCount = _students
                            .where(
                                (s) => s.enrolledCourses.contains(course.name))
                            .length;

                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: widget.isDark
                                ? PremiumColors.darkBg.withOpacity(0.4)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: widget.isDark
                                  ? PremiumColors.darkBorder
                                  : PremiumColors.lightBorder,
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: course.courseType ==
                                            'GENERAL' ||
                                        course.isGeneralRequirement
                                    ? Colors.blueGrey.withOpacity(0.2)
                                    : (course.courseType == 'ELECTIVE'
                                        ? PremiumColors.goldBright
                                            .withOpacity(0.2)
                                        : PremiumColors.royalNavy
                                            .withOpacity(0.15)),
                                child: Text(
                                  '${course.creditHours}س',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                    color: course.courseType == 'GENERAL' ||
                                            course.isGeneralRequirement
                                        ? Colors.blueGrey
                                        : (course.courseType == 'ELECTIVE'
                                            ? PremiumColors.academicGold
                                            : PremiumColors.royalNavy),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          course.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: course.courseType ==
                                                    'ELECTIVE'
                                                ? PremiumColors.goldBright
                                                    .withOpacity(0.15)
                                                : (course.courseType ==
                                                            'GENERAL' ||
                                                        course
                                                            .isGeneralRequirement
                                                    ? Colors.blueGrey
                                                        .withOpacity(0.15)
                                                    : PremiumColors.csBlue
                                                        .withOpacity(0.12)),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            course.courseTypeLabel,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: course.courseType ==
                                                      'ELECTIVE'
                                                  ? PremiumColors.academicGold
                                                  : (course.courseType ==
                                                              'GENERAL' ||
                                                          course
                                                              .isGeneralRequirement
                                                      ? Colors.blueGrey
                                                      : PremiumColors.csBlue),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${course.code} | أستاذ المقرر: ${course.instructor} | الامتحان: ${course.examDate}',
                                      style: const TextStyle(
                                          color: Colors.grey, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              Wrap(
                                spacing: 4,
                                children: [
                                  for (final d in course.departments)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _getDeptColor(d)
                                            .withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        d,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: _getDeptColor(d),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 16),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: enrolledCount > 0
                                      ? PremiumColors.goldBright
                                          .withOpacity(0.12)
                                      : Colors.grey.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'المسجلون: $enrolledCount طالب',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: enrolledCount > 0
                                        ? PremiumColors.goldBright
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                icon: const Icon(Icons.file_download_outlined,
                                    size: 20, color: Color(0xFF0F766E)),
                                tooltip:
                                    'تنزيل شيت إكسيل مخصص لطلاب هذا المقرر فقط',
                                onPressed: () =>
                                    _downloadSingleCourseStudentsExcel(course),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_note_rounded,
                                    size: 20, color: Colors.grey),
                                tooltip: 'تعديل بيانات المقرر وتصنيفه',
                                onPressed: isLocked
                                    ? null
                                    : () => _openCourseEditDialog(
                                        courseToEdit: course),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 19, color: PremiumColors.dangerRuby),
                                tooltip: 'حذف المقرر من الكنترول',
                                onPressed: isLocked
                                    ? null
                                    : () {
                                        _confirmDeleteCourse(course);
                                      },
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
          ),
        ),
      ],
    );
  }

  void _openCourseEditDialog({CourseMetadata? courseToEdit}) {
    final isNew = courseToEdit == null;
    final nameCtrl = TextEditingController(text: isNew ? '' : courseToEdit.name);
    final codeCtrl = TextEditingController(text: isNew ? '' : courseToEdit.code);
    final instCtrl =
        TextEditingController(text: isNew ? '' : courseToEdit.instructor);
    final dateCtrl = TextEditingController(
        text: isNew ? '2026 / 01 / 15' : courseToEdit.examDate);

    final availableDeptCodes =
        _settings.activeDepartments.map((d) => d.code).toList();
    int creditHours = isNew ? 3 : courseToEdit.creditHours;
    String courseType = isNew ? 'CORE' : courseToEdit.courseType;
    List<String> targetDepts = isNew
        ? List<String>.from(availableDeptCodes)
        : List<String>.from(courseToEdit.departments);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(isNew ? Icons.add_box_rounded : Icons.edit_note_rounded,
                  color: PremiumColors.goldBright, size: 24),
              const SizedBox(width: 8),
              Text(
                isNew
                    ? 'إضافة مقرر دراسي جديد للكنترول'
                    : 'تعديل بيانات مقرر: ${courseToEdit.name}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ],
          ),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: TextFormField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                              labelText: 'اسم المقرر الدراسي'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                              labelText: 'كود المقرر (مثل CS 315)'),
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
                          controller: instCtrl,
                          decoration: const InputDecoration(
                              labelText: 'أستاذ المقرر / القائم بالتدريس'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: dateCtrl,
                          decoration: const InputDecoration(
                              labelText: 'تاريخ الامتحان'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('نوع المقرر ولائحته الدراسية:',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('مقرر أساسي (إجباري)'),
                        selected: courseType == 'CORE',
                        onSelected: (val) {
                          if (val) {
                            setModalState(() {
                              courseType = 'CORE';
                              creditHours = 3;
                            });
                          }
                        },
                      ),
                      ChoiceChip(
                        label: const Text('مقرر اختياري'),
                        selected: courseType == 'ELECTIVE',
                        selectedColor:
                            PremiumColors.goldBright.withOpacity(0.2),
                        onSelected: (val) {
                          if (val) {
                            setModalState(() {
                              courseType = 'ELECTIVE';
                              creditHours = 3;
                            });
                          }
                        },
                      ),
                      ChoiceChip(
                        label: const Text('متطلب عام (جامعة - P/F)'),
                        selected: courseType == 'GENERAL',
                        selectedColor: Colors.blueGrey.withOpacity(0.2),
                        onSelected: (val) {
                          if (val) {
                            setModalState(() {
                              courseType = 'GENERAL';
                              creditHours = 2;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text('الساعات المعتمدة:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(width: 12),
                      ChoiceChip(
                        label: const Text('3 ساعات'),
                        selected: creditHours == 3,
                        onSelected: (_) =>
                            setModalState(() => creditHours = 3),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('2 ساعة'),
                        selected: creditHours == 2,
                        onSelected: (_) =>
                            setModalState(() => creditHours = 2),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Text('الشعب المتاح لها تسجيل المقرر:',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final dept in _settings.activeDepartments)
                        FilterChip(
                          label: Text('${dept.name} (${dept.code})'),
                          selected: targetDepts.contains(dept.code),
                          onSelected: (selected) {
                            setModalState(() {
                              if (selected) {
                                targetDepts.add(dept.code);
                              } else if (targetDepts.length > 1) {
                                targetDepts.remove(dept.code);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            FilledButton.icon(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final code = codeCtrl.text.trim();
                final inst = instCtrl.text.trim();
                final exam = dateCtrl.text.trim();

                if (name.isEmpty || code.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content:
                            Text('يرجى إدخال اسم وكود المقرر بشكل صحيح!')),
                  );
                  return;
                }

                final newCourse = CourseMetadata(
                  id: isNew
                      ? name.toLowerCase().replaceAll(' ', '_')
                      : courseToEdit.id,
                  name: name,
                  code: code,
                  creditHours: creditHours,
                  instructor: inst.isNotEmpty ? inst : 'هيئة التدريس',
                  examDate: exam.isNotEmpty ? exam : '2026 / 01 / 15',
                  courseType: courseType,
                  isGeneralRequirement: courseType == 'GENERAL',
                  departments: targetDepts,
                );

                if (isNew) {
                  DatabaseService.addCourse(newCourse);
                } else {
                  DatabaseService.updateCourse(newCourse);
                }

                setState(() => _refreshDataFromDatabase());
                _triggerAutoSyncIfEnabled();
                Navigator.pop(ctx);

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(isNew
                        ? 'تم إضافة مقرر $name بنجاح!'
                        : 'تم تحديث بيانات مقرر $name بنجاح!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: Text(isNew ? 'إضافة المقرر فوراً' : 'حفظ التعديلات'),
              style: FilledButton.styleFrom(
                  backgroundColor: PremiumColors.successEmerald),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteCourse(CourseMetadata course) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: PremiumColors.dangerRuby, size: 24),
            SizedBox(width: 8),
            Text('تأكيد حذف المقرر',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف مقرر "${course.name} (${course.code})"؟\nسيتم حذف درجاته وإلغاء تسجيل الطلاب فيه نهائياً.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.dangerRuby),
            onPressed: () {
              DatabaseService.deleteCourse(course.name);
              if (_selectedCourseName == course.name && _courses.isNotEmpty) {
                _selectedCourseName = _courses.first.name;
              }
              setState(() => _refreshDataFromDatabase());
              _triggerAutoSyncIfEnabled();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('تم حذف مقرر ${course.name} بنجاح!'),
                  backgroundColor: PremiumColors.dangerRuby,
                ),
              );
            },
            child: const Text('تأكيد الحذف'),
          ),
        ],
      ),
    );
  }

  void _openNewSemesterDialog() {
    final yearCtrl = TextEditingController(text: _academicYear);
    String targetSemester = 'الفصل الدراسي الثاني (الربيع)';
    bool carryForward = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.auto_mode_rounded,
                  color: PremiumColors.goldBright, size: 24),
              SizedBox(width: 8),
              Text('بدء فصل دراسي جديد وترحيل النتائج',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'عند فتح فصل دراسي جديد، يتم أرشفة نتيجة الفصل الحالي، وتصفير شيتات الرصد لبدء رصد الفصل الجديد:',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: yearCtrl,
                        decoration: const InputDecoration(
                            labelText: 'العام الجامعي الجديد'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: targetSemester,
                        decoration:
                            const InputDecoration(labelText: 'الفصل الدراسي'),
                        items: const [
                          DropdownMenuItem(
                            value: 'الفصل الدراسي الأول (الخريف)',
                            child: Text('الفصل الأول (الخريف)',
                                style: TextStyle(fontSize: 12)),
                          ),
                          DropdownMenuItem(
                            value: 'الفصل الدراسي الثاني (الربيع)',
                            child: Text('الفصل الثاني (الربيع)',
                                style: TextStyle(fontSize: 12)),
                          ),
                          DropdownMenuItem(
                            value: 'الفصل الصيفي (Summer)',
                            child: Text('الفصل الصيفي (Summer)',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setModalState(() => targetSemester = v);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PremiumColors.royalNavy.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: PremiumColors.royalNavy.withOpacity(0.2)),
                  ),
                  child: CheckboxListTile(
                    value: carryForward,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'ترحيل المعدلات والساعات المكتسبة آلياً (CGPA Carry-Forward)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                    subtitle: const Text(
                      'سيتم احتساب ساعات ودرجات الترم الحالي وإضافتها للساعات المكتسبة وتحديث الـ CGPA السابق والإنذارات لكل طالب.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    onChanged: (v) =>
                        setModalState(() => carryForward = v ?? true),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            FilledButton.icon(
              onPressed: () {
                final year = yearCtrl.text.trim();
                if (year.isEmpty) return;

                DatabaseService.rolloverToNewSemester(
                  newAcademicYear: year,
                  newSemesterName: targetSemester,
                  carryForwardGpa: carryForward,
                );

                setState(() => _refreshDataFromDatabase());
                _triggerAutoSyncIfEnabled();
                Navigator.pop(ctx);

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        'تم فتح $targetSemester للعام $year بنجاح وترحيل الساعات التراكمية!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('تأكيد فتح الفصل الجديد'),
              style: FilledButton.styleFrom(
                  backgroundColor: PremiumColors.successEmerald),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 5. شاشة إعدادات المؤسسة والهيكل الأكاديمي والتشعيب والقاعات ====================
  Widget _buildInstitutionSettingsScreen() {
    final current = _settings;
    final canEdit = DatabaseService.activeRole.canEditStructure;
    final univArCtrl = TextEditingController(text: current.universityNameAr);
    final univEnCtrl = TextEditingController(text: current.universityNameEn);
    final facArCtrl = TextEditingController(text: current.facultyNameAr);
    final facEnCtrl = TextEditingController(text: current.facultyNameEn);
    final levelArCtrl = TextEditingController(text: current.levelNameAr);

    final presCtrl = TextEditingController(text: current.presidentName);
    final deanCtrl = TextEditingController(text: current.deanName);
    final viceDeanCtrl = TextEditingController(text: current.viceDeanName);
    final headCtrl = TextEditingController(text: current.controlHeadName);
    final mem1Ctrl = TextEditingController(text: current.controlMember1Name);
    final mem2Ctrl = TextEditingController(text: current.controlMember2Name);

    final profTitleCtrl = TextEditingController(
        text: DatabaseService.activeProfile?.title ??
            'كنترول ${current.levelNameAr}');
    final profUserCtrl = TextEditingController(
        text: DatabaseService.activeProfile?.username ?? 'admin');
    final profPinCtrl = TextEditingController(
        text: DatabaseService.activeProfile?.pin ?? '2026');
    final opUserCtrl = TextEditingController(
        text: DatabaseService.activeProfile?.operatorUsername ?? 'entry');
    final opPinCtrl = TextEditingController(
        text: DatabaseService.activeProfile?.operatorPin ?? '1111');
    final audUserCtrl = TextEditingController(
        text: DatabaseService.activeProfile?.auditorUsername ?? 'dean');
    final audPinCtrl = TextEditingController(
        text: DatabaseService.activeProfile?.auditorPin ?? '0000');

    int levelNum = current.levelNumber;
    bool hasSpec = current.hasSpecialization;
    int specStartLevel = current.specializationStartLevel;
    String? univLogo = current.universityLogoBase64;
    String? facLogo = current.facultyLogoBase64;
    List<DepartmentConfig> editableDepts = current.departments
        .map((d) => DepartmentConfig(
            code: d.code, name: d.name, colorValue: d.colorValue))
        .toList();
    List<ExamHallConfig> editableHalls = current.examHalls
        .map((h) => ExamHallConfig(
            id: h.id,
            name: h.name,
            capacity: h.capacity,
            building: h.building,
            supervisorName: h.supervisorName))
        .toList();

    return StatefulBuilder(
      builder: (context, setPanelState) {
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!canEdit)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PremiumColors.dangerRuby.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PremiumColors.dangerRuby),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lock_person_rounded,
                          color: PremiumColors.dangerRuby),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '🔒 وضع العرض فقط: تعديل هوية المؤسسة، الأقسام، القاعات، وكلمات المرور مقتصر على (رئيس لجنة الكنترول) فقط.',
                          style: TextStyle(
                              color: PremiumColors.dangerRuby,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PremiumColors.goldBright.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.account_balance_rounded,
                            color: PremiumColors.goldBright, size: 28),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'لوحة التحكم الشاملة في هوية الجامعة والكلية والهيكل الأكاديمي',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15.5),
                            ),
                            Text(
                              'خصّص الشعارات، اسم الجامعة والكلية، الفرقة الدراسية، نظام التشعيب والأقسام، القاعات والمدرجات، وصلاحيات الأعضاء.',
                              style:
                                  TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: PremiumColors.successEmerald,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 14),
                        ),
                        onPressed: canEdit
                            ? () async {
                                final updated = InstitutionSettings(
                                  universityNameAr:
                                      univArCtrl.text.trim().isEmpty
                                          ? 'جامعة العريش'
                                          : univArCtrl.text.trim(),
                                  universityNameEn:
                                      univEnCtrl.text.trim().isEmpty
                                          ? 'Arish University'
                                          : univEnCtrl.text.trim(),
                                  facultyNameAr: facArCtrl.text.trim().isEmpty
                                      ? 'كلية الحاسبات والمعلومات'
                                      : facArCtrl.text.trim(),
                                  facultyNameEn: facEnCtrl.text.trim().isEmpty
                                      ? 'Faculty of Computers & Information'
                                      : facEnCtrl.text.trim(),
                                  universityLogoBase64: univLogo,
                                  facultyLogoBase64: facLogo,
                                  levelNameAr: levelArCtrl.text.trim().isEmpty
                                      ? 'الفرقة الثالثة'
                                      : levelArCtrl.text.trim(),
                                  levelNumber: levelNum,
                                  hasSpecialization: hasSpec,
                                  specializationStartLevel: specStartLevel,
                                  departments: editableDepts.isEmpty
                                      ? [
                                          DepartmentConfig(
                                            code: 'GENERAL',
                                            name: 'عام',
                                            colorValue: 0xFF2563EB,
                                          )
                                        ]
                                      : editableDepts,
                                  examHalls: editableHalls,
                                  presidentName: presCtrl.text.trim(),
                                  deanName: deanCtrl.text.trim(),
                                  viceDeanName: viceDeanCtrl.text.trim(),
                                  controlHeadName: headCtrl.text.trim(),
                                  controlMember1Name: mem1Ctrl.text.trim(),
                                  controlMember2Name: mem2Ctrl.text.trim(),
                                );

                                await DatabaseService.updateInstitutionSettings(
                                    updated);
                                await DatabaseService
                                    .updateActiveProfileCredentials(
                                  newTitle: profTitleCtrl.text.trim(),
                                  newUsername: profUserCtrl.text.trim(),
                                  newPin: profPinCtrl.text.trim(),
                                  newOperatorUser: opUserCtrl.text.trim(),
                                  newOperatorPin: opPinCtrl.text.trim(),
                                  newAuditorUser: audUserCtrl.text.trim(),
                                  newAuditorPin: audPinCtrl.text.trim(),
                                );

                                setState(() => _refreshDataFromDatabase());
                                _triggerAutoSyncIfEnabled();

                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          '✅ تم حفظ وتطبيق كافة إعدادات المؤسسة والشعارات والأقسام والقاعات بنجاح!'),
                                      backgroundColor:
                                          PremiumColors.successEmerald,
                                    ),
                                  );
                                }
                              }
                            : null,
                        icon: const Icon(Icons.save_rounded, size: 20),
                        label: const Text('حفظ وتطبيق كافة الإعدادات',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.verified_rounded,
                                    color: PremiumColors.csBlue),
                                SizedBox(width: 8),
                                Text('1. هوية الجامعة والكلية والشعارات الرسمية',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14)),
                              ],
                            ),
                            const Divider(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: univArCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'اسم الجامعة (بالعربية)'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextFormField(
                                    controller: univEnCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'University Name (EN)'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: facArCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'اسم الكلية (بالعربية)'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextFormField(
                                    controller: facEnCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'Faculty Name (EN)'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildLogoUploaderBox(
                                    title: 'شعار الجامعة الرسمي',
                                    base64Data: univLogo,
                                    onUpload: () async {
                                      final picked = await pickImageBase64();
                                      if (picked != null) {
                                        setPanelState(() => univLogo = picked);
                                      }
                                    },
                                    onReset: () =>
                                        setPanelState(() => univLogo = null),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildLogoUploaderBox(
                                    title: 'شعار الكلية الرسمي',
                                    base64Data: facLogo,
                                    onUpload: () async {
                                      final picked = await pickImageBase64();
                                      if (picked != null) {
                                        setPanelState(() => facLogo = picked);
                                      }
                                    },
                                    onReset: () =>
                                        setPanelState(() => facLogo = null),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.account_tree_rounded,
                                    color: PremiumColors.goldBright),
                                SizedBox(width: 8),
                                Text('2. الفرقة الدراسية ونظام التشعيب والأقسام',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14)),
                              ],
                            ),
                            const Divider(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: DropdownButtonFormField<int>(
                                    value: levelNum,
                                    decoration: const InputDecoration(
                                        labelText: 'رقم الفرقة'),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 1,
                                          child: Text('الفرقة الأولى')),
                                      DropdownMenuItem(
                                          value: 2,
                                          child: Text('الفرقة الثانية')),
                                      DropdownMenuItem(
                                          value: 3,
                                          child: Text('الفرقة الثالثة')),
                                      DropdownMenuItem(
                                          value: 4,
                                          child: Text('الفرقة الرابعة')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        const names = {
                                          1: 'الفرقة الأولى',
                                          2: 'الفرقة الثانية',
                                          3: 'الفرقة الثالثة',
                                          4: 'الفرقة الرابعة',
                                        };
                                        setPanelState(() {
                                          levelNum = v;
                                          levelArCtrl.text = names[v]!;
                                          hasSpec = v >= specStartLevel;
                                        });
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 3,
                                  child: TextFormField(
                                    controller: levelArCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'مسمى الفرقة في الشهادات'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<int>(
                                    value: specStartLevel,
                                    decoration: const InputDecoration(
                                        labelText: 'يبدأ التشعيب في الكلية من:'),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 1,
                                          child: Text(
                                              'الفرقة الأولى (من البداية)')),
                                      DropdownMenuItem(
                                          value: 2,
                                          child: Text('الفرقة الثانية')),
                                      DropdownMenuItem(
                                          value: 3,
                                          child: Text('الفرقة الثالثة')),
                                      DropdownMenuItem(
                                          value: 4,
                                          child: Text('الفرقة الرابعة')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setPanelState(() {
                                          specStartLevel = v;
                                          hasSpec = levelNum >= v;
                                        });
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    value: hasSpec,
                                    activeColor: PremiumColors.goldBright,
                                    title: const Text('تفعيل التشعيب الآن',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.bold)),
                                    onChanged: (v) =>
                                        setPanelState(() => hasSpec = v),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  hasSpec
                                      ? 'الأقسام / الشعب الأكاديمية (${editableDepts.length} أقسام):'
                                      : 'الوضع الحالي: بدون تشعيب (دفعة عامة موحدة)',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5),
                                ),
                                if (hasSpec)
                                  FilledButton.tonalIcon(
                                    onPressed: () {
                                      _openAddDepartmentDialog(
                                          (newDept) => setPanelState(() {
                                                editableDepts.add(newDept);
                                              }));
                                    },
                                    icon: const Icon(Icons.add_rounded, size: 16),
                                    label: const Text('إضافة قسم / شعبة',
                                        style: TextStyle(fontSize: 11.5)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (hasSpec)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (int i = 0; i < editableDepts.length; i++)
                                    Chip(
                                      avatar: CircleAvatar(
                                        backgroundColor: Color(
                                            editableDepts[i].colorValue),
                                        radius: 8,
                                      ),
                                      label: Text(
                                        '${editableDepts[i].name} (${editableDepts[i].code})',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12),
                                      ),
                                      deleteIcon: const Icon(
                                          Icons.close_rounded,
                                          size: 16),
                                      onDeleted: editableDepts.length > 1
                                          ? () => setPanelState(
                                              () => editableDepts.removeAt(i))
                                          : null,
                                    ),
                                ],
                              ),
                            const Divider(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'القاعات والمدرجات الامتحانية (${editableHalls.length}):',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: () {
                                    _openAddExamHallDialog((hall) =>
                                        setPanelState(
                                            () => editableHalls.add(hall)));
                                  },
                                  icon: const Icon(Icons.meeting_room_rounded,
                                      size: 16),
                                  label: const Text('إضافة مدرج / قاعة',
                                      style: TextStyle(fontSize: 11.5)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (int i = 0; i < editableHalls.length; i++)
                                  Chip(
                                    avatar: const Icon(
                                        Icons.meeting_room_outlined,
                                        size: 15),
                                    label: Text(
                                      '${editableHalls[i].name} (${editableHalls[i].building})',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    deleteIcon: const Icon(Icons.close_rounded,
                                        size: 15),
                                    onDeleted: editableHalls.length > 1
                                        ? () => setPanelState(
                                            () => editableHalls.removeAt(i))
                                        : null,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.draw_rounded,
                                    color: PremiumColors.isTeal),
                                SizedBox(width: 8),
                                Text(
                                    '3. أسماء القيادات والتوقيعات المعتمدة في التقارير والشهادات',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14)),
                              ],
                            ),
                            const Divider(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: presCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'رئيس الجامعة'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextFormField(
                                    controller: deanCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'عميد الكلية'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: viceDeanCtrl,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'وكيل الكلية لشئون التعليم والطلاب'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextFormField(
                                    controller: headCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'رئيس لجنة الكنترول'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: mem1Ctrl,
                                    decoration: const InputDecoration(
                                        labelText: 'عضو الكنترول (1)'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextFormField(
                                    controller: mem2Ctrl,
                                    decoration: const InputDecoration(
                                        labelText: 'عضو الكنترول (2)'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 2,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.admin_panel_settings_rounded,
                                    color: PremiumColors.dangerRuby),
                                SizedBox(width: 8),
                                Text(
                                    '4. بيانات الدخول وصلاحيات الأدوار (RBAC)',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14)),
                              ],
                            ),
                            const Divider(height: 20),
                            TextFormField(
                              controller: profTitleCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'اسم حساب الكنترول في شاشة الدخول'),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: profUserCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'مستخدم رئيس الكنترول'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    controller: profPinCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'PIN رئيس الكنترول'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: opUserCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'مستخدم عضو الرصد'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    controller: opPinCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'PIN عضو الرصد'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: audUserCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'مستخدم المراجع / العميد'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    controller: audPinCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'PIN المراجع'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _openAddExamHallDialog(ValueChanged<ExamHallConfig> onAdd) {
    final nameCtrl = TextEditingController();
    final buildCtrl = TextEditingController(text: 'مبنى الكلية الرئيسي');
    final capCtrl = TextEditingController(text: '35');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة مدرج أو قاعة امتحانية',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'اسم المدرج / القاعة (مثال: مدرج 3)'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: buildCtrl,
                decoration: const InputDecoration(labelText: 'المبنى / الدور'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: capCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'سعة القاعة'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final n = nameCtrl.text.trim();
              if (n.isEmpty) return;
              onAdd(ExamHallConfig(
                id: 'hall_${DateTime.now().millisecondsSinceEpoch}',
                name: n,
                building: buildCtrl.text.trim(),
                capacity: int.tryParse(capCtrl.text.trim()) ?? 35,
              ));
              Navigator.pop(ctx);
            },
            child: const Text('إضافة القاعة'),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoUploaderBox({
    required String title,
    required String? base64Data,
    required VoidCallback onUpload,
    required VoidCallback onReset,
  }) {
    Uint8List? imageBytes;
    if (base64Data != null && base64Data.contains(',')) {
      try {
        imageBytes = base64Decode(base64Data.split(',').last);
      } catch (_) {}
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.isDark
            ? const Color(0xFF0B1324).withOpacity(0.6)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.isDark
              ? PremiumColors.darkBorder
              : const Color(0xFFCBD5E1),
        ),
      ),
      child: Column(
        children: [
          Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 8),
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: PremiumColors.csBlue, width: 1.5),
            ),
            child: ClipOval(
              child: imageBytes != null
                  ? Image.memory(imageBytes, fit: BoxFit.contain)
                  : const Icon(Icons.school_rounded,
                      color: PremiumColors.royalNavy, size: 34),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                ),
                onPressed: onUpload,
                icon: const Icon(Icons.upload_rounded, size: 15),
                label: const Text('رفع شعار', style: TextStyle(fontSize: 11)),
              ),
              if (base64Data != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  icon: const Icon(Icons.restart_alt_rounded,
                      size: 18, color: PremiumColors.dangerRuby),
                  tooltip: 'استعادة الشعار الافتراضي',
                  onPressed: onReset,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _openAddDepartmentDialog(ValueChanged<DepartmentConfig> onAdd) {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    int selectedColor = 0xFF2563EB;

    final colors = [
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
          title: const Text('إضافة قسم / شعبة أكاديمية جديدة',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                      labelText: 'اسم القسم (مثال: الذكاء الاصطناعي)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                      labelText: 'رمز القسم المختصر (مثال: AI)'),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text('لون الشعبة:',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 10),
                    for (final c in colors)
                      GestureDetector(
                        onTap: () => setModalState(() => selectedColor = c),
                        child: Container(
                          margin: const EdgeInsets.only(left: 8),
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: selectedColor == c
                                ? Border.all(color: Colors.white, width: 2.5)
                                : null,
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
                child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final code = codeCtrl.text.trim().toUpperCase();
                final name = nameCtrl.text.trim();
                if (code.isEmpty || name.isEmpty) return;
                onAdd(DepartmentConfig(
                    code: code, name: name, colorValue: selectedColor));
                Navigator.pop(ctx);
              },
              child: const Text('إضافة القسم'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCgpaAnalyticsDialog() {
    final filtered = List<StudentRecord>.from(_filteredStudents);
    filtered.sort((a, b) => DatabaseService.calculateStudentAcademicSummary(b)
        .liveCgpa
        .compareTo(DatabaseService.calculateStudentAcademicSummary(a).liveCgpa));

    final total = filtered.length;
    final liveGpas = filtered
        .map((s) => DatabaseService.calculateStudentAcademicSummary(s).liveCgpa)
        .toList();
    final avgCgpa = total > 0 ? liveGpas.reduce((a, b) => a + b) / total : 0.0;
    final maxCgpa = total > 0 ? liveGpas.first : 0.0;
    final minCgpa = total > 0 ? liveGpas.last : 0.0;

    final t1 = liveGpas.where((g) => g >= 3.4).length;
    final t2 = liveGpas.where((g) => g >= 3.0 && g < 3.4).length;
    final t3 = liveGpas.where((g) => g >= 2.4 && g < 3.0).length;
    final t4 = liveGpas.where((g) => g >= 2.0 && g < 2.4).length;
    final t5 = liveGpas.where((g) => g < 2.0).length;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: PremiumColors.goldBright.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.analytics_rounded,
                  color: PremiumColors.goldBright, size: 26),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'التحليل البياني للمعدلات الحية (CGPA) - شعبة $_selectedDepartmentFilter',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 680,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _buildDialogKpiChip('متوسط المعدل',
                        avgCgpa.toStringAsFixed(3), PremiumColors.goldBright),
                    const SizedBox(width: 8),
                    _buildDialogKpiChip(
                        'أعلى معدل',
                        maxCgpa.toStringAsFixed(3),
                        PremiumColors.successEmerald),
                    const SizedBox(width: 8),
                    _buildDialogKpiChip('أدنى معدل',
                        minCgpa.toStringAsFixed(3), PremiumColors.dangerRuby),
                    const SizedBox(width: 8),
                    _buildDialogKpiChip('إنذار أكاديمي', '$t5 طالب',
                        PremiumColors.dangerRuby),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  'التوزيع التكراري لشرائح التقديرات (Distribution Chart)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                const SizedBox(height: 12),
                _buildChartBarRow(
                    'ممتاز (≥ 3.4)', t1, total, const Color(0xFF10B981)),
                _buildChartBarRow('جيد جداً (3.0 - 3.39)', t2, total,
                    const Color(0xFF2563EB)),
                _buildChartBarRow('جيد (2.4 - 2.99)', t3, total,
                    const Color(0xFF0D9488)),
                _buildChartBarRow('مقبول (2.0 - 2.39)', t4, total,
                    const Color(0xFFF59E0B)),
                _buildChartBarRow('إنذار أكاديمي (< 2.0)', t5, total,
                    const Color(0xFFEF4444)),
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
            onPressed: () {
              Navigator.pop(ctx);
              _exportCgpaAnalyticsKpiReport();
            },
            icon: const Icon(Icons.file_download_rounded, size: 18),
            label: const Text('تنزيل تقرير الإكسيل مع الشارت الكامل'),
            style: FilledButton.styleFrom(
              backgroundColor: PremiumColors.goldBright,
              foregroundColor: Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  void _showStudentsCensusDialog() {
    final filtered = _filteredStudents;
    final activeDepts = _settings.activeDepartments;
    final total = filtered.length;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('إحصائية حصر وتوزيع طلاب الفرقة',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: SizedBox(
          width: 500,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final d in activeDepts)
                _buildChartBarRow(
                  '${d.name} (${d.code})',
                  filtered.where((s) => s.department == d.code).length,
                  total,
                  Color(d.colorValue),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _exportStudentsCensusKpiReport();
            },
            icon: const Icon(Icons.file_download_rounded),
            label: const Text('تنزيل شيت الحصر (Excel)'),
          ),
        ],
      ),
    );
  }

  void _showCoursesCatalogDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('دليل مقررات الكنترول (${_courses.length} مقرر)',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: SizedBox(
          width: 600,
          height: 350,
          child: ListView.separated(
            itemCount: _courses.length,
            separatorBuilder: (_, __) => const Divider(height: 8),
            itemBuilder: (context, i) {
              final c = _courses[i];
              return ListTile(
                dense: true,
                title: Text('${c.code} - ${c.name}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12.5)),
                subtitle: Text(
                    '${c.instructor} | ${c.creditHours} ساعات | ${c.courseTypeLabel}'),
                trailing: Chip(
                  label: Text(c.departments.join('+'),
                      style: const TextStyle(fontSize: 10)),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _exportCoursesCatalogKpiReport();
            },
            icon: const Icon(Icons.file_download_rounded),
            label: const Text('تنزيل دليل المقررات (Excel)'),
          ),
        ],
      ),
    );
  }

  void _showAcademicStatusDialog() {
    final filtered = _filteredStudents;
    final fresh = filtered.where((s) => s.status == 'مستجد').length;
    final retained = filtered.where((s) => s.status != 'مستجد').length;
    final total = filtered.length;
    final atRisk = DatabaseService.getProbationAndAtRiskStudents(
        department: _selectedDepartmentFilter);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('تقرير حالة القيد والإنذارات الأكاديمية والمتعثرين',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildChartBarRow('مستجد (Regular)', fresh, total,
                    PremiumColors.successEmerald),
                _buildChartBarRow('باقي للإعادة (Retained)', retained, total,
                    PremiumColors.dangerRuby),
                const Divider(height: 20),
                Text(
                  'حالات الإنذار الأكاديمي والرسوب (${atRisk.length} طالب):',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                if (atRisk.isEmpty)
                  const Text('لا توجد حالات تعثر أو إنذار أكاديمي مسجلة.',
                      style: TextStyle(color: Colors.grey, fontSize: 12))
                else
                  SizedBox(
                    height: 200,
                    child: ListView.separated(
                      itemCount: atRisk.length,
                      separatorBuilder: (_, __) => const Divider(height: 6),
                      itemBuilder: (context, i) {
                        final r = atRisk[i];
                        return ListTile(
                          dense: true,
                          title: Text(
                            '[${r.student.id}] ${r.student.name} (${r.student.department})',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                          subtitle: Text(
                            '${r.riskLevel} | مواد الرسوب: ${r.failedCourses.isEmpty ? "لا يوجد" : r.failedCourses.join("، ")}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: Text(
                            'CGPA: ${r.liveCgpa.toStringAsFixed(3)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: PremiumColors.dangerRuby),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          OutlinedButton.icon(
            onPressed: () {
              final html = ReportService.buildProbationFollowUpExcelHtml(
                academicYear: _academicYear,
                semesterName: _semesterName,
                department: _selectedDepartmentFilter,
              );
              ReportService.downloadDocument(
                content: html,
                fileName:
                    'كشف_الإرشاد_الأكاديمي_للمتعثرين_${_selectedDepartmentFilter}.xls',
                mimeType: 'application/vnd.ms-excel',
              );
            },
            icon: const Icon(Icons.support_agent_rounded, size: 17),
            label: const Text('كشف المرشد الأكاديمي (Excel)'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _exportAcademicStatusKpiReport();
            },
            icon: const Icon(Icons.file_download_rounded),
            label: const Text('تقرير حالة القيد (Excel)'),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogKpiChip(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Text(label,
                style: const TextStyle(fontSize: 10.5, color: Colors.grey),
                maxLines: 1),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartBarRow(String label, int count, int total, Color color) {
    final double pct = total > 0 ? (count / total) : 0.0;
    final String pctText = (pct * 100).toStringAsFixed(1);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
          SizedBox(
            width: 60,
            child: Text(
              '$count طالب',
              style: TextStyle(
                  fontSize: 11.5, color: color, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Stack(
              children: [
                Container(
                  height: 18,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: pct > 0 ? pct.clamp(0.04, 1.0) : 0.0,
                  child: Container(
                    height: 18,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 48,
            child: Text(
              '$pctText%',
              textAlign: TextAlign.left,
              style:
                  const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showNoStudentsAlert() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تنبيه: لا يوجد طلاب مسجلين في مقرر ${_activeCourse.name} ضمن الشعبة المحددة حالياً.',
        ),
        backgroundColor: Colors.amber.shade900,
      ),
    );
  }

  Widget _buildReportActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required VoidCallback onPrintPreview,
    required VoidCallback onDownloadWord,
  }) {
    return PremiumHoverCard(
      accentColor: accentColor,
      padding: const EdgeInsets.all(14.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      accentColor.withOpacity(0.22),
                      accentColor.withOpacity(0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accentColor.withOpacity(0.35)),
                ),
                child: Icon(icon, color: accentColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: widget.isDark ? Colors.white60 : const Color(0xFF475569),
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ),
          const Divider(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accentColor,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: Size.zero,
                  ),
                  onPressed: onPrintPreview,
                  icon: const Icon(Icons.print_rounded, size: 15),
                  label: const Text('طباعة / معاينة',
                      style: TextStyle(fontSize: 11)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accentColor,
                    side: BorderSide(color: accentColor.withOpacity(0.7)),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: Size.zero,
                  ),
                  onPressed: onDownloadWord,
                  icon: const Icon(Icons.description_rounded, size: 15),
                  label: const Text('Excel / Word',
                      style: TextStyle(fontSize: 11)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _downloadWordReport(String type, String title) {
    if (_activeCourseStudents.isEmpty) {
      _showNoStudentsAlert();
      return;
    }
    final safeCourse = _activeCourse.name.replaceAll(' ', '_');
    if (type == 'attendance') {
      final commLabel = _selectedCommitteeNumber == 0
          ? 'كل_اللجان'
          : 'لجنة_$_selectedCommitteeNumber';
      final commFilename =
          'attendance_${safeCourse}_${commLabel}_${_selectedDepartmentFilter}.doc';
      final content = ReportService.buildAttendanceCommitteeHtml(
        course: _activeCourse,
        enrolledStudents: _activeCourseStudents,
        academicYear: _academicYear,
        semesterName: _semesterName,
        departmentFilter: _selectedDepartmentFilter,
        committeeSize: _committeeCapacity,
        committeeIndex: _selectedCommitteeNumber,
      );
      ReportService.downloadDocument(
        content: content,
        fileName: commFilename,
        mimeType: 'application/msword',
      );
      return;
    } else if (type == 'coursework40') {
      final filename =
          '${type}_${safeCourse}_${_selectedDepartmentFilter}.doc';
      final content = ReportService.buildCoursework40Html(
        course: _activeCourse,
        enrolledStudents: _activeCourseStudents,
        courseGrades: _gradesMap[_activeCourse.name] ?? {},
        academicYear: _academicYear,
        semesterName: _semesterName,
        departmentFilter: _selectedDepartmentFilter,
      );
      ReportService.downloadDocument(
        content: content,
        fileName: filename,
        mimeType: 'application/msword',
      );
      return;
    } else {
      final filename =
          '${type}_${safeCourse}_${_selectedDepartmentFilter}.doc';
      final content = ReportService.buildFinalGradingSheetHtml(
        course: _activeCourse,
        enrolledStudents: _activeCourseStudents,
        courseGrades: _gradesMap[_activeCourse.name] ?? {},
        academicYear: _academicYear,
        semesterName: _semesterName,
        departmentFilter: _selectedDepartmentFilter,
      );
      ReportService.downloadDocument(
        content: content,
        fileName: filename,
        mimeType: 'application/msword',
      );
      return;
    }
  }

  void _exportFullMasterExcel() {
    final filename =
        'شيت_نتيجة_${_settings.levelNameAr.replaceAll(' ', '_')}_${_selectedDepartmentFilter}_2026.xls';
    final content = ReportService.buildMasterResultExcelHtml(
      students: List<StudentRecord>.from(_students),
      courses: _courses,
      gradesMap: _gradesMap,
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
    );

    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _exportStudentsCensusKpiReport() {
    final filename =
        'حصر_وتصنيف_طلاب_${_settings.levelNameAr.replaceAll(' ', '_')}_${_selectedDepartmentFilter}_2026.xls';
    final content = ReportService.buildStudentsCensusExcelHtml(
      students: List<StudentRecord>.from(_students),
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
    );
    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _exportCoursesCatalogKpiReport() {
    final filename =
        'دليل_المقررات_الشامل_وشيتات_الطلاب_${_selectedDepartmentFilter}_2026.xls';
    final content = ReportService.buildCoursesCatalogExcelHtml(
      courses: _courses,
      students: List<StudentRecord>.from(_students),
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
    );
    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _downloadSingleCourseStudentsExcel(CourseMetadata course) {
    final content = ReportService.buildSingleCourseRosterExcel(
      course: course,
      allStudents: _students,
      academicYear: _academicYear,
      semesterName: _semesterName,
    );
    final safeName = course.name.replaceAll(' ', '_');
    final filename = 'كشف_طلاب_مقرر_${safeName}_${course.code}.xls';
    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _exportCgpaAnalyticsKpiReport() {
    final filename =
        'التحليل_الإحصائي_والبياني_للمعدلات_CGPA_${_selectedDepartmentFilter}_2026.xls';
    final content = ReportService.buildCgpaAnalyticsExcelHtml(
      students: List<StudentRecord>.from(_students),
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
    );
    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _exportAcademicStatusKpiReport() {
    final filename =
        'تقرير_الموقف_الأكاديمي_وحالة_القيد_${_selectedDepartmentFilter}_2026.xls';
    final content = ReportService.buildAcademicStatusExcelHtml(
      students: List<StudentRecord>.from(_students),
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
    );
    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _exportTopStudentsExcel() {
    final content = ReportService.buildTopStudentsExcelHtml(
      students: _students,
      courses: _courses,
      gradesMap: _gradesMap,
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
      topCount: 10,
    );
    final filename =
        'كشف_أوائل_الطلبة_${_selectedDepartmentFilter}_$_academicYear.xls'
            .replaceAll('/', '_');
    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _exportCourseQualityExcel() {
    final content = ReportService.buildCourseQualityAuditExcelHtml(
      courses: _courses,
      students: _students,
      gradesMap: _gradesMap,
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
    );
    final filename =
        'تقرير_جودة_المقررات_والامتحانات_${_selectedDepartmentFilter}_$_academicYear.xls'
            .replaceAll('/', '_');
    ReportService.downloadDocument(
      content: content,
      fileName: filename,
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _showTopStudentsPreviewDialog() {
    final targetStudents = _filteredStudents;
    final List<Map<String, dynamic>> preview = [];

    for (final st in targetStudents) {
      final summary = DatabaseService.calculateStudentAcademicSummary(st);
      preview.add({'st': st, 'cgpa': summary.liveCgpa});
    }

    preview.sort((a, b) => (b['cgpa'] as double).compareTo(a['cgpa'] as double));
    final topList = preview.take(5).toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.military_tech_rounded,
                color: PremiumColors.goldBright, size: 28),
            const SizedBox(width: 8),
            Text(
              'معاينة أوائل شعبة ($_selectedDepartmentFilter)',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        content: SizedBox(
          width: 550,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < topList.length; i++)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    backgroundColor: i == 0
                        ? PremiumColors.goldBright
                        : (i == 1
                            ? Colors.blueGrey.shade300
                            : const Color(0xFFB45309)),
                    foregroundColor: Colors.white,
                    child: Text('${i + 1}'),
                  ),
                  title: Text((topList[i]['st'] as StudentRecord).name,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      'رقم الجلوس: ${(topList[i]['st'] as StudentRecord).id} | شعبة: ${(topList[i]['st'] as StudentRecord).department}'),
                  trailing: Text(
                    (topList[i]['cgpa'] as double).toStringAsFixed(3),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: PremiumColors.successEmerald),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _exportTopStudentsExcel();
            },
            icon: const Icon(Icons.file_download_rounded, size: 17),
            label: const Text('تنزيل الكشف الكامل لعميد الكلية (Excel)'),
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.academicGold),
          ),
        ],
      ),
    );
  }

  void _showCourseQualityPreviewDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.rule_folder_rounded,
                color: PremiumColors.isTeal, size: 26),
            SizedBox(width: 8),
            Text('معاينة تقرير الجودة للمقررات',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: 600,
          height: 380,
          child: ListView.separated(
            itemCount: _courses.length,
            separatorBuilder: (_, __) => const Divider(height: 6),
            itemBuilder: (context, i) {
              final c = _courses[i];
              final enrolledSt = _students
                  .where((s) => s.enrolledCourses.contains(c.name))
                  .toList();
              final grades = _gradesMap[c.name] ?? {};
              int passed = 0;
              int attended = 0;
              for (final st in enrolledSt) {
                final g = grades[st.id];
                if (g != null && !g.isAbsent) {
                  attended++;
                  if (g.gradePoints > 0) passed++;
                }
              }
              final rate = attended > 0 ? (passed / attended) * 100 : 0.0;

              return ListTile(
                dense: true,
                title: Text('${c.code} - ${c.name}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'أستاذ المقرر: ${c.instructor} | المسجلين: ${enrolledSt.length}'),
                trailing: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: rate >= 80
                        ? PremiumColors.successEmerald.withOpacity(0.15)
                        : PremiumColors.dangerRuby.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'نسبة النجاح: ${rate.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: rate >= 80
                          ? PremiumColors.successEmerald
                          : PremiumColors.dangerRuby,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _exportCourseQualityExcel();
            },
            icon: const Icon(Icons.file_download_rounded, size: 17),
            label: const Text('تنزيل شيت الجودة المعتمد (Excel)'),
            style:
                FilledButton.styleFrom(backgroundColor: PremiumColors.isTeal),
          ),
        ],
      ),
    );
  }

  void _openBulkStudentsImportDialog() {
    final textController = TextEditingController();
    bool replaceAll = false;
    List<StudentRecord> previewList = [];

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final rawText = textController.text.trim();
          final isFrameset = rawText.contains('Excel Workbook Frameset');

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PremiumColors.csBlue.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.group_add_rounded,
                      color: PremiumColors.csBlue, size: 24),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'الاستيراد الجماعي للطلاب من Excel / CSV',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 680,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'يمكنك اختيار ملف إكسيل جاهز، أو نسخ جدول الطلاب من الإكسيل والضغط على "📋 لصق فوري من الإكسيل":',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () async {
                            final content =
                                await ReportService.pickFileContent();
                            if (content != null && content.isNotEmpty) {
                              setModalState(() {
                                textController.text = content;
                                previewList =
                                    ReportService.parseStudentsFromText(
                                  rawText: content,
                                  allCourses: _courses,
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.file_open_rounded, size: 17),
                          label:
                              const Text('📁 اختيار ملف إكسيل (.xls / .csv)'),
                          style: FilledButton.styleFrom(
                              backgroundColor: PremiumColors.csBlue),
                        ),
                        FilledButton.icon(
                          onPressed: () async {
                            final data =
                                await Clipboard.getData(Clipboard.kTextPlain);
                            if (data != null &&
                                data.text != null &&
                                data.text!.trim().isNotEmpty) {
                              setModalState(() {
                                textController.text = data.text!;
                                previewList =
                                    ReportService.parseStudentsFromText(
                                  rawText: data.text!,
                                  allCourses: _courses,
                                );
                              });
                            }
                          },
                          icon:
                              const Icon(Icons.content_paste_rounded, size: 17),
                          label: const Text('📋 لصق فوري من الإكسيل'),
                          style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF0F766E)),
                        ),
                        OutlinedButton.icon(
                          onPressed: _downloadStudentsImportTemplate,
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: const Text('📥 تنزيل نموذج إكسيل فارغ'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PremiumColors.goldBright,
                            side: const BorderSide(
                                color: PremiumColors.goldBright),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: textController,
                      maxLines: 7,
                      decoration: const InputDecoration(
                        hintText:
                            'ألصق بيانات الطلاب هنا (أو اختر ملف الإكسيل)...',
                        hintStyle: TextStyle(fontSize: 11.5),
                      ),
                      onChanged: (val) {
                        setModalState(() {
                          previewList = ReportService.parseStudentsFromText(
                            rawText: val,
                            allCourses: _courses,
                          );
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    if (previewList.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PremiumColors.successEmerald.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                          border:
                              Border.all(color: PremiumColors.successEmerald),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded,
                                color: PremiumColors.successEmerald, size: 22),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'تم التعرف بنجاح على ${previewList.length} طالب - جاهز للاستيراد!',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (rawText.isNotEmpty && previewList.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber.shade800),
                        ),
                        child: Text(
                          isFrameset
                              ? 'تنبيه: الملف إطار ويب فارغ (Frameset). افتح الإكسيل وانسخ الجدول Ctrl+C ثم اضغط "لصق فوري من الإكسيل".'
                              : 'لم يتم التعرف على أرقام جلوس الطلاب في النص المرفوع.',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: replaceAll
                            ? PremiumColors.dangerRuby.withOpacity(0.08)
                            : Colors.grey.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: replaceAll
                              ? PremiumColors.dangerRuby
                              : Colors.grey.withOpacity(0.3),
                        ),
                      ),
                      child: CheckboxListTile(
                        value: replaceAll,
                        activeColor: PremiumColors.dangerRuby,
                        title: const Text(
                          'تفريغ وإحلال الدفعة بالكامل (لبدء عام جامعي جديد)',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                        onChanged: (val) =>
                            setModalState(() => replaceAll = val ?? false),
                      ),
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
                onPressed: previewList.isEmpty
                    ? null
                    : () {
                        DatabaseService.importStudentsBatch(previewList,
                            replaceAll: replaceAll);
                        _refreshDataFromDatabase();
                        _triggerAutoSyncIfEnabled();
                        setState(() {});
                        Navigator.pop(ctx);
                      },
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text(
                  replaceAll
                      ? 'تأكيد إحلال الدفعة الجديدة'
                      : 'تأكيد واستيراد الطلاب فوراً',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: replaceAll
                      ? PremiumColors.dangerRuby
                      : PremiumColors.successEmerald,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _downloadStudentsImportTemplate() {
    final content = ReportService.buildStudentsImportTemplateExcelHtml(
      academicYear: _academicYear,
      semesterName: _semesterName,
    );
    ReportService.downloadDocument(
      content: content,
      fileName: 'نموذج_استيراد_وقيد_الطلاب_Excel.xls',
      mimeType: 'application/vnd.ms-excel',
    );
  }
}