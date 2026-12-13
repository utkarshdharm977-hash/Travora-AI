import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';
import 'package:tripcraft_ai/services/group_trip_sync_service.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> showGroupSyncSheet({
  required BuildContext context,
  required AppUser currentUser,
  required TripPlan trip,
  required List<TripBooking> bookings,
  required List<TripExpense> expenses,
  required List<PackingItem> packingItems,
  String? connectedLeaderName,
  required void Function(GroupTripSyncPayload payload) onApplySyncedPayload,
  Future<bool> Function()? onRefreshFromBackend,
  VoidCallback? onOpenSplitTab,
  VoidCallback? onOpenBookingsTab,
  int initialTab = 0,
  http.Client? httpClient,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _GroupSyncSheet(
      currentUser: currentUser,
      trip: trip,
      bookings: bookings,
      expenses: expenses,
      packingItems: packingItems,
      connectedLeaderName: connectedLeaderName,
      onApplySyncedPayload: onApplySyncedPayload,
      onRefreshFromBackend: onRefreshFromBackend,
      onOpenSplitTab: onOpenSplitTab,
      onOpenBookingsTab: onOpenBookingsTab,
      initialTab: initialTab,
      httpClient: httpClient,
    ),
  );
}

class _GroupSyncSheet extends StatefulWidget {
  const _GroupSyncSheet({
    required this.currentUser,
    required this.trip,
    required this.bookings,
    required this.expenses,
    required this.packingItems,
    this.connectedLeaderName,
    required this.onApplySyncedPayload,
    this.onRefreshFromBackend,
    this.onOpenSplitTab,
    this.onOpenBookingsTab,
    this.initialTab = 0,
    this.httpClient,
  });

  final AppUser currentUser;
  final TripPlan trip;
  final List<TripBooking> bookings;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final String? connectedLeaderName;
  final void Function(GroupTripSyncPayload payload) onApplySyncedPayload;
  final Future<bool> Function()? onRefreshFromBackend;
  final VoidCallback? onOpenSplitTab;
  final VoidCallback? onOpenBookingsTab;
  final int initialTab;
  final http.Client? httpClient;

  @override
  State<_GroupSyncSheet> createState() => _GroupSyncSheetState();
}

