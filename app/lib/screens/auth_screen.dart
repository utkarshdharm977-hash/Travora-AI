import 'package:flutter/material.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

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

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _isRegister = true;
  bool _obscurePassword = true;
  bool _whatsappAlertsEnabled = true;
  UserRole _selectedRole = UserRole.organizer;
  String? _authError;

  @override
  void initState() {
    super.initState();
    final seed = widget.initialUser;
    _nameCtrl = TextEditingController(text: seed?.name ?? '');
    _phoneCtrl = TextEditingController(
      text: seed != null && seed.whatsappPhone.length == 12 && seed.whatsappPhone.startsWith('91')
          ? seed.whatsappPhone.substring(2)
          : (seed?.whatsappPhone ?? ''),
    );
    _emailCtrl = TextEditingController(text: seed?.email ?? '');
    _selectedRole = seed?.role ?? UserRole.organizer;
    _whatsappAlertsEnabled = seed?.whatsappAlertsEnabled ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _fillDemoUser() {
    final demo = AppUser.demoDefault();
    setState(() {
      _authError = null;
      _nameCtrl.text = demo.name;
      _phoneCtrl.text = demo.whatsappPhone.substring(2);
      _emailCtrl.text = demo.email;
      _passwordCtrl.text = 'demo123';
      _selectedRole = demo.role;
      _whatsappAlertsEnabled = true;
    });
  }

  void _submit() {
    setState(() => _authError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final normalizedPhone = AppUser.normalizePhone(_phoneCtrl.text);
    final existing = AuthScreen._savedAccounts[normalizedPhone];

    if (_isRegister) {
      final user = AppUser(
        name: _nameCtrl.text.trim(),
        whatsappPhone: normalizedPhone,
        email: _emailCtrl.text.trim(),
        role: _selectedRole,
        whatsappAlertsEnabled: _whatsappAlertsEnabled,
      );
      AuthScreen._savedAccounts[normalizedPhone] = user;
      widget.onAuthenticated(user);
      return;
    }

    // Login mode: restore saved profile if found, or create session with entered phone.
    final resolvedName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : (existing?.name ?? 'Traveler');
    final user = (existing ??
            AppUser(
              name: resolvedName,
              whatsappPhone: normalizedPhone,
              email: _emailCtrl.text.trim(),
              role: _selectedRole,
            ))
        .copyWith(
      name: resolvedName,
      whatsappPhone: normalizedPhone,
      role: existing?.role ?? _selectedRole,
      whatsappAlertsEnabled: _whatsappAlertsEnabled,
    );
    AuthScreen._savedAccounts[normalizedPhone] = user;
    widget.onAuthenticated(user);
  }

  @override
  Widget build(BuildContext context) {
    return CleanBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SoftPillBadge(
                          label: 'Travora AI × n8n',
                          color: AppColors.sage,
                          icon: Icons.auto_awesome,
                        ),
                        TextButton.icon(
                          key: const Key('auth_demo_fill_button'),
                          onPressed: _fillDemoUser,
                          icon: const Icon(Icons.bolt_rounded, size: 16, color: AppColors.sage),
                          label: const Text(
                            'Demo Fill',
                            style: TextStyle(color: AppColors.sage, fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    RichText(
                      text: const TextSpan(
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 30,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                        children: [
                          TextSpan(text: 'Plan Smart,\nGet '),
                          TextSpan(
                            text: 'WhatsApp Briefs',
                            style: TextStyle(color: AppColors.sage),
                          ),
                          TextSpan(text: '\nInstantly.'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Register or login with your WhatsApp number — search any city like Goa and n8n sends your itinerary, scam alerts & error help automatically.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4),
                    ),
                    const SizedBox(height: 18),
                    CleanCard(
                      padding: const EdgeInsets.all(18),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppColors.bg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  _AuthModeTab(
                                    key: const Key('auth_tab_register'),
                                    label: 'Register',
                                    active: _isRegister,
                                    onTap: () => setState(() => _isRegister = true),
                                  ),
                                  _AuthModeTab(
                                    key: const Key('auth_tab_login'),
                                    label: 'Login',
                                    active: !_isRegister,
                                    onTap: () => setState(() => _isRegister = false),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (_isRegister) ...[
                              TextFormField(
                                key: const Key('auth_name_input'),
                                controller: _nameCtrl,
                                textCapitalization: TextCapitalization.words,
                                style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w600),
                                decoration: _inputDecoration(
                                  label: 'Full Name',
                                  hint: 'e.g. Utkarsh',
                                  icon: Icons.person_outline_rounded,
                                ),
                                validator: (v) {
                                  if (_isRegister && (v == null || v.trim().isEmpty)) {
                                    return 'Please enter your name';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextFormField(
                              key: const Key('auth_phone_input'),
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w600),
                              decoration: _inputDecoration(
                                label: 'WhatsApp Mobile Number',
                                hint: '10-digit number (e.g. 8087412366)',
                                icon: Icons.chat_bubble_outline_rounded,
                                prefixText: '+91 ',
                              ),
                              validator: (v) {
                                if (v == null || !AppUser.isValidWhatsAppPhone(v)) {
                                  return 'Enter a valid 10-digit WhatsApp number';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            if (_isRegister) ...[
                              TextFormField(
                                key: const Key('auth_email_input'),
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                style: const TextStyle(color: AppColors.ink, fontSize: 13.5),
                                decoration: _inputDecoration(
                                  label: 'Email (Optional)',
                                  hint: 'you@example.com',
                                  icon: Icons.mail_outline_rounded,
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextFormField(
                              key: const Key('auth_password_input'),
                              controller: _passwordCtrl,
                              obscureText: _obscurePassword,
                              style: const TextStyle(color: AppColors.ink, fontSize: 13.5),
                              decoration: _inputDecoration(
                                label: 'Password / PIN',
                                hint: 'Min 4 characters',
                                icon: Icons.lock_outline_rounded,
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                    size: 18,
                                    color: AppColors.muted,
                                  ),
                                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                ),
                              ),
                              validator: (v) {
                                if (v == null || v.trim().length < 4) {
                                  return 'Enter at least 4 characters';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Access Role (RBAC)',
                              style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: UserRole.values.map((role) {
                                final selected = _selectedRole == role;
                                return Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(right: role == UserRole.guest ? 0 : 8),
                                    child: InkWell(
                                      onTap: () => setState(() => _selectedRole = role),
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        decoration: BoxDecoration(
                                          color: selected ? AppColors.sage : AppColors.bg,
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(color: selected ? AppColors.sage : AppColors.border),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          role.label,
                                          style: TextStyle(
                                            color: selected ? Colors.white : AppColors.ink,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.sageSoft,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.notifications_active_outlined, color: AppColors.sage, size: 18),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Auto-send Search, Scam & Error updates to my WhatsApp',
                                      style: TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: _whatsappAlertsEnabled,
                                    activeTrackColor: AppColors.sage,
                                    onChanged: (v) => setState(() => _whatsappAlertsEnabled = v),
                                  ),
                                ],
                              ),
                            ),
                            if (_authError != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                _authError!,
                                style: const TextStyle(color: AppColors.coral, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: const Key('auth_submit_button'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.sage,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                                ),
                                icon: Icon(_isRegister ? Icons.person_add_alt_1_rounded : Icons.login_rounded, size: 18),
                                label: Text(
                                  _isRegister ? 'Register & Start Planning' : 'Login to Travora AI',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                onPressed: _submit,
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
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    String? prefixText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      prefixStyle: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700, fontSize: 13.5),
      labelStyle: const TextStyle(color: AppColors.muted, fontSize: 12.5),
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
      prefixIcon: Icon(icon, color: AppColors.sage, size: 19),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.sage, width: 1.5)),
    );
  }
}

class _AuthModeTab extends StatelessWidget {
  const _AuthModeTab({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.sage : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : AppColors.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
