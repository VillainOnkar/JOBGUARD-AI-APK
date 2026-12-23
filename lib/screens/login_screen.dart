import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'register_screen.dart'; // Register screen import
import 'dashboard_screen.dart'; // Dashboard screen import
import '../database.dart'; // DatabaseService import

class LoginScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;

  const LoginScreen({super.key, required this.onToggleTheme});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _identifierController =
      TextEditingController(); // Email ya Username ke liye
  final _passwordController = TextEditingController();

  final _identifierFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _isDisposed = false;

  // Screen entrance animation (Yeh sirf ek baar chalegi)
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  // 3D Orbit & Floating Hologram Controller (Smooth & Slow)
  late AnimationController _logoAnimController;
  late Animation<double> _floatAnimation;
  late Animation<double> _rotateAnimation;

  // Slow Particle Assembly Controller (Yeh har 10 second me repeat hoga)
  late AnimationController _particleAnimController;
  late Animation<double> _particleProgress;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Form entrance animation
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOut,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOutCubic,
      ),
    );

    // Slow Particle Assembly Animation (3.0 seconds)
    _particleAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );

    _particleProgress = CurvedAnimation(
      parent: _particleAnimController,
      curve: Curves.easeInOutCubic,
    );

    // 3D Logo Gentle Floating & Continuous Orbit Rotation
    _logoAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );

    _floatAnimation = Tween<double>(begin: -6.0, end: 6.0).animate(
      CurvedAnimation(
        parent: _logoAnimController,
        curve: Curves.easeInOutSine,
      ),
    );

    _rotateAnimation = Tween<double>(begin: 0.0, end: 2 * math.pi).animate(
      CurvedAnimation(
        parent: _logoAnimController,
        curve: Curves.linear,
      ),
    );

    // Frame completely render hone ke baad animations trigger karna
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _animController.forward(); // Form fade/slide sirf ek baar
      _startLogoAnimation(); // Logo animation start
      _startPeriodicLogoLoop(); // Har 10 second baad sirf logo repeat hoga
    });
  }

  // Sirf Logo ki animation ko trigger karne ke liye
  void _startLogoAnimation() {
    if (!mounted || _isDisposed) return;
    _particleAnimController.reset();
    _logoAnimController.stop();

    _particleAnimController.forward().then((_) {
      if (mounted && !_isDisposed) {
        _logoAnimController.repeat();
      }
    });
  }

  // Har 10 seconds mein sirf Logo animation ko repeat karne ka loop
  void _startPeriodicLogoLoop() {
    Future.delayed(const Duration(seconds: 10), () {
      if (_isDisposed || !mounted) return;
      _startLogoAnimation();
      _startPeriodicLogoLoop();
    });
  }

  // App jab background se wapas foreground (resumed) mein aayegi
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _startLogoAnimation();
    }
  }

  // Tap on logo to manually replay particle convergence instantly
  void _replayAnimation() {
    _startLogoAnimation();
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _identifierController.dispose();
    _passwordController.dispose();
    _identifierFocus.dispose();
    _passwordFocus.dispose();
    _animController.dispose();
    _logoAnimController.dispose();
    _particleAnimController.dispose();
    super.dispose();
  }

  // --- FORGOT PASSWORD DIALOG + DATABASE EMAIL CHECK + RESET LINK ---
  Future<void> _showForgotPasswordDialog() async {
    final prefilledEmail = _identifierController.text.trim().contains('@')
        ? _identifierController.text.trim()
        : '';
    final resetEmailController = TextEditingController(text: prefilledEmail);
    final dialogFormKey = GlobalKey<FormState>();
    bool isSending = false;
    String? dialogErrorText;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isSending,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        final isDark = theme.brightness == Brightness.dark;

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> submitReset() async {
              if (!dialogFormKey.currentState!.validate()) return;

              final email = resetEmailController.text.trim().toLowerCase();
              setDialogState(() {
                isSending = true;
                dialogErrorText = null;
              });

              try {
                // 1. Pehle check karein ki email database mein मौजूद hai ya nahi
                final profileRes = await DatabaseService.fetchUserProfile(email);
                final bool existsInDb = profileRes["status"] == true;

                if (!existsInDb) {
                  setDialogState(() {
                    isSending = false;
                    dialogErrorText =
                        "This email is not registered in our database.";
                  });
                  return;
                }

                // 2. Database mein email milne par reset link bhejein
                final resetRes = await DatabaseService.resetPassword(email);
                final bool sent = resetRes["status"] == true;

                if (!mounted || !ctx.mounted) return;

                if (sent) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "Password reset link sent to $email. Please check your inbox.",
                      ),
                      backgroundColor: Colors.green.shade700,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  );
                } else {
                  setDialogState(() {
                    isSending = false;
                    dialogErrorText =
                        (resetRes["message"] ??
                                resetRes["messagekey"] ??
                                "Failed to send reset link.")
                            .toString();
                  });
                }
              } catch (e) {
                setDialogState(() {
                  isSending = false;
                  dialogErrorText = "Error: ${e.toString()}";
                });
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(Icons.lock_reset_rounded),
                  SizedBox(width: 8),
                  Text(
                    "Forgot Password",
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  ),
                ],
              ),
              content: Form(
                key: dialogFormKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Enter your registered email address. If it exists in our database, we will send a password reset link.",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: resetEmailController,
                      enabled: !isSending,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => submitReset(),
                      decoration: InputDecoration(
                        labelText: "Email Address *",
                        hintText: "name@example.com",
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        filled: true,
                        fillColor: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.grey.shade50,
                      ),
                      validator: (val) {
                        final v = (val ?? '').trim();
                        if (v.isEmpty) {
                          return "Please enter your email address";
                        }
                        if (!v.contains('@') || !v.contains('.')) {
                          return "Please enter a valid email address";
                        }
                        return null;
                      },
                    ),
                    if (dialogErrorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        dialogErrorText!,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSending ? null : () => Navigator.of(ctx).pop(),
                  child: const Text("Cancel"),
                ),
                FilledButton(
                  onPressed: isSending ? null : submitReset,
                  child: isSending
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text("Send Reset Link"),
                ),
              ],
            );
          },
        );
      },
    );

    resetEmailController.dispose();
  }

  // --- DATABASE SERVICE LOGIN INTEGRATION ---
  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final rawIdentifier = _identifierController.text.trim();
    final result = await DatabaseService.loginUser(
      rawIdentifier,
      _passwordController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    bool success = result["status"] ?? false;
    String messageKey = result["messageKey"] ?? "";
    String message = "";

    if (success) {
      message = "Login successful! Welcome to JobGuard AI.";
    } else {
      switch (messageKey) {
        case "errUserNotFound":
          message = "User/Username not found!";
          break;
        case "errVerifyEmail":
          message = "Please verify your email address first!";
          break;
        case "errWrongPass":
          message = "Incorrect password! Please try again.";
          break;
        default:
          message = "Login failed. Please check your credentials.";
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? Colors.green.shade700 : Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );

    if (success) {
      final userData = result["userData"] as Map? ?? const {};
      final String resolvedEmail =
          (result["email"]?.toString().trim().isNotEmpty == true)
              ? result["email"].toString().trim()
              : (userData["email"]?.toString().trim().isNotEmpty == true)
                  ? userData["email"].toString().trim()
                  : rawIdentifier;
      final String fullName =
          userData["full_name"]?.toString().trim().isNotEmpty == true
              ? userData["full_name"].toString().trim()
              : (userData["username"]?.toString().trim().isNotEmpty == true
                  ? userData["username"].toString().trim()
                  : "User");
      final String role =
          userData["role"]?.toString().trim().isNotEmpty == true
              ? userData["role"].toString().trim()
              : "Job Seeker";

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => DashboardScreen(
            userEmail: resolvedEmail,
            userName: fullName,
            userRole: role,
            onToggleTheme: widget.onToggleTheme,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onToggleTheme,
                borderRadius: BorderRadius.circular(30),
                child: Ink(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                    color: isDark ? Colors.amberAccent : theme.colorScheme.primary,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    const Color(0xFF090D16),
                    const Color(0xFF1E1B4B),
                    const Color(0xFF0F172A)
                  ]
                : [
                    const Color(0xFFF8FAFC),
                    const Color(0xFFEEF2FF),
                    const Color(0xFFE2E8F0)
                  ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: SlideTransition(
                    position: _slideAnimation,
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 3D Futuristic Orbit Logo with Particle Convergence
                          Center(
                            child: GestureDetector(
                              onTap: _replayAnimation,
                              child: SizedBox(
                                height: 140,
                                width: 140,
                                child: AnimatedBuilder(
                                  animation: Listenable.merge([
                                    _particleAnimController,
                                    _logoAnimController,
                                  ]),
                                  builder: (context, child) {
                                    final pVal = _particleProgress.value;

                                    if (pVal < 1.0) {
                                      return CustomPaint(
                                        painter: FuturisticOrbitParticlePainter(
                                          progress: pVal,
                                          primaryColor: Colors.tealAccent,
                                          secondaryColor: Colors.amber,
                                        ),
                                      );
                                    }

                                    return Transform.translate(
                                      offset: Offset(0, _floatAnimation.value),
                                      child: CustomPaint(
                                        painter: OrbitRingPainter(
                                          angle: _rotateAnimation.value,
                                          orbitColor: Colors.amberAccent,
                                        ),
                                        child: Center(
                                          child: Container(
                                            padding: const EdgeInsets.all(18),
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                colors: [
                                                  Color(0xFF0F766E),
                                                  Color(0xFF134E4A),
                                                  Color(0xFF042F2E),
                                                ],
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                              ),
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.tealAccent
                                                      .withValues(alpha: 0.4),
                                                  blurRadius: 28,
                                                  spreadRadius: 3,
                                                  offset: const Offset(0, 6),
                                                ),
                                                BoxShadow(
                                                  color: Colors.amber
                                                      .withValues(alpha: 0.3),
                                                  blurRadius: 15,
                                                  offset: const Offset(0, -3),
                                                ),
                                              ],
                                            ),
                                            child: const Icon(
                                              Icons.school_rounded,
                                              size: 52,
                                              color: Colors.amberAccent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // App Title & Tagline
                          Text(
                            'JobGuard AI',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'AI-Powered Job & Internship Scam Detector',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 32),

                          // Identifier Field (Email or Username)
                          Text(
                            'Email or Username *',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _identifierController,
                            focusNode: _identifierFocus,
                            keyboardType: TextInputType.text,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) {
                              FocusScope.of(context)
                                  .requestFocus(_passwordFocus);
                            },
                            decoration: InputDecoration(
                              hintText: 'Enter email or username',
                              prefixIcon:
                                  const Icon(Icons.person_outline_rounded),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(
                                  color: theme.colorScheme.outline
                                      .withValues(alpha: 0.3),
                                ),
                              ),
                              filled: true,
                              fillColor: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : Colors.white.withValues(alpha: 0.8),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Please enter your email or username';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 18),

                          // Password Field & Forgot Link
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Password *',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              TextButton(
                                onPressed:
                                    _isLoading ? null : _showForgotPasswordDialog,
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(50, 24),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  'Forgot Password?',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _passwordController,
                            focusNode: _passwordFocus,
                            obscureText: !_isPasswordVisible,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _handleLogin(),
                            decoration: InputDecoration(
                              hintText: '••••••••',
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _isPasswordVisible
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _isPasswordVisible = !_isPasswordVisible;
                                  });
                                },
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(
                                  color: theme.colorScheme.outline
                                      .withValues(alpha: 0.3),
                                ),
                              ),
                              filled: true,
                              fillColor: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : Colors.white.withValues(alpha: 0.8),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please enter your password';
                              }
                              if (value.length < 6) {
                                return 'Password must be at least 6 characters';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 28),

                          // Login Button
                          FilledButton(
                            onPressed: _isLoading ? null : _handleLogin,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 4,
                              shadowColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.5),
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Login to Portal',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 20),

                          // Sign Up Row
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'New to JobGuard?',
                                style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              TextButton(
                                onPressed: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => RegisterScreen(
                                        onToggleTheme: widget.onToggleTheme,
                                      ),
                                    ),
                                  );
                                  if (mounted) {
                                    _startLogoAnimation();
                                  }
                                },
                                child: Text(
                                  'Create Account',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FuturisticOrbitParticlePainter extends CustomPainter {
  final double progress;
  final Color primaryColor;
  final Color secondaryColor;

  FuturisticOrbitParticlePainter({
    required this.progress,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()..style = PaintingStyle.fill;

    final random = math.Random(99);
    for (int i = 0; i < 22; i++) {
      final angle = random.nextDouble() * 2 * math.pi;
      final startRadius = 75.0 + random.nextDouble() * 45.0;

      final currentRadius = startRadius * (1.0 - progress);

      final x = center.dx + currentRadius * math.cos(angle);
      final y = center.dy + currentRadius * math.sin(angle);

      paint.color = (i % 2 == 0 ? primaryColor : secondaryColor)
          .withValues(alpha: (progress * 1.4).clamp(0.1, 0.9));

      canvas.drawCircle(
        Offset(x, y),
        (2.0 + random.nextDouble() * 2.5) * progress,
        paint,
      );
    }

    paint.color = primaryColor.withValues(alpha: progress * 0.7);
    canvas.drawCircle(center, 26.0 * progress, paint);
  }

  @override
  bool shouldRepaint(covariant FuturisticOrbitParticlePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class OrbitRingPainter extends CustomPainter {
  final double angle;
  final Color orbitColor;

  OrbitRingPainter({required this.angle, required this.orbitColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    paint.color = orbitColor.withValues(alpha: 0.6);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: size.width * 0.95,
        height: size.height * 0.45,
      ),
      paint,
    );

    canvas.rotate(-angle * 2);
    paint.color = Colors.tealAccent.withValues(alpha: 0.5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: size.height * 0.45,
        height: size.width * 0.95,
      ),
      paint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OrbitRingPainter oldDelegate) {
    return oldDelegate.angle != angle;
  }
}
