import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../database.dart';
import '../services/pdf/scan_report_pdf_service.dart';

class ActivityRecord {
  final String id;
  final String scanType;
  final String threatLevel;
  final String riskScore;
  final String inputPreview;
  final DateTime timestamp;
  final Map<String, dynamic> fullResult;

  const ActivityRecord({
    required this.id,
    required this.scanType,
    required this.threatLevel,
    required this.riskScore,
    required this.inputPreview,
    required this.timestamp,
    required this.fullResult,
  });

  static String _normalizeScanLabel(String rawType) {
    final lower = rawType.trim().toLowerCase();
    if (lower.contains('qr')) return 'QR Scan';
    if (lower.contains('url') || lower.contains('link')) return 'URL Scan';
    if (lower.contains('screenshot') ||
        lower.contains('image') ||
        lower.contains('ocr')) {
      return 'Screenshot Scan';
    }
    if (lower.contains('pdf') || lower.contains('doc')) return 'PDF Scan';
    if (lower.contains('text')) return 'Text Scan';
    return rawType.trim().isEmpty ? 'Scan' : rawType.trim();
  }

  factory ActivityRecord.fromScanJson(String id, Map<dynamic, dynamic> raw) {
    final map = Map<String, dynamic>.from(raw);
    final rawResult = map['result'];
    final resultMap = rawResult is Map
        ? rawResult.map((k, v) => MapEntry(k.toString(), v))
        : <String, dynamic>{};

    final threatLevel = (resultMap['threat_level'] ??
            resultMap['threatLevel'] ??
            resultMap['verdict'] ??
            resultMap['status'] ??
            'Scan Completed')
        .toString();

    final riskScore = (resultMap['risk_score'] ??
            resultMap['riskScore'] ??
            resultMap['score'] ??
            '0%')
        .toString();

    final preview = (map['source_content'] ??
            resultMap['summary'] ??
            resultMap['explanation'] ??
            '')
        .toString();

    DateTime parsedDate = DateTime.now();
    final savedAt = map['saved_at'] ?? map['timestamp'];
    if (savedAt is int) {
      parsedDate = DateTime.fromMillisecondsSinceEpoch(savedAt);
    } else if (savedAt is String) {
      final asInt = int.tryParse(savedAt);
      parsedDate = asInt != null
          ? DateTime.fromMillisecondsSinceEpoch(asInt)
          : (DateTime.tryParse(savedAt) ?? DateTime.now());
    }

    final rawType =
        (map['scan_type'] ?? map['scanType'] ?? map['node'] ?? 'Scan')
            .toString();

    return ActivityRecord(
      id: id,
      scanType: _normalizeScanLabel(rawType),
      threatLevel: threatLevel,
      riskScore: riskScore,
      inputPreview: preview,
      timestamp: parsedDate,
      fullResult: resultMap,
    );
  }

  bool get isHighRisk {
    final t = threatLevel.toLowerCase();
    return t.contains('high') ||
        t.contains('scam') ||
        t.contains('phish') ||
        t.contains('critical');
  }

  bool get isMediumRisk {
    final t = threatLevel.toLowerCase();
    return !isHighRisk &&
        (t.contains('medium') ||
            t.contains('suspicious') ||
            t.contains('moderate') ||
            t.contains('warn'));
  }

  bool get isReportableRisk => isHighRisk || isMediumRisk;

  double get numericRiskFraction {
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(riskScore);
    if (match == null) {
      if (isHighRisk) return 0.85;
      if (isMediumRisk) return 0.55;
      return 0.2;
    }
    final parsed = double.tryParse(match.group(1)!) ?? 0;
    if (parsed > 1) {
      return (parsed / 100).clamp(0.0, 1.0);
    }
    return parsed.clamp(0.0, 1.0);
  }
}

class ActivityPage extends StatefulWidget {
  final String userEmail;
  final List<ActivityRecord> activities;
  final void Function(ActivityRecord record)? onSelectActivity;
  final VoidCallback? onClearAll;
  final bool showAppBar;
  final bool autoFetchFromDb;

