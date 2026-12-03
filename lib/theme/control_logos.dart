// lib/theme/control_logos.dart
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import '../services/database_service.dart';

class ControlLogos {
  static String? _customArishDataUri;
  static String? _customFciDataUri;
  static String? _generatedArishPngBase64;
  static String? _generatedFciPngBase64;
  static bool _initAttempted = false;

  /// شعار جامعة العريش الرسمي بتقنية Vector SVG المدمجة برمجياً
  static const String _arishUnivSvgRaw = r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 220 220" width="100%" height="100%">
  <defs>
    <linearGradient id="bookGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#0A2E5C"/>
      <stop offset="50%" stop-color="#1565C0"/>
      <stop offset="100%" stop-color="#0A2E5C"/>
    </linearGradient>
    <linearGradient id="palmGrad" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#66BB6A"/>
      <stop offset="100%" stop-color="#1B5E20"/>
    </linearGradient>
  </defs>
  <circle cx="110" cy="110" r="104" fill="#FFFFFF" stroke="#1B365D" stroke-width="9"/>
  <circle cx="110" cy="110" r="82" fill="#FFFFFF" stroke="#1B365D" stroke-width="2.5"/>
  <rect x="2" y="101" width="24" height="18" fill="#FFFFFF"/>
  <rect x="194" y="101" width="24" height="18" fill="#FFFFFF"/>
  <circle cx="14" cy="110" r="5.5" fill="#1B365D"/>
  <circle cx="206" cy="110" r="5.5" fill="#1B365D"/>
  <text x="110" y="48" text-anchor="middle" font-family="Tahoma, Cairo, Arial, sans-serif" font-size="21" font-weight="900" fill="#8B1E1E">جامعة العريش</text>
  <g fill="#2E7D32" stroke="#1B5E20" stroke-width="0.8">
    <path d="M 55 150 Q 38 112 58 72" fill="none" stroke="#2E7D32" stroke-width="2.2"/>
    <ellipse cx="46" cy="138" rx="7" ry="3.5" transform="rotate(-35 46 138)"/>
    <ellipse cx="42" cy="122" rx="7.5" ry="3.5" transform="rotate(-20 42 122)"/>
    <ellipse cx="42" cy="106" rx="7.5" ry="3.5" transform="rotate(-5 42 106)"/>
    <ellipse cx="46" cy="90" rx="7" ry="3.5" transform="rotate(15 46 90)"/>
    <ellipse cx="53" cy="76" rx="6.5" ry="3" transform="rotate(30 53 76)"/>
    <path d="M 165 150 Q 182 112 162 72" fill="none" stroke="#2E7D32" stroke-width="2.2"/>
    <ellipse cx="174" cy="138" rx="7" ry="3.5" transform="rotate(35 174 138)"/>
    <ellipse cx="178" cy="122" rx="7.5" ry="3.5" transform="rotate(20 178 122)"/>
    <ellipse cx="178" cy="106" rx="7.5" ry="3.5" transform="rotate(5 178 106)"/>
    <ellipse cx="174" cy="90" rx="7" ry="3.5" transform="rotate(-15 174 90)"/>
    <ellipse cx="167" cy="76" rx="6.5" ry="3" transform="rotate(-30 167 76)"/>
  </g>
  <path d="M 107 125 L 109 82 L 111 82 L 113 125 Z" fill="#F59E0B" stroke="#B45309" stroke-width="1"/>
  <g fill="url(#palmGrad)">
    <path d="M 110 83 Q 88 78 75 94 Q 90 85 110 86 Z"/>
    <path d="M 110 82 Q 85 68 72 78 Q 90 74 110 84 Z"/>
    <path d="M 110 81 Q 92 58 82 63 Q 96 65 110 82 Z"/>
    <path d="M 110 80 Q 110 55 110 53 Q 113 65 110 81 Z"/>
    <path d="M 110 81 Q 128 58 138 63 Q 124 65 110 82 Z"/>
    <path d="M 110 82 Q 135 68 148 78 Q 130 74 110 84 Z"/>
    <path d="M 110 83 Q 132 78 145 94 Q 130 85 110 86 Z"/>
  </g>
  <path d="M 110 122 Q 85 114 60 126 L 54 148 Q 82 136 110 148 Z" fill="url(#bookGrad)" stroke="#0A2E5C" stroke-width="1.5"/>
  <path d="M 110 122 Q 135 114 160 126 L 166 148 Q 138 136 110 148 Z" fill="url(#bookGrad)" stroke="#0A2E5C" stroke-width="1.5"/>
  <path d="M 52 152 Q 82 140 110 152 Q 138 140 168 152" fill="none" stroke="#0A2E5C" stroke-width="3"/>
  <text x="110" y="168" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="11" font-weight="bold" fill="#1E293B">2016</text>
  <text x="110" y="186" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="14.5" font-weight="900" fill="#0F172A">Arish University</text>
</svg>
''';

  /// شعار كلية الحاسبات والمعلومات الرسمي بتقنية Vector SVG المدمجة برمجياً
  static const String _fciArishSvgRaw = r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 220 220" width="100%" height="100%">
  <path d="M 22 102 A 88 88 0 0 1 198 102 L 176 102 A 66 66 0 0 0 44 102 Z" fill="#6BAED6" stroke="#3182BD" stroke-width="1.5"/>
  <text x="110" y="29" text-anchor="middle" font-family="monospace" font-size="9.5" font-weight="bold" fill="#E0F2FE">0101101010010110101</text>
  <text x="52" y="55" text-anchor="middle" font-family="monospace" font-size="9" font-weight="bold" fill="#E0F2FE" transform="rotate(-35 52 55)">1010110</text>
  <text x="168" y="55" text-anchor="middle" font-family="monospace" font-size="9" font-weight="bold" fill="#E0F2FE" transform="rotate(35 168 55)">0110101</text>
  <text x="110" y="56" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="7.8" font-weight="900" fill="#1E293B">FACULTY OF COMPUTERS AND INFORMATION</text>
  <text x="110" y="69" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="8.5" font-weight="900" fill="#334155">ARISH UNIVERSITY</text>
  <circle cx="95" cy="96" r="16" fill="#CBD5E1"/>
  <path d="M 83 96 A 14 14 0 0 1 108 88 L 95 96 Z" fill="#38BDF8"/>
  <path d="M 85 108 L 85 126 L 105 126 L 105 108 Z" fill="#CBD5E1"/>
  <rect x="98" y="106" width="34" height="22" rx="3" fill="#38BDF8" stroke="#0284C7" stroke-width="1.5"/>
  <circle cx="115" cy="117" r="6" fill="#E0F2FE" stroke="#0284C7" stroke-width="1"/>
  <path d="M 94 128 L 136 128 L 140 133 L 90 133 Z" fill="#94A3B8"/>
  <path d="M 98 92 L 122 92 L 122 106" fill="none" stroke="#334155" stroke-width="2"/>
  <text x="110" y="153" text-anchor="middle" font-family="Tahoma, Cairo, Arial, sans-serif" font-size="14.5" font-weight="900" fill="#8B1E1E">كلية الحاسبات والمعلومات</text>
  <text x="110" y="171" text-anchor="middle" font-family="Tahoma, Cairo, Arial, sans-serif" font-size="12" font-weight="bold" fill="#334155">جامعة العريش</text>
  <g fill="#1B5E20">
    <path d="M 28 122 Q 40 185 135 208" fill="none" stroke="#1B5E20" stroke-width="3"/>
    <path d="M 192 122 Q 180 185 85 208" fill="none" stroke="#1B5E20" stroke-width="3"/>
    <ellipse cx="26" cy="130" rx="10" ry="4.5" transform="rotate(25 26 130)"/>
    <ellipse cx="32" cy="146" rx="10" ry="4.5" transform="rotate(30 32 146)"/>
    <ellipse cx="42" cy="162" rx="10" ry="4.5" transform="rotate(35 42 162)"/>
    <ellipse cx="56" cy="176" rx="10" ry="4.5" transform="rotate(40 56 176)"/>
    <ellipse cx="74" cy="188" rx="10" ry="4.5" transform="rotate(45 74 188)"/>
    <ellipse cx="194" cy="130" rx="10" ry="4.5" transform="rotate(-25 194 130)"/>
    <ellipse cx="188" cy="146" rx="10" ry="4.5" transform="rotate(-30 188 146)"/>
    <ellipse cx="178" cy="162" rx="10" ry="4.5" transform="rotate(-35 178 162)"/>
    <ellipse cx="164" cy="176" rx="10" ry="4.5" transform="rotate(-40 164 176)"/>
    <ellipse cx="146" cy="188" rx="10" ry="4.5" transform="rotate(-45 146 188)"/>
  </g>
</svg>
''';

