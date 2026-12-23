import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../database.dart';
import 'login_screen.dart';

class ProfilePage extends StatefulWidget {
  final String userEmail;
  final String? userName;
  final String? userRole;
  final Uint8List? initialPhotoBytes;
  final String? initialPhotoBase64;
  final VoidCallback? onLogout;

  const ProfilePage({
    super.key,
    required this.userEmail,
    this.userName,
    this.userRole,
    this.initialPhotoBytes,
    this.initialPhotoBase64,
    this.onLogout,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _avatarScaleAnimation;

  late String _currentFullName;
  String _currentLoginUsername = '';
  late String _currentRole;
  String _currentPasswordFromDb = '';
  Uint8List? _photoBytes;
  bool _isLoadingProfile = true;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _currentFullName = widget.userName?.trim() ?? '';
    _currentRole = widget.userRole?.trim() ?? '';
    _photoBytes =
        widget.initialPhotoBytes ?? _decodeBase64Photo(widget.initialPhotoBase64);

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOutCubic,
      ),
    );

    _avatarScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.86, end: 1.04)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 70,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.04, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
    ]).animate(_animController);

    _animController.forward();
    _loadProfileFromDatabase();
  }

  String _extractFullName(Map<dynamic, dynamic> res) {
    for (final key in [
      'full_name',
      'fullName',
      'name',
      'display_name',
    ]) {
      final val = (res[key] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  String _extractLoginUsername(Map<dynamic, dynamic> res) {
    for (final key in [
      'username',
      'user_name',
      'userName',
    ]) {
      final val = (res[key] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  Future<void> _loadProfileFromDatabase() async {
    try {
      final res = await DatabaseService.fetchUserProfile(widget.userEmail);
      if (!mounted) return;

      if (res['status'] == true) {
        final fetchedFullName = _extractFullName(res);
        final fetchedUsername = _extractLoginUsername(res);
        final fetchedRole = (res['role'] ?? '').toString().trim();
        final fetchedPassword = (res['password'] ?? '').toString();
        final fetchedPhoto = (res['photo'] ?? '').toString().trim();

        setState(() {
          if (fetchedFullName.isNotEmpty) {
            _currentFullName = fetchedFullName;
          } else if (_currentFullName.isEmpty && fetchedUsername.isNotEmpty) {
            _currentFullName = fetchedUsername;
          }
          if (fetchedUsername.isNotEmpty) {
            _currentLoginUsername = fetchedUsername;
          }
          if (fetchedRole.isNotEmpty) _currentRole = fetchedRole;
          _currentPasswordFromDb = fetchedPassword;
          if (fetchedPhoto.isNotEmpty) {
            final decoded = _decodeBase64Photo(fetchedPhoto);
            if (decoded != null) _photoBytes = decoded;
          }
          _isLoadingProfile = false;
        });
        return;
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoadingProfile = false);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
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

  String get _initials {
    final source = _currentFullName.trim().isNotEmpty
        ? _currentFullName.trim()
        : widget.userEmail.trim();
    if (source.isEmpty) return '?';
    final parts = source
        .split(RegExp(r'[\s@._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  bool _bytesEqual(Uint8List? a, Uint8List? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _showSnack(BuildContext ctx, String text) {
    if (!ctx.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(ctx);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _copyValue(
    BuildContext context,
    String value,
    String message,
  ) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    _showSnack(context, message);
  }

  Future<void> _openEditImagePopup(BuildContext context) async {
    final pageContext = context;
    final isDark = Theme.of(pageContext).brightness == Brightness.dark;
    final primaryText =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    final accentSecondary =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);

    final initialBytes = _photoBytes;
    Uint8List? draftPhotoBytes = _photoBytes;
    bool isSaving = false;

    await showDialog<void>(
      context: pageContext,
      barrierDismissible: !isSaving,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (innerCtx, setDialogState) {
            Future<void> pickImage(ImageSource source) async {
              try {
                final XFile? picked = await _picker.pickImage(
                  source: source,
                  imageQuality: 70,
                  maxWidth: 512,
                );
                if (picked == null || !innerCtx.mounted) return;
                final bytes = await picked.readAsBytes();
                if (!innerCtx.mounted) return;
                setDialogState(() {
                  draftPhotoBytes = bytes;
                });
              } catch (e) {
                if (!innerCtx.mounted) return;
                _showSnack(innerCtx, 'Could not pick image: $e');
              }
            }

            Future<void> handleSavePhoto() async {
              if (isSaving) return;
              if (_bytesEqual(draftPhotoBytes, initialBytes)) {
                if (Navigator.of(dialogCtx).canPop()) {
                  Navigator.of(dialogCtx).pop();
                }
                if (mounted) _showSnack(pageContext, 'No image changes made.');
                return;
              }

              setDialogState(() => isSaving = true);

              Map<String, dynamic> res;
              try {
                final encodedPhoto = draftPhotoBytes != null
                    ? base64Encode(draftPhotoBytes!)
                    : '';
                res = await DatabaseService.updateProfilePhoto(
                  email: widget.userEmail,
                  photo: encodedPhoto,
                );
              } catch (e) {
                res = {"status": false, "message": "Image update failed: $e"};
              }

              if (!mounted || !innerCtx.mounted) return;
              setDialogState(() => isSaving = false);

              final success = res['status'] == true;
              final message = (res['message'] ?? '').toString();

              if (!success) {
                _showSnack(
                  innerCtx,
                  message.isNotEmpty ? message : 'Could not update image.',
                );
                return;
              }

              setState(() {
                _photoBytes = draftPhotoBytes;
              });

              if (Navigator.of(dialogCtx).canPop()) {
                Navigator.of(dialogCtx).pop();
              }
              if (mounted) {
                _showSnack(
                  pageContext,
                  message.isNotEmpty
                      ? message
                      : 'Profile image updated successfully',
                );
              }
            }

            return AlertDialog(
              backgroundColor:
                  isDark ? const Color(0xFF0F172A) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Edit Profile Image',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: primaryText,
                    ),
                  ),
                  IconButton(
                    onPressed: isSaving
                        ? null
                        : () => Navigator.of(dialogCtx).pop(),
                    icon: Icon(Icons.close_rounded, color: secondaryText),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [accent, accentSecondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child: draftPhotoBytes != null
                          ? Image.memory(
                              draftPhotoBytes!,
                              fit: BoxFit.cover,
                              width: 96,
                              height: 96,
                            )
                          : Center(
                              child: Text(
                                _initials,
                                style: TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.w900,
                                  color: isDark
                                      ? const Color(0xFF0F172A)
                                      : Colors.white,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: isSaving
                            ? null
                            : () => pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined, size: 16),
                        label: const Text('Gallery'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            isSaving ? null : () => pickImage(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 16),
                        label: const Text('Camera'),
                      ),
                      if (draftPhotoBytes != null)
                        TextButton.icon(
                          onPressed: isSaving
                              ? null
                              : () =>
                                  setDialogState(() => draftPhotoBytes = null),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: Color(0xFFEF4444),
                          ),
                          label: const Text(
                            'Remove',
                            style: TextStyle(color: Color(0xFFEF4444)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed:
                      isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: isSaving ? null : handleSavePhoto,
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(isSaving ? 'Saving...' : 'Save Image'),
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor:
                        isDark ? const Color(0xFF0F172A) : Colors.white,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openResetCredentialsPopup(BuildContext context) async {
    final pageContext = context;
    final isDark = Theme.of(pageContext).brightness == Brightness.dark;
    final primaryText =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final fieldFill =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final accent =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    final accentSecondary =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);

    final usernameController =
        TextEditingController(text: _currentLoginUsername);
    final currentPassController = TextEditingController();
    final newPassController = TextEditingController();
    final confirmPassController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSaving = false;
    String? inlineError;

    await showDialog<void>(
      context: pageContext,
      barrierDismissible: !isSaving,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (innerCtx, setDialogState) {
            Future<void> handleReset() async {
              if (isSaving) return;
              if (!(formKey.currentState?.validate() ?? false)) return;

              final trimmedUsername =
                  usernameController.text.trim().toLowerCase();
              final currPass = currentPassController.text;
              final newPass = newPassController.text;

              final usernameChanged = trimmedUsername.isNotEmpty &&
                  trimmedUsername != _currentLoginUsername.toLowerCase();
              final wantsPasswordChange = currPass.isNotEmpty ||
                  newPass.isNotEmpty ||
                  confirmPassController.text.isNotEmpty;

              if (!usernameChanged && !wantsPasswordChange) {
                setDialogState(() {
                  inlineError =
                      'Enter a new username or fill password fields to reset.';
                });
                return;
              }

              if (wantsPasswordChange &&
                  _currentPasswordFromDb.isNotEmpty &&
                  currPass != _currentPasswordFromDb) {
                setDialogState(() {
                  inlineError = 'Current password is incorrect.';
                });
                return;
              }

              setDialogState(() {
                isSaving = true;
                inlineError = null;
              });

              Map<String, dynamic> res;
              try {
                res = await DatabaseService.updateUsernameAndPassword(
                  email: widget.userEmail,
                  username: usernameChanged ? trimmedUsername : null,
                  currentPassword: wantsPasswordChange ? currPass : null,
                  newPassword: wantsPasswordChange ? newPass : null,
                );
              } catch (e) {
                res = {
                  "status": false,
                  "message": "Reset failed: $e",
                };
              }

              if (!mounted || !innerCtx.mounted) return;
              setDialogState(() => isSaving = false);

              final success = res['status'] == true;
              final message = (res['message'] ?? '').toString();

              if (!success) {
                setDialogState(() {
                  inlineError = message.isNotEmpty
                      ? message
                      : 'Could not reset username/password.';
                });
                return;
              }

              setState(() {
                if (usernameChanged) {
                  _currentLoginUsername = trimmedUsername;
                }
                if (wantsPasswordChange && newPass.isNotEmpty) {
                  _currentPasswordFromDb = newPass;
                }
              });

              if (Navigator.of(dialogCtx).canPop()) {
                Navigator.of(dialogCtx).pop();
              }
              if (mounted) {
                _showSnack(
                  pageContext,
                  message.isNotEmpty ? message : 'Updated successfully',
                );
              }
            }

            return AlertDialog(
              backgroundColor:
                  isDark ? const Color(0xFF0F172A) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Text(
                'Reset Username & Password',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: primaryText,
                ),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reset your login username, password, or both.',
                        style: TextStyle(fontSize: 12.5, color: secondaryText),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: usernameController,
                        enabled: !isSaving,
                        textInputAction: TextInputAction.next,
                        style: TextStyle(color: primaryText),
                        decoration: InputDecoration(
                          labelText: 'Username',
                          hintText: 'Enter login username',
                          prefixIcon: Icon(Icons.badge_rounded, color: accent),
                          filled: true,
                          fillColor: fieldFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                        validator: (val) {
                          final v = val?.trim() ?? '';
                          if (v.isNotEmpty && v.length < 2) {
                            return 'Username must be at least 2 characters';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: currentPassController,
                        enabled: !isSaving,
                        obscureText: obscureCurrent,
                        textInputAction: TextInputAction.next,
                        style: TextStyle(color: primaryText),
                        decoration: InputDecoration(
                          labelText: 'Current Password',
                          prefixIcon: Icon(
                            Icons.lock_outline_rounded,
                            color: accentSecondary,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureCurrent
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                            ),
                            onPressed: () => setDialogState(
                              () => obscureCurrent = !obscureCurrent,
                            ),
                          ),
                          filled: true,
                          fillColor: fieldFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                        validator: (val) {
                          final wantsPass = newPassController.text.isNotEmpty ||
                              confirmPassController.text.isNotEmpty ||
                              (val != null && val.isNotEmpty);
                          if (wantsPass && (val == null || val.isEmpty)) {
                            return 'Enter current password';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: newPassController,
                        enabled: !isSaving,
                        obscureText: obscureNew,
                        textInputAction: TextInputAction.next,
                        style: TextStyle(color: primaryText),
                        decoration: InputDecoration(
                          labelText: 'New Password',
                          prefixIcon: Icon(
                            Icons.key_rounded,
                            color: accentSecondary,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureNew
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                            ),
                            onPressed: () => setDialogState(
                              () => obscureNew = !obscureNew,
                            ),
                          ),
                          filled: true,
                          fillColor: fieldFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                        validator: (val) {
                          final wantsPass =
                              currentPassController.text.isNotEmpty ||
                                  confirmPassController.text.isNotEmpty ||
                                  (val != null && val.isNotEmpty);
                          if (!wantsPass) return null;
                          if (val == null || val.length < 6) {
                            return 'New password must be at least 6 characters';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: confirmPassController,
                        enabled: !isSaving,
                        obscureText: obscureConfirm,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => handleReset(),
                        style: TextStyle(color: primaryText),
                        decoration: InputDecoration(
                          labelText: 'Confirm New Password',
                          prefixIcon: Icon(
                            Icons.lock_reset_rounded,
                            color: accentSecondary,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureConfirm
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                            ),
                            onPressed: () => setDialogState(
                              () => obscureConfirm = !obscureConfirm,
                            ),
                          ),
                          filled: true,
                          fillColor: fieldFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                        validator: (val) {
                          final wantsPass =
                              currentPassController.text.isNotEmpty ||
                                  newPassController.text.isNotEmpty ||
                                  (val != null && val.isNotEmpty);
                          if (!wantsPass) return null;
                          if (val != newPassController.text) {
                            return 'Passwords do not match';
                          }
                          return null;
                        },
                      ),
                      if (inlineError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          inlineError!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: isSaving ? null : handleReset,
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(isSaving ? 'Saving...' : 'Save'),
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor:
                        isDark ? const Color(0xFF0F172A) : Colors.white,
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      usernameController.dispose();
      currentPassController.dispose();
      newPassController.dispose();
      confirmPassController.dispose();
    });
  }

  Future<void> _openDeleteAccountPopup(BuildContext context) async {
    final pageContext = context;
    final isDark = Theme.of(pageContext).brightness == Brightness.dark;
    final primaryText =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final fieldFill =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    const dangerColor = Color(0xFFEF4444);

    final emailController = TextEditingController(text: widget.userEmail);
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    bool obscurePass = true;
    bool isDeleting = false;
    String? inlineError;

    await showDialog<void>(
      context: pageContext,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (innerCtx, setDialogState) {
            Future<void> handleDelete() async {
              if (isDeleting) return;
              if (!(formKey.currentState?.validate() ?? false)) return;

              final enteredEmail = emailController.text.trim();
              final enteredPassword = passwordController.text;

              if (widget.userEmail.trim().isNotEmpty &&
                  enteredEmail.toLowerCase() !=
                      widget.userEmail.trim().toLowerCase()) {
                setDialogState(() {
                  inlineError = 'Entered email does not match current account.';
                });
                return;
              }

              setDialogState(() {
                isDeleting = true;
                inlineError = null;
              });

              Map<String, dynamic> res;
              try {
                res = await DatabaseService.deleteUserAccount(
                  enteredEmail,
                  enteredPassword,
                );
              } catch (e) {
                res = {"status": false, "message": "Delete failed: $e"};
              }

              if (!mounted || !innerCtx.mounted) return;

              final ok = res['status'] == true;
              if (!ok) {
                setDialogState(() {
                  isDeleting = false;
                  inlineError = (res['message'] ??
                          'Incorrect email or password. Account not deleted.')
                      .toString();
                });
                return;
              }

              if (Navigator.of(dialogCtx).canPop()) {
                Navigator.of(dialogCtx).pop();
              }

              if (!mounted) return;
              _showSnack(
                pageContext,
                'Account and all scan records deleted permanently.',
              );

              final rootNav = Navigator.of(pageContext, rootNavigator: true);
              rootNav.pushAndRemoveUntil(
                MaterialPageRoute(
                  builder: (_) => LoginScreen(
                    onToggleTheme: () {
                      final theme = Theme.of(pageContext);
                      _showSnack(
                        pageContext,
                        'Theme toggle (${theme.brightness.name}) available from app root.',
                      );
                    },
                  ),
                ),
                (route) => false,
              );
            }

            return AlertDialog(
              backgroundColor:
                  isDark ? const Color(0xFF0F172A) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: dangerColor.withOpacity(0.35)),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: dangerColor.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.delete_forever_rounded,
                      color: dangerColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Delete Account',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: primaryText,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enter your email and password to permanently delete your account and all data from PDF, QR, Screenshots, Text, URL, and Users nodes.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: secondaryText,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: emailController,
                        enabled: !isDeleting,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        style: TextStyle(color: primaryText),
                        decoration: InputDecoration(
                          labelText: 'Email',
                          prefixIcon: const Icon(
                            Icons.mail_outline_rounded,
                            color: dangerColor,
                          ),
                          filled: true,
                          fillColor: fieldFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                        validator: (val) {
                          final v = val?.trim() ?? '';
                          if (v.isEmpty || !v.contains('@')) {
                            return 'Enter a valid email address';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: passwordController,
                        enabled: !isDeleting,
                        obscureText: obscurePass,
                        textInputAction: TextInputAction.done,
                        style: TextStyle(color: primaryText),
                        onFieldSubmitted: (_) => handleDelete(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(
                            Icons.lock_outline_rounded,
                            color: dangerColor,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscurePass
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                            ),
                            onPressed: () =>
                                setDialogState(() => obscurePass = !obscurePass),
                          ),
                          filled: true,
                          fillColor: fieldFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                        validator: (val) {
                          if (val == null || val.isEmpty) {
                            return 'Password is required';
                          }
                          return null;
                        },
                      ),
                      if (inlineError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          inlineError!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: dangerColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting
                      ? null
                      : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: isDeleting ? null : handleDelete,
                  style: FilledButton.styleFrom(
                    backgroundColor: dangerColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: isDeleting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.delete_forever_rounded, size: 18),
                  label: Text(isDeleting ? 'Deleting...' : 'Delete Account'),
                ),
              ],
            );
          },
        );
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      emailController.dispose();
      passwordController.dispose();
    });
  }

  Future<void> _popWithUpdatedProfile() async {
    if (!mounted) return;
    Navigator.of(context).pop(<String, dynamic>{
      'userName': _currentFullName,
      'userRole': _currentRole,
      'photoBytes': _photoBytes,
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryText =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final surfaceBg =
        isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final accent =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    final accentSecondary =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _popWithUpdatedProfile();
        }
      },
      child: Scaffold(
        backgroundColor: surfaceBg,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: surfaceBg,
          centerTitle: false,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: primaryText),
            onPressed: _popWithUpdatedProfile,
          ),
          title: Text(
            'Account Profile',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.4,
              color: primaryText,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Edit Profile Image',
              icon: Icon(Icons.edit_rounded, color: accent),
              onPressed: () => _openEditImagePopup(context),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: _slideAnimation,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          ScaleTransition(
                            scale: _avatarScaleAnimation,
                            child: Container(
                              width: 92,
                              height: 92,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [accent, accentSecondary],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: accent.withOpacity(0.32),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: _photoBytes != null
                                    ? Image.memory(
                                        _photoBytes!,
                                        fit: BoxFit.cover,
                                        width: 92,
                                        height: 92,
                                      )
                                    : Center(
                                        child: Text(
                                          _initials,
                                          style: TextStyle(
                                            fontSize: 29,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.5,
                                            color: isDark
                                                ? const Color(0xFF0F172A)
                                                : Colors.white,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withOpacity(0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color:
                                    const Color(0xFF10B981).withOpacity(0.3),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.verified_rounded,
                                  size: 14,
                                  color: Color(0xFF10B981),
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Verified Account',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 26),
                      _buildSectionLabel(
                        'ACCOUNT INFORMATION',
                        secondaryText,
                        accent,
                      ),
                      const SizedBox(height: 12),

                      if (_isLoadingProfile && _currentFullName.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else
                        Column(
                          children: [
                            _buildStylishInfoTile(
                              icon: Icons.badge_rounded,
                              badgeText: 'IDENTITY',
                              label: 'Full Name',
                              value: _currentFullName.isNotEmpty
                                  ? _currentFullName
                                  : '—',
                              primaryText: primaryText,
                              secondaryText: secondaryText,
                              accent: accent,
                              cardBg: cardBg,
                              onCopy: _currentFullName.isNotEmpty
                                  ? () => _copyValue(
                                        context,
                                        _currentFullName,
                                        'Full name copied to clipboard',
                                      )
                                  : null,
                            ),
                            const SizedBox(height: 10),
                            _buildStylishInfoTile(
                              icon: Icons.alternate_email_rounded,
                              badgeText: 'PRIMARY',
                              label: 'Email Address',
                              value: widget.userEmail.isNotEmpty
                                  ? widget.userEmail
                                  : '—',
                              primaryText: primaryText,
                              secondaryText: secondaryText,
                              accent: accentSecondary,
                              cardBg: cardBg,
                              onCopy: widget.userEmail.isNotEmpty
                                  ? () => _copyValue(
                                        context,
                                        widget.userEmail,
                                        'Email copied to clipboard',
                                      )
                                  : null,
                            ),
                            const SizedBox(height: 10),
                            _buildStylishInfoTile(
                              icon: Icons.verified_user_outlined,
                              badgeText: 'ACCESS',
                              label: 'Account Role',
                              value: _currentRole.isNotEmpty
                                  ? _currentRole
                                  : '—',
                              primaryText: primaryText,
                              secondaryText: secondaryText,
                              accent: const Color(0xFF10B981),
                              cardBg: cardBg,
                            ),
                          ],
                        ),

                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _openResetCredentialsPopup(context),
                          icon: Icon(
                            Icons.manage_accounts_rounded,
                            size: 19,
                            color: accent,
                          ),
                          label: Text(
                            'Reset Username & Password',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: primaryText,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: cardBg,
                            side: BorderSide(
                              color: accent.withOpacity(0.45),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),
                      _buildSectionLabel(
                        'DANGER ZONE',
                        secondaryText,
                        const Color(0xFFEF4444),
                      ),
                      const SizedBox(height: 10),

                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _openDeleteAccountPopup(context),
                          icon:
                              const Icon(Icons.delete_forever_rounded, size: 19),
                          label: const Text(
                            'Delete Account',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFEF4444),
                            backgroundColor:
                                const Color(0xFFEF4444).withOpacity(0.08),
                            side: BorderSide(
                              color: const Color(0xFFEF4444).withOpacity(0.45),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text, Color color, Color dotColor) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStylishInfoTile({
    required IconData icon,
    required String badgeText,
    required String label,
    required String value,
    required Color primaryText,
    required Color secondaryText,
    required Color accent,
    required Color cardBg,
    VoidCallback? onCopy,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withOpacity(0.24)),
        boxShadow: [
          BoxShadow(
            color: accent.withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onCopy,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 5,
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 13, 14, 13),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                accent.withOpacity(0.18),
                                accent.withOpacity(0.07),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: accent.withOpacity(0.25),
                            ),
                          ),
                          child: Icon(icon, color: accent, size: 21),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: secondaryText,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6.5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: accent.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      badgeText,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  color: primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (onCopy != null)
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: accent.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.copy_rounded,
                              size: 16,
                              color: accent,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
