import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/screens/ai_chatbot_tab.dart';
import 'package:tripcraft_ai/screens/bookings_tab.dart';
import 'package:tripcraft_ai/screens/explore_tab.dart';
import 'package:tripcraft_ai/screens/itinerary_tab.dart';
import 'package:tripcraft_ai/screens/rag_tab.dart';
import 'package:tripcraft_ai/screens/split_tab.dart';
import 'package:tripcraft_ai/services/ai_assistant_service.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';
import 'package:tripcraft_ai/services/group_trip_sync_service.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/trip_alarm_service.dart';
import 'package:tripcraft_ai/services/voice_call_service.dart';
import 'package:tripcraft_ai/widgets/ai_brand_icon.dart';
import 'package:tripcraft_ai/widgets/ai_voice_call_sheet.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:tripcraft_ai/widgets/packing_quick_sheet.dart';
import 'package:tripcraft_ai/widgets/trip_alarm_sheet.dart';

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
  int _currentIndex = 0; // 0: Home, 1: Itinerary, 2: Bookings, 3: Split / Scam RAG / AI
  int _toolsSubIndex = 0; // 0: Split & UPI, 1: Scam RAG, 2: AI Chat (via Floating AI button)
  late AppUser _activeUser;
  late UserRole _role;
  late TripPlan _trip;
  late List<TripExpense> _expenses;
  late List<PackingItem> _packingItems;
  late List<InsiderGuide> _guides;
  late List<TripBooking> _bookings;

  bool _isReplanning = false;
  int _replanStep = 0;
  bool _hasCustomExpenses = false;
  final String _webhookUrl = N8nWebhookService.defaultProductionUrl;
  final String _backendBaseUrl = BackendApiService.baseUrl;
  String? _lastViewedPlaceKey;
  String? _connectedGroupLeaderName;
  Timer? _callPollTimer;
  Timer? _startupCallTimer;
  bool _isVoiceCallDialogOpen = false;
  bool _isAlarmDialogOpen = false;
  final Set<String> _handledCallIds = {};
  final TripAlarmService _alarmService = TripAlarmService();
  Future<TripPlan?>? _pendingTripCreate;

  @override
  void initState() {
    super.initState();
    _alarmService.onAlarmTriggered = _handleTriggeredTripAlarm;
    _activeUser = widget.currentUser ?? AppUser.demoDefault();
    _role = _activeUser.role;
    if (_activeUser.isFreshRegistration) {
      _trip = TripSeedData.createEmptyTrip(memberName: _activeUser.name);
      _expenses = [];
      _packingItems = [];
      _bookings = [];
    } else {
      _trip = TripSeedData.createInitialTrip();
      _expenses = TripSeedData.initialExpenses();
      _packingItems = TripSeedData.initialPackingList();
      _bookings = TripSeedData.bookingsForTrip(_trip);
    }
    _guides = List<InsiderGuide>.from(TripSeedData.insiderGuides());
    final pendingStartup = VoiceCallService.takePendingStartupCall();
    if (pendingStartup != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_presentIncomingVoiceCall(pendingStartup));
      });
    }
    if (BackendApiService.isConfigured) {
      unawaited(_hydrateFromBackend());
      _startCallPolling();
    }
  }

  @override
  void dispose() {
    _callPollTimer?.cancel();
    _startupCallTimer?.cancel();
    _alarmService.dispose();
    super.dispose();
  }

  void _openPackingQuickSheet() {
    if (!mounted) return;
    unawaited(
      showPackingQuickSheet(
        context: context,
        destination: _trip.destination,
        packingItems: _packingItems,
        onTogglePacking: _togglePackingItem,
        onAddPacking: _addPackingItem,
        onOpenAlarmSheet: _openTripAlarmSheet,
        onOpenFullBookings: () => setState(() => _currentIndex = 2),
      ),
    );
  }

  void _openTripAlarmSheet() {
    if (!mounted) return;
    unawaited(
      showTripAlarmSheet(
        context: context,
        alarmService: _alarmService,
        destination: _trip.destination,
        packingItems: _packingItems,
        onOpenPackingSheet: _openPackingQuickSheet,
      ),
    );
  }

  void _handleTriggeredTripAlarm(TripAlarmEntry entry) {
    if (!mounted || _isAlarmDialogOpen) return;
    _isAlarmDialogOpen = true;
    unawaited(
      showTripAlarmRingingDialog(
        context: context,
        alarmService: _alarmService,
        entry: entry,
        packingItems: _packingItems,
        onOpenPackingSheet: _openPackingQuickSheet,
      ).whenComplete(() {
        _isAlarmDialogOpen = false;
      }),
    );
  }

  void _applySyncedGroupPayload(GroupTripSyncPayload payload) {
    setState(() {
      _trip = payload.trip;
      if (payload.bookings.isNotEmpty) {
        _bookings = payload.bookings;
      }
      _expenses = payload.expenses;
      if (payload.packingItems.isNotEmpty) {
        _packingItems = payload.packingItems;
      }
      _connectedGroupLeaderName = payload.leaderName;
    });
    _showMessage("Synced with ${payload.leaderName}'s ${payload.trip.destination} trip!");
  }

  Future<bool> _refreshGroupSyncFromBackend() async {
    if (!BackendApiService.isConfigured) return false;
    final bundle = await BackendApiService.fetchTripBundleById(
      tripId: _trip.id,
      client: widget.httpClient,
    );
    if (!mounted || bundle == null) return false;
    setState(() {
      _trip = bundle.trip;
      if (bundle.bookings.isNotEmpty) _bookings = bundle.bookings;
      _expenses = bundle.expenses;
      if (bundle.packingItems.isNotEmpty) _packingItems = bundle.packingItems;
    });
    return true;
  }

  void _startCallPolling() {
    if (_callPollTimer != null || !BackendApiService.isConfigured || widget.httpClient != null) {
      return;
    }
    _startupCallTimer ??= Timer(const Duration(milliseconds: 1200), () {
      if (!mounted || _isVoiceCallDialogOpen || !BackendApiService.isConfigured) return;
      final startup = VoiceCallService.takePendingStartupCall();
      if (startup != null) {
        unawaited(_presentIncomingVoiceCall(startup));
      } else {
        unawaited(_checkPendingInAppCalls());
      }
    });
    _callPollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && !_isVoiceCallDialogOpen && BackendApiService.isConfigured) {
        final startup = VoiceCallService.takePendingStartupCall();
        if (startup != null) {
          unawaited(_presentIncomingVoiceCall(startup));
        } else {
          unawaited(_checkPendingInAppCalls());
        }
      }
    });
  }

  Future<void> _checkPendingInAppCalls() async {
    final pending = await VoiceCallService.fetchPendingInAppCalls(
      userId: _activeUser.email,
      client: widget.httpClient,
    );
    if (!mounted || pending.isEmpty || _isVoiceCallDialogOpen) return;
    final next = pending.firstWhere(
      (c) => !_handledCallIds.contains(c.id),
      orElse: () => const VoiceCallSession(
        id: '',
        tripId: null,
        userName: '',
        phoneNumber: '',
        callPurpose: 'WEATHER_ALERT',
        preferredChannel: 'HYBRID_SIM_FIRST',
        activeChannel: 'INTERNET_CALL',
        status: '',
        fallbackTriggered: false,
        fallbackReason: null,
        transcript: [],
        actionTaken: null,
        outcomeSummary: null,
      ),
    );
    if (next.id.isNotEmpty) {
      await _presentIncomingVoiceCall(next);
    }
  }

  Future<void> _presentIncomingVoiceCall(VoiceCallSession session) async {
    if (!mounted || _isVoiceCallDialogOpen) return;
    _handledCallIds.add(session.id);
    _isVoiceCallDialogOpen = true;
    try {
      await showDialog<VoiceCallSession>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AiVoiceCallDialog(
          initialSession: session,
          httpClient: widget.httpClient,
          localContext: AppAiContext(
            user: _activeUser,
            trip: _trip,
            expenses: _expenses,
            packingItems: _packingItems,
            bookings: _bookings,
            guides: _guides,
            backendBaseUrl: _backendBaseUrl,
          ),
          onActionExecuted: (action) {
            if (!mounted) return;
            if (action.startsWith('WEATHER_REPLANNED')) {
              unawaited(_triggerWeatherDisruption());
            } else if (action == 'SAFE_CHECKIN_CONFIRMED') {
              _showMessage('Safe Check-In confirmed on AI Voice Call!');
            } else if (action == 'SOS_ESCALATED') {
              unawaited(_triggerSafeCheckInSos());
            }
          },
        ),
      );
    } finally {
      _isVoiceCallDialogOpen = false;
    }
  }

  Future<VoiceCallSession> _triggerHybridAiCall({
    required String callPurpose,
    String preferredChannel = 'HYBRID_SIM_FIRST',
    String? customMessage,
  }) async {
    final session = await VoiceCallService.triggerHybridCall(
      user: _activeUser,
      trip: _trip,
      callPurpose: callPurpose,
      preferredChannel: preferredChannel,
      customMessage: customMessage,
      client: widget.httpClient,
    );
    if (!mounted) return session;

    if (session.isInternetCall) {
      if (session.fallbackTriggered) {
        _showMessage(session.readableFallbackReason);
      }
      await _presentIncomingVoiceCall(session);
    } else {
      _showMessage(
        'SIM call dialing ${session.phoneNumber}... Agar answer/limit issue aaya toh automatically Internet Call ring hogi!',
      );
    }
    return session;
  }

  Future<void> _hydrateFromBackend() async {
    if (_activeUser.isFreshRegistration) {
      final guides = await BackendApiService.fetchRagGuides(client: widget.httpClient);
      if (!mounted || guides.isEmpty) return;
      setState(() {
        _guides = guides;
      });
      return;
    }
    final payload = await BackendApiService.hydrateActiveTrip(
      _activeUser,
      preferredTripId: _trip.id,
      client: widget.httpClient,
    );
    if (!mounted || payload == null) return;
    setState(() {
      _trip = payload.trip;
      if (payload.expenses.isNotEmpty) {
        _expenses = payload.expenses;
      }
      if (payload.packingItems.isNotEmpty) {
        _packingItems = payload.packingItems;
      }
      if (payload.bookings.isNotEmpty) {
        _bookings = payload.bookings;
      }
      if (payload.guides.isNotEmpty) {
        _guides = payload.guides;
      }
    });
  }

  Future<void> _runWithSyncedTripId(Future<void> Function(String tripId) action) async {
    final pending = _pendingTripCreate;
    if (pending != null) {
      await pending;
    }
    if (!mounted) return;
    await action(_trip.id);
  }

  void _syncCreatedTripToBackend({
    required String destination,
    required int days,
    required double budget,
    required String vibe,
    required List<String> members,
  }) {
    if (!BackendApiService.isConfigured) return;
    final future = BackendApiService.createTrip(
      destination: destination,
      days: days,
      budget: budget,
      vibe: vibe,
      members: members,
      client: widget.httpClient,
    );
    _pendingTripCreate = future;
    unawaited(
      future.then((created) {
        if (identical(_pendingTripCreate, future)) {
          _pendingTripCreate = null;
        }
        if (!mounted || created == null) return;
        setState(() {
          final existingTitles = created.activities.map((a) => a.title).toSet();
          final extraActivities = _trip.activities
              .where((a) => !existingTitles.contains(a.title))
              .toList();
          _trip = created.copyWith(
            activities: [...created.activities, ...extraActivities],
            members: _trip.members.isNotEmpty ? _trip.members : created.members,
          );
        });
      }),
    );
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

  void _removeDestination() {
    setState(() {
      _trip = _trip.copyWith(
        destination: '',
        vibe: '',
        weatherStatus: 'No destination selected',
        weatherRiskScore: 0,
        isDisruptionActive: false,
        activities: const [],
        distanceKm: 0,
        temperatureC: 0,
        airportCode: '---',
        stayName: '',
        flightDuration: '',
      );
      _replanStep = 0;
    });
    _showMessage('Destination removed. Screen cleared!');
  }

  Future<void> _triggerWeatherDisruption() async {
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
      _packingItems = updatedPacking;
      _trip = _trip.copyWith(
        weatherStatus: 'Heavy Rain Alert · Outdoor Day 2 Auto-Swapped',
        weatherRiskScore: 88,
        isDisruptionActive: true,
        activities: updatedActivities,
      );
    });

    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.replanTrip(tripId, client: widget.httpClient)));
    }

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
    if (result.whatsappSent) {
      _showMessage('WhatsApp brief for ${trip.destination} sent to ${_activeUser.formattedPhone}!');
    }
  }

  Future<void> _dispatchPlaceViewed(ItineraryActivity activity) async {
    final key = '${_trip.destination}::${activity.title}';
    if (_lastViewedPlaceKey == key) return;
    _lastViewedPlaceKey = key;

    final result = await _dispatchToN8n({
      'trip_id': _trip.id,
      'destination': _trip.destination,
      'event_type': 'PLACE_VIEWED',
      'place_name': activity.title,
      'place_location': activity.location,
      'insider_tip': activity.insiderTip,
      'days': _trip.days,
      'budget': _trip.totalBudget.round(),
      'group_size': _trip.members.length,
    });
    if (!mounted) return;
    if (result.whatsappSent) {
      _showMessage('WhatsApp spot guide for ${activity.title} sent!');
    }
  }

  void _syncBookingsForTrip(TripPlan nextTrip) {
    final userCustom = _bookings.where((b) => b.isUserAdded).toList();
    if (_activeUser.isFreshRegistration) {
      _bookings = userCustom;
    } else {
      _bookings = [...userCustom, ...TripSeedData.bookingsForTrip(nextTrip)];
    }
  }

  void _generateNewTrip({
    required String destination,
    required int days,
    required double budget,
    required String vibe,
  }) {
    var nextTrip = TripSeedData.generatePresetTrip(
      destination: destination,
      days: days,
      budget: budget,
      vibe: vibe,
    );
    if (_activeUser.isFreshRegistration) {
      nextTrip = nextTrip.copyWith(members: _trip.members);
    }
    setState(() {
      _trip = nextTrip;
      if (!_activeUser.isFreshRegistration) {
        _packingItems = TripSeedData.packingForDestination(_trip.destination);
      }
      _syncBookingsForTrip(nextTrip);
      if (!_hasCustomExpenses && !_activeUser.isFreshRegistration) {
        _expenses = TripSeedData.expensesForDestination(_trip.destination, _trip.members);
      }
      _replanStep = 0;
      _currentIndex = 1;
    });
    _showMessage('Crafted $days-day AI plan for ${_trip.destination}!');
    unawaited(_dispatchDestinationSearch(nextTrip));
    _syncCreatedTripToBackend(
      destination: destination,
      days: days,
      budget: budget,
      vibe: vibe,
      members: nextTrip.members,
    );
  }

  void _selectDestinationPreset(String destination) {
    final effectiveDays = _trip.days > 0 ? _trip.days : 4;
    final effectiveBudget = _trip.totalBudget > 0 ? _trip.totalBudget : 20000.0;
    var nextTrip = TripSeedData.generatePresetTrip(
      destination: destination,
      days: effectiveDays,
      budget: effectiveBudget,
      vibe: '',
    );
    if (_activeUser.isFreshRegistration) {
      nextTrip = nextTrip.copyWith(members: _trip.members);
    }
    setState(() {
      _trip = nextTrip;
      if (!_activeUser.isFreshRegistration) {
        _packingItems = TripSeedData.packingForDestination(_trip.destination);
      }
      _syncBookingsForTrip(nextTrip);
      if (!_hasCustomExpenses && !_activeUser.isFreshRegistration) {
        _expenses = TripSeedData.expensesForDestination(_trip.destination, _trip.members);
      }
      _replanStep = 0;
      _currentIndex = 1;
    });
    _showMessage('Switched itinerary to ${_trip.destination}!');
    unawaited(_dispatchDestinationSearch(nextTrip));
    _syncCreatedTripToBackend(
      destination: destination,
      days: nextTrip.days,
      budget: nextTrip.totalBudget,
      vibe: nextTrip.vibe,
      members: nextTrip.members,
    );
  }

  void _addActivity(ItineraryActivity activity) {
    final updated = [..._trip.activities, activity]..sort((a, b) => a.day.compareTo(b.day));
    setState(() {
      _trip = _trip.copyWith(activities: updated);
    });
    _showMessage('Added "${activity.title}" to Day ${activity.day}!');
    if (BackendApiService.isConfigured) {
      unawaited(
        _runWithSyncedTripId((tripId) async {
          final saved = await BackendApiService.addActivity(tripId, activity, client: widget.httpClient);
          if (!mounted || saved == null) return;
          setState(() {
            _trip = _trip.copyWith(
              activities: _trip.activities.map((a) => a.id == activity.id ? saved : a).toList(),
            );
          });
        }),
      );
    }
  }

  void _deleteActivity(String activityId) {
    setState(() {
      _trip = _trip.copyWith(
        activities: _trip.activities.where((a) => a.id != activityId).toList(),
      );
    });
    _showMessage('Activity removed from itinerary.');
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.deleteActivity(tripId, activityId, client: widget.httpClient)));
    }
  }

  void _addExpense(TripExpense expense) {
    setState(() {
      _hasCustomExpenses = true;
      _expenses = [expense, ..._expenses];
    });
    _showMessage('Added "${expense.title}" (₹${expense.amount.toStringAsFixed(0)}) & recalculated graph!');
    if (BackendApiService.isConfigured) {
      unawaited(
        _runWithSyncedTripId((tripId) async {
          final saved = await BackendApiService.addExpense(tripId, expense, client: widget.httpClient);
          if (!mounted || saved == null) return;
          final merged = saved.copyWith(
            place: expense.place,
            isPoolDeposit: expense.isPoolDeposit,
            paidFromPool: expense.paidFromPool,
            verifiedBy: expense.verifiedBy,
            receiptNote: expense.receiptNote,
            receiptBytes: expense.receiptBytes,
          );
          setState(() {
            _expenses = _expenses.map((e) => e.id == expense.id ? merged : e).toList();
          });
        }),
      );
    }
  }

  void _updateExpense(TripExpense updated) {
    setState(() {
      _hasCustomExpenses = true;
      _expenses = _expenses.map((e) => e.id == updated.id ? updated : e).toList();
    });
    _showMessage('Updated "${updated.title}" & recalculated graph!');
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.updateExpense(tripId, updated, client: widget.httpClient)));
    }
  }

  void _deleteExpense(String id) {
    final removedIndex = _expenses.indexWhere((e) => e.id == id);
    if (removedIndex == -1) return;
    final removed = _expenses[removedIndex];
    setState(() {
      _hasCustomExpenses = true;
      _expenses = _expenses.where((e) => e.id != id).toList();
    });
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.deleteExpense(tripId, id, client: widget.httpClient)));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        content: Text('Deleted "${removed.title}"', style: const TextStyle(color: Colors.white, fontSize: 12)),
        action: SnackBarAction(
          label: 'Undo',
          textColor: AppColors.sageSoft,
          onPressed: () {
            if (!mounted) return;
            setState(() {
              final next = List<TripExpense>.from(_expenses);
              next.insert(removedIndex.clamp(0, next.length), removed);
              _expenses = next;
            });
            if (BackendApiService.isConfigured) {
              unawaited(_runWithSyncedTripId((tripId) => BackendApiService.addExpense(tripId, removed, client: widget.httpClient)));
            }
          },
        ),
      ),
    );
  }

  void _addMember(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (_trip.members.any((m) => m.toLowerCase() == trimmed.toLowerCase())) {
      _showMessage('$trimmed is already in the squad.');
      return;
    }
    final nextMembers = [..._trip.members, trimmed];
    setState(() {
      _trip = _trip.copyWith(members: nextMembers);
    });
    _showMessage('Added $trimmed to the trip squad!');
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.updateTripMembers(tripId, nextMembers, client: widget.httpClient)));
    }
  }

  void _removeMember(String name) {
    if (_trip.members.length <= 2) {
      _showMessage('At least 2 members are required for group split.');
      return;
    }
    final nextMembers = _trip.members.where((m) => m != name).toList();
    setState(() {
      _trip = _trip.copyWith(members: nextMembers);
    });
    _showMessage('Removed $name from squad.');
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.updateTripMembers(tripId, nextMembers, client: widget.httpClient)));
    }
  }

  void _addInsiderGuide(InsiderGuide guide) {
    setState(() {
      _guides = [guide, ..._guides];
    });
    _showMessage('Indexed "${guide.title}" into RAG Vector KB!');
    if (BackendApiService.isConfigured) {
      unawaited(BackendApiService.addRagGuide(guide, client: widget.httpClient));
    }
  }

  Future<N8nDispatchResult> _sendSettlementToN8n(List<SettlementTransfer> transfers) async {
    final result = await _dispatchToN8n({
      'trip_id': _trip.id,
      'destination': _trip.destination,
      'event_type': 'SETTLEMENT_SUMMARY',
      'weather_condition': 'CLEAR',
      'transfers': transfers
          .map((t) => {'from': t.from, 'to': t.to, 'amount': t.amount})
          .toList(),
    });
    if (!mounted) return result;
    _showMessage(result.message);
    return result;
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
    _showMessage(result.message);
    return result;
  }

  Future<AiChatMessage> _askUniversalAi(String query) {
    return AiAssistantService.ask(
      query: query,
      context: AppAiContext(
        user: _activeUser,
        trip: _trip,
        expenses: _expenses,
        packingItems: _packingItems,
        bookings: _bookings,
        guides: _guides,
        backendBaseUrl: _backendBaseUrl,
      ),
      client: widget.httpClient,
    );
  }

  void _togglePackingItem(String id) {
    bool? nextChecked;
    setState(() {
      _packingItems = _packingItems.map((p) {
        if (p.id == id) {
          nextChecked = !p.checked;
          return p.copyWith(checked: nextChecked);
        }
        return p;
      }).toList();
    });
    if (BackendApiService.isConfigured && nextChecked != null) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.togglePackingItem(tripId, id, nextChecked!, client: widget.httpClient)));
    }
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
    if (BackendApiService.isConfigured) {
      unawaited(
        _runWithSyncedTripId((tripId) async {
          final items = await BackendApiService.addPackingItem(tripId, name, category, client: widget.httpClient);
          if (!mounted || items == null) return;
          setState(() {
            _packingItems = items;
          });
        }),
      );
    }
  }

  void _addBooking(TripBooking booking) {
    setState(() {
      _bookings = [booking, ..._bookings];
    });
    _showMessage('Saved "${booking.title}" (${booking.pnrOrRef}) to Trip Wallet!');
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.addBooking(tripId, booking, client: widget.httpClient)));
    }
  }

  void _updateBooking(TripBooking updated) {
    setState(() {
      _bookings = _bookings.map((b) => b.id == updated.id ? updated : b).toList();
    });
    _showMessage('Updated "${updated.title}"!');
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.updateBooking(tripId, updated, client: widget.httpClient)));
    }
  }

  void _deleteBooking(String id) {
    setState(() {
      _bookings = _bookings.where((b) => b.id != id).toList();
    });
    _showMessage('Booking removed from wallet.');
    if (BackendApiService.isConfigured) {
      unawaited(_runWithSyncedTripId((tripId) => BackendApiService.deleteBooking(tripId, id, client: widget.httpClient)));
    }
  }

  void _logBookingToSplit(TripBooking booking) {
    if (booking.priceInr <= 0) return;
    _addExpense(
      TripExpense(
        id: 'exp-bk-${DateTime.now().millisecondsSinceEpoch}',
        title: booking.title,
        paidBy: _activeUser.name,
        amount: booking.priceInr,
        splitAmong: _trip.members,
        category: booking.type == BookingType.stay
            ? 'Stay'
            : (booking.type.isTransit || booking.type == BookingType.transfer ? 'Travel' : 'Tickets'),
        timestampLabel: 'From Bookings',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalSpent = _expenses
        .where((e) => !e.isSettlement && !e.isPoolDeposit)
        .fold<double>(0, (sum, e) => sum + e.amount);
    final topPad = MediaQuery.of(context).padding.top;

    final toolsHub = _toolsSubIndex == 2
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, topPad + 10, 20, 8),
                child: const Text(
                  'AI Travel Studio',
                  style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                  child: AiChatbotTab(
                    currentUser: _activeUser,
                    trip: _trip,
                    expenses: _expenses,
                    packingItems: _packingItems,
                    bookings: _bookings,
                    guides: _guides,
                    backendBaseUrl: _backendBaseUrl,
                    httpClient: widget.httpClient,
                    onTriggerAiCall: () =>
                        _triggerHybridAiCall(callPurpose: 'CUSTOM'),
                  ),
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, topPad + 10, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Split & Scam Shield',
                      style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _ToolSwitchPill(
                          label: 'Split & UPI',
                          active: _toolsSubIndex == 0,
                          onTap: () => setState(() => _toolsSubIndex = 0),
                        ),
                        const SizedBox(width: 8),
                        _ToolSwitchPill(
                          label: 'Scam RAG',
                          active: _toolsSubIndex == 1,
                          onTap: () => setState(() => _toolsSubIndex = 1),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 112),
                  children: [
                    if (_toolsSubIndex == 0)
                      SplitTab(
                        members: _trip.members,
                        expenses: _expenses,
                        destination: _trip.destination,
                        totalBudget: _trip.totalBudget,
                        activeUserName: _activeUser.name,
                        whatsappPhone: _activeUser.whatsappPhone,
                        role: _role,
                        onAddExpense: _addExpense,
                        onUpdateExpense: _updateExpense,
                        onDeleteExpense: _deleteExpense,
                        onAddMember: _addMember,
                        onRemoveMember: _removeMember,
                        onSendSettlementToN8n: _sendSettlementToN8n,
                      )
                    else
                      RagTab(
                        guides: _guides,
                        role: _role,
                        currentDestination: _trip.destination,
                        onAddGuide: _addInsiderGuide,
                        httpClient: widget.httpClient,
                      ),
                  ],
                ),
              ),
            ],
          );

    final pages = [
      ExploreTab(
        currentUser: _activeUser,
        trip: _trip,
        role: _role,
        totalSpent: totalSpent,
        bookingsCount: _bookings.length,
        packedCount: _packingItems.where((p) => p.checked).length,
        totalPackingCount: _packingItems.length,
        packingItems: _packingItems,
        onTogglePacking: _togglePackingItem,
        onAddPacking: _addPackingItem,
        alarmService: _alarmService,
        bookings: _bookings,
        expenses: _expenses,
        connectedLeaderName: _connectedGroupLeaderName,
        onApplySyncedPayload: _applySyncedGroupPayload,
        onRefreshGroupSync: _refreshGroupSyncFromBackend,
        httpClient: widget.httpClient,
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
          if (BackendApiService.isConfigured) {
            unawaited(BackendApiService.updateProfile(_activeUser, client: widget.httpClient));
          }
          _showMessage('Role switched to ${r.label}');
        },
        onUserUpdated: (updated) {
          final prevWhatsapp = _activeUser.whatsappAlertsEnabled;
          final prevAvatar = _activeUser.avatarBytes;
          setState(() {
            _activeUser = updated;
            _role = updated.role;
          });
          widget.onUserUpdated?.call(updated);
          if (BackendApiService.isConfigured) {
            unawaited(BackendApiService.updateProfile(updated, client: widget.httpClient));
          }
          if (prevWhatsapp != updated.whatsappAlertsEnabled) {
            _showMessage(
              updated.whatsappAlertsEnabled
                  ? 'WhatsApp alerts enabled for ${updated.formattedPhone}'
                  : 'WhatsApp alerts paused',
            );
          } else if (prevAvatar != updated.avatarBytes) {
            _showMessage(
              updated.avatarBytes != null ? 'Profile photo updated!' : 'Profile photo removed.',
            );
          }
        },
        onLogout: () {
          BackendApiService.clearSession();
          widget.onLogout?.call();
        },
        onAskQuery: _sendQueryOrErrorToN8n,
        onAskUniversalAi: _askUniversalAi,
        onTriggerSos: _triggerSafeCheckInSos,
        onTestN8nPing: _triggerLiveN8nTest,
        onTriggerAiCall: () => _triggerHybridAiCall(callPurpose: 'WELCOME_ONBOARDING'),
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
        onRemoveDestination: _removeDestination,
        httpClient: widget.httpClient,
        onPlaceViewed: (act) => unawaited(_dispatchPlaceViewed(act)),
        onJumpToSplitOrTools: (subIdx) {
          setState(() {
            _toolsSubIndex = subIdx;
            _currentIndex = 3;
          });
        },
      ),
      BookingsTab(
        trip: _trip,
        role: _role,
        totalSpent: totalSpent,
        bookings: _bookings,
        packingItems: _packingItems,
        onTogglePacking: _togglePackingItem,
        onAddPacking: _addPackingItem,
        onAddBooking: _addBooking,
        onUpdateBooking: _updateBooking,
        onDeleteBooking: _deleteBooking,
        onLogBookingToSplit: _logBookingToSplit,
        onSyncN8nTicket: _triggerLiveN8nTest,
        onJumpToSplit: () => setState(() {
          _toolsSubIndex = 0;
          _currentIndex = 3;
        }),
        onSwitchDestination: _selectDestinationPreset,
        backendBaseUrl: _backendBaseUrl.isEmpty ? null : _backendBaseUrl,
        httpClient: widget.httpClient,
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
                          active: _currentIndex == 3 && _toolsSubIndex != 2,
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
                  active: _currentIndex == 3 && _toolsSubIndex == 2,
                  onTap: () => setState(() {
                    _toolsSubIndex = 2;
                    _currentIndex = 3;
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
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? AppColors.sage : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? AppColors.sage : AppColors.border),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(color: active ? Colors.white : AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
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
        child: FlipkartStyleAiOrb(
          size: 58,
          active: active,
        ),
      ),
    );
  }
}
