// lib/services/database_service.dart
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/control_models.dart';
import '../data/seed_level3_data.dart';
import 'storage_helper.dart';
import 'file_download_helper.dart';
import 'supabase_service.dart';

typedef StudentAcademicSummary = ({
  double semGpa,
  int semEarnedHours,
  int semRegisteredHours,
  double liveCgpa,
  int totalCumEarned,
  int failedCoursesCount,
  String standingLabel,
});

/// خوارزمية التشفير القياسية SHA-256 بدون اعتماديات خارجية لتأمين الرموز السرية
class _Sha256Helper {
  static const List<int> _k = [
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2
  ];

  static int _rotr(int x, int n) =>
      ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

  static String hash(String input) {
    final msgBytes = utf8.encode(input);
    final bitLen = msgBytes.length * 8;

    final padLen = ((msgBytes.length + 8) ~/ 64 + 1) * 64;
    final padded = Uint8List(padLen);
    padded.setRange(0, msgBytes.length, msgBytes);
    padded[msgBytes.length] = 0x80;

    final bd = ByteData.sublistView(padded);
    bd.setUint32(padLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.big);
    bd.setUint32(padLen - 4, bitLen & 0xffffffff, Endian.big);

    final h = <int>[
      0x6a09e667,
      0xbb67ae85,
      0x3c6ef372,
      0xa54ff53a,
      0x510e527f,
      0x9b05688c,
      0x1f83d9ab,
      0x5be0cd19
    ];

    final w = Uint32List(64);
    for (int offset = 0; offset < padLen; offset += 64) {
      for (int i = 0; i < 16; i++) {
        w[i] = bd.getUint32(offset + i * 4, Endian.big);
      }
      for (int i = 16; i < 64; i++) {
        final s0 =
            _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 =
            _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h[0], b = h[1], c = h[2], d = h[3];
      int e = h[4], f = h[5], g = h[6], hh = h[7];

      for (int i = 0; i < 64; i++) {
        final S1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (hh + S1 + ch + _k[i] + w[i]) & 0xffffffff;
        final S0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (S0 + maj) & 0xffffffff;

        hh = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
      h[5] = (h[5] + f) & 0xffffffff;
      h[6] = (h[6] + g) & 0xffffffff;
      h[7] = (h[7] + hh) & 0xffffffff;
    }

    return h
        .map((v) => (v & 0xffffffff).toRadixString(16).padLeft(8, '0'))
        .join();
  }
}

class DatabaseService {
  static const String _profilesIndexKey = 'arish_control_profiles_index_v1';
  static const String _activeProfileIdKey =
      'arish_control_active_profile_id_v1';

  static List<ControlProfile> _profiles = [];
  static ControlProfile? _activeProfile;
  static ControlRole _activeRole = ControlRole.head;
  static String _storageKey = 'arish_control_db_state';

  static InstitutionSettings _settings = InstitutionSettings.defaultSettings();
  static List<CourseMetadata> _courses = [];
  static List<StudentRecord> _students = [];
  static Map<String, Map<int, GradeEntry>> _gradesMap = {};
  static List<GradeAppealEntry> _appeals = [];
  static List<AcademicArchiveSnapshot> _archives = [];
  static Set<String> _deletedArchiveIds = {};

  /// ذاكرة التخزين المؤقتة لمعدلات الطلاب لتسريع الأداء ومنع إعادة الحساب المتكرر
  static final Map<int, StudentAcademicSummary> _summaryCache = {};

  static String _academicYear = '2026/2027';
  static String _semesterName = 'الفصل الدراسي الأول (الخريف)';

  static bool _isResultLocked = false;
  static String? _lockedAt;
  static String? _lockedBy;
  static String? _lockReason;
  static List<AuditLogEntry> _auditLogs = [];

  // ==================== Getters ====================
  static String get academicYear => _academicYear;
  static String get semesterName => _semesterName;
  static InstitutionSettings get settings => _settings;
  static List<ControlProfile> getControlProfiles() =>
      List.unmodifiable(_profiles);
  static ControlProfile? get activeProfile => _activeProfile;
  static ControlRole get activeRole => _activeRole;
  static bool get isResultLocked => _isResultLocked;
  static String? get lockedAt => _lockedAt;
  static String? get lockedBy => _lockedBy;
  static String? get lockReason => _lockReason;

  static void invalidateSummaryCache([int? studentId]) {
    if (studentId != null) {
      _summaryCache.remove(studentId);
    } else {
      _summaryCache.clear();
    }
  }

  static String hashPinSha256(String rawPin) =>
      _Sha256Helper.hash(rawPin.trim());

  static bool _matchesStoredPin(String inputPin, String storedPin) {
    final cleanInput = inputPin.trim();
    final cleanStored = storedPin.trim();
    if (cleanInput.isEmpty || cleanStored.isEmpty) return false;
    // دعم الرموز المشفرة بـ SHA-256 (64 خانة) والرموز الأولية قبل التعديل
    if (cleanStored.length == 64 &&
        RegExp(r'^[0-9a-f]{64}$').hasMatch(cleanStored)) {
      return _Sha256Helper.hash(cleanInput) == cleanStored;
    }
    return cleanInput == cleanStored;
  }

  static int get activeMercyGrantsCount {
    int count = 0;
    _gradesMap.forEach((_, grades) {
      grades.forEach((_, g) {
        if (g.hasGraceMarks || g.writtenGraceApplied) count++;
      });
    });
    return count;
  }

  // ==================== التهيئة وإدارة الكنترولات ====================
  static Future<void> initializeDatabase() async {
    _summaryCache.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawIndex =
          prefs.getString(_profilesIndexKey) ?? retrieveData(_profilesIndexKey);

      if (rawIndex != null && rawIndex.isNotEmpty) {
        final decoded = jsonDecode(rawIndex);
        if (decoded is List) {
          _profiles = decoded
              .map((e) =>
                  ControlProfile.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      }
    } catch (_) {}

    if (_profiles.isEmpty) {
      _profiles = [
        ControlProfile(
          id: 'level_3_default',
          title: 'كنترول الفرقة الثالثة',
          levelName: 'الفرقة الثالثة',
          levelNumber: 3,
          username: 'admin',
          pin: '2026',
          storageKey: 'arish_control_db_state',
          createdAt: '2026/01/01',
          useSeedData: true,
        ),
        ControlProfile(
          id: 'level_1_default',
          title: 'كنترول الفرقة الأولى',
          levelName: 'الفرقة الأولى',
          levelNumber: 1,
          username: 'level1',
          pin: '2026',
          storageKey: 'arish_control_db_level_1',
          createdAt: '2026/01/01',
          useSeedData: false,
        ),
        ControlProfile(
          id: 'level_2_default',
          title: 'كنترول الفرقة الثانية',
          levelName: 'الفرقة الثانية',
          levelNumber: 2,
          username: 'level2',
          pin: '2026',
          storageKey: 'arish_control_db_level_2',
          createdAt: '2026/01/01',
          useSeedData: false,
        ),
        ControlProfile(
          id: 'level_4_default',
          title: 'كنترول الفرقة الرابعة',
          levelName: 'الفرقة الرابعة',
          levelNumber: 4,
          username: 'level4',
          pin: '2026',
          storageKey: 'arish_control_db_level_4',
          createdAt: '2026/01/01',
          useSeedData: false,
        ),
      ];
      await _saveProfilesIndex();
    } else if (_deduplicateProfiles()) {
      await _saveProfilesIndex();
    }

    _activeProfile = _profiles.first;
    await _loadProfileStorage(_activeProfile!);
  }

  static bool _deduplicateProfiles() {
    final int beforeCount = _profiles.length;
    final Map<String, ControlProfile> uniqueByKey = {};

    for (final p in _profiles) {
      final key = p.storageKey.trim().isNotEmpty ? p.storageKey.trim() : p.id;
      if (!uniqueByKey.containsKey(key)) {
        uniqueByKey[key] = p;
      } else {
        final existing = uniqueByKey[key]!;
        if (!existing.id.endsWith('_default') && p.id.endsWith('_default')) {
          uniqueByKey[key] = p;
        }
      }
    }

    _profiles = uniqueByKey.values.toList();
    return _profiles.length != beforeCount;
  }

  static Future<void> _saveProfilesIndex() async {
    try {
      final encoded = jsonEncode(_profiles.map((p) => p.toJson()).toList());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profilesIndexKey, encoded);
      persistData(_profilesIndexKey, encoded);
    } catch (_) {}
  }

  static Future<void> importCloudProfiles(
      List<ControlProfile> cloudProfiles) async {
    bool changed = false;
    for (final cp in cloudProfiles) {
      if (cp.id.isEmpty) continue;
      final sameIdIdx = _profiles.indexWhere((p) => p.id == cp.id);
      final sameStorageIdx = cp.storageKey.trim().isNotEmpty
          ? _profiles.indexWhere((p) => p.storageKey == cp.storageKey)
          : -1;

      if (sameIdIdx == -1 && sameStorageIdx == -1) {
        _profiles.add(cp);
        changed = true;
      }
    }
    if (_deduplicateProfiles()) {
      changed = true;
    }
    if (changed) {
      await _saveProfilesIndex();
    }
  }

  static Future<bool> loginToControl({
    required String profileId,
    required String username,
    required String pin,
    ControlRole role = ControlRole.head,
  }) async {
    final idx = _profiles.indexWhere((p) => p.id == profileId);
    if (idx == -1) return false;
    final profile = _profiles[idx];

    final cleanUser = username.trim().toLowerCase();
    final cleanPin = pin.trim();

    bool valid = false;
    switch (role) {
      case ControlRole.head:
        valid = profile.username.trim().toLowerCase() == cleanUser &&
            _matchesStoredPin(cleanPin, profile.pin);
        break;
      case ControlRole.operator:
        valid = profile.operatorUsername.trim().toLowerCase() == cleanUser &&
            _matchesStoredPin(cleanPin, profile.operatorPin);
        break;
      case ControlRole.auditor:
        valid = profile.auditorUsername.trim().toLowerCase() == cleanUser &&
            _matchesStoredPin(cleanPin, profile.auditorPin);
        break;
    }

    if (!valid) return false;

    _activeProfile = profile;
    _activeRole = role;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activeProfileIdKey, profile.id);
    } catch (_) {}

    await _loadProfileStorage(profile);

    if (SupabaseService.isConnected && SupabaseService.autoSyncEnabled) {
      await SupabaseService.pullActiveControlState();
    }

    logAudit(
      action: '🔑 تسجيل دخول (${role.shortBadge})',
      details:
          'تم الدخول إلى [${profile.title}] (${_settings.levelNameAr}) بصفة: ${role.arabicTitle} | المستخدم: $username',
      actor: '$username (${role.code})',
    );
    return true;
  }

