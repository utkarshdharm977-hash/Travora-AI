import 'package:flutter/material.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class RagTab extends StatefulWidget {
  const RagTab({
    super.key,
    required this.guides,
    required this.role,
    required this.currentDestination,
    required this.onAddGuide,
  });

  final List<InsiderGuide> guides;
  final UserRole role;
  final String currentDestination;
  final void Function(InsiderGuide guide) onAddGuide;

  @override
  State<RagTab> createState() => _RagTabState();
}

class _RagTabState extends State<RagTab> {
  String _query = '';
  String _filterType = 'ALL';

  String get _currentCity => widget.currentDestination.split(',').first.trim();

  void _openAddGuideSheet() {
    if (widget.role == UserRole.guest) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guest role cannot ingest new RAG guides.')),
      );
      return;
    }

    final titleCtrl = TextEditingController();
    final destCtrl = TextEditingController(text: _currentCity);
    final summaryCtrl = TextEditingController();
    final adviceCtrl = TextEditingController();
    String type = 'SCAM_ALERT';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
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
              const Text(
                'Ingest New RAG Insider Tip',
                style: TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'serif'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: destCtrl,
                      style: const TextStyle(color: AppColors.ink, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'City (e.g. Goa)',
                        filled: true,
                        fillColor: AppColors.bg,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: type,
                    dropdownColor: AppColors.card,
                    items: const [
                      DropdownMenuItem(value: 'SCAM_ALERT', child: Text('Scam Alert', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: 'HIDDEN_GEM', child: Text('Hidden Gem', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: 'PERMIT_RULE', child: Text('Permit Rule', style: TextStyle(fontSize: 12))),
                    ],
                    onChanged: (v) {
                      if (v != null) setModal(() => type = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: AppColors.ink, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Title (e.g., Night Taxi Meter Overcharge)',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: summaryCtrl,
                maxLines: 2,
                style: const TextStyle(color: AppColors.ink, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'What happens / warning details...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: adviceCtrl,
                style: const TextStyle(color: AppColors.ink, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Safe action advice...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () {
                    final title = titleCtrl.text.trim();
                    final summary = summaryCtrl.text.trim();
                    if (title.isEmpty || summary.isEmpty) return;
                    widget.onAddGuide(
                      InsiderGuide(
                        id: 'rag-${DateTime.now().millisecondsSinceEpoch}',
                        destination: destCtrl.text.trim().isEmpty ? 'India' : destCtrl.text.trim(),
                        title: title,
                        type: type,
                        summary: summary,
                        actionAdvice: adviceCtrl.text.trim().isEmpty ? 'Verify official tariff before paying.' : adviceCtrl.text.trim(),
                        sourceRef: 'rag/community_indexed.md · 98% match',
                        tags: title.toLowerCase().split(RegExp(r'\s+')).take(4).toList(),
                      ),
                    );
                    Navigator.pop(ctx);
                  },
                  child: const Text('Embed into RAG Vector KB', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final cityLower = _currentCity.toLowerCase();
    final filtered = widget.guides.where((g) {
      final typeMatch = _filterType == 'ALL'
          ? true
          : _filterType == 'THIS_TRIP'
              ? g.destination.toLowerCase().contains(cityLower) || cityLower.contains(g.destination.toLowerCase())
              : g.type == _filterType;
      final hay = '${g.destination} ${g.title} ${g.summary} ${g.tags.join(' ')}'.toLowerCase();
      final queryMatch = q.isEmpty || q.split(RegExp(r'\s+')).any((word) => hay.contains(word));
      return typeMatch && queryMatch;
    }).toList()
      ..sort((a, b) {
        final aMatch = a.destination.toLowerCase().contains(cityLower) || cityLower.contains(a.destination.toLowerCase());
        final bMatch = b.destination.toLowerCase().contains(cityLower) || cityLower.contains(b.destination.toLowerCase());
        if (aMatch == bMatch) return 0;
        return aMatch ? -1 : 1;
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Local Insider & Scam-Shield',
                    style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  InkWell(
                    onTap: _openAddGuideSheet,
                    borderRadius: BorderRadius.circular(999),
                    child: const SoftPillBadge(label: '+ Add Tip', color: AppColors.sage),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Verified scam warnings, permit rules & hidden food gems.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              TextField(
                style: const TextStyle(color: AppColors.ink, fontSize: 13),
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.sage, size: 19),
                  hintText: 'Search "scooter scam", "manali permit", "food"...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                  filled: true,
                  fillColor: AppColors.bg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  ('ALL', 'All'),
                  ('THIS_TRIP', _currentCity),
                  ('SCAM_ALERT', 'Scam Alerts'),
                  ('HIDDEN_GEM', 'Hidden Gems'),
                  ('PERMIT_RULE', 'Permits'),
                ].map((pair) {
                  final active = _filterType == pair.$1;
                  return ChoiceChip(
                    label: Text(pair.$2),
                    selected: active,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.sageSoft,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : AppColors.ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _filterType = pair.$1),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          CleanCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No local guides indexed yet for $_currentCity',
                  style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tip: Verify meter fares, ask for official GST receipts, and add a local tip below for your squad.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text('Add Tip for $_currentCity'),
                  onPressed: _openAddGuideSheet,
                ),
              ],
            ),
          )
        else
          ...filtered.map((guide) {
          final color = guide.type == 'SCAM_ALERT'
              ? AppColors.coral
              : guide.type == 'PERMIT_RULE'
                  ? AppColors.amber
                  : AppColors.sage;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CleanCard(
              borderColor: color.withValues(alpha: 0.25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SoftPillBadge(label: guide.type.replaceAll('_', ' '), color: color),
                      Text(guide.destination, style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(guide.title, style: const TextStyle(color: AppColors.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(guide.summary, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.sageSoft, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.verified_user_outlined, size: 15, color: color),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(guide.actionAdvice, style: const TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(guide.sourceRef, style: const TextStyle(color: AppColors.muted, fontFamily: 'monospace', fontSize: 10)),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