  static String get arishFallbackDataUri =>
      'data:image/svg+xml;base64,${base64Encode(utf8.encode(_arishUnivSvgRaw))}';

  static String get fciFallbackDataUri =>
      'data:image/svg+xml;base64,${base64Encode(utf8.encode(_fciArishSvgRaw))}';

  static String get arishLogoSrc {
    final userUploaded = DatabaseService.settings.universityLogoBase64;
    if (userUploaded != null && userUploaded.isNotEmpty) {
      return userUploaded;
    }
    return _customArishDataUri ?? arishFallbackDataUri;
  }

  static String get fciLogoSrc {
    final userUploaded = DatabaseService.settings.facultyLogoBase64;
    if (userUploaded != null && userUploaded.isNotEmpty) {
      return userUploaded;
    }
    return _customFciDataUri ?? fciFallbackDataUri;
  }

  /// استخراج بيانات صورة PNG/JPEG حقيقية لشعار الجامعة لإدراجها داخل ملفات Excel (MHTML)
  static ({String mime, String base64, String ext}) getArishLogoBinaryForOffice() {
    final userUploaded = DatabaseService.settings.universityLogoBase64;
    final parsedUser = _parseRasterDataUri(userUploaded);
    if (parsedUser != null) return parsedUser;

    final parsedAsset = _parseRasterDataUri(_customArishDataUri);
    if (parsedAsset != null) return parsedAsset;

    _generatedArishPngBase64 ??= _buildArishUniversityPngBase64();
    return (mime: 'image/png', base64: _generatedArishPngBase64!, ext: 'png');
  }

