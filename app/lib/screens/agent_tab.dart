import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
import 'package:tripcraft_ai/services/voice_call_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class AgentTab extends StatefulWidget {
  const AgentTab({
    super.key,
    required this.currentUser,
    required this.trip,
    required this.expenses,
    required this.packingItems,
    required this.webhookUrl,
    required this.onWebhookUrlChanged,
    required this.lastN8nResult,
    required this.onTriggerLiveN8nTest,
    required this.onTriggerSafeCheckInSos,
    required this.onSendQueryOrError,
    this.bookings = const [],
    this.guides = const [],
    this.httpClient,
    this.backendBaseUrl = '',
    this.onBackendBaseUrlChanged,
    this.onMcpAddExpense,
    this.onMcpTriggerWeatherReplan,
    this.onMcpTogglePacking,
    this.onMcpAddPacking,
    this.onTriggerHybridAiCall,
  });

  final AppUser currentUser;
  final TripPlan trip;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final List<TripBooking> bookings;
  final List<InsiderGuide> guides;
  final http.Client? httpClient;
  final String webhookUrl;
  final void Function(String url) onWebhookUrlChanged;
  final String backendBaseUrl;
  final void Function(String url)? onBackendBaseUrlChanged;
  final N8nDispatchResult? lastN8nResult;
  final Future<void> Function() onTriggerLiveN8nTest;
  final Future<void> Function() onTriggerSafeCheckInSos;
  final Future<N8nDispatchResult> Function(String query, {bool isError}) onSendQueryOrError;
  final void Function(TripExpense expense)? onMcpAddExpense;
  final Future<void> Function()? onMcpTriggerWeatherReplan;
  final void Function(String itemId)? onMcpTogglePacking;
  final void Function(String name, String category)? onMcpAddPacking;
  final Future<VoiceCallSession> Function({
    required String callPurpose,
    String preferredChannel,
    String? customMessage,
  })? onTriggerHybridAiCall;

  @override
  State<AgentTab> createState() => _AgentTabState();
}

class _AgentTabState extends State<AgentTab> {
  late final TextEditingController _urlController;
  late final TextEditingController _backendUrlController;
  final TextEditingController _queryController = TextEditingController();
  final TextEditingController _mcpExpenseCtrl = TextEditingController(text: 'Coffee 450 paid by Priya');
  final TextEditingController _mcpPackingCtrl = TextEditingController();

  String _selectedMcpTool = 'get_trip_itinerary';
  String _mcpOutput = '';
  final List<String> _mcpHistory = [];
  bool _testingN8n = false;
  bool _pingingBackend = false;
  BackendHealthResult? _backendHealth;
  bool _sendingSos = false;
  bool _sendingQuery = false;
  bool _isErrorReportMode = false;
  N8nDispatchResult? _queryResult;

  Timer? _checkInTimer;
  int _remainingSeconds = 0;

