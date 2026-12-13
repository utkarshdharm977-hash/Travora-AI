import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/local_guide_service.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/place_media_service.dart';
import 'package:tripcraft_ai/widgets/add_activity_sheet.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:tripcraft_ai/widgets/place_review_sheet.dart';
import 'package:tripcraft_ai/widgets/smart_place_image.dart';
import 'package:tripcraft_ai/widgets/trip_planner_sheet.dart';

class ItineraryTab extends StatefulWidget {
  const ItineraryTab({
    super.key,
    required this.trip,
    required this.totalSpent,
    required this.role,
    required this.isReplanning,
    required this.replanStep,
    required this.onTriggerWeatherDisruption,
    required this.onRestoreOriginalPlan,
    required this.onAddActivity,
    required this.onDeleteActivity,
    required this.onGenerateNewTrip,
    required this.onSelectDestinationPreset,
    required this.onJumpToSplitOrTools,
    this.onRemoveDestination,
    this.httpClient,
    this.onPlaceViewed,
  });

  final TripPlan trip;
  final double totalSpent;
  final UserRole role;
  final bool isReplanning;
  final int replanStep;
  final VoidCallback onTriggerWeatherDisruption;
  final VoidCallback onRestoreOriginalPlan;
  final void Function(ItineraryActivity activity) onAddActivity;
  final void Function(String activityId) onDeleteActivity;
  final TripPlanSubmitCallback onGenerateNewTrip;
  final void Function(String destination) onSelectDestinationPreset;
  final void Function(int subToolIndex) onJumpToSplitOrTools;
  final VoidCallback? onRemoveDestination;
  final http.Client? httpClient;
  final void Function(ItineraryActivity activity)? onPlaceViewed;

  @override
  State<ItineraryTab> createState() => _ItineraryTabState();
}

class _ItineraryTabState extends State<ItineraryTab> {
  int _selectedSubPill = 0;
  DestinationGuideBundle? _guideBundle;
  String _loadedGuideDest = '';
  bool _loadingGuide = false;