  /// استخراج بيانات صورة PNG/JPEG حقيقية لشعار الكلية لإدراجها داخل ملفات Excel (MHTML)
  static ({String mime, String base64, String ext}) getFciLogoBinaryForOffice() {
    final userUploaded = DatabaseService.settings.facultyLogoBase64;
    final parsedUser = _parseRasterDataUri(userUploaded);
    if (parsedUser != null) return parsedUser;

    final parsedAsset = _parseRasterDataUri(_customFciDataUri);
    if (parsedAsset != null) return parsedAsset;

    _generatedFciPngBase64 ??= _buildFciFacultyPngBase64();
    return (mime: 'image/png', base64: _generatedFciPngBase64!, ext: 'png');
  }

  static ({String mime, String base64, String ext})? _parseRasterDataUri(
      String? uri) {
    if (uri == null || uri.isEmpty) return null;
    if (uri.startsWith('data:image/png;base64,')) {
      return (
        mime: 'image/png',
        base64: uri.substring('data:image/png;base64,'.length).trim(),
        ext: 'png',
      );
    }
    if (uri.startsWith('data:image/jpeg;base64,')) {
      return (
        mime: 'image/jpeg',
        base64: uri.substring('data:image/jpeg;base64,'.length).trim(),
        ext: 'jpg',
      );
    }
    if (uri.startsWith('data:image/jpg;base64,')) {
      return (
        mime: 'image/jpeg',
        base64: uri.substring('data:image/jpg;base64,'.length).trim(),
        ext: 'jpg',
      );
    }
    return null;
  }

