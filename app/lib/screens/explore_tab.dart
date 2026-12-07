import 'package:flutter/material.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/widgets/animated_hero_headline.dart';
import 'package:tripcraft_ai/widgets/animated_mountain_hero.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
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

  @override
  State<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<ExploreTab> {
  final TextEditingController _searchController = TextEditingController();
  int _carouselPage = 0;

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
      image: 'assets/images/dest_jaipur.jpg',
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
      image: 'assets/images/dest_goa.jpg',
      preset: 'Kerala, India',
    ),
    (
      title: 'Ladakh',
      subtitle: 'Leh · High Passes',
      image: 'assets/images/dest_manali.jpg',
      preset: 'Ladakh, India',
    ),
    (
      title: 'Udaipur',
      subtitle: 'Lakes · Heritage',
      image: 'assets/images/dest_jaipur.jpg',
      preset: 'Udaipur, Rajasthan',
    ),
    (
      title: 'Rishikesh',
      subtitle: 'Ganga · Thrill',
      image: 'assets/images/hero_journey.jpg',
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
    super.dispose();
  }

  void _openVoicePromptSheet() {
    if (widget.role == UserRole.guest) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guest role is read-only. Switch role to Organizer.')),
      );
      return;
    }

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

  void _openProfileSheet() {
    final trip = widget.trip;
    var activeUser = widget.currentUser;
    final primaryUser = activeUser.name.isNotEmpty ? activeUser.name : 'Traveler';
    final upiHandle = activeUser.upiHandle;
    var activeRole = widget.role;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            Color roleColor(UserRole r) => switch (r) {
                  UserRole.organizer => AppColors.sage,
                  UserRole.member => AppColors.amber,
                  UserRole.guest => AppColors.muted,
                };

            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.86),
              padding: EdgeInsets.fromLTRB(
                22,
                14,
                22,
                MediaQuery.of(ctx).padding.bottom + 22,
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
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Stack(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: AppColors.sage,
                            child: Text(
                              primaryUser[0].toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Positioned(
                            right: 1,
                            bottom: 1,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: roleColor(activeRole),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              primaryUser,
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'serif',
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Travora ID · $upiHandle',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SoftPillBadge(
                        label: activeRole.label,
                        color: roleColor(activeRole),
                        icon: Icons.verified_user_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Active Access Role',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: UserRole.values.map((r) {
                      final selected = r == activeRole;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: r == UserRole.guest ? 0 : 8),
                          child: InkWell(
                            onTap: () {
                              setModal(() => activeRole = r);
                              widget.onRoleChange(r);
                            },
                            borderRadius: BorderRadius.circular(999),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: selected ? AppColors.sage : AppColors.bg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: selected ? AppColors.sage : AppColors.border,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                r.label,
                                style: TextStyle(
                                  color: selected ? Colors.white : AppColors.ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  CleanCard(
                    padding: const EdgeInsets.all(14),
                    backgroundColor: AppColors.bg,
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
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 9,
                                    backgroundColor: idx == 0 ? AppColors.sage : const Color(0xFF7B9B7E),
                                    child: Text(
                                      member[0],
                                      style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    idx == 0 ? '$member (You)' : member,
                                    style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w600),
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
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.sageSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.sage, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'WhatsApp: ${activeUser.formattedPhone}',
                                style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                              const Text(
                                'Receives search briefs, scam & error alerts via n8n',
                                style: TextStyle(color: AppColors.muted, fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: activeUser.whatsappAlertsEnabled,
                          activeTrackColor: AppColors.sage,
                          onChanged: (v) {
                            final updated = activeUser.copyWith(whatsappAlertsEnabled: v);
                            setModal(() => activeUser = updated);
                            widget.onUserUpdated(updated);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.ink,
                            side: const BorderSide(color: AppColors.border),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                          ),
                          icon: const Icon(Icons.confirmation_number_outlined, size: 17),
                          label: const Text('Bookings', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          onPressed: () {
                            Navigator.pop(ctx);
                            widget.onNavigateToTab(2);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.ink,
                            side: const BorderSide(color: AppColors.border),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                          ),
                          icon: const Icon(Icons.account_balance_wallet_outlined, size: 17),
                          label: const Text('Split & UPI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          onPressed: () {
                            Navigator.pop(ctx);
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
                            Navigator.pop(ctx);
                            widget.onNavigateToTab(3, subToolIndex: 2);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('logout_switch_user_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.coral,
                        side: BorderSide(color: AppColors.coral.withValues(alpha: 0.4)),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 16),
                      label: const Text(
                        'Switch User / Change Mobile Number',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        widget.onLogout();
                      },
                    ),
                  ),
                ],
                ),
              ),
            );
          },
        );
      },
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        PopupMenuButton<UserRole>(
                          color: AppColors.card,
                          onSelected: widget.onRoleChange,
                          itemBuilder: (_) => UserRole.values
                              .map(
                                (r) => PopupMenuItem(
                                  value: r,
                                  child: Text('Role: ${r.label}', style: const TextStyle(color: AppColors.ink, fontSize: 13)),
                                ),
                              )
                              .toList(),
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10)],
                            ),
                            child: const Icon(Icons.menu_rounded, color: AppColors.ink, size: 20),
                          ),
                        ),
                        Tooltip(
                          message: '$primaryUser · ${widget.role.label}',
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
                                border: Border.all(color: AppColors.border),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10)],
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  const CircleAvatar(
                                    radius: 16,
                                    backgroundColor: AppColors.sageSoft,
                                    child: Icon(
                                      Icons.person_rounded,
                                      color: AppColors.sage,
                                      size: 20,
                                    ),
                                  ),
                                  Positioned(
                                    right: 4,
                                    bottom: 4,
                                    child: Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: widget.role == UserRole.organizer
                                            ? AppColors.emerald
                                            : widget.role == UserRole.member
                                                ? AppColors.amber
                                                : AppColors.muted,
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
                          controller: _searchController,
                          style: const TextStyle(color: AppColors.ink, fontSize: 13),
                          textInputAction: TextInputAction.search,
                          decoration: const InputDecoration(
                            hintText: 'Where do you want to go?',
                            hintStyle: TextStyle(color: AppColors.muted, fontSize: 13),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          onSubmitted: (val) => _openTripPlannerSheet(val.trim().isEmpty ? null : val.trim()),
                        ),
                      ),
                      InkWell(
                        onTap: () => _openTripPlannerSheet(
                          _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
                        ),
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

        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text('Quick Actions', style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _QuickActionTile(icon: Icons.auto_awesome_outlined, label: 'AI Itinerary', onTap: () => _openTripPlannerSheet()),
              const SizedBox(width: 10),
              _QuickActionTile(icon: Icons.route_outlined, label: 'Smart Route', onTap: () => widget.onNavigateToTab(1)),
              const SizedBox(width: 10),
              _QuickActionTile(icon: Icons.account_balance_wallet_outlined, label: 'Split & Pay', onTap: () => widget.onNavigateToTab(3, subToolIndex: 0)),
              const SizedBox(width: 10),
              _QuickActionTile(icon: Icons.menu_book_outlined, label: 'Scam Guide', onTap: () => widget.onNavigateToTab(3, subToolIndex: 1)),
            ],
          ),
        ),

        const SizedBox(height: 18),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GestureDetector(
            onTap: () => widget.onNavigateToTab(3, subToolIndex: 2),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(colors: [Color(0xFFE7EFE8), Color(0xFFF3F6F2)]),
                border: Border.all(color: const Color(0xFFD7E3D8)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.smart_toy_outlined, color: AppColors.sage, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Let AI craft your perfect trip', style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700)),
                        SizedBox(height: 2),
                        Text('Personalized · n8n Weather Shield · MCP Ready', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.sage),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: CleanCard(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          borderRadius: 16,
          child: Column(
            children: [
              Icon(icon, color: AppColors.sage, size: 22),
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.ink, fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
