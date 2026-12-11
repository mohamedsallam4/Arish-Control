// lib/services/report_service.dart
import 'database_service.dart';
import '../models/control_models.dart';
import 'file_download_helper.dart';
import '../theme/control_logos.dart';

class ReportService {
  static InstitutionSettings get _cfg => DatabaseService.settings;

  /// تحويل رقم العمود (1-based: 1 -> A, 27 -> AA) إلى رمز عمود Excel القياسي
  static String _excelColLetter(int colIndex1Based) {
    int dividend = colIndex1Based;
    String columnName = '';
    while (dividend > 0) {
      int modulo = (dividend - 1) % 26;
      columnName = String.fromCharCode(65 + modulo) + columnName;
      dividend = (dividend - modulo) ~/ 26;
    }
    return columnName;
  }

  /// بناء ترويسة المستند المتوافقة 100% مع Microsoft Word (Print Layout + A4 + RTL) ومتصفحات الطباعة PDF
  static String _buildWordCompatibleDocHead({
    required String title,
    required String extraStyles,
    bool isLandscape = false,
    double marginMm = 10.0,
  }) {
    final pageSizeCss = isLandscape
        ? 'size: 297mm 210mm; mso-page-orientation: landscape;'
        : 'size: 210mm 297mm; mso-page-orientation: portrait;';
    final atPageSize = isLandscape ? 'A4 landscape' : 'A4 portrait';

    return '''<!DOCTYPE html>
<html xmlns:o="urn:schemas-microsoft-com:office:office"
      xmlns:w="urn:schemas-microsoft-com:office:word"
      xmlns="http://www.w3.org/TR/REC-html40"
      dir="rtl" lang="ar">
<head>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8">
<meta name="ProgId" content="Word.Document">
<meta name="Generator" content="Microsoft Word 15">
<meta name="Originator" content="Microsoft Word 15">
<title>$title</title>
<!--[if gte mso 9]>
<xml>
  <w:WordDocument>
    <w:View>Print</w:View>
    <w:Zoom>100</w:Zoom>
    <w:DoNotOptimizeForBrowser/>
  </w:WordDocument>
</xml>
<![endif]-->
<style>
  @page { size: $atPageSize; margin: ${marginMm}mm; }
  @page WordSection1 {
    $pageSizeCss
    margin: ${marginMm}mm ${marginMm}mm ${marginMm}mm ${marginMm}mm;
    mso-header-margin: 5mm;
    mso-footer-margin: 5mm;
    mso-paper-source: 0;
  }
  div.WordSection1 {
    page: WordSection1;
    direction: rtl;
  }
  body {
    font-family: "Segoe UI", "Tahoma", "Cairo", Arial, sans-serif;
    direction: rtl;
    unicode-bidi: embed;
    margin: 0;
    padding: 8px;
    color: #0F172A;
    background-color: #FFFFFF;
  }
  table {
    direction: rtl;
    mso-table-lspace: 0pt;
    mso-table-rspace: 0pt;
  }
  .word-page-break {
    page-break-before: always;
    mso-break-type: section-break;
    clear: both;
    height: 0;
    margin: 0;
    padding: 0;
  }
  @media print {
    button { display: none !important; }
    body { padding: 0; }
  }
  $extraStyles
</style>
</head>
<body dir="rtl" lang="AR-EG">
<div class="WordSection1" dir="rtl">''';
  }

  static String _buildWordCompatibleDocEnd() {
    return '</div></body></html>';
  }

  /// تحويل أي تقرير منسق بصيغة PDF/Word ليفتح في Microsoft Excel كـ MHTML Single-File Spreadsheet
  static String wrapForExcelXls(
    String pdfStyledHtml, {
    String sheetName = 'تقرير الكنترول',
  }) {
    final safeSheetName =
        sheetName.replaceAll(RegExp(r'[\/\\?*\[\]:]'), '-').trim();
    final finalSheetName = safeSheetName.length > 30
        ? safeSheetName.substring(0, 30)
        : (safeSheetName.isEmpty ? 'تقرير الكنترول' : safeSheetName);

    const boundary = '----=_NextPart_ArishControl_Excel_001';
    final arishBin = ControlLogos.getArishLogoBinaryForOffice();
    final fciBin = ControlLogos.getFciLogoBinaryForOffice();
    final arishUrl = 'file:///C:/arish_control/arish_logo.${arishBin.ext}';
    final fciUrl = 'file:///C:/arish_control/fci_logo.${fciBin.ext}';
    final isLandscape = pdfStyledHtml.contains('A4 landscape');

    var html = pdfStyledHtml;

    html = html.replaceFirst(
      'xmlns:w="urn:schemas-microsoft-com:office:word"',
      'xmlns:w="urn:schemas-microsoft-com:office:word"\n      xmlns:x="urn:schemas-microsoft-com:office:excel"',
    );

    final excelXmlBlock = '''
<!--[if gte mso 9]>
<xml>
  <x:ExcelWorkbook>
    <x:ExcelWorksheets>
      <x:ExcelWorksheet>
        <x:Name>$finalSheetName</x:Name>
        <x:WorksheetOptions>
          <x:DisplayRightToLeft/>
          <x:Selected/>
          <x:Print>
            <x:ValidPrinterInfo/>
            <x:FitWidth>1</x:FitWidth>
            <x:FitHeight>0</x:FitHeight>
          </x:Print>
        </x:WorksheetOptions>
      </x:ExcelWorksheet>
    </x:ExcelWorksheets>
  </x:ExcelWorkbook>
</xml>
<![endif]-->''';

    if (html.contains('</head>')) {
      html = html.replaceFirst('</head>', '$excelXmlBlock\n</head>');
    }

    html = html.replaceAll(RegExp(r'<script>.*?</script>', dotAll: true), '');

    html = _transformOfficialHeaderForExcel(
      html,
      arishUrl: arishUrl,
      fciUrl: fciUrl,
    );

    html = html.replaceAllMapped(
      RegExp(r'<img\b[^>]*class="arish-univ-logo-img"[^>]*>',
          caseSensitive: false),
      (_) =>
          '<img width="60" height="60" src="$arishUrl" style="width:60px; height:60px;" />',
    );
    html = html.replaceAllMapped(
      RegExp(r'<img\b[^>]*class="fci-arish-logo-img"[^>]*>',
          caseSensitive: false),
      (_) =>
          '<img width="60" height="60" src="$fciUrl" style="width:60px; height:60px;" />',
    );

    final List<({String fileName, String base64})> qrAttachments = [];
    int qrCounter = 0;
    html = html.replaceAllMapped(
      RegExp(r'<svg\b[^>]*>.*?</svg>', dotAll: true, caseSensitive: false),
      (match) {
        final svgTag = match.group(0) ?? '';
        final wMatch = RegExp(r'width="(\d+)"').firstMatch(svgTag);
        final px = int.tryParse(wMatch?.group(1) ?? '52') ?? 52;
        final qrB64 = ControlLogos.generateQrPngBase64(
          'ARISH_VERIFY_${qrCounter}_${svgTag.length}',
          size: px.clamp(42, 72),
        );
        final fileName = 'qr_code_${qrCounter++}.png';
        qrAttachments.add((fileName: fileName, base64: qrB64));
        return '<img width="$px" height="$px" src="file:///C:/arish_control/$fileName" style="width:${px}px; height:${px}px;" />';
      },
    );

    html = _unifyReportTablesForExcel(
      html,
      targetWidthPx: isLandscape ? 1240.0 : 1060.0,
    );

    html = html.replaceAll(
        '<br clear="all" class="word-page-break" />', '<br /><br />');

    final mhtml = StringBuffer();
    mhtml.writeln('MIME-Version: 1.0');
    mhtml.writeln('X-Document-Type: Worksheet');
    mhtml.writeln('Content-Type: multipart/related; boundary="$boundary"');
    mhtml.writeln('');
    mhtml.writeln('--$boundary');
    mhtml.writeln('Content-Location: file:///C:/arish_control/sheet.htm');
    mhtml.writeln('Content-Transfer-Encoding: 8bit');
    mhtml.writeln('Content-Type: text/html; charset="utf-8"');
    mhtml.writeln('');
    mhtml.writeln(html);
    mhtml.writeln('');

    mhtml.writeln('--$boundary');
    mhtml.writeln('Content-Location: $arishUrl');
    mhtml.writeln('Content-Transfer-Encoding: base64');
    mhtml.writeln('Content-Type: ${arishBin.mime}');
    mhtml.writeln('');
    mhtml.writeln(_chunkBase64Lines(arishBin.base64));
    mhtml.writeln('');

    mhtml.writeln('--$boundary');
    mhtml.writeln('Content-Location: $fciUrl');
    mhtml.writeln('Content-Transfer-Encoding: base64');
    mhtml.writeln('Content-Type: ${fciBin.mime}');
    mhtml.writeln('');
    mhtml.writeln(_chunkBase64Lines(fciBin.base64));
    mhtml.writeln('');

    for (final qr in qrAttachments) {
      mhtml.writeln('--$boundary');
      mhtml
          .writeln('Content-Location: file:///C:/arish_control/${qr.fileName}');
      mhtml.writeln('Content-Transfer-Encoding: base64');
      mhtml.writeln('Content-Type: image/png');
      mhtml.writeln('');
      mhtml.writeln(_chunkBase64Lines(qr.base64));
      mhtml.writeln('');
    }

    mhtml.writeln('--$boundary--');
    return mhtml.toString();
  }

  static String _transformOfficialHeaderForExcel(
    String html, {
    required String arishUrl,
    required String fciUrl,
  }) {
    final headerTableRegex = RegExp(
      r'<table\b[^>]*border-bottom:2\.5pt solid #1E3A8A;[^>]*>.*?</table>',
      dotAll: true,
      caseSensitive: false,
    );

    return html.replaceAllMapped(headerTableRegex, (match) {
      final rawHeader = match.group(0) ?? '';
      final tdMatches =
          RegExp(r'<td\b[^>]*>(.*?)</td>', dotAll: true, caseSensitive: false)
              .allMatches(rawHeader)
              .toList();
      if (tdMatches.length < 3) return rawHeader;

      final centerTd = tdMatches[1].group(1) ?? '';

      String levelLine = 'كنترول ${_cfg.levelNameAr} - الساعات المعتمدة';
      final levelMatch =
          RegExp(r'<div[^>]*font-size:10\.5pt[^>]*>(.*?)</div>', dotAll: true)
              .firstMatch(centerTd);
      if (levelMatch != null) levelLine = levelMatch.group(1)!.trim();

      String titleLine = '';
      final h2Match =
          RegExp(r'<h2[^>]*>(.*?)</h2>', dotAll: true).firstMatch(centerTd);
      if (h2Match != null) titleLine = h2Match.group(1)!.trim();

      String subTitleLine = '';
      final subMatch =
          RegExp(r'<div[^>]*color:#0D9488[^>]*>(.*?)</div>', dotAll: true)
              .firstMatch(centerTd);
      if (subMatch != null) subTitleLine = subMatch.group(1)!.trim();

      String termLine = '';
      final termMatch =
          RegExp(r'<div[^>]*color:#475569[^>]*>(.*?)</div>', dotAll: true)
              .firstMatch(centerTd);
      if (termMatch != null) termLine = termMatch.group(1)!.trim();

      String badgeBg = '#1E3A8A';
      String badgeLabel = '';
      final badgeRegex = RegExp(
        r'<div\b[^>]*background-color:\s*([^;"]+);[^>]*>(.*?)</div>',
        dotAll: true,
        caseSensitive: false,
      );
      final badgeMatch = badgeRegex.firstMatch(centerTd);
      if (badgeMatch != null) {
        badgeBg = badgeMatch.group(1)?.trim() ?? '#1E3A8A';
        badgeLabel = badgeMatch.group(2)?.trim() ?? '';
      }

      final secondCenterLine = subTitleLine.isNotEmpty
          ? '<span style="color:#0D9488; font-weight:bold; font-size:9.5pt;">$subTitleLine</span> — <span style="color:#475569; font-weight:bold; font-size:9pt;">$termLine</span>'
          : '<span style="color:#475569; font-weight:bold; font-size:9.5pt;">$termLine</span>';

      return '''
<table class="excel-official-hdr" width="100%" dir="rtl" style="width:100%; border-collapse:collapse;">
  <tr style="height:34px;">
    <td rowspan="2" width="8%" style="width:8%; border:none;"></td>
    <td rowspan="2" width="8%" align="center" valign="middle" style="width:8%; text-align:center; vertical-align:middle; border:none; padding:2px;">
      <img width="56" height="56" src="$arishUrl" style="width:56px; height:56px;" />
    </td>
    <td rowspan="2" width="8%" style="width:8%; border:none;"></td>
    <td colspan="3" width="52%" align="center" valign="bottom" style="width:52%; text-align:center; vertical-align:bottom; border:none; font-size:10.5pt; font-weight:bold; color:#1E3A8A; padding:2px;">
      $levelLine
    </td>
    <td rowspan="2" width="8%" style="width:8%; border:none;"></td>
    <td rowspan="2" width="8%" align="center" valign="middle" style="width:8%; text-align:center; vertical-align:middle; border:none; padding:2px;">
      <img width="56" height="56" src="$fciUrl" style="width:56px; height:56px;" />
    </td>
    <td rowspan="2" width="8%" style="width:8%; border:none;"></td>
  </tr>
  <tr style="height:40px;">
    <td colspan="3" width="52%" align="center" valign="top" style="width:52%; text-align:center; vertical-align:top; border:none; font-size:14.5pt; font-weight:900; color:#0F172A; padding:2px;">
      $titleLine
    </td>
  </tr>
  <tr style="height:20px;">
    <td colspan="3" width="24%" align="center" valign="bottom" style="width:24%; text-align:center; vertical-align:bottom; border:none; font-size:9.5pt; font-weight:bold; color:#1E3A8A; padding:0 2px;">
      ${_cfg.universityNameAr}
    </td>
    <td colspan="3" width="52%" align="center" valign="middle" style="width:52%; text-align:center; vertical-align:middle; border:none; padding:0 2px;">
      $secondCenterLine
    </td>
    <td colspan="3" width="24%" align="center" valign="bottom" style="width:24%; text-align:center; vertical-align:bottom; border:none; font-size:9.5pt; font-weight:bold; color:#0F766E; padding:0 2px;">
      ${_cfg.facultyNameAr}
    </td>
  </tr>
  <tr style="height:24px;">
    <td colspan="3" width="24%" align="center" valign="top" style="width:24%; text-align:center; vertical-align:top; border:none; border-bottom:2.5pt solid #1E3A8A; font-size:7.5pt; font-weight:bold; color:#64748B; padding:0 2px 4px 2px;">
      ${_cfg.universityNameEn}
    </td>
    <td width="8%" style="width:8%; border:none; border-bottom:2.5pt solid #1E3A8A;"></td>
    <td width="36%" align="center" valign="middle" style="width:36%; text-align:center; vertical-align:middle; background-color:$badgeBg; color:#FFFFFF; font-weight:bold; font-size:9.5pt; border:none; border-bottom:2.5pt solid #1E3A8A; padding:3px 8px;">
      $badgeLabel
    </td>
    <td width="8%" style="width:8%; border:none; border-bottom:2.5pt solid #1E3A8A;"></td>
    <td colspan="3" width="24%" align="center" valign="top" style="width:24%; text-align:center; vertical-align:top; border:none; border-bottom:2.5pt solid #1E3A8A; font-size:7.5pt; font-weight:bold; color:#64748B; padding:0 2px 4px 2px;">
      ${_cfg.facultyNameEn}
    </td>
  </tr>
</table>''';
    });
  }

  static String _chunkBase64Lines(String b64) {
    final clean = b64.replaceAll(RegExp(r'\s+'), '');
    final sb = StringBuffer();
    for (int i = 0; i < clean.length; i += 76) {
      final end = (i + 76 > clean.length) ? clean.length : i + 76;
      sb.writeln(clean.substring(i, end));
    }
    return sb.toString().trimRight();
  }

  static String _unifyReportTablesForExcel(
    String html, {
    double targetWidthPx = 1060.0,
  }) {
    final outerFrameRegex = RegExp(
      r'<table\b[^>]*class="([^"]*(?:frame|cert-frame|sheet-frame)[^"]*)"[^>]*>\s*<tbody>\s*<tr>\s*<td\b[^>]*class="[^"]*body[^"]*"[^>]*>(.*?)</td>\s*</tr>\s*</tbody>\s*</table>',
      dotAll: true,
      caseSensitive: false,
    );

    if (outerFrameRegex.hasMatch(html)) {
      return html.replaceAllMapped(outerFrameRegex, (m) {
        final frameClass = m.group(1) ?? 'frame-table';
        final innerHtml = m.group(2) ?? '';
        final borderStyle = _extractFrameBorderCss(html, frameClass);
        return _mergeInnerTablesIntoOneGrid(
          innerHtml,
          borderStyle: borderStyle,
          targetWidthPx: targetWidthPx,
        );
      });
    }

    final divFrameRegex = RegExp(
      r'<div\b[^>]*class="report-frame"[^>]*>(.*?)</div>\s*(?=<br|<div\b[^>]*class="report-frame"|</div>\s*</body>)',
      dotAll: true,
      caseSensitive: false,
    );

    if (divFrameRegex.hasMatch(html)) {
      final borderStyle = _extractFrameBorderCss(html, 'report-frame');
      return html.replaceAllMapped(divFrameRegex, (m) {
        final innerHtml = m.group(1) ?? '';
        return _mergeInnerTablesIntoOneGrid(
          innerHtml,
          borderStyle: borderStyle,
          targetWidthPx: targetWidthPx,
        );
      });
    }

    return html.replaceAllMapped(
      RegExp(r'<(th|td)([^>]*?)\bwidth="(\d+(?:\.\d+)?)%"([^>]*)>',
          caseSensitive: false),
      (match) {
        final tag = match.group(1)!;
        final before = match.group(2) ?? '';
        final pct = double.tryParse(match.group(3) ?? '10') ?? 10.0;
        final after = match.group(4) ?? '';
        final pxWidth = ((pct / 100.0) * targetWidthPx).round().clamp(34, 540);
        return '<$tag$before width="$pxWidth" style="width:${pxWidth}px;"$after>';
      },
    );
  }

  static String _extractFrameBorderCss(String fullHtml, String className) {
    final m = RegExp(
      r'\.' + RegExp.escape(className) + r'\s*\{[^}]*border:\s*([^;]+);',
      caseSensitive: false,
    ).firstMatch(fullHtml);
    return m?.group(1)?.trim() ?? '2pt solid #1E3A8A';
  }

  static String _mergeInnerTablesIntoOneGrid(
    String innerHtml, {
    required String borderStyle,
    double targetWidthPx = 1060.0,
  }) {
    final tableRegex = RegExp(r'<table\b([^>]*)>(.*?)</table>',
        dotAll: true, caseSensitive: false);
    final matches = tableRegex.allMatches(innerHtml).toList();
    if (matches.isEmpty) return innerHtml;

    final List<
        ({
          String tableClass,
          String tableStyle,
          List<List<_ExcelGridCell>> rows
        })> parsedTables = [];
    final Set<int> breakpointsInt = {0, 1000};

    for (final tm in matches) {
      final tAttrs = tm.group(1) ?? '';
      final tBody = tm.group(2) ?? '';
      final tClass =
          RegExp(r'class="([^"]*)"').firstMatch(tAttrs)?.group(1) ?? '';
      final tStyle =
          RegExp(r'style="([^"]*)"').firstMatch(tAttrs)?.group(1) ?? '';

      final trRegex = RegExp(r'<tr\b([^>]*)>(.*?)</tr>',
          dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<(th|td)\b([^>]*)>(.*?)</\1>',
          dotAll: true, caseSensitive: false);

      final trMatches = trRegex.allMatches(tBody).toList();
      if (trMatches.isEmpty) continue;

      final Map<int, ({int remaining, int end})> activeRowSpans = {};
      List<({int start, int end})> leafIntervals = [];
      final List<List<_ExcelGridCell>> tableRows = [];

      for (int rIdx = 0; rIdx < trMatches.length; rIdx++) {
        final trAttrs = trMatches[rIdx].group(1) ?? '';
        final trInner = trMatches[rIdx].group(2) ?? '';
        final cMatches = cellRegex.allMatches(trInner).toList();
        if (cMatches.isEmpty) continue;

        final List<({int start, int end})> freeSlots = [];
        int scan = 0;
        final sortedBlocked = activeRowSpans.keys.toList()..sort();
        for (final bStart in sortedBlocked) {
          if (bStart > scan) {
            freeSlots.add((start: scan, end: bStart));
          }
          scan = activeRowSpans[bStart]!.end;
        }
        if (scan < 1000) {
          freeSlots.add((start: scan, end: 1000));
        }

        final List<int?> rawWidthsPermille = [];
        int explicitSum = 0;
        int unspecifiedCount = 0;
        for (final cm in cMatches) {
          final cAttrs = cm.group(2) ?? '';
          final wMatch =
              RegExp(r'\bwidth="(\d+(?:\.\d+)?)%"').firstMatch(cAttrs);
          if (wMatch != null) {
            final p = ((double.tryParse(wMatch.group(1)!) ?? 0) * 10).round();
            rawWidthsPermille.add(p);
            explicitSum += p;
          } else {
            rawWidthsPermille.add(null);
            unspecifiedCount++;
          }
        }

        final int totalFreeWidth =
            freeSlots.fold<int>(0, (s, slot) => s + (slot.end - slot.start));
        final List<_ExcelGridCell> rowCells = [];
        final List<({int start, int end})> rowIntervals = [];

        if (explicitSum > 0) {
          int slotIdx = 0;
          int cursor = freeSlots.isNotEmpty ? freeSlots[0].start : 0;
          final int remainingWidth =
              (totalFreeWidth - explicitSum).clamp(0, 1000);
          final int defaultEach =
              unspecifiedCount > 0 ? (remainingWidth ~/ unspecifiedCount) : 0;

          for (int cIdx = 0; cIdx < cMatches.length; cIdx++) {
            while (slotIdx < freeSlots.length &&
                cursor >= freeSlots[slotIdx].end) {
              slotIdx++;
              if (slotIdx < freeSlots.length) {
                cursor = freeSlots[slotIdx].start;
              }
            }
            final slotEnd =
                slotIdx < freeSlots.length ? freeSlots[slotIdx].end : 1000;
            final w =
                (cIdx == cMatches.length - 1 && slotIdx == freeSlots.length - 1)
                    ? (slotEnd - cursor)
                    : (rawWidthsPermille[cIdx] ?? defaultEach)
                        .clamp(10, slotEnd - cursor);
            final endPos = (cursor + w).clamp(cursor + 10, 1000);

            final cm = cMatches[cIdx];
            final cAttrs = cm.group(2) ?? '';
            final rowspan = int.tryParse(
                    RegExp(r'rowspan="(\d+)"').firstMatch(cAttrs)?.group(1) ??
                        '1') ??
                1;

            if (rowspan > 1) {
              activeRowSpans[cursor] = (remaining: rowspan, end: endPos);
            }
            rowIntervals.add((start: cursor, end: endPos));
            breakpointsInt.add(cursor);
            breakpointsInt.add(endPos);

            rowCells.add(_ExcelGridCell(
              tag: cm.group(1)!.toLowerCase(),
              attrs: cAttrs,
              trAttrs: trAttrs,
              content: cm.group(3) ?? '',
              startPermille: cursor,
              endPermille: endPos,
              rowspan: rowspan,
            ));
            cursor = endPos;
          }

          if (rIdx == 0) {
            leafIntervals = List.from(rowIntervals);
          } else if (rowIntervals.isNotEmpty && leafIntervals.isNotEmpty) {
            for (final iv in rowIntervals) {
              final parentIdx = leafIntervals.indexWhere((p) =>
                  iv.start >= p.start &&
                  iv.end <= p.end &&
                  (iv.start != p.start || iv.end != p.end));
              if (parentIdx != -1) {
                final parent = leafIntervals[parentIdx];
                final replacement = <({int start, int end})>[];
                if (iv.start > parent.start) {
                  replacement.add((start: parent.start, end: iv.start));
                }
                replacement.add(iv);
                if (iv.end < parent.end) {
                  replacement.add((start: iv.end, end: parent.end));
                }
                leafIntervals.replaceRange(
                    parentIdx, parentIdx + 1, replacement);
              }
            }
          }
        } else if (leafIntervals.isNotEmpty &&
            cMatches.length == leafIntervals.length) {
          for (int cIdx = 0; cIdx < cMatches.length; cIdx++) {
            final iv = leafIntervals[cIdx];
            final cm = cMatches[cIdx];
            rowCells.add(_ExcelGridCell(
              tag: cm.group(1)!.toLowerCase(),
              attrs: cm.group(2) ?? '',
              trAttrs: trAttrs,
              content: cm.group(3) ?? '',
              startPermille: iv.start,
              endPermille: iv.end,
              rowspan: 1,
            ));
          }
        } else {
          final int count = cMatches.length;
          for (int cIdx = 0; cIdx < count; cIdx++) {
            final startP = (cIdx * 1000) ~/ count;
            final endP = ((cIdx + 1) * 1000) ~/ count;
            breakpointsInt.add(startP);
            breakpointsInt.add(endP);
            final cm = cMatches[cIdx];
            rowCells.add(_ExcelGridCell(
              tag: cm.group(1)!.toLowerCase(),
              attrs: cm.group(2) ?? '',
              trAttrs: trAttrs,
              content: cm.group(3) ?? '',
              startPermille: startP,
              endPermille: endP,
              rowspan: 1,
            ));
          }
        }

        final expired = <int>[];
        final updatedSpans = <int, ({int remaining, int end})>{};
        activeRowSpans.forEach((k, v) {
          if (v.remaining <= 1) {
            expired.add(k);
          } else {
            updatedSpans[k] = (remaining: v.remaining - 1, end: v.end);
          }
        });
        for (final k in expired) {
          activeRowSpans.remove(k);
        }
        updatedSpans.forEach((k, v) {
          activeRowSpans[k] = v;
        });

        tableRows.add(rowCells);
      }

      parsedTables.add((
        tableClass: tClass,
        tableStyle: tStyle,
        rows: tableRows,
      ));
    }

    final sortedBp = breakpointsInt.toList()..sort();
    final List<int> cleanBp = [0];
    for (final bp in sortedBp) {
      if (bp == 0 || bp == 1000) continue;
      if (bp - cleanBp.last >= 15 && (1000 - bp) >= 15) {
        cleanBp.add(bp);
      }
    }
    cleanBp.add(1000);

    int snapToBp(int val) {
      int bestIdx = 0;
      int bestDist = 999999;
      for (int i = 0; i < cleanBp.length; i++) {
        final d = (cleanBp[i] - val).abs();
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      return bestIdx;
    }

    final int totalAtomicCols = cleanBp.length - 1;
    final int tablePx = targetWidthPx.round();
    int currentExcelRow = 1;
    final out = StringBuffer();
    out.writeln(
        '<table dir="rtl" width="$tablePx" cellpadding="0" cellspacing="0" style="width:${tablePx}px; border-collapse:collapse; border:$borderStyle; background-color:#FFFFFF;">');
    out.writeln('<colgroup>');
    for (int i = 0; i < totalAtomicCols; i++) {
      final slicePermille = cleanBp[i + 1] - cleanBp[i];
      final px =
          ((slicePermille / 1000.0) * targetWidthPx).round().clamp(16, 620);
      out.writeln('  <col width="$px" style="width:${px}px;" />');
    }
    out.writeln('</colgroup>');
    out.writeln('<tbody>');

    for (int tIdx = 0; tIdx < parsedTables.length; tIdx++) {
      final tbl = parsedTables[tIdx];

      if (tIdx > 0) {
        out.writeln(
            '<tr style="height:8px;"><td colspan="$totalAtomicCols" style="border:none; height:8px; padding:0;"></td></tr>');
        currentExcelRow++;
      }

      for (final row in tbl.rows) {
        if (row.isEmpty) continue;
        final isSignatureRow = tbl.tableClass.contains('sig-table') ||
            tbl.tableClass.contains('sig-footer-table') ||
            tbl.tableClass.contains('signatures-table');

        if (isSignatureRow) {
          out.writeln('<tr style="height:42px;">');
          for (final cell in row) {
            final startIdx = snapToBp(cell.startPermille);
            final endIdx =
                snapToBp(cell.endPermille).clamp(startIdx + 1, totalAtomicCols);
            final colspan = endIdx - startIdx;
            final colspanAttr = colspan > 1 ? ' colspan="$colspan"' : '';
            final titleOnly = cell.content
                .split(RegExp(r'<br\s*/?>\s*<br\s*/?>', caseSensitive: false))
                .first
                .replaceAll(RegExp(r'\.{6,}'), '')
                .trim();
            final boxCss = tbl.tableClass.contains('signatures-table')
                ? 'border:1pt solid #CBD5E1; border-bottom:none; background-color:#F8FAFC;'
                : 'border:none;';
            out.writeln(
                '<td$colspanAttr align="center" valign="middle" style="$boxCss text-align:center; vertical-align:middle; font-weight:bold; font-size:10pt; color:#0F172A; padding:8px 6px 4px 6px;">$titleOnly</td>');
          }
          out.writeln('</tr>');
          currentExcelRow++;

          out.writeln('<tr style="height:32px;">');
          for (final cell in row) {
            final startIdx = snapToBp(cell.startPermille);
            final endIdx =
                snapToBp(cell.endPermille).clamp(startIdx + 1, totalAtomicCols);
            final colspan = endIdx - startIdx;
            final colspanAttr = colspan > 1 ? ' colspan="$colspan"' : '';
            final hasQr = cell.content.contains('<img');
            final bottomContent =
                hasQr ? '' : '..............................................';
            final boxCss = tbl.tableClass.contains('signatures-table')
                ? 'border:1pt solid #CBD5E1; border-top:none; background-color:#F8FAFC;'
                : 'border:none;';
            out.writeln(
                '<td$colspanAttr align="center" valign="middle" style="$boxCss text-align:center; vertical-align:middle; font-weight:bold; font-size:9.5pt; color:#475569; padding:4px 6px 10px 6px;">$bottomContent</td>');
          }
          out.writeln('</tr>');
          currentExcelRow++;
          continue;
        }

        final trAttrs = row.first.trAttrs;
        out.writeln('<tr$trAttrs>');

        final List<int> renderedStartCols = [];

        for (final cell in row) {
          final startIdx = snapToBp(cell.startPermille);
          final endIdx =
              snapToBp(cell.endPermille).clamp(startIdx + 1, totalAtomicCols);
          final colspan = endIdx - startIdx;

          // حقن معادلة Excel الفعلية باستخدام الحروف الدقيقة للأعمدة السابقة في نفس الصف
          final sumPrevMatch =
              RegExp(r'\bdata-excel-sum-prev="(\d+)"').firstMatch(cell.attrs);
          String formulaAttr = '';
          if (sumPrevMatch != null) {
            final prevCount = int.tryParse(sumPrevMatch.group(1) ?? '2') ?? 2;
            if (renderedStartCols.length >= prevCount) {
              final targetCols = renderedStartCols
                  .sublist(renderedStartCols.length - prevCount)
                  .map((cIdx) => '${_excelColLetter(cIdx + 1)}$currentExcelRow')
                  .join(',');
              formulaAttr =
                  ' x:fmla="=IF(COUNT($targetCols)=0,&quot;&quot;,SUM($targetCols))"';
            }
          }

          var cleanedAttrs = cell.attrs
              .replaceAll(RegExp(r'\bwidth="[^"]*"', caseSensitive: false), '')
              .replaceAll(
                  RegExp(r'\bcolspan="[^"]*"', caseSensitive: false), '')
              .replaceAll(
                  RegExp(r'\bdata-excel-sum-prev="[^"]*"',
                      caseSensitive: false),
                  '')
              .trim();

          final colspanAttr = colspan > 1 ? ' colspan="$colspan"' : '';
          final existingClass =
              RegExp(r'class="([^"]*)"').firstMatch(cleanedAttrs)?.group(1) ??
                  '';

          String inheritedCss = '';
          if (tbl.tableClass.contains('main-table') ||
              tbl.tableClass.contains('grades-table') ||
              tbl.tableClass.contains('info-table')) {
            inheritedCss += 'border:1pt solid #475569; padding:5px 4px;';
          } else if (tbl.tableClass.contains('meta-table')) {
            inheritedCss +=
                'border:1pt solid #CBD5E1; background-color:#F8FAFC; padding:6px 8px;';
          } else if (tbl.tableClass.contains('kpi-table')) {
            inheritedCss +=
                'border:1pt solid #0D9488; background-color:#F0FDFA; padding:6px 8px;';
          } else if (tbl.tableClass.contains('stats-table')) {
            inheritedCss +=
                'border:1pt solid #1E3A8A; background-color:#F8FAFC; padding:7px 5px;';
          } else if (tbl.tableClass.contains('summary-table')) {
            inheritedCss +=
                'border:1.5pt solid #1E3A8A; background-color:#F8FAFC; padding:8px 5px;';
          } else if (tbl.tableClass.contains('signatures-table')) {
            inheritedCss +=
                'border:1pt solid #CBD5E1; background-color:#F8FAFC; padding:8px;';
          } else if (tbl.tableClass.contains('student-info-table')) {
            inheritedCss += 'border:1pt solid #CBD5E1; padding:5px 8px;';
          } else if (tbl.tableClass.contains('student-box')) {
            inheritedCss +=
                'border:1pt solid #CBD5E1; background-color:#F8FAFC; padding:10px;';
          } else if (tbl.tableClass.contains('sec-bar')) {
            inheritedCss +=
                'background-color:#F1F5F9; border-right:4pt solid #1E3A8A; padding:6px 10px; font-weight:bold; color:#1E3A8A;';
          }

          if (existingClass.contains('col-name')) {
            inheritedCss += ' text-align:right; font-weight:bold;';
          } else if (existingClass.contains('col-id')) {
            inheritedCss += ' font-weight:bold; color:#1E3A8A;';
          } else if (existingClass.contains('col-seq')) {
            inheritedCss += ' background-color:#F1F5F9; font-weight:bold;';
          } else if (existingClass.contains('col-tot') ||
              existingClass.contains('tot-col') ||
              existingClass.contains('cgpa-cell')) {
            inheritedCss +=
                ' background-color:#FEF9C3; font-weight:bold; color:#854D0E;';
          }

          if (inheritedCss.isNotEmpty) {
            if (cleanedAttrs.contains('style="')) {
              cleanedAttrs =
                  cleanedAttrs.replaceFirst('style="', 'style="$inheritedCss ');
            } else {
              cleanedAttrs = '$cleanedAttrs style="$inheritedCss"'.trim();
            }
          }

          final attrStr = cleanedAttrs.isNotEmpty ? ' $cleanedAttrs' : '';
          out.writeln(
              '<${cell.tag}$colspanAttr$formulaAttr$attrStr>${cell.content}</${cell.tag}>');
          renderedStartCols.add(startIdx);
        }
        out.writeln('</tr>');
        currentExcelRow++;
      }
    }

    out.writeln('</tbody></table>');
    return out.toString();
  }

  static String buildVerificationQrSvg(String payload, {int size = 58}) {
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

    final sb = StringBuffer();
    sb.write(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $grid $grid" width="$size" height="$size" style="display:inline-block; background:#FFFFFF; border:1pt solid #CBD5E1; padding:2px;">');
    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        if (matrix[r][c]) {
          sb.write('<rect x="$c" y="$r" width="1" height="1" fill="#0F172A"/>');
        }
      }
    }
    sb.write('</svg>');
    return sb.toString();
  }

