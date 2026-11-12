// lib/theme/control_logos.dart
import 'dart:convert';
import 'package:flutter/services.dart';

class ControlLogos {
  static String? _customArishDataUri;
  static String? _customFciDataUri;
  static bool _initAttempted = false;

  /// شعار جامعة العريش الرسمي بتقنية Vector SVG المدمجة برمجياً (يعمل 100% بدون تلف)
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
  <!-- الإطار الدائري الخارجي والداخلي لجامعة العريش -->
  <circle cx="110" cy="110" r="104" fill="#FFFFFF" stroke="#1B365D" stroke-width="9"/>
  <circle cx="110" cy="110" r="82" fill="#FFFFFF" stroke="#1B365D" stroke-width="2.5"/>
  <!-- فواصل الإطار الجانبية -->
  <rect x="2" y="101" width="24" height="18" fill="#FFFFFF"/>
  <rect x="194" y="101" width="24" height="18" fill="#FFFFFF"/>
  <circle cx="14" cy="110" r="5.5" fill="#1B365D"/>
  <circle cx="206" cy="110" r="5.5" fill="#1B365D"/>

  <!-- اسم جامعة العريش بالعربية في الأعلى -->
  <text x="110" y="48" text-anchor="middle" font-family="Tahoma, Cairo, Arial, sans-serif" font-size="21" font-weight="900" fill="#8B1E1E">جامعة العريش</text>

  <!-- أغصان الزيتون الجانبية -->
  <g fill="#2E7D32" stroke="#1B5E20" stroke-width="0.8">
    <!-- الغصن الأيسر -->
    <path d="M 55 150 Q 38 112 58 72" fill="none" stroke="#2E7D32" stroke-width="2.2"/>
    <ellipse cx="46" cy="138" rx="7" ry="3.5" transform="rotate(-35 46 138)"/>
    <ellipse cx="42" cy="122" rx="7.5" ry="3.5" transform="rotate(-20 42 122)"/>
    <ellipse cx="42" cy="106" rx="7.5" ry="3.5" transform="rotate(-5 42 106)"/>
    <ellipse cx="46" cy="90" rx="7" ry="3.5" transform="rotate(15 46 90)"/>
    <ellipse cx="53" cy="76" rx="6.5" ry="3" transform="rotate(30 53 76)"/>
    <!-- الغصن الأيمن -->
    <path d="M 165 150 Q 182 112 162 72" fill="none" stroke="#2E7D32" stroke-width="2.2"/>
    <ellipse cx="174" cy="138" rx="7" ry="3.5" transform="rotate(35 174 138)"/>
    <ellipse cx="178" cy="122" rx="7.5" ry="3.5" transform="rotate(20 178 122)"/>
    <ellipse cx="178" cy="106" rx="7.5" ry="3.5" transform="rotate(5 178 106)"/>
    <ellipse cx="174" cy="90" rx="7" ry="3.5" transform="rotate(-15 174 90)"/>
    <ellipse cx="167" cy="76" rx="6.5" ry="3" transform="rotate(-30 167 76)"/>
  </g>

  <!-- النخلة في المنتصف -->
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

  <!-- الكتاب المفتوح -->
  <path d="M 110 122 Q 85 114 60 126 L 54 148 Q 82 136 110 148 Z" fill="url(#bookGrad)" stroke="#0A2E5C" stroke-width="1.5"/>
  <path d="M 110 122 Q 135 114 160 126 L 166 148 Q 138 136 110 148 Z" fill="url(#bookGrad)" stroke="#0A2E5C" stroke-width="1.5"/>
  <path d="M 52 152 Q 82 140 110 152 Q 138 140 168 152" fill="none" stroke="#0A2E5C" stroke-width="3"/>

