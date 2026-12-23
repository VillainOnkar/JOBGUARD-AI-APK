import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_native_html_to_pdf/flutter_native_html_to_pdf.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class ScanReportPdfData {
  final String id;
  final String scanType;
  final String threatLevel;
  final String riskScore;
  final String inputPreview;
  final String language;
  final DateTime timestamp;
  final Map<String, dynamic> fullResult;
  final bool isHighRisk;
  final bool isMediumRisk;

  const ScanReportPdfData({
    required this.id,
    required this.scanType,
    required this.threatLevel,
    required this.riskScore,
    required this.inputPreview,
    this.language = 'en',
    required this.timestamp,
    required this.fullResult,
    this.isHighRisk = false,
    this.isMediumRisk = false,
  });
}

class ScanReportPdfService {
  static Map<String, String> _getPdfLabels(String lang) {
    switch (lang) {
      case 'hi':
        return {
          'brand': 'JobGuard AI',
          'subtitle':
              'यह प्रतिवेदन संदिग्ध नौकरी/भर्ती गतिविधि के AI विश्लेषण के लिए तैयार किया गया है। सही और सुरक्षित निर्णय लेने के लिए सभी विवरणों की पुष्टि अवश्य करें।',
          'title': 'स्कैन एवं फ्रॉड रिपोर्ट',
          'metaSection': 'रिपोर्ट विवरण',
          'scanType': 'स्कैन प्रकार',
          'language': 'भाषा',
          'generatedOn': 'रिपोर्ट दिनांक',
          'statusSection': 'जोखिम मूल्यांकन',
          'input': 'प्रस्तुत इनपुट विवरण',
          'threat': 'खतरे का स्तर',
          'risk': 'जोखिम स्कोर',
          'summary': 'निष्कर्ष सारांश',
          'warnings': 'चेतावनी के संकेत',
          'evidence': 'साक्ष्य विवरण',
          'advice': 'सुरक्षा सलाह',
          'noInput': 'कोई इनपुट उपलब्ध नहीं है',
          'notAvailable': 'उपलब्ध नहीं है',
          'footer':
              'यह प्रतिवेदन AI-सहायता प्राप्त विश्लेषण पर आधारित है; कोई भी भुगतान या निजी जानकारी साझा करने से पहले स्रोत की पुष्टि करें।',
        };
      case 'mr':
        return {
          'brand': 'JobGuard AI',
          'subtitle':
              'हा अहवाल संशयास्पद नोकरी/भरती संदेशांच्या AI विश्लेषणासाठी तयार केला आहे. कोणताही निर्णय घेण्यापूर्वी सर्व माहितीची खात्री करणे आवश्यक आहे.',
          'title': 'स्कॅन व फसवणूक अहवाल',
          'metaSection': 'अहवाल तपशील',
          'scanType': 'स्कॅन प्रकार',
          'language': 'भाषा',
          'generatedOn': 'अहवाल दिनांक',
          'statusSection': 'जोखीम मूल्यमापन',
          'input': 'सादर केलेला इनपुट तपशील',
          'threat': 'धोक्याची पातळी',
          'risk': 'जोखीम स्कोअर',
          'summary': 'निष्कर्ष सारांश',
          'warnings': 'इशारा चिन्हे',
          'evidence': 'पुरावा तपशील',
          'advice': 'सुरक्षितता सल्ला',
          'noInput': 'कोणताही इनपुट उपलब्ध नाही',
          'notAvailable': 'उपलब्ध नाही',
          'footer':
              'हा अहवाल AI-आधारित विश्लेषणावर आधारित आहे; पैसे किंवा वैयक्तिक माहिती देण्यापूर्वी खात्री करा.',
        };
      case 'kn':
        return {
          'brand': 'JobGuard AI',
          'subtitle':
              'ಈ ವರದಿಯು ಶಂಕಿತ ಉದ್ಯೋಗ/ನೇಮಕಾತಿ ಚಟುವಟಿಕೆಯ AI ವಿಶ್ಲೇಷಣೆಗಾಗಿ ಸಿದ್ಧಪಡಿಸಲಾಗಿದೆ. ಯಾವುದೇ ನಿರ್ಧಾರ ತೆಗೆದುಕೊಳ್ಳುವ ಮೊದಲು ವಿವರಗಳನ್ನು ಖಚಿತಪಡಿಸಿಕೊಳ್ಳಿ.',
          'title': 'ಸ್ಕ್ಯಾನ್ ಮತ್ತು ವಂಚನೆ ವರದಿ',
          'metaSection': 'ವರದಿ ವಿವರಗಳು',
          'scanType': 'ಸ್ಕ್ಯಾನ್ ಪ್ರಕಾರ',
          'language': 'ಭಾಷೆ',
          'generatedOn': 'ವರದಿ ದಿನಾಂಕ',
          'statusSection': 'ಅಪಾಯದ ಮೌಲ್ಯಮಾಪನ',
          'input': 'ಸಲ್ಲಿಸಿದ ಇನ್‌ಪುಟ್ ವಿವರ',
          'threat': 'ಅಪಾಯದ ಮಟ್ಟ',
          'risk': 'ಅಪಾಯದ ಅಂಕ',
          'summary': 'ಸಾರಾಂಶ',
          'warnings': 'ಎಚ್ಚರಿಕೆ ಚಿಹ್ನೆಗಳು',
          'evidence': 'ಪುರಾವೆ ವಿವರ',
          'advice': 'ಸುರಕ್ಷತಾ ಸಲಹೆ',
          'noInput': 'ಯಾವುದೇ ಇನ್‌ಪುಟ್ ಲಭ್ಯವಿಲ್ಲ',
          'notAvailable': 'ಲಭ್ಯವಿಲ್ಲ',
          'footer':
              'ಈ ವರದಿಯು AI ವಿಶ್ಲೇಷಣೆಯನ್ನು ಆಧರಿಸಿದೆ; ಹಣ ಅಥವಾ ವೈಯಕ್ತಿಕ ಮಾಹಿತಿ ಹಂಚಿಕೊಳ್ಳುವ ಮೊದಲು ದೃಢಪಡಿಸಿ.',
        };
      default:
        return {
          'brand': 'JobGuard AI',
          'subtitle':
              'This report is generated to assess potentially fraudulent or suspicious job/recruitment activity. Please review all details carefully to help resolve and verify the matter safely.',
          'title': 'Scan Fraud Report',
          'metaSection': 'Report Details',
          'scanType': 'Scan Type',
          'language': 'Language',
          'generatedOn': 'Date of Report',
          'statusSection': 'Risk Assessment',
          'input': 'Provided Input Details',
          'threat': 'Threat Status',
          'risk': 'Risk Score',
          'summary': 'Detection Summary',
          'warnings': 'Warning Signs',
          'evidence': 'Evidence Breakdown',
          'advice': 'Safety Advice',
          'noInput': 'No input available',
          'notAvailable': 'Not available',
          'footer':
              'AI-assisted analysis for guidance only. Always verify job offers and employers independently.',
        };
    }
  }

