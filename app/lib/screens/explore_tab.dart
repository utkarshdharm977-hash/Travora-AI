import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/ai_assistant_service.dart';
import 'package:tripcraft_ai/services/group_trip_sync_service.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/trip_alarm_service.dart';
import 'package:tripcraft_ai/widgets/animated_hero_headline.dart';
import 'package:tripcraft_ai/widgets/animated_mountain_hero.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:tripcraft_ai/widgets/group_sync_sheet.dart';
import 'package:tripcraft_ai/widgets/packing_quick_sheet.dart';
import 'package:tripcraft_ai/widgets/profile_hub_sheet.dart';
import 'package:tripcraft_ai/widgets/trip_alarm_sheet.dart';
import 'package:tripcraft_ai/widgets/trip_planner_sheet.dart';

class ExploreTab extends StatefulWidget {
  const ExploreTab({
    super.key,
    required this.currentUser,
    required this.trip,
    required this.role,
    required this.onSelectDestinationPreset,
    required this.onGenerateNewTrip,
    required this.onNavigateToTab,
    required this.onRoleChange,
    required this.onUserUpdated,
    required this.onLogout,
    this.onAskQuery,
    this.onAskUniversalAi,
    this.totalSpent = 0,
    this.bookingsCount = 0,
    this.packedCount = 0,
    this.totalPackingCount = 0,
    this.packingItems = const [],
    this.onTogglePacking,
    this.onAddPacking,
    this.alarmService,
    this.bookings = const [],
    this.expenses = const [],
    this.connectedLeaderName,
    this.onApplySyncedPayload,
    this.onRefreshGroupSync,
    this.httpClient,
    this.onTriggerSos,
    this.onTestN8nPing,
    this.onTriggerAiCall,
    this.photoPickerOverride,
  });

  final AppUser currentUser;
  final TripPlan trip;
  final UserRole role;
  final void Function(String destination) onSelectDestinationPreset;
  final void Function({
    required String destination,
    required int days,
    required double budget,
    required String vibe,
  }) onGenerateNewTrip;
  final void Function(int tabIndex, {int? subToolIndex}) onNavigateToTab;
  final void Function(UserRole role) onRoleChange;
  final void Function(AppUser user) onUserUpdated;
  final VoidCallback onLogout;
  final Future<N8nDispatchResult> Function(String query, {bool isError})? onAskQuery;
  final Future<AiChatMessage> Function(String query)? onAskUniversalAi;
  final double totalSpent;
  final int bookingsCount;
  final int packedCount;
  final int totalPackingCount;
  final List<PackingItem> packingItems;
  final void Function(String id)? onTogglePacking;
  final void Function(String name, String category)? onAddPacking;
  final TripAlarmService? alarmService;
  final List<TripBooking> bookings;
  final List<TripExpense> expenses;
  final String? connectedLeaderName;
  final void Function(GroupTripSyncPayload payload)? onApplySyncedPayload;
  final Future<bool> Function()? onRefreshGroupSync;
  final http.Client? httpClient;
  final Future<void> Function()? onTriggerSos;
  final Future<void> Function()? onTestN8nPing;
  final Future<void> Function()? onTriggerAiCall;
  final Future<Uint8List?> Function(ImageSource source)? photoPickerOverride;