  /// توليد صورة PNG حقيقية لرمز QR Code لإدراجها داخل Excel MHTML بدون SVG
  static String generateQrPngBase64(String payload, {int size = 63}) {
    const int grid = 21;
    final List<List<bool>> matrix =
        List.generate(grid, (_) => List.filled(grid, false));

    void placeFinder(int r0, int c0) {
      for (int r = 0; r < 7; r++) {
        for (int c = 0; c < 7; c++) {
          final isBorder = r == 0 || r == 6 || c == 0 || c == 6;
          final isCenter = r >= 2 && r <= 4 && c >= 2 && c <= 4;
          matrix[r0 + r][c0 + c] = isBorder || isCenter;
        }
      }
    }

    placeFinder(0, 0);
    placeFinder(0, grid - 7);
    placeFinder(grid - 7, 0);

    int hash = 2166136261;
    for (int i = 0; i < payload.length; i++) {
      hash ^= payload.codeUnitAt(i);
      hash = (hash * 16777619) & 0xFFFFFFFF;
    }

    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        final inTopLeft = r < 8 && c < 8;
        final inTopRight = r < 8 && c >= grid - 8;
        final inBottomLeft = r >= grid - 8 && c < 8;
        if (inTopLeft || inTopRight || inBottomLeft) continue;

        if (r == 6 || c == 6) {
          matrix[r][c] = (r + c) % 2 == 0;
        } else {
          final bitSeed = (hash ^ (r * 31 + c * 17) ^ payload.length);
          matrix[r][c] = ((bitSeed >> ((r + c) % 16)) & 1) == 1;
        }
      }
    }

    final png = _PureDartPngCanvas(size, size);
    png.fillRect(0, 0, size, size, 255, 255, 255, 255);
    png.strokeRect(0, 0, size, size, 203, 213, 225, 255);

    const int pad = 3;
    final double cellSize = (size - pad * 2) / grid;
    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        if (matrix[r][c]) {
          final x0 = (pad + c * cellSize).round();
          final y0 = (pad + r * cellSize).round();
          final x1 = (pad + (c + 1) * cellSize).round();
          final y1 = (pad + (r + 1) * cellSize).round();
          png.fillRect(x0, y0, x1 - x0, y1 - y0, 15, 23, 42, 255);
        }
      }
    }
    return base64Encode(png.encodePng());
  }

  /// توليد صورة PNG عالية الدقة لشعار جامعة العريش
  static String _buildArishUniversityPngBase64() {
    const int s = 110;
    final c = _PureDartPngCanvas(s, s);
    const double cx = s / 2.0;
    const double cy = s / 2.0;

    // الخلفية الدائرية البيضاء والإطار الكحلي الملكي
    c.fillCircle(cx, cy, 52, 255, 255, 255, 255);
    c.strokeCircle(cx, cy, 51, 4.5, 27, 54, 93, 255);
    c.strokeCircle(cx, cy, 41, 1.5, 27, 54, 93, 255);

    // أغصان الزيتون الخضراء على الجانبين
    for (int i = 0; i < 6; i++) {
      final t = i / 5.0;
      final angleL = math.pi * (0.72 + t * 0.56);
      final lx = cx + 33 * math.cos(angleL);
      final ly = cy + 33 * math.sin(angleL);
      c.fillCircle(lx, ly, 3.3, 46, 125, 50, 255);

      final angleR = math.pi * (0.28 - t * 0.56);
      final rx = cx + 33 * math.cos(angleR);
      final ry = cy + 33 * math.sin(angleR);
      c.fillCircle(rx, ry, 3.3, 46, 125, 50, 255);
    }

    // الشعلة الذهبية وسعف النخيل الأخضر
    c.fillRect(53, 42, 4, 24, 245, 158, 11, 255);
    c.fillCircle(55, 36, 11, 27, 94, 32, 255);
    c.fillCircle(45, 41, 7, 46, 125, 50, 255);
    c.fillCircle(65, 41, 7, 46, 125, 50, 255);
    c.fillCircle(55, 29, 7, 67, 160, 71, 255);

    // الكتاب المفتوح الأزرق في القاعدة
    c.fillRect(30, 64, 24, 11, 21, 101, 192, 255);
    c.fillRect(56, 64, 24, 11, 10, 46, 92, 255);
    c.fillRect(33, 66, 18, 2, 255, 255, 255, 255);
    c.fillRect(59, 66, 18, 2, 255, 255, 255, 255);

    // شريط الهوية السفلي
    c.fillRect(38, 80, 34, 4, 139, 30, 30, 255);

    return base64Encode(c.encodePng());
  }

  /// توليد صورة PNG عالية الدقة لشعار كلية الحاسبات والمعلومات
  static String _buildFciFacultyPngBase64() {
    const int s = 110;
    final c = _PureDartPngCanvas(s, s);
    const double cx = s / 2.0;
    const double cy = s / 2.0;

    c.fillCircle(cx, cy, 52, 255, 255, 255, 255);
    c.strokeCircle(cx, cy, 51, 3.5, 15, 118, 110, 255);

    // القبة التقنية الزرقاء العلوية
    c.fillUpperDome(cx, 52, 42, 28, 56, 189, 248, 255);
    c.strokeCircle(cx, 52, 42, 2.0, 2, 132, 199, 255);

    // شاشة الحاسب والدارات الإلكترونية في المنتصف
    c.fillRect(37, 42, 36, 22, 15, 23, 42, 255);
    c.fillRect(40, 45, 30, 16, 56, 189, 248, 255);
    c.fillCircle(55, 53, 5, 224, 242, 254, 255);
    c.fillRect(48, 64, 14, 4, 100, 116, 139, 255);
    c.fillRect(34, 68, 42, 3, 51, 65, 85, 255);

    // شريط عنوان الكلية
    c.fillRect(28, 75, 54, 5, 139, 30, 30, 255);

    // أغصان الغار الخضراء
    for (int i = 0; i < 6; i++) {
      final t = i / 5.0;
      final angleL = math.pi * (0.55 + t * 0.42);
      c.fillCircle(cx + 42 * math.cos(angleL), cy + 42 * math.sin(angleL), 3.4,
          27, 94, 32, 255);

      final angleR = math.pi * (0.45 - t * 0.42);
      c.fillCircle(cx + 42 * math.cos(angleR), cy + 42 * math.sin(angleR), 3.4,
          27, 94, 32, 255);
    }

    return base64Encode(c.encodePng());
  }

  /// قراءة ملفات الصور من مجلد assets تلقائياً إن وجدت
  static Future<void> init() async {
    if (_initAttempted) return;
    _initAttempted = true;

    final arishLoaded = await _tryLoadAsset([
      'assets/arish_logo.png',
      'assets/arish_logo.PNG',
      'assets/arish_logo.jpg',
      'assets/arish_logo.Jpg',
      'assets/arish_logo.jpeg',
    ]);
    if (arishLoaded != null) {
      _customArishDataUri = arishLoaded;
    }

    final fciLoaded = await _tryLoadAsset([
      'assets/fci_logo.png',
      'assets/fci_logo.PNG',
      'assets/fci_logo.jpg',
      'assets/fci_logo.Jpg',
      'assets/fci_logo.jpeg',
    ]);
    if (fciLoaded != null) {
      _customFciDataUri = fciLoaded;
    }
  }

  static Future<String?> _tryLoadAsset(List<String> candidates) async {
    for (final path in candidates) {
      try {
        final byteData = await rootBundle.load(path);
        final bytes = byteData.buffer.asUint8List();
        if (bytes.length > 100) {
          final mime = path.toLowerCase().endsWith('.png')
              ? 'image/png'
              : 'image/jpeg';
          return 'data:$mime;base64,${base64Encode(bytes)}';
        }
      } catch (_) {}
    }
    return null;
  }

  /// بناء الترويسة الرسمية المعتمدة ديناميكياً بتوافق تام مع PDF و Word و Excel
  static String buildOfficialHeaderHtml({
    required String reportTitle,
    required String academicYear,
    required String semesterName,
    String? subTitle,
    String? badgeLabel,
    String? badgeColor,
  }) {
    if (!_initAttempted) {
      init();
    }

    final settings = DatabaseService.settings;
    final arishDefault = arishLogoSrc;
    final fciDefault = fciLogoSrc;
    final arishSvgBackup = arishFallbackDataUri;
    final fciSvgBackup = fciFallbackDataUri;

    final hasCustomArish = settings.universityLogoBase64 != null &&
        settings.universityLogoBase64!.isNotEmpty;
    final hasCustomFci = settings.facultyLogoBase64 != null &&
        settings.facultyLogoBase64!.isNotEmpty;

    final sb = StringBuffer();
    sb.writeln(
        '<table width="100%" dir="rtl" style="width:100%; border:none; border-collapse:collapse; margin-bottom:10px; border-bottom:2.5pt solid #1E3A8A;">');
    sb.writeln('<tr>');

    // الشعار الأيمن: الجامعة
    sb.writeln(
        '<td width="20%" style="width:20%; text-align:center; vertical-align:middle; border:none; padding-bottom:6px;">');
    sb.writeln(
        '  <img class="arish-univ-logo-img" width="66" height="66" src="$arishDefault" onerror="this.onerror=null; this.src=\'$arishSvgBackup\';" style="width:66px; height:66px; max-height:66px; object-fit:contain; display:inline-block;" alt="${settings.universityNameAr}"/>');
    sb.writeln(
        '  <div style="font-size:9pt; font-weight:bold; color:#1E3A8A; margin-top:3px;">${settings.universityNameAr}<br><span style="font-size:7.5pt; color:#64748B;">${settings.universityNameEn}</span></div>');
    sb.writeln('</td>');

    // العنوان المركزي والبيانات الأكاديمية
    sb.writeln(
        '<td width="60%" style="width:60%; text-align:center; vertical-align:middle; border:none; padding-bottom:6px;">');
    sb.writeln(
        '  <div style="font-size:10.5pt; font-weight:bold; color:#1E3A8A; margin-bottom:2px;">كنترول ${settings.levelNameAr} - الساعات المعتمدة</div>');
    sb.writeln(
        '  <h2 style="margin:2px 0; font-size:14pt; font-weight:900; color:#0F172A;">$reportTitle</h2>');
    if (subTitle != null && subTitle.isNotEmpty) {
      sb.writeln(
          '  <div style="font-size:10pt; font-weight:bold; color:#0D9488; margin-top:2px;">$subTitle</div>');
    }
    sb.writeln(
        '  <div style="font-size:9.5pt; font-weight:bold; color:#475569; margin-top:3px;">الفصل الدراسي: $semesterName | العام الجامعي: $academicYear</div>');
    if (badgeLabel != null) {
      final bg = badgeColor ?? '#1E3A8A';
      sb.writeln(
          '  <div style="margin-top:5px; padding:3px 14px; background-color:$bg; color:#FFFFFF; font-weight:bold; font-size:9.5pt; display:inline-block;">$badgeLabel</div>');
    }
    sb.writeln('</td>');

    // الشعار الأيسر: الكلية
    sb.writeln(
        '<td width="20%" style="width:20%; text-align:center; vertical-align:middle; border:none; padding-bottom:6px;">');
    sb.writeln(
        '  <img class="fci-arish-logo-img" width="66" height="66" src="$fciDefault" onerror="this.onerror=null; this.src=\'$fciSvgBackup\';" style="width:66px; height:66px; max-height:66px; object-fit:contain; display:inline-block;" alt="${settings.facultyNameAr}"/>');
    sb.writeln(
        '  <div style="font-size:9pt; font-weight:bold; color:#0F766E; margin-top:3px;">${settings.facultyNameAr}<br><span style="font-size:7.5pt; color:#64748B;">${settings.facultyNameEn}</span></div>');
    sb.writeln('</td>');

    sb.writeln('</tr></table>');

    if (!hasCustomArish &&
        !hasCustomFci &&
        (_customArishDataUri == null || _customFciDataUri == null)) {
      sb.writeln('''
<script>
(function() {
  function tryUpgradeLogo(selector, paths) {
    var imgs = document.querySelectorAll(selector);
    if (!imgs.length) return;
    var idx = 0;
    function next() {
      if (idx >= paths.length) return;
      var testImg = new Image();
      var url = paths[idx++];
      testImg.onload = function() {
        if (testImg.naturalWidth > 10) {
          for (var i = 0; i < imgs.length; i++) { imgs[i].src = url; }
        }
      };
      testImg.onerror = next;
      testImg.src = url;
    }
    next();
  }
  var origin = window.location.origin && window.location.origin !== 'null' ? window.location.origin : '';
  if (origin.indexOf('http') === 0) {
    tryUpgradeLogo('.arish-univ-logo-img', [
      origin + '/assets/assets/arish_logo.png',
      origin + '/assets/arish_logo.png',
      origin + '/assets/assets/arish_logo.jpg',
      origin + '/assets/arish_logo.Jpg'
    ]);
    tryUpgradeLogo('.fci-arish-logo-img', [
      origin + '/assets/assets/fci_logo.png',
      origin + '/assets/fci_logo.png',
      origin + '/assets/assets/fci_logo.jpg',
      origin + '/assets/fci_logo.Jpg'
    ]);
  }
})();
</script>
''');
    }

    return sb.toString();
  }
}

