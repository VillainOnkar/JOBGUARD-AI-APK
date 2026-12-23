import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../services/groq_scan_service.dart';
import '../services/pdf/scan_report_pdf_service.dart';
import '../database.dart';

class ScanScreen extends StatefulWidget {
  final String? userEmail;

  const ScanScreen({super.key, this.userEmail});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final _urlController = TextEditingController();
  final _textController = TextEditingController();
  final _screenshotTextController = TextEditingController();
  final _pdfTextController = TextEditingController();
  final _userQueryController = TextEditingController();

  bool _isAnalyzing = false;
  bool _isSaving = false;
  bool _isSharing = false;

  final FlutterTts _flutterTts = FlutterTts();
  final ImagePicker _imagePicker = ImagePicker();

  String _selectedLanguage = 'en';

  String? _selectedPdfName;
  String? _selectedScreenshotName;

  Map<String, dynamic>? _currentScanResult;

  List<Map<String, String>> _chatHistory = [];

  String _activeScanType = '';
  String _activeSourceContent = '';

  bool _hasQrCaptured = false;
  String? _capturedQrData;

  bool _isQrCameraOpen = false;
  bool _qrDetectionHandled = false;

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 5, vsync: this);

    _initTts();

    _urlController.addListener(() => setState(() {}));
    _textController.addListener(() => setState(() {}));
    _screenshotTextController.addListener(() => setState(() {}));
    _pdfTextController.addListener(() => setState(() {}));
  }

  Future<void> _initTts() async {
    try {
      await _updateTtsLanguage(_selectedLanguage);
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
    } catch (_) {}
  }

  Future<void> _updateTtsLanguage(String langCode) async {
    String ttsLocale = 'en-IN';

    if (langCode == 'hi') ttsLocale = 'hi-IN';
    if (langCode == 'mr') ttsLocale = 'mr-IN';
    if (langCode == 'kn') ttsLocale = 'kn-IN';

    try {
      await _flutterTts.setLanguage(ttsLocale);
    } catch (_) {
      await _flutterTts.setLanguage('en-US');
    }
  }

  Future<void> _speakResult(String textToSpeak) async {
    try {
      await _flutterTts.stop();
      await _flutterTts.speak(textToSpeak);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();

    _urlController.dispose();
    _textController.dispose();
    _screenshotTextController.dispose();
    _pdfTextController.dispose();
    _userQueryController.dispose();

    try {
      _flutterTts.stop();
    } catch (_) {}

    super.dispose();
  }

  // ============================
  // SAVE
  // ============================

  Future<void> _saveCurrentScan() async {
    if (_currentScanResult == null || _isSaving) return;

    setState(() => _isSaving = true);

    final res = await DatabaseService.saveScanResult(
      scanType: _activeScanType.isEmpty ? "Unknown Scan" : _activeScanType,
      sourceContent: _activeSourceContent,
      language: _selectedLanguage,
      result: Map<String, String>.from(_currentScanResult!),
      chatHistory: _chatHistory
          .map((item) => Map<String, String>.from(item))
          .toList(),
      userEmail: widget.userEmail,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    final ok = res['status'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? "Saved." : "Failed to save."),
      ),
    );
  }

  // ============================
  // SHARE PDF VIA SERVICE
  // ============================

  Future<void> _shareScanPdf() async {
    if (_currentScanResult == null || _isSharing) return;

    setState(() => _isSharing = true);

    try {
      final res = _currentScanResult!;
      final threatLevel =
          res['threat_level']?.toString().trim().isNotEmpty == true
              ? res['threat_level'].toString().trim()
              : 'Not available';
      final riskScore =
          res['risk_score']?.toString().trim().isNotEmpty == true
              ? res['risk_score'].toString().trim()
              : 'Not available';

      final lowerThreat = threatLevel.toLowerCase();
      final isHighRisk = lowerThreat.contains('high') ||
          lowerThreat.contains('scam') ||
          lowerThreat.contains('phish') ||
          lowerThreat.contains('critical');
      final isMediumRisk = !isHighRisk &&
          (lowerThreat.contains('medium') ||
              lowerThreat.contains('suspicious') ||
              lowerThreat.contains('moderate') ||
              lowerThreat.contains('warn'));

      await ScanReportPdfService.shareScanReport(
        ScanReportPdfData(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          scanType: _activeScanType.isEmpty ? 'Scan' : _activeScanType,
          threatLevel: threatLevel,
          riskScore: riskScore,
          inputPreview: _activeSourceContent,
          language: _selectedLanguage,
          timestamp: DateTime.now(),
          fullResult: Map<String, dynamic>.from(res),
          isHighRisk: isHighRisk,
          isMediumRisk: isMediumRisk,
        ),
        userEmail: widget.userEmail,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not share PDF: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  // ============================
  // RESET
  // ============================

  void _resetAllInputs() {
    setState(() {
      _urlController.clear();
      _textController.clear();
      _screenshotTextController.clear();
      _selectedScreenshotName = null;

      _pdfTextController.clear();
      _selectedPdfName = null;

      _userQueryController.clear();

      _hasQrCaptured = false;
      _capturedQrData = null;

      _isQrCameraOpen = false;
      _qrDetectionHandled = false;

      _currentScanResult = null;
      _chatHistory.clear();
    });

    try {
      _flutterTts.stop();
    } catch (_) {}

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Reset complete. Choose a new scan method."),
      ),
    );
  }

  // ============================
  // INPUT SOURCE
  // ============================

  String _getInputForScanType(String scanType) {
    switch (scanType) {
      case 'URL Scan':
        return _urlController.text.trim();

      case 'QR Scan':
        return _capturedQrData?.trim() ?? '';

      case 'Screenshot Scan':
        return _screenshotTextController.text.trim();

      case 'PDF Scan':
        return _pdfTextController.text.trim();

      case 'Text Scan':
        return _textController.text.trim();

      default:
        return '';
    }
  }

  // ============================
  // AI SCAN EXECUTION
  // ============================

  Future<void> _executeAiScan(
    String scanType,
    Future<Map<String, String>> Function() scanFunction,
  ) async {
    if (_isAnalyzing) return;

    final sourceContent = _getInputForScanType(scanType);

    setState(() {
      _isAnalyzing = true;
      _currentScanResult = null;
      _chatHistory.clear();

      _activeScanType = scanType;
      _activeSourceContent = sourceContent;
    });

    Map<String, String> result;

    try {
      result = await scanFunction();
    } catch (_) {
      result = {
        "threat_level": "Unable to Verify",
        "risk_score": "N/A",
        "warning_signs": "Scan could not be completed.",
        "evidence": "An unexpected error occurred during $scanType.",
        "detection_summary":
            "The content was not verified. Do not assume it is safe.",
        "recommended_action":
            "Try again later and independently verify the employer before sharing money or personal information.",
      };
    }

    if (!mounted) return;

    setState(() {
      _isAnalyzing = false;
      _currentScanResult = result;

      _chatHistory.add({
        "role": "assistant",
        "content":
            "Scan report: ${result['detection_summary'] ?? ''}\n"
            "Threat level: ${result['threat_level'] ?? 'Unable to Verify'}\n"
            "Risk indicator: ${result['risk_score'] ?? 'N/A'}\n"
            "Warning signs: ${result['warning_signs'] ?? 'Not available'}\n"
            "Evidence: ${result['evidence'] ?? 'Not available'}\n"
            "Recommended action: ${result['recommended_action'] ?? 'Not available'}",
      });
    });

    _speakResult(
      "Risk Score is ${result['risk_score']}. "
      "Threat Level: ${result['threat_level']}. "
      "${result['detection_summary']}",
    );
  }

  // ============================
  // AI FOLLOW-UP CHAT
  // ============================

  Future<void> _askAiFollowUp(String question) async {
    if (question.trim().isEmpty ||
        _isAnalyzing ||
        _currentScanResult == null) {
      return;
    }

    setState(() {
      _chatHistory.add({
        "role": "user",
        "content": question,
      });

      _userQueryController.clear();
      _isAnalyzing = true;
    });

    try {
      final answer = await GroqScanService.askFollowUpQuestion(
        _chatHistory,
        _selectedLanguage,
        sourceContext: _activeSourceContent,
        sourceType: _activeScanType,
        scanReport: _currentScanResult ?? const <String, dynamic>{},
      );

      if (!mounted) return;

      setState(() {
        _isAnalyzing = false;

        _chatHistory.add({
          "role": "assistant",
          "content": answer,
        });
      });

      _speakResult(answer);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isAnalyzing = false;

        _chatHistory.add({
          "role": "assistant",
          "content": "Unable to get an answer. Please try again.",
        });
      });
    }
  }

  // ============================
  // LIVE QR SCANNER
  // ============================

  void _openCameraForQR() {
    setState(() {
      _isQrCameraOpen = true;
      _qrDetectionHandled = false;

      _hasQrCaptured = false;
      _capturedQrData = null;

      _currentScanResult = null;
    });
  }

  void _closeQrCamera() {
    if (!mounted) return;

    setState(() {
      _isQrCameraOpen = false;
      _qrDetectionHandled = false;
    });
  }

  void _onQrDetected(BarcodeCapture capture) {
    if (_qrDetectionHandled || !mounted) return;

    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();

      if (value != null && value.isNotEmpty) {
        _qrDetectionHandled = true;

        setState(() {
          _capturedQrData = value;
          _hasQrCaptured = true;
          _isQrCameraOpen = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('QR code detected successfully!'),
            backgroundColor: Colors.green,
          ),
        );

        break;
      }
    }
  }

  // ============================
  // SCREENSHOT OCR
  // ============================

  Future<void> _pickScreenshotImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 95,
      );

      if (image == null) return;

      if (!mounted) return;

      setState(() {
        _screenshotTextController.clear();
        _selectedScreenshotName = image.name;
      });

      final textRecognizer = TextRecognizer(
        script: TextRecognitionScript.latin,
      );

      try {
        final inputImage = InputImage.fromFilePath(image.path);

        final recognizedText =
            await textRecognizer.processImage(inputImage);

        final extractedText = recognizedText.text.trim();

        if (!mounted) return;

        if (extractedText.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Image selected, but no readable text was found. '
                'Try a clearer screenshot.',
              ),
            ),
          );

          return;
        }

        setState(() {
          _screenshotTextController.text = extractedText;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'OCR completed. Extracted ${extractedText.length} characters. '
              'Review the text and tap Analyse Screenshot Text.',
            ),
          ),
        );
      } finally {
        await textRecognizer.close();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not extract text from this image. '
            'Check that ML Kit OCR is installed. Details: $e',
          ),
        ),
      );
    }
  }

  // ============================
  // PDF UPLOAD
  // ============================

  Future<void> _pickPdfFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      final bytes = file.bytes;

      if (bytes == null || bytes.isEmpty) {
        _showPdfMessage(
          'Could not read this PDF file. Please select it again.',
        );
        return;
      }

      if (bytes.length > 20 * 1024 * 1024) {
        _showPdfMessage(
          'PDF is too large. Please select a file smaller than 20 MB.',
        );
        return;
      }

      setState(() {
        _pdfTextController.clear();
        _selectedPdfName = file.name;
      });

      PdfDocument? document;
      String extractedText = '';

      try {
        document = PdfDocument(inputBytes: bytes);
        extractedText = PdfTextExtractor(document).extractText();
      } finally {
        document?.dispose();
      }

      if (extractedText.trim().isEmpty) {
        _showPdfMessage(
          'PDF selected, but no selectable text was found. '
          'This may be a scanned/image-only PDF. '
          'OCR for scanned PDFs is not enabled yet.',
        );
        return;
      }

      if (!mounted) return;

      setState(() {
        _pdfTextController.text = extractedText.trim();
      });

      _showPdfMessage(
        'PDF text extracted successfully. Review it, then tap Analyse PDF Text.',
      );
    } catch (e) {
      _showPdfMessage(
        'Unable to read this PDF. It may be password-protected, damaged, or unsupported.',
      );
    }
  }

  void _showPdfMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ============================
  // MAIN UI
  // ============================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text(
          "AI Scam Detector Hub",
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 18,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.teal.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: DropdownButton<String>(
                  value: _selectedLanguage,
                  underline: const SizedBox(),
                  dropdownColor: isDark
                      ? const Color(0xFF1E293B)
                      : Colors.white,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? Colors.tealAccent
                        : Colors.teal.shade800,
                    fontSize: 13,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'en',
                      child: Text("English"),
                    ),
                    DropdownMenuItem(
                      value: 'hi',
                      child: Text("हिंदी"),
                    ),
                    DropdownMenuItem(
                      value: 'mr',
                      child: Text("मराठी"),
                    ),
                    DropdownMenuItem(
                      value: 'kn',
                      child: Text("ಕನ್ನಡ"),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedLanguage = val);
                      _updateTtsLanguage(val);
                    }
                  },
                ),
              ),
            ),
          ),
          if (_currentScanResult != null ||
              _urlController.text.isNotEmpty ||
              _textController.text.isNotEmpty)
            IconButton(
              icon: const Icon(
                Icons.refresh_rounded,
                color: Colors.amberAccent,
              ),
              tooltip: "Reset",
              onPressed: _resetAllInputs,
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: Colors.tealAccent,
          unselectedLabelColor:
              isDark ? Colors.white60 : Colors.black54,
          indicatorColor: Colors.tealAccent,
          tabs: const [
            Tab(
              icon: Icon(Icons.link_rounded),
              text: "URL Scan",
            ),
            Tab(
              icon: Icon(Icons.qr_code_scanner_rounded),
              text: "QR Scan",
            ),
            Tab(
              icon: Icon(Icons.image_rounded),
              text: "Screenshot",
            ),
            Tab(
              icon: Icon(Icons.picture_as_pdf_rounded),
              text: "PDF Upload",
            ),
            Tab(
              icon: Icon(Icons.text_snippet_rounded),
              text: "Paste Text",
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          TabBarView(
            controller: _tabController,
            children: [
              _buildScanContainer(
                _buildUrlScanView(isDark),
                isDark,
              ),
              _buildScanContainer(
                _buildQrScanView(isDark),
                isDark,
              ),
              _buildScanContainer(
                _buildScreenshotScanView(isDark),
                isDark,
              ),
              _buildScanContainer(
                _buildPdfUploadView(isDark),
                isDark,
              ),
              _buildScanContainer(
                _buildTextScanView(isDark),
                isDark,
              ),
            ],
          ),
          if (_isAnalyzing)
            Container(
              color: Colors.black.withOpacity(0.6),
              child: const Center(
                child: CircularProgressIndicator(
                  color: Colors.tealAccent,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildScanContainer(
    Widget inputWidget,
    bool isDark,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          inputWidget,
          const SizedBox(height: 20),
          if (_currentScanResult != null) ...[
            const Divider(thickness: 2),
            const SizedBox(height: 10),
            _buildResultReportCard(isDark),
          ],
        ],
      ),
    );
  }

  // ============================
  // RESULT REPORT CARD
  // ============================

  Widget _buildResultReportCard(bool isDark) {
    bool isHighRisk = _currentScanResult!['threat_level']
            ?.toLowerCase()
            .contains('high') ??
        false;

    Color statusColor =
        isHighRisk ? Colors.redAccent : Colors.tealAccent;

    String riskScore =
        _currentScanResult!['risk_score'] ?? "0%";

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: statusColor.withOpacity(0.5),
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isHighRisk
                    ? Icons.gpp_bad_rounded
                    : Icons.verified_user_rounded,
                color: statusColor,
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Threat Status: ${_currentScanResult!['threat_level']}",
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Risk Score: $riskScore",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 0,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.save_rounded,
                      color: Colors.amberAccent,
                    ),
                    tooltip: "Save",
                    onPressed: _isSaving ? null : _saveCurrentScan,
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.share_rounded,
                      color: Colors.lightBlueAccent,
                    ),
                    tooltip: "Share PDF",
                    onPressed: _isSharing ? null : _shareScanPdf,
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.volume_up_rounded,
                      color: Colors.tealAccent,
                    ),
                    tooltip: "Voice Readout",
                    onPressed: () => _speakResult(
                      _currentScanResult!['detection_summary'] ?? "",
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isSharing ? null : _shareScanPdf,
              icon: _isSharing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded),
              label: Text(_isSharing ? "Preparing PDF..." : "Share PDF Report"),
            ),
          ),
          const Divider(height: 24),
          const Text(
            "⚠️ Warning Signs:",
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Colors.redAccent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _currentScanResult!['warning_signs'] ?? "None",
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            "🔍 Evidence Breakdown:",
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Colors.blueAccent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _currentScanResult!['evidence'] ?? "",
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            "💡 Safety Advice:",
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Colors.amber,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _currentScanResult!['recommended_action'] ?? "",
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.amber.shade700,
            ),
          ),
          const Divider(height: 30),
          const Text(
            "💬 Ask AI Follow-up Question:",
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          ..._chatHistory.skip(1).map(
            (chat) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Align(
                alignment: chat['role'] == 'user'
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: chat['role'] == 'user'
                        ? Colors.blue.withOpacity(0.2)
                        : Colors.teal.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    chat['content'] ?? "",
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _userQueryController,
                  decoration: InputDecoration(
                    hintText: "Ask anything about this scan...",
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor:
                        isDark ? Colors.white10 : Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _isAnalyzing
                    ? null
                    : () => _askAiFollowUp(
                          _userQueryController.text,
                        ),
                icon: const Icon(Icons.send_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.teal,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================
  // URL SCANNER
  // ============================

  Widget _buildUrlScanView(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blueAccent.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.link_rounded,
              size: 45,
              color: Colors.blueAccent,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          "Scan Job Portal URL",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _urlController,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            hintText: "https://example-jobs.com/offer",
            prefixIcon: const Icon(
              Icons.language_rounded,
              color: Colors.blueAccent,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _isAnalyzing ||
                  _urlController.text.trim().isEmpty
              ? null
              : () => _executeAiScan(
                    "URL Scan",
                    () => GroqScanService.analyzeUrl(
                      _urlController.text.trim(),
                      _selectedLanguage,
                    ),
                  ),
          icon: const Icon(Icons.radar_rounded),
          label: const Text(
            "Analyze URL Security",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }

  // ============================
  // LIVE QR SCANNER UI
  // ============================

  Widget _buildQrScanView(bool isDark) {
    final Color panelColor = isDark
        ? const Color(0xFF1E293B)
        : Colors.grey.shade100;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.teal.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.qr_code_scanner_rounded,
              size: 45,
              color: Colors.teal,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          "Advanced Live QR Scanner",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Scan job offer QR codes and inspect the extracted content before trusting it.",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white70 : Colors.black54,
          ),
        ),
        const SizedBox(height: 20),

        if (_isQrCameraOpen) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 340,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    onDetect: _onQrDetected,
                    errorBuilder: (context, error) {
                      return Container(
                        color: Colors.black,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisAlignment:
                              MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.no_photography_rounded,
                              color: Colors.white,
                              size: 42,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Camera could not start',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              error.errorDetails?.message ??
                                  'Check camera permission and try again.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _closeQrCamera,
                              child: const Text('Close Scanner'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 230,
                        height: 230,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.greenAccent,
                            width: 3,
                          ),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Stack(
                          children: [
                            Positioned(
                              top: 8,
                              left: 8,
                              child: Icon(
                                Icons.center_focus_strong,
                                color: Colors.greenAccent,
                                size: 28,
                              ),
                            ),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Icon(
                                Icons.center_focus_strong,
                                color: Colors.greenAccent,
                                size: 28,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Place the QR code inside the frame',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 12,
                    left: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.greenAccent,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Scanning QR code live...',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton.filled(
                      onPressed: _closeQrCamera,
                      icon: const Icon(Icons.close_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: panelColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _hasQrCaptured
                    ? Colors.green.withOpacity(0.6)
                    : Colors.teal.withOpacity(0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _hasQrCaptured
                      ? Icons.check_circle_rounded
                      : Icons.qr_code_2_rounded,
                  color: _hasQrCaptured
                      ? Colors.green
                      : Colors.teal,
                  size: 30,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        _hasQrCaptured
                            ? 'QR detected'
                            : 'Scanner is ready',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _hasQrCaptured
                            ? 'QR content extracted. Analyse it before opening or using it.'
                            : 'Start the camera. QR content will be detected automatically; no photo is required.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? Colors.white70
                              : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _isAnalyzing
                ? null
                : _openCameraForQR,
            icon: const Icon(
              Icons.qr_code_scanner_rounded,
            ),
            label: const Text(
              'Start Live QR Scanner',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
              backgroundColor: const Color(0xFF0D9488),
            ),
          ),
        ],

        if (_capturedQrData != null) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: panelColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.data_object_rounded,
                      color: Colors.teal,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Extracted QR Content',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SelectableText(
                  _capturedQrData!,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? Colors.white70
                        : Colors.black87,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _isAnalyzing
                      ? null
                      : () => _executeAiScan(
                            'QR Scan',
                            () => GroqScanService.analyzeQrCode(
                              _capturedQrData!.trim(),
                              _selectedLanguage,
                            ),
                          ),
                  icon: const Icon(Icons.security_rounded),
                  label: const Text(
                    'Analyse QR Security',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _capturedQrData = null;
                      _hasQrCaptured = false;
                      _currentScanResult = null;
                      _chatHistory.clear();
                    });
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Scan Another QR'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.amber.withOpacity(0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.amber.withOpacity(0.35),
            ),
          ),
          child: const Text(
            'Safety tip: Do not pay, open links, or share personal information through an unverified QR code. This AI-assisted analysis is not a guarantee that the destination is safe.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.amber,
            ),
          ),
        ),
      ],
    );
  }

  // ============================
  // SCREENSHOT SCANNER UI
  // ============================

  Widget _buildScreenshotScanView(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.indigo.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.image_rounded,
              size: 45,
              color: Colors.indigoAccent,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          "Upload & Edit OCR Screenshot Text",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _pickScreenshotImage,
          icon: const Icon(Icons.photo_library_rounded),
          label: const Text(
            "Select Chat Screenshot",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
            backgroundColor: Colors.indigoAccent,
          ),
        ),
        if (_selectedScreenshotName != null) ...[
          const SizedBox(height: 8),
          Text(
            'Selected: $_selectedScreenshotName',
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _screenshotTextController,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: "Screenshot Text (Editable)",
            hintText: "Paste or type the visible screenshot text...",
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed:
              _screenshotTextController.text.trim().isEmpty
                  ? null
                  : () => _executeAiScan(
                        "Screenshot Scan",
                        () => GroqScanService.analyzeScreenshot(
                          _screenshotTextController.text.trim(),
                          _selectedLanguage,
                        ),
                      ),
          icon: const Icon(Icons.psychology_rounded),
          label: const Text(
            "Analyze OCR Text",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }

  // ============================
  // PDF SCANNER UI
  // ============================

  Widget _buildPdfUploadView(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orangeAccent.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.picture_as_pdf_rounded,
              size: 45,
              color: Colors.orangeAccent,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          "Upload & Edit PDF Offer Letter",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _pickPdfFile,
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text(
            "Select PDF Document",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
            backgroundColor: Colors.orangeAccent,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _pdfTextController,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: "PDF Text (Editable)",
            hintText: "Paste or type the offer letter text here...",
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _pdfTextController.text.trim().isEmpty
              ? null
              : () => _executeAiScan(
                    "PDF Scan",
                    () => GroqScanService.analyzePdf(
                      _pdfTextController.text.trim(),
                      _selectedLanguage,
                    ),
                  ),
          icon: const Icon(Icons.psychology_rounded),
          label: const Text(
            "Analyze PDF Clauses",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }

  // ============================
  // TEXT SCANNER UI
  // ============================

  Widget _buildTextScanView(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.purpleAccent.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.text_snippet_rounded,
              size: 40,
              color: Colors.purpleAccent,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          "Paste Recruitment Message",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _textController,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: "Paste job offer email or WhatsApp text here...",
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _isAnalyzing ||
                  _textController.text.trim().isEmpty
              ? null
              : () => _executeAiScan(
                    "Text Scan",
                    () => GroqScanService.analyzeText(
                      _textController.text.trim(),
                      _selectedLanguage,
                    ),
                  ),
          icon: const Icon(Icons.psychology_rounded),
          label: const Text(
            "Analyze Text via AI",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            backgroundColor: Colors.purpleAccent,
          ),
        ),
      ],
    );
  }
}