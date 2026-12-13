import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

/// Visual Node-Edge Graph showing simplified Minimum-Cashflow transfers.
class DebtGraphVisualizer extends StatelessWidget {
  const DebtGraphVisualizer({
    super.key,
    required this.memberStats,
    required this.transfers,
  });

  final List<MemberSpendStat> memberStats;
  final List<SettlementTransfer> transfers;

  @override
  Widget build(BuildContext context) {
    if (memberStats.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      height: 210,
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: CustomPaint(
        painter: _DebtGraphPainter(
          memberStats: memberStats,
          transfers: transfers,
        ),
        child: const Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.all(10),
            child: SoftPillBadge(
              label: 'Live Cashflow Graph',
              color: AppColors.sageDark,
              icon: Icons.hub_outlined,
            ),
          ),
        ),
      ),
    );
  }
}

class _DebtGraphPainter extends CustomPainter {
  _DebtGraphPainter({
    required this.memberStats,
    required this.transfers,
  });

  final List<MemberSpendStat> memberStats;
  final List<SettlementTransfer> transfers;

  @override
  void paint(Canvas canvas, Size size) {
    final n = memberStats.length;
    if (n == 0) return;

    final center = Offset(size.width / 2, size.height / 2 + 12);
    final rx = math.min(size.width * 0.34, 128.0);
    final ry = math.min(size.height * 0.31, 66.0);
    final positions = <String, Offset>{};

    for (var i = 0; i < n; i++) {
      final angle = (-math.pi / 2) + (2 * math.pi * i / n);
      final pos = Offset(
        center.dx + rx * math.cos(angle),
        center.dy + ry * math.sin(angle),
      );
      positions[memberStats[i].name] = pos;
    }

    final arrowPaint = Paint()
      ..color = AppColors.sageDark
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    // Draw directed curved arrows for each simplified transfer
    for (final t in transfers) {
      final start = positions[t.from];
      final end = positions[t.to];
      if (start == null || end == null) continue;

      final dir = end - start;
      final dist = dir.distance;
      if (dist < 1) continue;
      final unit = dir / dist;
      const nodeRadius = 21.0;
      final p1 = start + unit * nodeRadius;
      final p2 = end - unit * (nodeRadius + 4);

      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final normal = Offset(-unit.dy, unit.dx);
      final ctrl = mid + normal * 18;

      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, p2.dx, p2.dy);
      canvas.drawPath(path, arrowPaint);

      // Arrowhead
      final tangent = (p2 - ctrl);
      final tLen = tangent.distance;
      if (tLen > 0) {
        final tUnit = tangent / tLen;
        final tNorm = Offset(-tUnit.dy, tUnit.dx);
        final head = Path()
          ..moveTo(p2.dx, p2.dy)
          ..lineTo(p2.dx - tUnit.dx * 8 + tNorm.dx * 4, p2.dy - tUnit.dy * 8 + tNorm.dy * 4)
          ..lineTo(p2.dx - tUnit.dx * 8 - tNorm.dx * 4, p2.dy - tUnit.dy * 8 - tNorm.dy * 4)
          ..close();
        canvas.drawPath(head, Paint()..color = AppColors.sageDark);
      }

      // Amount label on curve
      final tp = TextPainter(
        text: TextSpan(
          text: '₹${t.amount.toStringAsFixed(0)}',
          style: const TextStyle(
            color: AppColors.sageDark,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            backgroundColor: Color(0xFFF6F7F4),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(ctrl.dx - tp.width / 2, ctrl.dy - tp.height / 2));
    }

    // Draw member nodes
    for (final stat in memberStats) {
      final pos = positions[stat.name]!;
      final color = stat.netBalance > 1
          ? AppColors.emerald
          : (stat.netBalance < -1 ? AppColors.coral : AppColors.muted);

      canvas.drawCircle(
        pos,
        20,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        pos,
        20,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );

      final initial = stat.name.isNotEmpty ? stat.name[0].toUpperCase() : '?';
      final initialTp = TextPainter(
        text: TextSpan(
          text: initial,
          style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      initialTp.paint(canvas, Offset(pos.dx - initialTp.width / 2, pos.dy - initialTp.height / 2));

      final nameTp = TextPainter(
        text: TextSpan(
          text: stat.name,
          style: const TextStyle(color: AppColors.ink, fontSize: 9.5, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      nameTp.paint(canvas, Offset(pos.dx - nameTp.width / 2, pos.dy + 22));
    }
  }

  @override
  bool shouldRepaint(covariant _DebtGraphPainter oldDelegate) {
    return oldDelegate.memberStats != memberStats || oldDelegate.transfers != transfers;
  }
}

/// Modal to collect initial Trip Kitty / Pool Deposits (either equal from all 4 or individual).
Future<void> showTripKittyDepositSheet({
  required BuildContext context,
  required List<String> members,
  required String currentTreasurer,
  required void Function(String treasurer) onTreasurerChanged,
  required void Function(TripExpense deposit) onAddDeposit,
}) {
  final perHeadCtrl = TextEditingController(text: '3000');
  final singleAmtCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  String selectedMember = members.isNotEmpty ? members.first : 'Utkarsh';
  String treasurer = currentTreasurer;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModal) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
        padding: EdgeInsets.fromLTRB(
          22,
          20,
          22,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Trip Kitty · Collect Pool Fund',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'serif',
                      ),
                    ),
                  ),
                  SoftPillBadge(
                    label: '${members.length} Members',
                    color: AppColors.sageDark,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Track who deposited how much cash/UPI into the common trip fund before or during the trip.',
                style: TextStyle(color: AppColors.muted, fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              const Text(
                'Kitty Held By (Treasurer)',
                style: TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: members.map((m) {
                  final active = treasurer == m;
                  return ChoiceChip(
                    label: Text(m),
                    selected: active,
                    selectedColor: AppColors.sageDark,
                    backgroundColor: AppColors.sageSoft,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : AppColors.ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) {
                      setModal(() => treasurer = m);
                      onTreasurerChanged(m);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.sageSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '1-Tap Equal Collection (All Squad)',
                      style: TextStyle(color: AppColors.sageDark, fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('kitty_equal_amount_input'),
                            controller: perHeadCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              isDense: true,
                              prefixText: '₹ ',
                              hintText: '3000',
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: AppColors.border),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('kitty_collect_all_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.sageDark,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            final amt = double.tryParse(perHeadCtrl.text.trim()) ?? 0;
                            if (amt <= 0) return;
                            for (final m in members) {
                              onAddDeposit(
                                SettlementEngine.createPoolDepositExpense(
                                  member: m,
                                  amount: amt,
                                  note: 'Equal kitty contribution (held by $treasurer)',
                                ),
                              );
                            }
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Collect from ${members.length}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Or Log Individual Deposit (Unequal / Top-up)',
                style: TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: members.map((m) {
                  final active = selectedMember == m;
                  return ChoiceChip(
                    label: Text(m),
                    selected: active,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.bg,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : AppColors.ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) => setModal(() => selectedMember = m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const Key('kitty_single_amount_input'),
                      controller: singleAmtCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Amount (₹)',
                        hintText: '2000',
                        filled: true,
                        fillColor: AppColors.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: noteCtrl,
                      decoration: InputDecoration(
                        labelText: 'Mode / UTR Note',
                        hintText: 'UPI / Cash',
                        filled: true,
                        fillColor: AppColors.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('kitty_single_add_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.savings_outlined, size: 18),
                  label: Text(
                    'Add Deposit for $selectedMember',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () {
                    final amt = double.tryParse(singleAmtCtrl.text.trim()) ?? 0;
                    if (amt <= 0) return;
                    onAddDeposit(
                      SettlementEngine.createPoolDepositExpense(
                        member: selectedMember,
                        amount: amt,
                        note: noteCtrl.text.trim().isEmpty
                            ? 'Deposited to $treasurer'
                            : noteCtrl.text.trim(),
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
    ),
  );
}

/// Complete Zero-Dispute Final Audit Sheet ("Last Me Koi Kuch Bol Na Sake").
Future<void> showZeroDisputeAuditSheet({
  required BuildContext context,
  required String destination,
  required List<String> members,
  required List<TripExpense> expenses,
  required List<MemberSpendStat> memberStats,
  required List<SettlementTransfer> transfers,
  required PoolSummary pool,
  required bool isLocked,
  required VoidCallback? onToggleLock,
}) {
  final placeStats = SettlementEngine.computePlaceStats(expenses);
  final nonDepositExpenses = expenses.where((e) => !e.isSettlement && !e.isPoolDeposit).toList();
  final totalSpend = nonDepositExpenses.fold<double>(0, (s, e) => s + e.amount);
  final verifiedCount = nonDepositExpenses.where((e) => e.verifiedBy.length >= 2 || e.receiptBytes != null || e.receiptNote.isNotEmpty).length;
  final auditReport = SettlementEngine.buildZeroDisputeAuditReport(
    destination: destination,
    members: members,
    expenses: expenses,
    transfers: transfers,
    poolTreasurer: pool.treasurer,
  );

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
      padding: EdgeInsets.fromLTRB(22, 18, 22, MediaQuery.of(ctx).padding.bottom + 22),
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Zero-Dispute Trip Audit',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'serif',
                    ),
                  ),
                ),
                SoftPillBadge(
                  label: isLocked ? 'Locked Hisaab' : '$verifiedCount/${nonDepositExpenses.length} Proofed',
                  color: isLocked ? AppColors.emerald : AppColors.sageDark,
                  icon: isLocked ? Icons.lock_rounded : Icons.verified_outlined,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Complete proof of who deposited, where money was spent, and exact final settlement for $destination.',
              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
            const SizedBox(height: 12),

            // Top Metrics
            Row(
              children: [
                Expanded(
                  child: _AuditBox(
                    label: 'Total Trip Spend',
                    value: '₹${totalSpend.toStringAsFixed(0)}',
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _AuditBox(
                    label: 'Kitty Jama',
                    value: '₹${pool.totalCollected.toStringAsFixed(0)}',
                    color: AppColors.sageDark,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _AuditBox(
                    label: 'Kitty Cash Left',
                    value: '₹${pool.cashRemaining.toStringAsFixed(0)}',
                    color: pool.cashRemaining >= 0 ? AppColors.emerald : AppColors.coral,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),
            const Text(
              '1. Member-Wise Ledger (Jama + Paid vs Share)',
              style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ...memberStats.map((s) {
              final netColor = s.netBalance > 1
                  ? AppColors.emerald
                  : (s.netBalance < -1 ? AppColors.coral : AppColors.muted);
              final netLabel = s.netBalance > 1
                  ? 'Gets +₹${s.netBalance.toStringAsFixed(0)}'
                  : (s.netBalance < -1 ? 'Owes -₹${(-s.netBalance).toStringAsFixed(0)}' : 'Settled');
              return Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(s.name, style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800)),
                        SoftPillBadge(label: netLabel, color: netColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Kitty Jama: ₹${s.poolDeposited.toStringAsFixed(0)} · Direct Paid: ₹${s.directPaid.toStringAsFixed(0)} · Fair Share: ₹${s.shareTotal.toStringAsFixed(0)}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 10.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              );
            }),

            if (placeStats.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                '2. Where Money Was Spent (Kahan Kitna Kharch)',
                style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ...placeStats.map((p) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 16, color: AppColors.sageDark),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.place, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                            Text('${p.topCategory} · ${p.expenseCount} bill${p.expenseCount > 1 ? 's' : ''}',
                                style: const TextStyle(color: AppColors.muted, fontSize: 10)),
                          ],
                        ),
                      ),
                      Text(
                        '₹${p.totalAmount.toStringAsFixed(0)}',
                        style: const TextStyle(color: AppColors.sageDark, fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                );
              }),
            ],

            const SizedBox(height: 12),
            Row(
              children: [
                if (onToggleLock != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isLocked ? AppColors.amber : AppColors.sageDark,
                        side: BorderSide(color: isLocked ? AppColors.amber : AppColors.sageDark),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      icon: Icon(isLocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded, size: 16),
                      label: Text(
                        isLocked ? 'Unlock Hisaab' : 'Lock Hisaab',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      onPressed: () {
                        onToggleLock();
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('copy_audit_report_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sage,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    icon: const Icon(Icons.copy_all_rounded, size: 17),
                    label: const Text('Copy Full Proof', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: auditReport));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Full Zero-Dispute Trip Audit copied for WhatsApp!')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _AuditBox extends StatelessWidget {
  const _AuditBox({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 9.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(color: color, fontSize: 13.5, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }
}