class _GroupSyncSheetState extends State<_GroupSyncSheet> {
  late int _activeTab; // 0: Leader QR, 1: Scan & Join
  final TextEditingController _codeCtrl = TextEditingController();
  bool _showCamera = false;
  bool _isJoining = false;
  bool _isRefreshing = false;
  String? _statusMessage;
  bool _handledCameraDetection = false;
  MobileScannerController? _scannerController;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 1);
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  void _toggleCamera(bool open) {
    if (open && _scannerController == null) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
    setState(() {
      _showCamera = open;
      _handledCameraDetection = false;
    });
  }

  Future<void> _copyText(String value, String toast) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(toast)));
  }

  Future<void> _shareOnWhatsapp(String message) async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}');
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await _copyText(message, 'Invite copied! Paste in WhatsApp group.');
      }
    } catch (_) {
      await _copyText(message, 'Invite copied! Paste in WhatsApp group.');
    }
  }

  Future<void> _connectWithRawInput(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      setState(() => _statusMessage = 'Scan leader QR or enter join code first.');
      return;
    }

    setState(() {
      _isJoining = true;
      _statusMessage = null;
    });

    try {
      final decodedLocal = GroupTripSyncService.decodeInvitePayload(trimmed);

      if (decodedLocal != null) {
        GroupTripSyncPayload finalPayload = _withCurrentMember(decodedLocal);

        if (BackendApiService.isConfigured) {
          final backendResult = await BackendApiService.joinTripByQr(
            tripId: decodedLocal.trip.id,
            joinCode: decodedLocal.joinCode,
            memberName: widget.currentUser.name,
            client: widget.httpClient,
          );
          if (backendResult != null) {
            finalPayload = GroupTripSyncPayload(
              trip: backendResult.trip,
              bookings: backendResult.bookings,
              expenses: backendResult.expenses,
              packingItems: backendResult.packingItems,
              leaderName: decodedLocal.leaderName,
              leaderPhone: decodedLocal.leaderPhone,
              joinCode: backendResult.joinCode.isNotEmpty
                  ? backendResult.joinCode
                  : decodedLocal.joinCode,
              syncedAt: DateTime.now(),
            );
          }
        }

        widget.onApplySyncedPayload(finalPayload);
        if (!mounted) return;
        Navigator.pop(context);
        return;
      }

      if (GroupTripSyncService.isJoinCodeOnly(trimmed)) {
        if (!BackendApiService.isConfigured) {
          setState(() {
            _statusMessage =
                'Short Join Code needs live backend server. Stand near leader & scan their QR code (offline QR works without internet/server)!';
          });
          return;
        }
        final backendResult = await BackendApiService.joinTripByQr(
          joinCode: trimmed.toUpperCase(),
          memberName: widget.currentUser.name,
          client: widget.httpClient,
        );
        if (backendResult == null) {
          setState(() {
            _statusMessage = 'No active trip found for code "$trimmed". Check code or scan QR.';
          });
          return;
        }
        final leader = backendResult.trip.members.isNotEmpty
            ? backendResult.trip.members.first
            : 'Leader';
        final payload = GroupTripSyncPayload(
          trip: backendResult.trip,
          bookings: backendResult.bookings,
          expenses: backendResult.expenses,
          packingItems: backendResult.packingItems,
          leaderName: leader,
          leaderPhone: '',
          joinCode: backendResult.joinCode,
          syncedAt: DateTime.now(),
        );
        widget.onApplySyncedPayload(payload);
        if (!mounted) return;
        Navigator.pop(context);
        return;
      }

      setState(() {
        _statusMessage = 'Invalid QR / Join Code. Scan a valid Travora Group QR.';
      });
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  GroupTripSyncPayload _withCurrentMember(GroupTripSyncPayload payload) {
    final myName = widget.currentUser.name.trim();
    if (myName.isEmpty) return payload;
    final alreadyIn = payload.trip.members.any(
      (m) => m.trim().toLowerCase() == myName.toLowerCase(),
    );
    if (alreadyIn) return payload;
    return GroupTripSyncPayload(
      trip: payload.trip.copyWith(members: [...payload.trip.members, myName]),
      bookings: payload.bookings,
      expenses: payload.expenses,
      packingItems: payload.packingItems,
      leaderName: payload.leaderName,
      leaderPhone: payload.leaderPhone,
      joinCode: payload.joinCode,
      syncedAt: payload.syncedAt,
    );
  }

  Future<void> _handleRefreshSync() async {
    if (widget.onRefreshFromBackend == null || _isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      final ok = await widget.onRefreshFromBackend!.call();
      if (!mounted) return;
      setState(() {
        _statusMessage = ok
            ? 'Synced latest bookings & expenses from group!'
            : 'Offline mode active — use QR scan to sync latest snapshot.';
      });
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final leaderName = widget.connectedLeaderName ??
        (widget.trip.members.isNotEmpty ? widget.trip.members.first : widget.currentUser.name);
    final joinCode = GroupTripSyncService.computeJoinCode(widget.trip.id);
    final qrPayload = GroupTripSyncService.encodeInvitePayload(
      trip: widget.trip,
      bookings: widget.bookings,
      expenses: widget.expenses,
      packingItems: widget.packingItems,
      leaderName: leaderName,
      leaderPhone: widget.currentUser.whatsappPhone,
    );
    final memberStats = SettlementEngine.computeMemberStats(
      members: widget.trip.members,
      expenses: widget.expenses,
    );
    final maxPaid = memberStats.fold<double>(
      1,
      (prev, s) => s.paidTotal > prev ? s.paidTotal : prev,
    );
    final totalSpent = memberStats.fold<double>(0, (sum, s) => sum + s.paidTotal);

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.56,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          controller: scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.sageSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.qr_code_2_rounded, color: AppColors.sage, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Group Trip QR & Sync',
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Leader: $leaderName · ${widget.trip.members.length} members · ${widget.trip.destination}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onRefreshFromBackend != null)
                    IconButton(
                      tooltip: 'Sync latest',
                      onPressed: _isRefreshing ? null : _handleRefreshSync,
                      icon: _isRefreshing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.sage),
                            )
                          : const Icon(Icons.sync_rounded, color: AppColors.sage),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    _SyncTabButton(
                      icon: Icons.qr_code_2_rounded,
                      label: 'Leader QR',
                      active: _activeTab == 0,
                      onTap: () {
                        _toggleCamera(false);
                        setState(() => _activeTab = 0);
                      },
                    ),
                    _SyncTabButton(
                      icon: Icons.qr_code_scanner_rounded,
                      label: 'Scan & Join',
                      active: _activeTab == 1,
                      onTap: () => setState(() => _activeTab = 1),
                    ),
                  ],
                ),
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.amber.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    _statusMessage!,
                    style: const TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (_activeTab == 0) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.sage.withValues(alpha: 0.28)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          SoftPillBadge(
                            icon: Icons.workspace_premium_outlined,
                            label: 'Leader: $leaderName',
                            color: AppColors.sageDark,
                            backgroundColor: Colors.white,
                          ),
                          GestureDetector(
                            onTap: () => _copyText(joinCode, 'Join code $joinCode copied!'),
                            child: SoftPillBadge(
                              icon: Icons.copy_rounded,
                              label: joinCode,
                              color: AppColors.ink,
                              backgroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: QrImageView(
                          data: qrPayload,
                          version: QrVersions.auto,
                          errorCorrectionLevel: QrErrorCorrectLevel.L,
                          size: 196,
                          backgroundColor: Colors.white,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: AppColors.ink,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Friends scan this QR to sync destination, bookings & expense split!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _copyText(
                                qrPayload,
                                'QR sync payload copied! Send to friend to paste.',
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.ink,
                                backgroundColor: Colors.white,
                                side: const BorderSide(color: AppColors.border),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.copy_all_rounded, size: 15, color: AppColors.sage),
                              label: const Text(
                                'Copy Sync Code',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () {
                                final msg = GroupTripSyncService.buildShareInviteMessage(
                                  trip: widget.trip,
                                  bookings: widget.bookings,
                                  expenses: widget.expenses,
                                  leaderName: leaderName,
                                );
                                unawaited(_shareOnWhatsapp(msg));
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.sage,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.share_rounded, size: 15),
                              label: const Text(
                                'Share Invite',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else ...[
                if (_showCamera && _scannerController != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: SizedBox(
                      height: 230,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          MobileScanner(
                            controller: _scannerController!,
                            onDetect: (capture) {
                              if (_handledCameraDetection) return;
                              final code = capture.barcodes
                                  .map((b) => b.rawValue)
                                  .whereType<String>()
                                  .firstWhere((v) => v.trim().isNotEmpty, orElse: () => '');
                              if (code.isNotEmpty) {
                                _handledCameraDetection = true;
                                unawaited(_connectWithRawInput(code));
                              }
                            },
                            errorBuilder: (ctx, err) => Container(
                              color: AppColors.ink,
                              padding: const EdgeInsets.all(18),
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.videocam_off_outlined, color: Colors.white70, size: 32),
                                  SizedBox(height: 8),
                                  Text(
                                    'Camera unavailable — paste Join Code or QR text below',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: CircleAvatar(
                              backgroundColor: Colors.black54,
                              child: IconButton(
                                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                                onPressed: () => _toggleCamera(false),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.sageSoft,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.sage.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.qr_code_scanner_rounded, color: AppColors.sage, size: 42),
                        const SizedBox(height: 8),
                        const Text(
                          'Scan Leader QR to Connect',
                          style: TextStyle(color: AppColors.ink, fontSize: 14.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Instantly sync destination, bookings & kisne kitne paise diye in your app.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _toggleCamera(true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.sage,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.camera_alt_outlined, size: 18),
                            label: const Text(
                              'Open Camera Scanner',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Or Enter Join Code / Paste Leader Sync Code',
                  style: TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codeCtrl,
                        style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: 'e.g. TRV-XXXXXX or TRAVORA_GRP1:...',
                          hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                          filled: true,
                          fillColor: AppColors.bg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(13),
                            borderSide: const BorderSide(color: AppColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(13),
                            borderSide: const BorderSide(color: AppColors.border),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isJoining ? null : () => _connectWithRawInput(_codeCtrl.text),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ink,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      child: Text(
                        _isJoining ? '...' : 'Connect',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              // Own Value-Add: Live "Kisne Kitne Paise Diye" Leaderboard + Synced Bookings Summary
              CleanCard(
                padding: const EdgeInsets.all(14),
                borderRadius: 18,
                backgroundColor: AppColors.bg,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Who Paid How Much (Live Split)',
                          style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '₹${totalSpent.toStringAsFixed(0)} total',
                          style: const TextStyle(color: AppColors.sageDark, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...memberStats.map((stat) {
                      final isLeader = stat.name.toLowerCase() == leaderName.toLowerCase();
                      final ratio = maxPaid > 0 ? (stat.paidTotal / maxPaid).clamp(0.0, 1.0) : 0.0;
                      final netPositive = stat.netBalance >= 0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  stat.name,
                                  style: const TextStyle(
                                    color: AppColors.ink,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (isLeader) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppColors.sageSoft,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Leader',
                                      style: TextStyle(
                                        color: AppColors.sageDark,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                                const Spacer(),
                                Text(
                                  'Paid ₹${stat.paidTotal.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    color: AppColors.ink,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '(${netPositive ? '+' : '-'}₹${stat.netBalance.abs().toStringAsFixed(0)})',
                                  style: TextStyle(
                                    color: netPositive ? AppColors.emerald : AppColors.coral,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                backgroundColor: Colors.white,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  isLeader ? AppColors.sage : const Color(0xFF7B987F),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (widget.onOpenBookingsTab != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                widget.onOpenBookingsTab!.call();
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.ink,
                                backgroundColor: Colors.white,
                                side: const BorderSide(color: AppColors.border),
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                              ),
                              icon: const Icon(Icons.confirmation_number_outlined, size: 15, color: AppColors.sage),
                              label: Text(
                                'Bookings (${widget.bookings.length})',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        if (widget.onOpenBookingsTab != null && widget.onOpenSplitTab != null)
                          const SizedBox(width: 8),
                        if (widget.onOpenSplitTab != null)
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                widget.onOpenSplitTab!.call();
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.sage,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                              ),
                              icon: const Icon(Icons.account_balance_wallet_outlined, size: 15),
                              label: const Text(
                                'Split & Settle',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncTabButton extends StatelessWidget {
  const _SyncTabButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.sage : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: active ? Colors.white : AppColors.muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : AppColors.ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