  @override
  void didUpdateWidget(covariant ItineraryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.destination != widget.trip.destination) {
      _guideBundle = null;
      _loadedGuideDest = '';
      if (_selectedSubPill == 1 && widget.trip.destination.trim().isNotEmpty) {
        unawaited(_loadGuideForCurrentDestination());
      }
    }
  }

  Future<void> _loadGuideForCurrentDestination() async {
    final dest = widget.trip.destination.trim();
    if (dest.isEmpty) return;
    if (_loadedGuideDest == dest && _guideBundle != null) return;
    setState(() {
      _loadingGuide = true;
      _guideBundle ??= LocalGuideService.getBundleForDestination(dest);
    });
    final loaded = await LocalGuideService.loadForDestination(
      dest,
      client: widget.httpClient,
    );
    if (!mounted || widget.trip.destination.trim() != dest) return;
    setState(() {
      _guideBundle = loaded;
      _loadedGuideDest = dest;
      _loadingGuide = false;
    });
  }

  void _openSwitchDestinationSheet() {
    showTripPlannerSheet(
      context: context,
      role: widget.role,
      currentTrip: widget.trip,
      onGenerateNewTrip: widget.onGenerateNewTrip,
      onRemoveDestination: widget.onRemoveDestination,
    );
  }

  void _openAddActivitySheet() {
    showAddActivitySheet(
      context: context,
      trip: widget.trip,
      role: widget.role,
      onAddActivity: widget.onAddActivity,
    );
  }

  void _openActivityDetail(ItineraryActivity act) {
    widget.onPlaceViewed?.call(act);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(22),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SoftPillBadge(label: 'Day ${act.day} · ${act.timeSlot}', color: AppColors.sage),
                SoftPillBadge(label: '${act.safetyScore}% Safe', color: act.safetyScore >= 92 ? AppColors.sage : AppColors.amber),
              ],
            ),
            const SizedBox(height: 12),
            Text(act.title, style: const TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'serif')),
            const SizedBox(height: 4),
            Text('${act.location} · Est. ₹${act.estimatedCost.toStringAsFixed(0)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.sageSoft, borderRadius: BorderRadius.circular(14)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.verified_user_outlined, size: 17, color: AppColors.sage),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(act.insiderTip, style: const TextStyle(color: AppColors.ink, fontSize: 12, height: 1.4)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.sageDark,
                  backgroundColor: AppColors.sageSoft,
                  side: BorderSide(color: AppColors.sage.withValues(alpha: 0.3)),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.photo_library_outlined, size: 17),
                label: const Text('Real Photos & Video Review', style: TextStyle(fontWeight: FontWeight.w700)),
                onPressed: () {
                  Navigator.pop(ctx);
                  showPlaceReviewSheet(
                    context: context,
                    activity: act,
                    destination: widget.trip.destination,
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.coral,
                      side: BorderSide(color: AppColors.coral.withValues(alpha: 0.4)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('Remove'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.onDeleteActivity(act.id);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sage,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final hasDestination = trip.destination.trim().isNotEmpty;
    final topPad = MediaQuery.of(context).padding.top;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    if (!hasDestination) {
      return ListView(
        padding: EdgeInsets.fromLTRB(20, topPad + 10, 20, bottomPad + 92),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Your Itinerary',
                style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif'),
              ),
              _CircleIconButton(
                icon: Icons.hub_outlined,
                onTap: () => widget.onJumpToSplitOrTools(2),
              ),
            ],
          ),
          const SizedBox(height: 90),
          CleanCard(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.sageSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.explore_off_outlined, color: AppColors.sage, size: 28),
                ),
                const SizedBox(height: 14),
                const Text(
                  'No destination selected',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'serif',
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Destination cleared. Pick or plan a new city whenever you are ready.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  key: const Key('edit_destination_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                  label: const Text('Choose Destination', style: TextStyle(fontWeight: FontWeight.w700)),
                  onPressed: _openSwitchDestinationSheet,
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(20, topPad + 10, 20, bottomPad + 92),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Your Itinerary',
                  style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                ),
                Row(
                  children: [
                    _CircleIconButton(
                      icon: Icons.bookmark_border_rounded,
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Itinerary saved offline in Travora Vault.')),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    _CircleIconButton(
                      icon: Icons.hub_outlined,
                      onTap: () => widget.onJumpToSplitOrTools(2),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 16),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        key: const Key('edit_destination_button'),
                        onTap: _openSwitchDestinationSheet,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  trip.destination,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w800),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.sageSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.edit_outlined, size: 12, color: AppColors.sage),
                                    SizedBox(width: 3),
                                    Text(
                                      'Change',
                                      style: TextStyle(color: AppColors.sage, fontSize: 10, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${trip.days} Days · ${trip.days - 1} Nights · ${trip.vibe}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 30,
                        child: Stack(
                          children: [
                            for (int i = 0; i < trip.members.length; i++)
                              Positioned(
                                left: i * 20.0,
                                child: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: Colors.white,
                                  child: CircleAvatar(
                                    radius: 12.5,
                                    backgroundColor: i.isEven ? AppColors.sage : const Color(0xFF7B9B7E),
                                    child: Text(
                                      trip.members[i][0],
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              left: trip.members.length * 20.0,
                              child: Container(
                                height: 28,
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.sageSoft,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: Colors.white, width: 1.5),
                                ),
                                alignment: Alignment.center,
                                child: Text('${trip.members.length} Split', style: const TextStyle(color: AppColors.sage, fontSize: 10, fontWeight: FontWeight.w700)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: _openSwitchDestinationSheet,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SmartPlaceImage(
                      placeQuery: trip.destination,
                      fallbackAsset: TripSeedData.imageForDestination(trip.destination),
                      width: 86,
                      height: 76,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ...TripSeedData.popularDestinations.map((place) {
                    final shortName = place.split(',').first;
                    final isActive = trip.destination.toLowerCase().contains(shortName.toLowerCase());
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: isActive ? null : () => widget.onSelectDestinationPreset(place),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            color: isActive ? AppColors.sage : Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: isActive ? AppColors.sage : AppColors.border),
                          ),
                          child: Text(
                            shortName,
                            style: TextStyle(
                              color: isActive ? Colors.white : AppColors.ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  InkWell(
                    onTap: _openSwitchDestinationSheet,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.sageSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.sage.withValues(alpha: 0.35)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_location_alt_outlined, size: 13, color: AppColors.sage),
                          SizedBox(width: 4),
                          Text(
                            'Any City',
                            style: TextStyle(color: AppColors.sage, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            CleanCard(
              padding: const EdgeInsets.all(14),
              borderColor: trip.isDisruptionActive ? AppColors.amber.withValues(alpha: 0.55) : AppColors.border,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  trip.isDisruptionActive ? Icons.thunderstorm_rounded : Icons.check_circle_rounded,
                                  size: 16,
                                  color: trip.isDisruptionActive ? AppColors.amber : AppColors.sage,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  trip.isDisruptionActive ? 'Storm Re-Plan Active' : 'AI Route Optimized',
                                  style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              trip.isDisruptionActive
                                  ? 'Outdoor Day 2 spots swapped with indoor gems via n8n + MCP'
                                  : 'Best time to visit · Less travel time · Scenic · Budget friendly',
                              style: const TextStyle(color: AppColors.muted, fontSize: 11, height: 1.3),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(width: 72, height: 40, child: CustomPaint(painter: _RouteCurvePainter())),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _MetricBox(icon: Icons.route_outlined, label: 'Distance', value: '${trip.distanceKm} km'),
                      const SizedBox(width: 8),
                      _MetricBox(icon: Icons.account_balance_wallet_outlined, label: 'Est. Cost', value: '₹${trip.totalBudget.toStringAsFixed(0)}'),
                      const SizedBox(width: 8),
                      _MetricBox(icon: Icons.verified_user_outlined, label: 'Weather', value: trip.isDisruptionActive ? 'Shielded' : '${trip.temperatureC}°C'),
                    ],
                  ),
                ],
              ),
            ),

            if (widget.isReplanning || widget.replanStep > 0) ...[
              const SizedBox(height: 12),
              CleanCard(
                padding: const EdgeInsets.all(12),
                backgroundColor: AppColors.sageSoft,
                borderColor: AppColors.sage.withValues(alpha: 0.35),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _StepBadge(label: 'OpenClaw', done: widget.replanStep >= 1),
                    _StepBadge(label: 'n8n Hook', done: widget.replanStep >= 2),
                    _StepBadge(label: 'RAG Guide', done: widget.replanStep >= 3),
                    _StepBadge(label: 'MCP Swap', done: widget.replanStep >= 4),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),

            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _SubPill(
                    label: 'Itinerary',
                    active: _selectedSubPill == 0,
                    onTap: () => setState(() => _selectedSubPill = 0),
                  ),
                  const SizedBox(width: 8),
                  _SubPill(
                    label: 'Local Guide',
                    active: _selectedSubPill == 1,
                    onTap: () {
                      setState(() => _selectedSubPill = 1);
                      unawaited(_loadGuideForCurrentDestination());
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            if (_selectedSubPill == 1)
              _buildLocalGuideSection(trip)
            else ...[
              ...trip.activities.asMap().entries.map((entry) {
              final idx = entry.key;
              final act = entry.value;
              final isLast = idx == trip.activities.length - 1;

              return TweenAnimationBuilder<double>(
                key: ValueKey('${act.id}-${act.title}'),
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 300 + idx * 70),
                curve: Curves.easeOutCubic,
                builder: (context, val, child) => Opacity(
                  opacity: val,
                  child: Transform.translate(offset: Offset(0, (1 - val) * 14), child: child),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 36,
                        child: Column(
                          children: [
                            const Text('Day', style: TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 3),
                            Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: act.isSwappedForWeather ? AppColors.amber : AppColors.sage,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text('${act.day}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                            ),
                            if (!isLast)
                              Expanded(
                                child: Container(
                                  width: 1.5,
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  color: AppColors.sage.withValues(alpha: 0.28),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            onTap: () => _openActivityDetail(act),
                            borderRadius: BorderRadius.circular(18),
                            child: CleanCard(
                              padding: const EdgeInsets.all(12),
                              borderRadius: 18,
                              borderColor: act.isSwappedForWeather ? AppColors.amber.withValues(alpha: 0.6) : AppColors.border,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              act.category == ActivityCategory.picnic
                                                  ? Icons.park_outlined
                                                  : act.isOutdoor
                                                      ? Icons.wb_sunny_outlined
                                                      : Icons.museum_outlined,
                                              size: 14,
                                              color: AppColors.sage,
                                            ),
                                            const SizedBox(width: 5),
                                            Expanded(
                                              child: Text(
                                                act.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w700),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppColors.sageSoft,
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '₹${act.estimatedCost.toStringAsFixed(0)}',
                                                style: const TextStyle(color: AppColors.sageDark, fontSize: 10.5, fontWeight: FontWeight.w800),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          '• ${act.timeSlot} · ${act.location}${act.category == ActivityCategory.picnic ? ' · Picnic Spot' : ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: AppColors.muted, fontSize: 11),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '• ${act.insiderTip}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: AppColors.muted, fontSize: 10.5, height: 1.25),
                                        ),
                                        const SizedBox(height: 7),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            InkWell(
                                              key: Key('review_button_${act.id}'),
                                              onTap: () {
                                                widget.onPlaceViewed?.call(act);
                                                showPlaceReviewSheet(
                                                  context: context,
                                                  activity: act,
                                                  destination: trip.destination,
                                                );
                                              },
                                              borderRadius: BorderRadius.circular(999),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: AppColors.sageSoft,
                                                  borderRadius: BorderRadius.circular(999),
                                                  border: Border.all(color: AppColors.sage.withValues(alpha: 0.28)),
                                                ),
                                                child: const Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(Icons.play_circle_outline_rounded, size: 12.5, color: AppColors.sageDark),
                                                    SizedBox(width: 4),
                                                    Text(
                                                      'Review · Photos & Video',
                                                      style: TextStyle(
                                                        color: AppColors.sageDark,
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w700,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (act.isSwappedForWeather)
                                              const SoftPillBadge(label: 'Weather Auto-Swapped', color: AppColors.amber, icon: Icons.swap_horiz),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SmartPlaceImage(
                                      placeQuery: PlaceMediaService.cleanPlaceTitle(act.title),
                                      cityHint: trip.destination,
                                      fallbackAsset: TripSeedData.imageForDestination(trip.destination, category: act.category),
                                      width: 62,
                                      height: 62,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),

            InkWell(
              key: const Key('add_activity_button'),
              onTap: _openAddActivitySheet,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                decoration: BoxDecoration(
                  color: AppColors.sageSoft,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.sage.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(color: AppColors.sage, shape: BoxShape.circle),
                      child: const Icon(Icons.add_location_alt_outlined, size: 18, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add Spot or Picnic in ${trip.destination.split(',').first}',
                            style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                          const Text(
                            'Browse real local rates, picnic spots & sightseeing',
                            style: TextStyle(color: AppColors.muted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.sage),
                  ],
                ),
              ),
            ),
            ],
          ],
        ),

        if (_selectedSubPill == 0)
          Positioned(
            left: 20,
            right: 20,
            bottom: bottomPad + 12,
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: trip.isDisruptionActive ? AppColors.amber : AppColors.sage,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      elevation: 6,
                    ),
                    icon: Icon(trip.isDisruptionActive ? Icons.restore_rounded : Icons.auto_awesome, size: 18),
                    label: Text(
                      widget.isReplanning
                          ? 'Running n8n + MCP Re-Plan...'
                          : trip.isDisruptionActive
                              ? 'Restore Sunny Itinerary'
                              : 'Simulate Storm & Optimize AI',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    onPressed: widget.isReplanning
                        ? null
                        : trip.isDisruptionActive
                            ? widget.onRestoreOriginalPlan
                            : widget.onTriggerWeatherDisruption,
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: () => widget.onJumpToSplitOrTools(2),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.border),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12)],
                    ),
                    child: const Icon(Icons.tune_rounded, color: AppColors.ink, size: 20),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildLocalGuideSection(TripPlan trip) {
    final bundle = _guideBundle ?? LocalGuideService.getBundleForDestination(trip.destination);
    final city = trip.destination.split(',').first.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Official Tourism & Guide Overview Card
        CleanCard(
          borderColor: AppColors.sage.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '$city Verified Local Guide Desk',
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SoftPillBadge(
                    label: 'Official Desk',
                    color: AppColors.emerald,
                    icon: Icons.verified_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                bundle.tourismBoard,
                style: const TextStyle(
                  color: AppColors.sageDark,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              _GuideInfoRow(icon: Icons.translate_rounded, label: 'Languages', value: bundle.languages),
              const SizedBox(height: 6),
              _GuideInfoRow(icon: Icons.payments_outlined, label: 'Standard Guide Fee', value: bundle.standardGuideFee),
              const SizedBox(height: 6),
              _GuideInfoRow(icon: Icons.place_outlined, label: 'Top Guided Areas', value: bundle.highlights),
              if (_loadingGuide) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(color: AppColors.sage, backgroundColor: AppColors.sageSoft),
              ] else if (bundle.wikiOverview != null && bundle.wikiOverview!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    bundle.wikiOverview!,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.ink, fontSize: 11.5, height: 1.4),
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. Real Contact Numbers & Tourism Offices
        ...bundle.contacts.map((c) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CleanCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: AppColors.sageSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.support_agent_rounded, color: AppColors.sage, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.officeName,
                              style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              c.authority,
                              style: const TextStyle(color: AppColors.sageDark, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      if (c.isTollFree)
                        const SoftPillBadge(label: 'Toll-Free', color: AppColors.emerald),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '📍 ${c.address} · 🕒 ${c.hours}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    c.services,
                    style: const TextStyle(color: AppColors.ink, fontSize: 11.5, height: 1.35),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.sage,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                          ),
                          icon: const Icon(Icons.call_rounded, size: 16),
                          label: Text('Call ${c.phone}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          onPressed: () => N8nWebhookService.dialNumber(c.phone),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.sageDark,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: c.phone));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Copied ${c.phone}')),
                          );
                        },
                        child: const Icon(Icons.copy_rounded, size: 16),
                      ),
                    ],
                  ),
                  if (c.secondaryPhone != null && c.secondaryPhone!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () => N8nWebhookService.dialNumber(c.secondaryPhone!),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.phone_forwarded_outlined, size: 14, color: AppColors.sage),
                            const SizedBox(width: 5),
                            Text(
                              'Alternate Desk: ${c.secondaryPhone}',
                              style: const TextStyle(
                                color: AppColors.sageDark,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),

        // 3. Guide Verification Tip & National 24x7 Helpline
        CleanCard(
          backgroundColor: AppColors.sageSoft,
          borderColor: AppColors.sage.withValues(alpha: 0.3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.badge_outlined, size: 16, color: AppColors.sageDark),
                  SizedBox(width: 6),
                  Text(
                    'How to Verify a Real Local Guide',
                    style: TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                bundle.verificationTip,
                style: const TextStyle(color: AppColors.ink, fontSize: 11.5, height: 1.4),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.call_rounded, size: 14, color: AppColors.sage),
                    label: const Text('Tourist Helpline · 1800-11-1363', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.border),
                    onPressed: () => N8nWebhookService.dialNumber('1800111363'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.emergency_outlined, size: 14, color: AppColors.coral),
                    label: const Text('Emergency · 112', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    backgroundColor: Colors.white,
                    side: BorderSide(color: AppColors.coral.withValues(alpha: 0.35)),
                    onPressed: () => N8nWebhookService.dialNumber('112'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuideInfoRow extends StatelessWidget {
  const _GuideInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppColors.sage),
        const SizedBox(width: 7),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(fontSize: 11.5, height: 1.35, color: AppColors.ink),
              children: [
                TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: value, style: const TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteCurvePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.sage.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final path = Path()
      ..moveTo(8, size.height * 0.7)
      ..quadraticBezierTo(size.width * 0.5, 4, size.width - 8, size.height * 0.45);
    canvas.drawPath(path, paint);

    final dotPaint = Paint()..color = AppColors.sage;
    canvas.drawCircle(Offset(8, size.height * 0.7), 4, dotPaint);
    canvas.drawCircle(Offset(size.width - 8, size.height * 0.45), 4, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: AppColors.sage),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 9.5)),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w800),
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

class _SubPill extends StatelessWidget {
  const _SubPill({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.sage : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? AppColors.sage : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(color: active ? Colors.white : AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _StepBadge extends StatelessWidget {
  const _StepBadge({required this.label, required this.done});
  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked, size: 14, color: done ? AppColors.sage : AppColors.muted),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: done ? AppColors.ink : AppColors.muted, fontSize: 10.5, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppColors.border)),
        child: Icon(icon, size: 18, color: AppColors.ink),
      ),
    );
  }
}