  @override
  State<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<ExploreTab> {
  final TextEditingController _searchController = TextEditingController();
  int _carouselPage = 0;
  TripAlarmService? _fallbackAlarmService;

  TripAlarmService get _effectiveAlarmService =>
      widget.alarmService ?? (_fallbackAlarmService ??= TripAlarmService());

  void _openPackingQuickSheet() {
    unawaited(
      showPackingQuickSheet(
        context: context,
        destination: widget.trip.destination,
        packingItems: widget.packingItems,
        onTogglePacking: widget.onTogglePacking ?? (_) {},
        onAddPacking: widget.onAddPacking ?? (_, _) {},
        onOpenAlarmSheet: _openTripAlarmSheet,
        onOpenFullBookings: () => widget.onNavigateToTab(2),
      ),
    );
  }

  void _openTripAlarmSheet() {
    unawaited(
      showTripAlarmSheet(
        context: context,
        alarmService: _effectiveAlarmService,
        destination: widget.trip.destination,
        packingItems: widget.packingItems,
        onOpenPackingSheet: _openPackingQuickSheet,
      ),
    );
  }

  void _openGroupSyncSheet({int initialTab = 0}) {
    unawaited(
      showGroupSyncSheet(
        context: context,
        currentUser: widget.currentUser,
        trip: widget.trip,
        bookings: widget.bookings,
        expenses: widget.expenses,
        packingItems: widget.packingItems,
        connectedLeaderName: widget.connectedLeaderName,
        onApplySyncedPayload: widget.onApplySyncedPayload ?? (_) {},
        onRefreshFromBackend: widget.onRefreshGroupSync,
        onOpenSplitTab: () => widget.onNavigateToTab(3, subToolIndex: 0),
        onOpenBookingsTab: () => widget.onNavigateToTab(2),
        initialTab: initialTab,
        httpClient: widget.httpClient,
      ),
    );
  }

  static const _destinations = [
    (
      title: 'Manali',
      subtitle: 'Himachal · Peaks',
      image: 'assets/images/dest_manali.jpg',
      preset: 'Manali, Himachal',
    ),
    (
      title: 'Ujjain',
      subtitle: 'MP · Mahakal Lok',
      image: 'assets/images/dest_ujjain.jpg',
      preset: 'Ujjain, Madhya Pradesh',
    ),
    (
      title: 'Jaipur',
      subtitle: 'Rajasthan · Royal',
      image: 'assets/images/dest_jaipur.jpg',
      preset: 'Jaipur, Rajasthan',
    ),
    (
      title: 'Kerala',
      subtitle: 'Backwaters · Lush',
      image: 'assets/images/dest_kerala.jpg',
      preset: 'Kerala, India',
    ),
    (
      title: 'Ladakh',
      subtitle: 'Leh · Shanti Stupa',
      image: 'assets/images/dest_ladakh.jpg',
      preset: 'Ladakh, India',
    ),
    (
      title: 'Udaipur',
      subtitle: 'Lakes · Pichola',
      image: 'assets/images/dest_udaipur.jpg',
      preset: 'Udaipur, Rajasthan',
    ),
    (
      title: 'Rishikesh',
      subtitle: 'Ganga · Jhula',
      image: 'assets/images/dest_rishikesh.jpg',
      preset: 'Rishikesh, Uttarakhand',
    ),
    (
      title: 'Goa',
      subtitle: 'India · Coastal',
      image: 'assets/images/dest_goa.jpg',
      preset: 'Goa, India',
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    _fallbackAlarmService?.dispose();
    super.dispose();
  }

  void _openVoicePromptSheet() {
    final voiceCtrl = TextEditingController();

    void parseAndGenerate(String prompt) {
      final parsed = TripSeedData.parseTripPrompt(
        prompt,
        fallbackDestination: widget.trip.destination,
      );

      Navigator.pop(context);
      widget.onGenerateNewTrip(
        destination: parsed.destination,
        days: parsed.days,
        budget: parsed.budget,
        vibe: parsed.vibe,
      );
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          left: 22,
          right: 22,
          top: 22,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Voice & AI Trip Prompt',
                  style: TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                ),
                SoftPillBadge(label: 'NLP Parser', color: AppColors.sage, icon: Icons.mic_rounded),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Speak or tap a sample prompt — AI extracts destination, days & budget.',
              style: TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: voiceCtrl,
              style: const TextStyle(color: AppColors.ink, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'e.g. Plan 5 days Ladakh adventure under 28000',
                hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                filled: true,
                fillColor: AppColors.bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
              ),
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) parseAndGenerate(v);
              },
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                'Plan 4 days Manali adventure under 20000',
                '3 days Jaipur heritage under 15000',
                '5 days Kerala under 26000',
                '4 days Ladakh under 28000',
                '3 days Rishikesh under 12000',
              ].map((sample) {
                return ActionChip(
                  label: Text(sample, style: const TextStyle(fontSize: 11, color: AppColors.ink)),
                  backgroundColor: AppColors.sageSoft,
                  side: BorderSide.none,
                  onPressed: () => parseAndGenerate(sample),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.sage,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.auto_awesome, size: 17),
                label: const Text('Parse & Build Trip', style: TextStyle(fontWeight: FontWeight.w700)),
                onPressed: () {
                  final text = voiceCtrl.text.trim();
                  if (text.isNotEmpty) parseAndGenerate(text);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openTripPlannerSheet([String? initialDest]) {
    showTripPlannerSheet(
      context: context,
      role: widget.role,
      currentTrip: widget.trip,
      initialDestination: initialDest,
      onGenerateNewTrip: widget.onGenerateNewTrip,
    );
  }

  bool _looksLikeQuestion(String text) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return false;
    if (q.contains('?')) return true;
    if (RegExp(r'\d\s*[\+\-\*/\^%]\s*\d').hasMatch(q)) return true;
    final questionRegex = RegExp(
      r'\b(hotel|hotels|stay|room|resort|near|nearby|around|within|km|kms|food|restaurant|cafe|scam|weather|rain|pack|packing|budget|split|upi|booking|bookings|itinerary|sos|mcp|rag|app|error|issue|bug|help|suggest|suggestion|best|how|what|which|where|who|when|why|explain|define|meaning|calculate|solve|tell|kya|kaise|kahan|kitna|kitne|kaun|kab|kyu|batao|paas|andar)\b',
    );
    if (questionRegex.hasMatch(q)) return true;
    return q.split(RegExp(r'\s+')).length >= 3;
  }

  Future<void> _handleSearchSubmit(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      _openTripPlannerSheet();
      return;
    }
    if (_looksLikeQuestion(trimmed) && (widget.onAskUniversalAi != null || widget.onAskQuery != null)) {
      await _openAskAnswerSheet(trimmed);
      return;
    }
    _openTripPlannerSheet(trimmed);
  }

  Future<void> _openAskAnswerSheet(String query) async {
    final isErr = RegExp(r'\b(error|bug|fail|crash|issue|problem|not working)\b', caseSensitive: false).hasMatch(query);
    final n8nFuture = widget.onAskQuery != null
        ? widget.onAskQuery!(query, isError: isErr)
        : Future<N8nDispatchResult?>.value(null);
    final aiFuture = widget.onAskUniversalAi != null
        ? widget.onAskUniversalAi!(query)
        : Future<AiChatMessage?>.value(null);

    final combinedFuture = Future.wait<dynamic>([n8nFuture, aiFuture]).then(
      (list) => (n8n: list[0] as N8nDispatchResult?, ai: list[1] as AiChatMessage?),
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        padding: EdgeInsets.fromLTRB(22, 16, 22, MediaQuery.of(ctx).padding.bottom + 24),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: FutureBuilder<({N8nDispatchResult? n8n, AiChatMessage? ai})>(
          future: combinedFuture,
          builder: (ctx, snap) {
            final loading = snap.connectionState == ConnectionState.waiting;
            final res = snap.data?.n8n;
            final aiMsg = snap.data?.ai;
            final answerText = (aiMsg != null && aiMsg.text.isNotEmpty)
                ? aiMsg.text.replaceAll('**', '')
                : ((res?.whatsappPreview != null && res!.whatsappPreview!.isNotEmpty)
                    ? res.whatsappPreview!
                    : (res?.rawBody ?? ''));

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(999)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'TripCraft n8n Answer',
                        style: TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                      ),
                      SoftPillBadge(
                        label: loading
                            ? 'Searching...'
                            : (res?.whatsappSent == true
                                ? 'Sent to WhatsApp'
                                : (aiMsg?.sourceLabel ?? 'n8n Reply')),
                        color: res?.whatsappSent == true ? AppColors.emerald : AppColors.sage,
                        icon: Icons.auto_awesome_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('Q: "$query"', style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator(color: AppColors.sage)),
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: (res?.success == true || aiMsg != null) ? AppColors.sage : AppColors.amber),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (res != null) ...[
                            Text(
                              res.message,
                              style: TextStyle(
                                color: res.success ? AppColors.sage : AppColors.amber,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Text(
                            answerText,
                            style: const TextStyle(color: AppColors.ink, fontSize: 12.5, height: 1.45),
                          ),
                          if (res != null && !res.whatsappSent && answerText.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.sageDark,
                                  side: const BorderSide(color: AppColors.sage),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                                ),
                                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
                                label: const Text('Save / Open in WhatsApp', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                onPressed: () => N8nWebhookService.openWhatsAppFallback(
                                  phone: widget.currentUser.whatsappPhone,
                                  text: answerText,
                                  customWaMeUrl: res.whatsappWaMeUrl,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sage,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _openProfileSheet() {
    showProfileHubSheet(
      context: context,
      currentUser: widget.currentUser,
      trip: widget.trip,
      role: widget.role,
      totalSpent: widget.totalSpent,
      bookingsCount: widget.bookingsCount,
      packedCount: widget.packedCount,
      totalPackingCount: widget.totalPackingCount,
      onRoleChange: widget.onRoleChange,
      onUserUpdated: widget.onUserUpdated,
      onNavigateToTab: widget.onNavigateToTab,
      onLogout: widget.onLogout,
      onTriggerSos: widget.onTriggerSos,
      onTestN8nPing: widget.onTestN8nPing,
      onTriggerAiCall: widget.onTriggerAiCall,
      photoPickerOverride: widget.photoPickerOverride,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final primaryUser = widget.currentUser.name.isNotEmpty ? widget.currentUser.name : 'U';

    return ListView(
      padding: const EdgeInsets.only(bottom: 112),
      children: [
        SizedBox(
          height: 365,
          child: Stack(
            children: [
              const Positioned.fill(
                child: AnimatedMountainHero(),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, topPad + 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Tooltip(
                          message: primaryUser,
                          child: InkWell(
                            key: const Key('profile_avatar_button'),
                            onTap: _openProfileSheet,
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: widget.currentUser.avatarBytes != null
                                      ? AppColors.sage
                                      : AppColors.border,
                                  width: widget.currentUser.avatarBytes != null ? 1.6 : 1,
                                ),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12)],
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CircleAvatar(
                                    radius: 17,
                                    backgroundColor: AppColors.sage,
                                    backgroundImage: widget.currentUser.avatarBytes != null
                                        ? MemoryImage(widget.currentUser.avatarBytes!)
                                        : null,
                                    child: widget.currentUser.avatarBytes == null
                                        ? Text(
                                            primaryUser[0].toUpperCase(),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          )
                                        : null,
                                  ),
                                  Positioned(
                                    right: 2,
                                    bottom: 2,
                                    child: Container(
                                      width: 11,
                                      height: 11,
                                      decoration: BoxDecoration(
                                        color: AppColors.emerald,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 1.8),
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
                    const SizedBox(height: 16),
                    const AnimatedHeroHeadline(),
                  ],
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.border),
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF1A221B).withValues(alpha: 0.09), blurRadius: 22, offset: const Offset(0, 8)),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search_rounded, color: AppColors.muted, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const Key('home_search_input'),
                          controller: _searchController,
                          style: const TextStyle(color: AppColors.ink, fontSize: 13),
                          textInputAction: TextInputAction.search,
                          decoration: const InputDecoration(
                            hintText: 'Where do you want to go?',
                            hintStyle: TextStyle(color: AppColors.muted, fontSize: 13),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          onSubmitted: _handleSearchSubmit,
                        ),
                      ),
                      InkWell(
                        key: const Key('home_search_submit'),
                        onTap: () => _handleSearchSubmit(_searchController.text),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 36,
                          height: 36,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: const BoxDecoration(color: AppColors.sageSoft, shape: BoxShape.circle),
                          child: const Icon(Icons.arrow_forward_rounded, color: AppColors.sage, size: 18),
                        ),
                      ),
                      InkWell(
                        onTap: _openVoicePromptSheet,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(color: AppColors.sage, shape: BoxShape.circle),
                          child: const Icon(Icons.mic_none_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Inspiring Destinations', style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w700)),
              GestureDetector(
                onTap: () => _openTripPlannerSheet(),
                child: const Text('See all', style: TextStyle(color: AppColors.sage, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        SizedBox(
          height: 174,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _destinations.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              if (idx == _destinations.length) {
                return GestureDetector(
                  onTap: () => _openTripPlannerSheet(''),
                  child: Container(
                    width: 132,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: AppColors.sageSoft,
                      border: Border.all(color: AppColors.sage.withValues(alpha: 0.35)),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: AppColors.sage,
                          child: Icon(Icons.add_location_alt_outlined, color: Colors.white, size: 22),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Any City',
                          style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Plan custom trip',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final d = _destinations[idx];
              final selected = widget.trip.destination.toLowerCase().contains(d.title.toLowerCase());
              return TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.94, end: 1.0),
                duration: Duration(milliseconds: 350 + idx * 90),
                curve: Curves.easeOutCubic,
                builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                child: GestureDetector(
                  onTap: () {
                    setState(() => _carouselPage = idx);
                    widget.onSelectDestinationPreset(d.preset);
                  },
                  child: Container(
                    width: 132,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: selected ? Border.all(color: AppColors.sage, width: 2.2) : null,
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 14, offset: const Offset(0, 6))],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(d.image, fit: BoxFit.cover),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black.withValues(alpha: 0.68)],
                                stops: const [0.45, 1.0],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 11,
                            right: 10,
                            bottom: 11,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(d.title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                                      Text(d.subtitle, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                  child: const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.ink),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_destinations.length, (i) {
            final active = i == _carouselPage;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: active ? AppColors.sage : AppColors.sage.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }),
        ),

        const SizedBox(height: 18),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text(
                  'Live Trip Pulse',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => widget.onNavigateToTab(1),
                child: SoftPillBadge(
                  icon: widget.trip.isDisruptionActive
                      ? Icons.thunderstorm_outlined
                      : Icons.verified_user_outlined,
                  label: widget.trip.isDisruptionActive
                      ? 'Weather Alert'
                      : 'Weather Shield ON',
                  color: widget.trip.isDisruptionActive ? AppColors.amber : AppColors.sage,
                  backgroundColor: widget.trip.isDisruptionActive
                      ? AppColors.amber.withValues(alpha: 0.12)
                      : AppColors.sageSoft,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _PulseActionPill(
                icon: Icons.backpack_outlined,
                label: 'Packing ${widget.packedCount}/${widget.totalPackingCount}',
                onTap: _openPackingQuickSheet,
              ),
              const SizedBox(width: 8),
              ListenableBuilder(
                listenable: _effectiveAlarmService,
                builder: (context, _) {
                  final nextAlarm = _effectiveAlarmService.nextUpcomingEntry;
                  return _PulseActionPill(
                    icon: nextAlarm != null ? Icons.alarm_on_rounded : Icons.alarm_add_outlined,
                    label: nextAlarm != null
                        ? TripAlarmService.formatTime(nextAlarm.triggerAt)
                        : 'Alarm',
                    accentColor: nextAlarm != null ? AppColors.amber : AppColors.sage,
                    onTap: _openTripAlarmSheet,
                  );
                },
              ),
              const SizedBox(width: 8),
              _PulseActionPill(
                icon: Icons.shield_outlined,
                label: 'Safe SOS',
                accentColor: AppColors.coral,
                onTap: () {
                  if (widget.onTriggerSos != null) {
                    widget.onTriggerSos!.call();
                  } else {
                    widget.onNavigateToTab(1);
                  }
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _ActiveTripSnapshotCard(
            trip: widget.trip,
            totalSpent: widget.totalSpent,
            bookingsCount: widget.bookingsCount,
            connectedLeaderName: widget.connectedLeaderName,
            onOpenItinerary: () => widget.onNavigateToTab(1),
            onOpenScamGuide: () => widget.onNavigateToTab(3, subToolIndex: 1),
            onOpenGroupSync: () => _openGroupSyncSheet(),
          ),
        ),
      ],
    );
  }
}

class _PulseActionPill extends StatelessWidget {
  const _PulseActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentColor = AppColors.sage,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: CleanCard(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          borderRadius: 14,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: accentColor, size: 16),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accentColor == AppColors.coral ? AppColors.coral : AppColors.ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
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

class _ActiveTripSnapshotCard extends StatelessWidget {
  const _ActiveTripSnapshotCard({
    required this.trip,
    required this.totalSpent,
    required this.bookingsCount,
    this.connectedLeaderName,
    required this.onOpenItinerary,
    required this.onOpenScamGuide,
    required this.onOpenGroupSync,
  });

  final TripPlan trip;
  final double totalSpent;
  final int bookingsCount;
  final String? connectedLeaderName;
  final VoidCallback onOpenItinerary;
  final VoidCallback onOpenScamGuide;
  final VoidCallback onOpenGroupSync;

  @override
  Widget build(BuildContext context) {
    final nextActivity = trip.activities.isNotEmpty ? trip.activities.first : null;
    final budgetRatio = trip.totalBudget > 0
        ? (totalSpent / trip.totalBudget).clamp(0.0, 1.0)
        : 0.0;
    final isOverBudget = totalSpent > trip.totalBudget && trip.totalBudget > 0;

    return CleanCard(
      padding: const EdgeInsets.all(15),
      borderRadius: 20,
      backgroundColor: const Color(0xFFF3F6F2),
      borderColor: const Color(0xFFD7E3D8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.explore_outlined, color: AppColors.sage, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trip.destination.trim().isEmpty ? 'No Active Trip Yet' : trip.destination,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trip.destination.trim().isEmpty
                          ? 'Plan or add your first trip & bookings'
                          : '${trip.days} Days · ${trip.vibe} · $bookingsCount bookings',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${totalSpent.toStringAsFixed(0)}',
                    style: TextStyle(
                      color: isOverBudget ? AppColors.coral : AppColors.ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'of ₹${trip.totalBudget.toStringAsFixed(0)}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: budgetRatio,
              minHeight: 5,
              backgroundColor: Colors.white,
              valueColor: AlwaysStoppedAnimation<Color>(
                isOverBudget ? AppColors.coral : AppColors.sage,
              ),
            ),
          ),
          if (nextActivity != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.schedule_rounded, size: 15, color: AppColors.sage),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Next (Day ${nextActivity.day} · ${nextActivity.timeSlot}): ${nextActivity.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          InkWell(
            onTap: onOpenGroupSync,
            borderRadius: BorderRadius.circular(13),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: AppColors.sage.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.groups_2_outlined, size: 16, color: AppColors.sage),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      connectedLeaderName != null
                          ? 'Synced · Leader: $connectedLeaderName (${trip.members.length})'
                          : 'Group (${trip.members.length}) · Leader: ${trip.members.isNotEmpty ? trip.members.first : 'You'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.sageSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.qr_code_scanner_rounded, size: 13, color: AppColors.sageDark),
                        SizedBox(width: 4),
                        Text(
                          'QR / Scan',
                          style: TextStyle(
                            color: AppColors.sageDark,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onOpenScamGuide,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.menu_book_outlined, size: 15, color: AppColors.sage),
                  label: const Text(
                    'Scam Guide',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onOpenItinerary,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.route_outlined, size: 15),
                  label: const Text(
                    "Today's Plan",
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