  static String _formatWrittenCell(GradeEntry? g, {String emptyFallback = ''}) {
    if (g == null) return emptyFallback;
    if (g.isAbsent) return 'غ';
    if (g.isIncomplete) return 'IC';
    if (g.isWithdrawn) return 'W';
    if (g.isCheating) return 'م.غ';
    return g.written60?.toStringAsFixed(0) ?? emptyFallback;
  }

  static List<CommitteeDistributionSlice> computeCommitteeSlices({
    required List<StudentRecord> students,
    List<ExamHallConfig>? committees,
    int fallbackUniformSize = 20,
    String? fallbackCustomName,
  }) {
    final activeHalls = (committees != null && committees.isNotEmpty)
        ? committees
        : (_cfg.examHalls.isNotEmpty
            ? _cfg.examHalls
            : [
                ExamHallConfig(
                  id: 'default_1',
                  name: fallbackCustomName?.trim().isNotEmpty == true
                      ? fallbackCustomName!.trim()
                      : 'لجنة رقم (1)',
                  capacity: fallbackUniformSize < 1 ? 20 : fallbackUniformSize,
                )
              ]);

    if (students.isEmpty) {
      final first = activeHalls.first;
      return [
        CommitteeDistributionSlice(
          committeeNumber: 1,
          name: first.name,
          building: first.building,
          configuredCapacity: first.capacity < 1 ? 1 : first.capacity,
          startIndex: 0,
          endIndex: 0,
          students: const [],
          restartSequenceFromOne: first.restartSequenceFromOne,
        ),
      ];
    }

    final List<CommitteeDistributionSlice> slices = [];
    int cursor = 0;
    int commNum = 1;

    for (final hall in activeHalls) {
      if (cursor >= students.length) break;
      final cap = hall.capacity < 1 ? 1 : hall.capacity;
      final end =
          (cursor + cap > students.length) ? students.length : cursor + cap;
      slices.add(
        CommitteeDistributionSlice(
          committeeNumber: commNum,
          name: hall.name,
          building: hall.building,
          configuredCapacity: cap,
          startIndex: cursor,
          endIndex: end,
          students: students.sublist(cursor, end),
          restartSequenceFromOne: hall.restartSequenceFromOne,
        ),
      );
      cursor = end;
      commNum++;
    }

    final int overflowCap = activeHalls.last.capacity < 1
        ? (fallbackUniformSize < 1 ? 20 : fallbackUniformSize)
        : activeHalls.last.capacity;

    while (cursor < students.length) {
      final end = (cursor + overflowCap > students.length)
          ? students.length
          : cursor + overflowCap;
      slices.add(
        CommitteeDistributionSlice(
          committeeNumber: commNum,
          name: 'لجنة إضافية رقم ($commNum)',
          building: 'مبنى الكلية',
          configuredCapacity: overflowCap,
          startIndex: cursor,
          endIndex: end,
          students: students.sublist(cursor, end),
          restartSequenceFromOne: activeHalls.last.restartSequenceFromOne,
        ),
      );
      cursor = end;
      commNum++;
    }

    return slices;
  }

  // =========================================================================
  // 1. كشف حضور وانصراف اللجان
  // =========================================================================
  static String buildAttendanceCommitteeHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
    int committeeSize = 20,
    int committeeIndex = 0,
    String? customCommitteeName,
    List<ExamHallConfig>? committees,
    bool restartSequencePerCommittee = false,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? enrolledStudents
            : enrolledStudents.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final allSlices = computeCommitteeSlices(
      students: filtered,
      committees: committees,
      fallbackUniformSize: committeeSize,
      fallbackCustomName: customCommitteeName,
    );

