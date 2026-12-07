import 'package:flutter/material.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/widgets/animated_budget_ring.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class BookingsTab extends StatefulWidget {
  const BookingsTab({
    super.key,
    required this.trip,
    required this.totalSpent,
    required this.packingItems,
    required this.onTogglePacking,
    required this.onAddPacking,
    required this.onSyncN8nTicket,
  });

  final TripPlan trip;
  final double totalSpent;
  final List<PackingItem> packingItems;
  final void Function(String id) onTogglePacking;
  final void Function(String name, String category) onAddPacking;
  final Future<void> Function() onSyncN8nTicket;

  @override
  State<BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<BookingsTab> {
  final TextEditingController _packController = TextEditingController();
  bool _syncing = false;

  @override
  void dispose() {
    _packController.dispose();
    super.dispose();
  }

  void _openOpenClawWeatherSheet() {
    final trip = widget.trip;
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
                const Text(
                  'OpenClaw Live Weather Probe',
                  style: TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                ),
                SoftPillBadge(
                  label: trip.isDisruptionActive ? 'STORM ALERT' : 'CLEAR',
                  color: trip.isDisruptionActive ? AppColors.amber : AppColors.sage,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Target: IMD & Tourism Portal (${trip.destination})', style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('Forecast: ${trip.weatherStatus}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text('Risk Score: ${trip.weatherRiskScore}/100', style: const TextStyle(color: AppColors.sage, fontSize: 12, fontWeight: FontWeight.w700)),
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
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close Report'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final topPad = MediaQuery.of(context).padding.top;
    final packedCount = widget.packingItems.where((i) => i.checked).length;
    final totalPack = widget.packingItems.length;
    final packProgress = totalPack == 0 ? 0.0 : packedCount / totalPack;
    final budgetRatio = (widget.totalSpent / trip.totalBudget).clamp(0.0, 1.0);

    return ListView(
      padding: EdgeInsets.fromLTRB(20, topPad + 10, 20, 112),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trip to ${trip.destination.split(',').first}',
                  style: const TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                ),
                Text('${trip.days} Days · ${trip.members.length} Travelers', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
            SoftPillBadge(
              label: trip.isDisruptionActive ? 'Weather Alert' : 'On Schedule',
              color: trip.isDisruptionActive ? AppColors.amber : AppColors.sage,
              icon: Icons.notifications_active_outlined,
            ),
          ],
        ),

        const SizedBox(height: 16),

        GestureDetector(
          onTap: _openOpenClawWeatherSheet,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
              boxShadow: [BoxShadow(color: const Color(0xFF1A221B).withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: const BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(21)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('BOARDING PASS', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
                        child: const Row(
                          children: [
                            Text('On Time', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                            SizedBox(width: 4),
                            Icon(Icons.flight_takeoff, size: 12, color: Colors.white),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('NAGPUR', style: TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                              Text('NAG', style: TextStyle(color: AppColors.ink, fontSize: 24, fontWeight: FontWeight.w800)),
                              Text('08:40 AM', style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                            ],
                          ),
                          Column(
                            children: [
                              const Icon(Icons.flight_rounded, color: AppColors.sage, size: 22),
                              const SizedBox(height: 2),
                              Text(trip.flightDuration, style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(trip.destination.split(',').first.toUpperCase(), style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                              Text(trip.airportCode, style: const TextStyle(color: AppColors.ink, fontSize: 24, fontWeight: FontWeight.w800)),
                              const Text('10:35 AM', style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Divider(color: AppColors.border, height: 1),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const _TicketMeta(label: 'Flight', value: '6E-422'),
                          const _TicketMeta(label: 'Gate', value: 'A12'),
                          const _TicketMeta(label: 'Seat', value: '14A-D'),
                          SizedBox(width: 44, height: 44, child: CustomPaint(painter: _MiniQrPainter())),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        CleanCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(TripSeedData.imageForDestination(trip.destination), width: 64, height: 56, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Stay · Verified Resort', style: TextStyle(color: AppColors.muted, fontSize: 10.5)),
                    Text(trip.stayName, style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text('${trip.days} Days · ${trip.days - 1} Nights · Confirmed', style: const TextStyle(color: AppColors.sage, fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),

        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: _openOpenClawWeatherSheet,
                child: CleanCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: trip.isDisruptionActive ? AppColors.amber.withValues(alpha: 0.5) : AppColors.border,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Weather in ${trip.destination.split(',').first}', style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(trip.isDisruptionActive ? '${(trip.temperatureC - 5).clamp(2, 30)}°' : '${trip.temperatureC}°', style: const TextStyle(color: AppColors.ink, fontSize: 28, fontWeight: FontWeight.w800)),
                          Icon(
                            trip.isDisruptionActive ? Icons.thunderstorm_rounded : Icons.wb_sunny_rounded,
                            color: trip.isDisruptionActive ? AppColors.amber : const Color(0xFFF59E0B),
                            size: 32,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(trip.isDisruptionActive ? 'Heavy Rain Shielded' : 'OpenClaw Verified · Tap', style: const TextStyle(color: AppColors.muted, fontSize: 10.5)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CleanCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Budget Used', style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Center(
                      child: AnimatedBudgetRing(
                        progress: budgetRatio,
                        centerTitle: '${(budgetRatio * 100).round()}%',
                        centerSubtitle: '₹${(widget.totalSpent / 1000).toStringAsFixed(1)}k',
                        size: 74,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        CleanCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Packing Checklist', style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700)),
                  Text('$packedCount of $totalPack packed', style: const TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: packProgress,
                  minHeight: 7,
                  backgroundColor: AppColors.sageSoft,
                  valueColor: const AlwaysStoppedAnimation<Color>(AppColors.sage),
                ),
              ),
              const SizedBox(height: 12),
              ...widget.packingItems.map(
                (item) => InkWell(
                  onTap: () => widget.onTogglePacking(item.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Icon(
                          item.checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                          size: 18,
                          color: item.checked ? AppColors.sage : AppColors.muted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.name,
                            style: TextStyle(
                              color: item.checked ? AppColors.muted : AppColors.ink,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              decoration: item.checked ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                        if (item.weatherTriggered) const SoftPillBadge(label: 'Storm Gear', color: AppColors.amber),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _packController,
                      style: const TextStyle(color: AppColors.ink, fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'Add packing item...',
                        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                        filled: true,
                        fillColor: AppColors.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                      ),
                      onSubmitted: (v) {
                        if (v.trim().isNotEmpty) {
                          widget.onAddPacking(v.trim(), 'Essentials');
                          _packController.clear();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sageSoft,
                      foregroundColor: AppColors.sage,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      final v = _packController.text.trim();
                      if (v.isNotEmpty) {
                        widget.onAddPacking(v, 'Essentials');
                        _packController.clear();
                      }
                    },
                    child: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.sage,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          ),
          icon: Icon(_syncing ? Icons.sync : Icons.cloud_done_outlined, size: 18),
          label: Text(
            _syncing ? 'Syncing with n8n Cloud...' : 'Sync E-Ticket & Weather via n8n',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          onPressed: _syncing
              ? null
              : () async {
                  setState(() => _syncing = true);
                  await widget.onSyncN8nTicket();
                  if (mounted) setState(() => _syncing = false);
                },
        ),
      ],
    );
  }
}

class _TicketMeta extends StatelessWidget {
  const _TicketMeta({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 10)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800)),
      ],
    );
  }
}

class _MiniQrPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.ink;
    final cell = size.width / 7;
    const pattern = [
      [1, 1, 1, 0, 1, 1, 1],
      [1, 0, 1, 1, 1, 0, 1],
      [1, 1, 1, 0, 1, 1, 1],
      [0, 1, 0, 1, 0, 1, 0],
      [1, 1, 1, 1, 0, 1, 1],
      [1, 0, 1, 0, 1, 0, 1],
      [1, 1, 1, 0, 1, 1, 1],
    ];
    for (int r = 0; r < 7; r++) {
      for (int c = 0; c < 7; c++) {
        if (pattern[r][c] == 1) {
          canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell * 0.86, cell * 0.86), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
