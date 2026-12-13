import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:tripcraft_ai/widgets/auth_hero_backdrop.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.onAuthenticated,
    this.initialUser,
  });

  final void Function(AppUser user) onAuthenticated;
  final AppUser? initialUser;

  /// In-memory session directory so registered accounts can log back in by phone.
  static final Map<String, AppUser> _savedAccounts = {
    '918087412366': AppUser.demoDefault(),
  };
  static final Map<String, String> _localPasswordsByEmail = {
    'utkarsh@travora.ai': 'travora-demo-pass',
  };
  static final Set<String> _strictLocalPasswordEmails = <String>{};

  static AppUser? findSavedAccountByEmail(String email) {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final user in _savedAccounts.values) {
      if (user.email.trim().toLowerCase() == normalized) {
        return user;
      }
    }
    return null;
  }

  /// Keeps in-app profile edits (photo, bio, role, SOS contact) across logout/login.
  static void syncSavedProfile(AppUser user) {
    if (user.whatsappPhone.isNotEmpty) {
      _savedAccounts[user.whatsappPhone] = user;
    }
  }

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  final TextEditingController _passwordCtrl = TextEditingController();

  late final AnimationController _entranceCtrl;
  late final AnimationController _modeCtrl;
  late final AnimationController _sheenCtrl;
  late final AnimationController _ambientCtrl;
  late final AnimationController _gustCtrl;

  late final Animation<double> _headerFade;
  late final Animation<double> _headlineReveal;
  late final Animation<double> _cardEntrance;
  late final Animation<double> _underlineDraw;

  final ValueNotifier<Offset> _parallaxOffset = ValueNotifier(Offset.zero);

  bool _isRegister = true;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _whatsappAlertsEnabled = true;
  bool _demoFilledFlash = false;
  UserRole _selectedRole = UserRole.organizer;
  String? _authError;

  @override
  void initState() {
    super.initState();
    final seed = widget.initialUser;
    _nameCtrl = TextEditingController(text: seed?.name ?? '');
    _phoneCtrl = TextEditingController(
      text: seed != null &&
              seed.whatsappPhone.length == 12 &&
              seed.whatsappPhone.startsWith('91')
          ? seed.whatsappPhone.substring(2)
          : (seed?.whatsappPhone ?? ''),
    );
    _emailCtrl = TextEditingController(text: seed?.email ?? '');
    _selectedRole = seed?.role ?? UserRole.organizer;
    _whatsappAlertsEnabled = seed?.whatsappAlertsEnabled ?? true;

    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
    _modeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      value: 0.0,
    );
    _sheenCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 40),
    );
    _gustCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _headerFade = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.0, 0.42, curve: Curves.easeOutCubic),
    );
    _headlineReveal = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.08, 0.58, curve: Curves.easeOutCubic),
    );
    _underlineDraw = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.32, 0.82, curve: Curves.easeInOutCubic),
    );
    _cardEntrance = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.18, 0.88, curve: Curves.easeOutCubic),
    );

    _entranceCtrl.forward();
    _sheenCtrl.forward();
    _ambientCtrl.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entranceCtrl.value = 1.0;
      _sheenCtrl.value = 1.0;
      _ambientCtrl.stop();
      _gustCtrl.stop();
    } else if (!_ambientCtrl.isAnimating) {
      _ambientCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _parallaxOffset.dispose();
    _entranceCtrl.dispose();
    _modeCtrl.dispose();
    _sheenCtrl.dispose();
    _ambientCtrl.dispose();
    _gustCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _triggerWindGust() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _gustCtrl.forward(from: 0.0);
  }

  void _switchAuthMode(bool register) {
    if (_isRegister == register) return;
    setState(() {
      _isRegister = register;
      _authError = null;
    });
    if (register) {
      _modeCtrl.reverse();
    } else {
      _modeCtrl.forward();
    }
    if (!MediaQuery.disableAnimationsOf(context)) {
      _sheenCtrl.forward(from: 0.0);
      _triggerWindGust();
    }
  }

  void _fillDemoUser() {
    final demo = AppUser.demoDefault();
    setState(() {
      _authError = null;
      _demoFilledFlash = true;
      _nameCtrl.text = demo.name;
      _phoneCtrl.text = demo.whatsappPhone.substring(2);
      _emailCtrl.text = demo.email;
      _passwordCtrl.text = 'travora-demo-pass';
      _selectedRole = demo.role;
      _whatsappAlertsEnabled = true;
    });
    if (!MediaQuery.disableAnimationsOf(context)) {
      _sheenCtrl.forward(from: 0.0);
      _triggerWindGust();
    }
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _demoFilledFlash = false);
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _authError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final normalizedPhone = AppUser.normalizePhone(_phoneCtrl.text);
    final existing = AuthScreen._savedAccounts[normalizedPhone];

    setState(() => _isSubmitting = true);
    try {
      if (_isRegister) {
        final effectiveEmail = _emailCtrl.text.trim().toLowerCase();

        // Enforce 1 mobile number = 1 account locally too (offline fallback).
        if (existing != null &&
            existing.email.trim().isNotEmpty &&
            existing.email.trim().toLowerCase() != effectiveEmail) {
          setState(() {
            _authError =
                'This mobile number is already linked to another email. Use a different number or Login.';
          });
          return;
        }
        final emailUsedByOtherPhone = AuthScreen._savedAccounts.values.any(
          (u) =>
              u.email.trim().toLowerCase() == effectiveEmail &&
              u.whatsappPhone.isNotEmpty &&
              u.whatsappPhone != normalizedPhone,
        );
        if (emailUsedByOtherPhone) {
          setState(() {
            _authError = 'An account with this email already exists. Please Login.';
          });
          return;
        }

        BackendOtpRequestResult? initialOtpReq;
        var useBackend = BackendApiService.isConfigured;
        if (useBackend) {
          initialOtpReq = await BackendApiService.requestRegistrationOtp(
            name: _nameCtrl.text.trim(),
            email: effectiveEmail,
            password: _passwordCtrl.text,
            whatsappPhone: normalizedPhone,
            role: _selectedRole,
            whatsappAlertsEnabled: _whatsappAlertsEnabled,
          );
          if (!initialOtpReq.ok && !initialOtpReq.networkUnreachable) {
            if (mounted) {
              setState(() {
                _authError = initialOtpReq?.errorMessage ?? 'Could not send email OTP.';
              });
            }
            return;
          }
          if (initialOtpReq.networkUnreachable) {
            useBackend = false;
          }
        }

        if (!mounted) return;
        final verifiedUser = await showDialog<AppUser>(
          context: context,
          barrierDismissible: false,
          builder: (dialogCtx) => _EmailOtpVerificationDialog(
            name: _nameCtrl.text.trim(),
            email: effectiveEmail,
            password: _passwordCtrl.text,
            whatsappPhone: normalizedPhone,
            role: _selectedRole,
            whatsappAlertsEnabled: _whatsappAlertsEnabled,
            useBackend: useBackend,
            initialOtpRequest: initialOtpReq,
          ),
        );
        if (verifiedUser == null) return;

        AuthScreen._savedAccounts[normalizedPhone] = verifiedUser;
        if (verifiedUser.email.trim().isNotEmpty) {
          AuthScreen._localPasswordsByEmail[
              verifiedUser.email.trim().toLowerCase()] = _passwordCtrl.text.trim();
        }
        if (!mounted) return;
        widget.onAuthenticated(verifiedUser);
        return;
      }

      // Login mode: authenticate against backend by email or WhatsApp phone, with offline fallback.
      final resolvedName = _nameCtrl.text.trim().isNotEmpty
          ? _nameCtrl.text.trim()
          : (existing?.name ?? 'Traveler');
      final loginEmail = _emailCtrl.text.trim().isNotEmpty
          ? _emailCtrl.text.trim()
          : (existing?.email ?? '');
      var user = (existing ??
              AppUser(
                name: resolvedName,
                whatsappPhone: normalizedPhone,
                email: loginEmail,
                role: _selectedRole,
              ))
          .copyWith(
        name: resolvedName,
        whatsappPhone: normalizedPhone,
        role: existing?.role ?? _selectedRole,
        whatsappAlertsEnabled: _whatsappAlertsEnabled,
      );
      var usedOfflineFallback = !BackendApiService.isConfigured;
      if (BackendApiService.isConfigured) {
        final loginRes = await BackendApiService.loginWithDetails(
          email: loginEmail,
          whatsappPhone: normalizedPhone,
          password: _passwordCtrl.text,
        );
        if (!loginRes.isSuccess && !loginRes.networkUnreachable) {
          if (mounted) {
            setState(() {
              _authError = loginRes.errorMessage ?? 'Invalid credentials.';
            });
          }
          return;
        }
        if (loginRes.networkUnreachable) {
          usedOfflineFallback = true;
        }
        if (loginRes.auth != null) {
          user = loginRes.auth!.user;
        }
      }
      if (usedOfflineFallback) {
        final normalizedLoginEmail = loginEmail.trim().toLowerCase();
        if (normalizedLoginEmail.isNotEmpty &&
            AuthScreen._strictLocalPasswordEmails.contains(normalizedLoginEmail)) {
          final expectedPassword =
              AuthScreen._localPasswordsByEmail[normalizedLoginEmail];
          if (expectedPassword != _passwordCtrl.text.trim()) {
            if (mounted) {
              setState(() {
                _authError =
                    'Incorrect password. Please try again or use Forgot Password.';
              });
            }
            return;
          }
        }
      }
      AuthScreen._savedAccounts[normalizedPhone] = user;
      if (!mounted) return;
      widget.onAuthenticated(user);
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _openForgotPasswordFlow() async {
    setState(() => _authError = null);
    final normalizedPhone = AppUser.normalizePhone(_phoneCtrl.text);
    final savedByPhone = AuthScreen._savedAccounts[normalizedPhone];
    final prefillEmail = _emailCtrl.text.trim().isNotEmpty
        ? _emailCtrl.text.trim()
        : (savedByPhone?.email ?? '');

    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => _ForgotPasswordDialog(initialEmail: prefillEmail),
    );
    if (!mounted || result == null) return;

    final resetEmail = (result['email'] ?? '').trim().toLowerCase();
    final newPassword = result['newPassword'] ?? '';
    if (resetEmail.isNotEmpty && newPassword.isNotEmpty) {
      AuthScreen._localPasswordsByEmail[resetEmail] = newPassword;
      AuthScreen._strictLocalPasswordEmails.add(resetEmail);
      final matchedUser = AuthScreen.findSavedAccountByEmail(resetEmail);
      if (matchedUser != null && _phoneCtrl.text.trim().isEmpty) {
        _phoneCtrl.text = matchedUser.whatsappPhone;
      }
    }
    _passwordCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Password reset for ${result['email']}. Please log in with your new password.',
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.sageDark,
      ),
    );
  }

  void _updateParallax(Offset localPosition, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final nx = ((localPosition.dx / size.width) - 0.5) * 2.0;
    final ny = ((localPosition.dy / size.height) - 0.5) * 2.0;
    _parallaxOffset.value = Offset(nx.clamp(-1.0, 1.0), ny.clamp(-1.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) {
            _updateParallax(e.localPosition, viewport.biggest);
            _triggerWindGust();
          },
          onPointerMove: (e) => _updateParallax(e.localPosition, viewport.biggest),
          child: AnimatedBuilder(
            animation: Listenable.merge([
              _entranceCtrl,
              _modeCtrl,
              _ambientCtrl,
              _gustCtrl,
            ]),
            builder: (context, _) {
              return ValueListenableBuilder<Offset>(
                valueListenable: _parallaxOffset,
                builder: (context, parallax, child) {
                  return AuthHeroBackdrop(
                    entranceProgress: _entranceCtrl.value,
                    modeProgress: _modeCtrl.value,
                    ambientProgress: _ambientCtrl.value,
                    gustProgress: _gustCtrl.value,
                    parallaxOffset: parallax,
                    child: child!,
                  );
                },
                child: Scaffold(
                  backgroundColor: Colors.transparent,
                  body: SafeArea(
                    child: LayoutBuilder(
                      builder: (context, safeConstraints) {
                        final isTallViewport = safeConstraints.maxHeight > 720;
                        final heroToCardGap = isTallViewport
                            ? (safeConstraints.maxHeight * 0.14).clamp(24.0, 125.0)
                            : 14.0;
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: (safeConstraints.maxHeight - 20).clamp(
                                0.0,
                                double.infinity,
                              ),
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildTopBar(),
                                    const SizedBox(height: 8),
                                    _buildEditorialHero(),
                                    SizedBox(height: heroToCardGap),
                                    _buildAuthCard(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildTopBar() {
    final p = _headerFade.value.clamp(0.0, 1.0);
    final pulse = 0.5 + 0.5 * math.sin(_ambientCtrl.value * math.pi * 4);
    final compassTilt = math.sin(_ambientCtrl.value * math.pi * 4) * 0.16;
    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, (1 - p) * -10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.sage.withValues(alpha: 0.24),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.sageDark.withValues(alpha: 0.07),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [AppColors.sage, AppColors.sageDark],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.sage.withValues(
                                    alpha: 0.24 + 0.18 * pulse,
                                  ),
                                  blurRadius: 7,
                                ),
                              ],
                            ),
                            child: Transform.rotate(
                              angle: compassTilt,
                              child: const Icon(
                                Icons.explore_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          const Text(
                            'Travora AI',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontVariations: [FontVariation.weight(800)],
                              color: AppColors.sageDark,
                              fontSize: 12,
                              letterSpacing: 0.1,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: Color.lerp(
                                AppColors.emerald,
                                const Color(0xFFC59945),
                                pulse,
                              ),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Text(
                            'Concierge',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontVariations: [FontVariation.weight(600)],
                              color: AppColors.muted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            AnimatedScale(
              scale: _demoFilledFlash ? 1.06 : 1.0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('auth_demo_fill_button'),
                      onTap: _fillDemoUser,
                      borderRadius: BorderRadius.circular(999),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _demoFilledFlash
                              ? AppColors.sage
                              : Colors.white.withValues(alpha: 0.74),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _demoFilledFlash
                                ? AppColors.sage
                                : AppColors.sage.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _demoFilledFlash
                                  ? Icons.check_rounded
                                  : Icons.bolt_rounded,
                              size: 14,
                              color: _demoFilledFlash
                                  ? Colors.white
                                  : AppColors.sageDark,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Demo Fill',
                              style: TextStyle(
                                fontFamily: 'Outfit',
                                fontVariations: const [FontVariation.weight(700)],
                                color: _demoFilledFlash
                                    ? Colors.white
                                    : AppColors.sageDark,
                                fontSize: 11.5,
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
          ],
        ),
      ),
    );
  }

  Widget _buildEditorialHero() {
    final p = _headlineReveal.value.clamp(0.0, 1.0);
    final shimmerShift = math.sin(_ambientCtrl.value * math.pi * 4) * 0.35;
    final pulse = 0.5 + 0.5 * math.sin(_ambientCtrl.value * math.pi * 6);
    const highlights = [
      (icon: Icons.auto_awesome_rounded, text: 'AI Itineraries in Seconds'),
      (icon: Icons.verified_user_rounded, text: 'Live Weather & Scam Shield'),
      (icon: Icons.chat_rounded, text: 'Instant WhatsApp Briefs'),
    ];
    final activeHighlight =
        highlights[(_ambientCtrl.value * 6).floor() % highlights.length];

    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, (1 - p) * 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.centerLeft,
                children: [
                  ...previousChildren,
                  ?currentChild,
                ],
              ),
              transitionBuilder: (child, anim) {
                final slideFrom = _isRegister ? const Offset(-0.08, 0) : const Offset(0.08, 0);
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: slideFrom,
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                );
              },
              child: Column(
                key: ValueKey(_isRegister),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRect(
                    child: FractionalTranslation(
                      translation: Offset(0, (1 - p) * 0.65),
                      child: Text(
                        _isRegister ? 'Explore Beyond,' : 'Welcome Back,',
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontVariations: const [FontVariation.weight(700)],
                          fontSize: 25,
                          height: 1.05,
                          letterSpacing: -0.6 + (1 - p) * 1.2,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                  ClipRect(
                    child: FractionalTranslation(
                      translation: Offset(0, (1 - p) * 0.75),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Text(
                            _isRegister ? 'Travel' : 'Your',
                            style: const TextStyle(
                              fontFamily: 'Outfit',
                              fontVariations: [FontVariation.weight(800)],
                              fontSize: 25,
                              height: 1.06,
                              letterSpacing: -0.5,
                              color: AppColors.ink,
                            ),
                          ),
                          ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (bounds) => LinearGradient(
                              begin: Alignment(-1.0 + shimmerShift, -0.3),
                              end: Alignment(1.0 + shimmerShift, 0.4),
                              colors: const [
                                Color(0xFF1F3D25),
                                AppColors.sage,
                                Color(0xFFC59945),
                                Color(0xFF2B4B31),
                              ],
                              stops: const [0.0, 0.36, 0.68, 1.0],
                            ).createShader(bounds),
                            child: Text(
                              _isRegister
                                  ? 'Effortlessly.'
                                  : 'Journey Awaits.',
                              style: const TextStyle(
                                fontFamily: 'PlayfairDisplay',
                                fontStyle: FontStyle.italic,
                                fontVariations: [FontVariation.weight(700)],
                                fontSize: 28,
                                height: 1.06,
                                letterSpacing: -0.25,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Transform.scale(
                            scale: 0.90 + 0.20 * pulse,
                            child: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 17,
                              color: Color(0xFFC59945),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 144,
              height: 7,
              child: CustomPaint(
                painter: _CalligraphicSwooshPainter(
                  progress: _underlineDraw.value.clamp(0.0, 1.0),
                ),
              ),
            ),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: Text(
                _isRegister
                    ? 'AI-crafted itineraries, live storm shields & instant WhatsApp briefs.'
                    : 'Resume your smart itineraries, weather shields & group settlements.',
                key: ValueKey('subtitle_$_isRegister'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  color: Color(0xFF334737),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  height: 1.32,
                ),
              ),
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.54),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.sage.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            AppColors.emerald,
                            const Color(0xFFC59945),
                            pulse,
                          ),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      ClipRect(
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            reverseDuration: const Duration(milliseconds: 120),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.75),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            child: Row(
                              key: ValueKey(activeHighlight.text),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  activeHighlight.icon,
                                  size: 13,
                                  color: AppColors.sageDark,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  activeHighlight.text,
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    color: AppColors.sageDark,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthCard() {
    final p = _cardEntrance.value.clamp(0.0, 1.0);
    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, (1 - p) * 24),
        child: Transform.scale(
          scale: 0.97 + 0.03 * p,
          alignment: Alignment.topCenter,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: CustomPaint(
                foregroundPainter: _BotanicalGlassBorderPainter(
                  sheen: _sheenCtrl.value,
                  ambient: _ambientCtrl.value,
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(15, 13, 15, 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFFFCFDFB).withValues(alpha: 0.94),
                        const Color(0xFFF6F9F4).withValues(alpha: 0.90),
                        const Color(0xFFEDF3EA).withValues(alpha: 0.92),
                      ],
                      stops: const [0.0, 0.52, 1.0],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF1A2E1E).withValues(alpha: 0.14),
                        blurRadius: 32,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SlidingAuthTabs(
                          isRegister: _isRegister,
                          onSelect: _switchAuthMode,
                        ),
                        const SizedBox(height: 12),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _isRegister
                              ? TweenAnimationBuilder<double>(
                                  key: const ValueKey('reg_name_anim'),
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: const Duration(milliseconds: 320),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, t, child) => Opacity(
                                    opacity: t,
                                    child: Transform.translate(
                                      offset: Offset(0, (1 - t) * -10),
                                      child: child,
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      _StaggeredEntrance(
                                        progress: p,
                                        delay: 0.05,
                                        child: _AnimatedAuthField(
                                          fieldKey: const Key('auth_name_input'),
                                          controller: _nameCtrl,
                                          label: 'Full Name',
                                          hint: 'e.g. Utkarsh',
                                          icon: Icons.person_outline_rounded,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          validator: (v) {
                                            if (_isRegister &&
                                                (v == null || v.trim().isEmpty)) {
                                              return 'Please enter your name';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                      const SizedBox(height: 8.5),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        _StaggeredEntrance(
                          progress: p,
                          delay: 0.12,
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _phoneCtrl,
                            builder: (context, value, _) {
                              final isValid =
                                  AppUser.isValidWhatsAppPhone(value.text);
                              return _AnimatedAuthField(
                                fieldKey: const Key('auth_phone_input'),
                                controller: _phoneCtrl,
                                label: 'WhatsApp Mobile Number',
                                hint: '10-digit number (e.g. 8087412366)',
                                icon: Icons.chat_bubble_outline_rounded,
                                keyboardType: TextInputType.phone,
                                prefixText: '+91 ',
                                suffixIcon: AnimatedScale(
                                  scale: isValid ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutBack,
                                  child: const Padding(
                                    padding: EdgeInsets.only(right: 10),
                                    child: Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.emerald,
                                      size: 18,
                                    ),
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null ||
                                      !AppUser.isValidWhatsAppPhone(v)) {
                                    return 'Enter a valid 10-digit WhatsApp number';
                                  }
                                  return null;
                                },
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8.5),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _isRegister
                              ? TweenAnimationBuilder<double>(
                                  key: const ValueKey('reg_email_anim'),
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: const Duration(milliseconds: 340),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, t, child) => Opacity(
                                    opacity: t,
                                    child: Transform.translate(
                                      offset: Offset(0, (1 - t) * -10),
                                      child: child,
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      _StaggeredEntrance(
                                        progress: p,
                                        delay: 0.18,
                                        child: _AnimatedAuthField(
                                          fieldKey: const Key('auth_email_input'),
                                          controller: _emailCtrl,
                                          label: 'Email Address',
                                          hint: 'you@example.com',
                                          icon: Icons.mail_outline_rounded,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          validator: (v) {
                                            if (!_isRegister) return null;
                                            final trimmed = (v ?? '').trim();
                                            if (trimmed.isEmpty ||
                                                !RegExp(
                                                  r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                                ).hasMatch(trimmed)) {
                                              return 'Enter a valid email for OTP';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                      const SizedBox(height: 8.5),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        _StaggeredEntrance(
                          progress: p,
                          delay: 0.24,
                          child: _AnimatedAuthField(
                            fieldKey: const Key('auth_password_input'),
                            controller: _passwordCtrl,
                            label: 'Password / PIN',
                            hint: 'Min 4 characters',
                            icon: Icons.lock_outline_rounded,
                            obscureText: _obscurePassword,
                            suffixIcon: IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              padding: EdgeInsets.zero,
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                child: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  key: ValueKey(_obscurePassword),
                                  size: 17,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().length < 4) {
                                return 'Enter at least 4 characters';
                              }
                              return null;
                            },
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _passwordCtrl,
                          builder: (context, value, _) {
                            return _PasswordStrengthMeter(password: value.text);
                          },
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          child: !_isRegister
                              ? SizedBox(
                                  width: double.infinity,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        key: const Key('forgot_password_button'),
                                        onPressed: _isSubmitting
                                            ? null
                                            : _openForgotPasswordFlow,
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          minimumSize: const Size(88, 34),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: const Text(
                                          'Forgot Password?',
                                          style: TextStyle(
                                            fontFamily: 'Outfit',
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.sageDark,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 11),
                        _WhatsAppAlertCard(
                          enabled: _whatsappAlertsEnabled,
                          onChanged: (v) =>
                              setState(() => _whatsappAlertsEnabled = v),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: _authError != null
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.coral
                                          .withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: AppColors.coral
                                            .withValues(alpha: 0.25),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.error_outline_rounded,
                                          color: AppColors.coral,
                                          size: 15,
                                        ),
                                        const SizedBox(width: 7),
                                        Expanded(
                                          child: Text(
                                            _authError!,
                                            style: const TextStyle(
                                              color: AppColors.coral,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 11),
                        _AnimatedSubmitButton(
                          buttonKey: const Key('auth_submit_button'),
                          isRegister: _isRegister,
                          sheenAnimation: _sheenCtrl,
                          ambientValue: _ambientCtrl.value,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 6),
                        Center(
                          child: InkWell(
                            onTap: () => _switchAuthMode(!_isRegister),
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 260),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                child: RichText(
                                  key: ValueKey('footer_$_isRegister'),
                                  text: TextSpan(
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 11.5,
                                    color: AppColors.muted,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: _isRegister
                                          ? 'Already registered? '
                                          : 'New to Travora AI? ',
                                    ),
                                    TextSpan(
                                      text: _isRegister
                                          ? 'Login instead'
                                          : 'Create account',
                                      style: const TextStyle(
                                        color: AppColors.sageDark,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
      ),
    );
  }
}

class _StaggeredEntrance extends StatelessWidget {
  const _StaggeredEntrance({
    required this.progress,
    required this.delay,
    required this.child,
  });

  final double progress;
  final double delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = ((progress - delay) / (1.0 - delay)).clamp(0.0, 1.0);
    final curved = Curves.easeOutCubic.transform(t);
    return Opacity(
      opacity: curved,
      child: Transform.translate(
        offset: Offset(0, (1 - curved) * 10),
        child: child,
      ),
    );
  }
}

class _BotanicalGlassBorderPainter extends CustomPainter {
  const _BotanicalGlassBorderPainter({
    required this.sheen,
    required this.ambient,
  });

  final double sheen;
  final double ambient;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(24),
    );

    final angle = ambient * math.pi * 2;
    final dx = math.cos(angle) * 0.4;
    final dy = math.sin(angle) * 0.4;

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        begin: Alignment(-0.8 + dx, -0.8 + dy),
        end: Alignment(0.8 - dx, 0.8 - dy),
        colors: [
          Colors.white.withValues(alpha: 0.92),
          AppColors.sage.withValues(alpha: 0.34),
          const Color(0xFFC59945).withValues(alpha: 0.30 + 0.25 * math.sin(sheen * math.pi)),
          Colors.white.withValues(alpha: 0.78),
        ],
        stops: const [0.0, 0.35, 0.68, 1.0],
      ).createShader(Offset.zero & size);

    canvas.drawRRect(rrect.deflate(0.7), borderPaint);
  }

  @override
  bool shouldRepaint(covariant _BotanicalGlassBorderPainter oldDelegate) =>
      oldDelegate.sheen != sheen || oldDelegate.ambient != ambient;
}

class _SlidingAuthTabs extends StatelessWidget {
  const _SlidingAuthTabs({
    required this.isRegister,
    required this.onSelect,
  });

  final bool isRegister;
  final ValueChanged<bool> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF0E7),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFD8E3D4)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tabWidth = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                alignment:
                    isRegister ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  width: tabWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF3E6844), Color(0xFF234228)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.sage.withValues(alpha: 0.28),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('auth_tab_register'),
                      onTap: () => onSelect(true),
                      borderRadius: BorderRadius.circular(999),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            color: isRegister ? Colors.white : AppColors.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                          child: const Text('Register'),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      key: const Key('auth_tab_login'),
                      onTap: () => onSelect(false),
                      borderRadius: BorderRadius.circular(999),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            color: !isRegister ? Colors.white : AppColors.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                          child: const Text('Login'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AnimatedAuthField extends StatefulWidget {
  const _AnimatedAuthField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.prefixText,
    this.suffixIcon,
    this.validator,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final String? prefixText;
  final Widget? suffixIcon;
  final FormFieldValidator<String>? validator;

  @override
  State<_AnimatedAuthField> createState() => _AnimatedAuthFieldState();
}

class _AnimatedAuthFieldState extends State<_AnimatedAuthField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted && _focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        boxShadow: _focused
            ? [
                BoxShadow(
                  color: AppColors.sage.withValues(alpha: 0.16),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : const [],
      ),
      child: TextFormField(
        key: widget.fieldKey,
        focusNode: _focusNode,
        controller: widget.controller,
        keyboardType: widget.keyboardType,
        textCapitalization: widget.textCapitalization,
        obscureText: widget.obscureText,
        style: const TextStyle(
          fontFamily: 'Outfit',
          color: AppColors.ink,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          isDense: true,
          labelText: widget.label,
          hintText: widget.hint,
          prefixText: widget.prefixText,
          prefixStyle: const TextStyle(
            fontFamily: 'Outfit',
            color: AppColors.ink,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
          labelStyle: TextStyle(
            fontFamily: 'Outfit',
            color: _focused ? AppColors.sageDark : AppColors.muted,
            fontSize: 12,
            fontWeight: _focused ? FontWeight.w600 : FontWeight.w500,
          ),
          hintStyle: const TextStyle(
            fontFamily: 'Outfit',
            color: AppColors.muted,
            fontSize: 11.5,
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 38,
            minHeight: 38,
          ),
          prefixIcon: AnimatedScale(
            scale: _focused ? 1.12 : 1.0,
            duration: const Duration(milliseconds: 180),
            child: Icon(
              widget.icon,
              color: _focused ? AppColors.sageDark : AppColors.sage,
              size: 18,
            ),
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 34,
            minHeight: 34,
          ),
          suffixIcon: widget.suffixIcon,
          filled: true,
          fillColor: _focused ? Colors.white : const Color(0xFFFAFCF9),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10.5,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: Color(0xFFD9E3D5),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: Color(0xFFD9E3D5),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: AppColors.sage, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: AppColors.coral),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: AppColors.coral, width: 1.5),
          ),
        ),
        validator: widget.validator,
      ),
    );
  }
}

class _PasswordStrengthMeter extends StatelessWidget {
  const _PasswordStrengthMeter({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final len = password.trim().length;
    final int level = len == 0
        ? 0
        : len < 4
            ? 1
            : len < 6
                ? 2
                : len < 9
                    ? 3
                    : 4;

    final Color barColor = switch (level) {
      1 => AppColors.coral,
      2 => AppColors.amber,
      3 => AppColors.sage,
      4 => AppColors.emerald,
      _ => AppColors.border,
    };

    final String label = switch (level) {
      1 => 'Min 4 characters',
      2 => 'PIN ready',
      3 => 'Strong',
      4 => 'Very strong',
      _ => '',
    };

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: level == 0
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 6, left: 2, right: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: List.generate(4, (index) {
                        final active = index < level;
                        return Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: EdgeInsets.only(right: index == 3 ? 0 : 4),
                            height: 3.5,
                            decoration: BoxDecoration(
                              color: active ? barColor : AppColors.border,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text(
                      label,
                      key: ValueKey(label),
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        color: barColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _WhatsAppAlertCard extends StatelessWidget {
  const _WhatsAppAlertCard({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: enabled
            ? const Color(0xFFEDF4EE)
            : Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: enabled
              ? const Color(0xFFC5DAC8)
              : const Color(0xFFDDE5DA),
        ),
      ),
      child: Row(
        children: [
          AnimatedScale(
            scale: enabled ? 1.05 : 0.95,
            duration: const Duration(milliseconds: 200),
            child: Icon(
              enabled
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_off_outlined,
              color: enabled ? AppColors.sage : AppColors.muted,
              size: 16,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Auto-send Search, Scam & Error updates to WhatsApp',
              maxLines: 2,
              style: TextStyle(
                fontFamily: 'Outfit',
                color: AppColors.ink,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                height: 1.22,
              ),
            ),
          ),
          Transform.scale(
            scale: 0.80,
            child: Switch.adaptive(
              value: enabled,
              activeTrackColor: AppColors.sage,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedSubmitButton extends StatefulWidget {
  const _AnimatedSubmitButton({
    required this.buttonKey,
    required this.isRegister,
    required this.sheenAnimation,
    required this.ambientValue,
    required this.onPressed,
  });

  final Key buttonKey;
  final bool isRegister;
  final Animation<double> sheenAnimation;
  final double ambientValue;
  final VoidCallback onPressed;

  @override
  State<_AnimatedSubmitButton> createState() => _AnimatedSubmitButtonState();
}

class _AnimatedSubmitButtonState extends State<_AnimatedSubmitButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final breath = 0.5 + 0.5 * math.sin(widget.ambientValue * math.pi * 6);
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: const LinearGradient(
              colors: [Color(0xFF3C6A44), Color(0xFF1E3C23)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.sageDark.withValues(
                  alpha: _pressed ? 0.16 : (0.24 + 0.12 * breath),
                ),
                blurRadius: _pressed ? 8 : (14 + 4 * breath),
                offset: Offset(0, _pressed ? 3 : 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: widget.sheenAnimation,
                    builder: (context, _) {
                      final t = widget.sheenAnimation.value;
                      if (t <= 0.0 || t >= 1.0) return const SizedBox.shrink();
                      final x = -1.4 + t * 2.8;
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(x - 0.5, -0.3),
                            end: Alignment(x + 0.5, 0.3),
                            colors: [
                              Colors.transparent,
                              Colors.white.withValues(alpha: 0.24),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: widget.buttonKey,
                    onTap: widget.onPressed,
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.22),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: FittedBox(
                            key: ValueKey(widget.isRegister),
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.isRegister
                                      ? Icons.person_add_alt_1_rounded
                                      : Icons.login_rounded,
                                  size: 17,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  widget.isRegister
                                      ? 'Register & Start Planning'
                                      : 'Login to Travora AI',
                                  style: const TextStyle(
                                    fontFamily: 'Outfit',
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    letterSpacing: 0.1,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalligraphicSwooshPainter extends CustomPainter {
  const _CalligraphicSwooshPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;

    final path = Path()
      ..moveTo(2, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.44,
        size.height * 0.05,
        size.width - 4,
        size.height * 0.48,
      );

    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final subPath = metric.extractPath(0, metric.length * progress);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          AppColors.sage,
          const Color(0xFFC59945),
          AppColors.sage.withValues(alpha: 0.25),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Offset.zero & size);

    canvas.drawPath(subPath, paint);

    if (progress < 0.98) {
      final tangent = metric.getTangentForOffset(metric.length * progress);
      if (tangent != null) {
        canvas.drawCircle(
          tangent.position,
          2.2 * math.sin(progress * math.pi).clamp(0.4, 1.0),
          Paint()..color = const Color(0xFFC59945),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CalligraphicSwooshPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _EmailOtpVerificationDialog extends StatefulWidget {
  const _EmailOtpVerificationDialog({
    required this.name,
    required this.email,
    required this.password,
    required this.whatsappPhone,
    required this.role,
    required this.whatsappAlertsEnabled,
    required this.useBackend,
    this.initialOtpRequest,
  });

  final String name;
  final String email;
  final String password;
  final String whatsappPhone;
  final UserRole role;
  final bool whatsappAlertsEnabled;
  final bool useBackend;
  final BackendOtpRequestResult? initialOtpRequest;

  @override
  State<_EmailOtpVerificationDialog> createState() =>
      _EmailOtpVerificationDialogState();
}

class _EmailOtpVerificationDialogState
    extends State<_EmailOtpVerificationDialog> {
  static const int _defaultExpirySeconds = 600;
  static const int _defaultMaxAttempts = 3;
  static const int _defaultLockoutSeconds = 300;
  static const String _offlineDemoOtp = '482910';

  final TextEditingController _otpCtrl = TextEditingController();
  Timer? _countdownTimer;

  late int _expiresRemainingSeconds;
  late int _attemptsRemaining;
  int _lockoutRemainingSeconds = 0;
  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorText;
  String? _devOtp;

  @override
  void initState() {
    super.initState();
    _expiresRemainingSeconds =
        widget.initialOtpRequest?.expiresInSeconds ?? _defaultExpirySeconds;
    _attemptsRemaining =
        widget.initialOtpRequest?.maxAttempts ?? _defaultMaxAttempts;
    _devOtp = widget.useBackend
        ? widget.initialOtpRequest?.devOtp
        : _offlineDemoOtp;
    _startTimer();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_expiresRemainingSeconds > 0) {
          _expiresRemainingSeconds--;
        }
        if (_lockoutRemainingSeconds > 0) {
          _lockoutRemainingSeconds--;
        }
      });
    });
  }

  String _formatClock(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _verifyOtp() async {
    if (_isVerifying || _lockoutRemainingSeconds > 0) return;
    final otp = _otpCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() => _errorText = 'Enter the 6-digit OTP sent to your email.');
      return;
    }
    if (_expiresRemainingSeconds <= 0) {
      setState(
        () => _errorText = 'OTP expired after 10 minutes. Please resend OTP.',
      );
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorText = null;
    });

    try {
      if (widget.useBackend) {
        final res = await BackendApiService.verifyRegistrationOtp(
          email: widget.email,
          otp: otp,
        );
        if (!mounted) return;
        if (res.auth != null) {
          Navigator.of(context).pop(
            res.auth!.user.copyWith(isFreshRegistration: true),
          );
          return;
        }
        setState(() {
          if (res.attemptsRemaining != null) {
            _attemptsRemaining = res.attemptsRemaining!;
          }
          if (res.errorCode == 'OTP_LOCKED') {
            _attemptsRemaining = 0;
            _lockoutRemainingSeconds =
                res.retryAfterSeconds ?? _defaultLockoutSeconds;
          } else if (res.errorCode == 'OTP_EXPIRED') {
            _expiresRemainingSeconds = 0;
          }
          _errorText = res.errorMessage ?? 'Incorrect OTP.';
        });
        return;
      }

      // Offline / local fallback verification mirroring the exact 3-attempt -> 5-min lockout rule.
      if (otp == (_devOtp ?? _offlineDemoOtp)) {
        Navigator.of(context).pop(
          AppUser(
            name: widget.name,
            whatsappPhone: widget.whatsappPhone,
            email: widget.email,
            role: widget.role,
            whatsappAlertsEnabled: widget.whatsappAlertsEnabled,
            isFreshRegistration: true,
          ),
        );
        return;
      }

      setState(() {
        _attemptsRemaining = (_attemptsRemaining - 1).clamp(0, _defaultMaxAttempts);
        if (_attemptsRemaining == 0) {
          _lockoutRemainingSeconds = _defaultLockoutSeconds;
          _errorText =
              '3 wrong OTP attempts entered. Verification locked for 5 minutes.';
        } else {
          _errorText =
              'Incorrect OTP. $_attemptsRemaining attempt${_attemptsRemaining == 1 ? '' : 's'} remaining.';
        }
      });
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  Future<void> _resendOtp() async {
    if (_isResending || _lockoutRemainingSeconds > 0) return;
    setState(() {
      _isResending = true;
      _errorText = null;
    });
    try {
      if (widget.useBackend) {
        final res = await BackendApiService.requestRegistrationOtp(
          name: widget.name,
          email: widget.email,
          password: widget.password,
          whatsappPhone: widget.whatsappPhone,
          role: widget.role,
          whatsappAlertsEnabled: widget.whatsappAlertsEnabled,
        );
        if (!mounted) return;
        if (!res.ok) {
          setState(() {
            if (res.errorCode == 'OTP_LOCKED') {
              _attemptsRemaining = 0;
              _lockoutRemainingSeconds =
                  res.retryAfterSeconds ?? _defaultLockoutSeconds;
            }
            _errorText = res.errorMessage ?? 'Could not resend OTP.';
          });
          return;
        }
        setState(() {
          _expiresRemainingSeconds = res.expiresInSeconds;
          _attemptsRemaining = res.maxAttempts;
          _devOtp = res.devOtp;
          _otpCtrl.clear();
        });
        return;
      }

      setState(() {
        _expiresRemainingSeconds = _defaultExpirySeconds;
        _attemptsRemaining = _defaultMaxAttempts;
        _devOtp = _offlineDemoOtp;
        _otpCtrl.clear();
      });
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLocked = _lockoutRemainingSeconds > 0;
    final isExpired = _expiresRemainingSeconds <= 0;

    return AlertDialog(
      backgroundColor: const Color(0xFFF3F7F2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Row(
        children: [
          Icon(Icons.mark_email_read_outlined, color: AppColors.sageDark, size: 22),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Verify Email OTP',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter the 6-digit verification code sent to ${widget.email}.',
              style: const TextStyle(
                fontFamily: 'Outfit',
                fontSize: 12.5,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
            if (_devOtp != null && _devOtp!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Dev / Offline OTP: $_devOtp',
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.sageDark,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('auth_otp_input'),
              controller: _otpCtrl,
              enabled: !isLocked,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Outfit',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 6,
                color: AppColors.ink,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '••••••',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.sage.withValues(alpha: 0.3)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isLocked
                        ? 'Locked: ${_formatClock(_lockoutRemainingSeconds)}'
                        : (isExpired
                            ? 'OTP expired'
                            : 'Expires in ${_formatClock(_expiresRemainingSeconds)}'),
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: (isLocked || isExpired) ? AppColors.coral : AppColors.sageDark,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$_attemptsRemaining/$_defaultMaxAttempts attempts left',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _attemptsRemaining <= 1 ? AppColors.coral : AppColors.muted,
                  ),
                ),
              ],
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.coral,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isVerifying ? null : () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('auth_otp_resend_button'),
          onPressed: (isLocked || _isResending || _isVerifying) ? null : _resendOtp,
          child: Text(_isResending ? 'Sending...' : 'Resend OTP'),
        ),
        FilledButton(
          key: const Key('auth_otp_verify_button'),
          onPressed: (isLocked || _isVerifying) ? null : _verifyOtp,
          style: FilledButton.styleFrom(backgroundColor: AppColors.sageDark),
          child: Text(_isVerifying ? 'Verifying...' : 'Verify & Register'),
        ),
      ],
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  static const int _defaultExpirySeconds = 600;
  static const int _defaultMaxAttempts = 3;
  static const int _defaultLockoutSeconds = 300;

  late final TextEditingController _emailCtrl;
  final TextEditingController _otpCtrl = TextEditingController();
  final TextEditingController _newPasswordCtrl = TextEditingController();
  final TextEditingController _confirmPasswordCtrl = TextEditingController();

  bool _otpSent = false;
  bool _isSendingOtp = false;
  bool _isResetting = false;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _usingOfflineFallback = false;

  int _expiresRemainingSeconds = _defaultExpirySeconds;
  int _lockoutRemainingSeconds = 0;
  int _attemptsRemaining = _defaultMaxAttempts;
  String? _devOtp;
  String? _errorText;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  void _startTicker() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_lockoutRemainingSeconds > 0) {
          _lockoutRemainingSeconds -= 1;
          if (_lockoutRemainingSeconds == 0) {
            _attemptsRemaining = _defaultMaxAttempts;
          }
        } else if (_expiresRemainingSeconds > 0) {
          _expiresRemainingSeconds -= 1;
        }
      });
    });
  }

  String _formatClock(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  bool _isValidEmail(String value) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
  }

  String _generateOfflineOtp() {
    return ((DateTime.now().microsecondsSinceEpoch % 900000) + 100000)
        .toString();
  }

  void _enterOfflineOtpStep() {
    final offlineOtp = _generateOfflineOtp();
    setState(() {
      _isSendingOtp = false;
      _otpSent = true;
      _usingOfflineFallback = true;
      _expiresRemainingSeconds = _defaultExpirySeconds;
      _lockoutRemainingSeconds = 0;
      _attemptsRemaining = _defaultMaxAttempts;
      _devOtp = offlineOtp;
      _errorText = null;
    });
    _startTicker();
  }

  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim();
    if (!_isValidEmail(email)) {
      setState(() => _errorText = 'Please enter a valid email address.');
      return;
    }

    setState(() {
      _isSendingOtp = true;
      _errorText = null;
    });

    try {
      if (BackendApiService.isConfigured) {
        final res = await BackendApiService.requestPasswordResetOtp(email: email);
        if (!mounted) return;
        if (res.ok) {
          setState(() {
            _isSendingOtp = false;
            _otpSent = true;
            _usingOfflineFallback = false;
            _expiresRemainingSeconds = res.expiresInSeconds;
            _lockoutRemainingSeconds = 0;
            _attemptsRemaining = res.maxAttempts;
            _devOtp = res.devOtp;
            _errorText = null;
          });
          _startTicker();
          return;
        }

        if (!res.networkUnreachable) {
          setState(() {
            _isSendingOtp = false;
            if (res.errorCode == 'OTP_LOCKED') {
              _lockoutRemainingSeconds =
                  res.retryAfterSeconds ?? _defaultLockoutSeconds;
              _attemptsRemaining = 0;
            }
            _errorText =
                res.errorMessage ?? 'Could not send password reset OTP.';
          });
          return;
        }
      }

      if (!mounted) return;
      _enterOfflineOtpStep();
    } catch (_) {
      if (!mounted) return;
      _enterOfflineOtpStep();
    }
  }

  Future<void> _submitReset() async {
    if (_lockoutRemainingSeconds > 0) return;

    final email = _emailCtrl.text.trim();
    final otp = _otpCtrl.text.trim();
    final newPassword = _newPasswordCtrl.text.trim();
    final confirmPassword = _confirmPasswordCtrl.text.trim();

    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() => _errorText = 'Enter the 6-digit OTP sent to your email.');
      return;
    }
    if (newPassword.length < 4) {
      setState(() => _errorText = 'New password must be at least 4 characters.');
      return;
    }
    if (newPassword != confirmPassword) {
      setState(() => _errorText = 'New password and confirm password do not match.');
      return;
    }

    setState(() {
      _isResetting = true;
      _errorText = null;
    });

    try {
      if (!_usingOfflineFallback && BackendApiService.isConfigured) {
        final res = await BackendApiService.resetPasswordWithOtp(
          email: email,
          otp: otp,
          newPassword: newPassword,
        );
        if (!mounted) return;
        if (res.ok) {
          _countdownTimer?.cancel();
          Navigator.of(context).pop(<String, String>{
            'email': email,
            'newPassword': newPassword,
          });
          return;
        }
        if (!res.networkUnreachable) {
          setState(() {
            _isResetting = false;
            if (res.errorCode == 'OTP_LOCKED') {
              _lockoutRemainingSeconds =
                  res.retryAfterSeconds ?? _defaultLockoutSeconds;
              _attemptsRemaining = 0;
            } else if (res.attemptsRemaining != null) {
              _attemptsRemaining = res.attemptsRemaining!;
            }
            _errorText = res.errorMessage ?? 'Could not reset password.';
          });
          return;
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResetting = false;
        _errorText = 'Could not reach server. Please try again.';
      });
      return;
    }

    // Offline / local fallback verification
    if (_expiresRemainingSeconds <= 0) {
      setState(() {
        _isResetting = false;
        _errorText = 'OTP has expired. Please tap Resend OTP.';
      });
      return;
    }

    final expectedOtp = _devOtp ?? '123456';
    if (otp != expectedOtp) {
      final nextRemaining = _attemptsRemaining - 1;
      setState(() {
        _isResetting = false;
        if (nextRemaining <= 0) {
          _attemptsRemaining = 0;
          _lockoutRemainingSeconds = _defaultLockoutSeconds;
          _errorText = '3 wrong OTP attempts. Locked for 5 minutes.';
        } else {
          _attemptsRemaining = nextRemaining;
          _errorText =
              'Incorrect OTP. $nextRemaining attempt${nextRemaining == 1 ? '' : 's'} left.';
        }
      });
      return;
    }

    _countdownTimer?.cancel();
    Navigator.of(context).pop(<String, String>{
      'email': email,
      'newPassword': newPassword,
    });
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 18, color: AppColors.sageDark),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.sage.withValues(alpha: 0.3)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.sage.withValues(alpha: 0.25)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.sageDark, width: 1.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLocked = _lockoutRemainingSeconds > 0;
    final isExpired = _expiresRemainingSeconds <= 0;

    return AlertDialog(
      backgroundColor: const Color(0xFFF3F7F2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.sage.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.lock_reset_rounded,
              color: AppColors.sageDark,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Reset Password',
              style: TextStyle(
                fontFamily: 'Fraunces',
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _otpSent
                  ? 'Enter the 6-digit OTP sent to ${_emailCtrl.text.trim()}, then choose a new password.'
                  : 'Enter your registered email address and we will send a 6-digit OTP to reset your password.',
              style: const TextStyle(
                fontFamily: 'Outfit',
                fontSize: 12.5,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            if (!_otpSent) ...[
              TextField(
                key: const Key('forgot_email_input'),
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: _fieldDecoration(
                  label: 'Email Address',
                  hint: 'you@example.com',
                  icon: Icons.mail_outline_rounded,
                ),
              ),
            ] else ...[
              if (_devOtp != null && _devOtp!.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.sage.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Dev / Offline OTP: $_devOtp',
                    style: const TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.sageDark,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ] else if (!_usingOfflineFallback) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.sage.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.mark_email_read_outlined,
                        size: 16,
                        color: AppColors.sageDark,
                      ),
                      SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Real OTP sent to your email inbox. Check Spam if not visible.',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.sageDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                key: const Key('forgot_otp_input'),
                controller: _otpCtrl,
                enabled: !isLocked,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 6,
                  color: AppColors.ink,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  labelText: '6-digit Email OTP',
                  hintText: '••••••',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide:
                        BorderSide(color: AppColors.sage.withValues(alpha: 0.3)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isLocked
                          ? 'Locked: ${_formatClock(_lockoutRemainingSeconds)}'
                          : (isExpired
                              ? 'OTP expired'
                              : 'Expires in ${_formatClock(_expiresRemainingSeconds)}'),
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: (isLocked || isExpired)
                            ? AppColors.coral
                            : AppColors.sageDark,
                      ),
                    ),
                  ),
                  Text(
                    '$_attemptsRemaining/$_defaultMaxAttempts attempts left',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color:
                          _attemptsRemaining <= 1 ? AppColors.coral : AppColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('forgot_new_password_input'),
                controller: _newPasswordCtrl,
                enabled: !isLocked,
                obscureText: _obscureNewPassword,
                decoration: _fieldDecoration(
                  label: 'New Password / PIN',
                  hint: 'Min 4 characters',
                  icon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    key: const Key('forgot_new_password_toggle'),
                    onPressed: () => setState(
                      () => _obscureNewPassword = !_obscureNewPassword,
                    ),
                    icon: Icon(
                      _obscureNewPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 17,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('forgot_confirm_password_input'),
                controller: _confirmPasswordCtrl,
                enabled: !isLocked,
                obscureText: _obscureConfirmPassword,
                decoration: _fieldDecoration(
                  label: 'Confirm Password / PIN',
                  hint: 'Re-enter new password',
                  icon: Icons.verified_user_outlined,
                  suffixIcon: IconButton(
                    key: const Key('forgot_confirm_password_toggle'),
                    onPressed: () => setState(
                      () => _obscureConfirmPassword = !_obscureConfirmPassword,
                    ),
                    icon: Icon(
                      _obscureConfirmPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 17,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.coral,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: (_isSendingOtp || _isResetting)
              ? null
              : () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        if (!_otpSent)
          FilledButton(
            key: const Key('forgot_send_otp_button'),
            onPressed: _isSendingOtp ? null : _sendOtp,
            style: FilledButton.styleFrom(backgroundColor: AppColors.sageDark),
            child: Text(_isSendingOtp ? 'Sending...' : 'Send OTP'),
          )
        else ...[
          TextButton(
            key: const Key('forgot_resend_otp_button'),
            onPressed: (isLocked || _isSendingOtp || _isResetting)
                ? null
                : _sendOtp,
            child: Text(_isSendingOtp ? 'Sending...' : 'Resend OTP'),
          ),
          FilledButton(
            key: const Key('forgot_reset_submit_button'),
            onPressed: (isLocked || _isResetting) ? null : _submitReset,
            style: FilledButton.styleFrom(backgroundColor: AppColors.sageDark),
            child: Text(_isResetting ? 'Updating...' : 'Reset Password'),
          ),
        ],
      ],
    );
  }
}
