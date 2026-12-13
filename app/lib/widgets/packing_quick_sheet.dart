import 'package:flutter/material.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

Future<void> showPackingQuickSheet({
  required BuildContext context,
  required String destination,
  required List<PackingItem> packingItems,
  required void Function(String id) onTogglePacking,
  required void Function(String name, String category) onAddPacking,
  VoidCallback? onOpenAlarmSheet,
  VoidCallback? onOpenFullBookings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _PackingQuickSheet(
      destination: destination,
      initialItems: packingItems,
      onTogglePacking: onTogglePacking,
      onAddPacking: onAddPacking,
      onOpenAlarmSheet: onOpenAlarmSheet,
      onOpenFullBookings: onOpenFullBookings,
    ),
  );
}

class _PackingQuickSheet extends StatefulWidget {
  const _PackingQuickSheet({
    required this.destination,
    required this.initialItems,
    required this.onTogglePacking,
    required this.onAddPacking,
    this.onOpenAlarmSheet,
    this.onOpenFullBookings,
  });

  final String destination;
  final List<PackingItem> initialItems;
  final void Function(String id) onTogglePacking;
  final void Function(String name, String category) onAddPacking;
  final VoidCallback? onOpenAlarmSheet;
  final VoidCallback? onOpenFullBookings;

  @override
  State<_PackingQuickSheet> createState() => _PackingQuickSheetState();
}

class _PackingQuickSheetState extends State<_PackingQuickSheet> {
  final TextEditingController _addCtrl = TextEditingController();
  late List<PackingItem> _items;

  static const _quickSuggestions = [
    ('Phone Charger', 'Electronics'),
    ('Power Bank', 'Electronics'),
    ('Tickets & ID', 'Documents'),
    ('Medicines', 'Essentials'),
    ('Water Bottle', 'Essentials'),
  ];

  @override
  void initState() {
    super.initState();
    _items = List<PackingItem>.from(widget.initialItems);
  }

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    setState(() {
      _items = _items
          .map((p) => p.id == id ? p.copyWith(checked: !p.checked) : p)
          .toList();
    });
    widget.onTogglePacking(id);
  }

  void _addItem(String rawName, [String category = 'Essentials']) {
    final name = rawName.trim();
    if (name.isEmpty) return;
    setState(() {
      _items = [
        PackingItem(
          id: 'pk-local-${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          category: category,
          checked: false,
        ),
        ..._items,
      ];
    });
    widget.onAddPacking(name, category);
    _addCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final packedCount = _items.where((i) => i.checked).length;
    final total = _items.length;
    final unpackedCount = total - packedCount;
    final progress = total == 0 ? 0.0 : packedCount / total;
    final existingNames = _items.map((i) => i.name.toLowerCase()).toSet();
    final availableSuggestions = _quickSuggestions
        .where((s) => !existingNames.contains(s.$1.toLowerCase()))
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.52,
      maxChildSize: 0.94,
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
        child: ListView(
          controller: scrollController,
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
                  child: const Icon(Icons.backpack_outlined, color: AppColors.sage, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Packing Checklist',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${widget.destination} · $packedCount of $total packed',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                SoftPillBadge(
                  label: '${(progress * 100).round()}%',
                  color: unpackedCount == 0 ? AppColors.emerald : AppColors.sage,
                  backgroundColor: AppColors.sageSoft,
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: AppColors.bg,
                valueColor: AlwaysStoppedAnimation<Color>(
                  unpackedCount == 0 ? AppColors.emerald : AppColors.sage,
                ),
              ),
            ),
            if (unpackedCount > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.amber.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active_outlined, size: 17, color: AppColors.amber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        packedCount == 0
                            ? 'Abhi kuch packed nahi hai! Departure alarm lagane par bhi reminder bajega.'
                            : '$unpackedCount items baaki hain — check karke pack karein ya alarm lagayein.',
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
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _addCtrl,
                    style: const TextStyle(color: AppColors.ink, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Add item (e.g. Charger, ID, Jacket)...',
                      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                      filled: true,
                      fillColor: AppColors.bg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                        borderSide: const BorderSide(color: AppColors.sage, width: 1.4),
                      ),
                    ),
                    onSubmitted: (v) => _addItem(v),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _addItem(_addCtrl.text),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            if (availableSuggestions.isNotEmpty) ...[
              const SizedBox(height: 9),
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: availableSuggestions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, idx) {
                    final s = availableSuggestions[idx];
                    return ActionChip(
                      label: Text('+ ${s.$1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      backgroundColor: AppColors.bg,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: () => _addItem(s.$1, s.$2),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (_items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'Packing list empty hai. Upar se items add karein!',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ),
              )
            else
              ..._items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    onTap: () => _toggle(item.id),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: item.checked ? AppColors.sageSoft.withValues(alpha: 0.6) : AppColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: item.checked ? AppColors.sage.withValues(alpha: 0.35) : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            item.checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                            color: item.checked ? AppColors.sage : AppColors.muted,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.name,
                              style: TextStyle(
                                color: item.checked ? AppColors.muted : AppColors.ink,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                decoration: item.checked ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                          if (item.weatherTriggered)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.amber.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Weather',
                                style: TextStyle(
                                  color: AppColors.amber,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          Text(
                            item.category,
                            style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.onOpenFullBookings != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onOpenFullBookings!.call();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.confirmation_number_outlined, size: 16, color: AppColors.sage),
                      label: const Text('Bookings Tab', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                if (widget.onOpenFullBookings != null && widget.onOpenAlarmSheet != null)
                  const SizedBox(width: 10),
                if (widget.onOpenAlarmSheet != null)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onOpenAlarmSheet!.call();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sage,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.alarm_add_rounded, size: 17),
                      label: const Text('Set Trip Alarm', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
