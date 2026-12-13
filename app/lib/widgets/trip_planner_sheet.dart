import 'package:flutter/material.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

typedef TripPlanSubmitCallback = void Function({
  required String destination,
  required int days,
  required double budget,
  required String vibe,
});

void showTripPlannerSheet({
  required BuildContext context,
  required UserRole role,
  required TripPlan currentTrip,
  required TripPlanSubmitCallback onGenerateNewTrip,
  VoidCallback? onRemoveDestination,
  String? initialDestination,
}) {
  final startingDest = (initialDestination != null && initialDestination.trim().isNotEmpty)
      ? initialDestination.trim()
      : currentTrip.destination;
  final customDestCtrl = TextEditingController(text: initialDestination ?? '');
  String dest = startingDest;
  double budget = currentTrip.totalBudget.clamp(8000, 80000).toDouble();
  int days = currentTrip.days.clamp(2, 7);
  String vibe = TripSeedData.availableVibes.contains(currentTrip.vibe)
      ? currentTrip.vibe
      : TripSeedData.availableVibes.first;
  final canRemove = onRemoveDestination != null && currentTrip.destination.trim().isNotEmpty;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModal) {
          return Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
            padding: EdgeInsets.only(
              left: 22,
              right: 22,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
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
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Plan Any Destination',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'serif',
                        ),
                      ),
                      if (canRemove)
                        InkWell(
                          key: const Key('remove_destination_button'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            Navigator.pop(ctx);
                            onRemoveDestination();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.coral.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.coral.withValues(alpha: 0.4)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.delete_outline_rounded, size: 14, color: AppColors.coral),
                                SizedBox(width: 4),
                                Text(
                                  'Remove',
                                  style: TextStyle(
                                    color: AppColors.coral,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        const SoftPillBadge(label: 'RAG + MCP', color: AppColors.sage),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Type any city or pick a destination below — itinerary, packing & guides adapt automatically.',
                    style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('trip_planner_destination_input'),
                    controller: customDestCtrl,
                    style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w600),
                    onChanged: (v) {
                      setModal(() {
                        if (v.trim().isNotEmpty) {
                          dest = v.trim();
                        }
                      });
                    },
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.place_outlined, color: AppColors.sage, size: 19),
                      suffixIcon: customDestCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
                              onPressed: () => setModal(() {
                                customDestCtrl.clear();
                              }),
                            )
                          : null,
                      hintText: 'Enter any city (e.g., Ladakh, Kerala, Ooty, Pune)...',
                      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                      filled: true,
                      fillColor: AppColors.bg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Popular Destinations',
                    style: TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: TripSeedData.popularDestinations.map((place) {
                        final active = dest.toLowerCase() == place.toLowerCase();
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(place),
                            selected: active,
                            selectedColor: AppColors.sage,
                            backgroundColor: AppColors.sageSoft,
                            side: BorderSide.none,
                            labelStyle: TextStyle(
                              color: active ? Colors.white : AppColors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 11.5,
                            ),
                            onSelected: (_) => setModal(() {
                              dest = place;
                              customDestCtrl.text = place;
                            }),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Travel Vibe',
                    style: TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: TripSeedData.availableVibes.map((item) {
                        final active = vibe == item;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(item),
                            selected: active,
                            selectedColor: AppColors.sageDark,
                            backgroundColor: AppColors.bg,
                            side: BorderSide(color: active ? AppColors.sageDark : AppColors.border),
                            labelStyle: TextStyle(
                              color: active ? Colors.white : AppColors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                            ),
                            onSelected: (_) => setModal(() => vibe = item),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Duration: $days Days', style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w600)),
                      Text('Budget: ₹${budget.toStringAsFixed(0)}', style: const TextStyle(color: AppColors.sage, fontSize: 13, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  Slider(
                    value: days.toDouble(),
                    min: 2,
                    max: 7,
                    divisions: 5,
                    activeColor: AppColors.sage,
                    onChanged: (v) => setModal(() => days = v.round()),
                  ),
                  Slider(
                    value: budget,
                    min: 8000,
                    max: 80000,
                    divisions: 18,
                    activeColor: AppColors.sage,
                    onChanged: (v) => setModal(() => budget = v),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('build_smart_itinerary_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sage,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: Text(
                        'Build Plan for ${(customDestCtrl.text.trim().isEmpty ? dest : customDestCtrl.text.trim()).split(',').first}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      onPressed: () {
                        final chosen = customDestCtrl.text.trim().isEmpty ? dest : customDestCtrl.text.trim();
                        Navigator.pop(ctx);
                        onGenerateNewTrip(destination: chosen, days: days, budget: budget, vibe: vibe);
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
