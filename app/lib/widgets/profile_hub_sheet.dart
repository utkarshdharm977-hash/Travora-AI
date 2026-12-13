import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

/// Opens the flagship Travora Traveler Profile Hub modal sheet.
Future<void> showProfileHubSheet({
  required BuildContext context,
  required AppUser currentUser,
  required TripPlan trip,
  required UserRole role,
  required double totalSpent,
  required int bookingsCount,
  required int packedCount,
  required int totalPackingCount,
  required void Function(UserRole role) onRoleChange,
  required void Function(AppUser user) onUserUpdated,
  required void Function(int tabIndex, {int? subToolIndex}) onNavigateToTab,
  required VoidCallback onLogout,
  Future<void> Function()? onTriggerSos,
  Future<void> Function()? onTestN8nPing,
  Future<void> Function()? onTriggerAiCall,
  Future<Uint8List?> Function(ImageSource source)? photoPickerOverride,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ProfileHubSheet(
      currentUser: currentUser,
      trip: trip,
      role: role,
      totalSpent: totalSpent,
      bookingsCount: bookingsCount,
      packedCount: packedCount,
      totalPackingCount: totalPackingCount,
      onRoleChange: onRoleChange,
      onUserUpdated: onUserUpdated,
      onNavigateToTab: onNavigateToTab,
      onLogout: onLogout,
      onTriggerSos: onTriggerSos,
      onTestN8nPing: onTestN8nPing,
      onTriggerAiCall: onTriggerAiCall,
      photoPickerOverride: photoPickerOverride,
    ),
  );
}

class _ProfileHubSheet extends StatefulWidget {
  const _ProfileHubSheet({
    required this.currentUser,
    required this.trip,
    required this.role,
    required this.totalSpent,
    required this.bookingsCount,
    required this.packedCount,
    required this.totalPackingCount,
    required this.onRoleChange,
    required this.onUserUpdated,
    required this.onNavigateToTab,
    required this.onLogout,
    this.onTriggerSos,
    this.onTestN8nPing,
    this.onTriggerAiCall,
    this.photoPickerOverride,
  });

  final AppUser currentUser;
  final TripPlan trip;
  final UserRole role;
  final double totalSpent;
  final int bookingsCount;
  final int packedCount;
  final int totalPackingCount;
  final void Function(UserRole role) onRoleChange;
  final void Function(AppUser user) onUserUpdated;
  final void Function(int tabIndex, {int? subToolIndex}) onNavigateToTab;
  final VoidCallback onLogout;
  final Future<void> Function()? onTriggerSos;
  final Future<void> Function()? onTestN8nPing;
  final Future<void> Function()? onTriggerAiCall;
  final Future<Uint8List?> Function(ImageSource source)? photoPickerOverride;

  @override
  State<_ProfileHubSheet> createState() => _ProfileHubSheetState();
}

class _ProfileHubSheetState extends State<_ProfileHubSheet> {
  static const _travelStyles = [
    'Coastal & Adventure',
    'Slow Luxury',
    'Backpacker',
    'Spiritual & Heritage',
    'Foodie Explorer',
  ];

  static const _availableDnaTags = [
    'AI Planner',
    'Budget Smart',
    'Hidden Gems',
    'Photography',
    'Early Riser',
    'Heritage',
    'Vegetarian',
    'Solo-Friendly',
  ];

  static const _studioPresets = [
    (
      label: 'Sage Peak',
      c1: Color(0xFF2D4A33),
      c2: Color(0xFF69946F),
      icon: '⛰️',
    ),
    (
      label: 'Sunlit Dunes',
      c1: Color(0xFF9C4E1F),
      c2: Color(0xFFE09F3E),
      icon: '🌅',
    ),
    (
      label: 'Ocean Tide',
      c1: Color(0xFF1F4E5F),
      c2: Color(0xFF4F9DA6),
      icon: '🌊',
    ),
    (
      label: 'Royal Trail',
      c1: Color(0xFF4A3352),
      c2: Color(0xFF8C6299),
      icon: '🧭',
    ),
  ];

  late AppUser _user;
  int _sectionIndex = 0; // 0: Overview, 1: Pass & QR, 2: Safety & AI
  bool _isEditingProfile = false;
  bool _showUpiQr = true;
  bool _isPickingPhoto = false;
  bool _isTestingPing = false;
  bool _isSendingSos = false;
  String? _inlineNotice;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _sosNameCtrl;
  late final TextEditingController _sosPhoneCtrl;
  late String _editingStyle;

