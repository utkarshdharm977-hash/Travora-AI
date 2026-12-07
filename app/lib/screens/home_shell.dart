import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/screens/agent_tab.dart';
import 'package:tripcraft_ai/screens/bookings_tab.dart';
import 'package:tripcraft_ai/screens/explore_tab.dart';
import 'package:tripcraft_ai/screens/itinerary_tab.dart';
import 'package:tripcraft_ai/screens/rag_tab.dart';
import 'package:tripcraft_ai/screens/split_tab.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.currentUser,
    this.onUserUpdated,
    this.onLogout,
    this.httpClient,
  });

  final AppUser? currentUser;
  final void Function(AppUser user)? onUserUpdated;
  final VoidCallback? onLogout;
  final http.Client? httpClient;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _currentIndex = 0; // 0: Home, 1: Itinerary, 2: Bookings, 3: Split & AI
  int _toolsSubIndex = 0; // 0: Split & UPI, 1: Scam RAG, 2: n8n / MCP
  late AppUser _activeUser;
  late UserRole _role;
  late TripPlan _trip;
  late List<TripExpense> _expenses;
  late List<PackingItem> _packingItems;
  late List<InsiderGuide> _guides;

  bool _isReplanning = false;
  int _replanStep = 0;
  bool _hasCustomExpenses = false;
  String _webhookUrl = N8nWebhookService.defaultProductionUrl;
  N8nDispatchResult? _lastN8nResult;

  @override
  void initState() {
    super.initState();
    _activeUser = widget.currentUser ?? AppUser.demoDefault();
    _role = _activeUser.role;
    _trip = TripSeedData.createInitialTrip();
    _expenses = TripSeedData.initialExpenses();
    _packingItems = TripSeedData.initialPackingList();
    _guides = List<InsiderGuide>.from(TripSeedData.insiderGuides());
  }

  Future<N8nDispatchResult> _dispatchToN8n(Map<String, dynamic> payload) {
    final enriched = <String, dynamic>{
      ...payload,
      'user_name': _activeUser.name,
      if (_activeUser.whatsappAlertsEnabled && _activeUser.whatsappPhone.isNotEmpty)
        'whatsapp_phone': _activeUser.whatsappPhone,
    };
    return N8nWebhookService.sendTripEvent(
      webhookUrl: _webhookUrl,
      payload: enriched,
      client: widget.httpClient,
    );
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        content: Text(msg, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ),
    );
  }

  Future<void> _triggerWeatherDisruption() async {
    if (_role == UserRole.guest) {
      _showMessage('Guest role cannot trigger AI replanning. Switch to Organizer.');
      return;
    }

    setState(() {
      _isReplanning = true;
      _replanStep = 1;
    });

    final webhookFuture = _dispatchToN8n({
      'trip_id': _trip.id,
      'destination': _trip.destination,
      'event_type': 'DISRUPTION_REPLAN',
      'weather_condition': 'HEAVY_RAIN',
      'day_number': 2,
      'group_size': _trip.members.length,
    });

    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (mounted) setState(() => _replanStep = 2);

    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (mounted) setState(() => _replanStep = 3);

    final result = await webhookFuture;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;

    final updatedActivities = _trip.activities.map((act) {
      if (act.day == 2 && act.isOutdoor) {
        return TripSeedData.swapToIndoorAlternative(act, destination: _trip.destination);
      }
      return act;
    }).toList();

    final hasRainGear = _packingItems.any((p) => p.name.contains('Raincoat'));
    final updatedPacking = hasRainGear
        ? _packingItems
        : [
            PackingItem(
              id: 'pk-rain-${DateTime.now().millisecond}',
              name: 'Compact Raincoat + Waterproof Phone Pouch',
              category: 'Weather Gear',
              checked: false,
              weatherTriggered: true,
            ),
            ..._packingItems,
          ];

    setState(() {
      _replanStep = 4;
      _isReplanning = false;
      _lastN8nResult = result;
      _packingItems = updatedPacking;
      _trip = _trip.copyWith(
        weatherStatus: 'Heavy Rain Alert · Outdoor Day 2 Auto-Swapped',
        weatherRiskScore: 88,
        isDisruptionActive: true,
        activities: updatedActivities,
      );
    });

    _showMessage(
      result.success
          ? 'Storm Shield triggered via n8n! Day 2 swapped & Rain gear added.'
          : 'Storm Shield activated! Day 2 swapped & Rain gear added.',
    );
  }

  void _restoreOriginalPlan() {
    setState(() {
      _trip = TripSeedData.generatePresetTrip(
        destination: _trip.destination,
        days: _trip.days,
        budget: _trip.totalBudget,
        vibe: _trip.vibe,
      );
      _replanStep = 0;
    });
    _showMessage('Original sunny itinerary restored.');
  }

  Future<void> _dispatchDestinationSearch(TripPlan trip) async {
    final result = await _dispatchToN8n({
      'trip_id': trip.id,
      'destination': trip.destination,
      'event_type': 'DESTINATION_SEARCH',
      'weather_condition': trip.isDisruptionActive ? 'HEAVY_RAIN' : 'CLEAR',
      'days': trip.days,
      'budget': trip.totalBudget.round(),
      'vibe': trip.vibe,
      'group_size': trip.members.length,
    });
    if (!mounted) return;
    setState(() => _lastN8nResult = result);
    if (result.whatsappSent) {
      _showMessage('WhatsApp brief for ${trip.destination} sent to ${_activeUser.formattedPhone}!');
    }
  }

  void _generateNewTrip({
    required String destination,
    required int days,
    required double budget,
    required String vibe,
  }) {
    final nextTrip = TripSeedData.generatePresetTrip(
      destination: destination,
      days: days,
      budget: budget,
      vibe: vibe,
    );
    setState(() {
      _trip = nextTrip;
      _packingItems = TripSeedData.packingForDestination(_trip.destination);
      if (!_hasCustomExpenses) {
        _expenses = TripSeedData.expensesForDestination(_trip.destination, _trip.members);
      }
      _replanStep = 0;
      _currentIndex = 1;
    });
    _showMessage('Crafted $days-day AI plan for ${_trip.destination}!');
    unawaited(_dispatchDestinationSearch(nextTrip));
  }

  void _selectDestinationPreset(String destination) {
    final nextTrip = TripSeedData.generatePresetTrip(
      destination: destination,
      days: _trip.days,
      budget: _trip.totalBudget,
      vibe: '',
    );
    setState(() {
      _trip = nextTrip;
      _packingItems = TripSeedData.packingForDestination(_trip.destination);
      if (!_hasCustomExpenses) {
        _expenses = TripSeedData.expensesForDestination(_trip.destination, _trip.members);
      }
      _replanStep = 0;
      _currentIndex = 1;
    });
    _showMessage('Switched itinerary to ${_trip.destination}!');
    unawaited(_dispatchDestinationSearch(nextTrip));
  }

  void _addActivity(ItineraryActivity activity) {
    final updated = [..._trip.activities, activity]..sort((a, b) => a.day.compareTo(b.day));
    setState(() {
      _trip = _trip.copyWith(activities: updated);
    });
    _showMessage('Added "${activity.title}" to Day ${activity.day}!');
  }

  void _deleteActivity(String activityId) {
    setState(() {
      _trip = _trip.copyWith(
        activities: _trip.activities.where((a) => a.id != activityId).toList(),
      );
    });
    _showMessage('Activity removed from itinerary.');
  }

  void _addExpense(TripExpense expense) {
    setState(() {
      _hasCustomExpenses = true;
      _expenses = [expense, ..._expenses];
    });
    _showMessage('Added "${expense.title}" (₹${expense.amount.toStringAsFixed(0)}) & recalculated graph!');
  }

  void _addInsiderGuide(InsiderGuide guide) {
    setState(() {
      _guides = [guide, ..._guides];
    });
    _showMessage('Indexed "${guide.title}" into RAG Vector KB!');
  }

  Future<void> _sendSettlementToN8n(List<SettlementTransfer> transfers) async {
    final result = await _dispatchToN8n({
      'trip_id': _trip.id,
      'destination': _trip.destination,
      'event_type': 'SETTLEMENT_SUMMARY',
      'weather_condition': 'CLEAR',
      'transfers': transfers
          .map((t) => {'from': t.from, 'to': t.to, 'amount': t.amount})
          .toList(),
    });
    if (!mounted) return;
    setState(() => _lastN8nResult = result);
    _showMessage(result.message);
  }

  Future<void> _triggerLiveN8nTest() async {
    final result = await _dispatchToN8n({
      'trip_id': _trip.id,
      'destination': _trip.destination,
      'event_type': 'WEATHER_CHECK',
      'weather_condition': _trip.isDisruptionActive ? 'HEAVY_RAIN' : 'CLEAR',
      'day_number': 2,
      'group_size': _trip.members.length,
    });
    if (!mounted) return;
    setState(() => _lastN8nResult = result);
    _showMessage(result.message);
  }

  Future<void> _triggerSafeCheckInSos() async {
    final result = await _dispatchToN8n({
      'trip_id': _trip.id,
      'destination': _trip.destination,
      'event_type': 'SAFE_CHECKIN_SOS',
      'weather_condition': 'STORM',
      'triggered_by': _activeUser.name,
    });
    if (!mounted) return;
    setState(() => _lastN8nResult = result);
    _showMessage('SOS Check-In Ping sent (${result.success ? "n8n HTTP ${result.statusCode}" : "offline fallback"})');
  }

  Future<N8nDispatchResult> _sendQueryOrErrorToN8n(
    String query, {
    bool isError = false,
  }) async {
    final result = await _dispatchToN8n({
      'trip_id': _trip.id,
      'destination': _trip.destination,
      'event_type': isError ? 'REPORT_ERROR' : 'USER_QUERY',
      'query': query,
      if (isError) 'error_message': query,
      'days': _trip.days,
      'budget': _trip.totalBudget.round(),
      'group_size': _trip.members.length,
    });
    if (!mounted) return result;
    setState(() => _lastN8nResult = result);
    _showMessage(result.message);
    return result;
  }

  void _togglePackingItem(String id) {
    setState(() {
      _packingItems = _packingItems
          .map((p) => p.id == id ? p.copyWith(checked: !p.checked) : p)
          .toList();
    });
  }

  void _addPackingItem(String name, String category) {
    setState(() {
      _packingItems = [
        PackingItem(
          id: 'pk-${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          category: category,
          checked: false,
        ),
        ..._packingItems,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final totalSpent = _expenses.fold<double>(0, (sum, e) => sum + e.amount);
    final topPad = MediaQuery.of(context).padding.top;

    final toolsHub = ListView(
      padding: EdgeInsets.fromLTRB(20, topPad + 10, 20, 112),
      children: [
        const Text(
          'Split, Insider & AI Hub',
          style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _ToolSwitchPill(label: 'Split & UPI', active: _toolsSubIndex == 0, onTap: () => setState(() => _toolsSubIndex = 0)),
            const SizedBox(width: 8),
            _ToolSwitchPill(label: 'Scam RAG', active: _toolsSubIndex == 1, onTap: () => setState(() => _toolsSubIndex = 1)),
            const SizedBox(width: 8),
            _ToolSwitchPill(label: 'n8n & MCP', active: _toolsSubIndex == 2, onTap: () => setState(() => _toolsSubIndex = 2)),
          ],
        ),
        const SizedBox(height: 14),
        if (_toolsSubIndex == 0)
          SplitTab(
            members: _trip.members,
            expenses: _expenses,
            role: _role,
            onAddExpense: _addExpense,
            onSendSettlementToN8n: _sendSettlementToN8n,
          )
        else if (_toolsSubIndex == 1)
          RagTab(
            guides: _guides,
            role: _role,
            currentDestination: _trip.destination,
            onAddGuide: _addInsiderGuide,
          )
        else
          AgentTab(
            currentUser: _activeUser,
            trip: _trip,
            expenses: _expenses,
            packingItems: _packingItems,
            webhookUrl: _webhookUrl,
            onWebhookUrlChanged: (url) => _webhookUrl = url,
            lastN8nResult: _lastN8nResult,
            onTriggerLiveN8nTest: _triggerLiveN8nTest,
            onTriggerSafeCheckInSos: _triggerSafeCheckInSos,
            onSendQueryOrError: _sendQueryOrErrorToN8n,
          ),
      ],
    );

    final pages = [
      ExploreTab(
        currentUser: _activeUser,
        trip: _trip,
        role: _role,
        onSelectDestinationPreset: _selectDestinationPreset,
        onGenerateNewTrip: _generateNewTrip,
        onNavigateToTab: (tabIdx, {subToolIndex}) {
          setState(() {
            _currentIndex = tabIdx;
            if (subToolIndex != null) _toolsSubIndex = subToolIndex;
          });
        },
        onRoleChange: (r) {
          setState(() {
            _role = r;
            _activeUser = _activeUser.copyWith(role: r);
          });
          widget.onUserUpdated?.call(_activeUser);
          _showMessage('Role switched to ${r.label}');
        },
        onUserUpdated: (updated) {
          setState(() {
            _activeUser = updated;
            _role = updated.role;
          });
          widget.onUserUpdated?.call(updated);
          _showMessage(
            updated.whatsappAlertsEnabled
                ? 'WhatsApp alerts enabled for ${updated.formattedPhone}'
                : 'WhatsApp alerts paused',
          );
        },
        onLogout: () {
          widget.onLogout?.call();
        },
      ),
      ItineraryTab(
        trip: _trip,
        totalSpent: totalSpent,
        role: _role,
        isReplanning: _isReplanning,
        replanStep: _replanStep,
        onTriggerWeatherDisruption: _triggerWeatherDisruption,
        onRestoreOriginalPlan: _restoreOriginalPlan,
        onAddActivity: _addActivity,
        onDeleteActivity: _deleteActivity,
        onGenerateNewTrip: _generateNewTrip,
        onSelectDestinationPreset: _selectDestinationPreset,
        onJumpToSplitOrTools: (subIdx) {
          setState(() {
            _toolsSubIndex = subIdx;
            _currentIndex = 3;
          });
        },
      ),
      BookingsTab(
        trip: _trip,
        totalSpent: totalSpent,
        packingItems: _packingItems,
        onTogglePacking: _togglePackingItem,
        onAddPacking: _addPackingItem,
        onSyncN8nTicket: _triggerLiveN8nTest,
      ),
      toolsHub,
    ];

    return CleanBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          child: KeyedSubtree(key: ValueKey(_currentIndex), child: pages[_currentIndex]),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.ink.withValues(alpha: 0.08),
                          blurRadius: 22,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        _BottomNavItem(
                          icon: Icons.home_outlined,
                          activeIcon: Icons.home_rounded,
                          label: 'Home',
                          active: _currentIndex == 0,
                          onTap: () => setState(() => _currentIndex = 0),
                        ),
                        _BottomNavItem(
                          icon: Icons.calendar_today_outlined,
                          activeIcon: Icons.calendar_today_rounded,
                          label: 'Itinerary',
                          active: _currentIndex == 1,
                          onTap: () => setState(() => _currentIndex = 1),
                        ),
                        _BottomNavItem(
                          icon: Icons.confirmation_number_outlined,
                          activeIcon: Icons.confirmation_number_rounded,
                          label: 'Bookings',
                          active: _currentIndex == 2,
                          onTap: () => setState(() => _currentIndex = 2),
                        ),
                        _BottomNavItem(
                          icon: Icons.account_balance_wallet_outlined,
                          activeIcon: Icons.account_balance_wallet_rounded,
                          label: 'Split',
                          active: _currentIndex == 3 && _toolsSubIndex == 0,
                          onTap: () => setState(() {
                            _currentIndex = 3;
                            _toolsSubIndex = 0;
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _FloatingAiNavButton(
                  active: _currentIndex == 3 && _toolsSubIndex != 0,
                  onTap: () => setState(() {
                    _currentIndex = 3;
                    if (_toolsSubIndex == 0) _toolsSubIndex = 2;
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolSwitchPill extends StatelessWidget {
  const _ToolSwitchPill({required this.label, required this.active, required this.onTap});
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
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.sage : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? AppColors.sage : AppColors.border),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(color: active ? Colors.white : AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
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
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          decoration: BoxDecoration(
            color: active ? AppColors.sageSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? activeIcon : icon,
                size: 20,
                color: active ? AppColors.sage : AppColors.ink.withValues(alpha: 0.72),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: active ? AppColors.sage : AppColors.muted,
                    fontSize: 10.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingAiNavButton extends StatelessWidget {
  const _FloatingAiNavButton({
    required this.active,
    required this.onTap,
  });

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'AI & Agents Hub',
      child: InkWell(
        key: const Key('floating_ai_nav_button'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          width: 58,
          height: 58,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF4B6F50),
                Color(0xFF5FA777),
                Color(0xFFE09F3E),
                Color(0xFF3E7B52),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.sage.withValues(alpha: active ? 0.34 : 0.22),
                blurRadius: active ? 18 : 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? AppColors.sage : Colors.white,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 20,
                  color: active ? Colors.white : AppColors.sage,
                ),
                const SizedBox(height: 1),
                Text(
                  'AI',
                  style: TextStyle(
                    fontSize: 8.5,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                    color: active ? Colors.white : AppColors.sage,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