    final int totalCommittees = allSlices.length;
    final List<CommitteeDistributionSlice> targetSlices = committeeIndex == 0
        ? allSlices
        : [allSlices[(committeeIndex - 1).clamp(0, totalCommittees - 1)]];

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'كشف حضور وانصراف - ${course.name}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .report-frame { border: 2pt solid #1E3A8A; padding: 12px; background-color: #FFFFFF; }
  .meta-table { width: 100%; border-collapse: collapse; margin-bottom: 10px; background-color: #F8FAFC; }
  .meta-table td { border: 1pt solid #CBD5E1; padding: 6px 8px; font-size: 9.5pt; font-weight: bold; color: #1E293B; text-align: right; }
  .meta-table span { color: #1E3A8A; font-weight: 900; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 4px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 4px; text-align: center; vertical-align: middle; font-size: 9.5pt; }
  .main-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 9.5pt; }
  .col-seq { background-color: #F1F5F9; font-weight: bold; }
  .col-id { font-weight: 900; color: #1E3A8A; font-size: 10pt; }
  .col-name { text-align: right !important; padding-right: 8px !important; font-weight: bold; }
  .col-level { color: #475569; font-weight: 600; }
  .stats-table { width: 100%; border-collapse: collapse; margin-top: 12px; background-color: #F1F5F9; }
  .stats-table td { border: 1pt solid #94A3B8; padding: 7px 6px; text-align: center; font-weight: bold; font-size: 9.5pt; color: #1E293B; }
  .stats-table span { color: #1E3A8A; font-weight: 900; }
  .sig-table { width: 100%; border: none; border-collapse: collapse; margin-top: 18px; }
  .sig-table td { border: none; width: 33.3%; text-align: center; vertical-align: top; padding: 6px; font-size: 10pt; font-weight: bold; color: #0F172A; }
''',
    ));

    for (int tIdx = 0; tIdx < targetSlices.length; tIdx++) {
      if (tIdx > 0) {
        sb.writeln('<br clear="all" class="word-page-break" />');
      }

      final slice = targetSlices[tIdx];
      final committeeStudents = slice.students;
      final buildingPart = slice.building.trim().isNotEmpty
          ? ' — المقر: ${slice.building.trim()}'
          : '';
      final badgeText =
          '${slice.name} (لجنة ${slice.committeeNumber} من $totalCommittees)$buildingPart';

      sb.writeln('<div class="report-frame" dir="rtl">');

      sb.writeln(ControlLogos.buildOfficialHeaderHtml(
        reportTitle: 'كشف توقيعات وحضور وانصراف طلاب ${_cfg.levelNameAr}',
        academicYear: academicYear,
        semesterName: semesterName,
        badgeLabel: badgeText,
        badgeColor: '#1E3A8A',
      ));

      sb.writeln('<table class="meta-table" width="100%" dir="rtl"><tr>');
      sb.writeln(
          '<td width="28%">المقرر: <span>${course.name}</span> (${course.code})</td>');
      sb.writeln(
          '<td width="28%">أستاذ المادة: <span>${course.instructor}</span></td>');
      sb.writeln(
          '<td width="26%">تاريخ الامتحان: <span>${course.examDate}</span></td>');
      sb.writeln(
          '<td width="18%">طلاب اللجنة: <span>${committeeStudents.length}</span> طالب</td>');
      sb.writeln('</tr></table>');

      sb.writeln(
          '<table class="main-table" width="100%" dir="rtl"><thead><tr>');
      sb.writeln('<th width="5%" class="col-seq">م</th>');
      sb.writeln('<th width="11%" class="col-id">رقم الجلوس</th>');
      sb.writeln(
          '<th width="33%" class="col-name" style="text-align: right; padding-right: 8px;">اسم الطالب</th>');
      sb.writeln('<th width="13%" class="col-level">المستوى / الشعبة</th>');
      sb.writeln('<th width="9%">حضور</th>');
      sb.writeln('<th width="9%">انصراف</th>');
      sb.writeln('<th width="8%">النموذج</th>');
      sb.writeln('<th width="12%">ملاحظات</th>');
      sb.writeln('</tr></thead><tbody>');

      for (int i = 0; i < committeeStudents.length; i++) {
        final st = committeeStudents[i];
        final bool startFromOne =
            restartSequencePerCommittee || slice.restartSequenceFromOne;
        final overallSeq = startFromOne ? (i + 1) : (slice.startIndex + i + 1);
        final rowBg = (i % 2 == 1) ? ' style="background-color:#F8FAFC;"' : '';
        sb.writeln('<tr$rowBg>');
        sb.writeln('<td class="col-seq">$overallSeq</td>');
        sb.writeln('<td class="col-id">${st.id}</td>');
        sb.writeln('<td class="col-name">${st.name}</td>');
        sb.writeln('<td class="col-level">${st.levelLabel}</td>');
        sb.writeln('<td></td><td></td><td></td><td></td>');
        sb.writeln('</tr>');
      }
      sb.writeln('</tbody></table>');

      sb.writeln('<table class="stats-table" width="100%" dir="rtl"><tr>');
      sb.writeln('<td width="24%">حضور: .................</td>');
      sb.writeln('<td width="24%">غياب: .................</td>');
      sb.writeln('<td width="26%">غش/شغب: .................</td>');
      sb.writeln(
          '<td width="26%">إجمالي اللجنة: <span>${committeeStudents.length}</span> طالب</td>');
      sb.writeln('</tr></table>');

      sb.writeln('<table class="sig-table" width="100%" dir="rtl"><tr>');
      sb.writeln(
          '<td>توقيع الملاحظين<br><br>........................................</td>');
      sb.writeln(
          '<td>المراقب<br><br>........................................</td>');
      sb.writeln(
          '<td>رئيس اللجان (${_cfg.controlHeadName})<br><br>........................................</td>');
      sb.writeln('</tr></table>');

      sb.writeln('</div>');
    }

    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 2. بيان رصد أعمال السنة 40 درجة
  // =========================================================================
  static String buildCoursework40Html({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> courseGrades,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
    bool includeGrades = true,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? enrolledStudents
            : enrolledStudents.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'بيان رصد أعمال السنة - ${course.name}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .report-frame { border: 2pt solid #0D9488; padding: 12px; background-color: #FFFFFF; }
  .meta-table { width: 100%; border-collapse: collapse; margin-bottom: 10px; background-color: #F0FDFA; }
  .meta-table td { border: 1pt solid #0D9488; padding: 6px 8px; font-size: 9.5pt; font-weight: bold; text-align: right; }
  .main-table { width: 100%; border-collapse: collapse; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9.5pt; }
  .main-table th { background-color: #0F766E; color: #FFFFFF; font-weight: bold; font-size: 9pt; }
  .th-tot { background-color: #D97706 !important; color: #FFFFFF !important; font-size: 9.5pt; font-weight: 900; }
  .col-seq { background-color: #F1F5F9; font-weight: bold; }
  .col-id { font-weight: 900; color: #0F766E; }
  .col-name { text-align: right !important; padding-right: 8px !important; font-weight: bold; }
  .col-level { color: #475569; font-weight: 600; }
  .col-tot { background-color: #FEF3C7; font-weight: 900; color: #92400E; font-size: 10pt; }
  .footer-table { width: 100%; border: none; border-collapse: collapse; margin-top: 18px; border-top: 1.5pt solid #CBD5E1; }
  .footer-table td { border: none; padding-top: 10px; vertical-align: middle; }
''',
    ));

    sb.writeln('<div class="report-frame" dir="rtl">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'بيان رصد تفصيلي لدرجات أعمال السنة (40 درجة)',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'مقرر: ${course.name} (${course.code}) - ${course.courseTypeLabel}',
      badgeLabel:
          'القسم: ${departmentFilter == null || departmentFilter == "ALL" ? course.departmentLabel : departmentFilter}',
      badgeColor: '#0F766E',
    ));

    sb.writeln('<table class="meta-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="38%">القائم بالتدريس: <span style="color:#0F766E;">${course.instructor}</span></td>');
    sb.writeln(
        '<td width="32%">تاريخ الامتحان: <span style="color:#0F766E;">${course.examDate}</span></td>');
    sb.writeln(
        '<td width="30%">عدد الطلاب بالكشف: <span style="color:#0F766E;">${filtered.length} طالب</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table class="main-table" width="100%" dir="rtl"><thead><tr>');
    sb.writeln('<th width="5%" class="col-seq">م</th>');
    sb.writeln('<th width="29%" class="col-name">اسم الطالب</th>');
    sb.writeln('<th width="15%" class="col-level">المستوى</th>');
    sb.writeln('<th width="11%" class="col-id">رقم الجلوس</th>');
    sb.writeln('<th width="7%">الحضور<br>(5)</th>');
    sb.writeln('<th width="7%">عملي<br>(10)</th>');
    sb.writeln('<th width="8%">ميدترم<br>(15)</th>');
    sb.writeln('<th width="7%">الشفهي<br>(10)</th>');
    sb.writeln('<th width="11%" class="th-tot">المجموع<br>(40)</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final g = courseGrades[st.id];
      final hasCw = g != null && g.hasCoursework;
      final rowBg = (i % 2 == 1) ? ' style="background-color:#F8FAFC;"' : '';
      final attText = (includeGrades && g != null && g.attendance5 != null)
          ? g.attendance5!.toStringAsFixed(0)
          : '';
      final pracText = (includeGrades && g != null && g.practical10 != null)
          ? g.practical10!.toStringAsFixed(0)
          : '';
      final midText = (includeGrades && g != null && g.midterm15 != null)
          ? g.midterm15!.toStringAsFixed(0)
          : '';
      final oralText = (includeGrades && g != null && g.oral10 != null)
          ? g.oral10!.toStringAsFixed(0)
          : '';
      final totText = (includeGrades && hasCw)
          ? g.courseworkTotal40
              .toStringAsFixed(1)
              .replaceAll(RegExp(r'\.0$'), '')
          : '';

      sb.writeln('<tr$rowBg>');
      sb.writeln('<td class="col-seq">${i + 1}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td class="col-level">${st.levelLabel}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td>$attText</td>');
      sb.writeln('<td>$pracText</td>');
      sb.writeln('<td>$midText</td>');
      sb.writeln('<td>$oralText</td>');
      sb.writeln('<td class="col-tot" data-excel-sum-prev="4">$totText</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<table class="footer-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="55%" style="text-align:right; font-size:9.5pt; font-weight:bold; color:#475569;">إجمالي الطلاب المقيدين بالكشف: <b>${filtered.length}</b> طالب<br>كنترول ${_cfg.facultyNameAr} - ${_cfg.universityNameAr}</td>');
    sb.writeln(
        '<td width="45%" style="border:1.5pt solid #0D9488; background-color:#F0FDFA; padding:10px; text-align:center; font-weight:bold; font-size:10pt;">اعتماد أستاذ المادة<br><span style="color:#0F766E; font-size:11pt; font-weight:900;">${course.instructor}</span><br>التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</div>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 3. كشف رصد درجات نهائي - شيت الرصد 100
  // =========================================================================
  static String buildFinalGradingSheetHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> courseGrades,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? enrolledStudents
            : enrolledStudents.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    int passedCount = 0;
    int failedCount = 0;
    int absentOrExemptCount = 0;

    for (final st in filtered) {
      final g = courseGrades[st.id];
      if (g == null) continue;
      if (g.isAbsent || g.isExemptFromGpa) {
        absentOrExemptCount++;
      } else if (g.gradePoints > 0) {
        passedCount++;
      } else {
        failedCount++;
      }
    }

    final totalAttended = filtered.length - absentOrExemptCount;
    final passRate = totalAttended > 0
        ? ((passedCount / totalAttended) * 100).toStringAsFixed(1)
        : '0.0';

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'كشف رصد الدرجات النهائي - ${course.name}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .report-frame { border: 2pt solid #1E3A8A; padding: 12px; background-color: #FFFFFF; }
  .meta-table { width: 100%; border-collapse: collapse; margin-bottom: 10px; background-color: #F8FAFC; }
  .meta-table td { border: 1pt solid #CBD5E1; padding: 6px 8px; font-size: 9.5pt; font-weight: bold; text-align: right; }
  .meta-table span { color: #1E3A8A; font-weight: 900; }
  .main-table { width: 100%; border-collapse: collapse; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9.5pt; }
  .th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 9.5pt; }
  .th-dept { background-color: #0369A1; color: #FFFFFF; font-size: 9pt; font-weight: bold; }
  .th-ctrl { background-color: #B45309; color: #FFFFFF; font-size: 9pt; font-weight: bold; }
  .sub-dept { background-color: #E0F2FE; color: #0369A1; font-weight: 800; font-size: 9pt; }
  .sub-ctrl { background-color: #FEF3C7; color: #92400E; font-weight: 800; font-size: 9pt; }
  .col-seq { background-color: #F1F5F9; font-weight: bold; }
  .col-id { font-weight: 900; color: #1E3A8A; font-size: 10pt; }
  .col-name { text-align: right !important; padding-right: 8px !important; font-weight: bold; }
  .col-level { color: #475569; font-weight: 600; }
  .col-cw { background-color: #F0F9FF; font-weight: bold; }
  .col-tot { background-color: #FEF9C3; font-weight: 900; color: #854D0E; font-size: 10pt; }
  .stats-table { width: 100%; border-collapse: collapse; margin-top: 12px; background-color: #F8FAFC; }
  .stats-table td { border: 1pt solid #1E3A8A; padding: 7px 4px; text-align: center; font-weight: bold; }
  .signatures-table { width: 100%; border-collapse: collapse; margin-top: 18px; }
  .signatures-table td { border: 1pt solid #CBD5E1; padding: 8px; background-color: #F8FAFC; text-align: center; vertical-align: top; font-weight: bold; font-size: 10pt; }
''',
    ));

    sb.writeln('<div class="report-frame" dir="rtl">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف رصد الدرجات النهائي (شيت الرصد 100 درجة)',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'مقرر: ${course.name} (${course.code}) - ${course.courseTypeLabel}',
      badgeLabel:
          'القسم: ${departmentFilter == null || departmentFilter == "ALL" ? course.departmentLabel : departmentFilter}',
      badgeColor: '#1E3A8A',
    ));

    sb.writeln('<table class="meta-table" width="100%" dir="rtl"><tr>');
    sb.writeln('<td width="22%">الفرقة: <span>${_cfg.levelNameAr}</span></td>');
    sb.writeln(
        '<td width="30%">المادة: <span>${course.name}</span> (${course.code})</td>');
    sb.writeln(
        '<td width="22%">القسم: <span>${departmentFilter == null || departmentFilter == "ALL" ? course.departmentLabel : departmentFilter}</span></td>');
    sb.writeln(
        '<td width="26%">القائم بالتدريس: <span>${course.instructor}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table class="main-table" width="100%" dir="rtl"><thead>');
    sb.writeln('<tr>');
    sb.writeln('<th rowspan="2" width="5%" class="th-sec col-seq">م</th>');
    sb.writeln(
        '<th rowspan="2" width="12%" class="th-sec col-id">رقم الجلوس</th>');
    sb.writeln(
        '<th rowspan="2" width="33%" class="th-sec col-name">اسم الطالب</th>');
    sb.writeln(
        '<th rowspan="2" width="15%" class="th-sec col-level">المستوى</th>');
    sb.writeln('<th width="12%" class="th-dept">بيانات القسم</th>');
    sb.writeln(
        '<th colspan="2" width="23%" class="th-ctrl">بيانات الكنترول</th>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln('<th width="12%" class="sub-dept">أعمال السنة: 40</th>');
    sb.writeln('<th width="11%" class="sub-ctrl">التحريري: 60</th>');
    sb.writeln('<th width="12%" class="sub-ctrl">المجموع: 100</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final g = courseGrades[st.id];
      final hasG = g != null;

      final graceNote = (hasG && g.hasGraceMarks)
          ? ' <span style="font-size:7.5pt; color:#B45309;">(+${g.graceMarksAdded.toStringAsFixed(0)} رأفة)</span>'
          : '';
      final rowBg = (i % 2 == 1) ? ' style="background-color:#F8FAFC;"' : '';
      final cwDisplay = (hasG && g.hasCoursework)
          ? g.courseworkTotal40
              .toStringAsFixed(1)
              .replaceAll(RegExp(r'\.0$'), '')
          : '';
      final totDisplay = (hasG && (g.hasCoursework || g.written60 != null))
          ? g.total100.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')
          : '';

      sb.writeln('<tr$rowBg>');
      sb.writeln('<td class="col-seq">${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td class="col-level">${st.levelLabel}</td>');
      sb.writeln('<td class="col-cw">$cwDisplay</td>');
      sb.writeln('<td>${_formatWrittenCell(g)}</td>');
      sb.writeln(
          '<td class="col-tot" data-excel-sum-prev="2">$totDisplay$graceNote</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<table class="stats-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="16%"><div style="font-size:12pt; font-weight:900; color:#1E3A8A;">${filtered.length}</div><div style="font-size:8.5pt; color:#64748B;">المقيدون</div></td>');
    sb.writeln(
        '<td width="16%"><div style="font-size:12pt; font-weight:900; color:#1E3A8A;">$totalAttended</div><div style="font-size:8.5pt; color:#64748B;">الحضور</div></td>');
    sb.writeln(
        '<td width="18%"><div style="font-size:12pt; font-weight:900; color:#64748B;">$absentOrExemptCount</div><div style="font-size:8.5pt; color:#64748B;">الغياب/الأعذار</div></td>');
    sb.writeln(
        '<td width="16%"><div style="font-size:12pt; font-weight:900; color:#059669;">$passedCount</div><div style="font-size:8.5pt; color:#64748B;">الناجحون</div></td>');
    sb.writeln(
        '<td width="16%"><div style="font-size:12pt; font-weight:900; color:#DC2626;">$failedCount</div><div style="font-size:8.5pt; color:#64748B;">الراسبون</div></td>');
    sb.writeln(
        '<td width="18%"><div style="font-size:12pt; font-weight:900; color:#D97706;">$passRate%</div><div style="font-size:8.5pt; color:#64748B;">نسبة النجاح</div></td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table class="signatures-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="33%"><div style="font-size:8.5pt; color:#64748B;">أستاذ المادة</div><div style="font-size:10.5pt; font-weight:900;">${course.instructor}</div><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td width="34%"><div style="font-size:8.5pt; color:#64748B;">وكيل الكلية لشئون التعليم والطلاب</div><div style="font-size:10.5pt; font-weight:900;">${_cfg.viceDeanName}</div><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td width="33%"><div style="font-size:8.5pt; color:#64748B;">رئيس الكنترول</div><div style="font-size:10.5pt; font-weight:900;">${_cfg.controlHeadName}</div><br>التوقيع: ........................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</div>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 4. بطاقات أرقام الجلوس للمقاعد
  // =========================================================================
  static String buildDeskSeatingSlipsHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
    List<ExamHallConfig>? committees,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? students
            : students.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final slices = computeCommitteeSlices(
      students: filtered,
      committees: committees,
    );
    final Map<int, String> studentHallMap = {};
    for (final sl in slices) {
      final bld =
          sl.building.trim().isNotEmpty ? ' (${sl.building.trim()})' : '';
      for (final st in sl.students) {
        studentHallMap[st.id] = '${sl.name}$bld';
      }
    }

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'بطاقات أرقام جلوس ومقاعد الامتحان - ${_cfg.levelNameAr}',
      isLandscape: false,
      marginMm: 8.0,
      extraStyles: '''
  .cards-layout-table { width: 100%; border: none; border-collapse: separate; border-spacing: 8px; }
  .cards-layout-table > tbody > tr > td.card-slot { width: 50%; vertical-align: top; border: none; padding: 0; }
  .slip-box { width: 100%; border: 2pt solid #1E3A8A; border-collapse: collapse; background-color: #FFFFFF; }
  .slip-box > tbody > tr > td.slip-inner { padding: 10px; vertical-align: top; }
  .slip-hdr-table { width: 100%; border: none; border-collapse: collapse; border-bottom: 1.5pt solid #1E3A8A; margin-bottom: 6px; }
  .slip-hdr-table td { border: none; vertical-align: middle; padding-bottom: 5px; }
  .seat-badge { background-color: #1E3A8A; color: #FFFFFF; border: 1.5pt solid #F59E0B; padding: 4px 8px; font-size: 11.5pt; font-weight: 900; text-align: center; }
  .student-name { font-size: 11.5pt; font-weight: 900; color: #0F172A; margin-bottom: 2px; }
  .student-meta { font-size: 8.5pt; color: #475569; font-weight: bold; margin-bottom: 6px; }
  .courses-table { width: 100%; border-collapse: collapse; margin-top: 4px; }
  .courses-table th, .courses-table td { border: 0.5pt solid #94A3B8; padding: 2.5px 3px; text-align: center; font-size: 8.5pt; }
  .courses-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }
  .slip-ftr-table { width: 100%; border: none; border-collapse: collapse; margin-top: 6px; border-top: 1pt solid #CBD5E1; }
  .slip-ftr-table td { border: none; padding-top: 4px; font-size: 8pt; font-weight: bold; color: #334155; }
''',
    ));

    String buildSingleSlipCardHtml(StudentRecord st, int index) {
      final hallLabel = studentHallMap[st.id] ??
          _cfg.getHallForCommittee((index ~/ 20) + 1).name;
      final qrSvg = buildVerificationQrSvg(
        'ARISH|SEAT:${st.id}|DEPT:${st.department}|YEAR:$academicYear',
        size: 40,
      );

      final cardSb = StringBuffer();
      cardSb.writeln(
          '<table class="slip-box" width="100%" dir="rtl"><tbody><tr><td class="slip-inner">');
      cardSb
          .writeln('<table class="slip-hdr-table" width="100%" dir="rtl"><tr>');
      cardSb.writeln(
          '<td width="62%" style="text-align:right; font-size:8.5pt; font-weight:900; color:#1E3A8A; line-height:1.3;">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}<br>كنترول ${_cfg.levelNameAr} ($academicYear)<br><span style="color:#0F766E;">المقر: $hallLabel</span></td>');
      cardSb.writeln('<td width="16%" style="text-align:center;">$qrSvg</td>');
      cardSb.writeln(
          '<td width="22%" style="text-align:center;"><div class="seat-badge">جلوس<br>${st.id}</div></td>');
      cardSb.writeln('</tr></table>');

      cardSb.writeln('<div class="student-name">${st.name}</div>');
      cardSb.writeln(
          '<div class="student-meta">الشعبة: <b style="color:#1E3A8A;">${st.department}</b> | الحالة: <b>${st.status}</b> | المستوى: ${_cfg.levelNameAr}</div>');

      cardSb.writeln('<table class="courses-table" width="100%" dir="rtl">');
      cardSb.writeln(
          '<thead><tr><th width="9%">م</th><th width="57%">المقررات المسجلة للطالب</th><th width="21%">الكود</th><th width="13%">الساعات</th></tr></thead><tbody>');

      for (int cIdx = 0; cIdx < st.enrolledCourses.length; cIdx++) {
        final cName = st.enrolledCourses[cIdx];
        final courseObj = courses.isNotEmpty
            ? courses.firstWhere((c) => c.name == cName,
                orElse: () => courses.first)
            : CourseMetadata(
                id: cName,
                name: cName,
                code: '-',
                creditHours: 3,
                instructor: '',
                departments: [],
              );
        cardSb.writeln('<tr>');
        cardSb.writeln(
            '<td style="background-color:#F1F5F9; font-weight:bold;">${cIdx + 1}</td>');
        cardSb.writeln(
            '<td style="text-align:right; padding-right:4px; font-weight:bold;">$cName</td>');
        cardSb.writeln('<td>${courseObj.code}</td>');
        cardSb.writeln('<td>${courseObj.creditHours}</td>');
        cardSb.writeln('</tr>');
      }
      cardSb.writeln('</tbody></table>');

      cardSb
          .writeln('<table class="slip-ftr-table" width="100%" dir="rtl"><tr>');
      cardSb.writeln(
          '<td width="50%" style="text-align:right;">إجمالي الساعات: <b style="color:#1E3A8A;">${st.registeredHours} س</b></td>');
      cardSb.writeln(
          '<td width="50%" style="text-align:left;">رئيس الكنترول: ${_cfg.controlHeadName}</td>');
      cardSb.writeln('</tr></table>');

      cardSb.writeln('</td></tr></tbody></table>');
      return cardSb.toString();
    }

    for (int pageStart = 0; pageStart < filtered.length; pageStart += 4) {
      if (pageStart > 0) {
        sb.writeln('<br clear="all" class="word-page-break" />');
      }
      sb.writeln(
          '<table class="cards-layout-table" width="100%" dir="rtl"><tbody>');

      for (int rowOffset = 0; rowOffset < 4; rowOffset += 2) {
        final idx1 = pageStart + rowOffset;
        final idx2 = idx1 + 1;
        if (idx1 >= filtered.length) break;

        sb.writeln('<tr>');
        sb.writeln(
            '<td class="card-slot">${buildSingleSlipCardHtml(filtered[idx1], idx1)}</td>');
        if (idx2 < filtered.length) {
          sb.writeln(
              '<td class="card-slot">${buildSingleSlipCardHtml(filtered[idx2], idx2)}</td>');
        } else {
          sb.writeln('<td class="card-slot"></td>');
        }
        sb.writeln('</tr>');
      }

      sb.writeln('</tbody></table>');
    }

    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 5. بيان درجات الطالب الفردي الرسمي
  // =========================================================================
  static String buildStudentTranscriptHtml({
    required StudentRecord student,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final summary = DatabaseService.calculateStudentAcademicSummary(student);
    final qrSvg = buildVerificationQrSvg(
      'TRANSCRIPT|ID:${student.id}|CGPA:${summary.liveCgpa.toStringAsFixed(3)}|YEAR:$academicYear',
      size: 54,
    );

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'شهادة بيان درجات - ${student.name}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .cert-frame { width: 100%; border: 3pt double #1E3A8A; border-collapse: collapse; background-color: #FFFFFF; }
  .cert-frame > tbody > tr > td.cert-body { padding: 16px; }
  .hdr-table { width: 100%; border: none; border-collapse: collapse; border-bottom: 2pt solid #1E3A8A; margin-bottom: 12px; }
  .hdr-table td { border: none; vertical-align: middle; padding-bottom: 8px; }
  .seat-card { background-color: #F8FAFC; border: 1.5pt solid #1E3A8A; padding: 6px 10px; text-align: center; font-weight: bold; font-size: 9pt; color: #64748B; }
  .seat-card .id-num { font-size: 14pt; font-weight: 900; color: #1E3A8A; }
  .student-info-table { width: 100%; border-collapse: collapse; background-color: #F8FAFC; margin-bottom: 12px; }
  .student-info-table td { border: 1pt solid #CBD5E1; padding: 5px 8px; font-size: 10pt; text-align: right; }
  .student-info-table .label { color: #64748B; font-weight: bold; background-color: #F1F5F9; }
  .student-info-table .value { color: #0F172A; font-weight: 900; }
  .grades-table { width: 100%; border-collapse: collapse; margin-top: 6px; }
  .grades-table th, .grades-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9.5pt; }
  .grades-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }
  .tot-col { background-color: #FEF9C3; font-weight: 900; color: #854D0E; }
  .grd-a { background-color: #D1FAE5; color: #065F46; font-weight: 900; }
  .grd-b { background-color: #DBEAFE; color: #1E40AF; font-weight: 900; }
  .grd-c { background-color: #E0E7FF; color: #3730A3; font-weight: 900; }
  .grd-d { background-color: #FEF3C7; color: #92400E; font-weight: 900; }
  .grd-f { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }
  .grd-abs { background-color: #F1F5F9; color: #64748B; font-weight: 900; }
  .summary-table { width: 100%; border-collapse: collapse; margin-top: 12px; background-color: #F8FAFC; }
  .summary-table td { border: 1.5pt solid #1E3A8A; padding: 8px 4px; text-align: center; }
  .summary-table .num { font-size: 12.5pt; font-weight: 900; color: #1E3A8A; }
  .summary-table .lbl { font-size: 8.5pt; color: #64748B; font-weight: bold; }
  .cgpa-cell { background-color: #FEF9C3; }
  .cgpa-cell .num { color: #854D0E; }
  .sig-table { width: 100%; border: none; border-collapse: collapse; margin-top: 24px; }
  .sig-table td { border: none; width: 33.3%; text-align: center; font-weight: bold; font-size: 10pt; color: #0F172A; }
''',
    ));

    sb.writeln(
        '<table class="cert-frame" width="100%" dir="rtl"><tbody><tr><td class="cert-body">');

    sb.writeln('<table class="hdr-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="25%" style="text-align:right; font-weight:900; font-size:10.5pt; color:#1E3A8A; line-height:1.4;">${_cfg.universityNameAr}<br>${_cfg.facultyNameAr}<br>كنترول ${_cfg.levelNameAr}</td>');
    sb.writeln(
        '<td width="50%" style="text-align:center;"><h2 style="margin:0; font-size:15pt; font-weight:900; color:#0F172A;">شهادة بيان درجات وتقديرات طالب</h2><p style="margin:4px 0 0; font-size:10.5pt; color:#64748B; font-weight:bold;">عن نتائج $semesterName للعام الجامعي $academicYear</p></td>');
    sb.writeln('<td width="11%" style="text-align:center;">$qrSvg</td>');
    sb.writeln(
        '<td width="14%" style="text-align:center;"><div class="seat-card"><div>رقم الجلوس</div><div class="id-num">${student.id}</div></div></td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table class="student-info-table" width="100%" dir="rtl">');
    sb.writeln(
        '<tr><td width="16%" class="label">اسم الطالب:</td><td width="36%" class="value" style="font-size:11pt; color:#1E3A8A;">${student.name}</td><td width="18%" class="label">رقم الجلوس:</td><td width="30%" class="value">${student.id}</td></tr>');
    sb.writeln(
        '<tr><td class="label">الكلية / القسم:</td><td class="value">${_cfg.facultyNameAr} / شعبة ${student.department}</td><td class="label">حالة القيد:</td><td class="value">${student.status}</td></tr>');
    sb.writeln(
        '<tr><td class="label">المستوى الدراسي:</td><td class="value">${_cfg.levelNameAr} (الساعات المعتمدة)</td><td class="label">الساعات المسجلة بالترم:</td><td class="value">${student.registeredHours} ساعة</td></tr>');
    sb.writeln('</table>');

    sb.writeln(
        '<table class="grades-table" width="100%" dir="rtl"><thead><tr>');
    sb.writeln(
        '<th width="5%">م</th><th width="31%">اسم المقرر الدراسي</th><th width="11%">الكود</th><th width="8%">الساعات</th>');
    sb.writeln(
        '<th width="10%">أعمال سنة<br>(40)</th><th width="9%">تحريري<br>(60)</th><th width="10%">المجموع<br>(100)</th>');
    sb.writeln('<th width="7%">النقاط</th><th width="9%">التقدير</th>');
    sb.writeln('</tr></thead><tbody>');

    double semWeights = 0.0;
    int semRegHoursGpa = 0;
    int semEarnedHours = 0;

    for (int i = 0; i < student.enrolledCourses.length; i++) {
      final cName = student.enrolledCourses[i];
      final courseObj = courses.isNotEmpty
          ? courses.firstWhere((c) => c.name == cName,
              orElse: () => courses.first)
          : CourseMetadata(
              id: cName,
              name: cName,
              code: '-',
              creditHours: 3,
              instructor: '',
              departments: [],
            );
      final g = gradesMap[cName]?[student.id] ?? GradeEntry();

      final cw = g.courseworkTotal40;
      final wr = _formatWrittenCell(g, emptyFallback: '-');
      final tot = g.total100;
      final pts = g.gradePoints;
      final eHrs = g.earnedHours(courseObj.creditHours);
      final wgt = g.courseWeight(courseObj.creditHours);
      final grd = g.letterGrade;

      if (!courseObj.isGeneralRequirement && !g.isExemptFromGpa) {
        semWeights += wgt;
        semRegHoursGpa += courseObj.creditHours;
      }
      semEarnedHours += eHrs;

      String grdClass = 'grd-f';
      if (g.isAbsent || g.isExemptFromGpa || grd == 'Abs') {
        grdClass = 'grd-abs';
      } else if (grd.startsWith('A')) {
        grdClass = 'grd-a';
      } else if (grd.startsWith('B')) {
        grdClass = 'grd-b';
      } else if (grd.startsWith('C')) {
        grdClass = 'grd-c';
      } else if (grd.startsWith('D')) {
        grdClass = 'grd-d';
      }

      final rowBg = (i % 2 == 1) ? ' style="background-color:#F8FAFC;"' : '';
      sb.writeln('<tr$rowBg>');
      sb.writeln(
          '<td style="background-color:#F1F5F9; font-weight:bold;">${i + 1}</td>');
      sb.writeln(
          '<td style="text-align:right; padding-right:8px; font-weight:bold;">$cName</td>');
      sb.writeln('<td>${courseObj.code}</td>');
      sb.writeln('<td>${courseObj.creditHours}</td>');
      sb.writeln('<td>${g.hasCoursework ? cw.toStringAsFixed(0) : "-"}</td>');
      sb.writeln('<td>$wr</td>');
      sb.writeln(
          '<td class="tot-col">${g.written60 != null || g.hasSpecialStatus ? tot.toStringAsFixed(0) : "-"}</td>');
      sb.writeln('<td>$pts</td>');
      sb.writeln('<td class="$grdClass">$grd</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
    final totalCumPoints = student.estimatedPreviousPoints + semWeights;
    final totalCumHoursGpa = student.previousEarnedHours + semRegHoursGpa;
    final totalCumEarned = student.previousEarnedHours + semEarnedHours;
    final newCgpa =
        totalCumHoursGpa > 0 ? (totalCumPoints / totalCumHoursGpa) : 0.0;

    sb.writeln('<table class="summary-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="20%"><div class="lbl">ساعات الفصل المسجلة</div><div class="num">$semRegHoursGpa س</div></td>');
    sb.writeln(
        '<td width="20%"><div class="lbl">ساعات الفصل المكتسبة</div><div class="num">$semEarnedHours س</div></td>');
    sb.writeln(
        '<td width="20%"><div class="lbl">معدل الفصل (GPA)</div><div class="num">${semGpa.toStringAsFixed(3)}</div></td>');
    sb.writeln(
        '<td width="20%"><div class="lbl">إجمالي الساعات المكتسبة</div><div class="num">$totalCumEarned س</div></td>');
    sb.writeln(
        '<td width="20%" class="cgpa-cell"><div class="lbl" style="color:#854D0E;">المعدل التراكمي (CGPA)</div><div class="num">${newCgpa.toStringAsFixed(3)}</div></td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table class="sig-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td><div style="color:#64748B; font-size:8.5pt;">رئيس الكنترول</div><div style="font-size:10.5pt; font-weight:900;">${_cfg.controlHeadName}</div><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td><div style="color:#64748B; font-size:8.5pt;">وكيل الكلية لشئون التعليم والطلاب</div><div style="font-size:10.5pt; font-weight:900;">${_cfg.viceDeanName}</div><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td><div style="color:#64748B; font-size:8.5pt;">يعتمد، عميد الكلية</div><div style="font-size:10.5pt; font-weight:900;">${_cfg.deanName}</div><br>التوقيع: ........................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 6. طباعة جميع شهادات وبيانات الطلاب دفعة واحدة
  // =========================================================================
  static String buildAllStudentsTranscriptsHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String? departmentFilter,
  }) {
    final filtered = List<StudentRecord>.from(
        departmentFilter == null || departmentFilter == 'ALL'
            ? students
            : students.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'شهادات بيان درجات طلاب ${_cfg.levelNameAr}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .cert-frame { width: 100%; border: 3pt double #1E3A8A; border-collapse: collapse; background-color: #FFFFFF; }
  .cert-frame > tbody > tr > td.cert-body { padding: 14px; }
  .hdr-table { width: 100%; border: none; border-collapse: collapse; border-bottom: 2pt solid #1E3A8A; margin-bottom: 10px; }
  .hdr-table td { border: none; vertical-align: middle; padding-bottom: 6px; }
  .seat-card { background-color: #F8FAFC; border: 1.5pt solid #1E3A8A; padding: 5px 8px; text-align: center; font-weight: bold; font-size: 9pt; color: #64748B; }
  .seat-card .id-num { font-size: 13.5pt; font-weight: 900; color: #1E3A8A; }
  .student-info-table { width: 100%; border-collapse: collapse; background-color: #F8FAFC; margin-bottom: 10px; }
  .student-info-table td { border: 1pt solid #CBD5E1; padding: 4px 6px; font-size: 9.5pt; text-align: right; }
  .student-info-table .label { color: #64748B; font-weight: bold; background-color: #F1F5F9; }
  .student-info-table .value { color: #0F172A; font-weight: 900; }
  .grades-table { width: 100%; border-collapse: collapse; margin-top: 6px; }
  .grades-table th, .grades-table td { border: 1pt solid #475569; padding: 4px 3px; text-align: center; vertical-align: middle; font-size: 9pt; }
  .grades-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }
  .tot-col { background-color: #FEF9C3; font-weight: 900; color: #854D0E; }
  .grd-a { background-color: #D1FAE5; color: #065F46; font-weight: 900; }
  .grd-b { background-color: #DBEAFE; color: #1E40AF; font-weight: 900; }
  .grd-c { background-color: #E0E7FF; color: #3730A3; font-weight: 900; }
  .grd-d { background-color: #FEF3C7; color: #92400E; font-weight: 900; }
  .grd-f { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }
  .grd-abs { background-color: #F1F5F9; color: #64748B; font-weight: 900; }
  .summary-table { width: 100%; border-collapse: collapse; margin-top: 10px; background-color: #F8FAFC; }
  .summary-table td { border: 1.5pt solid #1E3A8A; padding: 6px 4px; text-align: center; }
  .summary-table .num { font-size: 11.5pt; font-weight: 900; color: #1E3A8A; }
  .summary-table .lbl { font-size: 8pt; color: #64748B; font-weight: bold; }
  .cgpa-cell { background-color: #FEF9C3; }
  .cgpa-cell .num { color: #854D0E; }
  .sig-table { width: 100%; border: none; border-collapse: collapse; margin-top: 20px; }
  .sig-table td { border: none; width: 33.3%; text-align: center; font-weight: bold; font-size: 9.5pt; color: #0F172A; }
''',
    ));

    for (int stIdx = 0; stIdx < filtered.length; stIdx++) {
      if (stIdx > 0) {
        sb.writeln('<br clear="all" class="word-page-break" />');
      }

      final student = filtered[stIdx];
      final summary = DatabaseService.calculateStudentAcademicSummary(student);
      final qrSvg = buildVerificationQrSvg(
        'TRANSCRIPT|ID:${student.id}|CGPA:${summary.liveCgpa.toStringAsFixed(3)}|YEAR:$academicYear',
        size: 48,
      );

      sb.writeln(
          '<table class="cert-frame" width="100%" dir="rtl"><tbody><tr><td class="cert-body">');

      sb.writeln('<table class="hdr-table" width="100%" dir="rtl"><tr>');
      sb.writeln(
          '<td width="25%" style="text-align:right; font-weight:900; font-size:10pt; color:#1E3A8A; line-height:1.3;">${_cfg.universityNameAr}<br>${_cfg.facultyNameAr}<br>كنترول ${_cfg.levelNameAr}</td>');
      sb.writeln(
          '<td width="50%" style="text-align:center;"><h2 style="margin:0; font-size:14pt; font-weight:900; color:#0F172A;">شهادة بيان درجات وتقديرات طالب</h2><p style="margin:3px 0 0; font-size:10pt; color:#64748B; font-weight:bold;">عن نتائج $semesterName للعام الجامعي $academicYear</p></td>');
      sb.writeln('<td width="11%" style="text-align:center;">$qrSvg</td>');
      sb.writeln(
          '<td width="14%" style="text-align:center;"><div class="seat-card"><div>رقم الجلوس</div><div class="id-num">${student.id}</div></div></td>');
      sb.writeln('</tr></table>');

      sb.writeln('<table class="student-info-table" width="100%" dir="rtl">');
      sb.writeln(
          '<tr><td width="16%" class="label">اسم الطالب:</td><td width="36%" class="value" style="font-size:10.5pt; color:#1E3A8A;">${student.name}</td><td width="18%" class="label">رقم الجلوس:</td><td width="30%" class="value">${student.id}</td></tr>');
      sb.writeln(
          '<tr><td class="label">الكلية / القسم:</td><td class="value">${_cfg.facultyNameAr} / شعبة ${student.department}</td><td class="label">حالة القيد:</td><td class="value">${student.status}</td></tr>');
      sb.writeln(
          '<tr><td class="label">المستوى الدراسي:</td><td class="value">${_cfg.levelNameAr} (الساعات المعتمدة)</td><td class="label">الساعات المسجلة بالترم:</td><td class="value">${student.registeredHours} ساعة</td></tr>');
      sb.writeln('</table>');

      sb.writeln(
          '<table class="grades-table" width="100%" dir="rtl"><thead><tr>');
      sb.writeln(
          '<th width="5%">م</th><th width="31%">اسم المقرر الدراسي</th><th width="11%">الكود</th><th width="8%">الساعات</th>');
      sb.writeln(
          '<th width="10%">أعمال سنة<br>(40)</th><th width="9%">تحريري<br>(60)</th><th width="10%">المجموع<br>(100)</th>');
      sb.writeln('<th width="7%">النقاط</th><th width="9%">التقدير</th>');
      sb.writeln('</tr></thead><tbody>');

      double semWeights = 0.0;
      int semRegHoursGpa = 0;
      int semEarnedHours = 0;

      for (int i = 0; i < student.enrolledCourses.length; i++) {
        final cName = student.enrolledCourses[i];
        final courseObj = courses.isNotEmpty
            ? courses.firstWhere((c) => c.name == cName,
                orElse: () => courses.first)
            : CourseMetadata(
                id: cName,
                name: cName,
                code: '-',
                creditHours: 3,
                instructor: '',
                departments: [],
              );
        final g = gradesMap[cName]?[student.id] ?? GradeEntry();

        final cw = g.courseworkTotal40;
        final wr = _formatWrittenCell(g, emptyFallback: '-');
        final tot = g.total100;
        final pts = g.gradePoints;
        final eHrs = g.earnedHours(courseObj.creditHours);
        final wgt = g.courseWeight(courseObj.creditHours);
        final grd = g.letterGrade;

        if (!courseObj.isGeneralRequirement && !g.isExemptFromGpa) {
          semWeights += wgt;
          semRegHoursGpa += courseObj.creditHours;
        }
        semEarnedHours += eHrs;

        String grdClass = 'grd-f';
        if (g.isAbsent || g.isExemptFromGpa || grd == 'Abs') {
          grdClass = 'grd-abs';
        } else if (grd.startsWith('A')) {
          grdClass = 'grd-a';
        } else if (grd.startsWith('B')) {
          grdClass = 'grd-b';
        } else if (grd.startsWith('C')) {
          grdClass = 'grd-c';
        } else if (grd.startsWith('D')) {
          grdClass = 'grd-d';
        }

        final rowBg = (i % 2 == 1) ? ' style="background-color:#F8FAFC;"' : '';
        sb.writeln('<tr$rowBg>');
        sb.writeln(
            '<td style="background-color:#F1F5F9; font-weight:bold;">${i + 1}</td>');
        sb.writeln(
            '<td style="text-align:right; padding-right:6px; font-weight:bold;">$cName</td>');
        sb.writeln('<td>${courseObj.code}</td>');
        sb.writeln('<td>${courseObj.creditHours}</td>');
        sb.writeln('<td>${g.hasCoursework ? cw.toStringAsFixed(0) : "-"}</td>');
        sb.writeln('<td>$wr</td>');
        sb.writeln(
            '<td class="tot-col">${g.written60 != null || g.hasSpecialStatus ? tot.toStringAsFixed(0) : "-"}</td>');
        sb.writeln('<td>$pts</td>');
        sb.writeln('<td class="$grdClass">$grd</td>');
        sb.writeln('</tr>');
      }
      sb.writeln('</tbody></table>');

      final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
      final totalCumPoints = student.estimatedPreviousPoints + semWeights;
      final totalCumHoursGpa = student.previousEarnedHours + semRegHoursGpa;
      final totalCumEarned = student.previousEarnedHours + semEarnedHours;
      final newCgpa =
          totalCumHoursGpa > 0 ? (totalCumPoints / totalCumHoursGpa) : 0.0;

      sb.writeln('<table class="summary-table" width="100%" dir="rtl"><tr>');
      sb.writeln(
          '<td width="20%"><div class="lbl">ساعات الفصل</div><div class="num">$semRegHoursGpa س</div></td>');
      sb.writeln(
          '<td width="20%"><div class="lbl">مكتسب الفصل</div><div class="num">$semEarnedHours س</div></td>');
      sb.writeln(
          '<td width="20%"><div class="lbl">معدل الفصل GPA</div><div class="num">${semGpa.toStringAsFixed(3)}</div></td>');
      sb.writeln(
          '<td width="20%"><div class="lbl">مكتسب تراكمي</div><div class="num">$totalCumEarned س</div></td>');
      sb.writeln(
          '<td width="20%" class="cgpa-cell"><div class="lbl" style="color:#854D0E;">المعدل التراكمي CGPA</div><div class="num">${newCgpa.toStringAsFixed(3)}</div></td>');
      sb.writeln('</tr></table>');

      sb.writeln('<table class="sig-table" width="100%" dir="rtl"><tr>');
      sb.writeln(
          '<td><div style="color:#64748B; font-size:8.5pt;">رئيس الكنترول</div><div style="font-size:10pt; font-weight:900;">${_cfg.controlHeadName}</div><br>التوقيع: ........................</td>');
      sb.writeln(
          '<td><div style="color:#64748B; font-size:8.5pt;">وكيل الكلية لشئون التعليم والطلاب</div><div style="font-size:10pt; font-weight:900;">${_cfg.viceDeanName}</div><br>التوقيع: ........................</td>');
      sb.writeln(
          '<td><div style="color:#64748B; font-size:8.5pt;">يعتمد، عميد الكلية</div><div style="font-size:10pt; font-weight:900;">${_cfg.deanName}</div><br>التوقيع: ........................</td>');
      sb.writeln('</tr></table>');

      sb.writeln('</td></tr></tbody></table>');
    }

    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 7. شيت النتيجة العام الشامل (بمعادلات Excel الحية المطابقة لشيت نتيجة تانية)
  // =========================================================================
  static String buildMasterResultExcelHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final deptCourses = department == 'ALL'
        ? courses
        : courses.where((c) => c.departments.contains(department)).toList();

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>شيت نتيجة ${_cfg.levelNameAr}</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln('table { border-collapse: collapse; table-layout: fixed; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 3px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 12pt; font-weight: bold; height: 30px; }');
    sb.writeln(
        '.hdr-student { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 11pt; border: 1pt solid #0F172A; }');
    sb.writeln(
        '.hdr-prev { background-color: #334155; color: #FFFFFF; font-weight: bold; font-size: 11pt; border: 1pt solid #1E293B; }');
    sb.writeln(
        '.hdr-course-cs { background-color: #1D4ED8; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #1E3A8A; }');
    sb.writeln(
        '.hdr-course-is { background-color: #0D9488; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #0F766E; }');
    sb.writeln(
        '.hdr-course-it { background-color: #D97706; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #B45309; }');
    sb.writeln(
        '.hdr-course-gen { background-color: #475569; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; border: 1pt solid #334155; }');
    sb.writeln(
        '.hdr-final { background-color: #B45309; color: #FFFFFF; font-weight: bold; font-size: 11pt; border: 1pt solid #78350F; }');
    sb.writeln(
        '.sub-hdr { background-color: #F1F5F9; color: #1E293B; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '.sub-hdr-tot { background-color: #E2E8F0; color: #0F172A; font-weight: bold; font-size: 9.5pt; }');
    sb.writeln(
        '.grd-a { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.grd-b { background-color: #DBEAFE; color: #1E40AF; font-weight: bold; }');
    sb.writeln(
        '.grd-c { background-color: #E0E7FF; color: #3730A3; font-weight: bold; }');
    sb.writeln(
        '.grd-d { background-color: #FEF3C7; color: #92400E; font-weight: bold; }');
    sb.writeln(
        '.grd-f { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln(
        '.grd-abs { background-color: #F1F5F9; color: #64748B; font-weight: bold; }');
    sb.writeln(
        '.cgpa-cell { background-color: #FEF9C3; color: #854D0E; font-weight: 900; font-size: 11pt; border: 1.5pt solid #CA8A04; mso-number-format: "0\\.000"; }');
    sb.writeln(
        '.gpa-cell { background-color: #F8FAFC; color: #1E3A8A; font-weight: bold; mso-number-format: "0\\.000"; }');
    sb.writeln('.num-cell { mso-number-format: "0\\.0"; }');
    sb.writeln('.int-cell { mso-number-format: "0"; }');
    sb.writeln(
        '.text-cell { mso-number-format: "\\@"; text-align: right; padding-right: 6px; }');
    sb.writeln('</style></head><body>');

    final totalCols = 8 + (deptCourses.length * 7) + 7;

    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-subtitle">شيت رصد درجات ونتيجة طلاب ${_cfg.levelNameAr} (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');

    sb.writeln('<tr>');
    sb.writeln('<th colspan="4" class="hdr-student">بيانات الطالب</th>');
    sb.writeln(
        '<th colspan="4" class="hdr-prev">الموقف الأكاديمي التراكمي السابق</th>');
    for (final c in deptCourses) {
      final courseHdrClass = c.isGeneralRequirement
          ? 'hdr-course-gen'
          : (c.departments.contains('CS') && c.departments.length == 1
              ? 'hdr-course-cs'
              : (c.departments.contains('IS') && c.departments.length == 1
                  ? 'hdr-course-is'
                  : (c.departments.contains('IT') && c.departments.length == 1
                      ? 'hdr-course-it'
                      : 'hdr-student')));
      sb.writeln(
          '<th colspan="7" class="$courseHdrClass">${c.name} (${c.code})</th>');
    }
    sb.writeln(
        '<th colspan="7" class="hdr-final">الموقف الفصلي والمجمع النهائي بعد الترم</th>');
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'حالة القيد',
      'نقاط سابقة',
      'ساعات مسجلة',
      'ساعات مكتسبة',
      'المعدل السابق'
    ]) {
      sb.writeln('<th class="sub-hdr">$h</th>');
    }

    for (final c in deptCourses) {
      for (final h in [
        'أعمال (40)',
        'تحريري (60)',
        'المجموع (100)',
        'النقاط',
        'ساعات (${c.creditHours})',
        'الوزن',
        'التقدير'
      ]) {
        final isTot = h.contains('المجموع');
        sb.writeln('<th class="${isTot ? "sub-hdr-tot" : "sub-hdr"}">$h</th>');
      }
    }

    for (final h in [
      'أوزان الفصل',
      'ساعات الفصل',
      'مكتسب الفصل',
      'معدل الفصل (GPA)',
      'نقاط تراكمية',
      'مكتسب تراكمي',
      'المعدل العام (CGPA)'
    ]) {
      final isFinalCgpa = h.contains('CGPA');
      sb.writeln(
          '<th class="${isFinalCgpa ? "hdr-final" : "sub-hdr-tot"}">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    final double writtenPassMin = _cfg.writtenPassThreshold;
    final double coursePassMin = _cfg.minCoursePassTotal;

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      // الصف الأول للبيانات في Excel هو الصف 5 (بعد 4 صفوف ترويسة)
      final int excelRow = i + 5;
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      sb.writeln('<tr $rowBg>');
      sb.writeln('<td class="int-cell">${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#1E3A8A;">${st.id}</td>');
      sb.writeln(
          '<td class="text-cell" style="font-weight:bold;">${st.name}</td>');
      sb.writeln('<td>${st.status}</td>');
      sb.writeln(
          '<td class="num-cell">${st.estimatedPreviousPoints.toStringAsFixed(1)}</td>');
      sb.writeln('<td class="int-cell">${st.previousEarnedHours}</td>');
      sb.writeln('<td class="int-cell">${st.previousEarnedHours}</td>');
      sb.writeln(
          '<td class="gpa-cell">${st.previousCgpa.toStringAsFixed(3)}</td>');

      final List<String> semWeightCells = [];
      final List<String> semRegHourCells = [];
      final List<String> semEarnedHourCells = [];

      for (int cIdx = 0; cIdx < deptCourses.length; cIdx++) {
        final course = deptCourses[cIdx];
        final isEnrolled = st.enrolledCourses.contains(course.name);
        final int baseCol = 9 + (cIdx * 7);
        final String colCw = _excelColLetter(baseCol);
        final String colWr = _excelColLetter(baseCol + 1);
        final String colTot = _excelColLetter(baseCol + 2);
        final String colPts = _excelColLetter(baseCol + 3);
        final String colHrs = _excelColLetter(baseCol + 4);
        final String colWgt = _excelColLetter(baseCol + 5);

        if (isEnrolled) {
          final g = gradesMap[course.name]?[st.id] ?? GradeEntry();
          final wrText = _formatWrittenCell(g);
          final grd = g.letterGrade;
          final bool isGeneral =
              course.isGeneralRequirement || course.courseType == 'GENERAL';

          String grdClass = 'grd-f';
          if (grd == 'Abs' || g.isAbsent || g.isExemptFromGpa || grd == '-') {
            grdClass = 'grd-abs';
          } else if (grd.startsWith('A')) {
            grdClass = 'grd-a';
          } else if (grd.startsWith('B')) {
            grdClass = 'grd-b';
          } else if (grd.startsWith('C')) {
            grdClass = 'grd-c';
          } else if (grd.startsWith('D')) {
            grdClass = 'grd-d';
          }

          final graceExtra = g.hasGraceMarks ? '+${g.graceMarksAdded}' : '';
          final cwDisplay = g.hasCoursework
              ? g.courseworkTotal40
                  .toStringAsFixed(1)
                  .replaceAll(RegExp(r'\.0$'), '')
              : '0';
          final totFormula =
              '=IF(COUNT($colCw$excelRow:$colWr$excelRow)=0,"",SUM($colCw$excelRow:$colWr$excelRow)$graceExtra)';
          final passCond =
              'AND(ISNUMBER($colWr$excelRow),$colWr$excelRow>=$writtenPassMin,$colTot$excelRow>=$coursePassMin)';
          final ptsFormula = isGeneral
              ? '=0'
              : '=IF($passCond,IF($colTot$excelRow>=97,4,IF($colTot$excelRow>=93,4,IF($colTot$excelRow>=89,3.7,IF($colTot$excelRow>=84,3.3,IF($colTot$excelRow>=80,3,IF($colTot$excelRow>=76,2.7,IF($colTot$excelRow>=73,2.3,IF($colTot$excelRow>=70,2,IF($colTot$excelRow>=67,1.7,IF($colTot$excelRow>=64,1.3,1)))))))))),0)';
          final hrsFormula = '=IF($passCond,${course.creditHours},0)';
          final wgtFormula =
              isGeneral ? '=0' : '=$colPts$excelRow*$colHrs$excelRow';

          const q = '"';
          final grdFormula =
              '=IF($colWr$excelRow=${q}${q},${q}-${q},IF($colWr$excelRow=${q}غ${q},${q}Abs${q},IF(OR($colWr$excelRow=${q}IC${q},$colWr$excelRow=${q}W${q}),$colWr$excelRow,IF($colWr$excelRow=${q}م.غ${q},${q}F (غش)${q},IF($passCond,LOOKUP($colTot$excelRow,{60,64,67,70,73,76,80,84,89,93,97},{${q}D${q},${q}D+${q},${q}C-${q},${q}C${q},${q}C+${q},${q}B-${q},${q}B${q},${q}B+${q},${q}A-${q},${q}A${q},${q}A+${q}}),${q}F${q})))))';

          sb.writeln('<td class="num-cell">$cwDisplay</td>');
          sb.writeln('<td>$wrText</td>');
          sb.writeln(
              '<td style="font-weight:bold; background-color:#F1F5F9;">$totFormula</td>');
          sb.writeln('<td class="num-cell">$ptsFormula</td>');
          sb.writeln('<td class="int-cell">$hrsFormula</td>');
          sb.writeln('<td class="num-cell">$wgtFormula</td>');
          sb.writeln('<td class="$grdClass">$grdFormula</td>');

          if (!isGeneral && !g.isExemptFromGpa) {
            semWeightCells.add('$colWgt$excelRow');
            semRegHourCells.add('${course.creditHours}');
          }
          semEarnedHourCells.add('$colHrs$excelRow');
        } else {
          sb.writeln('<td style="color:#CBD5E1;">-</td>' * 7);
        }
      }

      final int summaryBaseCol = 9 + (deptCourses.length * 7);
      final String colSemWgt = _excelColLetter(summaryBaseCol);
      final String colSemReg = _excelColLetter(summaryBaseCol + 1);
      final String colSemEarn = _excelColLetter(summaryBaseCol + 2);
      final String colCumPts = _excelColLetter(summaryBaseCol + 4);

      final String semWgtFormula =
          semWeightCells.isEmpty ? '=0' : '=SUM(${semWeightCells.join(",")})';
      final String semRegFormula =
          semRegHourCells.isEmpty ? '=0' : '=${semRegHourCells.join("+")}';
      final String semEarnFormula = semEarnedHourCells.isEmpty
          ? '=0'
          : '=SUM(${semEarnedHourCells.join(",")})';
      final String semGpaFormula =
          '=IF($colSemReg$excelRow>0,$colSemWgt$excelRow/$colSemReg$excelRow,0)';
      final String cumPtsFormula = '=E$excelRow+$colSemWgt$excelRow';
      final String cumEarnFormula = '=G$excelRow+$colSemEarn$excelRow';
      final String cgpaFormula =
          '=IF((F$excelRow+$colSemReg$excelRow)>0,$colCumPts$excelRow/(F$excelRow+$colSemReg$excelRow),0)';

      sb.writeln(
          '<td class="num-cell" style="font-weight:bold;">$semWgtFormula</td>');
      sb.writeln('<td class="int-cell">$semRegFormula</td>');
      sb.writeln('<td class="int-cell">$semEarnFormula</td>');
      sb.writeln('<td class="gpa-cell">$semGpaFormula</td>');
      sb.writeln('<td class="num-cell">$cumPtsFormula</td>');
      sb.writeln(
          '<td class="int-cell" style="font-weight:bold;">$cumEarnFormula</td>');
      sb.writeln('<td class="cgpa-cell">$cgpaFormula</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">أعضاء الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlMember1Name}</span><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlMember2Name}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:12px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:12pt; font-weight:bold; color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:12px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الجامعة</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F172A;">${_cfg.presidentName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  static int studentHours(int prev, int current) => prev + current;

  static void printDocument(String htmlContent) {
    printHtmlDocument(htmlContent: htmlContent);
  }

  static void downloadDocument({
    required String content,
    required String fileName,
    required String mimeType,
  }) {
    downloadFile(content: content, fileName: fileName, mimeType: mimeType);
  }

  /// 8. توليد شيت رصد فارغ لدكتور المادة CSV
  static String generateCourseGradingTemplateCsv({
    required CourseMetadata course,
    required List<StudentRecord> students,
  }) {
    final sb = StringBuffer();
    sb.write('\uFEFF');
    sb.writeln(
        'رقم الجلوس,اسم الطالب,الشعبة,حضور (5),عملي (10),ميدترم (15),شفهي (10),تحريري (60)');
    for (final st in students) {
      sb.writeln('${st.id},"${st.name}",${st.department},,,,,');
    }
    return sb.toString();
  }

  /// 9. محرك تحليل وقراءة درجات الطلاب آلياً من ملف CSV أو Excel أو اللصق المباشر
  static Map<int, GradeEntry> parseGradesFromText(String rawText) {
    final Map<int, GradeEntry> parsed = {};
    if (rawText.trim().isEmpty) return parsed;

    String? parseSpecialToken(String token) {
      final clean = token.trim();
      final upper = clean.toUpperCase();
      if (clean == 'غ' || clean == 'غياب' || upper == 'ABS') return 'غ';
      if (upper == 'IC') return 'IC';
      if (upper == 'W') return 'W';
      if (clean == 'م.غ' || clean == 'غش') return 'م.غ';
      return null;
    }

    if (rawText.contains('<tr') || rawText.contains('<table')) {
      final rowRegex =
          RegExp(r'<tr[^>]*>(.*?)<\/tr>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<t[dh][^>]*>(.*?)<\/t[dh]>',
          dotAll: true, caseSensitive: false);
      final tagStripRegex = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(rawText)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex
            .allMatches(rowContent)
            .map((m) => _cleanCellText(
                (m.group(1) ?? '').replaceAll(tagStripRegex, '')))
            .toList();

        if (cells.length < 5) continue;

        if (cells.any((c) =>
            c.contains('الجلوس') ||
            c.contains('الطالب') ||
            c.contains('المقرر') ||
            c.contains('أعمال السنة'))) {
          continue;
        }

        int? sid = _extractInt(cells[0]);
        int offset = 0;
        if (cells.length > 1) {
          final maybeId = _extractInt(cells[1]);
          if (maybeId != null && maybeId >= 100) {
            sid = maybeId;
            offset = 1;
          }
        }

        if (sid == null || sid < 100) continue;

        // دعم استلام كشف رصد الدرجات النهائي (100): [م, رقم الجلوس, الاسم, المستوى, أعمال السنة 40, التحريري 60, المجموع 100]
        if (cells.length >= 6 && cells.length <= 8 && offset == 1) {
          final cwRaw = cells[4].replaceAll(',', '.');
          final cwDirect = double.tryParse(cwRaw);
          final wrToken = cells[5].replaceAll(',', '.');
          final stToken = parseSpecialToken(wrToken);
          final wrScore = stToken == null ? double.tryParse(wrToken) : null;

          if (cwDirect != null || wrScore != null || stToken != null) {
            parsed[sid] = GradeEntry(
              directCoursework40: cwDirect?.clamp(0, 40).toDouble(),
              written60: wrScore?.clamp(0, 60).toDouble(),
              specialStatus: stToken,
            );
            continue;
          }
        }

        double? att;
        double? prac;
        double? mid;
        double? oral;
        double? written;
        String? status;

        if (cells.length > offset + 3) {
          att = double.tryParse(cells[offset + 3]);
        }
        if (cells.length > offset + 4) {
          prac = double.tryParse(cells[offset + 4]);
        }
        if (cells.length > offset + 5) {
          mid = double.tryParse(cells[offset + 5]);
        }
        if (cells.length > offset + 6) {
          oral = double.tryParse(cells[offset + 6]);
        }

        double? directCw40;
        if (att == null &&
            prac == null &&
            mid == null &&
            oral == null &&
            cells.length > offset + 7) {
          directCw40 = double.tryParse(cells[offset + 7]);
        }

        if (cells.length > offset + 8) {
          final wrToken = cells[offset + 8];
          status = parseSpecialToken(wrToken);
          if (status == null) {
            written = double.tryParse(wrToken);
          }
        }

        parsed[sid] = GradeEntry(
          attendance5: att,
          practical10: prac,
          midterm15: mid,
          oral10: oral,
          directCoursework40: directCw40?.clamp(0, 40).toDouble(),
          written60: written,
          specialStatus: status,
        );
      }

      if (parsed.isNotEmpty) return parsed;
    }

    if (rawText.toLowerCase().contains('<workbook') &&
        rawText.toLowerCase().contains('<row')) {
      final rowRegex =
          RegExp(r'<row[^>]*>(.*?)<\/row>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(
          r'<cell[^>]*>.*?<data[^>]*>(.*?)<\/data>.*?<\/cell>',
          dotAll: true,
          caseSensitive: false);
      final tagStripRegex = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(rawText)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex
            .allMatches(rowContent)
            .map((m) => (m.group(1) ?? '').replaceAll(tagStripRegex, '').trim())
            .toList();
        if (cells.length < 5) continue;

        final sid = int.tryParse(cells[1]);
        if (sid == null || sid < 100) continue;

        if (cells.length >= 6 && cells.length <= 8) {
          final cwDirect = double.tryParse(cells[4]);
          final wrToken = cells[5];
          final stToken = parseSpecialToken(wrToken);
          final wrScore = stToken == null ? double.tryParse(wrToken) : null;
          if (cwDirect != null || wrScore != null || stToken != null) {
            parsed[sid] = GradeEntry(
              directCoursework40: cwDirect?.clamp(0, 40).toDouble(),
              written60: wrScore?.clamp(0, 60).toDouble(),
              specialStatus: stToken,
            );
          }
        }
      }
      if (parsed.isNotEmpty) return parsed;
    }

    final lines = rawText.split('\n');
    String sep = ',';
    if (lines.first.contains('\t')) {
      sep = '\t';
    } else if (lines.first.contains(';')) {
      sep = ';';
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.contains('جلوس') ||
          line.contains('ID') ||
          line.contains('اسم') ||
          line.contains('حضور') ||
          line.contains('تحريري')) {
        continue;
      }

      final parts =
          line.split(sep).map((p) => p.trim().replaceAll('"', '')).toList();
      if (parts.length < 2) continue;

      int? sid = int.tryParse(parts[0]);
      int dataStartIndex = 1;

      if (sid == null || sid < 100) {
        if (parts.length > 2) {
          final maybeId = int.tryParse(parts[1]);
          if (maybeId != null && maybeId >= 100) {
            sid = maybeId;
            dataStartIndex = 2;
          }
        }
      }

      if (sid == null) continue;

      if (parts.length >= 10 && sid >= 100) {
        final att = double.tryParse(parts[4]);
        final prac = double.tryParse(parts[5]);
        final mid = double.tryParse(parts[6]);
        final oral = double.tryParse(parts[7]);
        final directCw40 =
            (att == null && prac == null && mid == null && oral == null)
                ? double.tryParse(parts[8])
                : null;
        final wrToken = parts[9];
        final status = parseSpecialToken(wrToken);
        final written = status == null ? double.tryParse(wrToken) : null;

        parsed[sid] = GradeEntry(
          attendance5: att,
          practical10: prac,
          midterm15: mid,
          oral10: oral,
          directCoursework40: directCw40?.clamp(0, 40).toDouble(),
          written60: written,
          specialStatus: status,
        );
        continue;
      }

      final List<String> gradeTokens = [];
      for (int i = dataStartIndex; i < parts.length; i++) {
        final token = parts[i];
        final isNum = double.tryParse(token) != null;
        final isSpecial = parseSpecialToken(token) != null;
        if (isNum || isSpecial || token.isEmpty) {
          gradeTokens.add(token);
        }
      }

      if (gradeTokens.isEmpty) continue;

      double? att;
      double? prac;
      double? mid;
      double? oral;
      double? written;
      String? status;

      if (gradeTokens.length >= 5) {
        att = double.tryParse(gradeTokens[0]);
        prac = double.tryParse(gradeTokens[1]);
        mid = double.tryParse(gradeTokens[2]);
        oral = double.tryParse(gradeTokens[3]);
        if (gradeTokens.length >= 6) {
          final directCw40 =
              (att == null && prac == null && mid == null && oral == null)
                  ? double.tryParse(gradeTokens[4])
                  : null;
          final wrToken = gradeTokens[5];
          status = parseSpecialToken(wrToken);
          if (status == null) {
            written = double.tryParse(wrToken);
          }
          parsed[sid] = GradeEntry(
            attendance5: att,
            practical10: prac,
            midterm15: mid,
            oral10: oral,
            directCoursework40: directCw40?.clamp(0, 40).toDouble(),
            written60: written,
            specialStatus: status,
          );
          continue;
        }
        final wrToken = gradeTokens[4];
        status = parseSpecialToken(wrToken);
        if (status == null) {
          written = double.tryParse(wrToken);
        }
      } else if (gradeTokens.length == 2 || gradeTokens.length == 3) {
        final cw = double.tryParse(gradeTokens[0]);
        final wrToken = gradeTokens[1];
        status = parseSpecialToken(wrToken);
        if (status == null) {
          written = double.tryParse(wrToken);
        }
        parsed[sid] = GradeEntry(
          directCoursework40: cw?.clamp(0, 40).toDouble(),
          written60: written?.clamp(0, 60).toDouble(),
          specialStatus: status,
        );
        continue;
      }

      parsed[sid] = GradeEntry(
        attendance5: att,
        practical10: prac,
        midterm15: mid,
        oral10: oral,
        written60: written,
        specialStatus: status,
      );
    }
    return parsed;
  }

  static Future<String?> pickFileContent() async {
    return await pickTextFile();
  }

  // =========================================================================
  // 10. شيت حصر وتصنيف طلاب الفرقة
  // =========================================================================
  static String buildStudentsCensusExcelHtml({
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final freshCount = filtered.where((s) => s.status == 'مستجد').length;
    final retainedCount = filtered.where((s) => s.status != 'مستجد').length;
    final totalEarnedHours =
        filtered.fold<int>(0, (sum, s) => sum + s.previousEarnedHours);
    final avgEarnedHours = filtered.isNotEmpty
        ? (totalEarnedHours / filtered.length).toStringAsFixed(1)
        : '0';

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>حصر طلاب ${_cfg.levelNameAr}</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.kpi-cell { background-color: #F8FAFC; font-weight: bold; font-size: 11pt; color: #1E3A8A; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; font-size: 9.5pt; }');
    sb.writeln(
        '.dept-badge { background-color: #DBEAFE; color: #1E40AF; font-weight: bold; }');
    sb.writeln(
        '.status-fresh { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.status-retained { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln(
        '.gpa-safe { background-color: #ECFDF5; color: #047857; font-weight: bold; }');
    sb.writeln(
        '.gpa-prob { background-color: #FEF2F2; color: #B91C1C; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="10" class="hdr-subtitle">حصر وتصنيف طلاب ${_cfg.levelNameAr} (شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec">المؤشرات العامة لحصر القيد</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي المقيدين</td><td class="kpi-cell">${filtered.length} طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">المستجدون</td><td class="kpi-cell" style="color:#059669;">$freshCount طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">الباقون للإعادة</td><td class="kpi-cell" style="color:#DC2626;">$retainedCount طالب</td>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي الساعات المكتسبة</td><td class="kpi-cell">$totalEarnedHours س</td>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط الساعات المكتسبة</td><td class="kpi-cell">$avgEarnedHours س/طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">الفصل الدراسي</td><td class="kpi-cell">$semesterName</td>');
    sb.writeln('</tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة / القسم',
      'حالة القيد',
      'المستوى الأكاديمي',
      'الساعات المكتسبة',
      'الساعات المسجلة',
      'المعدل التراكمي السابق (CGPA)',
      'الموقف الأكاديمي'
    ]) {
      sb.writeln('<th class="th-sec">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final statusClass =
          st.status == 'مستجد' ? 'status-fresh' : 'status-retained';
      final gpaClass = st.previousCgpa >= 2.0 ? 'gpa-safe' : 'gpa-prob';
      final standingText =
          st.previousCgpa >= 2.0 ? 'وضع أكاديمي منتظم' : 'إنذار أكاديمي';

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#1E3A8A;">${st.id}</td>');
      sb.writeln(
          '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
      sb.writeln('<td class="dept-badge">${st.department}</td>');
      sb.writeln('<td class="$statusClass">${st.status}</td>');
      sb.writeln('<td>${st.levelLabel}</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${st.previousEarnedHours}</td>');
      sb.writeln('<td>${st.registeredHours}</td>');
      sb.writeln(
          '<td class="$gpaClass" style="mso-number-format:&quot;0.000&quot;;">${st.previousCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td class="$gpaClass">$standingText</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 11. دليل المقررات الشامل متعدد الشيتات
  // =========================================================================
  static String buildCoursesCatalogExcelHtml({
    required List<CourseMetadata> courses,
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filteredCourses = department == 'ALL'
        ? courses
        : courses.where((c) => c.departments.contains(department)).toList();

    final totalCreditHours =
        filteredCourses.fold<int>(0, (sum, c) => sum + c.creditHours);
    final coreCoursesCount =
        filteredCourses.where((c) => !c.isGeneralRequirement).length;
    final genCoursesCount =
        filteredCourses.where((c) => c.isGeneralRequirement).length;

    final sb = StringBuffer();
    sb.writeln('<?xml version="1.0" encoding="utf-8"?>');
    sb.writeln('<?mso-application progid="Excel.Sheet"?>');
    sb.writeln('<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" '
        'xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet" '
        'xmlns:html="http://www.w3.org/TR/REC-html40">');

    sb.writeln(
        '<DocumentProperties xmlns="urn:schemas-microsoft-com:office:office">');
    sb.writeln('  <Title>دليل المقررات وكشوف قيد الطلاب</Title>');
    sb.writeln(
        '  <Author>كنترول ${_escapeXml(_cfg.facultyNameAr)} - ${_escapeXml(_cfg.universityNameAr)}</Author>');
    sb.writeln('  <Company>${_escapeXml(_cfg.universityNameAr)}</Company>');
    sb.writeln('</DocumentProperties>');

    sb.writeln('<Styles>');
    sb.writeln(
        '  <Style ss:ID="Default" ss:Name="Normal"><Alignment ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/></Style>');
    sb.writeln(
        '  <Style ss:ID="TitleHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="14" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SubHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#F59E0B" ss:Bold="1"/><Interior ss:Color="#0F172A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CourseBanner"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F766E" ss:Bold="1"/><Interior ss:Color="#CCFBF1" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="ThMain"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="ThCourse"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#0F766E" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellReg"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellName"><Alignment ss:Horizontal="Right" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A" ss:Bold="1"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellId"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10.5" ss:Color="#1E3A8A" ss:Bold="1"/><NumberFormat ss:Format="0"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellGpa"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#047857" ss:Bold="1"/><NumberFormat ss:Format="0.000"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellFresh"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#065F46" ss:Bold="1"/><Interior ss:Color="#D1FAE5" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellRetained"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#991B1B" ss:Bold="1"/><Interior ss:Color="#FEE2E2" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CellDept"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E40AF" ss:Bold="1"/><Interior ss:Color="#EFF6FF" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="KpiLbl"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#475569" ss:Bold="1"/><Interior ss:Color="#E2E8F0" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="KpiVal"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#0F766E" ss:Bold="1"/><Interior ss:Color="#F0FDFA" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="StatsBar"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E293B" ss:Bold="1"/><Interior ss:Color="#F1F5F9" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SigBox"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#0F172A" ss:Bold="1"/><Interior ss:Color="#F8FAFC" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('</Styles>');

    sb.writeln('<Worksheet ss:Name="دليل المقررات العام">');
    sb.writeln('  <Table>');
    sb.writeln('    <Column ss:Index="1" ss:Width="35"/>');
    sb.writeln('    <Column ss:Index="2" ss:Width="75"/>');
    sb.writeln('    <Column ss:Index="3" ss:Width="210"/>');
    sb.writeln('    <Column ss:Index="4" ss:Width="65"/>');
    sb.writeln('    <Column ss:Index="5" ss:Width="140"/>');
    sb.writeln('    <Column ss:Index="6" ss:Width="90"/>');
    sb.writeln('    <Column ss:Index="7" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="8" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="9" ss:Width="85"/>');

    sb.writeln(
        '    <Row ss:Height="36"><Cell ss:MergeAcross="8" ss:StyleID="TitleHdr"><Data ss:Type="String">${_escapeXml(_cfg.universityNameAr)} - ${_escapeXml(_cfg.facultyNameAr)}</Data></Cell></Row>');
    sb.writeln(
        '    <Row ss:Height="26"><Cell ss:MergeAcross="8" ss:StyleID="SubHdr"><Data ss:Type="String">دليل وخريطة مقررات ${_escapeXml(_cfg.levelNameAr)} (شعبة ${_escapeXml(department)}) - ${_escapeXml(semesterName)} للعام الجامعي ${_escapeXml(academicYear)}</Data></Cell></Row>');

    sb.writeln('    <Row ss:Height="24">');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="KpiLbl"><Data ss:Type="String">إجمالي المقررات</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="KpiVal"><Data ss:Type="String">${filteredCourses.length} مقرر</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="KpiLbl"><Data ss:Type="String">إجمالي الساعات المعتمدة</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="KpiVal"><Data ss:Type="String">$totalCreditHours ساعة ($coreCoursesCount تخصصي / $genCoursesCount عام)</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('    <Row ss:Height="10"/>');

    sb.writeln('    <Row ss:Height="24">');
    for (final h in [
      'م',
      'كود المقرر',
      'اسم المقرر الدراسي',
      'الساعات',
      'أستاذ المادة',
      'الشعب',
      'نوع المقرر',
      'تاريخ الامتحان',
      'إجمالي المسجلين'
    ]) {
      sb.writeln(
          '      <Cell ss:StyleID="ThCourse"><Data ss:Type="String">$h</Data></Cell>');
    }
    sb.writeln('    </Row>');

    for (int i = 0; i < filteredCourses.length; i++) {
      final c = filteredCourses[i];
      final totalEnr =
          students.where((s) => s.enrolledCourses.contains(c.name)).length;

      sb.writeln('    <Row ss:Height="20">');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellId"><Data ss:Type="String">${_escapeXml(c.code)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(c.name)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${c.creditHours}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.instructor)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(c.departments.join("+"))}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.courseTypeLabel)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="String">${_escapeXml(c.examDate)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellId"><Data ss:Type="Number">$totalEnr</Data></Cell>');
      sb.writeln('    </Row>');
    }

    sb.writeln('    <Row ss:Height="14"/>');
    sb.writeln('    <Row ss:Height="28">');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: ${_escapeXml(_cfg.controlHeadName)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: ${_escapeXml(_cfg.viceDeanName)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">عميد الكلية: ${_escapeXml(_cfg.deanName)}</Data></Cell>');
    sb.writeln('    </Row>');
    sb.writeln('  </Table>');
    sb.writeln(
        '  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
    sb.writeln('</Worksheet>');

    final Set<String> usedSheetNames = {'دليل المقررات العام'.toLowerCase()};

    for (int cIdx = 0; cIdx < filteredCourses.length; cIdx++) {
      final course = filteredCourses[cIdx];
      final enrolled = students
          .where((s) => s.enrolledCourses.contains(course.name))
          .toList()
        ..sort((a, b) => a.id.compareTo(b.id));

      final sheetName = _cleanSheetName(
          '${course.code} - ${course.name}', usedSheetNames, cIdx + 1);

      final freshCount = enrolled.where((s) => s.status == 'مستجد').length;
      final retainedCount = enrolled.where((s) => s.status != 'مستجد').length;
      final avgGpa = enrolled.isNotEmpty
          ? (enrolled.map((s) => s.previousCgpa).reduce((a, b) => a + b) /
                  enrolled.length)
              .toStringAsFixed(3)
          : '0.000';

      sb.writeln('<Worksheet ss:Name="${_escapeXml(sheetName)}">');
      sb.writeln('  <Table>');
      sb.writeln('    <Column ss:Index="1" ss:Width="35"/>');
      sb.writeln('    <Column ss:Index="2" ss:Width="220"/>');
      sb.writeln('    <Column ss:Index="3" ss:Width="95"/>');
      sb.writeln('    <Column ss:Index="4" ss:Width="80"/>');
      sb.writeln('    <Column ss:Index="5" ss:Width="85"/>');
      sb.writeln('    <Column ss:Index="6" ss:Width="75"/>');
      sb.writeln('    <Column ss:Index="7" ss:Width="65"/>');

      sb.writeln(
          '    <Row ss:Height="36"><Cell ss:MergeAcross="6" ss:StyleID="TitleHdr"><Data ss:Type="String">${_escapeXml(_cfg.universityNameAr)} - ${_escapeXml(_cfg.facultyNameAr)}</Data></Cell></Row>');
      sb.writeln(
          '    <Row ss:Height="26"><Cell ss:MergeAcross="6" ss:StyleID="SubHdr"><Data ss:Type="String">كشف قيد وبيانات الطلاب المسجلين بمقرر: ${_escapeXml(course.name)} (${_escapeXml(course.code)})</Data></Cell></Row>');
      sb.writeln(
          '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="CourseBanner"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)} | الساعات: ${course.creditHours}س (${course.courseTypeLabel}) | الامتحان: ${_escapeXml(course.examDate)} | المقيدون: ${enrolled.length} طالب</Data></Cell></Row>');
      sb.writeln('    <Row ss:Height="10"/>');

      sb.writeln('    <Row ss:Height="24">');
      for (final h in [
        'م',
        'الاسم',
        'حالة القيد',
        'ID',
        'الساعات المكتسبة',
        'CGPA',
        'الشعبة'
      ]) {
        sb.writeln(
            '      <Cell ss:StyleID="ThMain"><Data ss:Type="String">$h</Data></Cell>');
      }
      sb.writeln('    </Row>');

      if (enrolled.isEmpty) {
        sb.writeln(
            '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="CellReg"><Data ss:Type="String">لا يوجد طلاب مسجلون في هذا المقرر حالياً</Data></Cell></Row>');
      } else {
        for (int i = 0; i < enrolled.length; i++) {
          final st = enrolled[i];
          final isFresh = st.status == 'مستجد';
          final statusStyle = isFresh ? 'CellFresh' : 'CellRetained';

          sb.writeln('    <Row ss:Height="20">');
          sb.writeln(
              '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(st.name)}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="$statusStyle"><Data ss:Type="String">${_escapeXml(st.status)}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellId"><Data ss:Type="Number">${st.id}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${st.previousEarnedHours}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellGpa"><Data ss:Type="Number">${st.previousCgpa}</Data></Cell>');
          sb.writeln(
              '      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(st.department)}</Data></Cell>');
          sb.writeln('    </Row>');
        }
      }

      for (int emptyIdx = 0; emptyIdx < 25; emptyIdx++) {
        sb.writeln('    <Row ss:Height="20">');
        sb.writeln(
            '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${enrolled.length + emptyIdx + 1}</Data></Cell>');
        sb.writeln('      <Cell ss:StyleID="CellName"/>');
        sb.writeln('      <Cell ss:StyleID="CellReg"/>');
        sb.writeln('      <Cell ss:StyleID="CellId"/>');
        sb.writeln('      <Cell ss:StyleID="CellReg"/>');
        sb.writeln('      <Cell ss:StyleID="CellGpa"/>');
        sb.writeln('      <Cell ss:StyleID="CellDept"/>');
        sb.writeln('    </Row>');
      }

      sb.writeln(
          '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="StatsBar"><Data ss:Type="String">إجمالي المقيدين بالكشف: ${enrolled.length} طالب (مستجد: $freshCount | باقي: $retainedCount) | متوسط المعدل التراكمي للمقرر: $avgGpa | يمكنك إضافة طلاب جدد في الصفوف الفارغة وإعادة رفع الشيت</Data></Cell></Row>');
      sb.writeln('  </Table>');
      sb.writeln(
          '  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
      sb.writeln('</Worksheet>');
    }

    sb.writeln('</Workbook>');
    return sb.toString();
  }

  /// 11-ب. تنزيل كشف إكسيل مخصص لطلاب مقرر محدد بمفرده
  static String buildSingleCourseRosterExcel({
    required CourseMetadata course,
    required List<StudentRecord> allStudents,
    required String academicYear,
    required String semesterName,
  }) {
    final enrolled = allStudents
        .where((s) => s.enrolledCourses.contains(course.name))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln('<?xml version="1.0" encoding="utf-8"?>');
    sb.writeln('<?mso-application progid="Excel.Sheet"?>');
    sb.writeln('<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" '
        'xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">');

    sb.writeln('<Styles>');
    sb.writeln(
        '  <Style ss:ID="Default" ss:Name="Normal"><Alignment ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/></Style>');
    sb.writeln(
        '  <Style ss:ID="TitleHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="14" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SubHdr"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="11" ss:Color="#F59E0B" ss:Bold="1"/><Interior ss:Color="#0F172A" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="CourseBanner"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F766E" ss:Bold="1"/><Interior ss:Color="#CCFBF1" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="ThMain"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#FFFFFF" ss:Bold="1"/><Interior ss:Color="#1E3A8A" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellReg"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellName"><Alignment ss:Horizontal="Right" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#0F172A" ss:Bold="1"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellId"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10.5" ss:Color="#1E3A8A" ss:Bold="1"/><NumberFormat ss:Format="0"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellGpa"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#047857" ss:Bold="1"/><NumberFormat ss:Format="0.000"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellFresh"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#065F46" ss:Bold="1"/><Interior ss:Color="#D1FAE5" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellRetained"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#991B1B" ss:Bold="1"/><Interior ss:Color="#FEE2E2" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="CellDept"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E40AF" ss:Bold="1"/><Interior ss:Color="#EFF6FF" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln(
        '  <Style ss:ID="StatsBar"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="10" ss:Color="#1E293B" ss:Bold="1"/><Interior ss:Color="#F1F5F9" ss:Pattern="Solid"/></Style>');
    sb.writeln(
        '  <Style ss:ID="SigBox"><Alignment ss:Horizontal="Center" ss:Vertical="Center"/><Font ss:FontName="Segoe UI" ss:Size="9.5" ss:Color="#0F172A" ss:Bold="1"/><Interior ss:Color="#F8FAFC" ss:Pattern="Solid"/><Borders><Border ss:Position="Top" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Bottom" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Left" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/><Border ss:Position="Right" ss:LineStyle="Continuous" ss:Weight="1" ss:Color="#CBD5E1"/></Borders></Style>');
    sb.writeln('</Styles>');

    sb.writeln('<Worksheet ss:Name="كشف الطلاب المسجلين">');
    sb.writeln('  <Table>');
    sb.writeln('    <Column ss:Index="1" ss:Width="35"/>');
    sb.writeln('    <Column ss:Index="2" ss:Width="220"/>');
    sb.writeln('    <Column ss:Index="3" ss:Width="95"/>');
    sb.writeln('    <Column ss:Index="4" ss:Width="80"/>');
    sb.writeln('    <Column ss:Index="5" ss:Width="85"/>');
    sb.writeln('    <Column ss:Index="6" ss:Width="75"/>');
    sb.writeln('    <Column ss:Index="7" ss:Width="65"/>');

    sb.writeln(
        '    <Row ss:Height="36"><Cell ss:MergeAcross="6" ss:StyleID="TitleHdr"><Data ss:Type="String">${_escapeXml(_cfg.universityNameAr)} - ${_escapeXml(_cfg.facultyNameAr)}</Data></Cell></Row>');
    sb.writeln(
        '    <Row ss:Height="26"><Cell ss:MergeAcross="6" ss:StyleID="SubHdr"><Data ss:Type="String">كشف قيد وبيانات الطلاب المسجلين بمقرر: ${_escapeXml(course.name)} (${_escapeXml(course.code)})</Data></Cell></Row>');
    sb.writeln(
        '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="CourseBanner"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)} | الساعات: ${course.creditHours}س (${course.courseTypeLabel}) | الامتحان: ${_escapeXml(course.examDate)} | المقيدون: ${enrolled.length} طالب</Data></Cell></Row>');
    sb.writeln('    <Row ss:Height="10"/>');

    sb.writeln('    <Row ss:Height="24">');
    for (final h in [
      'م',
      'الاسم',
      'حالة القيد',
      'ID',
      'الساعات المكتسبة',
      'CGPA',
      'الشعبة'
    ]) {
      sb.writeln(
          '      <Cell ss:StyleID="ThMain"><Data ss:Type="String">$h</Data></Cell>');
    }
    sb.writeln('    </Row>');

    for (int i = 0; i < enrolled.length; i++) {
      final st = enrolled[i];
      final isFresh = st.status == 'مستجد';
      final statusStyle = isFresh ? 'CellFresh' : 'CellRetained';

      sb.writeln('    <Row ss:Height="20">');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${i + 1}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellName"><Data ss:Type="String">${_escapeXml(st.name)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="$statusStyle"><Data ss:Type="String">${_escapeXml(st.status)}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellId"><Data ss:Type="Number">${st.id}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${st.previousEarnedHours}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellGpa"><Data ss:Type="Number">${st.previousCgpa}</Data></Cell>');
      sb.writeln(
          '      <Cell ss:StyleID="CellDept"><Data ss:Type="String">${_escapeXml(st.department)}</Data></Cell>');
      sb.writeln('    </Row>');
    }

    for (int emptyIdx = 0; emptyIdx < 25; emptyIdx++) {
      sb.writeln('    <Row ss:Height="20">');
      sb.writeln(
          '      <Cell ss:StyleID="CellReg"><Data ss:Type="Number">${enrolled.length + emptyIdx + 1}</Data></Cell>');
      sb.writeln('      <Cell ss:StyleID="CellName"/>');
      sb.writeln('      <Cell ss:StyleID="CellReg"/>');
      sb.writeln('      <Cell ss:StyleID="CellId"/>');
      sb.writeln('      <Cell ss:StyleID="CellReg"/>');
      sb.writeln('      <Cell ss:StyleID="CellGpa"/>');
      sb.writeln('      <Cell ss:StyleID="CellDept"/>');
      sb.writeln('    </Row>');
    }

    sb.writeln(
        '    <Row ss:Height="24"><Cell ss:MergeAcross="6" ss:StyleID="StatsBar"><Data ss:Type="String">إجمالي المقيدين بالكشف: ${enrolled.length} طالب | الفصل: ${_escapeXml(semesterName)} (${_escapeXml(academicYear)})</Data></Cell></Row>');
    sb.writeln('    <Row ss:Height="12"/>');
    sb.writeln('    <Row ss:Height="28">');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">أستاذ المقرر: ${_escapeXml(course.instructor)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="2" ss:StyleID="SigBox"><Data ss:Type="String">رئيس الكنترول: ${_escapeXml(_cfg.controlHeadName)}</Data></Cell>');
    sb.writeln(
        '      <Cell ss:MergeAcross="1" ss:StyleID="SigBox"><Data ss:Type="String">وكيل الكلية: ${_escapeXml(_cfg.viceDeanName)}</Data></Cell>');
    sb.writeln('    </Row>');

    sb.writeln('  </Table>');
    sb.writeln(
        '  <WorksheetOptions xmlns="urn:schemas-microsoft-com:office:excel"><DisplayRightToLeft/></WorksheetOptions>');
    sb.writeln('</Worksheet>');
    sb.writeln('</Workbook>');
    return sb.toString();
  }

  static String _escapeXml(Object? value) {
    if (value == null) return '';
    return value
        .toString()
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _cleanSheetName(
      String rawName, Set<String> existingNames, int fallbackIdx) {
    var name = rawName
        .replaceAll(RegExp(r'[\/\\?*\[\]:]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.isEmpty) name = 'مقرر $fallbackIdx';
    if (name.length > 28) {
      name = name.substring(0, 28).trim();
    }
    var unique = name;
    int counter = 2;
    while (existingNames.contains(unique.toLowerCase())) {
      final suffix = ' ($counter)';
      final maxLen = 31 - suffix.length;
      final base =
          name.length > maxLen ? name.substring(0, maxLen).trim() : name;
      unique = '$base$suffix';
      counter++;
    }
    existingNames.add(unique.toLowerCase());
    return unique;
  }

  /// 12. التقرير الإحصائي والتحليل البياني للمعدلات الحية CGPA
  static String buildCgpaAnalyticsExcelHtml({
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => DatabaseService.calculateStudentAcademicSummary(b)
        .liveCgpa
        .compareTo(
            DatabaseService.calculateStudentAcademicSummary(a).liveCgpa));

    final total = filtered.length;
    final cgpaList = filtered
        .map((s) => DatabaseService.calculateStudentAcademicSummary(s).liveCgpa)
        .toList();
    final avgCgpa = total > 0 ? cgpaList.reduce((a, b) => a + b) / total : 0.0;
    final maxCgpa = total > 0 ? cgpaList.first : 0.0;
    final minCgpa = total > 0 ? cgpaList.last : 0.0;
    final topStudent = total > 0 ? filtered.first : null;

    final t1 = cgpaList.where((g) => g >= 3.4).toList();
    final t2 = cgpaList.where((g) => g >= 3.0 && g < 3.4).toList();
    final t3 = cgpaList.where((g) => g >= 2.4 && g < 3.0).toList();
    final t4 = cgpaList.where((g) => g >= 2.0 && g < 2.4).toList();
    final t5 = cgpaList.where((g) => g < 2.0).toList();

    final p1 = total > 0 ? (t1.length / total) * 100 : 0.0;
    final p2 = total > 0 ? (t2.length / total) * 100 : 0.0;
    final p3 = total > 0 ? (t3.length / total) * 100 : 0.0;
    final p4 = total > 0 ? (t4.length / total) * 100 : 0.0;
    final p5 = total > 0 ? (t5.length / total) * 100 : 0.0;

    final safeCount = cgpaList.where((g) => g >= 2.0).length;
    final safePercent =
        total > 0 ? ((safeCount / total) * 100).toStringAsFixed(1) : '0';
    final probPercent =
        total > 0 ? ((t5.length / total) * 100).toStringAsFixed(1) : '0';

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>التحليل الإحصائي للمعدلات</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #B45309; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.kpi-cell { background-color: #FEF3C7; font-weight: 900; font-size: 12pt; color: #92400E; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; font-size: 9.5pt; }');
    sb.writeln(
        '.tier-t1 { background-color: #D1FAE5; color: #065F46; font-weight: 900; }');
    sb.writeln(
        '.tier-t2 { background-color: #DBEAFE; color: #1E40AF; font-weight: 900; }');
    sb.writeln(
        '.tier-t3 { background-color: #CCFBF1; color: #0F766E; font-weight: 900; }');
    sb.writeln(
        '.tier-t4 { background-color: #FEF3C7; color: #92400E; font-weight: 900; }');
    sb.writeln(
        '.tier-t5 { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-subtitle">التقرير الإحصائي الشامل والتحليل البياني للمعدلات التراكمية الحية (CGPA) - ${_cfg.levelNameAr} (شعبة $department) ($semesterName - $academicYear)</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec">المؤشرات الإحصائية العامة للمعدل التراكمي (CGPA Analytics)</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط المعدل التراكمي</td><td class="kpi-cell">${avgCgpa.toStringAsFixed(3)}</td>');
    sb.writeln(
        '<td class="kpi-lbl">أعلى معدل مسجل</td><td class="kpi-cell" style="color:#059669;">${maxCgpa.toStringAsFixed(3)} (${topStudent != null ? topStudent.name : ""})</td>');
    sb.writeln(
        '<td class="kpi-lbl">أدنى معدل مسجل</td><td class="kpi-cell" style="color:#DC2626;">${minCgpa.toStringAsFixed(3)}</td>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي الطلاب المفحوصين</td><td class="kpi-cell">$total طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">في الوضع الآمن (≥ 2.0)</td><td class="kpi-cell" style="color:#059669;">$safeCount طالب ($safePercent%)</td>');
    sb.writeln(
        '<td class="kpi-lbl">دائرة الإنذار الأكاديمي (< 2.0)</td><td class="kpi-cell" style="color:#DC2626;">${t5.length} طالب ($probPercent%)</td>');
    sb.writeln('</tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec" style="background-color:#B45309;">التوزيع البياني والتكراري لشرائح التقديرات (CGPA Distribution Visual Chart)</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:18%;">الشريحة الأكاديمية</th>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:14%;">نطاق المعدل</th>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:10%;">عدد الطلاب</th>');
    sb.writeln(
        '<th style="background:#F1F5F9; color:#1E293B; width:10%;">النسبة المئوية</th>');
    sb.writeln(
        '<th colspan="2" style="background:#F1F5F9; color:#1E293B; width:48%;">التمثيل البياني للشريحة (Visual Bar Chart)</th>');
    sb.writeln('</tr>');

    final tiersData = [
      (
        'ممتاز (Excellent)',
        '3.400 - 4.000',
        t1.length,
        p1,
        'tier-t1',
        '#10B981'
      ),
      (
        'جيد جداً (Very Good)',
        '3.000 - 3.399',
        t2.length,
        p2,
        'tier-t2',
        '#2563EB'
      ),
      ('جيد (Good)', '2.400 - 2.999', t3.length, p3, 'tier-t3', '#0D9488'),
      ('مقبول (Pass)', '2.000 - 2.399', t4.length, p4, 'tier-t4', '#F59E0B'),
      (
        'إنذار أكاديمي (Probation)',
        'أقل من 2.000',
        t5.length,
        p5,
        'tier-t5',
        '#EF4444'
      ),
    ];

    for (final item in tiersData) {
      final name = item.$1;
      final range = item.$2;
      final count = item.$3;
      final pct = item.$4;
      final cssClass = item.$5;
      final barColor = item.$6;
      final barWidthPct = pct.clamp(2.0, 100.0).toStringAsFixed(1);

      sb.writeln('<tr>');
      sb.writeln('<td class="$cssClass">$name</td>');
      sb.writeln('<td style="font-weight:bold;">$range</td>');
      sb.writeln('<td style="font-weight:900; font-size:11pt;">$count</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${pct.toStringAsFixed(1)}%</td>');
      sb.writeln(
          '<td colspan="2" style="text-align:right; padding:4px 8px; background:#F8FAFC;">');
      sb.writeln(
          '<div style="background:#E2E8F0; border-radius:6px; height:22px; width:100%; overflow:hidden; display:flex;">');
      if (pct > 0) {
        sb.writeln(
            '<div style="background:$barColor; height:22px; width:$barWidthPct%; text-align:center; color:#FFFFFF; font-size:9pt; line-height:22px; font-weight:bold; border-radius:5px;">');
        sb.writeln('${pct.toStringAsFixed(1)}% ($count)');
        sb.writeln('</div>');
      } else {
        sb.writeln(
            '<span style="color:#94A3B8; font-size:8.5pt; line-height:22px; padding-right:8px;">0.0% (لا يوجد طلاب)</span>');
      }
      sb.writeln('</div></td></tr>');
    }
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead><tr>');
    for (final h in [
      'الترتيب',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'حالة القيد',
      'إجمالي الساعات',
      'المعدل التراكمي الحي (CGPA)',
      'التقدير الأكاديمي',
      'المؤشر البياني للمعدل'
    ]) {
      sb.writeln('<th class="th-sec">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final summary = DatabaseService.calculateStudentAcademicSummary(st);
      final liveCgpa = summary.liveCgpa;
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';

      String standingLabel = 'إنذار أكاديمي';
      String standingClass = 'tier-t5';
      String meterColor = '#EF4444';
      if (liveCgpa >= 3.4) {
        standingLabel = 'ممتاز';
        standingClass = 'tier-t1';
        meterColor = '#10B981';
      } else if (liveCgpa >= 3.0) {
        standingLabel = 'جيد جداً';
        standingClass = 'tier-t2';
        meterColor = '#2563EB';
      } else if (liveCgpa >= 2.4) {
        standingLabel = 'جيد';
        standingClass = 'tier-t3';
        meterColor = '#0D9488';
      } else if (liveCgpa >= 2.0) {
        standingLabel = 'مقبول';
        standingClass = 'tier-t4';
        meterColor = '#F59E0B';
      }

      final gpaPercent =
          ((liveCgpa / 4.0) * 100).clamp(0.0, 100.0).toStringAsFixed(1);

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td style="font-weight:bold;">${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#1E3A8A;">${st.id}</td>');
      sb.writeln(
          '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln('<td>${st.status}</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${summary.totalCumEarned}</td>');
      sb.writeln(
          '<td class="$standingClass" style="mso-number-format:&quot;0.000&quot;; font-size:10.5pt;">${liveCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td class="$standingClass">$standingLabel</td>');
      sb.writeln(
          '<td style="padding:4px 6px; text-align:right; background:#F8FAFC;">');
      sb.writeln(
          '<div style="background:#E2E8F0; border-radius:4px; height:16px; width:100%; overflow:hidden;">');
      sb.writeln(
          '<div style="background:$meterColor; height:16px; width:$gpaPercent%; border-radius:4px;"></div>');
      sb.writeln('</div></td></tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #B45309; border-radius:8px; padding:10px; background:#FEF3C7; text-align:center;">'
        '<span style="font-size:9pt; color:#92400E; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#92400E;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 13. تقرير الموقف الأكاديمي وحالة القيد
  // =========================================================================
  static String buildAcademicStatusExcelHtml({
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filtered = List<StudentRecord>.from(department == 'ALL'
        ? students
        : students.where((s) => s.department == department));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final freshmen = filtered.where((s) => s.status == 'مستجد').toList();
    final retained = filtered.where((s) => s.status != 'مستجد').toList();

    final avgFreshCgpa = freshmen.isNotEmpty
        ? (freshmen.map((s) => s.previousCgpa).reduce((a, b) => a + b) /
                freshmen.length)
            .toStringAsFixed(3)
        : '0.000';
    final avgRetainedCgpa = retained.isNotEmpty
        ? (retained.map((s) => s.previousCgpa).reduce((a, b) => a + b) /
                retained.length)
            .toStringAsFixed(3)
        : '0.000';

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>الموقف الأكاديمي وحالة القيد</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #059669; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-subtitle { background-color: #0F172A; color: #F59E0B; font-size: 11.5pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec-fresh { background-color: #065F46; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.th-sec-ret { background-color: #991B1B; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.kpi-cell { background-color: #ECFDF5; font-weight: 900; font-size: 11.5pt; color: #065F46; }');
    sb.writeln(
        '.kpi-cell-ret { background-color: #FEF2F2; font-weight: 900; font-size: 11.5pt; color: #991B1B; }');
    sb.writeln(
        '.kpi-lbl { background-color: #E2E8F0; font-weight: bold; color: #475569; font-size: 9.5pt; }');
    sb.writeln(
        '.badge-safe { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln(
        '.badge-prob { background-color: #FEE2E2; color: #991B1B; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="9" class="hdr-subtitle">تقرير متابعة حالة القيد والإنذارات الأكاديمية (${_cfg.levelNameAr} - شعبة $department) - $semesterName للعام الجامعي $academicYear</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="6" class="th-sec-fresh" style="background:#0F172A;">مؤشرات حالة القيد المقارنة</th></tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي المستجدين</td><td class="kpi-cell">${freshmen.length} طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">نسبة المستجدين</td><td class="kpi-cell">${filtered.isNotEmpty ? ((freshmen.length / filtered.length) * 100).toStringAsFixed(1) : 0}%</td>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط معدل المستجدين</td><td class="kpi-cell">$avgFreshCgpa</td>');
    sb.writeln('</tr>');
    sb.writeln('<tr>');
    sb.writeln(
        '<td class="kpi-lbl">إجمالي الباقين للإعادة</td><td class="kpi-cell-ret">${retained.length} طالب</td>');
    sb.writeln(
        '<td class="kpi-lbl">نسبة الباقين للإعادة</td><td class="kpi-cell-ret">${filtered.isNotEmpty ? ((retained.length / filtered.length) * 100).toStringAsFixed(1) : 0}%</td>');
    sb.writeln(
        '<td class="kpi-lbl">متوسط معدل الباقين</td><td class="kpi-cell-ret">$avgRetainedCgpa</td>');
    sb.writeln('</tr>');
    sb.writeln('</table>');

    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln(
        '<tr><th colspan="8" class="th-sec-ret">أولاً: حصر الطلاب الباقين للإعادة (متابعة حالات التعثر وخطة الساعات)</th></tr>');
    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'الساعات المكتسبة',
      'الساعات المسجلة',
      'المعدل التراكمي (CGPA)',
      'الموقف الأكاديمي والإنذار'
    ]) {
      sb.writeln('<th style="background:#FEE2E2; color:#991B1B;">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    if (retained.isEmpty) {
      sb.writeln(
          '<tr><td colspan="8" style="padding:15px; color:#065F46; font-weight:bold; background:#ECFDF5;">لا يوجد طلاب باقين للإعادة في هذه الشعبة (جميع الطلاب مقيدون بحالة مستجد)</td></tr>');
    } else {
      for (int i = 0; i < retained.length; i++) {
        final st = retained[i];
        final gpaClass = st.previousCgpa >= 2.0 ? 'badge-safe' : 'badge-prob';
        final standingText = st.previousCgpa >= 2.0
            ? 'مقبول (دون إنذار)'
            : 'إنذار أكاديمي (CGPA < 2.0)';
        sb.writeln('<tr>');
        sb.writeln('<td>${i + 1}</td>');
        sb.writeln(
            '<td style="font-weight:bold; color:#991B1B;">${st.id}</td>');
        sb.writeln(
            '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
        sb.writeln('<td>${st.department}</td>');
        sb.writeln(
            '<td style="font-weight:bold;">${st.previousEarnedHours}</td>');
        sb.writeln('<td>${st.registeredHours}</td>');
        sb.writeln(
            '<td class="$gpaClass" style="mso-number-format:&quot;0.000&quot;; font-weight:bold;">${st.previousCgpa.toStringAsFixed(3)}</td>');
        sb.writeln('<td class="$gpaClass">$standingText</td>');
        sb.writeln('</tr>');
      }
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<table>');
    sb.writeln('<thead>');
    sb.writeln(
        '<tr><th colspan="8" class="th-sec-fresh">ثانياً: حصر الطلاب المستجدين</th></tr>');
    sb.writeln('<tr>');
    for (final h in [
      'م',
      'رقم الجلوس',
      'اسم الطالب',
      'الشعبة',
      'الساعات المكتسبة',
      'الساعات المسجلة',
      'المعدل التراكمي (CGPA)',
      'الموقف الأكاديمي'
    ]) {
      sb.writeln('<th style="background:#D1FAE5; color:#065F46;">$h</th>');
    }
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < freshmen.length; i++) {
      final st = freshmen[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final gpaClass = st.previousCgpa >= 2.0 ? 'badge-safe' : 'badge-prob';
      final standingText = st.previousCgpa >= 2.0 ? 'منتظم' : 'إنذار أكاديمي';
      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td style="font-weight:bold; color:#065F46;">${st.id}</td>');
      sb.writeln(
          '<td style="text-align:right; font-weight:bold; padding-right:8px;">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln(
          '<td style="font-weight:bold;">${st.previousEarnedHours}</td>');
      sb.writeln('<td>${st.registeredHours}</td>');
      sb.writeln(
          '<td class="$gpaClass" style="mso-number-format:&quot;0.000&quot;; font-weight:bold;">${st.previousCgpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td class="$gpaClass">$standingText</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">وكيل الكلية لشئون التعليم والطلاب</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td style="border:2pt solid #059669; border-radius:8px; padding:10px; background:#ECFDF5; text-align:center;">'
        '<span style="font-size:9pt; color:#065F46; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#065F46;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 14. توليد نموذج إكسيل فارغ لاستيراد وقيد الطلاب (يدعم حتى 15 مقرر مسجل)
  static String buildStudentsImportTemplateExcelHtml({
    required String academicYear,
    required String semesterName,
  }) {
    final defaultDept = _cfg.hasSpecialization && _cfg.departments.isNotEmpty
        ? _cfg.departments.first.code
        : 'GENERAL';

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>نموذج قيد الطلاب والمقررات</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 14.5pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 26px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-reg-hours { background-color: #D97706; color: #FFFFFF; font-weight: bold; font-size: 9.5pt; border: 1pt solid #78350F; }');
    sb.writeln(
        '.col-reg-hours { background-color: #FEF9C3; color: #92400E; font-weight: 900; font-size: 10.5pt; text-align: center; mso-number-format: "0"; }');
    sb.writeln(
        '.th-course-hdr { background-color: #0F766E; color: #FFFFFF; font-weight: bold; font-size: 10pt; border: 1pt solid #042F2E; }');
    sb.writeln(
        '.sub-c-name { background-color: #CCFBF1; color: #0F766E; font-weight: bold; font-size: 9pt; width: 190px; }');
    sb.writeln(
        '.sub-c-hrs { background-color: #E0F2FE; color: #0369A1; font-weight: bold; font-size: 9pt; width: 60px; }');
    sb.writeln(
        '.sub-c-type { background-color: #FEF3C7; color: #92400E; font-weight: bold; font-size: 9pt; width: 110px; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.col-cgpa { mso-number-format: "0\\.000"; font-weight: bold; color: #047857; }');
    sb.writeln(
        '.col-fresh { background-color: #D1FAE5; color: #065F46; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    final totalCols = 8 + (15 * 3);

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="$totalCols" class="hdr-sub">نموذج قيد وتسجيل الطلاب والمقررات الدراسية الشامل حتى 15 مقرر (${_cfg.levelNameAr}) - $semesterName ($academicYear)</th></tr>');

    sb.writeln('<tr>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:35px;">م</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:230px;">الاسم</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:110px;">حالة القيد</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:85px;">ID</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:80px;">الساعات المكتسبة</th>');
    sb.writeln('<th rowspan="2" class="th-sec" style="width:75px;">CGPA</th>');
    sb.writeln(
        '<th rowspan="2" class="th-sec" style="width:75px;">الشعبة</th>');
    sb.writeln(
        '<th rowspan="2" class="th-reg-hours" style="width:105px;">إجمالي الساعات المسجلة</th>');
    for (int c = 1; c <= 15; c++) {
      sb.writeln(
          '<th colspan="3" class="th-course-hdr">المادة المسجلة ($c)</th>');
    }
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    for (int c = 1; c <= 15; c++) {
      sb.writeln('<th class="sub-c-name">اسم المادة</th>');
      sb.writeln('<th class="sub-c-hrs">عدد الساعات</th>');
      sb.writeln('<th class="sub-c-type">نوع المادة</th>');
    }
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    sb.writeln('<td>1</td>');
    sb.writeln('<td class="col-name">أحمد محمد علي حسن</td>');
    sb.writeln('<td class="col-fresh">مستجد</td>');
    sb.writeln('<td class="col-id">1001</td>');
    sb.writeln('<td>36</td>');
    sb.writeln('<td class="col-cgpa">3.450</td>');
    sb.writeln('<td>$defaultDept</td>');
    sb.writeln(
        '<td class="col-reg-hours">=SUM(J5,M5,P5,S5,V5,Y5,AB5,AE5,AH5,AK5,AN5,AQ5,AT5,AW5,AZ5)</td>');
    sb.writeln(
        '<td style="text-align:right;">Software Engineering</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln(
        '<td style="text-align:right;">Operating Systems</td><td>3</td><td>مقرر اساسي</td>');
    sb.writeln(
        '<td style="text-align:right;">Computer Networks</td><td>3</td><td>مقرر اختياري</td>');
    sb.writeln(
        '<td style="text-align:right;">Technical Report Writing</td><td>2</td><td>متطلب عام</td>');
    for (int emptyC = 5; emptyC <= 15; emptyC++) {
      sb.writeln('<td></td><td></td><td></td>');
    }
    sb.writeln('</tr>');

    sb.writeln('</table>');
    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 15. محرك تحليل واستيراد بيانات الطلاب الشامل والذكي
  static List<StudentRecord> parseStudentsFromText({
    required String rawText,
    required List<CourseMetadata> allCourses,
  }) {
    final List<StudentRecord> students = [];
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return students;

    final lower = trimmed.toLowerCase();

    if (lower.contains('<tr') || lower.contains('<table')) {
      final rowRegex =
          RegExp(r'<tr[^>]*>(.*?)<\/tr>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<t[dh][^>]*>(.*?)<\/t[dh]>',
          dotAll: true, caseSensitive: false);
      final tagStrip = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(trimmed)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex.allMatches(rowContent).map((m) {
          return _cleanCellText((m.group(1) ?? '').replaceAll(tagStrip, ''));
        }).toList();

        if (cells.length < 3) continue;
        if (cells.any((c) =>
            c.contains('جامعة') ||
            c.contains('الفرقة') ||
            c.contains('كنترول'))) {
          continue;
        }

        _parseSingleStudentRow(cells, students, allCourses);
      }

      if (students.isNotEmpty) return students;
    }

    if (lower.contains('<workbook') && lower.contains('<row')) {
      final rowRegex =
          RegExp(r'<row[^>]*>(.*?)<\/row>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(
          r'<cell[^>]*>.*?<data[^>]*>(.*?)<\/data>.*?<\/cell>',
          dotAll: true,
          caseSensitive: false);
      final tagStrip = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(trimmed)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex.allMatches(rowContent).map((m) {
          return _cleanCellText((m.group(1) ?? '').replaceAll(tagStrip, ''));
        }).toList();

        if (cells.length < 3) continue;
        _parseSingleStudentRow(cells, students, allCourses);
      }

      if (students.isNotEmpty) return students;
    }

    final lines = trimmed.split('\n');
    String sep = '\t';
    if (!lines.first.contains('\t')) {
      if (lines.first.contains(';')) {
        sep = ';';
      } else {
        sep = ',';
      }
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.contains('الجلوس') && line.contains('الاسم') ||
          line.contains('جامعة') ||
          line.contains('Excel Workbook Frameset')) {
        continue;
      }

      final parts = line
          .split(sep)
          .map((p) => _cleanCellText(p.replaceAll('"', '')))
          .toList();
      if (parts.length < 2) continue;

      _parseSingleStudentRow(parts, students, allCourses);
    }

    return students;
  }

  static String _cleanCellText(String raw) {
    var text = raw
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#160;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('\u00A0', ' ')
        .trim();

    const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    for (int i = 0; i < 10; i++) {
      text = text.replaceAll(arabicDigits[i], '$i');
    }
    return text;
  }

  static int? _extractInt(String? raw) {
    if (raw == null) return null;
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digitsOnly);
  }

  static void _parseSingleStudentRow(
    List<String> cells,
    List<StudentRecord> students,
    List<CourseMetadata> allCourses,
  ) {
    int? sid;
    String name = '';
    String statusRaw = 'مستجد';
    int prevHours = 0;
    double prevCgpa = 2.0;
    String deptRaw = _cfg.activeDepartments.first.code;
    int courseStartIndex = 7;

    final idAt3 = cells.length > 3 ? _extractInt(cells[3]) : null;
    final idAt1 = cells.length > 1 ? _extractInt(cells[1]) : null;
    final idAt0 = cells.isNotEmpty ? _extractInt(cells[0]) : null;

    if (idAt3 != null && idAt3 >= 100) {
      sid = idAt3;
      name = cells[1];
      statusRaw = cells[2];
      if (cells.length > 4) prevHours = _extractInt(cells[4]) ?? 0;
      if (cells.length > 5) {
        prevCgpa = double.tryParse(cells[5].replaceAll(',', '.')) ?? 2.0;
      }
      if (cells.length > 6) deptRaw = cells[6];

      if (cells.length > 7) {
        final token7 = cells[7].trim();
        final isNumOrFormula = _extractInt(token7) != null ||
            token7.startsWith('=') ||
            token7.isEmpty;
        if (isNumOrFormula &&
            cells.length > 8 &&
            _extractInt(cells[8].trim()) == null &&
            cells[8].trim().isNotEmpty) {
          courseStartIndex = 8;
        } else {
          courseStartIndex = 7;
        }
      } else {
        courseStartIndex = 7;
      }
    } else if (idAt1 != null && idAt1 >= 100) {
      sid = idAt1;
      name = cells.length > 2 ? cells[2] : 'طالب $sid';
      if (cells.length > 3) deptRaw = cells[3];
      if (cells.length > 4) statusRaw = cells[4];
      if (cells.length > 5) prevHours = _extractInt(cells[5]) ?? 0;
      if (cells.length > 6) {
        prevCgpa = double.tryParse(cells[6].replaceAll(',', '.')) ?? 2.0;
      }
      courseStartIndex = 7;
    } else if (idAt0 != null && idAt0 >= 100) {
      sid = idAt0;
      name = cells.length > 1 ? cells[1] : 'طالب $sid';
      if (cells.length > 2) statusRaw = cells[2];
      if (cells.length > 3) deptRaw = cells[3];
      if (cells.length > 4) prevHours = _extractInt(cells[4]) ?? 0;
      if (cells.length > 5) {
        prevCgpa = double.tryParse(cells[5].replaceAll(',', '.')) ?? 2.0;
      }
      courseStartIndex = 6;
    }

    if (sid == null) return;

    final dept = _cleanDepartment(deptRaw);
    final status = _cleanStatus(statusRaw);

    final List<String> enrolled = [];
    int regHours = 0;

    for (int cIdx = courseStartIndex; cIdx < cells.length; cIdx += 3) {
      final cName = cells[cIdx].trim();
      if (cName.isEmpty || cName == '-' || cName == '—' || cName == 'null') {
        continue;
      }

      int hours = 3;
      if (cIdx + 1 < cells.length) {
        hours = _extractInt(cells[cIdx + 1].trim()) ?? 3;
      }

      String cType = 'CORE';
      bool isGen = false;
      if (cIdx + 2 < cells.length) {
        final typeStr = cells[cIdx + 2].trim();
        if (typeStr.contains('اختياري') ||
            typeStr.toLowerCase().contains('elec')) {
          cType = 'ELECTIVE';
        } else if (typeStr.contains('متطلب') ||
            typeStr.contains('عام') ||
            typeStr.toLowerCase().contains('gen')) {
          cType = 'GENERAL';
          isGen = true;
        }
      }

      enrolled.add(cName);
      regHours += hours;

      final existingIndex = allCourses.indexWhere(
        (c) => c.name.trim().toLowerCase() == cName.toLowerCase(),
      );

      if (existingIndex == -1) {
        final codePrefix = isGen ? 'GEN' : dept;
        final newCourse = CourseMetadata(
          id: cName.toLowerCase().replaceAll(' ', '_'),
          name: cName,
          code:
              '$codePrefix ${(_cfg.levelNumber * 100) + allCourses.length + 1}',
          creditHours: hours,
          instructor: 'هيئة التدريس',
          examDate: '2026 / 01 / 15',
          courseType: cType,
          isGeneralRequirement: isGen,
          departments: [dept],
        );
        allCourses.add(newCourse);
        DatabaseService.addCourse(newCourse);
      } else {
        final existing = allCourses[existingIndex];
        if (!existing.departments.contains(dept)) {
          final updatedDepts = List<String>.from(existing.departments)
            ..add(dept);
          final updatedCourse = CourseMetadata(
            id: existing.id,
            name: existing.name,
            code: existing.code,
            creditHours: existing.creditHours,
            instructor: existing.instructor,
            examDate: existing.examDate,
            courseType: existing.courseType,
            isGeneralRequirement: existing.isGeneralRequirement,
            departments: updatedDepts,
          );
          allCourses[existingIndex] = updatedCourse;
          DatabaseService.updateCourse(updatedCourse);
        }
      }
    }

    if (enrolled.isEmpty) {
      final deptCourses =
          allCourses.where((c) => c.departments.contains(dept)).toList();
      enrolled.addAll(deptCourses.map((c) => c.name));
      regHours = deptCourses.fold<int>(0, (sum, c) => sum + c.creditHours);
    }

    final existingStudentIdx = students.indexWhere((s) => s.id == sid);
    if (existingStudentIdx != -1) {
      final existingSt = students[existingStudentIdx];
      final mergedCourses = List<String>.from(existingSt.enrolledCourses);
      int mergedHours = existingSt.registeredHours;

      for (final c in enrolled) {
        if (!mergedCourses.contains(c)) {
          mergedCourses.add(c);
          final courseObj = allCourses.firstWhere(
            (x) => x.name == c,
            orElse: () => allCourses.first,
          );
          mergedHours += courseObj.creditHours;
        }
      }

      students[existingStudentIdx] = StudentRecord(
        id: existingSt.id,
        name: existingSt.name,
        department: existingSt.department,
        status: existingSt.status,
        levelLabel: existingSt.levelLabel,
        previousEarnedHours: existingSt.previousEarnedHours,
        previousCgpa: existingSt.previousCgpa,
        registeredHours: mergedHours,
        enrolledCourses: mergedCourses,
      );
    } else {
      students.add(StudentRecord(
        id: sid,
        name: name.isNotEmpty ? name : 'طالب $sid',
        department: dept,
        status: status,
        levelLabel: status == 'مستجد'
            ? '${_cfg.levelNameAr} $dept'
            : '${_cfg.levelNameAr} $status $dept',
        previousEarnedHours: prevHours,
        previousCgpa: prevCgpa,
        registeredHours: regHours,
        enrolledCourses: enrolled,
      ));
    }
  }

  static String _cleanDepartment(String raw) {
    if (!_cfg.hasSpecialization) {
      return 'GENERAL';
    }
    final upper = raw.trim().toUpperCase();
    for (final d in _cfg.departments) {
      if (upper == d.code.toUpperCase() || raw.trim().contains(d.name.trim())) {
        return d.code;
      }
    }
    if (upper.isNotEmpty && upper.length <= 10) {
      return upper;
    }
    return _cfg.activeDepartments.first.code;
  }

  static String _cleanStatus(String raw) {
    final clean = raw.trim();
    if (clean.contains('لائحة') ||
        clean.contains('قديمة') ||
        clean.contains('قديمه')) {
      return 'باقي لائحة قديمة';
    }
    if (clean.contains('باقي') ||
        clean.contains('إعادة') ||
        clean.contains('اعادة') ||
        clean.toLowerCase().contains('ret')) {
      return 'باقي للاعادة';
    }
    return 'مستجد';
  }

  /// استيراد طلاب مقرر محدد من شيت المقرر
  static List<StudentRecord> parseCourseRosterStudentsFromText({
    required String rawText,
    required CourseMetadata targetCourse,
    required List<StudentRecord> existingStudents,
  }) {
    final List<StudentRecord> result = [];
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return result;

    final List<List<String>> extractedRows = [];
    final lower = trimmed.toLowerCase();

    if (lower.contains('<workbook') && lower.contains('<row')) {
      final rowRegex =
          RegExp(r'<row[^>]*>(.*?)<\/row>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(
          r'<cell[^>]*>.*?<data[^>]*>(.*?)<\/data>.*?<\/cell>',
          dotAll: true,
          caseSensitive: false);
      final tagStrip = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(trimmed)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex
            .allMatches(rowContent)
            .map((m) =>
                _cleanCellText((m.group(1) ?? '').replaceAll(tagStrip, '')))
            .toList();
        if (cells.isNotEmpty) extractedRows.add(cells);
      }
    } else if (lower.contains('<tr') || lower.contains('<table')) {
      final rowRegex =
          RegExp(r'<tr[^>]*>(.*?)<\/tr>', dotAll: true, caseSensitive: false);
      final cellRegex = RegExp(r'<t[dh][^>]*>(.*?)<\/t[dh]>',
          dotAll: true, caseSensitive: false);
      final tagStrip = RegExp(r'<[^>]+>');

      for (final rowMatch in rowRegex.allMatches(trimmed)) {
        final rowContent = rowMatch.group(1) ?? '';
        final cells = cellRegex
            .allMatches(rowContent)
            .map((m) =>
                _cleanCellText((m.group(1) ?? '').replaceAll(tagStrip, '')))
            .toList();
        if (cells.isNotEmpty) extractedRows.add(cells);
      }
    } else {
      final lines = trimmed.split('\n');
      String sep = '\t';
      if (!lines.first.contains('\t')) {
        sep = lines.first.contains(';') ? ';' : ',';
      }
      for (final line in lines) {
        if (line.trim().isEmpty) continue;
        extractedRows.add(line
            .split(sep)
            .map((p) => _cleanCellText(p.replaceAll('"', '')))
            .toList());
      }
    }

    final Set<int> usedIds = {
      ...existingStudents.map((s) => s.id),
    };
    int nextAutoId = 9001;
    while (usedIds.contains(nextAutoId)) {
      nextAutoId++;
    }

    final defaultDept = targetCourse.departments.isNotEmpty &&
            targetCourse.departments.first != 'GENERAL'
        ? targetCourse.departments.first
        : _cfg.activeDepartments.first.code;

    for (final cells in extractedRows) {
      if (cells.every((c) => c.trim().isEmpty)) continue;

      final joined = cells.join(' ');
      if (joined.contains('جامعة') ||
          joined.contains('كشف قيد') ||
          joined.contains('أستاذ المقرر') ||
          joined.contains('إجمالي المقيدين') ||
          joined.contains('رئيس الكنترول') ||
          (joined.contains('الاسم') && joined.contains('ID')) ||
          (joined.contains('الاسم') && joined.contains('حالة القيد'))) {
        continue;
      }

      String name = '';
      String statusRaw = 'مستجد';
      int? sid;
      int prevHours = 0;
      double prevCgpa = 2.0;
      String dept = defaultDept;

      if (cells.length >= 2 &&
          _extractInt(cells[0]) != null &&
          _extractInt(cells[1]) == null) {
        name = cells[1].trim();
        if (cells.length > 2 && cells[2].trim().isNotEmpty) {
          statusRaw = cells[2].trim();
        }
        if (cells.length > 3) {
          final parsedId = _extractInt(cells[3]);
          if (parsedId != null && parsedId >= 100) sid = parsedId;
        }
        if (cells.length > 4) {
          prevHours = _extractInt(cells[4]) ?? 0;
        }
        if (cells.length > 5 && cells[5].trim().isNotEmpty) {
          prevCgpa = double.tryParse(cells[5].replaceAll(',', '.')) ?? 2.0;
        }
        if (cells.length > 6 && cells[6].trim().isNotEmpty) {
          dept = _cleanDepartment(cells[6]);
        }
      } else {
        for (final cell in cells) {
          final clean = cell.trim();
          if (clean.isEmpty) continue;
          final asInt = _extractInt(clean);
          if (asInt != null && asInt >= 100 && sid == null) {
            sid = asInt;
          } else if (clean.contains('لائحة') ||
              clean.contains('باقي') ||
              clean.contains('مستجد')) {
            statusRaw = clean;
          } else if (_cfg.departments
              .any((d) => d.code.toUpperCase() == clean.toUpperCase())) {
            dept = _cleanDepartment(clean);
          } else if (asInt == null &&
              double.tryParse(clean.replaceAll(',', '.')) == null &&
              name.isEmpty) {
            name = clean;
          }
        }
      }

      if (name.isEmpty) continue;

      final status = _cleanStatus(statusRaw);

      StudentRecord? matchedExisting;
      if (sid != null) {
        final idxById = existingStudents.indexWhere((s) => s.id == sid);
        if (idxById != -1) matchedExisting = existingStudents[idxById];
      }
      if (matchedExisting == null) {
        final idxByName =
            existingStudents.indexWhere((s) => s.name.trim() == name.trim());
        if (idxByName != -1) matchedExisting = existingStudents[idxByName];
      }

      if (matchedExisting != null) {
        final updatedCourses =
            List<String>.from(matchedExisting.enrolledCourses);
        int updatedRegHours = matchedExisting.registeredHours;
        if (!updatedCourses.contains(targetCourse.name)) {
          updatedCourses.add(targetCourse.name);
          updatedRegHours += targetCourse.creditHours;
        }
        result.add(StudentRecord(
          id: matchedExisting.id,
          name: matchedExisting.name,
          department: matchedExisting.department,
          status: statusRaw.trim().isNotEmpty ? status : matchedExisting.status,
          levelLabel: matchedExisting.levelLabel,
          previousEarnedHours: matchedExisting.previousEarnedHours,
          previousCgpa: matchedExisting.previousCgpa,
          registeredHours: updatedRegHours,
          enrolledCourses: updatedCourses,
          consecutiveProbationCount: matchedExisting.consecutiveProbationCount,
        ));
      } else {
        int finalId = sid ?? nextAutoId;
        while (usedIds.contains(finalId)) {
          finalId++;
        }
        usedIds.add(finalId);
        if (finalId >= nextAutoId) {
          nextAutoId = finalId + 1;
        }

        result.add(StudentRecord(
          id: finalId,
          name: name,
          department: dept,
          status: status,
          levelLabel: status == 'مستجد'
              ? '${_cfg.levelNameAr} $dept'
              : '${_cfg.levelNameAr} $status $dept',
          previousEarnedHours: prevHours,
          previousCgpa: prevCgpa,
          registeredHours: targetCourse.creditHours,
          enrolledCourses: [targetCourse.name],
        ));
      }
    }

    return result;
  }

  /// توليد شيت رصد مادة مخصص لدكتور المقرر
  static String buildCourseGradingTemplateExcelHtml({
    required CourseMetadata course,
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
  }) {
    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف درجات المقرر</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 5px 3px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-main { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-cw { background-color: #0F766E; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-wr { background-color: #B45309; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.sub-cw { background-color: #CCFBF1; color: #0F766E; font-weight: bold; }');
    sb.writeln(
        '.sub-wr { background-color: #FEF3C7; color: #92400E; font-weight: bold; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; font-size: 10.5pt; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.col-cw-tot { background-color: #F0FDFA; color: #0F766E; font-weight: bold; }');
    sb.writeln(
        '.col-tot { background-color: #FEF9C3; color: #854D0E; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table><thead>');
    sb.writeln(
        '<tr><th colspan="11" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="11" class="hdr-sub">كشف رصد درجات أعمال السنة والامتحان التحريري لمقرر: ${course.name} (${course.code}) — $semesterName ($academicYear)</th></tr>');

    sb.writeln('<tr>');
    sb.writeln('<th colspan="4" class="th-main">بيانات الطالب الأكاديمية</th>');
    sb.writeln(
        '<th colspan="5" class="th-cw">أعمال السنة والتقييم المستمر (40 درجة)</th>');
    sb.writeln('<th class="th-wr">التحريري</th>');
    sb.writeln('<th class="th-main">المجموع</th>');
    sb.writeln('</tr>');

    sb.writeln('<tr>');
    sb.writeln('<th class="th-main" style="width:4%;">م</th>');
    sb.writeln('<th class="th-main" style="width:11%;">رقم الجلوس</th>');
    sb.writeln('<th class="th-main" style="width:27%;">اسم الطالب</th>');
    sb.writeln('<th class="th-main" style="width:8%;">الشعبة</th>');
    sb.writeln('<th class="sub-cw" style="width:7%;">حضور (5)</th>');
    sb.writeln('<th class="sub-cw" style="width:8%;">عملي (10)</th>');
    sb.writeln('<th class="sub-cw" style="width:8%;">ميدترم (15)</th>');
    sb.writeln('<th class="sub-cw" style="width:8%;">شفهي (10)</th>');
    sb.writeln('<th class="th-cw" style="width:10%;">أعمال السنة (40)</th>');
    sb.writeln('<th class="sub-wr" style="width:9%;">تحريري (60)</th>');
    sb.writeln('<th class="col-tot" style="width:8%;">المجموع (100)</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < students.length; i++) {
      final st = students[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final excelRow = i + 5;

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln(
          '<td class="col-cw-tot">=IF(COUNT(E$excelRow:H$excelRow)>0,SUM(E$excelRow:H$excelRow),"")</td>');
      sb.writeln('<td></td>');
      sb.writeln('<td class="col-tot">=SUM(I$excelRow,J$excelRow)</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #0D9488; border-radius:8px; padding:10px; background:#F0FDFA; text-align:center;">'
        '<span style="font-size:9pt; color:#0F766E; font-weight:bold;">القائم بالتدريس / أستاذ المقرر</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F766E;">${course.instructor}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// توليد كشف الرصد المباشر الفارغ (أعمال السنة من 40 مباشرة + التحريري من 60 + المجموع 100)
  static String buildFinalGradingBlankTemplateExcelHtml({
    required CourseMetadata course,
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
  }) {
    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف الرصد النهائي 100</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-main { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-cw { background-color: #0369A1; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.th-wr { background-color: #B45309; color: #FFFFFF; font-weight: bold; font-size: 10pt; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; font-size: 10.5pt; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln('.col-cw { background-color: #F0F9FF; font-weight: bold; }');
    sb.writeln(
        '.col-tot { background-color: #FEF9C3; color: #854D0E; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table><thead>');
    sb.writeln(
        '<tr><th colspan="7" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="7" class="hdr-sub">كشف رصد الدرجات النهائي (100 درجة) لمقرر: ${course.name} (${course.code}) — $semesterName ($academicYear)</th></tr>');

    sb.writeln('<tr>');
    sb.writeln('<th class="th-main" style="width:5%;">م</th>');
    sb.writeln('<th class="th-main" style="width:12%;">رقم الجلوس</th>');
    sb.writeln('<th class="th-main" style="width:33%;">اسم الطالب</th>');
    sb.writeln('<th class="th-main" style="width:15%;">المستوى</th>');
    sb.writeln('<th class="th-cw" style="width:12%;">أعمال السنة: 40</th>');
    sb.writeln('<th class="th-wr" style="width:11%;">التحريري: 60</th>');
    sb.writeln('<th class="col-tot" style="width:12%;">المجموع: 100</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < students.length; i++) {
      final st = students[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final excelRow = i + 4;

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td>${st.levelLabel}</td>');
      sb.writeln('<td class="col-cw"></td>');
      sb.writeln('<td></td>');
      sb.writeln('<td class="col-tot">=SUM(E$excelRow,F$excelRow)</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #0D9488; border-radius:8px; padding:10px; background:#F0FDFA; text-align:center;">'
        '<span style="font-size:9pt; color:#0F766E; font-weight:bold;">أستاذ المادة</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#0F766E;">${course.instructor}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 16. كشف أوائل الدفعة والشعب الأكاديمية
  // =========================================================================
  static String buildTopStudentsExcelHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
    int topCount = 10,
  }) {
    final List<Map<String, dynamic>> rankedList = [];

    final targetStudents = department == 'ALL'
        ? students
        : students.where((s) => s.department == department).toList();

    for (final st in targetStudents) {
      double semWeights = 0.0;
      int semRegHoursGpa = 0;
      int semEarnedHours = 0;
      bool hasFailedCourse = false;

      for (final cName in st.enrolledCourses) {
        final course = courses.isNotEmpty
            ? courses.firstWhere(
                (c) => c.name == cName,
                orElse: () => courses.first,
              )
            : CourseMetadata(
                id: cName,
                name: cName,
                code: '-',
                creditHours: 3,
                instructor: '',
                departments: [],
              );
        final g = gradesMap[cName]?[st.id] ?? GradeEntry();

        if (g.isExemptFromGpa) continue;

        if (g.isAbsent || g.isCheating || g.gradePoints == 0) {
          hasFailedCourse = true;
        }

        final eHrs = g.earnedHours(course.creditHours);
        final wgt = g.courseWeight(course.creditHours);

        if (!course.isGeneralRequirement) {
          semWeights += wgt;
          semRegHoursGpa += course.creditHours;
        }
        semEarnedHours += eHrs;
      }

      final semGpa = semRegHoursGpa > 0 ? (semWeights / semRegHoursGpa) : 0.0;
      final totalCumPoints = st.estimatedPreviousPoints + semWeights;
      final totalCumHoursGpa = st.previousEarnedHours + semRegHoursGpa;
      final totalCumEarned = st.previousEarnedHours + semEarnedHours;
      final newCgpa = totalCumHoursGpa > 0
          ? (totalCumPoints / totalCumHoursGpa)
          : st.previousCgpa;

      final isHonor =
          newCgpa >= 3.0 && !hasFailedCourse && st.status == 'مستجد';

      rankedList.add({
        'student': st,
        'semGpa': semGpa,
        'newCgpa': newCgpa,
        'semEarned': semEarnedHours,
        'totalEarned': totalCumEarned,
        'isHonor': isHonor,
      });
    }

    rankedList.sort((a, b) {
      final cmp = (b['newCgpa'] as double).compareTo(a['newCgpa'] as double);
      if (cmp != 0) return cmp;
      return (b['semGpa'] as double).compareTo(a['semGpa'] as double);
    });

    final finalList = rankedList.take(topCount).toList();
    final qrSvg = buildVerificationQrSvg(
      'TOP_STUDENTS|${_cfg.levelNameAr}|$department|$academicYear',
      size: 52,
    );

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'كشف أوائل الدفعة ولوحة الشرف - ${_cfg.levelNameAr}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .frame-table { width: 100%; border: 2.5pt solid #B45309; border-collapse: collapse; background-color: #FFFFFF; }
  .frame-table > tbody > tr > td.frame-body { padding: 14px; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 10px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 6px 4px; text-align: center; vertical-align: middle; font-size: 9.5pt; }
  .main-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }
  .rank-1 { background-color: #FEF9C3; font-weight: 900; color: #854D0E; font-size: 10.5pt; }
  .rank-2 { background-color: #F1F5F9; font-weight: 900; color: #334155; font-size: 10pt; }
  .rank-3 { background-color: #FFEDD5; font-weight: 900; color: #9A3412; font-size: 10pt; }
  .honor-badge { background-color: #D1FAE5; color: #065F46; font-weight: bold; }
  .col-id { font-weight: bold; color: #1E3A8A; }
  .col-name { text-align: right !important; padding-right: 8px !important; font-weight: bold; }
  .col-cgpa { background-color: #FEF3C7; font-weight: 900; color: #92400E; font-size: 10pt; }
  .col-gpa { font-weight: bold; color: #1E3A8A; }
  .sig-footer-table { width: 100%; border: none; border-collapse: collapse; margin-top: 22px; border-top: 1.5pt solid #CBD5E1; }
  .sig-footer-table td { border: none; padding-top: 12px; text-align: center; vertical-align: middle; font-weight: bold; font-size: 10pt; }
''',
    ));

    sb.writeln(
        '<table class="frame-table" width="100%" dir="rtl"><tbody><tr><td class="frame-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'لوحة شرف وكشف أوائل طلاب ${_cfg.levelNameAr}',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle: 'الترتيب الأكاديمي المعتمد وفق المعدل التراكمي العام (CGPA)',
      badgeLabel:
          'الشعبة: $department (أوائل الدفعة — Top ${finalList.length})',
      badgeColor: '#B45309',
    ));

    sb.writeln('<table class="main-table" width="100%" dir="rtl"><thead><tr>');
    sb.writeln('<th width="10%">الترتيب</th>');
    sb.writeln('<th width="10%">رقم الجلوس</th>');
    sb.writeln('<th width="28%">اسم الطالب رباعي</th>');
    sb.writeln('<th width="7%">الشعبة</th>');
    sb.writeln('<th width="9%">الحالة</th>');
    sb.writeln('<th width="9%">معدل الفصل<br>(GPA)</th>');
    sb.writeln('<th width="8%">إجمالي الساعات</th>');
    sb.writeln('<th width="9%">المعدل العام<br>(CGPA)</th>');
    sb.writeln('<th width="10%">مرتبة الشرف</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < finalList.length; i++) {
      final item = finalList[i];
      final StudentRecord st = item['student'];
      final double semGpa = item['semGpa'];
      final double newCgpa = item['newCgpa'];
      final int totalEarned = item['totalEarned'];
      final bool isHonor = item['isHonor'];

      String rankClass = '';
      String medalIcon = '';
      if (i == 0) {
        rankClass = 'rank-1';
        medalIcon = '🥇 الأول';
      } else if (i == 1) {
        rankClass = 'rank-2';
        medalIcon = '🥈 الثاني';
      } else if (i == 2) {
        rankClass = 'rank-3';
        medalIcon = '🥉 الثالث';
      } else {
        medalIcon = 'المركز ${i + 1}';
      }

      final rowBg =
          (i % 2 == 1 && i > 2) ? ' style="background-color: #F8FAFC;"' : '';

      sb.writeln('<tr$rowBg>');
      sb.writeln('<td class="$rankClass">$medalIcon</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td><b>${st.department}</b></td>');
      sb.writeln('<td>${st.status}</td>');
      sb.writeln('<td class="col-gpa">${semGpa.toStringAsFixed(3)}</td>');
      sb.writeln('<td><b>$totalEarned س</b></td>');
      sb.writeln('<td class="col-cgpa">${newCgpa.toStringAsFixed(3)}</td>');
      sb.writeln(
          '<td class="${isHonor ? "honor-badge" : ""}"><b>${isHonor ? "مرتبة الشرف" : "-"}</b></td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<table class="sig-footer-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="28%">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td width="30%">وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td width="28%">يعتمد، عميد الكلية<br><span style="color:#B45309;">${_cfg.deanName}</span></td>');
    sb.writeln('<td width="14%">$qrSvg</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 17. تقرير الجودة والاعتماد للمقررات الدراسية
  // =========================================================================
  static String buildCourseQualityAuditExcelHtml({
    required List<CourseMetadata> courses,
    required List<StudentRecord> students,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filteredCourses = department == 'ALL'
        ? courses
        : courses.where((c) => c.departments.contains(department)).toList();

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'تقرير الجودة والاعتماد للمقررات الدراسية - ${_cfg.levelNameAr}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .frame-table { width: 100%; border: 2.5pt solid #0F766E; border-collapse: collapse; background-color: #FFFFFF; }
  .frame-table > tbody > tr > td.frame-body { padding: 14px; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 10px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 3px; text-align: center; vertical-align: middle; font-size: 9pt; }
  .th-sec { background-color: #0F766E; color: #FFFFFF; font-weight: bold; }
  .th-stat { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }
  .col-name { text-align: right !important; padding-right: 6px !important; font-weight: bold; }
  .rate-excel { background-color: #D1FAE5; color: #065F46; font-weight: 900; }
  .rate-good { background-color: #ECFDF5; color: #047857; font-weight: bold; }
  .rate-warn { background-color: #FEF3C7; color: #92400E; font-weight: bold; }
  .rate-danger { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }
  .sig-footer-table { width: 100%; border: none; border-collapse: collapse; margin-top: 22px; border-top: 1.5pt solid #CBD5E1; }
  .sig-footer-table td { border: none; padding-top: 12px; text-align: center; vertical-align: middle; font-weight: bold; font-size: 10pt; }
''',
    ));

    sb.writeln(
        '<table class="frame-table" width="100%" dir="rtl"><tbody><tr><td class="frame-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'تقرير التحليل الإحصائي وقياس جودة المقررات والامتحانات',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle: 'مؤشرات النجاح ومتوسطات أعمال السنة والامتحان التحريري',
      badgeLabel: 'الشعبة: $department (${filteredCourses.length} مقرر)',
      badgeColor: '#0F766E',
    ));

    sb.writeln('<table class="main-table" width="100%" dir="rtl"><thead><tr>');
    sb.writeln('<th width="3.5%" class="th-sec">م</th>');
    sb.writeln('<th width="7.5%" class="th-sec">الكود</th>');
    sb.writeln('<th width="21%" class="th-sec">اسم المقرر الدراسي</th>');
    sb.writeln('<th width="14%" class="th-sec">أستاذ المقرر</th>');
    sb.writeln('<th width="5.5%" class="th-stat">المقيد</th>');
    sb.writeln('<th width="5.5%" class="th-stat">حضور</th>');
    sb.writeln('<th width="5.5%" class="th-stat">عذر/غ</th>');
    sb.writeln('<th width="5.5%" class="th-stat">نجاح</th>');
    sb.writeln('<th width="5.5%" class="th-stat">رسوب</th>');
    sb.writeln('<th width="6.5%" class="th-stat">النسبة</th>');
    sb.writeln('<th width="6%" class="th-sec">أعمال<br>(40)</th>');
    sb.writeln('<th width="6%" class="th-sec">تحريري<br>(60)</th>');
    sb.writeln('<th width="8%" class="th-sec">مؤشر الجودة</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filteredCourses.length; i++) {
      final c = filteredCourses[i];
      final enrolledSt =
          students.where((s) => s.enrolledCourses.contains(c.name)).toList();
      final courseGrades = gradesMap[c.name] ?? {};

      int attended = 0;
      int absent = 0;
      int passed = 0;
      int failed = 0;
      double totalCw = 0.0;
      double totalWr = 0.0;

      for (final st in enrolledSt) {
        final g = courseGrades[st.id];
        if (g == null) continue;

        if (g.isAbsent || g.isExemptFromGpa) {
          absent++;
        } else {
          attended++;
          totalCw += g.courseworkTotal40;
          if (g.written60 != null) totalWr += g.written60!;

          if (g.gradePoints > 0) {
            passed++;
          } else {
            failed++;
          }
        }
      }

      final double passRate = attended > 0 ? (passed / attended) * 100 : 0.0;
      final double avgCw = attended > 0 ? (totalCw / attended) : 0.0;
      final double avgWr = attended > 0 ? (totalWr / attended) : 0.0;

      String qualityIndex = 'متوازن';
      String rateClass = 'rate-good';
      if (passRate >= 95) {
        qualityIndex = 'ميسر جداً';
        rateClass = 'rate-excel';
      } else if (passRate >= 80) {
        qualityIndex = 'قياسي متوازن';
        rateClass = 'rate-good';
      } else if (passRate >= 60) {
        qualityIndex = 'متوسط الصعوبة';
        rateClass = 'rate-warn';
      } else if (attended > 0) {
        qualityIndex = 'صعوبة مرتفعة';
        rateClass = 'rate-danger';
      } else {
        qualityIndex = 'غير مرصود';
        rateClass = '';
      }

      final rowBg = (i % 2 == 1) ? ' style="background-color: #F8FAFC;"' : '';

      sb.writeln('<tr$rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td><b>${c.code}</b></td>');
      sb.writeln('<td class="col-name">${c.name}</td>');
      sb.writeln('<td>${c.instructor}</td>');
      sb.writeln('<td>${enrolledSt.length}</td>');
      sb.writeln('<td>$attended</td>');
      sb.writeln('<td style="color:#64748B;">$absent</td>');
      sb.writeln('<td style="color:#059669; font-weight:bold;">$passed</td>');
      sb.writeln('<td style="color:#DC2626; font-weight:bold;">$failed</td>');
      sb.writeln('<td class="$rateClass">${passRate.toStringAsFixed(1)}%</td>');
      sb.writeln('<td>${avgCw.toStringAsFixed(1)}</td>');
      sb.writeln('<td>${avgWr.toStringAsFixed(1)}</td>');
      sb.writeln('<td class="$rateClass">$qualityIndex</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<table class="sig-footer-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="33%">مدير وحدة ضمان الجودة بالكلية<br><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td width="34%">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td width="33%">يعتمد، عميد الكلية<br><span style="color:#0F766E;">${_cfg.deanName}</span><br>التوقيع: ........................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 18. كشف رصد درجات التحريري السري للدكتور
  // =========================================================================
  static String buildSecretGradingSheetExcelHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final List<Map<String, dynamic>> secretEntries = [];
    for (final st in enrolledStudents) {
      final g = gradesMap[st.id];
      if (g != null && g.secretNumber != null) {
        secretEntries.add({
          'secret': g.secretNumber!,
          'writtenText': _formatWrittenCell(g),
        });
      }
    }

    secretEntries
        .sort((a, b) => (a['secret'] as int).compareTo(b['secret'] as int));

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف الرصد السري</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10.5pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #B45309; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #B45309; color: #FFFFFF; font-weight: bold; font-size: 10.5pt; }');
    sb.writeln(
        '.col-secret { font-weight: 900; color: #B45309; font-size: 12pt; background-color: #FEF3C7; mso-number-format: "0"; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-sub">كشف رصد أوراق الإجابة التحريرية (أرقام سرية) لمقرر: ${course.name} (${course.code})</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" style="background:#F8FAFC; color:#334155;">القائم بالتصحيح: <b>${course.instructor}</b> | النهاية العظمى: <b>(60 درجة)</b> | تاريخ الامتحان: <b>${course.examDate}</b></th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><thead><tr>');
    sb.writeln('<th class="th-sec" style="width:8%;">م</th>');
    sb.writeln(
        '<th class="th-sec" style="width:22%;">الرقم السري لكراسة الإجابة</th>');
    sb.writeln(
        '<th class="th-sec" style="width:20%;">الدرجة بالأرقام (60)</th>');
    sb.writeln(
        '<th class="th-sec" style="width:30%;">الدرجة بالحروف (فقط وقدره)</th>');
    sb.writeln('<th class="th-sec" style="width:20%;">ملاحظات المصحح</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < secretEntries.length; i++) {
      final entry = secretEntries[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      final writtenVal = entry['writtenText'] ?? '';

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-secret">${entry['secret']}</td>');
      sb.writeln(
          '<td style="font-weight:bold; font-size:11pt;">$writtenVal</td>');
      sb.writeln('<td></td>');
      sb.writeln('<td></td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">المصحح / أستاذ المادة</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${course.instructor}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">المراجع</span><br><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 19. كشف فك الشفرة والمطابقة السري الخاص بالكنترول
  // =========================================================================
  static String buildSecretDecryptionKeyExcelHtml({
    required CourseMetadata course,
    required List<StudentRecord> enrolledStudents,
    required Map<int, GradeEntry> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final sortedStudents = List<StudentRecord>.from(enrolledStudents)
      ..sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>كشف فك الشفرة</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #991B1B; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #991B1B; color: #FFFFFF; font-weight: bold; }');
    sb.writeln(
        '.col-id { font-weight: bold; color: #1E3A8A; mso-number-format: "0"; }');
    sb.writeln(
        '.col-name { text-align: right; padding-right: 8px; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln(
        '.col-secret { font-weight: 900; color: #991B1B; font-size: 11.5pt; background-color: #FEE2E2; mso-number-format: "0"; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-title">سري جداً ومغلق - كشف فك شفرة الأرقام السرية</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-sub">كنترول ${_cfg.levelNameAr} - مقرر: ${course.name} (${course.code}) - $semesterName ($academicYear)</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><thead><tr>');
    sb.writeln('<th class="th-sec" style="width:8%;">م</th>');
    sb.writeln('<th class="th-sec" style="width:20%;">رقم الجلوس</th>');
    sb.writeln('<th class="th-sec" style="width:40%;">اسم الطالب</th>');
    sb.writeln('<th class="th-sec" style="width:12%;">الشعبة</th>');
    sb.writeln(
        '<th class="th-sec" style="width:20%;">الرقم السري المقابل</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < sortedStudents.length; i++) {
      final st = sortedStudents[i];
      final secret = gradesMap[st.id]?.secretNumber ?? 'غير محدد';
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';

      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      sb.writeln('<td class="col-name">${st.name}</td>');
      sb.writeln('<td>${st.department}</td>');
      sb.writeln('<td class="col-secret">$secret</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #991B1B; border-radius:8px; padding:10px; background:#FEF2F2; text-align:center;">'
        '<span style="font-size:9pt; color:#991B1B; font-weight:bold;">رئيس لجنة الكنترول (حامل الختم السري)</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  /// 20. تحليل درجات الأرقام السرية المستوردة
  static Map<int, double> parseSecretGradesText(String rawText) {
    final Map<int, double> results = {};
    final lines = rawText.trim().split('\n');
    if (lines.isEmpty) return results;

    String sep = ',';
    if (lines.first.contains('\t')) {
      sep = '\t';
    } else if (lines.first.contains(';')) {
      sep = ';';
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.contains('سري') || line.contains('ملاحظات')) {
        continue;
      }

      final parts =
          line.split(sep).map((p) => p.trim().replaceAll('"', '')).toList();
      if (parts.length < 2) continue;

      int? secret;
      double? score;

      final p0 = int.tryParse(parts[0]);
      if (p0 != null && p0 >= 100) {
        secret = p0;
        score = double.tryParse(parts[1]);
      } else if (parts.length > 2) {
        final p1 = int.tryParse(parts[1]);
        if (p1 != null && p1 >= 100) {
          secret = p1;
          score = double.tryParse(parts[2]);
        }
      }

      if (secret != null && score != null && score >= 0 && score <= 60) {
        results[secret] = score;
      }
    }
    return results;
  }

  // =========================================================================
  // 21. تقرير سجل التدقيق والرقابة الأمني (Audit Trail Report - Excel)
  // =========================================================================
  static String buildAuditTrailExcelHtml({
    required List<AuditLogEntry> logs,
    required String academicYear,
    required String semesterName,
    required bool isLocked,
    String? lockedAt,
    String? lockedBy,
  }) {
    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln(
        '<!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets><x:ExcelWorksheet>'
        '<x:Name>سجل التدقيق والرقابة</x:Name>'
        '<x:WorksheetOptions><x:DisplayRightToLeft/><x:Selected/></x:WorksheetOptions>'
        '</x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]-->');

    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln(
        'table { border-collapse: collapse; table-layout: fixed; width: 100%; margin-bottom: 20px; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; vertical-align: middle; font-size: 10pt; padding: 6px 4px; }');
    sb.writeln(
        '.hdr-title { background-color: #1E3A8A; color: #FFFFFF; font-size: 15pt; font-weight: bold; height: 38px; }');
    sb.writeln(
        '.hdr-sub { background-color: #0F172A; color: #F59E0B; font-size: 11pt; font-weight: bold; height: 28px; }');
    sb.writeln(
        '.th-sec { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }');
    sb.writeln(
        '.col-time { background-color: #F8FAFC; color: #475569; font-size: 9.5pt; font-weight: bold; mso-number-format: "\\@"; }');
    sb.writeln('.col-action { font-weight: 900; color: #1E3A8A; }');
    sb.writeln(
        '.col-details { text-align: right; padding-right: 8px; font-weight: 500; font-size: 9.5pt; }');
    sb.writeln('.col-actor { font-weight: bold; color: #0F766E; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-title">${_cfg.universityNameAr} - ${_cfg.facultyNameAr}</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" class="hdr-sub">سجل التدقيق والرقابة الأمني للكنترول (${_cfg.levelNameAr}) - $semesterName ($academicYear)</th></tr>');
    sb.writeln(
        '<tr><th colspan="5" style="background:#F1F5F9; color:#0F172A; font-weight:bold;">حالة التشميع الحالية: ${isLocked ? "🔒 مشمع ومعتمد رسمياً بواسطة ($lockedBy) بتاريخ ($lockedAt)" : "🔓 الرصد مفتوح للتعديل"} | إجمالي العمليات المسجلة: ${logs.length} عملية</th></tr>');
    sb.writeln('</table>');

    sb.writeln('<table><thead><tr>');
    sb.writeln('<th class="th-sec" style="width:6%;">م</th>');
    sb.writeln('<th class="th-sec" style="width:18%;">التاريخ والوقت</th>');
    sb.writeln('<th class="th-sec" style="width:18%;">نوع الإجراء</th>');
    sb.writeln(
        '<th class="th-sec" style="width:43%;">تفاصيل التعديل / الرصد</th>');
    sb.writeln('<th class="th-sec" style="width:15%;">القائم بالإجراء</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < logs.length; i++) {
      final log = logs[i];
      final rowBg = (i % 2 == 1) ? 'style="background-color: #F8FAFC;"' : '';
      sb.writeln('<tr $rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-time">${log.timestamp}</td>');
      sb.writeln('<td class="col-action">${log.action}</td>');
      sb.writeln('<td class="col-details">${log.details}</td>');
      sb.writeln('<td class="col-actor">${log.actor}</td>');
      sb.writeln('</tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<br><br>');
    sb.writeln(
        '<table style="width:100%; border:none; border-collapse:separate; border-spacing:15px;"><tr>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">مسؤول الأمن السيبراني ونظم المعلومات</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:1.5pt solid #CBD5E1; border-radius:8px; padding:10px; background:#F8FAFC; text-align:center;">'
        '<span style="font-size:9pt; color:#64748B; font-weight:bold;">رئيس لجنة الكنترول</span><br><br>'
        '<span style="font-size:11pt; font-weight:bold; color:#0F172A;">${_cfg.controlHeadName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln(
        '<td style="border:2pt solid #1E3A8A; border-radius:8px; padding:10px; background:#EFF6FF; text-align:center;">'
        '<span style="font-size:9pt; color:#1E3A8A; font-weight:bold;">يعتمد، عميد الكلية</span><br><br>'
        '<span style="font-size:11.5pt; font-weight:bold; color:#1E3A8A;">${_cfg.deanName}</span><br><br>'
        'التوقيع: ....................................</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 22. كشف إعلان النتيجة الرسمي للطلاب
  // =========================================================================
  static String buildPublicAnnouncementHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
    String departmentFilter = 'ALL',
    bool showStudentNames = true,
  }) {
    final filtered = List<StudentRecord>.from(departmentFilter == 'ALL'
        ? students
        : students.where((s) => s.department == departmentFilter));
    filtered.sort((a, b) => a.id.compareTo(b.id));

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'إعلان نتيجة طلاب ${_cfg.levelNameAr}',
      isLandscape: true,
      marginMm: 10.0,
      extraStyles: '''
  .sheet-frame { width: 100%; border: 2.5pt solid #1E3A8A; border-collapse: collapse; background-color: #FFFFFF; }
  .sheet-frame > tbody > tr > td.sheet-body { padding: 12px; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 8px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 4px; text-align: center; vertical-align: middle; font-size: 9pt; }
  .main-table th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }
  .col-id { font-weight: 900; color: #1E3A8A; font-size: 10pt; background-color: #F8FAFC; }
  .col-name { text-align: right !important; padding-right: 8px !important; font-weight: bold; }
  .col-courses { text-align: right !important; padding-right: 8px !important; line-height: 1.5; }
  .st-ok { background-color: #D1FAE5; color: #065F46; font-weight: 900; }
  .st-warn { background-color: #FEE2E2; color: #991B1B; font-weight: 900; }
  .signatures-table { width: 100%; border-collapse: collapse; margin-top: 16px; }
  .signatures-table td { border: 1pt solid #CBD5E1; padding: 8px; background-color: #F8FAFC; text-align: center; font-weight: bold; font-size: 9.5pt; }
''',
    ));

    sb.writeln(
        '<table class="sheet-frame" width="100%" dir="rtl"><tbody><tr><td class="sheet-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف إعلان نتائج امتحانات طلاب ${_cfg.levelNameAr}',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle: showStudentNames
          ? 'كشف الإعلان الرسمي بالأسماء وأرقام الجلوس والتقديرات'
          : 'كشف الإعلان السري بأرقام الجلوس والتقديرات فقط',
      badgeLabel: 'الشعبة: $departmentFilter (${filtered.length} طالب)',
      badgeColor: '#0F766E',
    ));

    sb.writeln('<table class="main-table" width="100%" dir="rtl"><thead><tr>');
    sb.writeln('<th width="4%">م</th>');
    sb.writeln('<th width="9%">رقم الجلوس</th>');
    if (showStudentNames) {
      sb.writeln('<th width="20%">اسم الطالب</th>');
    }
    sb.writeln('<th width="7%">الشعبة</th>');
    sb.writeln('<th>تقديرات المقررات المسجلة</th>');
    sb.writeln('<th width="8%">معدل الفصل<br>(GPA)</th>');
    sb.writeln('<th width="8%">المعدل العام<br>(CGPA)</th>');
    sb.writeln('<th width="14%">الحالة الأكاديمية</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filtered.length; i++) {
      final st = filtered[i];
      final summary = DatabaseService.calculateStudentAcademicSummary(st);

      final badgesHtml = StringBuffer();
      for (final cName in st.enrolledCourses) {
        final course = courses.isNotEmpty
            ? courses.firstWhere((c) => c.name == cName,
                orElse: () => courses.first)
            : null;
        final code = course?.code ?? cName;
        final g = gradesMap[cName]?[st.id];
        final grd = (g != null && (g.written60 != null || g.hasSpecialStatus))
            ? g.letterGrade
            : '-';
        final colorHex = (grd == 'F' || grd == 'Abs' || grd.contains('غش'))
            ? '#991B1B'
            : ((grd == '-' || grd == 'IC' || grd == 'W')
                ? '#475569'
                : '#065F46');
        final bgHex = (grd == 'F' || grd == 'Abs' || grd.contains('غش'))
            ? '#FEF2F2'
            : ((grd == '-' || grd == 'IC' || grd == 'W')
                ? '#F1F5F9'
                : '#ECFDF5');
        badgesHtml.write(
            '<span style="background-color:$bgHex; color:$colorHex; padding:1px 4px; font-weight:bold;">[$code: <b>$grd</b>]</span> ');
      }

      final isWarning =
          summary.liveCgpa < 2.0 || summary.failedCoursesCount > 0;
      final rowBg = (i % 2 == 1) ? ' style="background-color:#F8FAFC;"' : '';

      sb.writeln('<tr$rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td class="col-id">${st.id}</td>');
      if (showStudentNames) {
        sb.writeln('<td class="col-name">${st.name}</td>');
      }
      sb.writeln('<td><b>${st.department}</b></td>');
      sb.writeln('<td class="col-courses">$badgesHtml</td>');
      sb.writeln('<td><b>${summary.semGpa.toStringAsFixed(3)}</b></td>');
      sb.writeln(
          '<td style="background-color:#FEF9C3; font-weight:900; color:#854D0E;">${summary.liveCgpa.toStringAsFixed(3)}</td>');
      sb.writeln(
          '<td class="${isWarning ? "st-warn" : "st-ok"}">${summary.standingLabel}</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<table class="signatures-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="33%">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td width="34%">وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td width="33%">يعتمد، عميد الكلية<br><span style="color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 23. محضر لجنة التظلمات وإعادة الرصد الرسمي
  // =========================================================================
  static String buildAppealResolutionMinuteHtml({
    required GradeAppealEntry appeal,
    required String academicYear,
    required String semesterName,
  }) {
    final qrSvg = buildVerificationQrSvg(
      'APPEAL|${appeal.receiptNumber}|ID:${appeal.studentId}|${appeal.status}',
      size: 60,
    );
    final isApproved = appeal.status == 'APPROVED';

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'محضر لجنة التظلمات - ${appeal.studentName}',
      isLandscape: false,
      marginMm: 12.0,
      extraStyles: '''
  .frame-table { width: 100%; border: 2.5pt solid #1E3A8A; border-collapse: collapse; background-color: #FFFFFF; }
  .frame-table > tbody > tr > td.frame-body { padding: 16px; }
  .student-box { width: 100%; border-collapse: collapse; background-color: #F8FAFC; margin-bottom: 12px; }
  .student-box td { border: 1pt solid #CBD5E1; padding: 10px; vertical-align: middle; }
  .info-table { width: 100%; border-collapse: collapse; margin: 12px 0; }
  .info-table th, .info-table td { border: 1pt solid #475569; padding: 8px; text-align: center; font-size: 10pt; }
  .info-table th { background-color: #1E3A8A; color: #FFFFFF; }
  .decision-box { width: 100%; border-collapse: collapse; margin-top: 14px; }
  .decision-box td { border: 1.5pt solid ${isApproved ? "#059669" : "#64748B"}; background-color: ${isApproved ? "#ECFDF5" : "#F8FAFC"}; padding: 12px; font-size: 10.5pt; line-height: 1.7; text-align: right; }
  .sig-table { width: 100%; border: none; border-collapse: collapse; margin-top: 24px; }
  .sig-table td { border: none; width: 33.3%; text-align: center; font-weight: bold; font-size: 10pt; }
''',
    ));

    sb.writeln(
        '<table class="frame-table" width="100%" dir="rtl"><tbody><tr><td class="frame-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'محضر لجنة فحص التظلمات وإعادة الرصد والمراجعة',
      academicYear: academicYear,
      semesterName: semesterName,
      badgeLabel: 'رقم إيصال التظلم: ${appeal.receiptNumber}',
      badgeColor: isApproved ? '#059669' : '#B45309',
    ));

    sb.writeln('<table class="student-box" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="82%" style="text-align:right; font-size:10.5pt; line-height:1.8;"><b>اسم الطالب:</b> ${appeal.studentName}<br><b>رقم الجلوس:</b> <span style="color:#1E3A8A; font-weight:900;">${appeal.studentId}</span> | <b>الشعبة:</b> ${appeal.department}<br><b>المقرر المتظلم فيه:</b> ${appeal.courseName} (${appeal.courseCode})</td>');
    sb.writeln('<td width="18%" style="text-align:center;">$qrSvg</td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table class="info-table" width="100%" dir="rtl"><thead><tr>');
    sb.writeln(
        '<th width="24%">بيان الحالة</th><th width="19%">أعمال السنة (40)</th><th width="19%">التحريري (60)</th><th width="20%">المجموع الكلي (100)</th><th width="18%">التقدير</th>');
    sb.writeln('</tr></thead><tbody>');
    sb.writeln(
        '<tr><td><b>قبل فحص التظلم</b></td><td>${appeal.oldCoursework.toStringAsFixed(1)}</td><td>${appeal.oldWritten.toStringAsFixed(1)}</td><td><b>${appeal.oldTotal.toStringAsFixed(1)}</b></td><td><b>${appeal.oldGrade}</b></td></tr>');
    sb.writeln(
        '<tr style="background-color:${isApproved ? "#D1FAE5" : "#F8FAFC"};"><td><b>بعد فحص اللجنة</b></td><td>${appeal.newCoursework.toStringAsFixed(1)}</td><td>${appeal.newWritten.toStringAsFixed(1)}</td><td><b>${appeal.newTotal.toStringAsFixed(1)}</b></td><td><b>${appeal.newGrade}</b></td></tr>');
    sb.writeln('</tbody></table>');

    sb.writeln('<table class="decision-box" width="100%" dir="rtl"><tr><td>');
    sb.writeln('<b>قرار لجنة الكنترول:</b> <b>${appeal.statusLabel}</b><br>');
    sb.writeln('<b>تقرير الفحص الفني:</b> ${appeal.committeeNotes}<br>');
    sb.writeln('<b>تاريخ البت:</b> ${appeal.resolvedAt ?? appeal.createdAt}');
    sb.writeln('</td></tr></table>');

    sb.writeln('<table class="sig-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td>رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td>وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td>يعتمد، عميد الكلية<br><span style="color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 24. كشف الإرشاد الأكاديمي للطلاب المتعثرين والإنذارات (Excel)
  // =========================================================================
  static String buildProbationFollowUpExcelHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final atRiskList =
        DatabaseService.getProbationAndAtRiskStudents(department: department);

    final sb = StringBuffer();
    sb.writeln('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
        'xmlns:x="urn:schemas-microsoft-com:office:excel" '
        'xmlns="http://www.w3.org/TR/REC-html40" dir="rtl">');
    sb.writeln(
        '<head><meta http-equiv="Content-Type" content="text/html; charset=utf-8">');
    sb.writeln('<style>');
    sb.writeln(
        'body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; direction: rtl; }');
    sb.writeln('table { border-collapse: collapse; width: 100%; }');
    sb.writeln(
        'th, td { border: 0.5pt solid #94A3B8; text-align: center; padding: 6px 5px; font-size: 10pt; }');
    sb.writeln(
        '.hdr { background-color: #991B1B; color: #FFFFFF; font-size: 14pt; font-weight: bold; }');
    sb.writeln(
        '.th { background-color: #1E3A8A; color: #FFFFFF; font-weight: bold; }');
    sb.writeln('</style></head><body>');

    sb.writeln('<table>');
    sb.writeln(
        '<tr><th colspan="8" class="hdr">${_cfg.universityNameAr} - ${_cfg.facultyNameAr} | كشف الإرشاد الأكاديمي للطلاب المتعثرين والإنذارات ($semesterName - $academicYear)</th></tr>');
    sb.writeln(
        '<tr><th class="th">م</th><th class="th">رقم الجلوس</th><th class="th">اسم الطالب</th><th class="th">الشعبة</th><th class="th">المعدل التراكمي الحي</th><th class="th">عدد الإنذارات</th><th class="th">الحد الأقصى للتسجيل</th><th class="th">الموقف الأكاديمي ومواد الرسوب</th></tr>');

    for (int i = 0; i < atRiskList.length; i++) {
      final item = atRiskList[i];
      final st = item.student;
      final coursesTxt = item.failedCourses.isEmpty
          ? 'انخفاض المعدل التراكمي عن 2.00'
          : item.failedCourses.join(' ، ');
      sb.writeln(
          '<tr><td>${i + 1}</td><td><b>${st.id}</b></td><td style="text-align:right;"><b>${st.name}</b></td><td>${st.department}</td><td style="background:#FEE2E2; color:#991B1B;"><b>${item.liveCgpa.toStringAsFixed(3)}</b></td><td>${item.consecutiveProbations}</td><td>${item.liveCgpa < 2.0 ? "14 ساعة" : "18 ساعة"}</td><td style="text-align:right;"><b>${item.riskLevel}</b> — ($coursesTxt)</td></tr>');
    }
    sb.writeln('</table></body></html>');
    return sb.toString();
  }

  // =========================================================================
  // 25. كشف الإرشاد الأكاديمي للطلاب المتعثرين للطباعة
  // =========================================================================
  static String buildProbationFollowUpPrintHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final atRiskList =
        DatabaseService.getProbationAndAtRiskStudents(department: department);

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'كشف الإرشاد الأكاديمي والمتعثرين',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .frame-table { width: 100%; border: 2pt solid #991B1B; border-collapse: collapse; background-color: #FFFFFF; }
  .frame-table > tbody > tr > td.frame-body { padding: 14px; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 10px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 6px 4px; text-align: center; font-size: 9.5pt; }
  .main-table th { background-color: #991B1B; color: #FFFFFF; }
  .sig-footer-table { width: 100%; border: none; border-collapse: collapse; margin-top: 20px; border-top: 1.5pt solid #CBD5E1; }
  .sig-footer-table td { border: none; padding-top: 12px; text-align: center; font-weight: bold; font-size: 10pt; }
''',
    ));

    sb.writeln(
        '<table class="frame-table" width="100%" dir="rtl"><tbody><tr><td class="frame-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف الإرشاد الأكاديمي ومتابعة الطلاب المتعثرين والإنذارات',
      academicYear: academicYear,
      semesterName: semesterName,
      badgeLabel: 'الشعبة: $department (${atRiskList.length} حالة متابعة)',
      badgeColor: '#991B1B',
    ));

    sb.writeln(
        '<table class="main-table" width="100%" dir="rtl"><thead><tr><th width="5%">م</th><th width="11%">رقم الجلوس</th><th width="25%">اسم الطالب</th><th width="8%">الشعبة</th><th width="11%">CGPA الحي</th><th width="11%">العبء الأقصى</th><th width="29%">الموقف ومواد الرسوب الواجب إعادتها</th></tr></thead><tbody>');
    for (int i = 0; i < atRiskList.length; i++) {
      final item = atRiskList[i];
      final st = item.student;
      final coursesTxt = item.failedCourses.isEmpty
          ? 'انخفاض المعدل التراكمي عن 2.00'
          : item.failedCourses.join(' ، ');
      sb.writeln(
          '<tr><td>${i + 1}</td><td><b>${st.id}</b></td><td style="text-align:right; padding-right:6px;"><b>${st.name}</b></td><td>${st.department}</td><td style="background-color:#FEE2E2; color:#991B1B;"><b>${item.liveCgpa.toStringAsFixed(3)}</b></td><td>${item.liveCgpa < 2.0 ? "14 ساعة" : "18 ساعة"}</td><td style="text-align:right; padding-right:6px;"><b>${item.riskLevel}</b><br><span style="color:#991B1B;">$coursesTxt</span></td></tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<table class="sig-footer-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="33%">منسق الإرشاد الأكاديمي<br><br>التوقيع: ........................</td>');
    sb.writeln(
        '<td width="34%">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td width="33%">وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 26. التقرير الإحصائي الختامي لمجلس الكلية والجامعة
  // =========================================================================
  static String buildFacultyCouncilExecutiveSummaryHtml({
    required List<StudentRecord> students,
    required List<CourseMetadata> courses,
    required Map<String, Map<int, GradeEntry>> gradesMap,
    required String academicYear,
    required String semesterName,
  }) {
    final activeDepts = _cfg.activeDepartments;
    final qrSvg = buildVerificationQrSvg(
      'COUNCIL_SUMMARY|${_cfg.levelNameAr}|$academicYear|TOTAL:${students.length}',
      size: 56,
    );

    const gradeKeys = [
      'A+',
      'A',
      'A-',
      'B+',
      'B',
      'B-',
      'C+',
      'C',
      'C-',
      'D+',
      'D',
      'F',
      'Abs',
      'IC',
      'W',
      'F (غش)'
    ];
    final Map<String, int> gradeCounts = {for (final k in gradeKeys) k: 0};
    int totalEvaluations = 0;

    gradesMap.forEach((_, sMap) {
      sMap.forEach((_, g) {
        if (g.written60 != null || g.hasSpecialStatus) {
          final lg = g.letterGrade;
          if (gradeCounts.containsKey(lg)) {
            gradeCounts[lg] = gradeCounts[lg]! + 1;
            totalEvaluations++;
          }
        }
      });
    });

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'التقرير الإحصائي الختامي لمجلس الكلية',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .frame-table { width: 100%; border: 3pt double #1E3A8A; border-collapse: collapse; background-color: #FFFFFF; }
  .frame-table > tbody > tr > td.frame-body { padding: 16px; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 8px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 2px; text-align: center; font-size: 8.5pt; }
  .main-table th { background-color: #1E3A8A; color: #FFFFFF; }
  .sec-bar { width: 100%; border-collapse: collapse; margin-top: 14px; background-color: #F1F5F9; }
  .sec-bar td { border: none; border-right: 4pt solid #1E3A8A; padding: 6px 10px; font-weight: 900; font-size: 10.5pt; color: #1E3A8A; text-align: right; }
  .sig-footer-table { width: 100%; border: none; border-collapse: collapse; margin-top: 22px; border-top: 1.5pt solid #CBD5E1; }
  .sig-footer-table td { border: none; padding-top: 12px; text-align: center; vertical-align: middle; font-weight: bold; font-size: 9.5pt; }
''',
    ));

    sb.writeln(
        '<table class="frame-table" width="100%" dir="rtl"><tbody><tr><td class="frame-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'التقرير الإحصائي الختامي لاعتماد مجلس الكلية والجامعة',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'ملخص الأداء الأكاديمي وتوزيع التقديرات ومؤشرات النجاح — ${_cfg.levelNameAr}',
      badgeLabel:
          'إجمالي المقيدين: ${students.length} طالب | عدد المقررات: ${courses.length}',
      badgeColor: '#1E3A8A',
    ));

    sb.writeln(
        '<table class="sec-bar" width="100%" dir="rtl"><tr><td>أولاً: مقارنة الأداء الأكاديمي حسب الشعب / الأقسام</td></tr></table>');
    sb.writeln(
        '<table class="main-table" width="100%" dir="rtl"><thead><tr><th width="26%">الشعبة / القسم</th><th width="14%">عدد الطلاب</th><th width="15%">متوسط الفصل (GPA)</th><th width="15%">المعدل العام (CGPA)</th><th width="15%">لائحة الشرف (≥ 3.0)</th><th width="15%">الإنذار (< 2.0)</th></tr></thead><tbody>');

    for (final d in activeDepts) {
      final deptStudents =
          students.where((s) => s.department == d.code).toList();
      final count = deptStudents.length;
      double sumGpa = 0;
      double sumCgpa = 0;
      int honors = 0;
      int prob = 0;

      for (final st in deptStudents) {
        final s = DatabaseService.calculateStudentAcademicSummary(st);
        sumGpa += s.semGpa;
        sumCgpa += s.liveCgpa;
        if (s.liveCgpa >= 3.0 && s.failedCoursesCount == 0) honors++;
        if (s.totalCumEarned > 0 && s.liveCgpa < 2.0) prob++;
      }

      sb.writeln(
          '<tr><td><b>${d.name} (${d.code})</b></td><td><b>$count</b></td><td>${count > 0 ? (sumGpa / count).toStringAsFixed(3) : "0.000"}</td><td style="background-color:#FEF9C3;"><b>${count > 0 ? (sumCgpa / count).toStringAsFixed(3) : "0.000"}</b></td><td style="color:#059669;"><b>$honors</b></td><td style="color:#DC2626;"><b>$prob</b></td></tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln(
        '<table class="sec-bar" width="100%" dir="rtl"><tr><td>ثانياً: التوزيع التكراري العام للتقديرات عبر كافة المقررات (إجمالي $totalEvaluations تقييم)</td></tr></table>');
    sb.writeln('<table class="main-table" width="100%" dir="rtl"><thead><tr>');
    for (final k in gradeKeys) {
      sb.writeln('<th>$k</th>');
    }
    sb.writeln('</tr></thead><tbody><tr>');
    for (final k in gradeKeys) {
      sb.writeln('<td><b>${gradeCounts[k]}</b></td>');
    }
    sb.writeln('</tr><tr>');
    for (final k in gradeKeys) {
      final pct = totalEvaluations > 0
          ? ((gradeCounts[k]! / totalEvaluations) * 100).toStringAsFixed(1)
          : '0.0';
      sb.writeln('<td style="font-size:7.5pt; color:#475569;">$pct%</td>');
    }
    sb.writeln('</tr></tbody></table>');

    sb.writeln('<table class="sig-footer-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="21%">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td width="22%">وكيل الكلية لشئون التعليم<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td width="21%">يعتمد، عميد الكلية<br><span style="color:#1E3A8A;">${_cfg.deanName}</span></td>');
    sb.writeln(
        '<td width="22%">اعتماد رئيس الجامعة<br><span style="color:#1E3A8A;">${_cfg.presidentName}</span></td>');
    sb.writeln('<td width="14%">$qrSvg</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 27. استخراج شهادة بيان درجات طالب من الأرشيف السنوي المقفل
  // =========================================================================
  static String buildArchivedStudentTranscriptHtml({
    required AcademicArchiveSnapshot archive,
    required StudentRecord student,
  }) {
    final payload = archive.payload;
    final coursesList = (payload['courses'] as List?)
            ?.map((e) =>
                CourseMetadata.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final Map<String, Map<int, GradeEntry>> archivedGrades = {};
    if (payload['grades'] is Map) {
      (payload['grades'] as Map).forEach((cName, sMap) {
        if (sMap is Map) {
          final Map<int, GradeEntry> inner = {};
          sMap.forEach((sidKey, gVal) {
            final sid = int.tryParse(sidKey.toString());
            if (sid != null && gVal is Map) {
              inner[sid] = GradeEntry.fromJson(Map<String, dynamic>.from(gVal));
            }
          });
          archivedGrades[cName.toString()] = inner;
        }
      });
    }

    final baseHtml = buildStudentTranscriptHtml(
      student: student,
      courses: coursesList,
      gradesMap: archivedGrades,
      academicYear: archive.academicYear,
      semesterName: '${archive.semesterName} [نسخة أرشيفية معتمدة]',
    );

    return baseHtml.replaceFirst(
      'شهادة بيان درجات وتقديرات طالب',
      'شهادة بيان درجات معتمدة (مستخرج رسمي من الأرشيف)',
    );
  }

  // =========================================================================
  // 28. تصدير شيت النتيجة العام (Excel) من الأرشيف السنوي المقفل
  // =========================================================================
  static String buildArchivedMasterExcelHtml({
    required AcademicArchiveSnapshot archive,
    String department = 'ALL',
  }) {
    final payload = archive.payload;
    final studentsList = (payload['students'] as List?)
            ?.map((e) =>
                StudentRecord.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];
    final coursesList = (payload['courses'] as List?)
            ?.map((e) =>
                CourseMetadata.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final Map<String, Map<int, GradeEntry>> archivedGrades = {};
    if (payload['grades'] is Map) {
      (payload['grades'] as Map).forEach((cName, sMap) {
        if (sMap is Map) {
          final Map<int, GradeEntry> inner = {};
          sMap.forEach((sidKey, gVal) {
            final sid = int.tryParse(sidKey.toString());
            if (sid != null && gVal is Map) {
              inner[sid] = GradeEntry.fromJson(Map<String, dynamic>.from(gVal));
            }
          });
          archivedGrades[cName.toString()] = inner;
        }
      });
    }

    return buildMasterResultExcelHtml(
      students: studentsList,
      courses: coursesList,
      gradesMap: archivedGrades,
      academicYear: archive.academicYear,
      semesterName: '${archive.semesterName} (أرشيف مقفل)',
      department: department,
    );
  }

  // =========================================================================
  // 29. كشف مراجعة التخرج وإخلاء الطرف الأكاديمي (Excel)
  // =========================================================================
  static String buildGraduationAuditExcelHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    return buildGraduationAuditPrintHtml(
      academicYear: academicYear,
      semesterName: semesterName,
      department: department,
    );
  }

  // =========================================================================
  // 30. كشف مراجعة التخرج وإخلاء الطرف الأكاديمي للطباعة
  // =========================================================================
  static String buildGraduationAuditPrintHtml({
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final results = DatabaseService.runGraduationAudit(department: department);
    final eligibleCount = results.where((r) => r.isEligible).length;
    final qrSvg = buildVerificationQrSvg(
      'GRAD_AUDIT|${_cfg.levelNameAr}|$academicYear|ELIGIBLE:$eligibleCount/${results.length}',
      size: 54,
    );

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'كشف تدقيق التخرج وإخلاء الطرف الأكاديمي',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .frame-table { width: 100%; border: 2.5pt solid #065F46; border-collapse: collapse; background-color: #FFFFFF; }
  .frame-table > tbody > tr > td.frame-body { padding: 14px; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 10px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 6px 4px; text-align: center; font-size: 9.5pt; }
  .main-table th { background-color: #1E3A8A; color: #FFFFFF; }
  .sig-footer-table { width: 100%; border: none; border-collapse: collapse; margin-top: 20px; border-top: 1.5pt solid #CBD5E1; }
  .sig-footer-table td { border: none; padding-top: 12px; text-align: center; vertical-align: middle; font-weight: bold; font-size: 10pt; }
''',
    ));

    sb.writeln(
        '<table class="frame-table" width="100%" dir="rtl"><tbody><tr><td class="frame-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'كشف تدقيق متطلبات التخرج وإخلاء الطرف الأكاديمي',
      academicYear: academicYear,
      semesterName: semesterName,
      subTitle:
          'الحد الأدنى للتخرج: ${_cfg.requiredGraduationHours} ساعة معتمدة بمعدل تراكمي لا يقل عن ${_cfg.minGraduationCgpa.toStringAsFixed(2)}',
      badgeLabel:
          'المؤهلون للتخرج: $eligibleCount من أصل ${results.length} طالب (شعبة $department)',
      badgeColor: '#059669',
    ));

    sb.writeln(
        '<table class="main-table" width="100%" dir="rtl"><thead><tr><th width="5%">م</th><th width="11%">رقم الجلوس</th><th width="27%">اسم الطالب</th><th width="8%">الشعبة</th><th width="13%">الساعات المكتسبة</th><th width="11%">CGPA النهائي</th><th width="25%">موقف التخرج وإخلاء الطرف</th></tr></thead><tbody>');
    for (int i = 0; i < results.length; i++) {
      final r = results[i];
      final bg = r.isEligible ? '#ECFDF5' : '#FEF2F2';
      final color = r.isEligible ? '#065F46' : '#991B1B';
      sb.writeln(
          '<tr style="background-color:$bg;"><td>${i + 1}</td><td><b>${r.student.id}</b></td><td style="text-align:right; padding-right:6px;"><b>${r.student.name}</b></td><td>${r.student.department}</td><td><b>${r.totalEarnedHours} / ${r.requiredHours}</b></td><td><b>${r.liveCgpa.toStringAsFixed(3)}</b></td><td style="color:$color;"><b>${r.statusLabel}</b></td></tr>');
    }
    sb.writeln('</tbody></table>');

    sb.writeln('<table class="sig-footer-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="28%">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td width="30%">وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td width="28%">يعتمد، عميد الكلية<br><span style="color:#065F46;">${_cfg.deanName}</span></td>');
    sb.writeln('<td width="14%">$qrSvg</td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }

  // =========================================================================
  // 31. دليل المقررات الشامل بنفس التصميم التنفيذي للـ PDF
  // =========================================================================
  static String buildCoursesCatalogPdfStyledHtml({
    required List<CourseMetadata> courses,
    required List<StudentRecord> students,
    required String academicYear,
    required String semesterName,
    String department = 'ALL',
  }) {
    final filteredCourses = department == 'ALL'
        ? courses
        : courses.where((c) => c.departments.contains(department)).toList();

    final totalCreditHours =
        filteredCourses.fold<int>(0, (sum, c) => sum + c.creditHours);
    final coreCoursesCount =
        filteredCourses.where((c) => !c.isGeneralRequirement).length;
    final genCoursesCount =
        filteredCourses.where((c) => c.isGeneralRequirement).length;

    final sb = StringBuffer();
    sb.writeln(_buildWordCompatibleDocHead(
      title: 'دليل المقررات الدراسية وخريطة القيد - ${_cfg.levelNameAr}',
      isLandscape: false,
      marginMm: 10.0,
      extraStyles: '''
  .frame-table { width: 100%; border: 2.5pt solid #0F766E; border-collapse: collapse; background-color: #FFFFFF; }
  .frame-table > tbody > tr > td.frame-body { padding: 14px; }
  .kpi-table { width: 100%; border-collapse: collapse; margin-bottom: 12px; background-color: #F0FDFA; }
  .kpi-table td { border: 1pt solid #0D9488; padding: 6px 8px; text-align: center; font-size: 9.5pt; font-weight: bold; }
  .main-table { width: 100%; border-collapse: collapse; margin-top: 8px; }
  .main-table th, .main-table td { border: 1pt solid #475569; padding: 5px 4px; text-align: center; vertical-align: middle; font-size: 9.5pt; }
  .main-table th { background-color: #0F766E; color: #FFFFFF; font-weight: bold; }
  .col-name { text-align: right !important; padding-right: 8px !important; font-weight: bold; }
  .sig-footer-table { width: 100%; border: none; border-collapse: collapse; margin-top: 20px; border-top: 1.5pt solid #CBD5E1; }
  .sig-footer-table td { border: none; padding-top: 12px; text-align: center; font-weight: bold; font-size: 10pt; }
''',
    ));

    sb.writeln(
        '<table class="frame-table" width="100%" dir="rtl"><tbody><tr><td class="frame-body">');

    sb.writeln(ControlLogos.buildOfficialHeaderHtml(
      reportTitle: 'دليل وخريطة المقررات الدراسية وأعداد الطلاب المقيدين',
      academicYear: academicYear,
      semesterName: semesterName,
      badgeLabel: 'الشعبة: $department (${filteredCourses.length} مقرر)',
      badgeColor: '#0F766E',
    ));

    sb.writeln('<table class="kpi-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="33%">إجمالي المقررات: <span style="color:#0F766E; font-weight:900;">${filteredCourses.length} مقرر</span></td>');
    sb.writeln(
        '<td width="34%">إجمالي الساعات: <span style="color:#0F766E; font-weight:900;">$totalCreditHours ساعة</span></td>');
    sb.writeln(
        '<td width="33%">التصنيف: <span style="color:#0F766E; font-weight:900;">$coreCoursesCount تخصصي / $genCoursesCount عام</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('<table class="main-table" width="100%" dir="rtl"><thead><tr>');
    sb.writeln('<th width="5%">م</th>');
    sb.writeln('<th width="10%">الكود</th>');
    sb.writeln('<th width="29%">اسم المقرر الدراسي</th>');
    sb.writeln('<th width="7%">الساعات</th>');
    sb.writeln('<th width="18%">أستاذ المادة</th>');
    sb.writeln('<th width="10%">الشعب</th>');
    sb.writeln('<th width="11%">تاريخ الامتحان</th>');
    sb.writeln('<th width="10%">المسجلون</th>');
    sb.writeln('</tr></thead><tbody>');

    for (int i = 0; i < filteredCourses.length; i++) {
      final c = filteredCourses[i];
      final totalEnr =
          students.where((s) => s.enrolledCourses.contains(c.name)).length;
      final rowBg = (i % 2 == 1) ? ' style="background-color: #F8FAFC;"' : '';

      sb.writeln('<tr$rowBg>');
      sb.writeln('<td>${i + 1}</td>');
      sb.writeln('<td style="font-weight:900; color:#1E3A8A;">${c.code}</td>');
      sb.writeln('<td class="col-name">${c.name}</td>');
      sb.writeln('<td><b>${c.creditHours} س</b></td>');
      sb.writeln('<td>${c.instructor}</td>');
      sb.writeln('<td><b>${c.departments.join(" + ")}</b></td>');
      sb.writeln('<td>${c.examDate}</td>');
      sb.writeln(
          '<td style="background-color:#FEF9C3; font-weight:900; color:#854D0E;">$totalEnr طالب</td>');
      sb.writeln('</tr>');
    }

    sb.writeln('</tbody></table>');

    sb.writeln('<table class="sig-footer-table" width="100%" dir="rtl"><tr>');
    sb.writeln(
        '<td width="33%">رئيس لجنة الكنترول<br><span style="color:#1E3A8A;">${_cfg.controlHeadName}</span></td>');
    sb.writeln(
        '<td width="34%">وكيل الكلية لشئون التعليم والطلاب<br><span style="color:#1E3A8A;">${_cfg.viceDeanName}</span></td>');
    sb.writeln(
        '<td width="33%">يعتمد، عميد الكلية<br><span style="color:#0F766E;">${_cfg.deanName}</span></td>');
    sb.writeln('</tr></table>');

    sb.writeln('</td></tr></tbody></table>');
    sb.writeln(_buildWordCompatibleDocEnd());
    return sb.toString();
  }
}

/// نموذج شريحة توزيع الطلاب على لجنة محددة بسعة واسم مستقل
class CommitteeDistributionSlice {
  final int committeeNumber;
  final String name;
  final String building;
  final int configuredCapacity;
  final int startIndex;
  final int endIndex;
  final List<StudentRecord> students;
  final bool restartSequenceFromOne;

  CommitteeDistributionSlice({
    required this.committeeNumber,
    required this.name,
    required this.building,
    required this.configuredCapacity,
    required this.startIndex,
    required this.endIndex,
    required this.students,
    this.restartSequenceFromOne = false,
  });
}

class _ExcelGridCell {
  final String tag;
  final String attrs;
  final String trAttrs;
  final String content;
  final int startPermille;
  final int endPermille;
  final int rowspan;

  _ExcelGridCell({
    required this.tag,
    required this.attrs,
    required this.trAttrs,
    required this.content,
    required this.startPermille,
    required this.endPermille,
    required this.rowspan,
  });
}