  /// التحقق من الرمز التأميني عند القفل التلقائي أو التشميع أو التظلمات (بدون تجاوز ثابت)
  static bool verifyActiveUserPin(String pin) {
    if (_activeProfile == null) return false;
    switch (_activeRole) {
      case ControlRole.head:
        return _matchesStoredPin(pin, _activeProfile!.pin);
      case ControlRole.operator:
        return _matchesStoredPin(pin, _activeProfile!.operatorPin) ||
            _matchesStoredPin(pin, _activeProfile!.pin);
      case ControlRole.auditor:
        return _matchesStoredPin(pin, _activeProfile!.auditorPin) ||
            _matchesStoredPin(pin, _activeProfile!.pin);
    }
  }

  static Future<ControlProfile> createNewControlProfile({
    required String title,
    required String levelName,
    required int levelNumber,
    required bool hasSpecialization,
    required String username,
    required String pin,
  }) async {
    final now = DateTime.now();
    final id = 'ctrl_${now.millisecondsSinceEpoch}';
    final storageKey = 'arish_control_db_$id';
    final dateStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';

    final profile = ControlProfile(
      id: id,
      title: title,
      levelName: levelName,
      levelNumber: levelNumber,
      username: username,
      pin: hashPinSha256(pin),
      storageKey: storageKey,
      createdAt: dateStr,
      useSeedData: false,
    );

    _profiles.add(profile);
    await _saveProfilesIndex();

    final initSettings = InstitutionSettings.defaultSettings(
      levelNameAr: levelName,
      levelNumber: levelNumber,
      hasSpecialization: hasSpecialization,
    );
    final initPayload = {
      'academicYear': _academicYear,
      'semesterName': _semesterName,
      'settings': initSettings.toJson(),
      'students': [],
      'courses': [],
      'grades': {},
      'auditLogs': [],
      'appeals': [],
    };
    final jsonStr = jsonEncode(initPayload);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonStr);
    } catch (_) {}
    persistData(storageKey, jsonStr);

    if (SupabaseService.isConnected) {
      await SupabaseService.syncControlProfiles();
    }

    return profile;
  }

  static Future<void> updateActiveProfileCredentials({
    required String newTitle,
    required String newUsername,
    required String newPin,
    String? newOperatorUser,
    String? newOperatorPin,
    String? newAuditorUser,
    String? newAuditorPin,
  }) async {
    if (_activeProfile == null || _activeRole != ControlRole.head) return;
    _activeProfile!.title = newTitle.trim();
    _activeProfile!.username = newUsername.trim();
    if (newPin.trim().isNotEmpty &&
        newPin.trim() != _activeProfile!.pin.trim()) {
      _activeProfile!.pin = hashPinSha256(newPin.trim());
    }
    if (newOperatorUser != null && newOperatorUser.trim().isNotEmpty) {
      _activeProfile!.operatorUsername = newOperatorUser.trim();
    }
    if (newOperatorPin != null &&
        newOperatorPin.trim().isNotEmpty &&
        newOperatorPin.trim() != _activeProfile!.operatorPin.trim()) {
      _activeProfile!.operatorPin = hashPinSha256(newOperatorPin.trim());
    }
    if (newAuditorUser != null && newAuditorUser.trim().isNotEmpty) {
      _activeProfile!.auditorUsername = newAuditorUser.trim();
    }
    if (newAuditorPin != null &&
        newAuditorPin.trim().isNotEmpty &&
        newAuditorPin.trim() != _activeProfile!.auditorPin.trim()) {
      _activeProfile!.auditorPin = hashPinSha256(newAuditorPin.trim());
    }

    final idx = _profiles.indexWhere((p) => p.id == _activeProfile!.id);
    if (idx != -1) {
      _profiles[idx] = _activeProfile!;
    }
    await _saveProfilesIndex();

    if (SupabaseService.isConnected) {
      await SupabaseService.syncControlProfiles();
    }

    logAudit(
      action: '🔐 تحديث بيانات الدخول وتشفير الرموز (SHA-256)',
      details:
          'تم تحديث بيانات حساب الكنترول [${_activeProfile!.title}] وتأمين كلمات المرور بتشفير SHA-256.',
    );
  }

  static Future<void> _loadProfileStorage(ControlProfile profile) async {
    _storageKey = profile.storageKey;
    _isResultLocked = false;
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;
    _auditLogs = [];
    _appeals = [];
    _archives = [];
    _deletedArchiveIds = {};
    _summaryCache.clear();

    String? raw;
    try {
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(_storageKey);
    } catch (_) {}
    raw ??= retrieveData(_storageKey);

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _applyPayloadMap(Map<String, dynamic>.from(decoded));
          return;
        }
      } catch (_) {}
    }

    _settings = InstitutionSettings.defaultSettings(
      levelNameAr: profile.levelName,
      levelNumber: profile.levelNumber,
      hasSpecialization: profile.levelNumber >= 3,
    );

    if (profile.useSeedData) {
      _courses = List<CourseMetadata>.from(SeedLevel3Data.initialCourses);
      _students = List<StudentRecord>.from(SeedLevel3Data.initialStudents);
    } else {
      _courses = [];
      _students = [];
    }
    _gradesMap = {};
    _autoSave();
  }

  static void _applyPayloadMap(Map<String, dynamic> data) {
    _summaryCache.clear();
    _academicYear = data['academicYear']?.toString() ?? '2026/2027';
    _semesterName =
        data['semesterName']?.toString() ?? 'الفصل الدراسي الأول (الخريف)';
    _isResultLocked = data['isResultLocked'] == true;
    _lockedAt = data['lockedAt']?.toString();
    _lockedBy = data['lockedBy']?.toString();
    _lockReason = data['lockReason']?.toString();

    if (data['settings'] is Map) {
      _settings = InstitutionSettings.fromJson(
          Map<String, dynamic>.from(data['settings'] as Map));
      GradeEntry.configureAcademicRules(_settings);
    }

    if (data['activeProfile'] is Map && _activeProfile != null) {
      final pMap = Map<String, dynamic>.from(data['activeProfile'] as Map);
      if (pMap['title'] != null && pMap['title'].toString().trim().isNotEmpty) {
        _activeProfile!.title = pMap['title'].toString().trim();
      }
      if (pMap['levelName'] != null) {
        _activeProfile!.levelName = pMap['levelName'].toString();
      }
      if (pMap['username'] != null &&
          pMap['username'].toString().trim().isNotEmpty) {
        _activeProfile!.username = pMap['username'].toString().trim();
      }
      if (pMap['pin'] != null && pMap['pin'].toString().trim().isNotEmpty) {
        _activeProfile!.pin = pMap['pin'].toString().trim();
      }
      if (pMap['operatorUsername'] != null &&
          pMap['operatorUsername'].toString().trim().isNotEmpty) {
        _activeProfile!.operatorUsername =
            pMap['operatorUsername'].toString().trim();
      }
      if (pMap['operatorPin'] != null &&
          pMap['operatorPin'].toString().trim().isNotEmpty) {
        _activeProfile!.operatorPin = pMap['operatorPin'].toString().trim();
      }
      if (pMap['auditorUsername'] != null &&
          pMap['auditorUsername'].toString().trim().isNotEmpty) {
        _activeProfile!.auditorUsername =
            pMap['auditorUsername'].toString().trim();
      }
      if (pMap['auditorPin'] != null &&
          pMap['auditorPin'].toString().trim().isNotEmpty) {
        _activeProfile!.auditorPin = pMap['auditorPin'].toString().trim();
      }
      final idx = _profiles.indexWhere((p) => p.id == _activeProfile!.id);
      if (idx != -1) {
        _profiles[idx] = _activeProfile!;
      }
      _saveProfilesIndex();
    }

    if (data['controlProfiles'] is List) {
      final restoredProfiles = (data['controlProfiles'] as List)
          .whereType<Map>()
          .map((e) => ControlProfile.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (restoredProfiles.isNotEmpty) {
        importCloudProfiles(restoredProfiles);
      }
    }

    if (data['auditLogs'] is List) {
      _auditLogs = (data['auditLogs'] as List)
          .map((e) =>
              AuditLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } else {
      _auditLogs = [];
    }

    if (data['appeals'] is List) {
      if (data['deletedArchiveIds'] is List) {
        _deletedArchiveIds = (data['deletedArchiveIds'] as List)
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toSet();
      }

      if (data['archives'] is List) {
        _archives = (data['archives'] as List)
            .map((e) => AcademicArchiveSnapshot.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .where((a) => !_deletedArchiveIds.contains(a.id))
            .toList();
      }

      if (data['courses'] is List) {
        _courses = (data['courses'] as List)
            .map((e) =>
                CourseMetadata.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else {
        _courses = [];
      }

      if (data['students'] is List) {
        _students = (data['students'] as List)
            .map((e) =>
                StudentRecord.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else {
        _students = [];
      }

      _gradesMap = {};
      if (data['grades'] is Map) {
        (data['grades'] as Map).forEach((courseName, studentGradesMap) {
          if (studentGradesMap is Map) {
            final Map<int, GradeEntry> parsedCourseGrades = {};
            studentGradesMap.forEach((sidKey, gVal) {
              final sid = int.tryParse(sidKey.toString());
              if (sid != null && gVal is Map) {
                parsedCourseGrades[sid] =
                    GradeEntry.fromJson(Map<String, dynamic>.from(gVal));
              }
            });
            _gradesMap[courseName.toString()] = parsedCourseGrades;
          }
        });
      }
    }
  }

  static Future<void> applyRemoteStateFromCloud(
      Map<String, dynamic> payload) async {
    _applyPayloadMap(payload);
    final jsonStr =
        jsonEncode(buildExportPayloadMap(_academicYear, _semesterName));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonStr);
    } catch (_) {}
    persistData(_storageKey, jsonStr);
  }

  // ==================== قراءة البيانات (Getters) ====================
  static List<CourseMetadata> getCourses() => List.unmodifiable(_courses);

  static List<StudentRecord> getStudents({String department = 'ALL'}) {
    if (department == 'ALL' || !_settings.hasSpecialization) {
      return List.unmodifiable(_students);
    }
    return _students.where((s) => s.department == department).toList();
  }

  static Map<String, Map<int, GradeEntry>> getAllGradesMap() => _gradesMap;

  static Map<int, GradeEntry> getGradesForCourse(String courseName) {
    return _gradesMap.putIfAbsent(courseName, () => {});
  }

  static List<AuditLogEntry> getAuditLogs() => List.unmodifiable(_auditLogs);

  static List<GradeAppealEntry> getAppeals() => List.unmodifiable(_appeals);

  static List<AcademicArchiveSnapshot> getArchives() =>
      List.unmodifiable(_archives);

  // ==================== الأرشيف السنوي المقفل ====================
  static AcademicArchiveSnapshot? archiveCurrentTermSnapshot({
    required String archiveTitle,
    required String actor,
  }) {
    if (!_activeRole.canLockOrUnlock) return null;

    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final archiver =
        actor.trim().isEmpty ? _settings.controlHeadName : actor.trim();

    final rawPayload = buildExportPayloadMap(_academicYear, _semesterName);
    rawPayload.remove('archives');
    rawPayload['isResultLocked'] = true;
    final deepClonedPayload =
        Map<String, dynamic>.from(jsonDecode(jsonEncode(rawPayload)) as Map);

    final finalTitle = archiveTitle.trim().isEmpty
        ? 'أرشيف $_academicYear — $_semesterName (${_settings.levelNameAr})'
        : archiveTitle.trim();

    final snapshot = AcademicArchiveSnapshot(
      id: 'arch_${now.millisecondsSinceEpoch}',
      archiveTitle: finalTitle,
      academicYear: _academicYear,
      semesterName: _semesterName,
      levelNameAr: _settings.levelNameAr,
      archivedAt: timeStr,
      archivedBy: archiver,
      studentsCount: _students.length,
      coursesCount: _courses.length,
      payload: deepClonedPayload,
    );

    _archives.insert(0, snapshot);
    logAudit(
      action: '🗄️ أرشفة عام/فصل دراسي مقفل',
      details:
          'تم حفظ نسخة تاريخية مقفلة للقراءة فقط: [$finalTitle] (${_students.length} طالب، ${_courses.length} مقرر) بواسطة [$archiver]',
      actor: archiver,
    );
    _autoSave();
    return snapshot;
  }

  static bool deleteArchiveSnapshot({
    required String archiveId,
    required String pin,
    String? fallbackTitle,
    String? fallbackArchivedAt,
  }) {
    if (!_activeRole.canLockOrUnlock || !_verifySecurityPin(pin)) {
      return false;
    }
    final before = _archives.length;
    _archives.removeWhere((a) {
      if (archiveId.isNotEmpty && a.id == archiveId) return true;
      if (fallbackTitle != null &&
          fallbackArchivedAt != null &&
          a.archiveTitle == fallbackTitle &&
          a.archivedAt == fallbackArchivedAt) {
        return true;
      }
      return false;
    });
    if (_archives.length < before) {
      if (archiveId.isNotEmpty) {
        _deletedArchiveIds.add(archiveId);
      }
      logAudit(
        action: '🗑️ حذف سجل من الأرشيف',
        details:
            'تم حذف سجل أرشيفي [${fallbackTitle ?? archiveId}] نهائياً بتصريح رئيس الكنترول.',
      );
      _autoSave();
      if (SupabaseService.isConnected) {
        SupabaseService.pushActiveControlState();
      }
      return true;
    }
    return false;
  }

  /// استعادة سجل من الأرشيف ليصبح الفصل النشط الحالي
  static bool restoreFromArchiveSnapshot(AcademicArchiveSnapshot snapshot) {
    if (!_activeRole.canEditStructure) return false;
    final cloned = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(snapshot.payload)) as Map);
    cloned['isResultLocked'] = false;
    cloned['lockedAt'] = null;
    cloned['lockedBy'] = null;
    cloned['lockReason'] = null;
    _applyPayloadMap(cloned);
    logAudit(
      action: '♻️ استرجاع فصل من الأرشيف',
      details:
          'تمت استعادة [${snapshot.archiveTitle}] (${_students.length} طالب، ${_courses.length} مقرر) للعرض والمراجعة.',
    );
    _autoSave();
    return true;
  }

  // ==================== تحديث إعدادات المؤسسة ====================
  static Future<void> updateInstitutionSettings(
      InstitutionSettings newSettings) async {
    if (!_activeRole.canEditStructure) return;
    _settings = newSettings;
    GradeEntry.configureAcademicRules(_settings);
    _summaryCache.clear();
    if (_activeProfile != null) {
      _activeProfile!.levelName = newSettings.levelNameAr;
      _activeProfile!.levelNumber = newSettings.levelNumber;
      await _saveProfilesIndex();
    }
    logAudit(
      action: '🏛️ تحديث إعدادات المؤسسة والهيكل',
      details:
          'تم تحديث هوية [${newSettings.universityNameAr} - ${newSettings.facultyNameAr}] والفرقة [${newSettings.levelNameAr}]',
    );
    _autoSave();
  }

  /// تحديث توزيع وأسماء وسعات اللجان الامتحانية (كل لجنة بسعة واسم ومقر مستقل)
  static Future<void> updateExamHalls(List<ExamHallConfig> halls) async {
    if (_isResultLocked || halls.isEmpty) return;
    _settings.examHalls = halls;
    logAudit(
      action: '🏫 تحديث توزيع اللجان الامتحانية',
      details:
          'تم تحديث توزيع (${halls.length}) لجنة بسعات مخصصة: ${halls.map((h) => "${h.name} (${h.capacity})").join(" | ")}',
    );
    _autoSave();
  }

  // ==================== محرك حساب المعدل الفصلي والتراكمي الحي (Memoized O(1)) ====================
  static StudentAcademicSummary calculateStudentAcademicSummary(
      StudentRecord student) {
    final cached = _summaryCache[student.id];
    if (cached != null) {
      return cached;
    }

    int semRegHours = 0;
    int semEarnedHours = 0;
    int gpaWeightHours = 0;
    double semQualityPoints = 0.0;
    int failedCoursesCount = 0;
    int incompleteCount = 0;

    for (final cName in student.enrolledCourses) {
      if (_courses.isEmpty) continue;
      final course = _courses.firstWhere(
        (c) => c.name == cName,
        orElse: () => _courses.first,
      );
      semRegHours += course.creditHours;

      final g = _gradesMap[cName]?[student.id];
      if (g != null && (g.written60 != null || g.hasSpecialStatus)) {
        // استبعاد مقررات غير مكتمل (IC) والانسحاب الرسمي (W) من مقام المعدل
        if (g.isExemptFromGpa) {
          if (g.isIncomplete) incompleteCount++;
          continue;
        }

        final isGeneral =
            course.isGeneralRequirement || course.courseType == 'GENERAL';
        if (isGeneral) {
          if (!g.hasSpecialStatus &&
              g.total100 >= _settings.minCoursePassTotal &&
              g.passedWrittenThreshold) {
            semEarnedHours += course.creditHours;
          } else {
            failedCoursesCount++;
          }
        } else {
          gpaWeightHours += course.creditHours;
          semQualityPoints += (g.gradePoints * course.creditHours);
          if (g.gradePoints > 0) {
            semEarnedHours += course.creditHours;
          } else {
            failedCoursesCount++;
          }
        }
      }
    }

    final semGpa =
        gpaWeightHours > 0 ? (semQualityPoints / gpaWeightHours) : 0.0;

    final prevPoints = student.previousEarnedHours * student.previousCgpa;
    final totalGpaDenominator = student.previousEarnedHours + gpaWeightHours;
    final liveCgpa = totalGpaDenominator > 0
        ? ((prevPoints + semQualityPoints) / totalGpaDenominator)
        : student.previousCgpa;
    final totalCumEarned = student.previousEarnedHours + semEarnedHours;

    String standing = 'منتظم (Good Standing)';
    if (totalCumEarned > 0 && liveCgpa < _settings.probationCgpaThreshold) {
      standing =
          'إنذار أكاديمي (CGPA < ${_settings.probationCgpaThreshold.toStringAsFixed(2)})';
    } else if (failedCoursesCount > 0) {
      standing = 'منقول بمواد ($failedCoursesCount)';
    } else if (incompleteCount > 0) {
      standing = 'مؤجل / غير مكتمل ($incompleteCount IC)';
    } else if (liveCgpa >= 3.4) {
      standing = 'ممتاز مع مرتبة الشرف';
    } else if (liveCgpa >= _settings.honorCgpaThreshold) {
      standing = 'جيد جداً (لائحة الشرف)';
    }

    final summary = (
      semGpa: semGpa,
      semEarnedHours: semEarnedHours,
      semRegisteredHours:
          semRegHours > 0 ? semRegHours : student.registeredHours,
      liveCgpa: liveCgpa,
      totalCumEarned: totalCumEarned,
      failedCoursesCount: failedCoursesCount,
      standingLabel: standing,
    );

    _summaryCache[student.id] = summary;
    return summary;
  }

  // ==================== الفاحص الذكي قبل التشميع (Pre-Lock Anomaly Detector) ====================
  static List<PreLockAnomaly> runPreLockAnomalyAudit() {
    final List<PreLockAnomaly> anomalies = [];

    if (_courses.isEmpty) {
      anomalies.add(PreLockAnomaly(
        severity: 'CRITICAL',
        category: 'الهيكل الأكاديمي',
        title: 'لا توجد مقررات دراسية مضافة',
        details: 'قاعدة البيانات الحالية لا تحتوي على أي مقررات مطروحة.',
      ));
    }

    if (_students.isEmpty) {
      anomalies.add(PreLockAnomaly(
        severity: 'CRITICAL',
        category: 'قيد الطلاب',
        title: 'لا يوجد طلاب مقيدون',
        details: 'قاعدة البيانات الحالية لا تحتوي على أي طلاب.',
      ));
    }

    for (final course in _courses) {
      final enrolled = _students
          .where((s) => s.enrolledCourses.contains(course.name))
          .toList();
      if (enrolled.isEmpty) continue;

      final courseGrades = _gradesMap[course.name] ?? {};
      int ungradedCount = 0;
      int zeroCwHighWrittenCount = 0;
      int secretAssignedCount = 0;
      int missingSecretCount = 0;
      final Set<int> seenSecrets = {};
      int duplicateSecrets = 0;
      int gradedPresentCount = 0;
      int passedCount = 0;

      for (final st in enrolled) {
        final g = courseGrades[st.id];
        if (g != null && g.secretNumber != null) {
          secretAssignedCount++;
          if (!seenSecrets.add(g.secretNumber!)) {
            duplicateSecrets++;
          }
        } else {
          missingSecretCount++;
        }

        if (g == null || (!g.hasSpecialStatus && g.written60 == null)) {
          ungradedCount++;
          continue;
        }

        if (!g.hasSpecialStatus && g.written60 != null) {
          gradedPresentCount++;
          if (g.gradePoints > 0) passedCount++;

          // اكتشاف التضارب المنطقي: تحريري مرتفع >= 45 مع أعمال سنة 0
          if (g.written60! >= 45.0 && g.courseworkTotal40 == 0.0) {
            zeroCwHighWrittenCount++;
          }
        }
      }

      if (ungradedCount > 0) {
        anomalies.add(PreLockAnomaly(
          severity: 'CRITICAL',
          category: 'اكتمال الرصد',
          title: 'درجات غير مرصودة في مقرر [${course.code} - ${course.name}]',
          details:
              'يوجد عدد ($ungradedCount) طالب من أصل (${enrolled.length}) لم تُرصد لهم درجة التحريري ولم يُحدد لهم حالة (غ / IC / W).',
        ));
      }

      if (zeroCwHighWrittenCount > 0) {
        anomalies.add(PreLockAnomaly(
          severity: 'WARNING',
          category: 'تضارب منطقي',
          title: 'تحريري مرتفع مع أعمال سنة صفر في [${course.code}]',
          details:
              'يوجد ($zeroCwHighWrittenCount) طالب حاصل على ≥ 45/60 في التحريري بينما أعمال سنته (0/40) — يرجى التأكد من عدم نسيان شيت أعمال السنة.',
        ));
      }

      if (secretAssignedCount > 0 && missingSecretCount > 0) {
        anomalies.add(PreLockAnomaly(
          severity: 'WARNING',
          category: 'الأرقام السرية',
          title: 'أرقام سرية ناقصة في مقرر [${course.code}]',
          details:
              'تم ترقيم ($secretAssignedCount) طالب سرياً ولكن يوجد ($missingSecretCount) طالب بدون رقم سري.',
        ));
      }

      if (duplicateSecrets > 0) {
        anomalies.add(PreLockAnomaly(
          severity: 'CRITICAL',
          category: 'الأرقام السرية',
          title: 'تكرار في الأرقام السرية بمقرر [${course.code}]',
          details:
              'تم رصد عدد ($duplicateSecrets) رقم سري مكرر داخل نفس المقرر! يرجى إعادة توليد الأرقام السرية.',
        ));
      }

      if (gradedPresentCount >= 5) {
        final passRate = (passedCount / gradedPresentCount) * 100;
        if (passRate < 40.0 || passRate == 100.0) {
          anomalies.add(PreLockAnomaly(
            severity: 'INFO',
            category: 'مؤشر الجودة',
            title:
                'نسبة نجاح غير اعتيادية (${passRate.toStringAsFixed(1)}%) في [${course.code}]',
            details:
                'ناجحون: $passedCount من أصل $gradedPresentCount حاضر — يُنصح بمراجعة إحصائيات المقرر قبل الاعتماد.',
          ));
        }
      }
    }

    return anomalies;
  }

  // ==================== مدقق متطلبات التخرج (Graduation Audit Engine) ====================
  static List<GraduationAuditResult> runGraduationAudit(
      {String department = 'ALL'}) {
    final targetStudents = getStudents(department: department);
    final int reqHours = _settings.requiredGraduationHours;
    final double minCgpa = _settings.minGraduationCgpa;
    final List<GraduationAuditResult> results = [];

    for (final st in targetStudents) {
      final summary = calculateStudentAcademicSummary(st);
      final List<String> unpassed = [];

      for (final cName in st.enrolledCourses) {
        final g = _gradesMap[cName]?[st.id];
        if (g != null &&
            (g.isAbsent ||
                g.isCheating ||
                g.isIncomplete ||
                (g.written60 != null &&
                    !g.isWithdrawn &&
                    g.gradePoints == 0))) {
          unpassed.add('$cName (${g.letterGrade})');
        }
      }

      final int remaining =
          (reqHours - summary.totalCumEarned).clamp(0, reqHours);
      final bool hoursOk = summary.totalCumEarned >= reqHours;
      final bool cgpaOk = summary.liveCgpa >= minCgpa;
      final bool coursesOk = unpassed.isEmpty;
      final bool eligible = hoursOk && cgpaOk && coursesOk;

      String statusLabel = 'مؤهل للتخرج (مستوفٍ لكافة الشروط)';
      if (!eligible) {
        final reasons = <String>[];
        if (!hoursOk) reasons.add('متبقٍ $remaining ساعة');
        if (!cgpaOk) {
          reasons.add('المعدل أقل من ${minCgpa.toStringAsFixed(2)}');
        }
        if (!coursesOk) reasons.add('رسوب/تأجيل في ${unpassed.length} مقرر');
        statusLabel = 'غير مستوفٍ (${reasons.join(" • ")})';
      }

      results.add(GraduationAuditResult(
        student: st,
        totalEarnedHours: summary.totalCumEarned,
        requiredHours: reqHours,
        remainingHours: remaining,
        liveCgpa: summary.liveCgpa,
        unpassedCourses: unpassed,
        isEligible: eligible,
        statusLabel: statusLabel,
      ));
    }

    results.sort((a, b) {
      if (a.isEligible != b.isEligible) {
        return a.isEligible ? -1 : 1;
      }
      return b.liveCgpa.compareTo(a.liveCgpa);
    });

    return results;
  }

  // ==================== محرك قواعد الرأفة والرفع التلقائي الذكي ====================
  static List<MercyCandidate> simulateMercyRules({
    int maxMarksPerCourse = 2,
    int maxTotalMarksPerStudent = 5,
    bool enableCoursePassRescue = true,
    bool enableWrittenThresholdRescue = true,
    bool enableCgpaProbationRescue = true,
  }) {
    final List<MercyCandidate> candidates = [];

    for (final st in _students) {
      int usedForStudent = 0;
      final beforeSummary = calculateStudentAcademicSummary(st);

      for (final cName in st.enrolledCourses) {
        if (usedForStudent >= maxTotalMarksPerStudent) break;
        if (_courses.isEmpty) continue;
        final g = _gradesMap[cName]?[st.id];
        // حظر حالات الغش (م.غ) والغياب والانسحاب وغير المكتمل من دخول محرك الرأفة
        if (g == null ||
            g.hasSpecialStatus ||
            g.written60 == null ||
            g.hasGraceMarks) {
          continue;
        }

        final rawTotal = g.rawTotal100;
        final rawWritten = g.written60!;
        final remainingBudget = maxTotalMarksPerStudent - usedForStudent;
        final allowedHere = min(maxMarksPerCourse, remainingBudget);
        if (allowedHere <= 0) continue;

        if (enableWrittenThresholdRescue &&
            rawTotal >= 60.0 &&
            rawWritten < 18.0) {
          final neededWritten = (18.0 - rawWritten).ceil();
          if (neededWritten > 0 && neededWritten <= allowedHere) {
            final simEntry = GradeEntry(
              directCoursework40: g.courseworkTotal40,
              written60: rawWritten,
              graceMarksAdded: neededWritten.toDouble(),
              writtenGraceApplied: true,
            );
            final afterCgpa = _simulateStudentCgpaWithOverride(
                st, cName, simEntry.gradePoints);
            candidates.add(MercyCandidate(
              studentId: st.id,
              studentName: st.name,
              department: st.department,
              courseName: cName,
              requiredGraceMarks: neededWritten,
              applyToWrittenThreshold: true,
              rescueType: 'جبر عتبة التحريري (18/60)',
              currentTotal: rawTotal,
              currentWritten: rawWritten,
              beforeGrade: g.letterGrade,
              afterGrade: simEntry.letterGrade,
              beforeCgpa: beforeSummary.liveCgpa,
              afterCgpa: afterCgpa,
            ));
            usedForStudent += neededWritten;
            continue;
          }
        }

        if (enableCoursePassRescue && rawTotal < 60.0 && rawWritten >= 18.0) {
          final neededPass = (60.0 - rawTotal).ceil();
          if (neededPass > 0 && neededPass <= allowedHere) {
            final simEntry = GradeEntry(
              directCoursework40: g.courseworkTotal40,
              written60: rawWritten,
              graceMarksAdded: neededPass.toDouble(),
            );
            final afterCgpa = _simulateStudentCgpaWithOverride(
                st, cName, simEntry.gradePoints);
            candidates.add(MercyCandidate(
              studentId: st.id,
              studentName: st.name,
              department: st.department,
              courseName: cName,
              requiredGraceMarks: neededPass,
              applyToWrittenThreshold: false,
              rescueType: 'إنقاذ مقرر من الرسوب (F ➔ D)',
              currentTotal: rawTotal,
              currentWritten: rawWritten,
              beforeGrade: g.letterGrade,
              afterGrade: simEntry.letterGrade,
              beforeCgpa: beforeSummary.liveCgpa,
              afterCgpa: afterCgpa,
            ));
            usedForStudent += neededPass;
            continue;
          }
        }

        if (enableCgpaProbationRescue &&
            beforeSummary.totalCumEarned > 0 &&
            beforeSummary.liveCgpa >= 1.95 &&
            beforeSummary.liveCgpa < 2.00 &&
            g.passedWrittenThreshold &&
            rawTotal >= 60.0) {
          for (int add = 1; add <= allowedHere; add++) {
            final simEntry = GradeEntry(
              directCoursework40: g.courseworkTotal40,
              written60: rawWritten,
              graceMarksAdded: add.toDouble(),
            );
            if (simEntry.gradePoints > g.gradePoints) {
              final afterCgpa = _simulateStudentCgpaWithOverride(
                  st, cName, simEntry.gradePoints);
              if (afterCgpa >= 2.00) {
                candidates.add(MercyCandidate(
                  studentId: st.id,
                  studentName: st.name,
                  department: st.department,
                  courseName: cName,
                  requiredGraceMarks: add,
                  applyToWrittenThreshold: false,
                  rescueType: 'إنقاذ من الإنذار (رفع CGPA ≥ 2.0)',
                  currentTotal: rawTotal,
                  currentWritten: rawWritten,
                  beforeGrade: g.letterGrade,
                  afterGrade: simEntry.letterGrade,
                  beforeCgpa: beforeSummary.liveCgpa,
                  afterCgpa: afterCgpa,
                ));
                usedForStudent += add;
                break;
              }
            }
          }
        }
      }
    }

    return candidates;
  }

  static double _simulateStudentCgpaWithOverride(
    StudentRecord student,
    String targetCourseName,
    double newPoints,
  ) {
    int gpaWeightHours = 0;
    double semQualityPoints = 0.0;

    for (final cName in student.enrolledCourses) {
      if (_courses.isEmpty) continue;
      final course = _courses.firstWhere(
        (c) => c.name == cName,
        orElse: () => _courses.first,
      );
      final isGeneral =
          course.isGeneralRequirement || course.courseType == 'GENERAL';
      if (isGeneral) continue;

      final g = _gradesMap[cName]?[student.id];
      if (cName == targetCourseName) {
        gpaWeightHours += course.creditHours;
        semQualityPoints += newPoints * course.creditHours;
      } else if (g != null &&
          !g.isExemptFromGpa &&
          (g.written60 != null || g.hasSpecialStatus)) {
        gpaWeightHours += course.creditHours;
        semQualityPoints += g.gradePoints * course.creditHours;
      }
    }

    final prevPoints = student.previousEarnedHours * student.previousCgpa;
    final totalDenom = student.previousEarnedHours + gpaWeightHours;
    return totalDenom > 0
        ? ((prevPoints + semQualityPoints) / totalDenom)
        : student.previousCgpa;
  }

  static int applyApprovedMercyCandidates(List<MercyCandidate> approvedList) {
    if (_isResultLocked || !_activeRole.canApplyMercy) return 0;
    int appliedCount = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    for (final item in approvedList) {
      if (!item.isSelected) continue;
      final courseGrades = _gradesMap[item.courseName];
      final g = courseGrades?[item.studentId];
      if (g != null && !g.hasSpecialStatus) {
        g.graceMarksAdded = item.requiredGraceMarks.toDouble();
        g.writtenGraceApplied = item.applyToWrittenThreshold;
        g.updatedAtMs = nowMs;
        invalidateSummaryCache(item.studentId);
        appliedCount++;

        logAudit(
          action: '✨ تطبيق درجات رأفة',
          details:
              'طالب [${item.studentId}] ${item.studentName} | مقرر [${item.courseName}]: إضافة (+${item.requiredGraceMarks}) درجة (${item.rescueType}) | التقدير: ${item.beforeGrade} ➔ ${item.afterGrade}',
        );
      }
    }

    if (appliedCount > 0) {
      _autoSave();
    }
    return appliedCount;
  }

  static int rollbackAllMercyMarks() {
    if (_isResultLocked || !_activeRole.canApplyMercy) return 0;
    int resetCount = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    _gradesMap.forEach((courseName, grades) {
      grades.forEach((sid, g) {
        if (g.hasGraceMarks || g.writtenGraceApplied) {
          g.graceMarksAdded = 0.0;
          g.writtenGraceApplied = false;
          g.updatedAtMs = nowMs;
          resetCount++;
        }
      });
    });

    if (resetCount > 0) {
      invalidateSummaryCache();
      logAudit(
        action: '↩️ تراجع عن درجات الرأفة',
        details:
            'تمت إعادة تعيين درجات الرأفة لعدد ($resetCount) مقرر وإعادتها للدرجات الخام.',
      );
      _autoSave();
    }
    return resetCount;
  }

  // ==================== إدارة الأرقام السرية (Blind Grading) ====================
  static bool hasSecretNumbers(String courseName) {
    final grades = _gradesMap[courseName];
    if (grades == null || grades.isEmpty) return false;
    return grades.values.any((g) => g.secretNumber != null);
  }

  static void generateSecretNumbersForCourse({
    required String courseName,
    int startingNumber = 1001,
    bool randomize = true,
  }) {
    if (_isResultLocked || !_activeRole.canManageSecrets) return;
    final enrolled = _students
        .where((s) => s.enrolledCourses.contains(courseName))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    if (enrolled.isEmpty) return;

    final List<int> codes =
        List.generate(enrolled.length, (i) => startingNumber + i);
    if (randomize) {
      codes.shuffle(Random());
    }

    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    for (int i = 0; i < enrolled.length; i++) {
      final sid = enrolled[i].id;
      final existing = courseGrades.putIfAbsent(sid, () => GradeEntry());
      existing.secretNumber = codes[i];
      existing.updatedAtMs = nowMs;
    }

    logAudit(
      action: '🔑 توليد أرقام سرية',
      details:
          'تم توليد (${enrolled.length}) رقم سري لمقرر [$courseName] بداية من ($startingNumber) (${randomize ? "عشوائي" : "متسلسل"}).',
    );
    _autoSave();
  }

  static int applySecretGradesBatch({
    required String courseName,
    required Map<int, double> secretToScoreMap,
  }) {
    if (_isResultLocked || !_activeRole.canManageSecrets) return 0;
    final courseGrades = _gradesMap[courseName];
    if (courseGrades == null) return 0;

    int matchedCount = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    courseGrades.forEach((sid, entry) {
      if (entry.secretNumber != null &&
          secretToScoreMap.containsKey(entry.secretNumber)) {
        final score = secretToScoreMap[entry.secretNumber]!;
        entry.written60 = score.clamp(0, 60).toDouble();
        entry.specialStatus = null;
        entry.updatedAtMs = nowMs;
        invalidateSummaryCache(sid);
        matchedCount++;
      }
    });

    if (matchedCount > 0) {
      logAudit(
        action: '🔓 فك شفرة ورصد تحريري',
        details:
            'تم فك شفرة ورصد درجات التحريري لعدد ($matchedCount) طالب في مقرر [$courseName].',
      );
      _autoSave();
    }
    return matchedCount;
  }

  // ==================== سجل التدقيق والتشميع الأمني ====================
  static bool _verifySecurityPin(String pin) {
    final clean = pin.trim();
    if (_activeProfile != null) {
      return _matchesStoredPin(clean, _activeProfile!.pin);
    }
    return false;
  }

  static void logAudit({
    required String action,
    required String details,
    String? actor,
  }) {
    final activeActor = actor ??
        '${_activeProfile?.username ?? _settings.controlHeadName} (${_activeRole.code})';
    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    _auditLogs.insert(
      0,
      AuditLogEntry(
        id: 'log_${now.microsecondsSinceEpoch}',
        timestamp: timeStr,
        action: action,
        details: details,
        actor: activeActor,
      ),
    );
    if (_auditLogs.length > 300) {
      _auditLogs = _auditLogs.take(300).toList();
    }
  }

  static bool lockResult({
    required String actor,
    required String pin,
    required String notes,
  }) {
    if (!_activeRole.canLockOrUnlock || !_verifySecurityPin(pin)) {
      return false;
    }
    _isResultLocked = true;
    final now = DateTime.now();
    _lockedAt =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _lockedBy = actor.isEmpty ? _settings.controlHeadName : actor;
    _lockReason = notes;

    logAudit(
      action: '🔒 تشميع واعتماد النتيجة',
      details:
          'تم قفل وتشميع النتيجة نهائياً بواسطة [$_lockedBy]. الملاحظات: $notes',
      actor: _lockedBy,
    );
    _autoSave();
    return true;
  }

  static bool unlockResult({
    required String actor,
    required String pin,
    required String reason,
  }) {
    if (!_activeRole.canLockOrUnlock || !_verifySecurityPin(pin)) {
      return false;
    }
    _isResultLocked = false;
    final unlocker = actor.isEmpty ? _settings.controlHeadName : actor;

    logAudit(
      action: '🔓 فك تشميع النتيجة',
      details:
          'تمت إعادة فتح الرصد بواسطة [$unlocker]. السبب الرسمي: ${reason.isEmpty ? "مراجعة واعتماد تعديلات" : reason}',
      actor: unlocker,
    );
    _autoSave();
    return true;
  }

  // ==================== وحدة التظلمات وإعادة الرصد (Grade Appeals) ====================
  static GradeAppealEntry? submitGradeAppeal({
    required String receiptNumber,
    required StudentRecord student,
    required CourseMetadata course,
    String notes = '',
  }) {
    final g = _gradesMap[course.name]?[student.id] ?? GradeEntry();
    // حظر التظلم في حالة محضر غش (م.غ)
    if (g.isCheating) {
      return null;
    }

    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final appeal = GradeAppealEntry(
      id: 'app_${now.millisecondsSinceEpoch}',
      receiptNumber: receiptNumber.trim().isEmpty
          ? 'REC-${now.millisecondsSinceEpoch % 10000}'
          : receiptNumber.trim(),
      studentId: student.id,
      studentName: student.name,
      department: student.department,
      courseName: course.name,
      courseCode: course.code,
      status: 'PENDING',
      oldCoursework: g.courseworkTotal40,
      oldWritten: g.written60 ?? 0.0,
      oldTotal: g.total100,
      oldGrade: g.letterGrade,
      newCoursework: g.courseworkTotal40,
      newWritten: g.written60 ?? 0.0,
      newTotal: g.total100,
      newGrade: g.letterGrade,
      committeeNotes: notes.trim(),
      createdAt: timeStr,
    );

    _appeals.insert(0, appeal);
    logAudit(
      action: '⚖️ تسجيل طلب تظلم',
      details:
          'إيصال رقم [${appeal.receiptNumber}] للطالب [${student.id}] ${student.name} في مقرر [${course.name}] (الدرجة الحالية: ${g.total100.toStringAsFixed(0)} / ${g.letterGrade})',
    );
    _autoSave();
    return appeal;
  }

  static bool resolveGradeAppeal({
    required String appealId,
    required bool approveAdjustment,
    required double revisedCoursework40,
    required double revisedWritten60,
    required String committeeNotes,
    required String pin,
  }) {
    if (!_activeRole.canManageAppeals || !_verifySecurityPin(pin)) {
      return false;
    }

    final idx = _appeals.indexWhere((a) => a.id == appealId);
    if (idx == -1) return false;
    final appeal = _appeals[idx];

    final now = DateTime.now();
    final timeStr =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final actorName = _settings.controlHeadName;

    if (approveAdjustment) {
      final courseGrades = _gradesMap.putIfAbsent(appeal.courseName, () => {});
      final existing = courseGrades[appeal.studentId] ?? GradeEntry();
      if (existing.isCheating) return false;

      final updatedEntry = GradeEntry(
        secretNumber: existing.secretNumber,
        directCoursework40: revisedCoursework40.clamp(0, 40).toDouble(),
        written60: revisedWritten60.clamp(0, 60).toDouble(),
        specialStatus: null,
        graceMarksAdded: existing.graceMarksAdded,
        writtenGraceApplied: existing.writtenGraceApplied,
        updatedAtMs: now.millisecondsSinceEpoch,
      );

      courseGrades[appeal.studentId] = updatedEntry;
      invalidateSummaryCache(appeal.studentId);

      appeal.status = 'APPROVED';
      appeal.newCoursework = updatedEntry.courseworkTotal40;
      appeal.newWritten = updatedEntry.written60 ?? 0.0;
      appeal.newTotal = updatedEntry.total100;
      appeal.newGrade = updatedEntry.letterGrade;
      appeal.committeeNotes = committeeNotes.trim();
      appeal.resolvedAt = timeStr;
      appeal.resolvedBy = actorName;

      logAudit(
        action: '⚖️ اعتماد نتيجة تظلم (تعديل درجة)',
        details:
            'قبول تظلم [${appeal.receiptNumber}] للطالب [${appeal.studentId}] ${appeal.studentName} بمقرر [${appeal.courseName}]: الدرجة ${appeal.oldTotal.toStringAsFixed(0)} (${appeal.oldGrade}) ➔ ${appeal.newTotal.toStringAsFixed(0)} (${appeal.newGrade}) | ملاحظات: ${appeal.committeeNotes}',
        actor: actorName,
      );
    } else {
      appeal.status = 'REJECTED';
      appeal.committeeNotes = committeeNotes.trim().isEmpty
          ? 'تمت مراجعة كراسة الإجابة وجمع الدرجات وتأكدت مطابقتها تماماً.'
          : committeeNotes.trim();
      appeal.resolvedAt = timeStr;
      appeal.resolvedBy = actorName;

      logAudit(
        action: '⚖️ رفض تظلم (مطابقة الدرجة)',
        details:
            'رفض تظلم [${appeal.receiptNumber}] للطالب [${appeal.studentId}] ${appeal.studentName} بمقرر [${appeal.courseName}] لثبوت صحة الرصد والجمع.',
        actor: actorName,
      );
    }

    _autoSave();
    return true;
  }

  // ==================== متابعة المتعثرين والإنذارات ومواد الرسوب ====================
  static List<
      ({
        StudentRecord student,
        double liveCgpa,
        int consecutiveProbations,
        List<String> failedCourses,
        String riskLevel,
      })> getProbationAndAtRiskStudents({String department = 'ALL'}) {
    final target = getStudents(department: department);
    final List<
        ({
          StudentRecord student,
          double liveCgpa,
          int consecutiveProbations,
          List<String> failedCourses,
          String riskLevel,
        })> list = [];

    for (final st in target) {
      final summary = calculateStudentAcademicSummary(st);
      final List<String> failedNames = [];

      for (final cName in st.enrolledCourses) {
        final g = _gradesMap[cName]?[st.id];
        if (g != null &&
            !g.isExemptFromGpa &&
            (g.isAbsent ||
                g.isCheating ||
                (g.written60 != null && g.gradePoints == 0))) {
          failedNames.add('$cName (${g.letterGrade})');
        }
      }

      final isProbation = summary.totalCumEarned > 0 && summary.liveCgpa < 2.0;
      if (isProbation || failedNames.isNotEmpty) {
        final totalProb = isProbation
            ? (st.consecutiveProbationCount + 1)
            : st.consecutiveProbationCount;
        String risk = 'متابعة مواد رسوب';
        if (totalProb >= 3) {
          risk = 'خطر الفصل لاستنفاد الفرص ($totalProb إنذارات)';
        } else if (totalProb == 2) {
          risk = 'إنذار أكاديمي ثانٍ (تخفيض العبء إلى 14س)';
        } else if (totalProb == 1) {
          risk = 'إنذار أكاديمي أول (CGPA < 2.0)';
        }

        list.add((
          student: st,
          liveCgpa: summary.liveCgpa,
          consecutiveProbations: totalProb,
          failedCourses: failedNames,
          riskLevel: risk,
        ));
      }
    }

    list.sort((a, b) => a.liveCgpa.compareTo(b.liveCgpa));
    return list;
  }

  // ==================== إدارة الطلاب (CRUD + Batch Import) ====================
  static void addStudent(StudentRecord student) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _students.removeWhere((s) => s.id == student.id);
    _students.add(student);
    _students.sort((a, b) => a.id.compareTo(b.id));
    invalidateSummaryCache(student.id);
    logAudit(
      action: '👤 إضافة طالب',
      details:
          'تم قيد الطالب [${student.id}] ${student.name} (${student.department})',
    );
    _autoSave();
  }

  static void updateStudent(StudentRecord student) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    final idx = _students.indexWhere((s) => s.id == student.id);
    if (idx != -1) {
      _students[idx] = student;
    } else {
      _students.add(student);
    }
    _students.sort((a, b) => a.id.compareTo(b.id));
    invalidateSummaryCache(student.id);
    logAudit(
      action: '✏️ تعديل سجل طالب',
      details:
          'تحديث بيانات وتسجيل الطالب [${student.id}] ${student.name} (${student.enrolledCourses.length} مقررات)',
    );
    _autoSave();
  }

  static void deleteStudent(int studentId) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _students.removeWhere((s) => s.id == studentId);
    _gradesMap.forEach((_, grades) => grades.remove(studentId));
    invalidateSummaryCache(studentId);
    logAudit(
      action: '🗑️ حذف طالب',
      details: 'تم حذف الطالب رقم الجلوس [$studentId] من قاعدة بيانات الكنترول',
    );
    _autoSave();
  }

  static void importStudentsBatch(List<StudentRecord> imported,
      {bool replaceAll = false}) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    if (replaceAll) {
      _students = List<StudentRecord>.from(imported);
      _gradesMap.clear();
    } else {
      for (final st in imported) {
        final idx = _students.indexWhere((s) => s.id == st.id);
        if (idx != -1) {
          _students[idx] = st;
        } else {
          _students.add(st);
        }
      }
    }
    _students.sort((a, b) => a.id.compareTo(b.id));
    invalidateSummaryCache();
    logAudit(
      action: '📥 استيراد طلاب (Excel)',
      details:
          'تم استيراد (${imported.length}) طالب (${replaceAll ? "إحلال كامل للدفعة" : "دمج وتحديث"})',
    );
    _autoSave();
  }

  // ==================== إدارة المقررات والفصول ====================
  static void addCourse(CourseMetadata course) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _courses.removeWhere((c) => c.name == course.name);
    _courses.add(course);
    invalidateSummaryCache();
    logAudit(
      action: '📚 إضافة مقرر',
      details:
          'تمت إضافة مقرر [${course.code} - ${course.name}] (${course.creditHours} ساعات)',
    );
    _autoSave();
  }

  static void updateCourse(CourseMetadata course) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    final idx = _courses.indexWhere((c) => c.id == course.id);
    if (idx != -1) {
      final oldName = _courses[idx].name;
      _courses[idx] = course;
      if (oldName != course.name) {
        if (_gradesMap.containsKey(oldName)) {
          _gradesMap[course.name] = _gradesMap.remove(oldName)!;
        }
        for (int i = 0; i < _students.length; i++) {
          final st = _students[i];
          if (st.enrolledCourses.contains(oldName)) {
            final updatedCourses = st.enrolledCourses
                .map((c) => c == oldName ? course.name : c)
                .toList();
            _students[i] = StudentRecord(
              id: st.id,
              name: st.name,
              department: st.department,
              status: st.status,
              levelLabel: st.levelLabel,
              previousEarnedHours: st.previousEarnedHours,
              previousCgpa: st.previousCgpa,
              registeredHours: st.registeredHours,
              enrolledCourses: updatedCourses,
              consecutiveProbationCount: st.consecutiveProbationCount,
            );
          }
        }
      }
    } else {
      _courses.add(course);
    }
    invalidateSummaryCache();
    logAudit(
      action: '✏️ تعديل مقرر',
      details: 'تم تحديث بيانات مقرر [${course.code} - ${course.name}]',
    );
    _autoSave();
  }

  static void deleteCourse(String courseName) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    _courses.removeWhere((c) => c.name == courseName);
    _gradesMap.remove(courseName);
    for (int i = 0; i < _students.length; i++) {
      final st = _students[i];
      if (st.enrolledCourses.contains(courseName)) {
        final updatedCourses =
            st.enrolledCourses.where((c) => c != courseName).toList();
        _students[i] = StudentRecord(
          id: st.id,
          name: st.name,
          department: st.department,
          status: st.status,
          levelLabel: st.levelLabel,
          previousEarnedHours: st.previousEarnedHours,
          previousCgpa: st.previousCgpa,
          registeredHours: st.registeredHours,
          enrolledCourses: updatedCourses,
          consecutiveProbationCount: st.consecutiveProbationCount,
        );
      }
    }
    invalidateSummaryCache();
    logAudit(
      action: '🗑️ حذف مقرر',
      details: 'تم حذف مقرر [$courseName] من الكنترول',
    );
    _autoSave();
  }

  /// تحديث العام الجامعي والفصل الدراسي يدوياً دون مسح الدرجات المرصودة
  static void updateAcademicTerm({
    required String newAcademicYear,
    required String newSemesterName,
  }) {
    if (_isResultLocked || !_activeRole.canEditStructure) return;
    final cleanYear = newAcademicYear.trim();
    final cleanSem = newSemesterName.trim();
    if (cleanYear.isEmpty || cleanSem.isEmpty) return;

    final oldYear = _academicYear;
    final oldSem = _semesterName;
    if (oldYear == cleanYear && oldSem == cleanSem) return;

    _academicYear = cleanYear;
    _semesterName = cleanSem;

    logAudit(
      action: '📅 تعديل العام الجامعي / الفصل الدراسي',
      details:
          'تم تعديل العام الجامعي والفصل من [$oldYear — $oldSem] إلى [$_academicYear — $_semesterName]',
    );
    _autoSave();
  }

  static void rolloverToNewSemester({
    required String newAcademicYear,
    required String newSemesterName,
    required bool carryForwardGpa,
    bool autoArchivePreviousTerm = true,
    bool clearPreviousCourses = true,
  }) {
    if (!_activeRole.canEditStructure) return;

    // 1. أرشفة الفصل السابق تلقائياً قبل تصفير بياناته ليظل متاحاً للرجوع إليه في أي وقت
    if (autoArchivePreviousTerm &&
        (_students.isNotEmpty || _courses.isNotEmpty)) {
      archiveCurrentTermSnapshot(
        archiveTitle:
            'أرشيف تلقائي — $_academicYear — $_semesterName (${_settings.levelNameAr})',
        actor: _settings.controlHeadName,
      );
    }

    if (carryForwardGpa) {
      for (int i = 0; i < _students.length; i++) {
        final st = _students[i];
        final summary = calculateStudentAcademicSummary(st);
        final isProbation = summary.totalCumEarned > 0 &&
            summary.liveCgpa < _settings.probationCgpaThreshold;
        final newProbCount =
            isProbation ? (st.consecutiveProbationCount + 1) : 0;

        _students[i] = StudentRecord(
          id: st.id,
          name: st.name,
          department: st.department,
          status: st.status,
          levelLabel: st.levelLabel,
          previousEarnedHours: summary.totalCumEarned,
          previousCgpa: double.parse(summary.liveCgpa.toStringAsFixed(3)),
          registeredHours: 0,
          enrolledCourses: [],
          consecutiveProbationCount: newProbCount,
        );
      }
    } else {
      for (int i = 0; i < _students.length; i++) {
        final st = _students[i];
        _students[i] = StudentRecord(
          id: st.id,
          name: st.name,
          department: st.department,
          status: st.status,
          levelLabel: st.levelLabel,
          previousEarnedHours: st.previousEarnedHours,
          previousCgpa: st.previousCgpa,
          registeredHours: 0,
          enrolledCourses: [],
          consecutiveProbationCount: st.consecutiveProbationCount,
        );
      }
    }

    if (clearPreviousCourses) {
      _courses.clear();
    }

    _academicYear = newAcademicYear;
    _semesterName = newSemesterName;
    _isResultLocked = false;
    _lockedAt = null;
    _lockedBy = null;
    _lockReason = null;
    _gradesMap.clear();
    _appeals.clear();
    invalidateSummaryCache();

    logAudit(
      action: '🔄 أرشفة وفتح فصل دراسي جديد',
      details:
          'تمت أرشفة الفصل السابق وفتح [$newSemesterName] للعام الجامعي [$newAcademicYear] وتصفير بيانات الترم السابق (${carryForwardGpa ? "مع ترحيل المعدلات التراكمية" : "بدون ترحيل"})',
    );
    _autoSave();
  }

  // ==================== حفظ وتحديث الدرجات ====================
  static void saveGrade({
    required String courseName,
    required int studentId,
    required GradeEntry grade,
  }) {
    if (_isResultLocked || !_activeRole.canEditGrades) return;
    grade.updatedAtMs = DateTime.now().millisecondsSinceEpoch;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    courseGrades[studentId] = grade;
    invalidateSummaryCache(studentId);
    _autoSave();
  }

  static void saveBatchGrades({
    required String courseName,
    required Map<int, GradeEntry> newGrades,
  }) {
    if (_isResultLocked || !_activeRole.canEditGrades) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    newGrades.forEach((sid, g) {
      g.updatedAtMs = nowMs;
      final existing = courseGrades[sid];
      if (existing != null && existing.secretNumber != null) {
        g.secretNumber ??= existing.secretNumber;
      }
      courseGrades[sid] = g;
      invalidateSummaryCache(sid);
    });
    logAudit(
      action: '📊 استيراد دفعة درجات',
      details:
          'تم رصد درجات (${newGrades.length}) طالب آلياً في مقرر [$courseName]',
    );
    _autoSave();
  }

  static int bulkFillAttendanceForCourse({
    required String courseName,
    required double attendanceMark,
    required List<int> targetStudentIds,
  }) {
    if (_isResultLocked || !_activeRole.canEditGrades) return 0;
    final courseGrades = _gradesMap.putIfAbsent(courseName, () => {});
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final safeMark = attendanceMark.clamp(0.0, 5.0).toDouble();
    int updatedCount = 0;

    for (final sid in targetStudentIds) {
      final entry = courseGrades.putIfAbsent(sid, () => GradeEntry());
      if (!entry.hasSpecialStatus) {
        entry.attendance5 = safeMark;
        entry.directCoursework40 = null;
        entry.updatedAtMs = nowMs;
        invalidateSummaryCache(sid);
        updatedCount++;
      }
    }

    if (updatedCount > 0) {
      logAudit(
        action: '⚡ رصد جماعي سريع للحضور',
        details:
            'تم رصد درجة الحضور (${safeMark.toStringAsFixed(1)}/5) لعدد ($updatedCount) طالب حاضر في مقرر [$courseName].',
      );
      _autoSave();
    }
    return updatedCount;
  }

  // ==================== الحفظ المحلي والنسخ الاحتياطي JSON ====================
  static Map<String, dynamic> buildExportPayloadMap(
      String year, String semester) {
    return {
      'schemaVersion': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'academicYear': year,
      'semesterName': semester,
      'isResultLocked': _isResultLocked,
      'lockedAt': _lockedAt,
      'lockedBy': _lockedBy,
      'lockReason': _lockReason,
      'activeProfile': _activeProfile?.toJson(),
      'controlProfiles': _profiles.map((p) => p.toJson()).toList(),
      'settings': _settings.toJson(),
      'studentsCount': _students.length,
      'coursesCount': _courses.length,
      'auditLogs': _auditLogs.map((e) => e.toJson()).toList(),
      'appeals': _appeals.map((e) => e.toJson()).toList(),
      'archives': _archives.map((e) => e.toJson()).toList(),
      'deletedArchiveIds': _deletedArchiveIds.toList(),
      'students': _students.map((s) => s.toJson()).toList(),
      'courses': _courses.map((c) => c.toJson()).toList(),
      'grades': _gradesMap.map((cName, sMap) => MapEntry(
            cName,
            sMap.map((sid, g) => MapEntry(sid.toString(), g.toJson())),
          )),
    };
  }

  static String getBackupJsonString(String year, String semester) {
    return const JsonEncoder.withIndent('  ')
        .convert(buildExportPayloadMap(year, semester));
  }

  static void exportDatabaseBackup(String year, String semester) {
    final jsonStr = getBackupJsonString(year, semester);
    final safeLevel = _settings.levelNameAr.replaceAll(' ', '_');
    final safeYear = year.replaceAll('/', '_');
    final ts = DateTime.now().millisecondsSinceEpoch;
    downloadFile(
      content: jsonStr,
      fileName: 'نسخة_احتياطية_كنترول_${safeLevel}_${safeYear}_$ts.json',
      mimeType: 'application/json',
    );
  }

  /// تصدير ملف JSON يحتوي على المقررات وأسماء الدكاترة فقط لتسهيل تعديلها وإعادة رفعها
  static void exportCoursesOnlyJson() {
    final payload = {
      'coursesOnly': true,
      'courses': _courses.map((c) => c.toJson()).toList(),
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);
    final safeLevel = _settings.levelNameAr.replaceAll(' ', '_');
    downloadFile(
      content: jsonStr,
      fileName: 'تحديث_المقررات_والدكاترة_$safeLevel.json',
      mimeType: 'application/json',
    );
  }

  /// دمج وتحديث بيانات المقررات وأسماء الدكاترة فقط مع الحفاظ الكامل على الطلاب والدرجات
  static Map<String, dynamic> _mergeCoursesOnlyList(List<dynamic> rawCourses) {
    if (_isResultLocked || !_activeRole.canEditStructure) {
      return {
        'success': false,
        'message':
            'النتيجة مشمعة حالياً أو حسابك لا يملك صلاحية تعديل هيكل المقررات.'
      };
    }

    int updatedCount = 0;
    int addedCount = 0;

    for (final item in rawCourses) {
      if (item is! Map) continue;
      final incoming = CourseMetadata.fromJson(Map<String, dynamic>.from(item));
      if (incoming.name.trim().isEmpty) continue;

      int matchIdx = -1;
      if (incoming.id.trim().isNotEmpty) {
        matchIdx = _courses.indexWhere((c) =>
            c.id.trim().toLowerCase() == incoming.id.trim().toLowerCase());
      }
      if (matchIdx == -1 && incoming.code.trim().isNotEmpty) {
        matchIdx = _courses.indexWhere((c) =>
            c.code.trim().toLowerCase() == incoming.code.trim().toLowerCase());
      }
      if (matchIdx == -1) {
        matchIdx = _courses.indexWhere((c) =>
            c.name.trim().toLowerCase() == incoming.name.trim().toLowerCase());
      }

      if (matchIdx != -1) {
        final existing = _courses[matchIdx];
        final oldName = existing.name;
        final preservedId =
            existing.id.trim().isNotEmpty ? existing.id : incoming.id;

        final mergedCourse = CourseMetadata(
          id: preservedId.isNotEmpty
              ? preservedId
              : 'crs_${DateTime.now().millisecondsSinceEpoch}_$updatedCount',
          name: incoming.name.trim(),
          code: incoming.code.trim().isNotEmpty
              ? incoming.code.trim()
              : existing.code,
          creditHours: incoming.creditHours,
          instructor: incoming.instructor.trim().isNotEmpty
              ? incoming.instructor.trim()
              : existing.instructor,
          examDate: incoming.examDate.trim().isNotEmpty
              ? incoming.examDate.trim()
              : existing.examDate,
          courseType: incoming.courseType,
          isGeneralRequirement: incoming.isGeneralRequirement,
          departments: incoming.departments.isNotEmpty
              ? incoming.departments
              : existing.departments,
          portalPin: incoming.portalPin.trim().isNotEmpty
              ? incoming.portalPin.trim()
              : existing.portalPin,
        );

        _courses[matchIdx] = mergedCourse;
        updatedCount++;

        // إذا تغير اسم المقرر، ننقل درجاته وتسجيلات الطلاب تلقائياً للاسم الجديد
        if (oldName != mergedCourse.name) {
          if (_gradesMap.containsKey(oldName)) {
            _gradesMap[mergedCourse.name] = _gradesMap.remove(oldName)!;
          }
          for (int i = 0; i < _students.length; i++) {
            final st = _students[i];
            if (st.enrolledCourses.contains(oldName)) {
              final updatedCourses = st.enrolledCourses
                  .map((c) => c == oldName ? mergedCourse.name : c)
                  .toList();
              _students[i] = StudentRecord(
                id: st.id,
                name: st.name,
                department: st.department,
                status: st.status,
                levelLabel: st.levelLabel,
                previousEarnedHours: st.previousEarnedHours,
                previousCgpa: st.previousCgpa,
                registeredHours: st.registeredHours,
                enrolledCourses: updatedCourses,
                consecutiveProbationCount: st.consecutiveProbationCount,
              );
            }
          }
        }
      } else {
        final newId = incoming.id.trim().isNotEmpty
            ? incoming.id.trim()
            : 'crs_${DateTime.now().millisecondsSinceEpoch}_$addedCount';
        _courses.add(CourseMetadata(
          id: newId,
          name: incoming.name.trim(),
          code: incoming.code.trim().isNotEmpty
              ? incoming.code.trim()
              : 'GEN ${(_settings.levelNumber * 100) + _courses.length + 1}',
          creditHours: incoming.creditHours,
          instructor: incoming.instructor.trim().isNotEmpty
              ? incoming.instructor.trim()
              : 'هيئة التدريس',
          examDate: incoming.examDate,
          courseType: incoming.courseType,
          isGeneralRequirement: incoming.isGeneralRequirement,
          departments: incoming.departments,
          portalPin: incoming.portalPin,
        ));
        addedCount++;
      }
    }

    invalidateSummaryCache();
    logAudit(
      action: '📚 تحديث المقررات والدكاترة (JSON)',
      details:
          'تم تحديث ($updatedCount) مقرر وإضافة ($addedCount) مقرر جديد مع الحفاظ الكامل على الطلاب والدرجات.',
    );
    _autoSave();

    return {
      'success': true,
      'mode': 'courses_only',
      'updatedCount': updatedCount,
      'addedCount': addedCount,
      'studentsCount': _students.length,
      'coursesCount': _courses.length,
      'year': _academicYear,
      'semester': _semesterName,
    };
  }

  static Map<String, dynamic> restoreDatabaseFromJson(String jsonStr) {
    try {
      final decoded = jsonDecode(jsonStr);

      // 1. دعم لصق مصفوفة مقررات مباشرة [...]
      if (decoded is List) {
        return _mergeCoursesOnlyList(decoded);
      }

      if (decoded is! Map) {
        return {'success': false, 'message': 'صيغة ملف JSON غير صالحة.'};
      }
      var map = Map<String, dynamic>.from(decoded);
      if (!map.containsKey('students') &&
          !map.containsKey('courses') &&
          map['payload'] is Map) {
        map = Map<String, dynamic>.from(map['payload'] as Map);
      }

      // 2. دعم ملف JSON مخصص لتحديث المقررات والدكاترة فقط (بدون جدول الطلاب أو مع خيار coursesOnly)
      if (map.containsKey('courses') &&
          map['courses'] is List &&
          (!map.containsKey('students') || map['coursesOnly'] == true)) {
        return _mergeCoursesOnlyList(map['courses'] as List);
      }

      if (!map.containsKey('students') || !map.containsKey('courses')) {
        return {
          'success': false,
          'message':
              'الملف لا يحتوي على جداول الطلاب والمقررات الخاصة بالكنترول.'
        };
      }

      _applyPayloadMap(map);
      logAudit(
        action: '♻️ استعادة نسخة احتياطية (JSON)',
        details:
            'تم استرجاع (${_students.length}) طالب و(${_courses.length}) مقرر بنجاح.',
      );
      _autoSave();

      return {
        'success': true,
        'mode': 'full',
        'studentsCount': _students.length,
        'coursesCount': _courses.length,
        'year': _academicYear,
        'semester': _semesterName,
      };
    } catch (e) {
      return {'success': false, 'message': 'تعذر قراءة الملف: $e'};
    }
  }

  static void _autoSave() {
    try {
      final jsonStr =
          jsonEncode(buildExportPayloadMap(_academicYear, _semesterName));
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString(_storageKey, jsonStr);
      });
      persistData(_storageKey, jsonStr);
      SupabaseService.scheduleAutoPush();
    } catch (_) {}
  }
}