  static String _languageDisplayName(String code) {
    switch (code) {
      case 'hi':
        return 'हिंदी (hi)';
      case 'mr':
        return 'मराठी (mr)';
      case 'kn':
        return 'ಕನ್ನಡ (kn)';
      default:
        return 'English (en)';
    }
  }

  static String _formatReportDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/$y  $h:$min';
  }

  static String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static String _formatReadableText(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return cleaned;

    if (cleaned.startsWith('[') &&
        cleaned.endsWith(']') &&
        cleaned.length > 2) {
      final inner = cleaned.substring(1, cleaned.length - 1).trim();
      final parts = inner
          .split(RegExp(r',\s*(?![^()]*\))'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (parts.length > 1) {
        cleaned = parts.map((p) => '• $p').join('\n');
      } else {
        cleaned = inner;
      }
    }

    cleaned = cleaned
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    return cleaned;
  }

  static String _renderFormattedHtml(String raw) {
    final formatted = _formatReadableText(raw);
    final lines = formatted.split('\n');
    final buffer = StringBuffer();

    for (final line in lines) {
      if (line.isEmpty) {
        buffer.write('<div class="spacer"></div>');
        continue;
      }

      final colonIdx = line.indexOf(':');
      if (colonIdx > 1 && colonIdx < 36 && !line.startsWith('http')) {
        final keyPart = line.substring(0, colonIdx).trim();
        final valPart = line.substring(colonIdx + 1).trim();
        if (valPart.isNotEmpty) {
          buffer.write(
            '<div class="kv-line"><span class="kv-key">${_escapeHtml(keyPart)}:</span> '
            '<span class="kv-val">${_escapeHtml(valPart)}</span></div>',
          );
          continue;
        }
      }

      if (line.startsWith('• ') || line.startsWith('- ')) {
        final itemText = line.substring(2).trim();
        buffer.write(
          '<div class="bullet-line"><span class="bullet-dot">▪</span> '
          '<span>${_escapeHtml(itemText)}</span></div>',
        );
        continue;
      }

      buffer.write('<p class="para-line">${_escapeHtml(line)}</p>');
    }

    return buffer.toString();
  }

  static String _buildReportHtml(ScanReportPdfData item) {
    final safeLang = item.language.trim().isEmpty ? 'en' : item.language.trim();
    final labels = _getPdfLabels(safeLang);
    final res = item.fullResult;

    final inputText = item.inputPreview.trim().isNotEmpty
        ? item.inputPreview.trim()
        : labels['noInput']!;

    final threatText =
        (res['threat_level']?.toString().trim().isNotEmpty == true
                ? res['threat_level'].toString().trim()
                : item.threatLevel.trim())
            .isNotEmpty
            ? (res['threat_level']?.toString().trim().isNotEmpty == true
                ? res['threat_level'].toString().trim()
                : item.threatLevel.trim())
            : labels['notAvailable']!;

    final riskText =
        (res['risk_score']?.toString().trim().isNotEmpty == true
                ? res['risk_score'].toString().trim()
                : item.riskScore.trim())
            .isNotEmpty
            ? (res['risk_score']?.toString().trim().isNotEmpty == true
                ? res['risk_score'].toString().trim()
                : item.riskScore.trim())
            : labels['notAvailable']!;

    final summaryText =
        res['detection_summary']?.toString().trim().isNotEmpty == true
            ? res['detection_summary'].toString().trim()
            : (res['summary']?.toString().trim().isNotEmpty == true
                ? res['summary'].toString().trim()
                : labels['notAvailable']!);

    final warningsText =
        res['warning_signs']?.toString().trim().isNotEmpty == true
            ? res['warning_signs'].toString().trim()
            : labels['notAvailable']!;

    final evidenceText =
        res['evidence']?.toString().trim().isNotEmpty == true
            ? res['evidence'].toString().trim()
            : labels['notAvailable']!;

    final adviceText =
        res['recommended_action']?.toString().trim().isNotEmpty == true
            ? res['recommended_action'].toString().trim()
            : labels['notAvailable']!;

    final isHighRisk = threatText.toLowerCase().contains('high') ||
        threatText.toLowerCase().contains('scam') ||
        threatText.toLowerCase().contains('phish') ||
        item.isHighRisk;

    final statusColor = isHighRisk ? '#B91C1C' : '#0F766E';
    final statusBg = isHighRisk ? '#FEF2F2' : '#F0FDFA';
    final scanTypeValue = item.scanType.trim().isEmpty
        ? labels['notAvailable']!
        : item.scanType.trim();
    final generatedStamp = _formatReportDate(item.timestamp);

    return '''
<!DOCTYPE html>
<html lang="${_escapeHtml(safeLang)}">
<head>
  <meta charset="UTF-8">
  <style>
    @page {
      size: A4;
      margin: 0;
    }
    * {
      box-sizing: border-box;
      word-break: normal;
      overflow-wrap: break-word;
    }
    body {
      margin: 0;
      padding: 0;
      font-family: "Noto Sans", "Noto Sans Devanagari", "Noto Sans Kannada", "Nirmala UI", sans-serif;
      font-size: 9.6pt;
      line-height: 1.45;
      color: #1E293B;
      background: #FFFFFF;
    }
    .hero-header {
      background: #283593;
      color: #FFFFFF;
      padding: 20px 26px 18px 26px;
    }
    .hero-top {
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 12px;
      margin-bottom: 8px;
    }
    .hero-title {
      font-size: 18pt;
      font-weight: 700;
      color: #FFFFFF;
      margin: 0;
    }
    .brand-tag {
      font-size: 11pt;
      font-weight: 700;
      color: #FFFFFF;
      border: 1px solid rgba(255, 255, 255, 0.35);
      padding: 4px 10px;
      border-radius: 5px;
      white-space: nowrap;
    }
    .hero-sub {
      font-size: 8.8pt;
      line-height: 1.4;
      color: #E8EAF6;
      margin: 0;
      max-width: 92%;
    }
    .content-wrap {
      padding: 16px 26px 22px 26px;
    }
    .sec-heading {
      font-size: 11.2pt;
      font-weight: 700;
      color: #283593;
      margin: 14px 0 8px 0;
    }
    .sec-heading:first-child {
      margin-top: 2px;
    }
    .grid-3 {
      display: flex;
      gap: 10px;
      margin-bottom: 6px;
    }
    .grid-2 {
      display: flex;
      gap: 10px;
      margin-bottom: 6px;
    }
    .field-col {
      flex: 1;
    }
    .field-label {
      font-size: 8.4pt;
      font-weight: 600;
      color: #334155;
      margin-bottom: 4px;
    }
    .field-box {
      border: 1px solid #94A3B8;
      border-radius: 6px;
      background: #FFFFFF;
      padding: 8px 10px;
      font-size: 9.4pt;
      color: #0F172A;
      min-height: 32px;
    }
    .field-box.status-card {
      background: $statusBg;
      border-color: $statusColor;
      color: $statusColor;
      font-weight: 700;
    }
    .large-box {
      border: 1px solid #94A3B8;
      border-radius: 6px;
      background: #FFFFFF;
      padding: 9px 12px;
      font-size: 9.4pt;
      line-height: 1.48;
      color: #1E293B;
      margin-bottom: 6px;
    }
    .large-box.warn-box {
      border-color: #DC2626;
      background: #FFFDFD;
    }
    .large-box.advice-box {
      border-color: #283593;
      background: #F8FAFC;
    }
    .para-line {
      margin: 0 0 5px 0;
    }
    .para-line:last-child {
      margin-bottom: 0;
    }
    .kv-line {
      margin: 0 0 4px 0;
    }
    .kv-key {
      font-weight: 700;
      color: #0F172A;
    }
    .bullet-line {
      margin: 0 0 4px 0;
      padding-left: 4px;
    }
    .bullet-dot {
      color: #283593;
      font-weight: 700;
      margin-right: 4px;
    }
    .spacer {
      height: 6px;
    }
    .footer-note {
      margin-top: 14px;
      padding-top: 8px;
      border-top: 1px solid #CBD5E1;
      font-size: 7.8pt;
      line-height: 1.35;
      color: #64748B;
    }
    .bottom-bar {
      height: 14px;
      background: #283593;
      width: 100%;
    }
  </style>
</head>
<body>
  <div class="hero-header">
    <div class="hero-top">
      <h1 class="hero-title">${_escapeHtml(labels['title']!)}</h1>
      <div class="brand-tag">${_escapeHtml(labels['brand']!)}</div>
    </div>
    <p class="hero-sub">${_escapeHtml(labels['subtitle']!)}</p>
  </div>

  <div class="content-wrap">
    <div class="sec-heading">${_escapeHtml(labels['metaSection']!)}</div>
    <div class="grid-3">
      <div class="field-col">
        <div class="field-label">${_escapeHtml(labels['scanType']!)}</div>
        <div class="field-box">${_escapeHtml(scanTypeValue)}</div>
      </div>
      <div class="field-col">
        <div class="field-label">${_escapeHtml(labels['language']!)}</div>
        <div class="field-box">${_escapeHtml(_languageDisplayName(safeLang))}</div>
      </div>
      <div class="field-col">
        <div class="field-label">${_escapeHtml(labels['generatedOn']!)}</div>
        <div class="field-box">${_escapeHtml(generatedStamp)}</div>
      </div>
    </div>

    <div class="sec-heading">${_escapeHtml(labels['statusSection']!)}</div>
    <div class="grid-2">
      <div class="field-col">
        <div class="field-label">${_escapeHtml(labels['threat']!)}</div>
        <div class="field-box status-card">${_escapeHtml(threatText)}</div>
      </div>
      <div class="field-col">
        <div class="field-label">${_escapeHtml(labels['risk']!)}</div>
        <div class="field-box status-card">${_escapeHtml(riskText)}</div>
      </div>
    </div>

    <div class="sec-heading">${_escapeHtml(labels['input']!)}</div>
    <div class="large-box">${_renderFormattedHtml(inputText)}</div>

    <div class="sec-heading">${_escapeHtml(labels['summary']!)}</div>
    <div class="large-box">${_renderFormattedHtml(summaryText)}</div>

    <div class="sec-heading">${_escapeHtml(labels['warnings']!)}</div>
    <div class="large-box warn-box">${_renderFormattedHtml(warningsText)}</div>

    <div class="sec-heading">${_escapeHtml(labels['evidence']!)}</div>
    <div class="large-box">${_renderFormattedHtml(evidenceText)}</div>

    <div class="sec-heading">${_escapeHtml(labels['advice']!)}</div>
    <div class="large-box advice-box">${_renderFormattedHtml(adviceText)}</div>

    <div class="footer-note">
      ${_escapeHtml(labels['footer']!)}
    </div>
  </div>

  <div class="bottom-bar"></div>
</body>
</html>
''';
  }

  static String _formatKey(String key) {
    final spaced = key.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    if (spaced.isEmpty) return 'Field';
    return spaced
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty
            ? ''
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  static String _formatValue(dynamic val) {
    if (val == null) return '-';
    if (val is List) {
      return val.map((e) => '• ${_formatValue(e)}').join('\n');
    }
    if (val is Map) {
      return val.entries
          .map((e) =>
              '${_formatKey(e.key.toString())}: ${_formatValue(e.value)}')
          .join('\n');
    }
    return val.toString();
  }

  static Future<Uint8List> _buildFallbackPdfBytes(
    ScanReportPdfData item, {
    String? userEmail,
  }) async {
    final doc = pw.Document();
    final statusColor = item.isHighRisk
        ? PdfColors.red700
        : item.isMediumRisk
            ? PdfColors.amber800
            : PdfColors.teal700;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: statusColor, width: 1.5),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'SCAN REPORT - ${item.scanType.toUpperCase()}',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                    color: statusColor,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text('Generated: ${_formatReportDate(item.timestamp)}'),
                if (userEmail != null && userEmail.trim().isNotEmpty)
                  pw.Text('User: $userEmail'),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Threat Level',
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        item.threatLevel,
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Risk Score',
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        item.riskScore,
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Scanned Content / Preview',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              item.inputPreview.isNotEmpty
                  ? item.inputPreview
                  : 'No content preview available.',
              style: const pw.TextStyle(fontSize: 11),
            ),
          ),
          if (item.fullResult.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              'Scan Details',
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            ...item.fullResult.entries.map(
              (e) => pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 8),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey50,
                  border: pw.Border.all(color: PdfColors.grey200),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _formatKey(e.key),
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey800,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      _formatValue(e.value),
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  static Future<void> shareScanReport(
    ScanReportPdfData item, {
    String? userEmail,
  }) async {
    final safeLang = item.language.trim().isEmpty ? 'en' : item.language.trim();
    final cleanType = item.scanType
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final baseFileName =
        '${cleanType.isEmpty ? 'scan' : cleanType}_report_${item.id.isEmpty ? 'item' : item.id}';

    Uint8List? pdfBytes;

    try {
      final tempDir = await getTemporaryDirectory();
      final htmlContent = _buildReportHtml(item);

      final Object? generated = await FlutterNativeHtmlToPdf().convertHtmlToPdf(
        html: htmlContent,
        targetDirectory: tempDir.path,
        targetName: baseFileName,
      );

      String? pdfPath;
      if (generated is String) {
        pdfPath = generated;
      } else if (generated != null) {
        try {
          final dynamic dyn = generated;
          final dynamic rawPath = dyn.path;
          if (rawPath is String) {
            pdfPath = rawPath;
          }
        } catch (_) {}
      }

      if (pdfPath != null && pdfPath.isNotEmpty) {
        final file = File(pdfPath);
        if (await file.exists()) {
          pdfBytes = await file.readAsBytes();
        }
      }
    } catch (_) {
      pdfBytes = null;
    }

    pdfBytes ??= await _buildFallbackPdfBytes(item, userEmail: userEmail);

    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: '${baseFileName}_$safeLang.pdf',
    );
  }
}