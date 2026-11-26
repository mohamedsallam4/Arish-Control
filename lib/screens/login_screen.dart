// lib/screens/login_screen.dart
import 'package:flutter/material.dart';
import '../models/control_models.dart';
import '../services/database_service.dart';
import '../services/supabase_service.dart';
import '../theme/premium_theme.dart';

/// شاشة تسجيل الدخول وبوابة استعلام الطلاب السحابية (RBAC Login + Student Portal)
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