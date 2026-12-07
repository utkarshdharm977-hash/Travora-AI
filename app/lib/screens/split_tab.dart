import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class SplitTab extends StatefulWidget {
  const SplitTab({
    super.key,
    required this.members,
    required this.expenses,
    required this.role,
    required this.onAddExpense,
    required this.onSendSettlementToN8n,
  });

  final List<String> members;
  final List<TripExpense> expenses;
  final UserRole role;
  final void Function(TripExpense expense) onAddExpense;
  final Future<void> Function(List<SettlementTransfer> transfers) onSendSettlementToN8n;

  @override
  State<SplitTab> createState() => _SplitTabState();
}

class _SplitTabState extends State<SplitTab> {
  final TextEditingController _nlController = TextEditingController();
  bool _sendingN8n = false;

  @override
  void dispose() {
    _nlController.dispose();
    super.dispose();
  }

  void _submitNaturalExpense([String? preset]) {
    if (widget.role == UserRole.guest) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guest role is read-only. Switch to Member or Organizer.')),
      );
      return;
    }

    final text = preset ?? _nlController.text;
    if (text.trim().isEmpty) return;

    final parsed = SettlementEngine.parseNaturalExpense(
      input: text,
      members: widget.members,
    );
    widget.onAddExpense(parsed);
    if (preset == null) _nlController.clear();
  }

  void _showUpiSheet(SettlementTransfer transfer) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(22),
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
                    '1-Tap UPI Settlement',
                    style: TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                  ),
                  SoftPillBadge(label: 'Min-Cashflow', color: AppColors.sage),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '${transfer.from}  →  ${transfer.to}',
                style: const TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Amount: ₹${transfer.amount.toStringAsFixed(0)}',
                style: const TextStyle(color: AppColors.sage, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  transfer.upiDeepLink,
                  style: const TextStyle(color: AppColors.sageDark, fontFamily: 'monospace', fontSize: 11),
                ),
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
                  icon: const Icon(Icons.copy, size: 17),
                  label: const Text('Copy UPI Payment Link', style: TextStyle(fontWeight: FontWeight.w700)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: transfer.upiDeepLink));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('UPI deep link copied! Ready for GPay / PhonePe.')),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final transfers = SettlementEngine.calculateMinTransfers(
      members: widget.members,
      expenses: widget.expenses,
    );
    final total = widget.expenses.fold<double>(0, (sum, e) => sum + e.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Natural Language Quick Split
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Quick Expense Split',
                    style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  SoftPillBadge(label: 'Graph Algo', color: AppColors.sage),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Type naturally like "Dinner 1800 paid by Rohan" to auto-split.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nlController,
                      style: const TextStyle(color: AppColors.ink, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'e.g. Petrol 1200 paid by Rohan',
                        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                        filled: true,
                        fillColor: AppColors.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                      ),
                      onSubmitted: (_) => _submitNaturalExpense(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sage,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => _submitNaturalExpense(),
                    child: const Icon(Icons.add, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  'Cab 680 paid by Aman',
                  'Cafe 1400 paid by Utkarsh',
                  'Tickets 2000 paid by Priya',
                ].map((preset) {
                  return ActionChip(
                    label: Text(preset, style: const TextStyle(fontSize: 11, color: AppColors.ink)),
                    backgroundColor: AppColors.sageSoft,
                    side: BorderSide.none,
                    onPressed: () => _submitNaturalExpense(preset),
                  );
                }).toList(),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Greedy Min-Cashflow Settlement Card
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Minimum-Transfer Settlement',
                        style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Fewest UPI transfers to settle group',
                        style: TextStyle(color: AppColors.muted, fontSize: 11),
                      ),
                    ],
                  ),
                  Text(
                    '₹${total.toStringAsFixed(0)}',
                    style: const TextStyle(color: AppColors.sage, fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (transfers.isEmpty)
                const Text('All settled up! Zero pending transfers.', style: TextStyle(color: AppColors.sage))
              else
                ...transfers.map(
                  (t) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: AppColors.sageSoft,
                          child: Text(t.from[0], style: const TextStyle(color: AppColors.sage, fontWeight: FontWeight.w800, fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${t.from} pays ${t.to}',
                            style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          '₹${t.amount.toStringAsFixed(0)}',
                          style: const TextStyle(color: AppColors.sage, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _showUpiSheet(t),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.sage,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text('UPI Pay', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.sage,
                    side: BorderSide(color: AppColors.sage.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: Icon(_sendingN8n ? Icons.sync : Icons.send_outlined, size: 16),
                  label: Text(_sendingN8n ? 'Sending to n8n...' : 'Send Split Summary via n8n'),
                  onPressed: _sendingN8n
                      ? null
                      : () async {
                          setState(() => _sendingN8n = true);
                          await widget.onSendSettlementToN8n(transfers);
                          if (mounted) setState(() => _sendingN8n = false);
                        },
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),
        const Text('Recent Expenses', style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ...widget.expenses.map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: CleanCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              borderRadius: 16,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.sageSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.receipt_long_outlined, color: AppColors.sage, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.title, style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700)),
                        Text(
                          'Paid by ${e.paidBy} · ${e.category} · ${e.timestampLabel}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Text('₹${e.amount.toStringAsFixed(0)}', style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
