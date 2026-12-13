import 'package:flutter/material.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/place_media_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:tripcraft_ai/widgets/place_review_sheet.dart';
import 'package:tripcraft_ai/widgets/smart_place_image.dart';

void showAddActivitySheet({
  required BuildContext context,
  required TripPlan trip,
  required UserRole role,
  required void Function(ItineraryActivity activity) onAddActivity,
}) {
  final city = trip.destination.split(',').first.trim();
  final catalog = TripSeedData.recommendedSpotsForDestination(trip.destination);
  final existingTitles = trip.activities.map((a) => a.title.toLowerCase()).toSet();

  // Put unadded spots & picnic spots first so fresh options appear immediately.
  final sortedCatalog = List<ItineraryActivity>.from(catalog)
    ..sort((a, b) {
      final aAdded = existingTitles.contains(a.title.toLowerCase());
      final bAdded = existingTitles.contains(b.title.toLowerCase());
      if (aAdded != bAdded) return aAdded ? 1 : -1;
      if (a.category == ActivityCategory.picnic && b.category != ActivityCategory.picnic) return -1;
      if (b.category == ActivityCategory.picnic && a.category != ActivityCategory.picnic) return 1;
      return 0;
    });

  final searchCtrl = TextEditingController();
  final titleCtrl = TextEditingController();
  final locationCtrl = TextEditingController();
  final costCtrl = TextEditingController(text: '350');

  int selectedDay = 1;
  int tabMode = 0; // 0: Curated Spots, 1: Custom Spot
  String categoryFilter = 'ALL';
  String query = '';
  ActivityCategory customCategory = ActivityCategory.picnic;
  String customTimeSlot = '10:30 AM';
  bool customIsOutdoor = true;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModal) {
          final q = query.trim().toLowerCase();
          final filtered = sortedCatalog.where((spot) {
            final catMatch = switch (categoryFilter) {
              'ALL' => true,
              'PICNIC' => spot.category == ActivityCategory.picnic,
              'ADVENTURE' => spot.category == ActivityCategory.adventure || spot.category == ActivityCategory.beach,
              'HERITAGE' => spot.category == ActivityCategory.heritage,
              'FOOD' => spot.category == ActivityCategory.food,
              _ => true,
            };
            final hay = '${spot.title} ${spot.location} ${spot.insiderTip} ${spot.category.label}'.toLowerCase();
            final queryMatch = q.isEmpty || hay.contains(q);
            return catMatch && queryMatch;
          }).toList();

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.86,
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            decoration: const BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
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
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add Spots in $city',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'serif',
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Real local prices · Sightseeing & Picnic spots',
                            style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SoftPillBadge(label: 'Real Rates', color: AppColors.sage, icon: Icons.local_offer_outlined),
                  ],
                ),
                const SizedBox(height: 12),

                // Mode Switch: Curated Spots vs Custom Spot
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      _ModePill(
                        label: 'Explore Spots (${sortedCatalog.length})',
                        active: tabMode == 0,
                        onTap: () => setModal(() => tabMode = 0),
                      ),
                      _ModePill(
                        label: 'Custom Spot',
                        active: tabMode == 1,
                        onTap: () => setModal(() => tabMode = 1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Day Selector Strip
                SizedBox(
                  height: 32,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: trip.days,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final d = idx + 1;
                      final active = selectedDay == d;
                      return InkWell(
                        onTap: () => setModal(() => selectedDay = d),
                        borderRadius: BorderRadius.circular(999),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                          decoration: BoxDecoration(
                            color: active ? AppColors.sageDark : AppColors.sageSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Add to Day $d',
                            style: TextStyle(
                              color: active ? Colors.white : AppColors.sageDark,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),

                if (tabMode == 0) ...[
                  TextField(
                    controller: searchCtrl,
                    style: const TextStyle(color: AppColors.ink, fontSize: 13),
                    onChanged: (v) => setModal(() => query = v),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.sage, size: 19),
                      hintText: 'Search picnic spots, forts, cafes in $city...',
                      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                      filled: true,
                      fillColor: AppColors.bg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ('ALL', 'All'),
                        ('PICNIC', 'Picnic Spots'),
                        ('ADVENTURE', 'Adventure'),
                        ('HERITAGE', 'Sightseeing'),
                        ('FOOD', 'Food & Cafes'),
                      ].map((pair) {
                        final active = categoryFilter == pair.$1;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(pair.$2),
                            selected: active,
                            selectedColor: AppColors.sage,
                            backgroundColor: AppColors.bg,
                            side: BorderSide(color: active ? AppColors.sage : AppColors.border),
                            labelStyle: TextStyle(
                              color: active ? Colors.white : AppColors.ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                            onSelected: (_) => setModal(() => categoryFilter = pair.$1),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.explore_off_outlined, color: AppColors.muted, size: 32),
                                const SizedBox(height: 8),
                                Text(
                                  'No matching spots in $city',
                                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => setModal(() => tabMode = 1),
                                  child: const Text('Create Custom Spot Instead', style: TextStyle(color: AppColors.sage, fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              final spot = filtered[idx];
                              final alreadyAdded = existingTitles.contains(spot.title.toLowerCase());
                              return Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: AppColors.bg,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: spot.category == ActivityCategory.picnic
                                        ? AppColors.sage.withValues(alpha: 0.35)
                                        : AppColors.border,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: SmartPlaceImage(
                                        placeQuery: PlaceMediaService.cleanPlaceTitle(spot.title),
                                        cityHint: trip.destination,
                                        fallbackAsset: TripSeedData.imageForDestination(trip.destination, category: spot.category),
                                        width: 62,
                                        height: 68,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: spot.category == ActivityCategory.picnic
                                                      ? AppColors.sage.withValues(alpha: 0.14)
                                                      : Colors.white,
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  spot.category == ActivityCategory.picnic ? 'Picnic Spot' : spot.category.label,
                                                  style: TextStyle(
                                                    color: spot.category == ActivityCategory.picnic ? AppColors.sageDark : AppColors.muted,
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                spot.timeSlot,
                                                style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600),
                                              ),
                                              const Spacer(),
                                              Text(
                                                '₹${spot.estimatedCost.toStringAsFixed(0)}',
                                                style: const TextStyle(color: AppColors.sage, fontSize: 13, fontWeight: FontWeight.w900),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            spot.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w800),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${spot.location} · ${spot.insiderTip}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: AppColors.muted, fontSize: 10.5, height: 1.28),
                                          ),
                                          const SizedBox(height: 7),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              InkWell(
                                                onTap: () => showPlaceReviewSheet(
                                                  context: ctx,
                                                  activity: spot,
                                                  destination: trip.destination,
                                                ),
                                                borderRadius: BorderRadius.circular(999),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius: BorderRadius.circular(999),
                                                    border: Border.all(color: AppColors.border),
                                                  ),
                                                  child: const Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(Icons.play_circle_outline_rounded, size: 12, color: AppColors.sageDark),
                                                      SizedBox(width: 3),
                                                      Text(
                                                        'Review',
                                                        style: TextStyle(color: AppColors.sageDark, fontSize: 10.5, fontWeight: FontWeight.w700),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                onTap: () {
                                                  onAddActivity(
                                                    ItineraryActivity(
                                                      id: 'act-${DateTime.now().millisecondsSinceEpoch}-$idx',
                                                      day: selectedDay,
                                                      timeSlot: spot.timeSlot,
                                                      title: spot.title,
                                                      location: spot.location,
                                                      category: spot.category,
                                                      isOutdoor: spot.isOutdoor,
                                                      estimatedCost: spot.estimatedCost,
                                                      safetyScore: spot.safetyScore,
                                                      insiderTip: spot.insiderTip,
                                                    ),
                                                  );
                                                  Navigator.pop(ctx);
                                                },
                                                borderRadius: BorderRadius.circular(999),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                                  decoration: BoxDecoration(
                                                    color: alreadyAdded ? Colors.white : AppColors.sage,
                                                    borderRadius: BorderRadius.circular(999),
                                                    border: alreadyAdded ? Border.all(color: AppColors.sage) : null,
                                                  ),
                                                  child: Text(
                                                    alreadyAdded ? '+ Add Again' : '+ Add to Day $selectedDay',
                                                    style: TextStyle(
                                                      color: alreadyAdded ? AppColors.sage : Colors.white,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                    ),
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
                              );
                            },
                          ),
                  ),
                ] else ...[
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            key: const Key('custom_activity_title_input'),
                            controller: titleCtrl,
                            style: const TextStyle(color: AppColors.ink, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Spot / Activity Name (e.g., Van Vihar Picnic)',
                              hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                              filled: true,
                              fillColor: AppColors.bg,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: locationCtrl,
                                  style: const TextStyle(color: AppColors.ink, fontSize: 13),
                                  decoration: InputDecoration(
                                    hintText: 'Area in $city',
                                    hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                                    filled: true,
                                    fillColor: AppColors.bg,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 105,
                                child: TextField(
                                  controller: costCtrl,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
                                  decoration: InputDecoration(
                                    prefixText: '₹',
                                    filled: true,
                                    fillColor: AppColors.bg,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Text('Category', style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: ActivityCategory.values.map((cat) {
                              final active = customCategory == cat;
                              return ChoiceChip(
                                label: Text(cat == ActivityCategory.picnic ? 'Picnic Spot' : cat.label),
                                selected: active,
                                selectedColor: AppColors.sage,
                                backgroundColor: AppColors.sageSoft,
                                side: BorderSide.none,
                                labelStyle: TextStyle(
                                  color: active ? Colors.white : AppColors.ink,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                                onSelected: (_) => setModal(() {
                                  customCategory = cat;
                                  customIsOutdoor = cat != ActivityCategory.indoor;
                                }),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                          const Text('Time Slot', style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: ['08:30 AM', '10:30 AM', '02:30 PM', '05:00 PM', '07:30 PM'].map((slot) {
                              final active = customTimeSlot == slot;
                              return ChoiceChip(
                                label: Text(slot),
                                selected: active,
                                selectedColor: AppColors.sageDark,
                                backgroundColor: AppColors.bg,
                                side: BorderSide(color: active ? AppColors.sageDark : AppColors.border),
                                labelStyle: TextStyle(
                                  color: active ? Colors.white : AppColors.ink,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                                onSelected: (_) => setModal(() => customTimeSlot = slot),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Outdoor Spot (Weather Shielded)', style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w600)),
                              Switch(
                                value: customIsOutdoor,
                                activeThumbColor: AppColors.sage,
                                onChanged: (v) => setModal(() => customIsOutdoor = v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.sage,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 15),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                              ),
                              icon: const Icon(Icons.add_circle_outline, size: 18),
                              label: Text('Save to Day $selectedDay', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              onPressed: () {
                                final title = titleCtrl.text.trim();
                                if (title.isEmpty) return;
                                onAddActivity(
                                  ItineraryActivity(
                                    id: 'act-${DateTime.now().millisecondsSinceEpoch}',
                                    day: selectedDay,
                                    timeSlot: customTimeSlot,
                                    title: title,
                                    location: locationCtrl.text.trim().isEmpty ? city : locationCtrl.text.trim(),
                                    category: customCategory,
                                    isOutdoor: customIsOutdoor,
                                    estimatedCost: double.tryParse(costCtrl.text.trim()) ?? 350,
                                    safetyScore: customIsOutdoor ? 92 : 97,
                                    insiderTip: 'Custom ${customCategory.label.toLowerCase()} spot in $city; monitored by Weather Shield.',
                                  ),
                                );
                                Navigator.pop(ctx);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      );
    },
  );
}

class _ModePill extends StatelessWidget {
  const _ModePill({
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
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