  const ActivityPage({
    super.key,
    required this.userEmail,
    required this.activities,
    this.onSelectActivity,
    this.onClearAll,
    this.showAppBar = false,
    this.autoFetchFromDb = true,
  });

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  static const String _officialCyberPortalUrl = 'https://cybercrime.gov.in';
  static const List<String> _scanNodes = [
    'qr',
    'url',
    'screenshots',
    'pdf',
    'text',
  ];

  String _selectedFilter = 'ALL';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  List<ActivityRecord> _dbRecords = [];
  bool _isLoading = false;
  bool _isOpeningPortal = false;
  final Set<String> _sharingIds = {};

  @override
  void initState() {
    super.initState();
    _dbRecords = List<ActivityRecord>.from(widget.activities);
    if (widget.autoFetchFromDb) {
      _fetchActivities();
    }
  }

  @override
  void didUpdateWidget(covariant ActivityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userEmail != widget.userEmail && widget.autoFetchFromDb) {
      _fetchActivities();
    } else if (widget.activities != oldWidget.activities &&
        widget.activities.isNotEmpty) {
      _dbRecords = List<ActivityRecord>.from(widget.activities);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _buildIncidentSummary(ActivityRecord item) {
    final buffer = StringBuffer()
      ..writeln('JobGuard AI - Cyber Incident Report Summary')
      ..writeln('Scan ID: ${item.id}')
      ..writeln('Scan Type: ${item.scanType}')
      ..writeln('Threat Level: ${item.threatLevel}')
      ..writeln('Risk Score: ${item.riskScore}')
      ..writeln('Detected On: ${_formatDate(item.timestamp)}')
      ..writeln('Reported By: ${widget.userEmail}')
      ..writeln('Official Portal: $_officialCyberPortalUrl')
      ..writeln('Content / Evidence Preview:')
      ..writeln(
        item.inputPreview.isNotEmpty
            ? item.inputPreview
            : 'Not available in preview',
      );
    return buffer.toString().trim();
  }

  Future<void> _copyToClipboard(String text, String snackbarMessage) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(snackbarMessage)),
    );
  }

  Future<void> _openOfficialCyberPortal() async {
    if (_isOpeningPortal) return;
    setState(() => _isOpeningPortal = true);

    final uri = Uri.parse(_officialCyberPortalUrl);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        await Clipboard.setData(
          const ClipboardData(text: _officialCyberPortalUrl),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open browser directly. Link copied: $_officialCyberPortalUrl',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        await Clipboard.setData(
          const ClipboardData(text: _officialCyberPortalUrl),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open browser directly. Link copied: $_officialCyberPortalUrl',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningPortal = false);
      }
    }
  }

  void _openCyberReportingSheet(BuildContext context, ActivityRecord item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryText =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final cardBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final accentColor = item.isHighRisk
        ? const Color(0xFFEF4444)
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706));

    final checklist = const [
      'Keep screenshots, chat logs, email headers, and payment/UPI reference IDs ready.',
      'Do not pay any further fee, deposit, or tax requested by the sender.',
      'If money or bank/OTP details were shared, contact your bank and 1930 immediately.',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: accentColor.withOpacity(0.45)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accentColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        item.isHighRisk
                            ? Icons.gpp_maybe_rounded
                            : Icons.warning_amber_rounded,
                        color: accentColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.isHighRisk
                                ? 'Report High-Risk Cyber Scam'
                                : 'Report Moderate-Risk Suspicious Offer',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: primaryText,
                            ),
                          ),
                          Text(
                            '${item.scanType} • ${item.threatLevel} (${item.riskScore})',
                            style: TextStyle(
                              fontSize: 12,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      icon: Icon(Icons.close_rounded, color: secondaryText),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: accentColor.withOpacity(0.32)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Official National Cyber Reporting Portal',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: secondaryText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      InkWell(
                        onTap: () async {
                          Navigator.pop(sheetCtx);
                          await _openOfficialCyberPortal();
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _officialCyberPortalUrl,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: accentColor,
                                  decoration: TextDecoration.underline,
                                  decorationColor: accentColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 16,
                              color: accentColor,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Cyber Helpline: 1930',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: primaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Before You Submit Your Report',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 8),
                ...checklist.map(
                  (line) => Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 17,
                          color: accentColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            line,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.38,
                              color: secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final summary = _buildIncidentSummary(item);
                          Navigator.pop(sheetCtx);
                          await _copyToClipboard(
                            summary,
                            'Incident details copied for cyber report',
                          );
                        },
                        icon: const Icon(Icons.copy_all_rounded, size: 18),
                        label: const Text('Copy Evidence'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          Navigator.pop(sheetCtx);
                          await _openOfficialCyberPortal();
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open Website'),
                        style: FilledButton.styleFrom(
                          backgroundColor: accentColor,
                          foregroundColor: item.isHighRisk
                              ? Colors.white
                              : (isDark
                                  ? const Color(0xFF0F172A)
                                  : Colors.white),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _accentForRecord(ActivityRecord item, bool isDark) {
    if (item.isHighRisk) {
      return isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
    }
    if (item.isMediumRisk) {
      return isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    }
    return isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
  }

  Color _colorForTextContent(String text, ActivityRecord item, bool isDark) {
    final lower = text.toLowerCase();
    if (lower.contains('high') ||
        lower.contains('scam') ||
        lower.contains('phish') ||
        lower.contains('critical') ||
        lower.contains('malicious') ||
        lower.contains('danger')) {
      return isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
    }
    if (lower.contains('medium') ||
        lower.contains('suspicious') ||
        lower.contains('moderate') ||
        lower.contains('warning') ||
        lower.contains('caution')) {
      return isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    }
    if (lower.contains('safe') ||
        lower.contains('low risk') ||
        lower.contains('legit') ||
        lower.contains('clean')) {
      return isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    }
    return _accentForRecord(item, isDark);
  }

  Future<void> _shareScanPdf(ActivityRecord item) async {
    if (_sharingIds.contains(item.id)) return;
    setState(() => _sharingIds.add(item.id));

    try {
      await ScanReportPdfService.shareScanReport(
        ScanReportPdfData(
          id: item.id,
          scanType: item.scanType,
          threatLevel: item.threatLevel,
          riskScore: item.riskScore,
          inputPreview: item.inputPreview,
          language: 'en',
          timestamp: item.timestamp,
          fullResult: item.fullResult,
          isHighRisk: item.isHighRisk,
          isMediumRisk: item.isMediumRisk,
        ),
        userEmail: widget.userEmail,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not share scan PDF')),
      );
    } finally {
      if (mounted) {
        setState(() => _sharingIds.remove(item.id));
      }
    }
  }

  Future<void> _fetchActivities() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    final List<Map<String, dynamic>> combinedRaw = [];
    final Set<String> seenKeys = {};

    // Pehle all-nodes fetch try karein, aur har node se alag bhi ensure karein
    final allFromService = await DatabaseService.fetchScanResults(
      userEmail: widget.userEmail,
    );
    for (final item in allFromService) {
      final id = (item['id'] ?? '').toString();
      final node = (item['node'] ?? item['scan_type'] ?? '').toString();
      final dedupKey = '$node::$id';
      if (id.isNotEmpty && seenKeys.add(dedupKey)) {
        combinedRaw.add(item);
      }
    }

    for (final node in _scanNodes) {
      final nodeRows = await DatabaseService.fetchScanResults(
        userEmail: widget.userEmail,
        scanType: node,
      );
      for (final item in nodeRows) {
        final id = (item['id'] ?? '').toString();
        final dedupKey = '$node::$id';
        if (id.isNotEmpty && seenKeys.add(dedupKey)) {
          item['node'] = node;
          item['scan_type'] = item['scan_type'] ?? node;
          combinedRaw.add(item);
        }
      }
    }

    final parsed = combinedRaw
        .map(
          (item) => ActivityRecord.fromScanJson(
            (item['id'] ?? '').toString(),
            item,
          ),
        )
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    if (!mounted) return;
    setState(() {
      _dbRecords = parsed;
      _isLoading = false;
    });
  }

  Future<void> _confirmAndDeleteSingleRecord(ActivityRecord item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          title: const Text('Delete Scan Record'),
          content: Text(
            'Are you sure you want to permanently delete the "${item.scanType}" scan record?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? const Color(0xFFEF4444) : const Color(0xFFB91C1C),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    final deleted = await DatabaseService.deleteScanResultById(
      recordId: item.id,
      userEmail: widget.userEmail,
      scanType: item.scanType,
    );

    if (!mounted) return;
    if (deleted || !widget.autoFetchFromDb) {
      setState(() {
        _dbRecords.removeWhere((r) => r.id == item.id);
        widget.activities.removeWhere((r) => r.id == item.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Scan record deleted')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete record, try again')),
      );
    }
  }

  void _openScanDetailDrawer(BuildContext context, ActivityRecord item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryText =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final surfaceBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final cardBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final accentColor = _accentForRecord(item, isDark);

    final entries = item.fullResult.entries.toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: surfaceBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                border: Border.all(
                  color: accentColor.withOpacity(0.45),
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: accentColor.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: accentColor.withOpacity(0.4),
                            ),
                          ),
                          child: Icon(
                            item.isHighRisk
                                ? Icons.gpp_bad_rounded
                                : item.isMediumRisk
                                    ? Icons.warning_amber_rounded
                                    : Icons.verified_user_rounded,
                            color: accentColor,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.scanType,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: primaryText,
                                ),
                              ),
                              Text(
                                _formatDate(item.timestamp),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Share PDF',
                          icon: Icon(
                            Icons.share_rounded,
                            color: accentColor,
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _shareScanPdf(item);
                          },
                        ),
                        IconButton(
                          tooltip: 'Delete scan',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: accentColor,
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _confirmAndDeleteSingleRecord(item);
                          },
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: Icon(Icons.close_rounded, color: secondaryText),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildDetailMetricCard(
                                label: 'Threat Level',
                                value: item.threatLevel,
                                accentColor: accentColor,
                                cardBg: accentColor.withOpacity(0.1),
                                secondaryText: secondaryText,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildDetailMetricCard(
                                label: 'Risk Score',
                                value: item.riskScore,
                                accentColor: accentColor,
                                cardBg: accentColor.withOpacity(0.1),
                                secondaryText: secondaryText,
                              ),
                            ),
                          ],
                        ),
                        if (item.isReportableRisk) ...[
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.pop(sheetCtx);
                                _openCyberReportingSheet(context, item);
                              },
                              icon: const Icon(Icons.report_gmailerrorred_rounded),
                              label: const Text('Report Cyber Fraud'),
                              style: FilledButton.styleFrom(
                                backgroundColor: accentColor,
                                foregroundColor: item.isHighRisk
                                    ? Colors.white
                                    : (isDark
                                        ? const Color(0xFF0F172A)
                                        : Colors.white),
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Text(
                          'Scanned Content / Preview',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: accentColor.withOpacity(0.28),
                            ),
                          ),
                          child: SelectableText(
                            item.inputPreview.isNotEmpty
                                ? item.inputPreview
                                : 'No content preview available.',
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: primaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Full Scan Report Details',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (entries.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              'No extra result fields found.',
                              style: TextStyle(
                                fontSize: 13,
                                color: secondaryText,
                              ),
                            ),
                          )
                        else
                          ...entries.map((entry) {
                            final keyLabel = _formatFieldKey(entry.key);
                            final valueText = _formatFieldValue(entry.value);
                            final isWarningField = entry.key
                                    .toString()
                                    .toLowerCase()
                                    .contains('warning') ||
                                entry.key
                                    .toString()
                                    .toLowerCase()
                                    .contains('threat') ||
                                entry.key
                                    .toString()
                                    .toLowerCase()
                                    .contains('risk') ||
                                entry.key
                                    .toString()
                                    .toLowerCase()
                                    .contains('flag');

                            final fieldColor = isWarningField
                                ? _colorForTextContent(
                                    '$keyLabel $valueText',
                                    item,
                                    isDark,
                                  )
                                : accentColor;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isWarningField
                                    ? fieldColor.withOpacity(0.11)
                                    : cardBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isWarningField
                                      ? fieldColor.withOpacity(0.55)
                                      : secondaryText.withOpacity(0.18),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (isWarningField) ...[
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          size: 15,
                                          color: fieldColor,
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Expanded(
                                        child: Text(
                                          keyLabel,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: fieldColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  SelectableText(
                                    valueText,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      height: 1.42,
                                      fontWeight: isWarningField
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: isWarningField
                                          ? fieldColor
                                          : primaryText,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDetailMetricCard({
    required String label,
    required String value,
    required Color accentColor,
    required Color cardBg,
    required Color secondaryText,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withOpacity(0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: accentColor,
            ),
          ),
        ],
      ),
    );
  }

  String _formatFieldKey(String key) {
    final spaced = key.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    if (spaced.isEmpty) return 'Field';
    return spaced
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty
            ? ''
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  String _formatFieldValue(dynamic val) {
    if (val == null) return '-';
    if (val is List) {
      return val.map((e) => '• ${_formatFieldValue(e)}').join('\n');
    }
    if (val is Map) {
      return val.entries
          .map((e) =>
              '${_formatFieldKey(e.key.toString())}: ${_formatFieldValue(e.value)}')
          .join('\n');
    }
    return val.toString();
  }

  List<ActivityRecord> get _sourceRecords =>
      widget.autoFetchFromDb ? _dbRecords : widget.activities;

  List<ActivityRecord> get _filteredActivities {
    return _sourceRecords.where((record) {
      if (_selectedFilter == 'HIGH' && !record.isHighRisk) return false;
      if (_selectedFilter == 'MEDIUM' && !record.isMediumRisk) return false;
      if (_selectedFilter == 'SAFE' &&
          (record.isHighRisk || record.isMediumRisk)) {
        return false;
      }

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        return record.scanType.toLowerCase().contains(q) ||
            record.threatLevel.toLowerCase().contains(q) ||
            record.inputPreview.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/$y • $h:$min';
  }

  Widget _buildStylishTitleBar(
    BuildContext context,
    bool isDark,
    double horizontalPad,
  ) {
    final startColor = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    final endColor = isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 14, horizontalPad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ShaderMask(
                shaderCallback: (bounds) => LinearGradient(
                  colors: [startColor, endColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ).createShader(bounds),
                child: const Text(
                  'Scan Activity',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: Colors.white,
                    height: 1.12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: startColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: startColor.withOpacity(0.55),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                width: 44,
                height: 3.5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  gradient: LinearGradient(
                    colors: [startColor, endColor],
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                width: 10,
                height: 3.5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  color: endColor.withOpacity(0.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    bool isDark,
    double horizontalPad,
  ) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final titleColor = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final subtitleColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final iconColor = isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0F766E);

    return LayoutBuilder(
      builder: (context, viewportConstraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            horizontalPad + 8,
            12,
            horizontalPad + 8,
            bottomInset > 0 ? 24 : 96,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (viewportConstraints.maxHeight - 24)
                  .clamp(0.0, double.infinity),
            ),
            child: Center(
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B).withOpacity(0.85)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: iconColor.withOpacity(0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.history_toggle_off_rounded,
                        size: 32,
                        color: iconColor,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No scan activity yet',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your completed scans will appear here automatically.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: subtitleColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBodyContent(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allRecords = _sourceRecords;
    final items = _filteredActivities;

    final totalCount = allRecords.length;
    final highRiskCount = allRecords.where((e) => e.isHighRisk).length;
    final mediumRiskCount = allRecords.where((e) => e.isMediumRisk).length;
    final safeCount = totalCount - highRiskCount - mediumRiskCount;

    final primaryTextColor =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryTextColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final inputFillColor =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final inputBorderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final focusedBorderColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isCompact = width < 420;
        final isWide = width >= 700;
        final horizontalPad = isWide ? 24.0 : 16.0;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.showAppBar)
                  _buildStylishTitleBar(context, isDark, horizontalPad),
                Padding(
                  padding: EdgeInsets.fromLTRB(horizontalPad, 6, horizontalPad, 6),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: primaryTextColor,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search scan type, threat, or text...',
                      hintStyle: TextStyle(
                        fontSize: 13.5,
                        color: secondaryTextColor,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: secondaryTextColor,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: secondaryTextColor,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 11,
                        horizontal: 14,
                      ),
                      filled: true,
                      fillColor: inputFillColor,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: inputBorderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: inputBorderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: focusedBorderColor,
                          width: 1.6,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(horizontalPad, 4, horizontalPad, 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterButton(
                          value: 'ALL',
                          label: 'All',
                          count: totalCount,
                          isDark: isDark,
                          accent: isDark
                              ? const Color(0xFF2DD4BF)
                              : const Color(0xFF0F766E),
                        ),
                        const SizedBox(width: 8),
                        _buildFilterButton(
                          value: 'HIGH',
                          label: 'High Risk',
                          count: highRiskCount,
                          isDark: isDark,
                          accent: isDark
                              ? const Color(0xFFF87171)
                              : const Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 8),
                        _buildFilterButton(
                          value: 'MEDIUM',
                          label: 'Moderate Risk',
                          count: mediumRiskCount,
                          isDark: isDark,
                          accent: isDark
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        _buildFilterButton(
                          value: 'SAFE',
                          label: 'Safe',
                          count: safeCount,
                          isDark: isDark,
                          accent: isDark
                              ? const Color(0xFF34D399)
                              : const Color(0xFF059669),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _isLoading && allRecords.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : items.isEmpty
                          ? _buildEmptyState(context, isDark, horizontalPad)
                          : RefreshIndicator(
                              onRefresh: _fetchActivities,
                              child: ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: EdgeInsets.fromLTRB(
                                  horizontalPad,
                                  6,
                                  horizontalPad,
                                  96,
                                ),
                                itemCount: items.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final item = items[index];
                                  final accentColor =
                                      _accentForRecord(item, isDark);
                                  final badgeBg = isDark
                                      ? accentColor.withOpacity(0.18)
                                      : accentColor.withOpacity(0.10);
                                  final badgeTextColor = accentColor;
                                  final isSharing =
                                      _sharingIds.contains(item.id);

                                  final threatBadge = Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeBg,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: accentColor.withOpacity(0.65),
                                      ),
                                    ),
                                    child: Text(
                                      item.threatLevel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: badgeTextColor,
                                      ),
                                    ),
                                  );

                                  final shareButton = IconButton(
                                    tooltip: 'Share PDF',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 34,
                                      minHeight: 34,
                                    ),
                                    icon: isSharing
                                        ? SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: accentColor,
                                            ),
                                          )
                                        : Icon(
                                            Icons.share_rounded,
                                            size: 19,
                                            color: accentColor,
                                          ),
                                    onPressed: isSharing
                                        ? null
                                        : () => _shareScanPdf(item),
                                  );

                                  final deleteButton = IconButton(
                                    tooltip: 'Delete record',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 34,
                                      minHeight: 34,
                                    ),
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: isDark
                                          ? const Color(0xFFFCA5A5)
                                          : const Color(0xFFB91C1C),
                                    ),
                                    onPressed: () =>
                                        _confirmAndDeleteSingleRecord(item),
                                  );

                                  return Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(18),
                                      onTap: () {
                                        _openScanDetailDrawer(context, item);
                                        widget.onSelectActivity?.call(item);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF1E293B)
                                              : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          border: Border.all(
                                            color: accentColor.withOpacity(
                                              isDark ? 0.45 : 0.28,
                                            ),
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(
                                                isDark ? 0.22 : 0.05,
                                              ),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.center,
                                              children: [
                                                Container(
                                                  padding:
                                                      const EdgeInsets.all(8),
                                                  decoration: BoxDecoration(
                                                    color: badgeBg,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                  ),
                                                  child: Icon(
                                                    item.isHighRisk
                                                        ? Icons.gpp_bad_rounded
                                                        : item.isMediumRisk
                                                            ? Icons
                                                                .warning_amber_rounded
                                                            : Icons
                                                                .verified_user_rounded,
                                                    size: 18,
                                                    color: accentColor,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        item.scanType,
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 14.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color:
                                                              primaryTextColor,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 1),
                                                      Text(
                                                        _formatDate(
                                                            item.timestamp),
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                          color:
                                                              secondaryTextColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (!isCompact) ...[
                                                  const SizedBox(width: 6),
                                                  threatBadge,
                                                ],
                                                const SizedBox(width: 2),
                                                shareButton,
                                                deleteButton,
                                              ],
                                            ),
                                            if (isCompact) ...[
                                              const SizedBox(height: 8),
                                              threatBadge,
                                            ],
                                            const SizedBox(height: 10),
                                            Text(
                                              item.inputPreview,
                                              maxLines: isWide ? 3 : 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                height: 1.38,
                                                fontWeight: FontWeight.w500,
                                                color: primaryTextColor,
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                  'Risk Score',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: secondaryTextColor,
                                                  ),
                                                ),
                                                Text(
                                                  item.riskScore,
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: accentColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 5),
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: LinearProgressIndicator(
                                                value: item.numericRiskFraction,
                                                minHeight: 6,
                                                backgroundColor: accentColor
                                                    .withOpacity(0.18),
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                        Color>(
                                                  accentColor,
                                                ),
                                              ),
                                            ),
                                            if (item.isReportableRisk) ...[
                                              const SizedBox(height: 12),
                                              SizedBox(
                                                width: double.infinity,
                                                child: FilledButton.icon(
                                                  onPressed: () =>
                                                      _openCyberReportingSheet(
                                                    context,
                                                    item,
                                                  ),
                                                  icon: Icon(
                                                    item.isHighRisk
                                                        ? Icons.gpp_maybe_rounded
                                                        : Icons
                                                            .warning_amber_rounded,
                                                    size: 18,
                                                  ),
                                                  label: const Text(
                                                    'Report Cyber Fraud',
                                                  ),
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor:
                                                        accentColor,
                                                    foregroundColor: isDark
                                                        ? const Color(0xFF0F172A)
                                                        : Colors.white,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      vertical: 10,
                                                      horizontal: 14,
                                                    ),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        12,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showAppBar) {
      return _buildBodyContent(context);
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchActivities,
          ),
        ],
      ),
      body: _buildBodyContent(context),
    );
  }

  Widget _buildFilterButton({
    required String value,
    required String label,
    required int count,
    required bool isDark,
    required Color accent,
  }) {
    final isSelected = _selectedFilter == value;
    final unselectedBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final unselectedText =
        isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
    final selectedText =
        isDark ? const Color(0xFF0F172A) : Colors.white;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => setState(() => _selectedFilter = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? accent : unselectedBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isSelected ? accent : accent.withOpacity(0.42),
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: accent.withOpacity(0.28),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? selectedText : unselectedText,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                          ? Colors.black.withOpacity(0.16)
                          : Colors.white.withOpacity(0.24))
                      : accent.withOpacity(isDark ? 0.22 : 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? selectedText : accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
 