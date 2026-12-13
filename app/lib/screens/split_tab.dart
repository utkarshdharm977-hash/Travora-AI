import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/scam_rag_engine.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:tripcraft_ai/widgets/split_advanced_sheets.dart';

enum _CustomSplitMode { equal, exact, percent, shares }

class SplitTab extends StatefulWidget {
  const SplitTab({
    super.key,
    required this.members,
    required this.expenses,
    required this.role,
    required this.onAddExpense,
    required this.onSendSettlementToN8n,
    this.destination = 'Goa, India',
    this.totalBudget = 24000,
    this.activeUserName = 'Utkarsh',
    this.whatsappPhone = '',
    this.onUpdateExpense,
    this.onDeleteExpense,
    this.onAddMember,
    this.onRemoveMember,
  });

  final List<String> members;
  final List<TripExpense> expenses;
  final UserRole role;
  final String destination;
  final double totalBudget;
  final String activeUserName;
  final String whatsappPhone;
  final void Function(TripExpense expense) onAddExpense;
  final void Function(TripExpense expense)? onUpdateExpense;
  final void Function(String id)? onDeleteExpense;
  final void Function(String name)? onAddMember;
  final void Function(String name)? onRemoveMember;
  final Future<N8nDispatchResult> Function(List<SettlementTransfer> transfers)
      onSendSettlementToN8n;

  @override
  State<SplitTab> createState() => _SplitTabState();
}

class _SplitTabState extends State<SplitTab> {
  final TextEditingController _nlController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  bool _sendingN8n = false;
  String _selectedCategoryFilter = 'All';
  String? _selectedMemberFilter;
  String _searchQuery = '';
  String _nlPreviewText = '';
  int _analyticsMode = 0; // 0: Category Pulse, 1: Paid vs Fair Share, 2: Places
  bool _payFromKitty = false;
  bool _hisabLocked = false;
  String? _poolTreasurer;
  stt.SpeechToText? _speech;
  bool _isListening = false;
  final Map<String, String> _customMemberVpas = {};

  static const Map<String, Color> _categoryColors = {
    'Stay': Color(0xFF4B6F50),
    'Transport': Color(0xFFD97706),
    'Travel': Color(0xFFD97706),
    'Food': Color(0xFF2563EB),
    'Activity': Color(0xFF7C3AED),
    'Tickets': Color(0xFF7C3AED),
    'Shopping': Color(0xFFDB2777),
    'Kitty': Color(0xFF0D9488),
    'Settlement': Color(0xFF059669),
    'General': Color(0xFF6B756D),
  };

  static const Map<String, IconData> _categoryIcons = {
    'Stay': Icons.hotel_outlined,
    'Transport': Icons.directions_car_outlined,
    'Travel': Icons.flight_takeoff_rounded,
    'Food': Icons.restaurant_outlined,
    'Activity': Icons.local_activity_outlined,
    'Tickets': Icons.confirmation_number_outlined,
    'Shopping': Icons.shopping_bag_outlined,
    'Kitty': Icons.savings_outlined,
    'Settlement': Icons.verified_rounded,
    'General': Icons.receipt_long_outlined,
  };

  @override
  void initState() {
    super.initState();
    _nlController.addListener(_onNlChanged);
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _nlController.removeListener(_onNlChanged);
    _searchController.removeListener(_onSearchChanged);
    _nlController.dispose();
    _searchController.dispose();
    try {
      _speech?.stop();
    } catch (_) {}
    super.dispose();
  }

  void _onNlChanged() {
    final text = _nlController.text.trim();
    if (text.isEmpty) {
      if (_nlPreviewText.isNotEmpty) setState(() => _nlPreviewText = '');
      return;
    }
    final parsed = SettlementEngine.parseNaturalExpense(
      input: text,
      members: widget.members,
      forcePaidFromPool: _payFromKitty,
    );
    final next = parsed.isPoolDeposit
        ? 'Kitty Deposit · ₹${parsed.amount.toStringAsFixed(0)} · Jama by ${parsed.paidBy}'
        : '${parsed.category}${parsed.place.isNotEmpty ? ' @ ${parsed.place}' : ''} · ₹${parsed.amount.toStringAsFixed(0)} · ${parsed.paidFromPool ? 'From Kitty' : 'Paid by ${parsed.paidBy}'} · Split ${parsed.splitAmong.length} ways';
    if (next != _nlPreviewText) {
      setState(() => _nlPreviewText = next);
    }
  }

  void _onSearchChanged() {
    final next = _searchController.text.trim().toLowerCase();
    if (next != _searchQuery) {
      setState(() => _searchQuery = next);
    }
  }

  String _effectiveVpaFor(SettlementTransfer transfer) {
    final saved = _customMemberVpas[transfer.to];
    if (saved != null && saved.contains('@')) return saved;
    return transfer.defaultVpa;
  }

  String _defaultVpaForMember(String member) {
    final saved = _customMemberVpas[member];
    if (saved != null && saved.contains('@')) return saved;
    final slug = member.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '${slug.isEmpty ? 'traveler' : slug}@okaxis';
  }