  String _selectedCallPurpose = 'CUSTOM';
  String _selectedCallMode = 'HYBRID_SIM_FIRST';
  bool _startingAiCall = false;
  VoiceCallSession? _lastCallSession;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.webhookUrl);
    _backendUrlController = TextEditingController(text: widget.backendBaseUrl);
    _previewMcpTool('get_trip_itinerary');
  }

  @override
  void dispose() {
    _checkInTimer?.cancel();
    _urlController.dispose();
    _backendUrlController.dispose();
    _queryController.dispose();
    _mcpExpenseCtrl.dispose();
    _mcpPackingCtrl.dispose();
    super.dispose();
  }

  void _previewMcpTool(String tool) {
    const encoder = JsonEncoder.withIndent('  ');
    dynamic result;
    switch (tool) {
      case 'get_trip_itinerary':
        result = {
          'trip_id': widget.trip.id,
          'destination': widget.trip.destination,
          'disruption_active': widget.trip.isDisruptionActive,
          'activities_count': widget.trip.activities.length,
          'members': widget.trip.members,
        };
        break;
      case 'add_trip_expense':
        final preview = SettlementEngine.parseNaturalExpense(
          input: _mcpExpenseCtrl.text.trim().isEmpty
              ? 'Coffee 450 paid by Priya'
              : _mcpExpenseCtrl.text,
          members: widget.trip.members,
        );
        result = {
          'mode': 'ready_to_execute',
          'parsed_title': preview.title,
          'amount_inr': preview.amount,
          'paid_by': preview.paidBy,
          'split_among': preview.splitAmong,
        };
        break;
      case 'calculate_min_settlement':
        final transfers = SettlementEngine.calculateMinTransfers(
          members: widget.trip.members,
          expenses: widget.expenses,
        );
        result = {
          'transfers_needed': transfers.length,
          'settlement': transfers
              .map((t) => '${t.from} -> ${t.to}: ₹${t.amount.toStringAsFixed(0)}')
              .toList(),
        };
        break;
      case 'replan_weather_conflict':
        result = {
          'openclaw_weather': widget.trip.weatherStatus,
          'risk_score': widget.trip.weatherRiskScore,
          'disruption_active': widget.trip.isDisruptionActive,
          'swapped_activities': widget.trip.activities
              .where((a) => a.isSwappedForWeather)
              .map((a) => a.title)
              .toList(),
        };
        break;
      case 'update_packing_checklist':
        result = {
          'total_items': widget.packingItems.length,
          'packed': widget.packingItems.where((p) => p.checked).length,
          'weather_triggered': widget.packingItems
              .where((p) => p.weatherTriggered)
              .map((p) => p.name)
              .toList(),
        };
        break;
    }

    setState(() {
      _selectedMcpTool = tool;
      _mcpOutput = encoder.convert(result);
    });
  }

  Future<void> _executeSelectedMcpTool() async {
    const encoder = JsonEncoder.withIndent('  ');
    dynamic result;
    final nowLabel = TimeOfDay.now().format(context);

    switch (_selectedMcpTool) {
      case 'get_trip_itinerary':
        result = {
          'executed': true,
          'trip_id': widget.trip.id,
          'destination': widget.trip.destination,
          'days': widget.trip.days,
          'budget_inr': widget.trip.totalBudget.round(),
          'activities': widget.trip.activities
              .take(5)
              .map((a) => 'Day ${a.day}: ${a.title} (${a.isOutdoor ? "Outdoor" : "Indoor"})')
              .toList(),
        };
        break;

      case 'add_trip_expense':
        final raw = _mcpExpenseCtrl.text.trim();
        if (raw.isEmpty) return;
        final exp = SettlementEngine.parseNaturalExpense(
          input: raw,
          members: widget.trip.members,
        );
        widget.onMcpAddExpense?.call(exp);
        final updatedTransfers = SettlementEngine.calculateMinTransfers(
          members: widget.trip.members,
          expenses: [exp, ...widget.expenses],
        );
        result = {
          'executed': true,
          'added_expense': {
            'id': exp.id,
            'title': exp.title,
            'amount_inr': exp.amount,
            'paid_by': exp.paidBy,
            'category': exp.category,
          },
          'recalculated_transfers': updatedTransfers.length,
        };
        break;

      case 'calculate_min_settlement':
        final transfers = SettlementEngine.calculateMinTransfers(
          members: widget.trip.members,
          expenses: widget.expenses,
        );
        final naive = SettlementEngine.countNaivePairwiseEdges(widget.expenses);
        result = {
          'executed': true,
          'naive_pairwise_edges': naive,
          'min_cashflow_transfers': transfers.length,
          'transfers': transfers
              .map((t) => {'from': t.from, 'to': t.to, 'amount': t.amount, 'upi': t.defaultVpa})
              .toList(),
        };
        break;

      case 'replan_weather_conflict':
        if (widget.onMcpTriggerWeatherReplan != null) {
          await widget.onMcpTriggerWeatherReplan!();
        }
        result = {
          'executed': true,
          'action': 'Day 2 outdoor activities swapped to indoor alternatives + rain gear packed',
          'trip_id': widget.trip.id,
        };
        break;

      case 'update_packing_checklist':
        final newItem = _mcpPackingCtrl.text.trim();
        if (newItem.isNotEmpty) {
          widget.onMcpAddPacking?.call(newItem, 'MCP Gear');
          _mcpPackingCtrl.clear();
          result = {
            'executed': true,
            'added_item': newItem,
            'total_items': widget.packingItems.length + 1,
          };
        } else if (widget.packingItems.isNotEmpty) {
          final firstUnchecked = widget.packingItems.firstWhere(
            (p) => !p.checked,
            orElse: () => widget.packingItems.first,
          );
          widget.onMcpTogglePacking?.call(firstUnchecked.id);
          result = {
            'executed': true,
            'toggled_item': firstUnchecked.name,
            'new_state': !firstUnchecked.checked,
          };
        } else {
          result = {'executed': false, 'reason': 'No packing items available'};
        }
        break;
    }

    if (!mounted) return;
    setState(() {
      _mcpOutput = encoder.convert(result);
      _mcpHistory.insert(0, '$nowLabel · $_selectedMcpTool() → OK');
      if (_mcpHistory.length > 4) _mcpHistory.removeLast();
    });
  }

  void _startCheckInCountdown(int minutes) {
    _checkInTimer?.cancel();
    setState(() => _remainingSeconds = minutes * 60);
    _checkInTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
        await widget.onTriggerSafeCheckInSos();
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  void _markSafeAndCancelTimer() {
    _checkInTimer?.cancel();
    setState(() => _remainingSeconds = 0);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Checked in safely! Night SOS timer cancelled.'),
      ),
    );
  }

  String _formatTimer(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.lastN8nResult;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Live n8n Cloud & Railway Backend Bridge
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Live n8n & Backend Bridge',
                    style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  SoftPillBadge(
                    label: res?.whatsappSent == true
                        ? 'WHATSAPP LIVE'
                        : (res?.success == true ? 'n8n READY' : 'STANDBY'),
                    color: res?.whatsappSent == true ? AppColors.emerald : AppColors.sage,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SoftPillBadge(
                label: 'WhatsApp Target: ${widget.currentUser.formattedPhone} (${widget.currentUser.name})',
                color: AppColors.emerald,
                icon: Icons.chat_bubble_outline_rounded,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _urlController,
                style: const TextStyle(color: AppColors.sageDark, fontFamily: 'monospace', fontSize: 11),
                onChanged: widget.onWebhookUrlChanged,
                decoration: InputDecoration(
                  labelText: 'n8n Webhook Endpoint',
                  labelStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
                  filled: true,
                  fillColor: AppColors.bg,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _backendUrlController,
                      style: const TextStyle(color: AppColors.ink, fontFamily: 'monospace', fontSize: 11),
                      onChanged: widget.onBackendBaseUrlChanged,
                      decoration: InputDecoration(
                        labelText: 'Railway / Backend URL (Optional)',
                        hintText: 'https://your-app.up.railway.app',
                        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
                        filled: true,
                        fillColor: AppColors.bg,
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.sage,
                      side: const BorderSide(color: AppColors.sage),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _pingingBackend
                        ? null
                        : () async {
                            setState(() => _pingingBackend = true);
                            final h = await N8nWebhookService.pingBackendHealth(
                              _backendUrlController.text,
                            );
                            if (mounted) {
                              setState(() {
                                _pingingBackend = false;
                                _backendHealth = h;
                              });
                            }
                          },
                    child: Text(
                      _pingingBackend ? '...' : 'Ping',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (_backendHealth != null) ...[
                const SizedBox(height: 8),
                SoftPillBadge(
                  label: _backendHealth!.reachable
                      ? 'Backend OK · ${_backendHealth!.ragGuidesCount ?? 0} RAG Guides · ${_backendHealth!.mcpTools.length} MCP Tools'
                      : _backendHealth!.message,
                  color: _backendHealth!.reachable ? AppColors.emerald : AppColors.amber,
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: Icon(_testingN8n ? Icons.sync : Icons.rocket_launch_outlined, size: 17),
                  label: Text(
                    _testingN8n ? 'Triggering n8n Workflow...' : 'Fire Live Event to n8n Cloud',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  onPressed: _testingN8n
                      ? null
                      : () async {
                          setState(() => _testingN8n = true);
                          await widget.onTriggerLiveN8nTest();
                          if (mounted) setState(() => _testingN8n = false);
                        },
                ),
              ),
              if (res != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: res.success ? AppColors.sage : AppColors.amber),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        res.message,
                        style: TextStyle(
                          color: res.success ? AppColors.sage : AppColors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (res.whatsappErrorReason != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          res.whatsappErrorReason!,
                          style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        res.rawBody,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted, fontFamily: 'monospace', fontSize: 10),
                      ),
                      if (!res.whatsappSent && res.whatsappPreview != null && res.whatsappPreview!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.emerald,
                            side: const BorderSide(color: AppColors.emerald),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                          ),
                          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 14),
                          label: const Text('Open in WhatsApp', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                          onPressed: () => N8nWebhookService.openWhatsAppFallback(
                            phone: widget.currentUser.whatsappPhone,
                            text: res.whatsappPreview!,
                            customWaMeUrl: res.whatsappWaMeUrl,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. User Query & Error Handler via n8n
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'n8n Query & Error Desk',
                    style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  SoftPillBadge(
                    label: _isErrorReportMode ? 'Error Mode' : 'Query Mode',
                    color: _isErrorReportMode ? AppColors.coral : AppColors.sage,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Ask any travel/scam question or report an app error — gets instant AI + n8n WhatsApp answer.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  (label: 'Any hotel near ${widget.trip.destination.split(',').first}', isError: false),
                  (label: 'Places within 30 km of ${widget.trip.destination.split(',').first}', isError: false),
                  (label: '${widget.trip.destination.split(',').first} scam', isError: false),
                  (label: 'Weather backup plan', isError: false),
                  (label: 'Error: UPI payment failed', isError: true),
                ].map((chip) {
                  return ActionChip(
                    label: Text(chip.label, style: const TextStyle(fontSize: 11, color: AppColors.ink)),
                    backgroundColor: chip.isError ? AppColors.coral.withValues(alpha: 0.1) : AppColors.sageSoft,
                    side: BorderSide.none,
                    onPressed: () {
                      setState(() {
                        _queryController.text = chip.label;
                        _isErrorReportMode = chip.isError;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('n8n_query_input'),
                controller: _queryController,
                style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: 'e.g. Goa mein scooter scam se kaise bache? / Error: ...',
                  hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilterChip(
                    label: const Text('Report as Error', style: TextStyle(fontSize: 11)),
                    selected: _isErrorReportMode,
                    selectedColor: AppColors.coral.withValues(alpha: 0.18),
                    onSelected: (v) => setState(() => _isErrorReportMode = v),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('n8n_send_query_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _isErrorReportMode ? AppColors.coral : AppColors.sage,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      icon: Icon(_sendingQuery ? Icons.sync : Icons.send_rounded, size: 15),
                      label: Text(
                        _sendingQuery ? 'Sending to n8n...' : 'Send to n8n & WhatsApp',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      onPressed: _sendingQuery
                          ? null
                          : () async {
                              final txt = _queryController.text.trim();
                              if (txt.isEmpty) return;
                              setState(() => _sendingQuery = true);
                              final r = await widget.onSendQueryOrError(txt, isError: _isErrorReportMode);
                              if (mounted) {
                                setState(() {
                                  _sendingQuery = false;
                                  _queryResult = r;
                                });
                              }
                            },
                    ),
                  ),
                ],
              ),
              if (_queryResult != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _queryResult!.success ? AppColors.sage : AppColors.amber),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _queryResult!.message,
                        style: TextStyle(
                          color: _queryResult!.success ? AppColors.sage : AppColors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (_queryResult!.whatsappPreview != null && _queryResult!.whatsappPreview!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          _queryResult!.whatsappPreview!,
                          style: const TextStyle(color: AppColors.ink, fontSize: 11.5, height: 1.35),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.sageDark,
                                side: const BorderSide(color: AppColors.sage),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                              ),
                              icon: const Icon(Icons.copy, size: 13),
                              label: const Text('Copy', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _queryResult!.whatsappPreview!));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Reply copied to clipboard!')),
                                );
                              },
                            ),
                            if (!_queryResult!.whatsappSent) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.emerald,
                                    side: const BorderSide(color: AppColors.emerald),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                                  ),
                                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 14),
                                  label: const Text('Open in WhatsApp', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  onPressed: () => N8nWebhookService.openWhatsAppFallback(
                                    phone: widget.currentUser.whatsappPhone,
                                    text: _queryResult!.whatsappPreview!,
                                    customWaMeUrl: _queryResult!.whatsappWaMeUrl,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. Executable Custom MCP Server Tools Console
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Live MCP Server Console', style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800)),
                  SoftPillBadge(label: '5 Live Tools', color: AppColors.sage),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Select any MCP tool and tap Execute to mutate live trip, expense, weather or packing state.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  'get_trip_itinerary',
                  'add_trip_expense',
                  'calculate_min_settlement',
                  'replan_weather_conflict',
                  'update_packing_checklist',
                ].map((tool) {
                  final active = _selectedMcpTool == tool;
                  return ChoiceChip(
                    label: Text('$tool()', style: const TextStyle(fontFamily: 'monospace', fontSize: 10)),
                    selected: active,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.sageSoft,
                    labelStyle: TextStyle(color: active ? Colors.white : AppColors.ink),
                    onSelected: (_) => _previewMcpTool(tool),
                  );
                }).toList(),
              ),
              if (_selectedMcpTool == 'add_trip_expense') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _mcpExpenseCtrl,
                  onChanged: (_) => _previewMcpTool('add_trip_expense'),
                  style: const TextStyle(color: AppColors.ink, fontSize: 12),
                  decoration: InputDecoration(
                    labelText: 'Natural expense argument',
                    filled: true,
                    fillColor: AppColors.bg,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                  ),
                ),
              ] else if (_selectedMcpTool == 'update_packing_checklist') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _mcpPackingCtrl,
                  style: const TextStyle(color: AppColors.ink, fontSize: 12),
                  decoration: InputDecoration(
                    labelText: 'Add item name (or leave blank to toggle next item)',
                    hintText: 'e.g. Power Bank 20000mAh',
                    filled: true,
                    fillColor: AppColors.bg,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sageDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text('Execute $_selectedMcpTool()', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  onPressed: _executeSelectedMcpTool,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A221B),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _mcpOutput,
                  style: const TextStyle(color: Color(0xFFA7F3D0), fontFamily: 'monospace', fontSize: 11),
                ),
              ),
              if (_mcpHistory.isNotEmpty) ...[
                const SizedBox(height: 8),
                ..._mcpHistory.map(
                  (entry) => Text(
                    '• $entry',
                    style: const TextStyle(color: AppColors.muted, fontFamily: 'monospace', fontSize: 10),
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 4. Autonomous AI Voice Call (SIM First -> Auto Internet Call Fallback)
        CleanCard(
          borderColor: AppColors.sage.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'AI Outbound Voice Call',
                      style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ),
                  SoftPillBadge(
                    label: 'SIM -> Internet Fallback',
                    color: AppColors.sage,
                    icon: Icons.phone_forwarded_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Pahle SIM (${widget.currentUser.formattedPhone}) par call try hoti hai; limit/error/unanswered hone par ₹0 Free Internet AI Call automatically ring hoti hai.',
                style: const TextStyle(color: AppColors.muted, fontSize: 11, height: 1.35),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: const [
                  ('CUSTOM', 'General AI (Ask Anything)'),
                  ('WELCOME_ONBOARDING', 'Welcome / Query AI'),
                  ('WEATHER_ALERT', 'Weather Alert'),
                  ('SAFE_CHECKIN', 'Safe Check-In'),
                  ('SETTLEMENT_REMINDER', 'UPI Settlement'),
                ].map((opt) {
                  final selected = _selectedCallPurpose == opt.$1;
                  return ChoiceChip(
                    label: Text(opt.$2, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    selected: selected,
                    selectedColor: AppColors.sageSoft,
                    onSelected: (_) => setState(() => _selectedCallPurpose = opt.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('SIM First (Auto Fallback)', style: TextStyle(fontSize: 11)),
                    selected: _selectedCallMode == 'HYBRID_SIM_FIRST',
                    onSelected: (_) => setState(() => _selectedCallMode = 'HYBRID_SIM_FIRST'),
                  ),
                  ChoiceChip(
                    label: const Text('Internet Call Only (₹0)', style: TextStyle(fontSize: 11)),
                    selected: _selectedCallMode == 'INTERNET_ONLY',
                    onSelected: (_) => setState(() => _selectedCallMode = 'INTERNET_ONLY'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  icon: Icon(_startingAiCall ? Icons.sync : Icons.call_rounded, size: 18),
                  label: Text(
                    _startingAiCall ? 'Connecting AI Call...' : 'Trigger AI Voice Call Now',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  onPressed: _startingAiCall || widget.onTriggerHybridAiCall == null
                      ? null
                      : () async {
                          setState(() => _startingAiCall = true);
                          final session = await widget.onTriggerHybridAiCall!(
                            callPurpose: _selectedCallPurpose,
                            preferredChannel: _selectedCallMode,
                          );
                          if (!mounted) return;
                          setState(() {
                            _startingAiCall = false;
                            _lastCallSession = session;
                          });
                        },
                ),
              ),
              if (_lastCallSession != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    'Last Call: ${_lastCallSession!.activeChannel} (${_lastCallSession!.status})'
                    '${_lastCallSession!.fallbackTriggered ? '\nReason: ${_lastCallSession!.readableFallbackReason}' : ''}',
                    style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 5. Night-Travel Safe Return Check-In SOS + Live Countdown Timer
        CleanCard(
          borderColor: AppColors.coral.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('Safe Return Check-In SOS', style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800)),
                            if (_remainingSeconds > 0) ...[
                              const SizedBox(width: 8),
                              SoftPillBadge(
                                label: _formatTimer(_remainingSeconds),
                                color: AppColors.coral,
                                icon: Icons.timer_outlined,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Start a night travel timer or send an instant SOS alert to your group via n8n.',
                          style: TextStyle(color: AppColors.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.coral,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    onPressed: _sendingSos
                        ? null
                        : () async {
                            setState(() => _sendingSos = true);
                            await widget.onTriggerSafeCheckInSos();
                            if (mounted) setState(() => _sendingSos = false);
                          },
                    child: Text(_sendingSos ? 'Sending...' : 'SOS Ping', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_remainingSeconds == 0)
                Wrap(
                  spacing: 6,
                  children: [15, 30, 60].map((mins) {
                    return ActionChip(
                      label: Text('Start ${mins}m Timer', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      backgroundColor: AppColors.coral.withValues(alpha: 0.08),
                      side: BorderSide(color: AppColors.coral.withValues(alpha: 0.25)),
                      onPressed: () => _startCheckInCountdown(mins),
                    );
                  }).toList(),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.emerald,
                      side: const BorderSide(color: AppColors.emerald),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    icon: const Icon(Icons.verified_user_outlined, size: 16),
                    label: const Text("I'm Safe — Cancel Auto-SOS Timer", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    onPressed: _markSafeAndCancelTimer,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