  <!-- سنة التأسيس واسم الجامعة بالإنجليزية -->
  <text x="110" y="168" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="11" font-weight="bold" fill="#1E293B">2016</text>
  <text x="110" y="186" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="14.5" font-weight="900" fill="#0F172A">Arish University</text>
</svg>
''';

  /// شعار كلية الحاسبات والمعلومات الرسمي بتقنية Vector SVG المدمجة برمجياً (يعمل 100% بدون تلف)
  static const String _fciArishSvgRaw = r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 220 220" width="100%" height="100%">
  <!-- القوس العلوي الأزرق للأكواد الثنائية Binary -->
  <path d="M 22 102 A 88 88 0 0 1 198 102 L 176 102 A 66 66 0 0 0 44 102 Z" fill="#6BAED6" stroke="#3182BD" stroke-width="1.5"/>
  <text x="110" y="29" text-anchor="middle" font-family="monospace" font-size="9.5" font-weight="bold" fill="#E0F2FE">0101101010010110101</text>
  <text x="52" y="55" text-anchor="middle" font-family="monospace" font-size="9" font-weight="bold" fill="#E0F2FE" transform="rotate(-35 52 55)">1010110</text>
  <text x="168" y="55" text-anchor="middle" font-family="monospace" font-size="9" font-weight="bold" fill="#E0F2FE" transform="rotate(35 168 55)">0110101</text>

  <!-- النص الإنجليزي للكلية والجامعة -->
  <text x="110" y="56" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="7.8" font-weight="900" fill="#1E293B">FACULTY OF COMPUTERS AND INFORMATION</text>
  <text x="110" y="69" text-anchor="middle" font-family="Tahoma, Arial, sans-serif" font-size="8.5" font-weight="900" fill="#334155">ARISH UNIVERSITY</text>

  <!-- رمز الذكاء الاصطناعي والحاسب الآلي في المنتصف -->
  <circle cx="95" cy="96" r="16" fill="#CBD5E1"/>
  <path d="M 83 96 A 14 14 0 0 1 108 88 L 95 96 Z" fill="#38BDF8"/>
  <path d="M 85 108 L 85 126 L 105 126 L 105 108 Z" fill="#CBD5E1"/>
  <!-- شاشة اللابتوب وخطوط الشبكة -->
  <rect x="98" y="106" width="34" height="22" rx="3" fill="#38BDF8" stroke="#0284C7" stroke-width="1.5"/>
  <circle cx="115" cy="117" r="6" fill="#E0F2FE" stroke="#0284C7" stroke-width="1"/>
  <path d="M 94 128 L 136 128 L 140 133 L 90 133 Z" fill="#94A3B8"/>
  <path d="M 98 92 L 122 92 L 122 106" fill="none" stroke="#334155" stroke-width="2"/>

  <!-- النصوص العربية للكلية والجامعة -->
  <text x="110" y="153" text-anchor="middle" font-family="Tahoma, Cairo, Arial, sans-serif" font-size="14.5" font-weight="900" fill="#8B1E1E">كلية الحاسبات والمعلومات</text>
  <text x="110" y="171" text-anchor="middle" font-family="Tahoma, Cairo, Arial, sans-serif" font-size="12" font-weight="bold" fill="#334155">جامعة العريش</text>

  <!-- إكليل الغار الأخضر السفلي -->
  <g fill="#1B5E20">
    <path d="M 28 122 Q 40 185 135 208" fill="none" stroke="#1B5E20" stroke-width="3"/>
    <path d="M 192 122 Q 180 185 85 208" fill="none" stroke="#1B5E20" stroke-width="3"/>
    <!-- أوراق اليسار -->
    <ellipse cx="26" cy="130" rx="10" ry="4.5" transform="rotate(25 26 130)"/>
    <ellipse cx="32" cy="146" rx="10" ry="4.5" transform="rotate(30 32 146)"/>
    <ellipse cx="42" cy="162" rx="10" ry="4.5" transform="rotate(35 42 162)"/>
    <ellipse cx="56" cy="176" rx="10" ry="4.5" transform="rotate(40 56 176)"/>
    <ellipse cx="74" cy="188" rx="10" ry="4.5" transform="rotate(45 74 188)"/>
    <!-- أوراق اليمين -->
    <ellipse cx="194" cy="130" rx="10" ry="4.5" transform="rotate(-25 194 130)"/>
    <ellipse cx="188" cy="146" rx="10" ry="4.5" transform="rotate(-30 188 146)"/>
    <ellipse cx="178" cy="162" rx="10" ry="4.5" transform="rotate(-35 178 162)"/>
    <ellipse cx="164" cy="176" rx="10" ry="4.5" transform="rotate(-40 164 176)"/>
    <ellipse cx="146" cy="188" rx="10" ry="4.5" transform="rotate(-45 146 188)"/>
  </g>
</svg>
''';

  /// توليد Data URI سليم 100% وقت التشغيل مباشرة عبر محرك Dart
  static String get arishFallbackDataUri =>
      'data:image/svg+xml;base64,${base64Encode(utf8.encode(_arishUnivSvgRaw))}';

  static String get fciFallbackDataUri =>
      'data:image/svg+xml;base64,${base64Encode(utf8.encode(_fciArishSvgRaw))}';

  static String get arishLogoSrc => _customArishDataUri ?? arishFallbackDataUri;
  static String get fciLogoSrc => _customFciDataUri ?? fciFallbackDataUri;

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