  final ImagePicker _picker = ImagePicker();
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    _user = widget.currentUser;
    _nameCtrl = TextEditingController(text: _user.name);
    _cityCtrl = TextEditingController(text: _user.homeCity);
    _emailCtrl = TextEditingController(text: _user.email);
    _bioCtrl = TextEditingController(text: _user.bio);
    _sosNameCtrl = TextEditingController(text: _user.emergencyContactName);
    _sosPhoneCtrl = TextEditingController(text: _user.emergencyContactPhone);
    _editingStyle = _travelStyles.contains(_user.travelStyle)
        ? _user.travelStyle
        : _travelStyles.first;
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _nameCtrl.dispose();
    _cityCtrl.dispose();
    _emailCtrl.dispose();
    _bioCtrl.dispose();
    _sosNameCtrl.dispose();
    _sosPhoneCtrl.dispose();
    super.dispose();
  }

  void _flashNotice(String text) {
    if (!mounted) return;
    _noticeTimer?.cancel();
    setState(() => _inlineNotice = text);
    _noticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _inlineNotice == text) {
        setState(() => _inlineNotice = null);
      }
    });
  }

  void _commitUserUpdate(AppUser updated, {String? notice}) {
    setState(() => _user = updated);
    widget.onUserUpdated(updated);
    if (notice != null) {
      _flashNotice(notice);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_isPickingPhoto) return;
    setState(() => _isPickingPhoto = true);
    try {
      Uint8List? bytes;
      if (widget.photoPickerOverride != null) {
        bytes = await widget.photoPickerOverride!(source);
      } else {
        final picked = await _picker.pickImage(
          source: source,
          maxWidth: 720,
          maxHeight: 720,
          imageQuality: 85,
        );
        if (picked != null) {
          bytes = await picked.readAsBytes();
        }
      }
      if (bytes != null && bytes.isNotEmpty && mounted) {
        _commitUserUpdate(
          _user.copyWith(avatarBytes: bytes),
          notice: 'Profile photo updated!',
        );
      }
    } catch (_) {
      _flashNotice('Could not open ${source == ImageSource.camera ? 'camera' : 'gallery'} on this device.');
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<void> _applyPresetAvatar(Color c1, Color c2, String badgeLabel) async {
    setState(() => _isPickingPhoto = true);
    try {
      final bytes = await _renderStudioAvatarPng(
        initial: (_user.name.isNotEmpty ? _user.name[0] : 'T').toUpperCase(),
        c1: c1,
        c2: c2,
      );
      if (bytes != null && mounted) {
        _commitUserUpdate(
          _user.copyWith(avatarBytes: bytes),
          notice: '$badgeLabel avatar applied!',
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<Uint8List?> _renderStudioAvatarPng({
    required String initial,
    required Color c1,
    required Color c2,
  }) async {
    const size = 256.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));

    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(size, size),
        [c1, c2],
      );
    canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), bgPaint);

    // Subtle botanical highlight rings
    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawCircle(const Offset(size * 0.78, size * 0.24), 56, ringPaint);
    canvas.drawCircle(const Offset(size * 0.2, size * 0.84), 40, ringPaint);

    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.center,
        fontSize: 112,
        fontWeight: FontWeight.w800,
      ),
    )
      ..pushStyle(ui.TextStyle(color: Colors.white))
      ..addText(initial);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: size));
    canvas.drawParagraph(paragraph, Offset(0, (size - paragraph.height) / 2));

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  void _openPhotoStudio() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (studioCtx) {
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(studioCtx).size.height * 0.85),
          padding: EdgeInsets.fromLTRB(
            22,
            14,
            22,
            MediaQuery.of(studioCtx).padding.bottom + 20,
          ),
          decoration: const BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Profile Photo Studio',
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'serif',
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Upload your photo from gallery or camera, or pick a curated travel emblem.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _PhotoActionTile(
                      key: const Key('photo_pick_gallery_button'),
                      icon: Icons.photo_library_outlined,
                      title: 'Gallery',
                      subtitle: 'Choose photo',
                      onTap: () {
                        Navigator.pop(studioCtx);
                        unawaited(_pickPhoto(ImageSource.gallery));
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PhotoActionTile(
                      key: const Key('photo_pick_camera_button'),
                      icon: Icons.photo_camera_outlined,
                      title: 'Camera',
                      subtitle: 'Take selfie',
                      onTap: () {
                        Navigator.pop(studioCtx);
                        unawaited(_pickPhoto(ImageSource.camera));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Quick Studio Avatars',
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: _studioPresets.map((preset) {
                  return InkWell(
                    onTap: () {
                      Navigator.pop(studioCtx);
                      unawaited(_applyPresetAvatar(preset.c1, preset.c2, preset.label));
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [preset.c1, preset.c2],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: preset.c1.withValues(alpha: 0.25),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            (_user.name.isNotEmpty ? _user.name[0] : 'T').toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          preset.label,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              if (_user.avatarBytes != null) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    key: const Key('photo_remove_button'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.coral,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                        side: BorderSide(color: AppColors.coral.withValues(alpha: 0.25)),
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text(
                      'Remove Current Photo',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () {
                      Navigator.pop(studioCtx);
                      _commitUserUpdate(
                        _user.copyWith(clearAvatar: true),
                        notice: 'Profile photo removed.',
                      );
                    },
                  ),
                ),
              ],
            ],
            ),
          ),
        );
      },
    );
  }

  void _saveInlineProfile() {
    final trimmedName = _nameCtrl.text.trim();
    if (trimmedName.isEmpty) {
      _flashNotice('Name cannot be empty.');
      return;
    }
    _commitUserUpdate(
      _user.copyWith(
        name: trimmedName,
        homeCity: _cityCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        travelStyle: _editingStyle,
        bio: _bioCtrl.text.trim(),
      ),
      notice: 'Traveler profile updated!',
    );
    setState(() => _isEditingProfile = false);
  }

  void _saveSosContact() {
    _commitUserUpdate(
      _user.copyWith(
        emergencyContactName: _sosNameCtrl.text.trim(),
        emergencyContactPhone: _sosPhoneCtrl.text.trim(),
      ),
      notice: 'Emergency SOS guardian saved.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final primaryUser = _user.name.isNotEmpty ? _user.name : 'Traveler';
    final upiHandle = _user.upiHandle;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
        color: AppColors.bg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
              decoration: const BoxDecoration(
                color: AppColors.bg,
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text(
                        'Traveler Hub',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'serif',
                        ),
                      ),
                      const Spacer(),
                      if (widget.onTriggerAiCall != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilledButton.icon(
                            key: const Key('profile_header_ai_call_button'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.sage,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            icon: const Icon(Icons.call_rounded, size: 14),
                            label: const Text(
                              'AI Call',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                            onPressed: () {
                              Navigator.pop(context);
                              unawaited(widget.onTriggerAiCall!());
                            },
                          ),
                        ),
                      IconButton(
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, color: AppColors.muted, size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  18,
                  12,
                  18,
                  (bottomInset > 0 ? bottomInset : bottomPad) + 18,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeroIdentityCard(primaryUser, upiHandle),
                    if (_inlineNotice != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.sageSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.sage.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, color: AppColors.sage, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _inlineNotice!,
                                style: const TextStyle(
                                  color: AppColors.sageDark,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      child: _isEditingProfile ? _buildInlineEditor() : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 12),
                    _buildTelemetryStrip(),
                    const SizedBox(height: 14),
                    _buildSectionSwitcher(),
                    const SizedBox(height: 14),
                    if (_sectionIndex == 0)
                      _buildOverviewSection(primaryUser)
                    else if (_sectionIndex == 1)
                      _buildTravelPassSection(primaryUser, upiHandle)
                    else
                      _buildSafetyAndAiSection(),
                    const SizedBox(height: 16),
                    _buildLogoutBar(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroIdentityCard(String primaryUser, String upiHandle) {
    final readiness = _user.profileCompletionScore;
    const statusColor = AppColors.sage;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF233928),
                  Color(0xFF3E6144),
                  Color(0xFF567D5C),
                ],
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.verified_rounded, color: Color(0xFFBBE3BE), size: 12),
                          const SizedBox(width: 5),
                          Text(
                            'TRAVORA PASS · $readiness% READY',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      key: const Key('profile_edit_toggle_button'),
                      onTap: () => setState(() => _isEditingProfile = !_isEditingProfile),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _isEditingProfile
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isEditingProfile ? Icons.close_rounded : Icons.edit_outlined,
                              size: 13,
                              color: _isEditingProfile ? AppColors.sageDark : Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _isEditingProfile ? 'Close' : 'Edit',
                              style: TextStyle(
                                color: _isEditingProfile ? AppColors.sageDark : Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    GestureDetector(
                      onTap: _openPhotoStudio,
                      child: Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 4, bottom: 4),
                            child: Container(
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  width: 2,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 32,
                                backgroundColor: AppColors.sageDark,
                                backgroundImage: _user.avatarBytes != null
                                    ? MemoryImage(_user.avatarBytes!)
                                    : null,
                                child: _user.avatarBytes == null
                                    ? Text(
                                        primaryUser[0].toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 25,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 2,
                            top: 2,
                            child: Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Tooltip(
                              message: 'Upload / Change Photo',
                              child: InkWell(
                                key: const Key('profile_photo_edit_button'),
                                onTap: _openPhotoStudio,
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.18),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                  child: _isPickingPhoto
                                      ? const Padding(
                                          padding: EdgeInsets.all(6),
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppColors.sage,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.camera_alt_rounded,
                                          size: 14,
                                          color: AppColors.sageDark,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            primaryUser,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'serif',
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Travora ID · $upiHandle',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.86),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (_user.homeCity.trim().isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.location_on_outlined, color: Colors.white, size: 11),
                                      const SizedBox(width: 3),
                                      Text(
                                        _user.homeCity,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Icon(Icons.auto_awesome_outlined, size: 15, color: AppColors.sage),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _user.bio.trim().isNotEmpty
                        ? _user.bio
                        : '${_user.travelStyle} · Tap camera icon to add your photo',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _openPhotoStudio,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.sageSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _user.avatarBytes == null ? '+ Add Photo' : 'Change Photo',
                      style: const TextStyle(
                        color: AppColors.sageDark,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInlineEditor() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: CleanCard(
        padding: const EdgeInsets.all(14),
        borderRadius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Customize Traveler Profile',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _CompactField(
                    controller: _nameCtrl,
                    label: 'Display Name',
                    icon: Icons.person_outline_rounded,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _CompactField(
                    controller: _cityCtrl,
                    label: 'Home City',
                    icon: Icons.home_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _CompactField(
              controller: _emailCtrl,
              label: 'Email',
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 8),
            _CompactField(
              controller: _bioCtrl,
              label: 'Travel Bio / Vibe',
              icon: Icons.edit_note_rounded,
            ),
            const SizedBox(height: 10),
            const Text(
              'Travel Style',
              style: TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _travelStyles.map((style) {
                final selected = _editingStyle == style;
                return ChoiceChip(
                  label: Text(style),
                  selected: selected,
                  onSelected: (_) => setState(() => _editingStyle = style),
                  selectedColor: AppColors.sage,
                  backgroundColor: AppColors.bg,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppColors.ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(color: selected ? AppColors.sage : AppColors.border),
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('profile_save_details_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.sage,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text('Save Profile Changes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                onPressed: _saveInlineProfile,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTelemetryStrip() {
    final trip = widget.trip;
    final budgetRatio = trip.totalBudget > 0
        ? (widget.totalSpent / trip.totalBudget).clamp(0.0, 1.0)
        : 0.0;
    final budgetPct = (budgetRatio * 100).round();
    final packPct = widget.totalPackingCount > 0
        ? ((widget.packedCount / widget.totalPackingCount) * 100).round()
        : 0;

    return Row(
      children: [
        Expanded(
          child: _MetricTile(
            label: 'Active Trip',
            value: '${trip.days}D · ${trip.activities.length} Stops',
            sub: trip.destination.split(',').first,
            icon: Icons.explore_outlined,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricTile(
            label: 'Budget Used',
            value: '$budgetPct%',
            sub: '₹${widget.totalSpent.round()} spent',
            icon: Icons.pie_chart_outline_rounded,
            accent: budgetPct > 90 ? AppColors.coral : AppColors.sage,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricTile(
            label: 'Pack & Docs',
            value: '$packPct%',
            sub: '${widget.bookingsCount} in wallet',
            icon: Icons.luggage_outlined,
          ),
        ),
      ],
    );
  }

  Widget _buildSectionSwitcher() {
    const items = [
      (label: 'Overview', icon: Icons.dashboard_outlined),
      (label: 'Pass & QR', icon: Icons.qr_code_2_rounded),
      (label: 'Safety & AI', icon: Icons.shield_outlined),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: List.generate(items.length, (idx) {
          final selected = _sectionIndex == idx;
          final item = items[idx];
          return Expanded(
            child: InkWell(
              key: Key('profile_tab_$idx'),
              onTap: () => setState(() => _sectionIndex = idx),
              borderRadius: BorderRadius.circular(999),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? AppColors.sage : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      item.icon,
                      size: 14,
                      color: selected ? Colors.white : AppColors.muted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      item.label,
                      style: TextStyle(
                        color: selected ? Colors.white : AppColors.ink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildOverviewSection(String primaryUser) {
    final trip = widget.trip;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CleanCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    trip.destination,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '₹${trip.totalBudget.toStringAsFixed(0)}',
                    style: const TextStyle(
                      color: AppColors.sage,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${trip.days} Days · ${trip.vibe} · ${trip.weatherStatus}',
                style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: trip.members.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final member = entry.value;
                  final displayMember = idx == 0 ? '$primaryUser (You)' : member;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 9,
                          backgroundColor: idx == 0 ? AppColors.sage : const Color(0xFF7B9B7E),
                          backgroundImage: (idx == 0 && _user.avatarBytes != null)
                              ? MemoryImage(_user.avatarBytes!)
                              : null,
                          child: (idx == 0 && _user.avatarBytes != null)
                              ? null
                              : Text(
                                  (idx == 0 ? primaryUser : member)[0].toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          displayMember,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.sageSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.sage.withValues(alpha: 0.16)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.sage, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'WhatsApp: ${_user.formattedPhone}',
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          'Receives search briefs, scam & error alerts via n8n',
                          style: TextStyle(color: AppColors.muted, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _user.whatsappAlertsEnabled,
                    activeTrackColor: AppColors.sage,
                    onChanged: (v) {
                      _commitUserUpdate(
                        _user.copyWith(whatsappAlertsEnabled: v),
                        notice: v ? 'WhatsApp alerts active.' : 'WhatsApp alerts paused.',
                      );
                    },
                  ),
                ],
              ),
              if (widget.onTestN8nPing != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.bolt_rounded, color: AppColors.sageDark, size: 14),
                    const SizedBox(width: 4),
                    const Expanded(
                      child: Text(
                        'Verify live n8n WhatsApp pipeline',
                        style: TextStyle(color: AppColors.sageDark, fontSize: 10.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.sageDark,
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      onPressed: _isTestingPing
                          ? null
                          : () async {
                              setState(() => _isTestingPing = true);
                              await widget.onTestN8nPing!();
                              if (mounted) {
                                setState(() => _isTestingPing = false);
                                _flashNotice('n8n live check triggered!');
                              }
                            },
                      child: Text(
                        _isTestingPing ? 'Pinging...' : 'Test Ping',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (widget.onTriggerAiCall != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF28432D), Color(0xFF3E6846)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.phone_in_talk_rounded, color: Colors.white, size: 19),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'AI Voice Concierge (Ananya)',
                        style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'SIM first (${_user.formattedPhone}) -> Free Internet Call fallback',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('profile_overview_ai_call_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.sageDark,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    unawaited(widget.onTriggerAiCall!());
                  },
                  child: const Text('Call Now', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.card,
                  foregroundColor: AppColors.ink,
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.confirmation_number_outlined, size: 16),
                label: const Text('Bookings', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onNavigateToTab(2);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.card,
                  foregroundColor: AppColors.ink,
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 16),
                label: const Text('Split & UPI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onNavigateToTab(3, subToolIndex: 0);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.sage,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('AI Hub', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onNavigateToTab(3, subToolIndex: 2);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTravelPassSection(String primaryUser, String upiHandle) {
    final upiPayload =
        'upi://pay?pa=$upiHandle&pn=${Uri.encodeComponent(primaryUser)}&cu=INR&tn=${Uri.encodeComponent('Travora Trip Split')}';
    final passPayload =
        'TRAVORA_PASS|NAME:$primaryUser|ID:$upiHandle|TRIP:${widget.trip.destination}|PHONE:${_user.whatsappPhone}';

    return CleanCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 22,
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_scanner_rounded, color: AppColors.sage, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Smart Traveler QR & UPI',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MiniModePill(
                      label: 'UPI Pay',
                      active: _showUpiQr,
                      onTap: () => setState(() => _showUpiQr = true),
                    ),
                    _MiniModePill(
                      label: 'Squad ID',
                      active: !_showUpiQr,
                      onTap: () => setState(() => _showUpiQr = false),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                QrImageView(
                  data: _showUpiQr ? upiPayload : passPayload,
                  version: QrVersions.auto,
                  size: 148,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: AppColors.ink,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _showUpiQr
                      ? 'Scan with any UPI app to pay $primaryUser'
                      : 'Scan to sync $primaryUser into another Travora squad',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Verified UPI / Travora Handle',
                        style: TextStyle(color: AppColors.muted, fontSize: 10.5),
                      ),
                      Text(
                        upiHandle,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.sageDark,
                    side: const BorderSide(color: AppColors.border),
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: const Text('Copy', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: upiHandle));
                    _flashNotice('Copied $upiHandle to clipboard!');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSafetyAndAiSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CleanCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.sos_rounded, color: AppColors.coral, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Emergency SOS Guardian',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (widget.onTriggerSos != null)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.coral,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      icon: const Icon(Icons.radar_rounded, size: 14),
                      label: Text(
                        _isSendingSos ? 'Sending...' : 'SOS Ping',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                      onPressed: _isSendingSos
                          ? null
                          : () async {
                              setState(() => _isSendingSos = true);
                              await widget.onTriggerSos!();
                              if (mounted) {
                                setState(() => _isSendingSos = false);
                                _flashNotice('SOS Safe Check-In dispatched via n8n!');
                              }
                            },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _CompactField(
                      controller: _sosNameCtrl,
                      label: 'Guardian Name',
                      icon: Icons.person_pin_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CompactField(
                      controller: _sosPhoneCtrl,
                      label: 'Guardian Phone',
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.sageDark,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    backgroundColor: AppColors.sageSoft,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.save_outlined, size: 15),
                  label: const Text('Save Guardian', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  onPressed: _saveSosContact,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CleanCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI Travel DNA & Guardrails',
                style: TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Tailors itinerary recommendations, food stops & alert sensitivity.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _availableDnaTags.map((tag) {
                  final active = _user.travelTags.contains(tag);
                  return FilterChip(
                    label: Text(tag),
                    selected: active,
                    onSelected: (selected) {
                      final next = List<String>.from(_user.travelTags);
                      if (selected && !next.contains(tag)) {
                        next.add(tag);
                      } else if (!selected) {
                        next.remove(tag);
                      }
                      _commitUserUpdate(_user.copyWith(travelTags: next));
                    },
                    selectedColor: AppColors.sageSoft,
                    checkmarkColor: AppColors.sageDark,
                    backgroundColor: AppColors.bg,
                    labelStyle: TextStyle(
                      color: active ? AppColors.sageDark : AppColors.ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(color: active ? AppColors.sage : AppColors.border),
                    visualDensity: VisualDensity.compact,
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              _GuardrailSwitchRow(
                icon: Icons.thunderstorm_outlined,
                title: 'Storm Shield Auto-Replan',
                subtitle: 'Auto-swap outdoor activities when rain risk > 70%',
                value: _user.stormShieldAlerts,
                onChanged: (v) => _commitUserUpdate(
                  _user.copyWith(stormShieldAlerts: v),
                  notice: v ? 'Storm Shield alerts enabled.' : 'Storm Shield alerts muted.',
                ),
              ),
              const Divider(height: 14, color: AppColors.border),
              _GuardrailSwitchRow(
                icon: Icons.gpp_good_outlined,
                title: 'Scam Radar Warnings',
                subtitle: 'Flag tourist traps & inflated fares in real time',
                value: _user.scamRadarAlerts,
                onChanged: (v) => _commitUserUpdate(
                  _user.copyWith(scamRadarAlerts: v),
                  notice: v ? 'Scam Radar enabled.' : 'Scam Radar muted.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLogoutBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.coral.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.coral.withValues(alpha: 0.28)),
      ),
      child: InkWell(
        key: const Key('logout_switch_user_button'),
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.pop(context);
          widget.onLogout();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.coral.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.logout_rounded, color: AppColors.coral, size: 18),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Log Out',
                      style: TextStyle(
                        color: AppColors.coral,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Switch user or sign in with another mobile number',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.coral, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoActionTile extends StatelessWidget {
  const _PhotoActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.sageSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.sageDark, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    this.accent = AppColors.sage,
  });

  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return CleanCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      borderRadius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.ink,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _CompactField extends StatelessWidget {
  const _CompactField({
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
        prefixIcon: Icon(icon, size: 16, color: AppColors.sage),
        isDense: true,
        filled: true,
        fillColor: AppColors.bg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.sage, width: 1.3),
        ),
      ),
    );
  }
}

class _MiniModePill extends StatelessWidget {
  const _MiniModePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AppColors.sage : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : AppColors.muted,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _GuardrailSwitchRow extends StatelessWidget {
  const _GuardrailSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.sage, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              Text(
                subtitle,
                style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
              ),
            ],
          ),
        ),
        Switch.adaptive(
          value: value,
          activeTrackColor: AppColors.sage,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