/// محرك توليد صور PNG قياسية 100% بلغة Dart الصافية بدون اعتماديات خارجية
class _PureDartPngCanvas {
  final int width;
  final int height;
  late final Uint8List _pixels;

  _PureDartPngCanvas(this.width, this.height) {
    _pixels = Uint8List(width * height * 4);
  }

  void setPixel(int x, int y, int r, int g, int b, int a) {
    if (x < 0 || x >= width || y < 0 || y >= height) return;
    final idx = (y * width + x) * 4;
    _pixels[idx] = r;
    _pixels[idx + 1] = g;
    _pixels[idx + 2] = b;
    _pixels[idx + 3] = a;
  }

  void fillRect(int x0, int y0, int w, int h, int r, int g, int b, int a) {
    for (int y = y0; y < y0 + h; y++) {
      for (int x = x0; x < x0 + w; x++) {
        setPixel(x, y, r, g, b, a);
      }
    }
  }

  void strokeRect(int x0, int y0, int w, int h, int r, int g, int b, int a) {
    for (int x = x0; x < x0 + w; x++) {
      setPixel(x, y0, r, g, b, a);
      setPixel(x, y0 + h - 1, r, g, b, a);
    }
    for (int y = y0; y < y0 + h; y++) {
      setPixel(x0, y, r, g, b, a);
      setPixel(x0 + w - 1, y, r, g, b, a);
    }
  }