  bool _ensureEditable() {
    if (_hisabLocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Trip Hisaab is locked! Unlock from Final Audit to edit bills.'),
        ),
      );
      return false;
    }
    return true;
  }

  void _submitNaturalExpense([String? preset]) {
    if (!_ensureEditable()) return;
    final text = (preset ?? _nlController.text).trim();
    if (text.isEmpty) return;

    final parsed = SettlementEngine.parseNaturalExpense(
      input: text,
      members: widget.members,
      forcePaidFromPool: _payFromKitty,
    );
    widget.onAddExpense(parsed);
    if (preset == null) {
      _nlController.clear();
      setState(() => _nlPreviewText = '');
    }
  }

  Future<void> _toggleVoiceSplit() async {
    if (!_ensureEditable()) return;
    if (_isListening) {
      try {
        await _speech?.stop();
      } catch (_) {}
      if (mounted) setState(() => _isListening = false);
      return;
    }
    try {
      _speech ??= stt.SpeechToText();
      final available = await _speech!.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted) setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );
      if (!available) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone unavailable on this device.')),
        );
        return;
      }
      setState(() => _isListening = true);
      await _speech!.listen(
        listenOptions: stt.SpeechListenOptions(listenFor: const Duration(seconds: 15)),
        onResult: (res) {
          if (!mounted) return;
          setState(() => _nlController.text = res.recognizedWords);
          if (res.finalResult && res.recognizedWords.trim().isNotEmpty) {
            setState(() => _isListening = false);
            _submitNaturalExpense(res.recognizedWords.trim());
          }
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isListening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Voice input unavailable — type expense instead.')),
      );
    }
  }

  void _openScanMerchantQrSheet() {
    if (!_ensureEditable()) return;
    var handled = false;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.6,
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Scan Merchant UPI QR & Split',
                  style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Text(
              'Scan any shop or cafe UPI QR to auto-fill merchant name, amount & split it across your squad.',
              style: TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: MobileScanner(
                  onDetect: (capture) {
                    if (handled) return;
                    final raw = capture.barcodes.firstOrNull?.rawValue?.trim();
                    if (raw != null && raw.isNotEmpty) {
                      handled = true;
                      Navigator.pop(ctx);
                      final qr = ScamRagEngine.parseMerchantUpiQr(raw);
                      if (raw.toLowerCase().startsWith('upi://pay')) {
                        N8nWebhookService.launchUpiPayment(raw);
                      }
                      _openCustomExpenseSheet(
                        initialTitle: qr.merchantName ?? qr.note ?? 'Merchant UPI Payment',
                        initialAmount: qr.amount,
                        initialPlace: qr.merchantName,
                        initialProofNote: qr.vpa != null ? 'UPI: ${qr.vpa}' : null,
                      );
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddMemberDialog() {
    if (!_ensureEditable()) return;
    final ctrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Add Squad Member',
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            fontFamily: 'serif',
          ),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: 'Friend name (e.g. Kabir)',
            filled: true,
            fillColor: AppColors.bg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
          onSubmitted: (_) {
            final name = ctrl.text.trim();
            if (name.isNotEmpty) {
              widget.onAddMember?.call(name);
              Navigator.pop(ctx);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: AppColors.muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.sage),
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isNotEmpty) {
                widget.onAddMember?.call(name);
                Navigator.pop(ctx);
              }
            },
            child: const Text('Add to Trip'),
          ),
        ],
      ),
    );
  }

  void _showMemberDetailSheet(MemberSpendStat stat) {
    final vpaCtrl = TextEditingController(text: _defaultVpaForMember(stat.name));
    final paidExpenses = widget.expenses
        .where((e) => !e.isSettlement && e.paidBy.toLowerCase() == stat.name.toLowerCase())
        .toList();
    final isFiltered = _selectedMemberFilter == stat.name;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.82,
        ),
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
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColors.sageSoft,
                    child: Text(
                      stat.name.isNotEmpty ? stat.name[0].toUpperCase() : '?',
                      style: const TextStyle(
                        color: AppColors.sageDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stat.name,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'serif',
                          ),
                        ),
                        Text(
                          '${stat.expenseCount} bills paid · ${stat.netBalance >= 1 ? 'Gets back ₹${stat.netBalance.toStringAsFixed(0)}' : (stat.netBalance <= -1 ? 'Owes ₹${(-stat.netBalance).toStringAsFixed(0)}' : 'All settled')}',
                          style: TextStyle(
                            color: stat.netBalance >= 1
                                ? AppColors.emerald
                                : (stat.netBalance <= -1 ? AppColors.coral : AppColors.muted),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onRemoveMember != null && widget.members.length > 2)
                    IconButton(
                      tooltip: 'Remove member',
                      icon: const Icon(Icons.person_remove_outlined, color: AppColors.coral),
                      onPressed: () {
                        Navigator.pop(ctx);
                        if (_selectedMemberFilter == stat.name) {
                          setState(() => _selectedMemberFilter = null);
                        }
                        widget.onRemoveMember!(stat.name);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _MiniStatBox(
                      label: 'Total Paid',
                      value: '₹${stat.paidTotal.toStringAsFixed(0)}',
                      color: AppColors.sageDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniStatBox(
                      label: 'Fair Share',
                      value: '₹${stat.shareTotal.toStringAsFixed(0)}',
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniStatBox(
                      label: 'Net Balance',
                      value: stat.netBalance >= 1
                          ? '+₹${stat.netBalance.toStringAsFixed(0)}'
                          : (stat.netBalance <= -1
                              ? '-₹${(-stat.netBalance).toStringAsFixed(0)}'
                              : '₹0'),
                      color: stat.netBalance >= 1
                          ? AppColors.emerald
                          : (stat.netBalance <= -1 ? AppColors.coral : AppColors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: vpaCtrl,
                style: const TextStyle(
                  color: AppColors.sageDark,
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                ),
                decoration: InputDecoration(
                  labelText: '${stat.name}\'s UPI ID (used in UPI Pay & QR)',
                  labelStyle: const TextStyle(fontSize: 11.5),
                  filled: true,
                  fillColor: AppColors.bg,
                  isDense: true,
                  suffixIcon: TextButton(
                    onPressed: () {
                      final val = vpaCtrl.text.trim();
                      if (val.contains('@')) {
                        setState(() => _customMemberVpas[stat.name] = val);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text('Saved UPI ID $val for ${stat.name}'),
                          ),
                        );
                      }
                    },
                    child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Paid by ${stat.name} (${paidExpenses.length})',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              if (paidExpenses.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'No direct payments recorded yet.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                )
              else
                ...paidExpenses.take(4).map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${e.title} · ${e.category}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
                              ),
                            ),
                            Text(
                              '₹${e.amount.toStringAsFixed(0)}',
                              style: const TextStyle(
                                color: AppColors.sageDark,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.sage,
                        side: const BorderSide(color: AppColors.sage),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      icon: Icon(
                        isFiltered ? Icons.filter_alt_off_outlined : Icons.filter_alt_outlined,
                        size: 17,
                      ),
                      label: Text(
                        isFiltered ? 'Clear Filter' : 'Filter Expenses',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                      onPressed: () {
                        setState(() {
                          _selectedMemberFilter = isFiltered ? null : stat.name;
                        });
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sage,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      onPressed: () {
                        final val = vpaCtrl.text.trim();
                        if (val.contains('@')) {
                          setState(() => _customMemberVpas[stat.name] = val);
                        }
                        Navigator.pop(ctx);
                      },
                      child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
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

  void _showGraphExplainerSheet(
    List<MemberSpendStat> memberStats,
    List<SettlementTransfer> transfers,
    int naiveEdges,
  ) {
    final savedEdges = (naiveEdges - transfers.length).clamp(0, 999);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        padding: EdgeInsets.fromLTRB(
          22,
          20,
          22,
          MediaQuery.of(ctx).padding.bottom + 24,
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
                  const Text(
                    'Min-Cashflow Graph Engine',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'serif',
                    ),
                  ),
                  SoftPillBadge(
                    label: savedEdges > 0 ? '$savedEdges saved' : 'Optimal',
                    color: AppColors.emerald,
                    icon: Icons.hub_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Instead of settling every bill separately (which creates messy back-and-forth transfers), Travora nets everyone\'s balances and greedily matches the largest debtor to the largest creditor.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.45),
              ),
              const SizedBox(height: 12),
              DebtGraphVisualizer(memberStats: memberStats, transfers: transfers),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MiniStatBox(
                      label: 'Without Graph',
                      value: '$naiveEdges transfers',
                      color: AppColors.coral,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MiniStatBox(
                      label: 'With Graph Algo',
                      value: '${transfers.length} transfers',
                      color: AppColors.emerald,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Net Balance Positions',
                style: TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...memberStats.map((s) {
                final isCreditor = s.netBalance > 0.5;
                final isDebtor = s.netBalance < -0.5;
                final color = isCreditor
                    ? AppColors.emerald
                    : (isDebtor ? AppColors.coral : AppColors.muted);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.name,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      SoftPillBadge(
                        label: isCreditor
                            ? 'Creditor +₹${s.netBalance.toStringAsFixed(0)}'
                            : (isDebtor
                                ? 'Debtor -₹${(-s.netBalance).toStringAsFixed(0)}'
                                : 'Balanced'),
                        color: color,
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Got it', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCustomExpenseSheet({
    TripExpense? existing,
    String? initialTitle,
    double? initialAmount,
    String? initialPlace,
    String? initialProofNote,
  }) {
    if (!_ensureEditable()) return;
    final titleCtrl = TextEditingController(text: existing?.title ?? initialTitle ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null
          ? existing.amount.toStringAsFixed(0)
          : (initialAmount != null && initialAmount > 0 ? initialAmount.toStringAsFixed(0) : ''),
    );
    final placeCtrl = TextEditingController(text: existing?.place ?? initialPlace ?? '');
    final proofCtrl = TextEditingController(text: existing?.receiptNote ?? initialProofNote ?? '');
    String paidBy = existing?.paidBy ??
        (widget.members.isNotEmpty ? widget.members.first : 'Utkarsh');
    String category = existing?.category ?? 'Food';
    bool paidFromPool = existing?.paidFromPool ?? _payFromKitty;
    Uint8List? receiptBytes = existing?.receiptBytes;
    var splitMode = (existing?.customShares != null && existing!.customShares!.isNotEmpty)
        ? _CustomSplitMode.exact
        : _CustomSplitMode.equal;
    int taxTipPercent = 0;

    final selectedParticipants = Set<String>.from(
      existing?.splitAmong ?? widget.members,
    );
    final customAmountCtrls = <String, TextEditingController>{
      for (final m in widget.members)
        m: TextEditingController(
          text: existing?.customShares?[m]?.toStringAsFixed(0) ?? '',
        ),
    };
    final equalPct = widget.members.isNotEmpty ? (100 / widget.members.length) : 100.0;
    final percentCtrls = <String, TextEditingController>{
      for (final m in widget.members)
        m: TextEditingController(text: equalPct.toStringAsFixed(0)),
    };
    final shareCounts = <String, int>{
      for (final m in widget.members) m: 1,
    };

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final baseAmt = double.tryParse(amountCtrl.text.trim()) ?? 0;
          final effectiveTotal = baseAmt * (1 + taxTipPercent / 100.0);
          final customSum = customAmountCtrls.values.fold<double>(
            0,
            (sum, c) => sum + (double.tryParse(c.text.trim()) ?? 0),
          );
          final percentSum = percentCtrls.values.fold<double>(
            0,
            (sum, c) => sum + (double.tryParse(c.text.trim()) ?? 0),
          );
          final totalShares = shareCounts.values.fold<int>(0, (sum, v) => sum + v);

          String modeBadgeLabel() {
            switch (splitMode) {
              case _CustomSplitMode.equal:
                return 'Equal Split';
              case _CustomSplitMode.exact:
                return 'Exact ₹';
              case _CustomSplitMode.percent:
                return 'By %';
              case _CustomSplitMode.shares:
                return 'Weighted Shares';
            }
          }

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.9,
            ),
            padding: EdgeInsets.fromLTRB(
              22,
              18,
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
                      Text(
                        existing == null ? 'Custom Expense Split' : 'Edit Expense',
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'serif',
                        ),
                      ),
                      SoftPillBadge(
                        label: modeBadgeLabel(),
                        color: AppColors.sage,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: titleCtrl,
                          decoration: InputDecoration(
                            labelText: 'What for?',
                            hintText: 'e.g. Beach Shack Dinner',
                            filled: true,
                            fillColor: AppColors.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: amountCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setModal(() {}),
                          decoration: InputDecoration(
                            labelText: 'Amount (₹)',
                            hintText: '1800',
                            filled: true,
                            fillColor: AppColors.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: placeCtrl,
                          decoration: InputDecoration(
                            labelText: 'Where spent? (Place)',
                            hintText: 'e.g. Anjuna Beach',
                            prefixIcon: const Icon(Icons.location_on_outlined, size: 17),
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: proofCtrl,
                          decoration: InputDecoration(
                            labelText: 'Bill # / UPI Ref',
                            hintText: 'e.g. UTR 4129...',
                            prefixIcon: const Icon(Icons.verified_outlined, size: 17),
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      FilterChip(
                        avatar: Icon(
                          paidFromPool ? Icons.savings_rounded : Icons.wallet_outlined,
                          size: 15,
                          color: paidFromPool ? AppColors.sageDark : AppColors.muted,
                        ),
                        label: Text(
                          paidFromPool ? 'Funded by Trip Kitty' : 'Pay from Trip Kitty',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                        selected: paidFromPool,
                        selectedColor: AppColors.sageSoft,
                        onSelected: (v) => setModal(() => paidFromPool = v),
                      ),
                      const Spacer(),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        icon: Icon(
                          receiptBytes != null ? Icons.check_circle_rounded : Icons.add_a_photo_outlined,
                          size: 15,
                          color: receiptBytes != null ? AppColors.emerald : AppColors.sageDark,
                        ),
                        label: Text(
                          receiptBytes != null ? 'Bill Attached' : 'Bill Photo',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () async {
                          try {
                            final picked = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 70,
                            );
                            if (picked != null) {
                              final bytes = await picked.readAsBytes();
                              setModal(() => receiptBytes = bytes);
                            }
                          } catch (_) {}
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text(
                        'Tax / Tip:',
                        style: TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [0, 5, 10, 18].map((pct) {
                              final active = taxTipPercent == pct;
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(pct == 0 ? 'None' : '+$pct%'),
                                  selected: active,
                                  selectedColor: AppColors.sageDark,
                                  backgroundColor: AppColors.bg,
                                  visualDensity: VisualDensity.compact,
                                  labelStyle: TextStyle(
                                    color: active ? Colors.white : AppColors.ink,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  onSelected: (_) => setModal(() => taxTipPercent = pct),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      if (taxTipPercent > 0 && baseAmt > 0)
                        Text(
                          '₹${effectiveTotal.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: AppColors.sageDark,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Category',
                    style: TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ['Food', 'Transport', 'Stay', 'Activity', 'Shopping', 'General']
                        .map((cat) {
                      final active = category == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: active,
                        selectedColor: AppColors.sage,
                        backgroundColor: AppColors.sageSoft,
                        labelStyle: TextStyle(
                          color: active ? Colors.white : AppColors.ink,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) => setModal(() => category = cat),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Paid By',
                    style: TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: widget.members.map((m) {
                      final active = paidBy == m;
                      return ChoiceChip(
                        label: Text(m),
                        selected: active,
                        selectedColor: AppColors.sageDark,
                        backgroundColor: AppColors.sageSoft,
                        labelStyle: TextStyle(
                          color: active ? Colors.white : AppColors.ink,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) => setModal(() => paidBy = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Split Mode',
                    style: TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<_CustomSplitMode>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: _CustomSplitMode.equal, label: Text('Equal', style: TextStyle(fontSize: 11))),
                        ButtonSegment(value: _CustomSplitMode.exact, label: Text('Exact ₹', style: TextStyle(fontSize: 11))),
                        ButtonSegment(value: _CustomSplitMode.percent, label: Text('By %', style: TextStyle(fontSize: 11))),
                        ButtonSegment(value: _CustomSplitMode.shares, label: Text('Shares', style: TextStyle(fontSize: 11))),
                      ],
                      selected: {splitMode},
                      onSelectionChanged: (s) => setModal(() => splitMode = s.first),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (splitMode == _CustomSplitMode.equal)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: widget.members.map((m) {
                        final included = selectedParticipants.contains(m);
                        final perHead = included && selectedParticipants.isNotEmpty && effectiveTotal > 0
                            ? ' (₹${(effectiveTotal / selectedParticipants.length).toStringAsFixed(0)})'
                            : '';
                        return FilterChip(
                          label: Text('$m$perHead', style: const TextStyle(fontSize: 11.5)),
                          selected: included,
                          selectedColor: AppColors.sageSoft,
                          checkmarkColor: AppColors.sage,
                          onSelected: (v) {
                            setModal(() {
                              if (v) {
                                selectedParticipants.add(m);
                              } else if (selectedParticipants.length > 1) {
                                selectedParticipants.remove(m);
                              }
                            });
                          },
                        );
                      }).toList(),
                    )
                  else if (splitMode == _CustomSplitMode.exact) ...[
                    ...widget.members.map((m) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                m,
                                style: const TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 115,
                              child: TextField(
                                controller: customAmountCtrls[m],
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setModal(() {}),
                                decoration: InputDecoration(
                                  prefixText: '₹ ',
                                  isDense: true,
                                  filled: true,
                                  fillColor: AppColors.bg,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: AppColors.border),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Assigned: ₹${customSum.toStringAsFixed(0)} / ₹${effectiveTotal.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: (customSum - effectiveTotal).abs() < 1
                                ? AppColors.emerald
                                : AppColors.amber,
                          ),
                        ),
                        if (effectiveTotal > 0)
                          TextButton(
                            onPressed: () {
                              final emptyCtrls = customAmountCtrls.values
                                  .where((c) => c.text.trim().isEmpty)
                                  .toList();
                              final rem = effectiveTotal - customSum;
                              if (emptyCtrls.isNotEmpty && rem > 0) {
                                final each = rem / emptyCtrls.length;
                                setModal(() {
                                  for (final c in emptyCtrls) {
                                    c.text = each.toStringAsFixed(0);
                                  }
                                });
                              }
                            },
                            child: const Text('Auto-fill remaining', style: TextStyle(fontSize: 11.5)),
                          ),
                      ],
                    ),
                  ] else if (splitMode == _CustomSplitMode.percent) ...[
                    ...widget.members.map((m) {
                      final pct = double.tryParse(percentCtrls[m]!.text.trim()) ?? 0;
                      final rupeeShare = effectiveTotal * (pct / 100.0);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                m,
                                style: const TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (effectiveTotal > 0)
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Text(
                                  '₹${rupeeShare.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    color: AppColors.sageDark,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            SizedBox(
                              width: 88,
                              child: TextField(
                                controller: percentCtrls[m],
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setModal(() {}),
                                decoration: InputDecoration(
                                  suffixText: '%',
                                  isDense: true,
                                  filled: true,
                                  fillColor: AppColors.bg,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: AppColors.border),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    Text(
                      'Total: ${percentSum.toStringAsFixed(0)}% / 100%',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: (percentSum - 100).abs() < 0.5
                            ? AppColors.emerald
                            : AppColors.amber,
                      ),
                    ),
                  ] else ...[
                    ...widget.members.map((m) {
                      final shares = shareCounts[m] ?? 1;
                      final rupeeShare = (totalShares > 0 && effectiveTotal > 0)
                          ? effectiveTotal * (shares / totalShares)
                          : 0.0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m,
                                    style: const TextStyle(
                                      color: AppColors.ink,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (effectiveTotal > 0)
                                    Text(
                                      shares == 0 ? 'Excluded' : '₹${rupeeShare.toStringAsFixed(0)}',
                                      style: const TextStyle(color: AppColors.muted, fontSize: 11),
                                    ),
                                ],
                              ),
                            ),
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.bg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.remove, size: 16),
                                    onPressed: shares > 0
                                        ? () => setModal(() => shareCounts[m] = shares - 1)
                                        : null,
                                  ),
                                  Text(
                                    '${shares}x',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.add, size: 16),
                                    onPressed: () => setModal(() => shareCounts[m] = shares + 1),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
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
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(
                        existing == null ? 'Add Split Expense' : 'Save Changes',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onPressed: () {
                        final title = titleCtrl.text.trim();
                        final amount = effectiveTotal;
                        if (title.isEmpty || amount <= 0) return;

                        Map<String, double>? customShares;
                        List<String> participants = selectedParticipants.toList();
                        double finalAmount = double.parse(amount.toStringAsFixed(0));

                        if (splitMode == _CustomSplitMode.exact) {
                          customShares = {};
                          customAmountCtrls.forEach((member, c) {
                            final val = double.tryParse(c.text.trim()) ?? 0;
                            if (val > 0) customShares![member] = val;
                          });
                          if (customShares.isEmpty) return;
                          participants = customShares.keys.toList();
                          finalAmount = customShares.values.fold(0, (a, b) => a + b);
                        } else if (splitMode == _CustomSplitMode.percent) {
                          if (percentSum <= 0) return;
                          customShares = {};
                          percentCtrls.forEach((member, c) {
                            final pct = double.tryParse(c.text.trim()) ?? 0;
                            if (pct > 0) {
                              customShares![member] = double.parse(
                                (finalAmount * (pct / percentSum)).toStringAsFixed(2),
                              );
                            }
                          });
                          if (customShares.isEmpty) return;
                          participants = customShares.keys.toList();
                        } else if (splitMode == _CustomSplitMode.shares) {
                          if (totalShares <= 0) return;
                          customShares = {};
                          shareCounts.forEach((member, count) {
                            if (count > 0) {
                              customShares![member] = double.parse(
                                (finalAmount * (count / totalShares)).toStringAsFixed(2),
                              );
                            }
                          });
                          if (customShares.isEmpty) return;
                          participants = customShares.keys.toList();
                        }

                        final exp = TripExpense(
                          id: existing?.id ?? 'EXP-${DateTime.now().millisecondsSinceEpoch}',
                          title: taxTipPercent > 0 ? '$title (+$taxTipPercent%)' : title,
                          paidBy: paidBy,
                          amount: finalAmount,
                          splitAmong: participants,
                          category: category,
                          timestampLabel: paidFromPool
                              ? 'Paid from Kitty'
                              : (existing?.timestampLabel ?? 'Just now'),
                          customShares: customShares,
                          isSettlement: existing?.isSettlement ?? false,
                          place: placeCtrl.text.trim(),
                          isPoolDeposit: existing?.isPoolDeposit ?? false,
                          paidFromPool: paidFromPool,
                          verifiedBy: existing?.verifiedBy ?? [paidBy],
                          receiptNote: proofCtrl.text.trim(),
                          receiptBytes: receiptBytes,
                        );

                        if (existing != null && widget.onUpdateExpense != null) {
                          widget.onUpdateExpense!(exp);
                        } else {
                          widget.onAddExpense(exp);
                        }
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showExpenseDetailSheet(TripExpense expense) {
    final shareMap = expense.customShares ??
        {
          for (final m in expense.splitAmong)
            m: expense.splitAmong.isNotEmpty
                ? expense.amount / expense.splitAmong.length
                : 0.0,
        };
    final alreadyVerified = expense.verifiedBy.any(
      (m) => m.toLowerCase() == widget.activeUserName.toLowerCase(),
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
        padding: EdgeInsets.fromLTRB(22, 22, 22, MediaQuery.of(ctx).padding.bottom + 22),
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
                  Wrap(
                    spacing: 6,
                    children: [
                      SoftPillBadge(
                        label: expense.category,
                        color: _categoryColors[expense.category] ?? AppColors.sage,
                      ),
                      if (expense.paidFromPool)
                        const SoftPillBadge(label: 'Common Kitty', color: Color(0xFF0D9488)),
                      if (expense.isPoolDeposit)
                        const SoftPillBadge(label: 'Pool Deposit', color: AppColors.emerald),
                    ],
                  ),
                  Text(
                    expense.timestampLabel,
                    style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                expense.title,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'serif',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                expense.isPoolDeposit
                    ? '₹${expense.amount.toStringAsFixed(0)} jama by ${expense.paidBy}'
                    : '₹${expense.amount.toStringAsFixed(0)} ${expense.paidFromPool ? 'paid from Trip Kitty' : 'paid by ${expense.paidBy}'}',
                style: const TextStyle(
                  color: AppColors.sage,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (expense.place.isNotEmpty || expense.receiptNote.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (expense.place.isNotEmpty)
                      SoftPillBadge(
                        label: expense.place,
                        color: AppColors.sageDark,
                        icon: Icons.location_on_outlined,
                      ),
                    if (expense.receiptNote.isNotEmpty)
                      SoftPillBadge(
                        label: 'Ref: ${expense.receiptNote}',
                        color: AppColors.amber,
                        icon: Icons.receipt_outlined,
                      ),
                    if (ScamRagEngine.checkExpenseFairness(
                          expense: expense,
                          destination: widget.destination,
                        )
                        case final fair?)
                      SoftPillBadge(
                        label: '+${fair.overchargePercent}% above fair (${fair.fairRange})',
                        color: AppColors.coral,
                        icon: Icons.warning_amber_rounded,
                      ),
                  ],
                ),
              ],
              if (expense.receiptBytes != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(
                    expense.receiptBytes!,
                    height: 140,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Split Breakdown',
                    style: TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${expense.verifiedBy.length}/${widget.members.length} verified',
                    style: const TextStyle(color: AppColors.emerald, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ...shareMap.entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(entry.key, style: const TextStyle(color: AppColors.ink, fontSize: 13)),
                      Text(
                        '₹${entry.value.toStringAsFixed(0)}',
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!expense.isSettlement && widget.onUpdateExpense != null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: alreadyVerified ? AppColors.emerald : AppColors.sageDark,
                      side: BorderSide(
                        color: (alreadyVerified ? AppColors.emerald : AppColors.sageDark)
                            .withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    icon: Icon(
                      alreadyVerified ? Icons.verified_rounded : Icons.verified_outlined,
                      size: 16,
                    ),
                    label: Text(
                      alreadyVerified
                          ? 'Verified by You (${expense.verifiedBy.join(', ')})'
                          : 'Verify This Bill (${widget.activeUserName})',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () {
                      final next = List<String>.from(expense.verifiedBy);
                      if (alreadyVerified) {
                        next.removeWhere((m) => m.toLowerCase() == widget.activeUserName.toLowerCase());
                      } else {
                        next.add(widget.activeUserName);
                      }
                      widget.onUpdateExpense!(expense.copyWith(verifiedBy: next));
                      Navigator.pop(ctx);
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (widget.onDeleteExpense != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.coral,
                          side: BorderSide(color: AppColors.coral.withValues(alpha: 0.4)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 17),
                        label: const Text('Delete'),
                        onPressed: () {
                          if (!_ensureEditable()) return;
                          Navigator.pop(ctx);
                          widget.onDeleteExpense!(expense.id);
                        },
                      ),
                    ),
                  if (widget.onUpdateExpense != null &&
                      !expense.isSettlement &&
                      !expense.isPoolDeposit) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.sage,
                          side: BorderSide(color: AppColors.sage.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Edit'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openCustomExpenseSheet(existing: expense);
                        },
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sage,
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
      ),
    );
  }

  void _showUpiSheet(SettlementTransfer transfer) {
    final vpaCtrl = TextEditingController(text: _effectiveVpaFor(transfer));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            final upiUrl = transfer.upiDeepLinkWithVpa(vpaCtrl.text);
            return Container(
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
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '1-Tap UPI Settlement',
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'serif',
                          ),
                        ),
                        SoftPillBadge(label: 'Scan & Pay', color: AppColors.sage),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${transfer.from}  →  ${transfer.to}',
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '₹${transfer.amount.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: AppColors.sage,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: QrImageView(
                          data: upiUrl,
                          version: QrVersions.auto,
                          size: 148,
                          backgroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Center(
                      child: Text(
                        'Scan with GPay / PhonePe / Paytm / BHIM',
                        style: TextStyle(color: AppColors.muted, fontSize: 11),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: vpaCtrl,
                      onChanged: (val) {
                        if (val.contains('@')) {
                          _customMemberVpas[transfer.to] = val.trim();
                        }
                        setModal(() {});
                      },
                      style: const TextStyle(
                        color: AppColors.sageDark,
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Receiver UPI ID (Editable)',
                        labelStyle: const TextStyle(fontSize: 11.5),
                        filled: true,
                        fillColor: AppColors.bg,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.sage,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                            ),
                            icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                            label: const Text('Pay in UPI App', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                            onPressed: () async {
                              final launched = await N8nWebhookService.launchUpiPayment(upiUrl);
                              if (!launched) {
                                await Clipboard.setData(ClipboardData(text: upiUrl));
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    content: Text('No UPI app on emulator — UPI link copied! Scan QR from a real phone.'),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.emerald,
                              side: const BorderSide(color: AppColors.emerald),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                            ),
                            icon: const Icon(Icons.check_circle_outline, size: 17),
                            label: const Text('Mark Settled', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                            onPressed: () {
                              if (!_ensureEditable()) return;
                              widget.onAddExpense(
                                SettlementEngine.createSettlementExpense(transfer),
                              );
                              Navigator.pop(ctx);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        icon: const Icon(Icons.copy, size: 15, color: AppColors.muted),
                        label: const Text('Copy Raw UPI Deep Link', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: upiUrl));
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('UPI deep link copied! Ready for GPay / PhonePe.')),
                          );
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

  Future<void> _sendPaymentNudge(SettlementTransfer transfer) async {
    final reminder = SettlementEngine.buildMemberPaymentReminder(
      destination: widget.destination,
      transfer: transfer,
      customVpa: _effectiveVpaFor(transfer),
    );
    await Clipboard.setData(ClipboardData(text: reminder));
    await N8nWebhookService.openWhatsAppFallback(
      phone: widget.whatsappPhone,
      text: reminder,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Reminder for ${transfer.from} copied & WhatsApp opened!',
        ),
      ),
    );
  }

  Future<void> _copyLedgerCsv(List<SettlementTransfer> transfers) async {
    final csv = SettlementEngine.buildLedgerCsv(
      destination: widget.destination,
      expenses: widget.expenses,
      transfers: transfers,
    );
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Full trip ledger CSV copied to clipboard!'),
      ),
    );
  }

  Future<void> _sendAndShowSummarySheet(List<SettlementTransfer> transfers) async {
    setState(() => _sendingN8n = true);
    final result = await widget.onSendSettlementToN8n(transfers);
    if (!mounted) return;
    setState(() => _sendingN8n = false);

    final summaryText = SettlementEngine.buildWhatsAppSettlementMessage(
      destination: widget.destination,
      expenses: widget.expenses,
      transfers: transfers,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          22,
          20,
          22,
          MediaQuery.of(ctx).padding.bottom + 24,
        ),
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
                  'Split Summary Dispatch',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'serif',
                  ),
                ),
                SoftPillBadge(
                  label: result.whatsappSent
                      ? 'WhatsApp Sent'
                      : (result.success ? 'n8n HTTP ${result.statusCode}' : 'Ready to Share'),
                  color: result.whatsappSent ? AppColors.emerald : AppColors.sage,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              result.message,
              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                summaryText,
                style: const TextStyle(color: AppColors.ink, fontSize: 12, height: 1.45),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.sage,
                      side: const BorderSide(color: AppColors.sage),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy Text', style: TextStyle(fontWeight: FontWeight.w700)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: summaryText));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Split summary copied to clipboard!')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.emerald,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                    label: const Text('Send WhatsApp', style: TextStyle(fontWeight: FontWeight.w700)),
                    onPressed: () => N8nWebhookService.openWhatsAppFallback(
                      phone: widget.whatsappPhone,
                      text: summaryText,
                      customWaMeUrl: result.whatsappWaMeUrl,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpendHero(
    double total,
    List<MemberSpendStat> memberStats,
    List<SettlementTransfer> transfers,
  ) {
    final budget = widget.totalBudget > 0 ? widget.totalBudget : 24000.0;
    final ratio = (total / budget).clamp(0.0, 1.0);
    final remaining = budget - total;
    final perHead = total / (widget.members.isEmpty ? 1 : widget.members.length);

    final activeStat = memberStats.firstWhere(
      (s) => s.name.toLowerCase() == widget.activeUserName.toLowerCase(),
      orElse: () => memberStats.isNotEmpty
          ? memberStats.first
          : MemberSpendStat(
              name: widget.activeUserName,
              paidTotal: 0,
              shareTotal: 0,
              netBalance: 0,
              expenseCount: 0,
            ),
    );
    final net = activeStat.netBalance;
    final netText = net > 1
        ? 'You get back +₹${net.toStringAsFixed(0)}'
        : (net < -1 ? 'You owe ₹${(-net).toStringAsFixed(0)}' : 'Your account is settled');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.sageDark, AppColors.sage],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.sageDark.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.destination} · Trip Spend',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '₹${total.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'serif',
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '/ ₹${budget.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  remaining >= 0
                      ? '₹${remaining.toStringAsFixed(0)} left'
                      : '₹${(-remaining).toStringAsFixed(0)} over',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation<Color>(
                remaining >= 0 ? const Color(0xFFB7E4C7) : const Color(0xFFFCA5A5),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  net > 1
                      ? Icons.trending_up_rounded
                      : (net < -1 ? Icons.trending_down_rounded : Icons.verified_rounded),
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        netText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Paid ₹${activeStat.paidTotal.toStringAsFixed(0)} · Share ₹${activeStat.shareTotal.toStringAsFixed(0)} · Avg ₹${perHead.toStringAsFixed(0)}/head',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (transfers.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${transfers.length} to settle',
                      style: const TextStyle(
                        color: AppColors.sageDark,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final treasurer = _poolTreasurer ?? SettlementEngine.resolvePoolTreasurer(widget.members);
    final transfers = SettlementEngine.calculateMinTransfers(
      members: widget.members,
      expenses: widget.expenses,
      poolTreasurer: treasurer,
    );
    final memberStats = SettlementEngine.computeMemberStats(
      members: widget.members,
      expenses: widget.expenses,
      poolTreasurer: treasurer,
    );
    final pool = SettlementEngine.computePoolSummary(
      members: widget.members,
      expenses: widget.expenses,
      poolTreasurer: treasurer,
    );
    final placeStats = SettlementEngine.computePlaceStats(widget.expenses);
    final categoryTotals = SettlementEngine.computeCategoryTotals(widget.expenses);
    final total = widget.expenses
        .where((e) => !e.isSettlement && !e.isPoolDeposit)
        .fold<double>(0, (sum, e) => sum + e.amount);
    final naiveEdges = SettlementEngine.countNaivePairwiseEdges(widget.expenses);
    final savedEdges = (naiveEdges - transfers.length).clamp(0, 999);
    final maxPaidOrShare = memberStats.fold<double>(
      1.0,
      (best, s) => [best, s.paidTotal, s.shareTotal].reduce((a, b) => a > b ? a : b),
    );
    final maxPlaceSpend = placeStats.fold<double>(
      1.0,
      (best, p) => p.totalAmount > best ? p.totalAmount : best,
    );

    final categories = [
      'All',
      ...categoryTotals.keys,
      if (widget.expenses.any((e) => e.isPoolDeposit)) 'Kitty',
      if (widget.expenses.any((e) => e.isSettlement)) 'Settlement',
    ];
    final visibleExpenses = widget.expenses.where((e) {
      if (_selectedCategoryFilter != 'All' && e.category != _selectedCategoryFilter) {
        return false;
      }
      if (_selectedMemberFilter != null) {
        final m = _selectedMemberFilter!.toLowerCase();
        final involves = e.paidBy.toLowerCase() == m ||
            e.splitAmong.any((p) => p.toLowerCase() == m);
        if (!involves) return false;
      }
      if (_searchQuery.isNotEmpty) {
        final hay = '${e.title} ${e.place} ${e.paidBy} ${e.category} ${e.receiptNote}'.toLowerCase();
        if (!hay.contains(_searchQuery)) return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 0. Hero Budget & Net Position Card
        _buildSpendHero(total, memberStats, transfers),

        const SizedBox(height: 12),

        // 1. Unified Squad & Trip Kitty Ledger (Members, Pool Jama & Zero-Dispute Audit)
        CleanCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Squad Ledger',
                              style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                            if (_hisabLocked) ...[
                              const SizedBox(width: 6),
                              const Icon(Icons.lock_rounded, size: 14, color: AppColors.emerald),
                            ],
                          ],
                        ),
                        Text(
                          pool.totalCollected > 0
                              ? 'Kitty by ${pool.treasurer} · Jama ₹${pool.totalCollected.toStringAsFixed(0)} · Left ₹${pool.cashRemaining.toStringAsFixed(0)}'
                              : 'Tap member for UPI ID & split details',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Row(
                    children: [
                      InkWell(
                        key: const Key('open_kitty_sheet_button'),
                        onTap: () {
                          if (!_ensureEditable()) return;
                          showTripKittyDepositSheet(
                            context: context,
                            members: widget.members,
                            currentTreasurer: pool.treasurer,
                            onTreasurerChanged: (t) => setState(() => _poolTreasurer = t),
                            onAddDeposit: widget.onAddExpense,
                          );
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: const SoftPillBadge(
                          label: '+ Collect',
                          color: Color(0xFF0D9488),
                          icon: Icons.savings_outlined,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: _openAddMemberDialog,
                        borderRadius: BorderRadius.circular(999),
                        child: const SoftPillBadge(
                          label: '+ Member',
                          color: AppColors.sage,
                          icon: Icons.person_add_alt_1_outlined,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final tileWidth = (constraints.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: memberStats.map((stat) {
                      final net = stat.netBalance;
                      final isPositive = net > 1;
                      final isNegative = net < -1;
                      final badgeColor = isPositive
                          ? AppColors.emerald
                          : (isNegative ? AppColors.coral : AppColors.muted);
                      final netLabel = isPositive
                          ? '+₹${net.toStringAsFixed(0)}'
                          : (isNegative ? '-₹${(-net).toStringAsFixed(0)}' : 'Settled');
                      final isFiltered = _selectedMemberFilter == stat.name;

                      return InkWell(
                        onTap: () => _showMemberDetailSheet(stat),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: tileWidth,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          decoration: BoxDecoration(
                            color: isFiltered ? AppColors.sageSoft : AppColors.bg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isFiltered
                                  ? AppColors.sage
                                  : badgeColor.withValues(alpha: 0.28),
                              width: isFiltered ? 1.4 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: badgeColor.withValues(alpha: 0.14),
                                child: Text(
                                  stat.name.isNotEmpty ? stat.name[0].toUpperCase() : '?',
                                  style: TextStyle(
                                    color: badgeColor,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            stat.name,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: AppColors.ink,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          netLabel,
                                          style: TextStyle(
                                            color: badgeColor,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      stat.poolDeposited > 0
                                          ? 'Jama ₹${stat.poolDeposited.toStringAsFixed(0)} · Direct ₹${stat.directPaid.toStringAsFixed(0)}'
                                          : 'Paid ₹${stat.paidTotal.toStringAsFixed(0)}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              if (pool.totalCollected > 0) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _MiniStatBox(
                        label: 'Total Jama',
                        value: '₹${pool.totalCollected.toStringAsFixed(0)}',
                        color: const Color(0xFF0D9488),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _MiniStatBox(
                        label: 'Kitty Spent',
                        value: '₹${pool.totalSpentFromPool.toStringAsFixed(0)}',
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _MiniStatBox(
                        label: 'Cash Left',
                        value: '₹${pool.cashRemaining.toStringAsFixed(0)}',
                        color: pool.cashRemaining >= 0 ? AppColors.emerald : AppColors.coral,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('open_audit_sheet_button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.sageDark,
                    side: BorderSide(color: AppColors.sageDark.withValues(alpha: 0.35)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.fact_check_outlined, size: 16),
                  label: Text(
                    _hisabLocked
                        ? 'View Locked Zero-Dispute Hisaab'
                        : 'Zero-Dispute Final Hisaab & Place Proof',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => showZeroDisputeAuditSheet(
                    context: context,
                    destination: widget.destination,
                    members: widget.members,
                    expenses: widget.expenses,
                    memberStats: memberStats,
                    transfers: transfers,
                    pool: pool,
                    isLocked: _hisabLocked,
                    onToggleLock: () => setState(() => _hisabLocked = !_hisabLocked),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. Natural Language + Voice + Merchant QR Expense Split
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Quick Expense Split',
                      style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Row(
                    children: [
                      InkWell(
                        key: const Key('scan_merchant_qr_split_button'),
                        onTap: _openScanMerchantQrSheet,
                        borderRadius: BorderRadius.circular(999),
                        child: const SoftPillBadge(
                          label: 'Scan QR',
                          color: Color(0xFF0D9488),
                          icon: Icons.qr_code_scanner_rounded,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _openCustomExpenseSheet(),
                        borderRadius: BorderRadius.circular(999),
                        child: const SoftPillBadge(
                          label: 'Custom Split',
                          color: AppColors.sageDark,
                          icon: Icons.tune_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Type or speak ("Dinner 1800 at Baga paid by Rohan"), or Scan UPI QR.',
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
                        hintText: 'e.g. Petrol 1200 at Calangute from kitty',
                        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                        filled: true,
                        fillColor: AppColors.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Voice Expense Split',
                              icon: Icon(
                                _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                                color: _isListening ? AppColors.coral : AppColors.sageDark,
                                size: 20,
                              ),
                              onPressed: _toggleVoiceSplit,
                            ),
                            IconButton(
                              tooltip: 'Scan Merchant UPI QR',
                              icon: const Icon(
                                Icons.qr_code_scanner_rounded,
                                color: Color(0xFF0D9488),
                                size: 19,
                              ),
                              onPressed: _openScanMerchantQrSheet,
                            ),
                          ],
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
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
              const SizedBox(height: 8),
              Row(
                children: [
                  FilterChip(
                    avatar: Icon(
                      _payFromKitty ? Icons.savings_rounded : Icons.account_balance_wallet_outlined,
                      size: 14,
                      color: _payFromKitty ? const Color(0xFF0D9488) : AppColors.muted,
                    ),
                    label: Text(
                      _payFromKitty ? 'Paying from Common Kitty' : 'Pay from Common Kitty',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    selected: _payFromKitty,
                    selectedColor: const Color(0xFFCCFBF1),
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) {
                      setState(() => _payFromKitty = v);
                      _onNlChanged();
                    },
                  ),
                ],
              ),
              if (_nlPreviewText.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 13, color: AppColors.sage),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _nlPreviewText,
                          style: const TextStyle(
                            color: AppColors.sageDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (widget.expenses.isEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    'Cab 680 paid by Aman',
                    'Dinner 1600 at Baga from kitty',
                  ].map((preset) {
                    return ActionChip(
                      avatar: const Icon(Icons.bolt_rounded, size: 14, color: AppColors.sage),
                      label: Text(preset, style: const TextStyle(fontSize: 11, color: AppColors.ink)),
                      backgroundColor: AppColors.sageSoft,
                      side: BorderSide.none,
                      onPressed: () => _submitNaturalExpense(preset),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. Greedy Min-Cashflow Settlement Card
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Column(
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
                  ),
                  InkWell(
                    onTap: () => _showGraphExplainerSheet(memberStats, transfers, naiveEdges),
                    borderRadius: BorderRadius.circular(999),
                    child: const SoftPillBadge(
                      label: 'Graph Algo',
                      color: AppColors.sage,
                      icon: Icons.hub_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '₹${total.toStringAsFixed(0)}',
                    style: const TextStyle(color: AppColors.sage, fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              if (savedEdges > 0) ...[
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => _showGraphExplainerSheet(memberStats, transfers, naiveEdges),
                  borderRadius: BorderRadius.circular(999),
                  child: SoftPillBadge(
                    label: 'Saved $savedEdges extra transfers ($naiveEdges → ${transfers.length})',
                    color: AppColors.emerald,
                    icon: Icons.auto_graph_rounded,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (transfers.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.verified_rounded, color: AppColors.emerald, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'All settled up! Zero pending transfers.',
                          style: TextStyle(color: AppColors.sageDark, fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...transfers.map(
                  (t) {
                    final vpa = _effectiveVpaFor(t);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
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
                            child: Text(
                              t.from.isNotEmpty ? t.from[0] : '?',
                              style: const TextStyle(color: AppColors.sage, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${t.from} pays ${t.to}',
                                  style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  vpa,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.muted, fontSize: 10, fontFamily: 'monospace'),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '₹${t.amount.toStringAsFixed(0)}',
                            style: const TextStyle(color: AppColors.sage, fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () => _sendPaymentNudge(t),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: AppColors.sageSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Icon(
                                Icons.notifications_active_outlined,
                                size: 15,
                                color: AppColors.sageDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          InkWell(
                            onTap: () => _showUpiSheet(t),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.sage,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'UPI Pay',
                                style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.sage,
                        side: BorderSide(color: AppColors.sage.withValues(alpha: 0.45)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      icon: Icon(_sendingN8n ? Icons.sync : Icons.share_outlined, size: 16),
                      label: Text(
                        _sendingN8n ? 'Sharing Summary...' : 'Share on WhatsApp',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                      onPressed: _sendingN8n ? null : () => _sendAndShowSummarySheet(transfers),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.sageDark,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    icon: const Icon(Icons.table_chart_outlined, size: 16),
                    label: const Text('CSV', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    onPressed: () => _copyLedgerCsv(transfers),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 4. Spend Insights Card (Category Breakdown + Paid vs Fair Share + Where Spent Places)
        if (categoryTotals.isNotEmpty && total > 0) ...[
          const SizedBox(height: 12),
          CleanCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _analyticsMode == 0
                            ? 'Category Pulse'
                            : (_analyticsMode == 1 ? 'Paid vs Fair Share' : 'Where Spent (Places)'),
                        style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                    ),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Cats', style: TextStyle(fontSize: 10))),
                        ButtonSegment(value: 1, label: Text('Members', style: TextStyle(fontSize: 10))),
                        ButtonSegment(value: 2, label: Text('Places', style: TextStyle(fontSize: 10))),
                      ],
                      selected: {_analyticsMode},
                      onSelectionChanged: (s) => setState(() => _analyticsMode = s.first),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_analyticsMode == 0) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: categoryTotals.entries.map((entry) {
                          final flex = ((entry.value / total) * 1000).round().clamp(1, 1000);
                          return Expanded(
                            flex: flex,
                            child: Container(
                              color: _categoryColors[entry.key] ?? AppColors.sage,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: categoryTotals.entries.map((entry) {
                      final pct = ((entry.value / total) * 100).round();
                      final c = _categoryColors[entry.key] ?? AppColors.sage;
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${entry.key} $pct% (₹${entry.value.toStringAsFixed(0)})',
                            style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ] else if (_analyticsMode == 1) ...[
                  ...memberStats.map((stat) {
                    final paidFrac = (stat.paidTotal / maxPaidOrShare).clamp(0.0, 1.0);
                    final shareFrac = (stat.shareTotal / maxPaidOrShare).clamp(0.0, 1.0);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                stat.name,
                                style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                'Paid ₹${stat.paidTotal.toStringAsFixed(0)} · Share ₹${stat.shareTotal.toStringAsFixed(0)}',
                                style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: paidFrac,
                              minHeight: 6,
                              backgroundColor: AppColors.sageSoft,
                              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.sage),
                            ),
                          ),
                          const SizedBox(height: 3),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: shareFrac,
                              minHeight: 4,
                              backgroundColor: AppColors.bg,
                              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.amber),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Row(
                    children: [
                      _LegendDot(color: AppColors.sage, label: 'Paid + Jama'),
                      SizedBox(width: 12),
                      _LegendDot(color: AppColors.amber, label: 'Fair Share'),
                    ],
                  ),
                ] else ...[
                  ...placeStats.map((ps) {
                    final frac = (ps.totalAmount / maxPlaceSpend).clamp(0.0, 1.0);
                    final c = _categoryColors[ps.topCategory] ?? AppColors.sageDark;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${ps.place} (${ps.expenseCount}x)',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                '₹${ps.totalAmount.toStringAsFixed(0)}',
                                style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: frac,
                              minHeight: 6,
                              backgroundColor: AppColors.bg,
                              valueColor: AlwaysStoppedAnimation<Color>(c),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Recent Expenses',
              style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700),
            ),
            Text(
              '${visibleExpenses.length} items · tap to edit',
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _searchController,
          style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
          decoration: InputDecoration(
            hintText: 'Search bills, payer or category...',
            hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
            prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.muted),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close, size: 16, color: AppColors.muted),
                    onPressed: () => _searchController.clear(),
                  )
                : null,
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
        if (_selectedMemberFilter != null) ...[
          const SizedBox(height: 8),
          InputChip(
            avatar: const Icon(Icons.person_outline, size: 15, color: AppColors.sageDark),
            label: Text('Filtered by $_selectedMemberFilter', style: const TextStyle(fontSize: 11.5)),
            backgroundColor: AppColors.sageSoft,
            onDeleted: () => setState(() => _selectedMemberFilter = null),
          ),
        ],
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: categories.map((cat) {
              final active = _selectedCategoryFilter == cat;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(cat),
                  selected: active,
                  selectedColor: AppColors.sage,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: active ? Colors.white : AppColors.ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => setState(() => _selectedCategoryFilter = cat),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        if (visibleExpenses.isEmpty)
          CleanCard(
            padding: const EdgeInsets.all(16),
            child: const Center(
              child: Text(
                'No matching expenses found.',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ),
          )
        else
          ...visibleExpenses.map(
            (e) {
              final catColor = _categoryColors[e.category] ?? AppColors.sage;
              final catIcon = _categoryIcons[e.category] ?? Icons.receipt_long_outlined;
              final card = InkWell(
                onTap: () => _showExpenseDetailSheet(e),
                borderRadius: BorderRadius.circular(16),
                child: CleanCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  borderRadius: 16,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(catIcon, color: catColor, size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.title,
                              style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              e.isPoolDeposit
                                  ? 'Jama by ${e.paidBy} · Pool Fund · ${e.timestampLabel}'
                                  : '${e.paidFromPool ? 'From Kitty' : 'Paid by ${e.paidBy}'}${e.place.isNotEmpty ? ' · @ ${e.place}' : ''} · ${e.category} · ${e.splitAmong.length} split',
                              style: const TextStyle(color: AppColors.muted, fontSize: 11),
                            ),
                            if (e.verifiedBy.length >= 2 ||
                                e.receiptBytes != null ||
                                e.receiptNote.isNotEmpty ||
                                ScamRagEngine.checkExpenseFairness(expense: e, destination: widget.destination) != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 2,
                                  children: [
                                    if (e.verifiedBy.length >= 2)
                                      Text(
                                        '✓ ${e.verifiedBy.length}/${widget.members.length} verified',
                                        style: const TextStyle(color: AppColors.emerald, fontSize: 9.5, fontWeight: FontWeight.w700),
                                      ),
                                    if (e.receiptBytes != null || e.receiptNote.isNotEmpty)
                                      const Text(
                                        'Proof attached',
                                        style: TextStyle(color: AppColors.sageDark, fontSize: 9.5, fontWeight: FontWeight.w700),
                                      ),
                                    if (ScamRagEngine.checkExpenseFairness(
                                          expense: e,
                                          destination: widget.destination,
                                        )
                                        case final fair?)
                                      Text(
                                        '⚠️ +${fair.overchargePercent}% above fair rate',
                                        style: const TextStyle(color: AppColors.coral, fontSize: 9.5, fontWeight: FontWeight.w700),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        '₹${e.amount.toStringAsFixed(0)}',
                        style: TextStyle(
                          color: (e.isSettlement || e.isPoolDeposit) ? AppColors.emerald : AppColors.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              );

              if (widget.onDeleteExpense != null && !_hisabLocked) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Dismissible(
                    key: ValueKey('exp-row-${e.id}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 18),
                      decoration: BoxDecoration(
                        color: AppColors.coral.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.delete_outline, color: AppColors.coral),
                    ),
                    onDismissed: (_) => widget.onDeleteExpense!(e.id),
                    child: card,
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: card,
              );
            },
          ),
      ],
    );
  }
}

class _MiniStatBox extends StatelessWidget {
  const _MiniStatBox({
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 10)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 10.5, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
