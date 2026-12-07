import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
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
  });

  final AppUser currentUser;
  final TripPlan trip;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final String webhookUrl;
  final void Function(String url) onWebhookUrlChanged;
  final N8nDispatchResult? lastN8nResult;
  final Future<void> Function() onTriggerLiveN8nTest;
  final Future<void> Function() onTriggerSafeCheckInSos;
  final Future<N8nDispatchResult> Function(String query, {bool isError}) onSendQueryOrError;

  @override
  State<AgentTab> createState() => _AgentTabState();
}

class _AgentTabState extends State<AgentTab> {
  late final TextEditingController _urlController;
  final TextEditingController _queryController = TextEditingController();
  String _selectedMcpTool = 'get_trip_itinerary';
  String _mcpOutput = '';
  bool _testingN8n = false;
  bool _sendingSos = false;
  bool _sendingQuery = false;
  bool _isErrorReportMode = false;
  N8nDispatchResult? _queryResult;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.webhookUrl);
    _runMcpTool('get_trip_itinerary');
  }

  @override
  void dispose() {
    _urlController.dispose();
    _queryController.dispose();
    super.dispose();
  }

  void _runMcpTool(String tool) {
    const encoder = JsonEncoder.withIndent('  ');
    dynamic result;
    switch (tool) {
      case 'get_trip_itinerary':
        result = {
          'trip_id': widget.trip.id,
          'destination': widget.trip.destination,
          'disruption_active': widget.trip.isDisruptionActive,
          'activities_count': widget.trip.activities.length,
        };
        break;
      case 'calculate_min_settlement':
        final transfers = SettlementEngine.calculateMinTransfers(
          members: widget.trip.members,
          expenses: widget.expenses,
        );
        result = {
          'transfers_needed': transfers.length,
          'settlement': transfers.map((t) => '${t.from} -> ${t.to}: ₹${t.amount.toStringAsFixed(0)}').toList(),
        };
        break;
      case 'replan_weather_conflict':
        result = {
          'openclaw_weather': widget.trip.weatherStatus,
          'risk_score': widget.trip.weatherRiskScore,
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
          'weather_triggered': widget.packingItems.where((p) => p.weatherTriggered).map((p) => p.name).toList(),
        };
        break;
      default:
        result = {
          'expenses_logged': widget.expenses.length,
          'latest': widget.expenses.isNotEmpty ? widget.expenses.first.title : 'none',
        };
    }

    setState(() {
      _selectedMcpTool = tool;
      _mcpOutput = encoder.convert(result);
    });
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.lastN8nResult;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live n8n Cloud Bridge
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Live n8n Cloud Bridge',
                    style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  SoftPillBadge(
                    label: res?.success == true ? 'CONNECTED' : 'READY',
                    color: AppColors.sage,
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
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.border)),
                ),
              ),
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
                        style: TextStyle(color: res.success ? AppColors.sage : AppColors.amber, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        res.rawBody,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted, fontFamily: 'monospace', fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // User Query & Error Handler via n8n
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
                'Ask any travel/scam question or report an app error — n8n handles it and replies on your WhatsApp.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  (label: '${widget.trip.destination.split(',').first} scam', isError: false),
                  (label: 'Weather backup plan', isError: false),
                  (label: 'Smart packing list', isError: false),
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
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Custom MCP Server Tools Console
        CleanCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Custom MCP Server Tools', style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w800)),
                  SoftPillBadge(label: '5 Tools', color: AppColors.sage),
                ],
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
                    onSelected: (_) => _runMcpTool(tool),
                  );
                }).toList(),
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
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Night-Travel Safe Check-In SOS
        CleanCard(
          borderColor: AppColors.coral.withValues(alpha: 0.3),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('Safe Return Check-In SOS', style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800)),
                    SizedBox(height: 3),
                    Text(
                      'Sends live trip alert to group via n8n if night check-in is missed.',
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
        ),
      ],
    );
  }
}