  /// بناء الترويسة الرسمية المعتمدة بآلية الحماية الثلاثية (SVG + Assets + Auto-Probe)
  static String buildOfficialHeaderHtml({
    required String reportTitle,
    required String academicYear,
    required String semesterName,
    String? subTitle,
    String? badgeLabel,
    String? badgeColor,
  }) {
    // محاولة التحميل في الخلفية للمرات القادمة إذا لم يتم استدعاؤها في main
    if (!_initAttempted) {
      init();
    }

    final arishDefault = arishLogoSrc;
    final fciDefault = fciLogoSrc;
    final arishSvgBackup = arishFallbackDataUri;
    final fciSvgBackup = fciFallbackDataUri;

    final sb = StringBuffer();
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:collapse; margin-bottom:12px; border-bottom:2.5pt solid #1E3A8A; padding-bottom:8px;">');
    sb.writeln('<tr>');

    // الشعار الأيمن: جامعة العريش
    sb.writeln(
        '<td style="width:20%; text-align:center; vertical-align:middle; border:none;">');
    sb.writeln(
        '  <img class="arish-univ-logo-img" src="$arishDefault" onerror="this.onerror=null; this.src=\'$arishSvgBackup\';" style="width:76px; height:76px; max-height:76px; object-fit:contain; display:block; margin:0 auto;" alt="جامعة العريش"/>');
    sb.writeln(
        '  <div style="font-size:9pt; font-weight:bold; color:#1E3A8A; margin-top:3px;">جامعة العريش<br><span style="font-size:7.5pt; color:#64748B;">Arish University</span></div>');
    sb.writeln('</td>');

    // العنوان المركزي والبيانات الأكاديمية
    sb.writeln(
        '<td style="width:60%; text-align:center; vertical-align:middle; border:none;">');
    sb.writeln(
        '  <div style="font-size:11pt; font-weight:bold; color:#1E3A8A; margin-bottom:2px;">كنترول الفرقة الثالثة - الساعات المعتمدة</div>');
    sb.writeln(
        '  <h2 style="margin:2px 0; font-size:14.5pt; font-weight:900; color:#0F172A;">$reportTitle</h2>');
    if (subTitle != null && subTitle.isNotEmpty) {
      sb.writeln(
          '  <div style="font-size:10.5pt; font-weight:bold; color:#0D9488; margin-top:2px;">$subTitle</div>');
    }
    sb.writeln(
        '  <div style="font-size:9.5pt; font-weight:bold; color:#475569; margin-top:3px;">الفصل الدراسي: $semesterName | العام الجامعي: $academicYear</div>');
    if (badgeLabel != null) {
      final bg = badgeColor ?? '#1E3A8A';
      sb.writeln(
          '  <div style="display:inline-block; margin-top:5px; padding:3px 14px; background:$bg; color:#FFFFFF; border-radius:5px; font-weight:bold; font-size:10pt;">$badgeLabel</div>');
    }
    sb.writeln('</td>');

    // الشعار الأيسر: كلية الحاسبات والمعلومات
    sb.writeln(
        '<td style="width:20%; text-align:center; vertical-align:middle; border:none;">');
    sb.writeln(
        '  <img class="fci-arish-logo-img" src="$fciDefault" onerror="this.onerror=null; this.src=\'$fciSvgBackup\';" style="width:76px; height:76px; max-height:76px; object-fit:contain; display:block; margin:0 auto;" alt="كلية الحاسبات والمعلومات"/>');
    sb.writeln(
        '  <div style="font-size:9pt; font-weight:bold; color:#0F766E; margin-top:3px;">كلية الحاسبات والمعلومات<br><span style="font-size:7.5pt; color:#64748B;">Faculty of Computers & Info</span></div>');
    sb.writeln('</td>');

    sb.writeln('</tr></table>');

    // سكريبت ذكي يفحص تلقائياً وجود صور PNG/JPG في مجلد assets أثناء التشغيل على الويب ويعتمد الشعار المدمج فوراً كحماية كاملة
    if (_customArishDataUri == null || _customFciDataUri == null) {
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
      origin + '/assets/assets/arish_logo.Jpg'
    ]);
    tryUpgradeLogo('.fci-arish-logo-img', [
      origin + '/assets/assets/fci_logo.png',
      origin + '/assets/fci_logo.png',
      origin + '/assets/assets/fci_logo.jpg',
      origin + '/assets/assets/fci_logo.Jpg'
    ]);
  }
})();
</script>
''');
    }

    return sb.toString();
  }
}