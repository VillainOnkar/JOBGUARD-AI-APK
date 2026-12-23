import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../database.dart';
import 'activity_page.dart';
import 'profile_page.dart';
import 'scan_screen.dart';
import 'scam_protection_guidelines_page.dart';

class DashboardScreen extends StatefulWidget {
  final String userEmail;
  final String userName;
  final String userRole;
  final Uint8List? initialPhotoBytes;
  final String? initialPhotoBase64;
  final VoidCallback? onToggleTheme;
  final VoidCallback? onLogout;

  const DashboardScreen({
    super.key,
    required this.userEmail,
    required this.userName,
    required this.userRole,
    this.initialPhotoBytes,
    this.initialPhotoBase64,
    this.onToggleTheme,
    this.onLogout,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _currentIndex = 0;
  int _dockHighlightIndex = 0;
  bool _isNavigatingToRoute = false;
  bool _isLoadingAnalytics = false;
  final List<ActivityRecord> _activities = [];

  Map<String, dynamic> _analyticsSummary = {
    "total_scans": 0,
    "url_scans": 0,
    "screenshot_scans": 0,
    "pdf_scans": 0,
    "qr_scans": 0,
    "text_scans": 0,
    "risk_scans": 0,
    "moderate_scans": 0,
    "safe_scans": 0,
  };

  late String _userName;
  late String _userRole;
  Uint8List? _userPhotoBytes;
  String? _userPhotoBase64;

  @override
  void initState() {
    super.initState();
    _userName = widget.userName.trim();
    _userRole = widget.userRole.trim();
    _userPhotoBase64 = widget.initialPhotoBase64;
    _userPhotoBytes =
        widget.initialPhotoBytes ?? _decodeBase64Photo(widget.initialPhotoBase64);
    _fetchUserPhotoFromFirebase();
    _loadDashboardAnalytics();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userEmail != widget.userEmail) {
      _fetchUserPhotoFromFirebase();
      _loadDashboardAnalytics();
    }
  }

  Uint8List? _decodeBase64Photo(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final clean = raw.contains(',') ? raw.split(',').last.trim() : raw.trim();
      if (clean.isEmpty) return null;
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  String _extractActualUserName(Map<dynamic, dynamic> res) {
    for (final key in [
      'user_name',
      'userName',
      'name',
      'full_name',
      'display_name',
      'username',
    ]) {
      final val = (res[key] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  Future<void> _fetchUserPhotoFromFirebase() async {
    if (widget.userEmail.trim().isEmpty) return;
    try {
      final res =
          await DatabaseService.fetchUserProfile(widget.userEmail.trim());
      if (!mounted) return;
      if (res['status'] == true) {
        final fetchedName = _extractActualUserName(res);
        final fetchedRole = (res['role'] ?? '').toString().trim();
        final fetchedPhoto = (res['photo'] ?? '').toString().trim();

        setState(() {
          if (fetchedName.isNotEmpty) _userName = fetchedName;
          if (fetchedRole.isNotEmpty) _userRole = fetchedRole;
          if (fetchedPhoto.isNotEmpty) {
            _userPhotoBase64 = fetchedPhoto;
            final decoded = _decodeBase64Photo(fetchedPhoto);
            if (decoded != null) _userPhotoBytes = decoded;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDashboardAnalytics() async {
    if (!mounted) return;
    setState(() => _isLoadingAnalytics = true);

    try {
      final summary = await DatabaseService.fetchDashboardAnalyticsSummary(
        userEmail: widget.userEmail,
      );
      if (!mounted) return;

      final rawRecords = summary['records'];
      final List<ActivityRecord> parsedRecords = [];
      if (rawRecords is List) {
        for (final row in rawRecords) {
          if (row is Map) {
            parsedRecords.add(
              ActivityRecord.fromScanJson(
                (row['id'] ?? '').toString(),
                row,
              ),
            );
          }
        }
      }

      setState(() {
        _analyticsSummary = summary;
        if (parsedRecords.isNotEmpty || _activities.isEmpty) {
          _activities
            ..clear()
            ..addAll(parsedRecords);
        }
        _isLoadingAnalytics = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingAnalytics = false);
    }
  }

  int _readMetric(String key) {
    final val = _analyticsSummary[key];
    if (val is int) return val;
    return int.tryParse(val?.toString() ?? '0') ?? 0;
  }

  void _handleThemeToggle(BuildContext context) {
    if (widget.onToggleTheme != null) {
      widget.onToggleTheme!.call();
      return;
    }

    final themeScope = Theme.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Theme callback not connected (Current: ${themeScope.brightness.name}).",
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _handleLogout(BuildContext context) {
    if (widget.onLogout != null) {
      widget.onLogout!.call();
      return;
    }

    final navigator = Navigator.of(context, rootNavigator: true);
    try {
      navigator.pushNamedAndRemoveUntil(
        '/login',
        (route) => false,
      );
    } catch (_) {
      if (navigator.canPop()) {
        navigator.popUntil((route) => route.isFirst);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Logout callback or /login route is not configured."),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _openProfilePage() async {
    if (_isNavigatingToRoute) return;
    _isNavigatingToRoute = true;

    final previousHighlight = _dockHighlightIndex;
    setState(() {
      _dockHighlightIndex = 3;
    });

    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfilePage(
            userEmail: widget.userEmail,
            userName: _userName,
            userRole: _userRole,
            initialPhotoBytes: _userPhotoBytes,
            initialPhotoBase64: _userPhotoBase64,
            onLogout: () => _handleLogout(context),
          ),
        ),
      );
      if (mounted) {
        await _fetchUserPhotoFromFirebase();
        await _loadDashboardAnalytics();
      }
    } finally {
      _isNavigatingToRoute = false;
      if (mounted) {
        setState(() {
          _dockHighlightIndex = previousHighlight;
        });
      }
    }
  }

  void _showUniqueMenuSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0D9488).withOpacity(0.22),
                blurRadius: 25,
                spreadRadius: 4,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D9488).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      color: Color(0xFF14B8A6),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _userName.isNotEmpty ? _userName : "User",
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          "Role: $_userRole",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildBottomSheetTile(
                icon: Icons.security_rounded,
                title: "Scam Protection Guidelines",
                subtitle: "Learn how to spot fake job offers",
                color: Colors.orangeAccent,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ScamProtectionGuidelinesPage(
                        onOpenScanner: _openScanScreenDirectly,
                      ),
                    ),
                  );
                },
              ),
              _buildBottomSheetTile(
                icon: Icons.qr_code_scanner_rounded,
                title: "Quick Threat Scanner",
                subtitle: "Scan a suspicious message or job link",
                color: const Color(0xFF0D9488),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _openScanScreenDirectly();
                },
              ),
              const SizedBox(height: 8),
              _buildBottomSheetTile(
                icon: Icons.logout_rounded,
                title: "Logout",
                subtitle: "Return to login screen",
                color: Colors.redAccent,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _handleLogout(context);
                },
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openScanScreenDirectly() async {
    if (_isNavigatingToRoute) return;
    _isNavigatingToRoute = true;

    final previousHighlight = _dockHighlightIndex;
    setState(() {
      _dockHighlightIndex = 2;
    });

    try {
      await Navigator.push(
        context,
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => ScanScreen(userEmail: widget.userEmail),
          transitionDuration: const Duration(milliseconds: 220),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          transitionsBuilder: (_, animation, __, child) {
            return FadeTransition(
              opacity: animation,
              child: child,
            );
          },
        ),
      );
      if (mounted) {
        await _loadDashboardAnalytics();
      }
    } finally {
      _isNavigatingToRoute = false;
      if (mounted) {
        setState(() {
          _dockHighlightIndex = previousHighlight;
        });
      }
    }
  }

  Widget _buildRightSideUserImage({double size = 84}) {
    return GestureDetector(
      onTap: _openProfilePage,
      child: Container(
        padding: const EdgeInsets.all(3.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [
              Colors.amberAccent,
              Colors.tealAccent,
              Colors.lightBlueAccent,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.32),
              blurRadius: 18,
              spreadRadius: 1,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.18),
            border: Border.all(
              color: Colors.white.withOpacity(0.85),
              width: 2,
            ),
          ),
          child: ClipOval(
            child: _userPhotoBytes != null
                ? Image.memory(
                    _userPhotoBytes!,
                    fit: BoxFit.cover,
                    width: size,
                    height: size,
                  )
                : Icon(
                    Icons.person_rounded,
                    color: Colors.white,
                    size: size * 0.54,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildStableTopBanner(
    bool isDark,
    double screenWidth,
    double avatarSize,
  ) {
    final horizontalPad = screenWidth < 400 ? 14.0 : 20.0;
    final totalScans = _readMetric('total_scans');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        screenWidth < 400 ? 12.0 : 16.0,
        horizontalPad,
        8.0,
      ),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(screenWidth < 400 ? 16.0 : 20.0),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [const Color(0xFF0F766E), const Color(0xFF1E1B4B)]
                : [const Color(0xFF0D9488), const Color(0xFF1D4ED8)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(26.0),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0D9488).withOpacity(isDark ? 0.34 : 0.22),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        "Welcome back,",
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.25),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              color: Colors.amberAccent,
                              size: 13,
                            ),
                            SizedBox(width: 4),
                            Text(
                              "Live Shield",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _userName.isNotEmpty ? _userName : "User",
                    softWrap: true,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: screenWidth < 380 ? 20 : 24,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(
                        avatar: const Icon(
                          Icons.workspace_premium_rounded,
                          color: Color(0xFF0F766E),
                          size: 17,
                        ),
                        label: Text(
                          "Role: $_userRole",
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                        backgroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        elevation: 1,
                      ),
                      Chip(
                        avatar: const Icon(
                          Icons.radar_rounded,
                          color: Colors.tealAccent,
                          size: 17,
                        ),
                        label: Text(
                          "Total Scans: $totalScans",
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        backgroundColor: Colors.black.withOpacity(0.25),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _buildRightSideUserImage(size: avatarSize),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeContent(
    BuildContext context,
    bool isDark,
    double screenWidth,
  ) {
    final int crossAxisCount = screenWidth >= 900
        ? 4
        : (screenWidth >= 560 ? 3 : 2);
    final double childAspectRatio = screenWidth < 380
        ? 1.28
        : (screenWidth < 600 ? 1.42 : 1.55);
    final double avatarSize = screenWidth < 380 ? 72 : 84;
    final double horizontalPad = screenWidth < 400 ? 14.0 : 20.0;

    final totalScans = _readMetric('total_scans');
    final totalUrlScans = _readMetric('url_scans');
    final totalScreenshotScans = _readMetric('screenshot_scans');
    final totalPdfScans = _readMetric('pdf_scans');
    final totalQrScans = _readMetric('qr_scans');
    final totalTextScans = _readMetric('text_scans');

    final totalRiskScans = _readMetric('risk_scans');
    final totalSafeScans = _readMetric('safe_scans');
    final totalModerateScans = _readMetric('moderate_scans');

    return Column(
      key: const ValueKey('dashboard_home_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStableTopBanner(isDark, screenWidth, avatarSize),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadDashboardAnalytics,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                12.0,
                horizontalPad,
                20.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          "Scan Channels Analytics",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_isLoadingAnalytics)
                        const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Text(
                          "$totalScans Total",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? Colors.tealAccent
                                : const Color(0xFF0F766E),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 11,
                    mainAxisSpacing: 11,
                    childAspectRatio: childAspectRatio,
                    children: [
                      _buildMetricCard(
                        context,
                        title: "Total URL Scan",
                        value: "$totalUrlScans",
                        subtitle: "Links & domains checked",
                        icon: Icons.link_rounded,
                        gradientColors: const [
                          Color(0xFF0284C7),
                          Color(0xFF38BDF8),
                        ],
                        shadowColor: const Color(0xFF0284C7),
                      ),
                      _buildMetricCard(
                        context,
                        title: "Total Screenshot Scan",
                        value: "$totalScreenshotScans",
                        subtitle: "Offer & chat captures",
                        icon: Icons.screenshot_rounded,
                        gradientColors: const [
                          Color(0xFF7C3AED),
                          Color(0xFFA78BFA),
                        ],
                        shadowColor: const Color(0xFF7C3AED),
                      ),
                      _buildMetricCard(
                        context,
                        title: "Total PDF Scan",
                        value: "$totalPdfScans",
                        subtitle: "Offer letters & files",
                        icon: Icons.picture_as_pdf_rounded,
                        gradientColors: const [
                          Color(0xFFEA580C),
                          Color(0xFFFB923C),
                        ],
                        shadowColor: const Color(0xFFEA580C),
                      ),
                      _buildMetricCard(
                        context,
                        title: "Total QR Scan",
                        value: "$totalQrScans",
                        subtitle: "Payment & invite codes",
                        icon: Icons.qr_code_2_rounded,
                        gradientColors: const [
                          Color(0xFF0D9488),
                          Color(0xFF2DD4BF),
                        ],
                        shadowColor: const Color(0xFF0D9488),
                      ),
                      _buildMetricCard(
                        context,
                        title: "Total Text Scan",
                        value: "$totalTextScans",
                        subtitle: "Messages & job emails",
                        icon: Icons.subject_rounded,
                        gradientColors: const [
                          Color(0xFF4F46E5),
                          Color(0xFF818CF8),
                        ],
                        shadowColor: const Color(0xFF4F46E5),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    "Threat Classification Summary",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 11,
                    mainAxisSpacing: 11,
                    childAspectRatio: childAspectRatio,
                    children: [
                      _buildMetricCard(
                        context,
                        title: "Total Risk Scan",
                        value: "$totalRiskScans",
                        subtitle: "High threat alerts",
                        icon: Icons.gpp_bad_rounded,
                        gradientColors: const [
                          Color(0xFFDC2626),
                          Color(0xFFF87171),
                        ],
                        shadowColor: const Color(0xFFDC2626),
                      ),
                      _buildMetricCard(
                        context,
                        title: "Total Safe Scan",
                        value: "$totalSafeScans",
                        subtitle: "Verified clean scans",
                        icon: Icons.verified_user_rounded,
                        gradientColors: const [
                          Color(0xFF059669),
                          Color(0xFF34D399),
                        ],
                        shadowColor: const Color(0xFF059669),
                      ),
                      _buildMetricCard(
                        context,
                        title: "Total Moderate Scan",
                        value: "$totalModerateScans",
                        subtitle: "Needs extra caution",
                        icon: Icons.warning_amber_rounded,
                        gradientColors: const [
                          Color(0xFFD97706),
                          Color(0xFFFBBF24),
                        ],
                        shadowColor: const Color(0xFFD97706),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isCompact = screenWidth < 380;

    return Scaffold(
      extendBodyBehindAppBar: false,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        automaticallyImplyLeading: false,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488).withOpacity(0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.shield_rounded,
                color: Color(0xFF14B8A6),
                size: 20,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                "JobGuard AI",
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: isCompact ? 16.5 : 19,
                  letterSpacing: 0.2,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4.0),
            child: IconButton(
              tooltip: isDark ? "Switch to Light Mode" : "Switch to Dark Mode",
              onPressed: () => _handleThemeToggle(context),
              style: IconButton.styleFrom(
                backgroundColor: isDark
                    ? Colors.white.withOpacity(0.08)
                    : Colors.black.withOpacity(0.05),
              ),
              icon: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                color: isDark ? Colors.amberAccent : const Color(0xFF0F766E),
                size: 20,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: IconButton(
              tooltip: "Logout",
              onPressed: () => _handleLogout(context),
              style: IconButton.styleFrom(
                backgroundColor: Colors.redAccent.withOpacity(0.12),
              ),
              icon: const Icon(
                Icons.logout_rounded,
                color: Colors.redAccent,
                size: 20,
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex == 1 ? 1 : 0,
        children: [
          _buildHomeContent(context, isDark, screenWidth),
          ActivityPage(
            key: const ValueKey('dashboard_activity_view'),
            userEmail: widget.userEmail,
            activities: _activities,
            showAppBar: false,
            onClearAll: () {
              setState(() {
                _activities.clear();
                _analyticsSummary = {
                  ..._analyticsSummary,
                  "total_scans": 0,
                  "url_scans": 0,
                  "screenshot_scans": 0,
                  "pdf_scans": 0,
                  "qr_scans": 0,
                  "text_scans": 0,
                  "risk_scans": 0,
                  "moderate_scans": 0,
                  "safe_scans": 0,
                };
              });
            },
            onSelectActivity: (record) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("${record.scanType} • ${record.threatLevel}"),
                ),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: EdgeInsets.fromLTRB(
            isCompact ? 10 : 16,
            0,
            isCompact ? 10 : 16,
            12,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 6 : 12,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withOpacity(0.95)
                : Colors.white.withOpacity(0.96),
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0D9488).withOpacity(0.16),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
            border: Border.all(
              color: const Color(0xFF0D9488).withOpacity(0.28),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Expanded(
                child: _buildDockItem(
                  icon: Icons.home_rounded,
                  label: "Home",
                  isCompact: isCompact,
                  isSelected: _dockHighlightIndex == 0,
                  onTap: () {
                    setState(() {
                      _currentIndex = 0;
                      _dockHighlightIndex = 0;
                    });
                    _loadDashboardAnalytics();
                  },
                ),
              ),
              Expanded(
                child: _buildDockItem(
                  icon: Icons.analytics_rounded,
                  label: "Activity",
                  isCompact: isCompact,
                  isSelected: _dockHighlightIndex == 1,
                  onTap: () {
                    setState(() {
                      _currentIndex = 1;
                      _dockHighlightIndex = 1;
                    });
                    _loadDashboardAnalytics();
                  },
                ),
              ),
              GestureDetector(
                onTap: () => _showUniqueMenuSheet(context),
                child: Container(
                  padding: EdgeInsets.all(isCompact ? 10 : 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0D9488), Color(0xFF1D4ED8)],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0D9488).withOpacity(0.45),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.grid_view_rounded,
                    color: Colors.white,
                    size: isCompact ? 21 : 24,
                  ),
                ),
              ),
              Expanded(
                child: _buildDockItem(
                  icon: Icons.security_rounded,
                  label: "Scans",
                  isCompact: isCompact,
                  isSelected: _dockHighlightIndex == 2,
                  onTap: _openScanScreenDirectly,
                ),
              ),
              Expanded(
                child: _buildDockItem(
                  icon: Icons.person_rounded,
                  label: "Profile",
                  isCompact: isCompact,
                  isSelected: _dockHighlightIndex == 3,
                  onTap: _openProfilePage,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDockItem({
    required IconData icon,
    required String label,
    required bool isSelected,
    required bool isCompact,
    required VoidCallback onTap,
  }) {
    const activeColor = Color(0xFF14B8A6);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 2 : 6,
          vertical: 6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isSelected ? activeColor : Colors.grey,
              size: isCompact ? 20 : 22,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: isCompact ? 9 : 10,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                color: isSelected ? activeColor : Colors.grey,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required List<Color> gradientColors,
    required Color shadowColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withOpacity(0.28),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: shadowColor.withOpacity(0.30),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withOpacity(0.84),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSheetTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(
        Icons.arrow_forward_ios_rounded,
        size: 14,
        color: Colors.grey,
      ),
    );
  }
}