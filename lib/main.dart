// lib/main.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'theme/premium_theme.dart';
import 'theme/control_logos.dart';
import 'models/control_models.dart';
import 'services/report_service.dart';
import 'services/database_service.dart';
import 'services/google_drive_service.dart';
import 'services/supabase_service.dart';

import 'widgets/control_ui_widgets.dart';
import 'screens/login_screen.dart';
import 'screens/rapid_grading_screen.dart';
import 'screens/courses_config_screen.dart';
import 'screens/institution_settings_screen.dart';
import 'screens/reports_center_screen.dart';
import 'dialogs/archive_manager_dialog.dart';
import 'dialogs/control_dialogs.dart';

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
  static const Duration _idleTimeout = Duration(minutes: 10);

  int _selectedNavIndex = 0;
  bool _isSidebarCollapsed = false;
  String _selectedDepartmentFilter = 'ALL';
  String _selectedCourseName = '';
  String _dashboardStudentSearch = '';

  Timer? _idleTimer;
  bool _isScreenIdleLocked = false;
  final TextEditingController _idleUnlockPinCtrl = TextEditingController();
  String? _idleUnlockError;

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
    _resetIdleTimer();

    SupabaseService.setOnRemoteDataUpdatedCallback(() {
      if (!mounted) return;
      setState(() {
        _refreshDataFromDatabase();
      });
    });
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _idleUnlockPinCtrl.dispose();
    SupabaseService.setOnRemoteDataUpdatedCallback(null);
    super.dispose();
  }

  void _resetIdleTimer() {
    if (_isScreenIdleLocked) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleTimeout, () {
      if (!mounted) return;
      setState(() {
        _isScreenIdleLocked = true;
        _idleUnlockPinCtrl.clear();
        _idleUnlockError = null;
      });
    });
  }

  void _handleIdleScreenUnlock() {
    if (DatabaseService.verifyActiveUserPin(_idleUnlockPinCtrl.text)) {
      setState(() {
        _isScreenIdleLocked = false;
        _idleUnlockPinCtrl.clear();
        _idleUnlockError = null;
      });
      _resetIdleTimer();
    } else {
      setState(() {
        _idleUnlockError = '❌ الرمز السري غير صحيح لفتح الجلسة!';
      });
    }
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

    final validDepts = _settings.activeDepartments.map((d) => d.code).toList();
    if (_selectedDepartmentFilter != 'ALL' &&
        !validDepts.contains(_selectedDepartmentFilter)) {
      _selectedDepartmentFilter = 'ALL';
    }
  }

  void _triggerAutoSyncIfEnabled() {
    _refreshDataFromDatabase();
    if (GoogleDriveService.autoSyncEnabled && GoogleDriveService.isSignedIn) {
      final jsonStr =
          DatabaseService.getBackupJsonString(_academicYear, _semesterName);
      GoogleDriveService.scheduleAutoUploadToDrive(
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

  void _onDepartmentFilterChanged(String newDept) {
    setState(() {
      _selectedDepartmentFilter = newDept;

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

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetIdleTimer(),
      onPointerMove: (_) => _resetIdleTimer(),
      child: Scaffold(
        body: Stack(
          children: [
            Container(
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
                              duration: const Duration(milliseconds: 280),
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
            if (_isScreenIdleLocked) _buildIdleLockOverlay(),
          ],
        ),
      ),
    );
  }

  Widget _buildIdleLockOverlay() {
    return Positioned.fill(
      child: Container(
        color: const Color(0xFF060B14).withOpacity(0.94),
        child: Center(
          child: Container(
            width: 420,
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              color: PremiumColors.darkCard,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: PremiumColors.goldBright, width: 1.8),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_clock_rounded,
                    color: PremiumColors.goldBright, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'تم قفل الجلسة تلقائياً لحماية البيانات',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white),
                ),
                const SizedBox(height: 6),
                Text(
                  'كنترول ${_settings.levelNameAr} (${DatabaseService.activeRole.shortBadge})',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _idleUnlockPinCtrl,
                  obscureText: true,
                  onFieldSubmitted: (_) => _handleIdleScreenUnlock(),
                  decoration: const InputDecoration(
                    labelText: 'أدخل الرمز السري لاستئناف العمل',
                    prefixIcon: Icon(Icons.key_rounded),
                  ),
                ),
                if (_idleUnlockError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _idleUnlockError!,
                    style: const TextStyle(
                        color: PremiumColors.dangerRuby,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: widget.onLogout,
                        child: const Text('تسجيل الخروج'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: PremiumColors.successEmerald),
                        onPressed: _handleIdleScreenUnlock,
                        icon: const Icon(Icons.lock_open_rounded, size: 18),
                        label: const Text('فتح القفل والمتابعة'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPremiumSidebar() {
    final navItems = [
      (Icons.dashboard_rounded, 'لوحة القيادة الإحصائية'),
      (Icons.edit_note_rounded, 'شاشة الرصد الذكي السريع'),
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
                  bottom: BorderSide(color: Colors.white.withOpacity(0.08)),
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
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _refreshDataFromDatabase();
                                _selectedNavIndex = idx;
                              });
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              height: 50,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? PremiumColors.goldBright.withOpacity(0.22)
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
                        onTap: () {
                          setState(() {
                            _refreshDataFromDatabase();
                            _selectedNavIndex = idx;
                          });
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? PremiumColors.goldBright.withOpacity(0.18)
                                : Colors.white.withOpacity(0.02),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? PremiumColors.goldBright.withOpacity(0.65)
                                  : Colors.white.withOpacity(0.05),
                            ),
                          ),
                          child: Row(
                            children: [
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
                  ? IconButton(
                      onPressed: () =>
                          setState(() => _isSidebarCollapsed = false),
                      icon: const Icon(Icons.chevron_left_rounded,
                          color: Colors.white70, size: 24),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: widget.onToggleTheme,
                          icon: Icon(
                            widget.isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            color: PremiumColors.goldBright,
                            size: 18,
                          ),
                          label: Text(
                            widget.isDark ? 'الوضع النهاري' : 'الوضع الليلي',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded,
                              color: Colors.white70, size: 20),
                          onPressed: () =>
                              setState(() => _isSidebarCollapsed = true),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopExecutiveBar() {
    final activeDepts = _settings.activeDepartments;
    final mercyCount = DatabaseService.activeMercyGrantsCount;
    final appealsCount = DatabaseService.getAppeals().length;
    final archivesCount = DatabaseService.getArchives().length;
    final isSupaConnected = SupabaseService.isConnected;
    final role = DatabaseService.activeRole;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: widget.isDark ? PremiumColors.darkSurface : Colors.white,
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
                      IconButton(
                        icon: Icon(
                          _isSidebarCollapsed
                              ? Icons.menu_rounded
                              : Icons.menu_open_rounded,
                          size: 20,
                          color: PremiumColors.csBlue,
                        ),
                        onPressed: () => setState(
                            () => _isSidebarCollapsed = !_isSidebarCollapsed),
                      ),
                      const SizedBox(width: 8),
                      if (_settings.hasSpecialization) ...[
                        ControlDepartmentPill(
                          code: 'ALL',
                          label: 'كل الشعب',
                          count: _students.length,
                          accentColor: PremiumColors.academicGold,
                          isSelected: _selectedDepartmentFilter == 'ALL',
                          isDark: widget.isDark,
                          onTap: () => _onDepartmentFilterChanged('ALL'),
                        ),
                        for (final dept in activeDepts)
                          ControlDepartmentPill(
                            code: dept.code,
                            label: dept.name,
                            count: _students
                                .where((s) => s.department == dept.code)
                                .length,
                            accentColor: Color(dept.colorValue),
                            isSelected: _selectedDepartmentFilter == dept.code,
                            isDark: widget.isDark,
                            onTap: () => _onDepartmentFilterChanged(dept.code),
                          ),
                      ] else ...[
                        ControlDepartmentPill(
                          code: 'ALL',
                          label: 'دفعة عامة',
                          count: _students.length,
                          accentColor: PremiumColors.csBlue,
                          isSelected: true,
                          isDark: widget.isDark,
                          onTap: () => _onDepartmentFilterChanged('ALL'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(width: 16),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: PremiumColors.goldBright.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PremiumColors.goldBright),
                        ),
                        child: Text(
                          role.shortBadge,
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: (!DatabaseService.isResultLocked &&
                                role.canEditStructure)
                            ? _openQuickAcademicTermDialog
                            : null,
                        icon: const Icon(Icons.calendar_month_rounded,
                            size: 16, color: PremiumColors.goldBright),
                        label: Text(
                          'العام: $_academicYear',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              PremiumColors.successEmerald.withOpacity(0.16),
                          foregroundColor: PremiumColors.successEmerald,
                        ),
                        onPressed: () => showGraduationAuditDialog(
                          context: context,
                          isDark: widget.isDark,
                          departmentFilter: _selectedDepartmentFilter,
                        ),
                        icon: const Icon(Icons.school_rounded, size: 16),
                        label: const Text('تدقيق التخرج',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              PremiumColors.isTeal.withOpacity(0.16),
                          foregroundColor: PremiumColors.isTeal,
                        ),
                        onPressed: () => showDoctorPortalSubmissionsDialog(
                          context: context,
                          isDark: widget.isDark,
                          onMerged: () {
                            setState(() => _refreshDataFromDatabase());
                            _triggerAutoSyncIfEnabled();
                          },
                        ),
                        icon: const Icon(Icons.co_present_rounded, size: 16),
                        label: const Text('بوابة الأساتذة',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              PremiumColors.csBlue.withOpacity(0.16),
                          foregroundColor: const Color(0xFF60A5FA),
                        ),
                        onPressed: () => showMultiYearArchiveDialog(
                          context: context,
                          isDark: widget.isDark,
                          onArchiveCreated: () => setState(() {}),
                        ),
                        icon: const Icon(Icons.inventory_2_rounded, size: 16),
                        label: Text(
                          archivesCount > 0
                              ? 'الأرشيف ($archivesCount)'
                              : 'الأرشيف',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              const Color(0xFFB45309).withOpacity(0.18),
                          foregroundColor: const Color(0xFFF59E0B),
                        ),
                        onPressed: _openAppealsManagerDialog,
                        icon: const Icon(Icons.gavel_rounded, size: 16),
                        label: Text(
                          appealsCount > 0
                              ? 'التظلمات ($appealsCount)'
                              : 'التظلمات',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: (isSupaConnected
                                  ? PremiumColors.successEmerald
                                  : Colors.amber)
                              .withOpacity(0.18),
                          foregroundColor: isSupaConnected
                              ? const Color(0xFF34D399)
                              : Colors.amber,
                        ),
                        onPressed: () => showFullSupabaseSyncDialog(
                          context: context,
                          onStateUpdated: () =>
                              setState(() => _refreshDataFromDatabase()),
                        ),
                        icon: Icon(
                          isSupaConnected
                              ? Icons.bolt_rounded
                              : Icons.cloud_sync_rounded,
                          size: 16,
                        ),
                        label: Text(
                          isSupaConnected
                              ? 'Supabase (مباشر)'
                              : 'ربط Supabase',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              const Color(0xFF7C3AED).withOpacity(0.20),
                          foregroundColor: const Color(0xFFC084FC),
                        ),
                        onPressed:
                            role.canApplyMercy ? _openMercyEngineDialog : null,
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                        label: Text(
                          mercyCount > 0
                              ? 'قواعد الرأفة ($mercyCount)'
                              : 'قواعد الرأفة',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              PremiumColors.dangerRuby.withOpacity(0.18),
                          foregroundColor: const Color(0xFFF87171),
                        ),
                        onPressed: role.canLockOrUnlock
                            ? (DatabaseService.isResultLocked
                                ? _openUnlockResultDialog
                                : _openLockResultDialog)
                            : null,
                        icon: Icon(
                          DatabaseService.isResultLocked
                              ? Icons.lock_open_rounded
                              : Icons.lock_rounded,
                          size: 16,
                        ),
                        label: Text(
                          DatabaseService.isResultLocked
                              ? 'فك تشميع النتيجة'
                              : 'تشميع النتيجة',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => showAuditTrailDialog(
                          context: context,
                          isDark: widget.isDark,
                        ),
                        icon: const Icon(Icons.history_edu_rounded, size: 16),
                        label: const Text('سجل الرقابة',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => DatabaseService.exportDatabaseBackup(
                            _academicYear, _semesterName),
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('تصدير JSON',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => showGoogleDriveSyncDialog(
                          context: context,
                          isDark: widget.isDark,
                          onStatusChanged: () => setState(() {}),
                        ),
                        icon: Icon(
                          GoogleDriveService.isConnected
                              ? Icons.cloud_done_rounded
                              : Icons.add_to_drive_rounded,
                          size: 16,
                          color: GoogleDriveService.isConnected
                              ? PremiumColors.successEmerald
                              : null,
                        ),
                        label: Text(
                          GoogleDriveService.isConnected
                              ? 'Google Drive (مباشر)'
                              : 'Google Drive',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => showRestoreBackupDialog(
                          context: context,
                          onRestored: () =>
                              setState(() => _refreshDataFromDatabase()),
                        ),
                        icon: const Icon(Icons.settings_backup_restore_rounded,
                            size: 16),
                        label: const Text('استعادة JSON',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: widget.onLogout,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                        label: const Text('تبديل الكنترول',
                            style: TextStyle(fontSize: 11.5)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PremiumColors.dangerRuby,
                          side: const BorderSide(
                              color: PremiumColors.dangerRuby),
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

  Widget _buildActiveScreen() {
    switch (_selectedNavIndex) {
      case 0:
        return _buildDashboardScreen();
      case 1:
        return RapidGradingScreen(
          isDark: widget.isDark,
          courses: _courses,
          selectedCourseName: _selectedCourseName,
          selectedDepartmentFilter: _selectedDepartmentFilter,
          allCourseStudents: _activeCourseStudents,
          totalAllStudentsCount: _students.length,
          onCourseChanged: (val) => setState(() => _selectedCourseName = val),
          onDepartmentFilterChanged: _onDepartmentFilterChanged,
          onDataMutated: _triggerAutoSyncIfEnabled,
          onOpenMercyDialog: _openMercyEngineDialog,
          onOpenSecretNumbersDialog: () => showFullSecretNumbersDialog(
            context: context,
            course: _activeCourse,
            enrolledStudents: _activeCourseStudents,
            onUpdated: () {
              setState(() => _refreshDataFromDatabase());
              _triggerAutoSyncIfEnabled();
            },
          ),
          onDownloadTemplateCsv: _downloadCourseTemplateCsv,
          onOpenSmartImportDialog: _openSmartImportDialog,
          onOpenUnlockDialog: _openUnlockResultDialog,
        );
      case 2:
        return CoursesConfigScreen(
          isDark: widget.isDark,
          courses: _courses,
          students: _students,
          onDatabaseChanged: () {
            setState(() => _refreshDataFromDatabase());
            _triggerAutoSyncIfEnabled();
          },
        );
      case 3:
        return ReportsCenterScreen(
          isDark: widget.isDark,
          courses: DatabaseService.getCourses(),
          allStudents: DatabaseService.getStudents(),
          filteredStudents: _filteredStudents,
          gradesMap: DatabaseService.getAllGradesMap(),
          selectedCourseName: _selectedCourseName,
          selectedDepartmentFilter: _selectedDepartmentFilter,
          onCourseChanged: (val) => setState(() => _selectedCourseName = val),
          onExportMasterExcel: _exportFullMasterExcel,
          onOpenArchiveDialog: () => showMultiYearArchiveDialog(
            context: context,
            isDark: widget.isDark,
            onArchiveCreated: () => setState(() {}),
          ),
          onGradesImported: () {
            setState(() => _refreshDataFromDatabase());
            _triggerAutoSyncIfEnabled();
          },
        );
      case 4:
        return InstitutionSettingsScreen(
          isDark: widget.isDark,
          onSettingsSaved: () {
            setState(() => _refreshDataFromDatabase());
            _triggerAutoSyncIfEnabled();
          },
        );
      default:
        return _buildDashboardScreen();
    }
  }

  // ==================== 1. لوحة القيادة الإحصائية ====================
  Widget _buildDashboardScreen() {
    final activeDepts = _settings.activeDepartments;
    final deptSummaryText = _settings.hasSpecialization
        ? activeDepts
            .map((d) =>
                '${d.code}: ${_students.where((s) => s.department == d.code).length}')
            .join(' | ')
        : 'دفعة موحدة بدون تشعيب';

    final freshCount =
        _filteredStudents.where((s) => s.status == 'مستجد').length;
    final retainedCount = _filteredStudents.length - freshCount;

    final avgLiveCgpa = _filteredStudents.isEmpty
        ? 0.0
        : _filteredStudents
                .map((e) =>
                    DatabaseService.calculateStudentAcademicSummary(e).liveCgpa)
                .reduce((a, b) => a + b) /
            _filteredStudents.length;

    final visibleDashboardStudents = _dashboardStudentSearch.isEmpty
        ? _filteredStudents
        : _filteredStudents.where((s) {
            final q = _dashboardStudentSearch.toLowerCase();
            return s.id.toString().contains(q) ||
                s.name.toLowerCase().contains(q);
          }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ControlKpiCard(
              title: 'طلاب ${_settings.levelNameAr}',
              value: '${_students.length} طالب',
              subtitle: deptSummaryText,
              icon: Icons.groups_rounded,
              accent: PremiumColors.csBlue,
              isDark: widget.isDark,
              tooltip: 'اضغط لفتح حصر وتصنيف الطلاب',
              onTap: _showStudentsCensusDialog,
            ),
            const SizedBox(width: 12),
            ControlKpiCard(
              title: 'المقررات المطروحة',
              value: '${_courses.length} مقرر',
              subtitle: 'اضغط لتصدير دليل المقررات وشيتات الطلاب',
              icon: Icons.menu_book_rounded,
              accent: PremiumColors.isTeal,
              isDark: widget.isDark,
              tooltip: 'اضغط لفتح دليل المقررات وشيتات الطلاب Excel',
              onTap: _showCoursesCatalogDialog,
            ),
            const SizedBox(width: 12),
            ControlKpiCard(
              title: 'متوسط المعدل الحي (CGPA)',
              value: avgLiveCgpa.toStringAsFixed(3),
              subtitle: 'شامل الرصد والرأفة ($_selectedDepartmentFilter)',
              icon: Icons.analytics_rounded,
              accent: PremiumColors.goldBright,
              isDark: widget.isDark,
              tooltip: 'اضغط لفتح التحليل الإحصائي والبياني للمعدلات',
              onTap: _showCgpaAnalyticsDialog,
            ),
            const SizedBox(width: 12),
            ControlKpiCard(
              title: 'حالة القيد والتخرج',
              value: '$freshCount مستجد | $retainedCount باقي',
              subtitle:
                  'الأرشيف: ${DatabaseService.getArchives().length} | التخرج: ${_settings.requiredGraduationHours}س',
              icon: Icons.verified_user_rounded,
              accent: PremiumColors.successEmerald,
              isDark: widget.isDark,
              tooltip: 'اضغط لمتابعة حالة القيد والإنذارات',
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
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'خريطة تسجيل المقررات والانتقال السريع للرصد',
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w900),
                          ),
                          Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: () {
                                  final safeYear =
                                      _academicYear.replaceAll('/', '_');
                                  final html = ReportService
                                      .buildCoursesCatalogExcelHtml(
                                    courses: _courses,
                                    students: _students,
                                    academicYear: _academicYear,
                                    semesterName: _semesterName,
                                    department: _selectedDepartmentFilter,
                                  );
                                  ReportService.downloadDocument(
                                    content: html,
                                    fileName:
                                        'دليل_المقررات_الشامل_وشيتات_الطلاب${_selectedDepartmentFilter}_$safeYear.xls',
                                    mimeType: 'application/vnd.ms-excel',
                                  );
                                },
                                icon: const Icon(Icons.table_view_rounded,
                                    size: 15),
                                label: const Text('دليل المقررات Excel',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                              const SizedBox(width: 6),
                              TextButton.icon(
                                onPressed: () =>
                                    setState(() => _selectedNavIndex = 2),
                                icon: const Icon(Icons.tune_rounded, size: 16),
                                label: const Text('إدارة المقررات',
                                    style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _courses.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final c = _courses[idx];
                            final totalEnr = _students
                                .where(
                                    (s) => s.enrolledCourses.contains(c.name))
                                .length;
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: widget.isDark
                                    ? const Color(0xFF0B1324).withOpacity(0.65)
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
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: PremiumColors.csBlue
                                          .withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      c.code,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 11.5,
                                        color: PremiumColors.csBlue,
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
                                          c.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12.5),
                                        ),
                                        Text(
                                          '${c.instructor} • ${c.creditHours} س • الشعب: ${c.departments.join("+")} • المسجلون: $totalEnr طالب',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 11, color: Colors.grey),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'تنزيل كشف طلاب المقرر (Excel)',
                                    icon: const Icon(Icons.grid_on_rounded,
                                        size: 18, color: PremiumColors.isTeal),
                                    onPressed: () {
                                      final html = ReportService
                                          .buildSingleCourseRosterExcel(
                                        course: c,
                                        allStudents: _students,
                                        academicYear: _academicYear,
                                        semesterName: _semesterName,
                                      );
                                      ReportService.downloadDocument(
                                        content: html,
                                        fileName: 'كشف_طلاب_${c.code}.xls',
                                        mimeType: 'application/vnd.ms-excel',
                                      );
                                    },
                                  ),
                                  IconButton(
                                    tooltip:
                                        'رفع شيت طلاب المقرر / إضافة طلاب من مستويات أخرى',
                                    icon: const Icon(Icons.group_add_rounded,
                                        size: 19,
                                        color: PremiumColors.successEmerald),
                                    onPressed: (DatabaseService
                                                .isResultLocked ||
                                            !DatabaseService
                                                .activeRole.canEditStructure)
                                        ? null
                                        : () => showCourseRosterImportDialog(
                                              context: context,
                                              course: c,
                                              allStudents: _students,
                                              onImported: () {
                                                setState(() =>
                                                    _refreshDataFromDatabase());
                                                _triggerAutoSyncIfEnabled();
                                              },
                                            ),
                                  ),
                                  FilledButton.tonalIcon(
                                    onPressed: () {
                                      setState(() {
                                        _selectedCourseName = c.name;
                                        _selectedNavIndex = 1;
                                      });
                                    },
                                    icon: const Icon(Icons.edit_note_rounded,
                                        size: 16),
                                    label: const Text('رصد سريع',
                                        style: TextStyle(fontSize: 11.5)),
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
                          Text(
                            'سجل الطلاب (${visibleDashboardStudents.length})',
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w900),
                          ),
                          Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: (DatabaseService.isResultLocked ||
                                        !DatabaseService
                                            .activeRole.canEditStructure)
                                    ? null
                                    : () => showFullBulkStudentsImportDialog(
                                          context: context,
                                          allCourses: _courses,
                                          onImported: () {
                                            setState(() =>
                                                _refreshDataFromDatabase());
                                            _triggerAutoSyncIfEnabled();
                                          },
                                        ),
                                icon: const Icon(Icons.upload_file_rounded,
                                    size: 14),
                                label: const Text('Excel',
                                    style: TextStyle(fontSize: 11)),
                              ),
                              const SizedBox(width: 6),
                              FilledButton.icon(
                                onPressed: (DatabaseService.isResultLocked ||
                                        !DatabaseService
                                            .activeRole.canEditStructure)
                                    ? null
                                    : () => showFullStudentEditDialog(
                                          context: context,
                                          allCourses: _courses,
                                          onSaved: () {
                                            setState(() =>
                                                _refreshDataFromDatabase());
                                            _triggerAutoSyncIfEnabled();
                                          },
                                        ),
                                icon: const Icon(Icons.person_add_rounded,
                                    size: 14),
                                label: const Text('إضافة',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 36,
                        child: TextField(
                          decoration: const InputDecoration(
                            hintText: 'بحث سريع برقم الجلوس أو اسم الطالب...',
                            prefixIcon: Icon(Icons.search_rounded, size: 16),
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                          ),
                          onChanged: (v) => setState(
                              () => _dashboardStudentSearch = v.trim()),
                        ),
                      ),
                      const Divider(height: 16),
                      Expanded(
                        child: ListView.separated(
                          itemCount: visibleDashboardStudents.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (context, i) {
                            final st = visibleDashboardStudents[i];
                            final summary = DatabaseService
                                .calculateStudentAcademicSummary(st);
                            return ListTile(
                              dense: true,
                              title: Text(
                                '${st.id} - ${st.name} (${st.department})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                              subtitle: Text(
                                  'CGPA: ${summary.liveCgpa.toStringAsFixed(3)} • ${st.status} • ${summary.standingLabel}',
                                  style: const TextStyle(fontSize: 10.5)),
                              trailing: IconButton(
                                icon: const Icon(Icons.edit_note_rounded,
                                    size: 19),
                                onPressed: (DatabaseService.isResultLocked ||
                                        !DatabaseService
                                            .activeRole.canEditStructure)
                                    ? null
                                    : () => showFullStudentEditDialog(
                                          context: context,
                                          allCourses: _courses,
                                          studentToEdit: st,
                                          onSaved: () {
                                            setState(() =>
                                                _refreshDataFromDatabase());
                                            _triggerAutoSyncIfEnabled();
                                          },
                                        ),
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

  // ==================== الدوال والنوافذ المساندة ====================
  void _openQuickAcademicTermDialog() {
    final yearCtrl = TextEditingController(text: _academicYear);
    const semesters = [
      'الفصل الدراسي الأول (الخريف)',
      'الفصل الدراسي الثاني (الربيع)',
      'الفصل الدراسي الصيفي (Summer)',
    ];
    String selectedSem = semesters.contains(_semesterName)
        ? _semesterName
        : semesters.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.calendar_month_rounded,
                  color: PremiumColors.goldBright, size: 26),
              SizedBox(width: 10),
              Text(
                'تحديد وتعديل العام الجامعي والفصل الدراسي',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
              ),
            ],
          ),
          content: SizedBox(
            width: 450,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اكتب العام الجامعي المطلوب (مثل 2026/2027) وسيتم تطبيقه فوراً على كافة شاشات البرنامج والشهادات والتقارير:',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: yearCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'العام الجامعي *',
                    hintText: '2026/2027',
                    prefixIcon: Icon(Icons.edit_calendar_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedSem,
                  decoration: const InputDecoration(
                    labelText: 'الفصل الدراسي',
                    prefixIcon: Icon(Icons.date_range_rounded),
                  ),
                  items: semesters
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedSem = v);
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
                final cleanYear = yearCtrl.text.trim();
                if (cleanYear.isEmpty) return;
                DatabaseService.updateAcademicTerm(
                  newAcademicYear: cleanYear,
                  newSemesterName: selectedSem,
                );
                setState(() {});
                _triggerAutoSyncIfEnabled();
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        '📅 تم اعتماد العام الجامعي [$cleanYear — $selectedSem] في المنظومة بالكامل!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('حفظ وتطبيق على البرنامج'),
            ),
          ],
        ),
      ),
    ).whenComplete(() => yearCtrl.dispose());
  }

  /// التصدير الحي لشيت النتيجة العام الشامل بالمعادلات الديناميكية
  void _exportFullMasterExcel() {
    final liveCourses = DatabaseService.getCourses();
    final liveStudents = DatabaseService.getStudents();
    final liveGrades = DatabaseService.getAllGradesMap();

    final content = ReportService.buildMasterResultExcelHtml(
      students: List<StudentRecord>.from(liveStudents),
      courses: liveCourses,
      gradesMap: liveGrades,
      academicYear: _academicYear,
      semesterName: _semesterName,
      department: _selectedDepartmentFilter,
    );
    ReportService.downloadDocument(
      content: content,
      fileName: 'شيت_نتيجة_${_selectedDepartmentFilter}.xls',
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _downloadCourseTemplateCsv() {
    final content = ReportService.buildCourseGradingTemplateExcelHtml(
      course: _activeCourse,
      students: _activeCourseStudents,
      academicYear: _academicYear,
      semesterName: _semesterName,
    );
    ReportService.downloadDocument(
      content: content,
      fileName: 'كشف_رصد_${_activeCourse.code}.xls',
      mimeType: 'application/vnd.ms-excel',
    );
  }

  void _openSmartImportDialog() {
    final textController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('الرصد الآلي واستلام كشف الدرجات: ${_activeCourse.name}'),
        content: SizedBox(
          width: 620,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'يمكنك تنزيل كشف الرصد النهائي (100 درجة: أعمال سنة 40 مباشرة + تحريري 60) أو شيت أعمال السنة التفصيلي، ثم ملؤه في Excel ورفعه هنا ليرتبط تلقائياً بكافة التقارير.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final html = ReportService
                            .buildFinalGradingBlankTemplateExcelHtml(
                          course: _activeCourse,
                          students: _activeCourseStudents,
                          academicYear: _academicYear,
                          semesterName: _semesterName,
                        );
                        ReportService.downloadDocument(
                          content: html,
                          fileName:
                              'كشف_الرصد_النهائي_100_${_activeCourse.code}.xls',
                          mimeType: 'application/vnd.ms-excel',
                        );
                      },
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('تنزيل كشف الرصد النهائي (100)',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final content = await ReportService.pickFileContent();
                        if (content != null && content.isNotEmpty) {
                          textController.text = content;
                        }
                      },
                      icon: const Icon(Icons.file_open_rounded, size: 16),
                      label: const Text('استلام ورفع ملف Excel (.xls)',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: textController,
                maxLines: 6,
                decoration: const InputDecoration(
                    hintText: 'أو الصق بيانات الإكسيل هنا مباشرة (Ctrl + V)...'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final parsed =
                  ReportService.parseGradesFromText(textController.text);
              if (parsed.isNotEmpty) {
                DatabaseService.saveBatchGrades(
                    courseName: _activeCourse.name, newGrades: parsed);
                setState(() => _refreshDataFromDatabase());
                _triggerAutoSyncIfEnabled();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        '✅ تم استلام وحفظ درجات (${parsed.length}) طالب في مقرر [${_activeCourse.name}] وربطها بكافة التقارير!'),
                    backgroundColor: PremiumColors.successEmerald,
                  ),
                );
              }
              Navigator.pop(ctx);
            },
            child: const Text('حفظ الرصد وربط التقارير'),
          ),
        ],
      ),
    ).whenComplete(() => textController.dispose());
  }

  void _openMercyEngineDialog() {
    int maxPerCourse = 2;
    int maxPerStudent = 5;
    bool ruleWritten = true;
    bool rulePass = true;
    bool ruleProbation = true;

    List<MercyCandidate> candidates = DatabaseService.simulateMercyRules(
      maxMarksPerCourse: maxPerCourse,
      maxTotalMarksPerStudent: maxPerStudent,
      enableWrittenThresholdRescue: ruleWritten,
      enableCoursePassRescue: rulePass,
      enableCgpaProbationRescue: ruleProbation,
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          void rerunSimulation() {
            candidates = DatabaseService.simulateMercyRules(
              maxMarksPerCourse: maxPerCourse,
              maxTotalMarksPerStudent: maxPerStudent,
              enableWrittenThresholdRescue: ruleWritten,
              enableCoursePassRescue: rulePass,
              enableCgpaProbationRescue: ruleProbation,
            );
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.auto_fix_high_rounded,
                    color: Color(0xFF7C3AED), size: 26),
                SizedBox(width: 10),
                Text('محرك قواعد الرأفة والرفع التلقائي الذكي',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: SizedBox(
              width: 780,
              height: 480,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 170,
                        child: DropdownButtonFormField<int>(
                          value: maxPerCourse,
                          decoration: const InputDecoration(
                              labelText: 'أقصى رأفة للمقرر'),
                          items: [1, 2, 3, 4, 5]
                              .map((v) => DropdownMenuItem(
                                  value: v, child: Text('$v درجات')))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() {
                                maxPerCourse = v;
                                rerunSimulation();
                              });
                            }
                          },
                        ),
                      ),
                      SizedBox(
                        width: 180,
                        child: DropdownButtonFormField<int>(
                          value: maxPerStudent,
                          decoration: const InputDecoration(
                              labelText: 'رصيد الطالب الكلي'),
                          items: [2, 3, 4, 5, 6, 8, 10]
                              .map((v) => DropdownMenuItem(
                                  value: v, child: Text('$v درجات')))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() {
                                maxPerStudent = v;
                                rerunSimulation();
                              });
                            }
                          },
                        ),
                      ),
                      FilterChip(
                        label: const Text('جبر التحريري (18/60)'),
                        selected: ruleWritten,
                        onSelected: (v) => setModalState(() {
                          ruleWritten = v;
                          rerunSimulation();
                        }),
                      ),
                      FilterChip(
                        label: const Text('إنقاذ مقرر (F ➔ D)'),
                        selected: rulePass,
                        onSelected: (v) => setModalState(() {
                          rulePass = v;
                          rerunSimulation();
                        }),
                      ),
                      FilterChip(
                        label: const Text('رفع المعدل (CGPA ≥ 2.0)'),
                        selected: ruleProbation,
                        onSelected: (v) => setModalState(() {
                          ruleProbation = v;
                          rerunSimulation();
                        }),
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                  Expanded(
                    child: candidates.isEmpty
                        ? const Center(
                            child: Text(
                                'لا توجد حالات مستحقة للرأفة وفق الضوابط المختارة حالياً.'))
                        : ListView.builder(
                            itemCount: candidates.length,
                            itemBuilder: (context, i) {
                              final item = candidates[i];
                              return CheckboxListTile(
                                value: item.isSelected,
                                onChanged: (v) => setModalState(
                                    () => item.isSelected = v ?? true),
                                title: Text(
                                  '[${item.studentId}] ${item.studentName} (${item.department}) — ${item.courseName}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5),
                                ),
                                subtitle: Text(
                                  '${item.rescueType} (+${item.requiredGraceMarks}) | التقدير: ${item.beforeGrade} ➔ ${item.afterGrade} | CGPA: ${item.beforeCgpa.toStringAsFixed(3)} ➔ ${item.afterCgpa.toStringAsFixed(3)}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              if (DatabaseService.activeMercyGrantsCount > 0)
                TextButton.icon(
                  onPressed: () {
                    DatabaseService.rollbackAllMercyMarks();
                    setState(() => _refreshDataFromDatabase());
                    _triggerAutoSyncIfEnabled();
                    Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.undo_rounded,
                      color: PremiumColors.dangerRuby),
                  label: const Text('التراجع عن كافة درجات الرأفة',
                      style: TextStyle(color: PremiumColors.dangerRuby)),
                ),
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إغلاق')),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED)),
                onPressed: candidates.isEmpty
                    ? null
                    : () {
                        DatabaseService.applyApprovedMercyCandidates(candidates);
                        setState(() => _refreshDataFromDatabase());
                        _triggerAutoSyncIfEnabled();
                        Navigator.pop(ctx);
                      },
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: const Text('اعتماد وتطبيق الرأفة'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openAppealsManagerDialog() {
    if (_students.isEmpty || _courses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إضافة طلاب ومقررات أولاً لتسجيل التظلمات.'),
          backgroundColor: PremiumColors.dangerRuby,
        ),
      );
      return;
    }

    final receiptCtrl = TextEditingController();
    StudentRecord selectedStudent = _students.first;
    List<CourseMetadata> availableCourses = _courses
        .where((c) => selectedStudent.enrolledCourses.contains(c.name))
        .toList();
    if (availableCourses.isEmpty) {
      availableCourses = List<CourseMetadata>.from(_courses);
    }
    CourseMetadata selectedCourse = availableCourses.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final appeals = DatabaseService.getAppeals();
          final canResolve = DatabaseService.activeRole.canManageAppeals;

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
                      color: Color(0xFFB45309), size: 25),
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
              height: 500,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                        const Text(
                          'تسجيل طلب تظلم جديد:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: receiptCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'رقم الإيصال',
                                  hintText: 'مثال: 4512',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<int>(
                                isExpanded: true,
                                value: selectedStudent.id,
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
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() {
                                      selectedStudent = _students
                                          .firstWhere((s) => s.id == val);
                                      availableCourses = _courses
                                          .where((c) => selectedStudent
                                              .enrolledCourses
                                              .contains(c.name))
                                          .toList();
                                      if (availableCourses.isEmpty) {
                                        availableCourses =
                                            List<CourseMetadata>.from(_courses);
                                      }
                                      selectedCourse = availableCourses.first;
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                value: selectedCourse.name,
                                decoration: const InputDecoration(
                                    labelText: 'المقرر المتظلم فيه'),
                                items: availableCourses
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
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() {
                                      selectedCourse = availableCourses
                                          .firstWhere((c) => c.name == val);
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFB45309),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 15),
                              ),
                              onPressed: () {
                                final created =
                                    DatabaseService.submitGradeAppeal(
                                  receiptNumber: receiptCtrl.text,
                                  student: selectedStudent,
                                  course: selectedCourse,
                                );
                                if (created == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          '⛔ لا يمكن قبول تظلم لطالب محرر له محضر غش (م.غ) في هذا المقرر!'),
                                      backgroundColor: PremiumColors.dangerRuby,
                                    ),
                                  );
                                  return;
                                }
                                receiptCtrl.clear();
                                setModalState(() {});
                                setState(() {});
                                _triggerAutoSyncIfEnabled();
                              },
                              icon: const Icon(Icons.add_rounded, size: 18),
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
                              'لا توجد طلبات تظلم مسجلة لهذا الفصل الدراسي حالياً.',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            itemCount: appeals.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final app = appeals[i];
                              final isPending = app.status == 'PENDING';
                              final isApproved = app.status == 'APPROVED';
                              final badgeColor = isPending
                                  ? PremiumColors.goldBright
                                  : (isApproved
                                      ? PremiumColors.successEmerald
                                      : PremiumColors.dangerRuby);

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: widget.isDark
                                      ? const Color(0xFF152238)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: badgeColor.withOpacity(0.45)),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: badgeColor
                                                      .withOpacity(0.16),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'إيصال #${app.receiptNumber} • ${app.statusLabel}',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: badgeColor,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  '[${app.studentId}] ${app.studentName} — ${app.courseName}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 12.5),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'الدرجة قبل: ${app.oldTotal.toStringAsFixed(1)} (${app.oldGrade})  |  الدرجة بعد: ${app.newTotal.toStringAsFixed(1)} (${app.newGrade})',
                                            style: const TextStyle(
                                                fontSize: 11.5,
                                                color: Colors.grey),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    if (isPending && canResolve)
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                            backgroundColor:
                                                PremiumColors.csBlue),
                                        onPressed: () {
                                          _openResolveAppealDialog(app, () {
                                            setModalState(() {});
                                            setState(() =>
                                                _refreshDataFromDatabase());
                                            _triggerAutoSyncIfEnabled();
                                          });
                                        },
                                        icon: const Icon(
                                            Icons.fact_check_rounded,
                                            size: 16),
                                        label: const Text('فحص والبت',
                                            style: TextStyle(fontSize: 11.5)),
                                      ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        final html = ReportService
                                            .buildAppealResolutionMinuteHtml(
                                          appeal: app,
                                          academicYear: _academicYear,
                                          semesterName: _semesterName,
                                        );
                                        ReportService.printDocument(html);
                                      },
                                      icon: const Icon(Icons.print_rounded,
                                          size: 16),
                                      label: const Text('محضر التظلم',
                                          style: TextStyle(fontSize: 11.5)),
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
    ).whenComplete(() => receiptCtrl.dispose());
  }

  void _openResolveAppealDialog(
      GradeAppealEntry appeal, VoidCallback onResolved) {
    final cwCtrl =
        TextEditingController(text: appeal.oldCoursework.toStringAsFixed(1));
    final wrCtrl =
        TextEditingController(text: appeal.oldWritten.toStringAsFixed(1));
    final notesCtrl = TextEditingController();
    final pinCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('البت في تظلم [${appeal.studentName}] — ${appeal.courseName}'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: cwCtrl,
                      decoration: const InputDecoration(
                          labelText: 'أعمال السنة بعد المراجعة (40)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: wrCtrl,
                      decoration: const InputDecoration(
                          labelText: 'التحريري بعد المراجعة (60)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: notesCtrl,
                decoration:
                    const InputDecoration(labelText: 'تقرير لجنة الفحص'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: pinCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'الرمز التأميني لرئيس الكنترول'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              final ok = DatabaseService.resolveGradeAppeal(
                appealId: appeal.id,
                approveAdjustment: false,
                revisedCoursework40: appeal.oldCoursework,
                revisedWritten60: appeal.oldWritten,
                committeeNotes: notesCtrl.text,
                pin: pinCtrl.text,
              );
              if (ok) {
                onResolved();
                Navigator.pop(ctx);
              }
            },
            child: const Text('رفض التظلم (مطابقة)'),
          ),
          FilledButton(
            onPressed: () {
              final ok = DatabaseService.resolveGradeAppeal(
                appealId: appeal.id,
                approveAdjustment: true,
                revisedCoursework40:
                    double.tryParse(cwCtrl.text) ?? appeal.oldCoursework,
                revisedWritten60:
                    double.tryParse(wrCtrl.text) ?? appeal.oldWritten,
                committeeNotes: notesCtrl.text,
                pin: pinCtrl.text,
              );
              if (ok) {
                onResolved();
                Navigator.pop(ctx);
              }
            },
            child: const Text('قبول وتعديل الدرجة'),
          ),
        ],
      ),
    ).whenComplete(() {
      cwCtrl.dispose();
      wrCtrl.dispose();
      notesCtrl.dispose();
      pinCtrl.dispose();
    });
  }

  void _openLockResultDialog() {
    showPreLockAnomalyDialog(
      context: context,
      isDark: widget.isDark,
      onLockedSuccess: () {
        setState(() {});
        _triggerAutoSyncIfEnabled();
      },
    );
  }

  void _openUnlockResultDialog() {
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('فك تشميع النتيجة'),
        content: TextFormField(
          controller: pinCtrl,
          obscureText: true,
          decoration: const InputDecoration(
              labelText: 'الرمز التأميني لرئيس الكنترول'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (DatabaseService.unlockResult(
                actor: _settings.controlHeadName,
                pin: pinCtrl.text,
                reason: 'مراجعة واعتماد تعديلات',
              )) {
                setState(() {});
                Navigator.pop(ctx);
              }
            },
            child: const Text('فك التشميع'),
          ),
        ],
      ),
    ).whenComplete(() => pinCtrl.dispose());
  }

  void _showStudentsCensusDialog() {
    final freshCount = _filteredStudents.where((s) => s.status == 'مستجد').length;
    final retainedCount =
        _filteredStudents.where((s) => s.status != 'مستجد').length;
    final avgHours = _filteredStudents.isEmpty
        ? '0'
        : (_filteredStudents.fold<int>(
                    0, (sum, s) => sum + s.previousEarnedHours) /
                _filteredStudents.length)
            .toStringAsFixed(1);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.groups_rounded,
                color: PremiumColors.csBlue, size: 26),
            const SizedBox(width: 10),
            Text(
              'حصر وتصنيف طلاب ${_settings.levelNameAr} ($_selectedDepartmentFilter)',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        content: SizedBox(
          width: 720,
          height: 440,
          child: Column(
            children: [
              Row(
                children: [
                  ControlDialogKpiChip(
                    label: 'إجمالي المقيدين',
                    value: '${_filteredStudents.length} طالب',
                    color: PremiumColors.csBlue,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'المستجدون',
                    value: '$freshCount طالب',
                    color: PremiumColors.successEmerald,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'الباقون للإعادة',
                    value: '$retainedCount طالب',
                    color: PremiumColors.dangerRuby,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'متوسط الساعات',
                    value: '$avgHours س',
                    color: PremiumColors.goldBright,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: _filteredStudents.length,
                  separatorBuilder: (_, __) => const Divider(height: 6),
                  itemBuilder: (context, i) {
                    final st = _filteredStudents[i];
                    final sum =
                        DatabaseService.calculateStudentAcademicSummary(st);
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        backgroundColor: PremiumColors.csBlue.withOpacity(0.15),
                        child: Text('${i + 1}',
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                      title: Text('[${st.id}] ${st.name}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12.5)),
                      subtitle: Text(
                          'الشعبة: ${st.department} | الحالة: ${st.status} | مكتسب: ${sum.totalCumEarned} س'),
                      trailing: Text(
                        'CGPA: ${sum.liveCgpa.toStringAsFixed(3)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: sum.liveCgpa >= 2.0
                              ? PremiumColors.successEmerald
                              : PremiumColors.dangerRuby,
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
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.csBlue),
            onPressed: () {
              final html = ReportService.buildStudentsCensusExcelHtml(
                students: _students,
                academicYear: _academicYear,
                semesterName: _semesterName,
                department: _selectedDepartmentFilter,
              );
              ReportService.downloadDocument(
                content: html,
                fileName: 'حصر_الطلاب_$_selectedDepartmentFilter.xls',
                mimeType: 'application/vnd.ms-excel',
              );
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('تصدير كشف الحصر الشامل (Excel)'),
          ),
        ],
      ),
    );
  }

  void _showCoursesCatalogDialog() {
    final deptCourses = _selectedDepartmentFilter == 'ALL'
        ? _courses
        : _courses
            .where((c) => c.departments.contains(_selectedDepartmentFilter))
            .toList();
    final totalHours =
        deptCourses.fold<int>(0, (sum, c) => sum + c.creditHours);
    final coreCount =
        deptCourses.where((c) => !c.isGeneralRequirement).length;
    final genCount = deptCourses.where((c) => c.isGeneralRequirement).length;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.menu_book_rounded,
                color: PremiumColors.isTeal, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'دليل المقررات الشامل وكشوف قيد الطلاب ($_selectedDepartmentFilter)',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 780,
          height: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ControlDialogKpiChip(
                    label: 'إجمالي المقررات',
                    value: '${deptCourses.length} مقرر',
                    color: PremiumColors.isTeal,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'الساعات المعتمدة',
                    value: '$totalHours ساعة',
                    color: PremiumColors.csBlue,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'تخصصية / اختيارية',
                    value: '$coreCount مقرر',
                    color: PremiumColors.goldBright,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'متطلبات عامة',
                    value: '$genCount مقرر',
                    color: Colors.blueGrey,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: deptCourses.length,
                  separatorBuilder: (_, __) => const Divider(height: 6),
                  itemBuilder: (context, i) {
                    final c = deptCourses[i];
                    final enrCount = _students
                        .where((s) => s.enrolledCourses.contains(c.name))
                        .length;
                    return ListTile(
                      dense: true,
                      leading: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: PremiumColors.isTeal.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(c.code,
                            style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 11.5,
                                color: PremiumColors.isTeal)),
                      ),
                      title: Text(c.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12.5)),
                      subtitle: Text(
                          'دكتور المادة: ${c.instructor} | الساعات: ${c.creditHours} س | الشعب: ${c.departments.join("+")}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('$enrCount طالب',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: PremiumColors.goldBright)),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'تنزيل شيت طلاب هذا المقرر فقط',
                            icon: const Icon(Icons.download_for_offline_rounded,
                                color: PremiumColors.isTeal),
                            onPressed: () {
                              final html =
                                  ReportService.buildSingleCourseRosterExcel(
                                course: c,
                                allStudents: _students,
                                academicYear: _academicYear,
                                semesterName: _semesterName,
                              );
                              ReportService.downloadDocument(
                                content: html,
                                fileName: 'كشف_طلاب_${c.code}.xls',
                                mimeType: 'application/vnd.ms-excel',
                              );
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
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.isTeal),
            onPressed: () {
              final safeYear = _academicYear.replaceAll('/', '_');
              final html = ReportService.buildCoursesCatalogExcelHtml(
                courses: _courses,
                students: _students,
                academicYear: _academicYear,
                semesterName: _semesterName,
                department: _selectedDepartmentFilter,
              );
              ReportService.downloadDocument(
                content: html,
                fileName:
                    'دليل_المقررات_الشامل_وشيتات_الطلاب${_selectedDepartmentFilter}_$safeYear.xls',
                mimeType: 'application/vnd.ms-excel',
              );
            },
            icon: const Icon(Icons.table_view_rounded),
            label: const Text(
                'تصدير دليل المقررات الشامل وشيتات الطلاب (Excel متعدد الشيتات)'),
          ),
        ],
      ),
    );
  }

  void _showCgpaAnalyticsDialog() {
    final cgpas = _filteredStudents
        .map((s) => DatabaseService.calculateStudentAcademicSummary(s).liveCgpa)
        .toList()
      ..sort((a, b) => b.compareTo(a));

    final total = cgpas.length;
    final avg =
        total > 0 ? cgpas.reduce((a, b) => a + b) / total : 0.0;
    final maxGpa = total > 0 ? cgpas.first : 0.0;
    final minGpa = total > 0 ? cgpas.last : 0.0;

    final c1 = cgpas.where((g) => g >= 3.4).length;
    final c2 = cgpas.where((g) => g >= 3.0 && g < 3.4).length;
    final c3 = cgpas.where((g) => g >= 2.4 && g < 3.0).length;
    final c4 = cgpas.where((g) => g >= 2.0 && g < 2.4).length;
    final c5 = cgpas.where((g) => g < 2.0).length;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.analytics_rounded,
                color: PremiumColors.goldBright, size: 26),
            SizedBox(width: 10),
            Text('التحليل الإحصائي والبياني للمعدلات التراكمية (CGPA)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: 720,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ControlDialogKpiChip(
                      label: 'متوسط المعدل العام',
                      value: avg.toStringAsFixed(3),
                      color: PremiumColors.goldBright,
                    ),
                    const SizedBox(width: 8),
                    ControlDialogKpiChip(
                      label: 'أعلى معدل مسجل',
                      value: maxGpa.toStringAsFixed(3),
                      color: PremiumColors.successEmerald,
                    ),
                    const SizedBox(width: 8),
                    ControlDialogKpiChip(
                      label: 'أدنى معدل مسجل',
                      value: minGpa.toStringAsFixed(3),
                      color: PremiumColors.dangerRuby,
                    ),
                    const SizedBox(width: 8),
                    ControlDialogKpiChip(
                      label: 'الوضع الآمن (≥ 2.0)',
                      value: '${total - c5} / $total',
                      color: PremiumColors.csBlue,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('التوزيع التكراري لشرائح التقديرات:',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 8),
                ControlChartBarRow(
                  label: 'ممتاز (3.40 - 4.00)',
                  count: c1,
                  total: total,
                  color: PremiumColors.successEmerald,
                ),
                ControlChartBarRow(
                  label: 'جيد جداً (3.00 - 3.39)',
                  count: c2,
                  total: total,
                  color: PremiumColors.csBlue,
                ),
                ControlChartBarRow(
                  label: 'جيد (2.40 - 2.99)',
                  count: c3,
                  total: total,
                  color: PremiumColors.isTeal,
                ),
                ControlChartBarRow(
                  label: 'مقبول (2.00 - 2.39)',
                  count: c4,
                  total: total,
                  color: PremiumColors.goldBright,
                ),
                ControlChartBarRow(
                  label: 'إنذار أكاديمي (< 2.00)',
                  count: c5,
                  total: total,
                  color: PremiumColors.dangerRuby,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.academicGold),
            onPressed: () {
              final html = ReportService.buildCgpaAnalyticsExcelHtml(
                students: _students,
                academicYear: _academicYear,
                semesterName: _semesterName,
                department: _selectedDepartmentFilter,
              );
              ReportService.downloadDocument(
                content: html,
                fileName: 'تحليل_المعدلات_CGPA_$_selectedDepartmentFilter.xls',
                mimeType: 'application/vnd.ms-excel',
              );
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('تصدير التحليل البياني (Excel)'),
          ),
        ],
      ),
    );
  }

  void _showAcademicStatusDialog() {
    final freshCount = _filteredStudents.where((s) => s.status == 'مستجد').length;
    final retainedCount =
        _filteredStudents.where((s) => s.status != 'مستجد').length;
    final atRisk = DatabaseService.getProbationAndAtRiskStudents(
        department: _selectedDepartmentFilter);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.verified_user_rounded,
                color: PremiumColors.successEmerald, size: 26),
            SizedBox(width: 10),
            Text('متابعة حالة القيد والإنذارات الأكاديمية',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: 720,
          height: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ControlDialogKpiChip(
                    label: 'المستجدون',
                    value: '$freshCount طالب',
                    color: PremiumColors.successEmerald,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'الباقون للإعادة',
                    value: '$retainedCount طالب',
                    color: PremiumColors.itAmber,
                  ),
                  const SizedBox(width: 8),
                  ControlDialogKpiChip(
                    label: 'حالات المتابعة والإنذار',
                    value: '${atRisk.length} طالب',
                    color: PremiumColors.dangerRuby,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: atRisk.isEmpty
                    ? const Center(
                        child: Text(
                            'جميع الطلاب في الشعبة المختارة بوضع أكاديمي منتظم.'))
                    : ListView.separated(
                        itemCount: atRisk.length,
                        separatorBuilder: (_, __) => const Divider(height: 6),
                        itemBuilder: (context, i) {
                          final item = atRisk[i];
                          return ListTile(
                            dense: true,
                            title: Text(
                                '[${item.student.id}] ${item.student.name} (${item.student.department})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5)),
                            subtitle: Text(
                              '${item.riskLevel}${item.failedCourses.isNotEmpty ? " • مواد الرسوب: ${item.failedCourses.join("، ")}" : ""}',
                              style: const TextStyle(
                                  fontSize: 11, color: PremiumColors.dangerRuby),
                            ),
                            trailing: Text(
                              'CGPA: ${item.liveCgpa.toStringAsFixed(3)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: PremiumColors.dangerRuby),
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
              final html = ReportService.buildProbationFollowUpExcelHtml(
                academicYear: _academicYear,
                semesterName: _semesterName,
                department: _selectedDepartmentFilter,
              );
              ReportService.downloadDocument(
                content: html,
                fileName: 'كشف_الارشاد_الاكاديمي_والمتعثرين.xls',
                mimeType: 'application/vnd.ms-excel',
              );
            },
            icon: const Icon(Icons.support_agent_rounded),
            label: const Text('كشف الإرشاد الأكاديمي (Excel)'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: PremiumColors.successEmerald),
            onPressed: () {
              final html = ReportService.buildAcademicStatusExcelHtml(
                students: _students,
                academicYear: _academicYear,
                semesterName: _semesterName,
                department: _selectedDepartmentFilter,
              );
              ReportService.downloadDocument(
                content: html,
                fileName:
                    'تقرير_حالة_القيد_والانذارات_$_selectedDepartmentFilter.xls',
                mimeType: 'application/vnd.ms-excel',
              );
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('تقرير حالة القيد (Excel)'),
          ),
        ],
      ),
    );
  }
}