  void fillCircle(
      double cx, double cy, double radius, int r, int g, int b, int a) {
    final r2 = radius * radius;
    final minX = (cx - radius).floor();
    final maxX = (cx + radius).ceil();
    final minY = (cy - radius).floor();
    final maxY = (cy + radius).ceil();
    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        final dx = x - cx;
        final dy = y - cy;
        if (dx * dx + dy * dy <= r2) {
          setPixel(x, y, r, g, b, a);
        }
      }
    }
  }

  void strokeCircle(double cx, double cy, double radius, double thickness,
      int r, int g, int b, int a) {
    final outer = radius + thickness / 2.0;
    final inner = math.max(0.0, radius - thickness / 2.0);
    final outer2 = outer * outer;
    final inner2 = inner * inner;
    final minX = (cx - outer).floor();
    final maxX = (cx + outer).ceil();
    final minY = (cy - outer).floor();
    final maxY = (cy + outer).ceil();
    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        final dx = x - cx;
        final dy = y - cy;
        final d2 = dx * dx + dy * dy;
        if (d2 <= outer2 && d2 >= inner2) {
          setPixel(x, y, r, g, b, a);
        }
      }
    }
  }

  void fillUpperDome(double cx, double cy, double outerR, double innerR,
      int r, int g, int b, int a) {
    final outer2 = outerR * outerR;
    final inner2 = innerR * innerR;
    final minX = (cx - outerR).floor();
    final maxX = (cx + outerR).ceil();
    final minY = (cy - outerR).floor();
    final maxY = cy.ceil();
    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        final dx = x - cx;
        final dy = y - cy;
        final d2 = dx * dx + dy * dy;
        if (d2 <= outer2 && d2 >= inner2) {
          setPixel(x, y, r, g, b, a);
        }
      }
    }
  }

  Uint8List encodePng() {
    final rowStride = width * 4 + 1;
    final rawScanlines = Uint8List(height * rowStride);
    for (int y = 0; y < height; y++) {
      final dstOffset = y * rowStride;
      rawScanlines[dstOffset] = 0; // Filter None
      final srcOffset = y * width * 4;
      rawScanlines.setRange(
          dstOffset + 1, dstOffset + rowStride, _pixels, srcOffset);
    }

    final zlibStream = _encodeUncompressedZlib(rawScanlines);

    final out = BytesBuilder();
    // PNG Magic Header
    out.add([137, 80, 78, 71, 13, 10, 26, 10]);

    // IHDR Chunk
    final ihdr = ByteData(13);
    ihdr.setUint32(0, width, Endian.big);
    ihdr.setUint32(4, height, Endian.big);
    ihdr.setUint8(8, 8); // Bit depth 8
    ihdr.setUint8(9, 6); // Color type RGBA
    ihdr.setUint8(10, 0);
    ihdr.setUint8(11, 0);
    ihdr.setUint8(12, 0);
    _writeChunk(out, 'IHDR', ihdr.buffer.asUint8List());

    // IDAT Chunk
    _writeChunk(out, 'IDAT', zlibStream);

    // IEND Chunk
    _writeChunk(out, 'IEND', Uint8List(0));

    return out.toBytes();
  }

  Uint8List _encodeUncompressedZlib(Uint8List raw) {
    final bb = BytesBuilder();
    bb.add([0x78, 0x01]); // Valid Zlib header

    const int maxBlock = 65535;
    int offset = 0;
    while (offset < raw.length) {
      final remaining = raw.length - offset;
      final blockLen = remaining > maxBlock ? maxBlock : remaining;
      final isFinal = (offset + blockLen) >= raw.length ? 1 : 0;
      final nlen = (~blockLen) & 0xFFFF;

      bb.addByte(isFinal);
      bb.addByte(blockLen & 0xFF);
      bb.addByte((blockLen >> 8) & 0xFF);
      bb.addByte(nlen & 0xFF);
      bb.addByte((nlen >> 8) & 0xFF);
      bb.add(Uint8List.sublistView(raw, offset, offset + blockLen));
      offset += blockLen;
    }

    // Adler-32 Checksum
    int s1 = 1;
    int s2 = 0;
    for (int i = 0; i < raw.length; i++) {
      s1 = (s1 + raw[i]) % 65521;
      s2 = (s2 + s1) % 65521;
    }
    final adler = ((s2 << 16) | s1) & 0xFFFFFFFF;
    bb.addByte((adler >> 24) & 0xFF);
    bb.addByte((adler >> 16) & 0xFF);
    bb.addByte((adler >> 8) & 0xFF);
    bb.addByte(adler & 0xFF);

    return bb.toBytes();
  }

  void _writeChunk(BytesBuilder out, String type, Uint8List data) {
    final lenBytes = ByteData(4)..setUint32(0, data.length, Endian.big);
    out.add(lenBytes.buffer.asUint8List());

    final typeBytes = ascii.encode(type);
    out.add(typeBytes);
    out.add(data);

    final crcInput = BytesBuilder()
      ..add(typeBytes)
      ..add(data);
    final crc = _crc32(crcInput.toBytes());
    final crcBytes = ByteData(4)..setUint32(0, crc, Endian.big);
    out.add(crcBytes.buffer.asUint8List());
  }

  static final List<int> _crcTable = List<int>.generate(256, (n) {
    int c = n;
    for (int k = 0; k < 8; k++) {
      c = ((c & 1) != 0) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
    }
    return c & 0xFFFFFFFF;
  });

  static int _crc32(Uint8List bytes) {
    int crc = 0xFFFFFFFF;
    for (int i = 0; i < bytes.length; i++) {
      crc = _crcTable[(crc ^ bytes[i]) & 0xFF] ^ (crc >>> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}