import 'dart:convert';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';

class GroupTripSyncPayload {
  const GroupTripSyncPayload({
    required this.trip,
    required this.bookings,
    required this.expenses,
    required this.packingItems,
    required this.leaderName,
    required this.leaderPhone,
    required this.joinCode,
    required this.syncedAt,
  });

  final TripPlan trip;
  final List<TripBooking> bookings;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final String leaderName;
  final String leaderPhone;
  final String joinCode;
  final DateTime syncedAt;
}

class GroupTripSyncService {
  static const String qrPrefix = 'TRAVORA_GRP1:';

  static String computeJoinCode(String tripId) {
    final clean = tripId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final suffix = clean.length >= 6 ? clean.substring(clean.length - 6) : clean.padLeft(6, '0');
    return 'TRV-$suffix';
  }

  static bool isJoinCodeOnly(String raw) {
    final trimmed = raw.trim().toUpperCase();
    return RegExp(r'^(TRV|TRIP)-[A-Z0-9-]{4,24}$').hasMatch(trimmed);
  }

  static String _clip(String text, int maxLen) {
    final clean = text.trim();
    return clean.length <= maxLen ? clean : clean.substring(0, maxLen);
  }

  static String encodeInvitePayload({
    required TripPlan trip,
    required List<TripBooking> bookings,
    required List<TripExpense> expenses,
    required List<PackingItem> packingItems,
    required String leaderName,
    String leaderPhone = '',
  }) {
    final joinCode = computeJoinCode(trip.id);

    Map<String, dynamic> buildMap({
      required int maxActivities,
      required int maxBookings,
      required int maxExpenses,
      required int maxPacking,
    }) {
      return <String, dynamic>{
        'v': 1,
        'id': trip.id,
        'jc': joinCode,
        'ln': _clip(leaderName, 32),
        if (leaderPhone.isNotEmpty) 'lp': _clip(leaderPhone, 16),
        'dst': _clip(trip.destination, 48),
        'vb': _clip(trip.vibe, 28),
        'dy': trip.days,
        'bd': trip.totalBudget,
        'mb': trip.members.take(12).map((m) => _clip(m, 24)).toList(),
        'ws': _clip(trip.weatherStatus, 36),
        'wr': trip.weatherRiskScore,
        if (trip.isDisruptionActive) 'da': true,
        'act': trip.activities
            .take(maxActivities)
            .map(
              (a) => {
                'd': a.day,
                't': _clip(a.timeSlot, 12),
                'n': _clip(a.title, 38),
                'l': _clip(a.location, 28),
                'c': a.category.name,
                if (a.isOutdoor) 'o': true,
                if (a.estimatedCost > 0) 'p': a.estimatedCost.round(),
              },
            )
            .toList(),
        'bk': bookings
            .take(maxBookings)
            .map(
              (b) => {
                'ty': b.type.name,
                'n': _clip(b.title, 36),
                'pr': _clip(b.provider, 24),
                'pnr': _clip(b.pnrOrRef, 18),
                'st': _clip(b.status, 14),
                'dt': _clip(b.dateLabel, 14),
                if (b.departureTime.isNotEmpty) 'dp': _clip(b.departureTime, 12),
                if (b.seatOrRoom.isNotEmpty) 'sr': _clip(b.seatOrRoom, 16),
                if (b.priceInr > 0) 'p': b.priceInr.round(),
              },
            )
            .toList(),
        'ex': expenses
            .take(maxExpenses)
            .map(
              (e) => {
                'n': _clip(e.title, 32),
                'pb': _clip(e.paidBy, 20),
                'a': e.amount,
                'sa': e.splitAmong.take(10).map((m) => _clip(m, 20)).toList(),
                'c': _clip(e.category, 16),
                if (e.isSettlement) 's': true,
              },
            )
            .toList(),
        'pk': packingItems
            .take(maxPacking)
            .map(
              (p) => {
                'n': _clip(p.name, 28),
                'c': _clip(p.category, 16),
                if (p.checked) 'ck': true,
              },
            )
            .toList(),
      };
    }

    var payload = '$qrPrefix${jsonEncode(buildMap(maxActivities: 6, maxBookings: 6, maxExpenses: 12, maxPacking: 10))}';
    if (payload.length > 1800) {
      payload = '$qrPrefix${jsonEncode(buildMap(maxActivities: 4, maxBookings: 4, maxExpenses: 8, maxPacking: 6))}';
    }
    if (payload.length > 1800) {
      payload = '$qrPrefix${jsonEncode(buildMap(maxActivities: 2, maxBookings: 3, maxExpenses: 6, maxPacking: 4))}';
    }
    return payload;
  }

  static GroupTripSyncPayload? decodeInvitePayload(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    try {
      String jsonText;
      if (trimmed.startsWith(qrPrefix)) {
        final payloadPart = trimmed.substring(qrPrefix.length).trim();
        if (payloadPart.startsWith('{')) {
          jsonText = payloadPart;
        } else {
          final normalized = base64Url.normalize(payloadPart);
          jsonText = utf8.decode(base64Url.decode(normalized));
        }
      } else if (trimmed.startsWith('{')) {
        jsonText = trimmed;
      } else {
        return null;
      }

      final decoded = jsonDecode(jsonText);
      if (decoded is! Map<String, dynamic>) return null;

      final tripId = (decoded['id'] ?? '').toString().trim();
      final destination = (decoded['dst'] ?? '').toString().trim();
      if (tripId.isEmpty || destination.isEmpty) return null;

      final members = (decoded['mb'] as List? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
      final leaderName = (decoded['ln'] ?? (members.isNotEmpty ? members.first : 'Leader')).toString();

      final activities = (decoded['act'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList()
          .asMap()
          .entries
          .map((entry) {
            final a = entry.value;
            final catName = (a['c'] ?? 'heritage').toString();
            final category = ActivityCategory.values.firstWhere(
              (c) => c.name.toLowerCase() == catName.toLowerCase(),
              orElse: () => ActivityCategory.heritage,
            );
            return ItineraryActivity(
              id: 'sync-act-${entry.key}',
              day: (a['d'] as num?)?.toInt() ?? 1,
              timeSlot: (a['t'] ?? '10:00 AM').toString(),
              title: (a['n'] ?? 'Activity').toString(),
              location: (a['l'] ?? destination).toString(),
              category: category,
              isOutdoor: a['o'] == true,
              estimatedCost: (a['p'] as num?)?.toDouble() ?? 0,
              safetyScore: 95,
              insiderTip: (a['tip'] ?? 'Synced from group leader').toString(),
            );
          })
          .toList();

      final bookings = (decoded['bk'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList()
          .asMap()
          .entries
          .map((entry) {
            final b = entry.value;
            final tyName = (b['ty'] ?? 'stay').toString();
            final bType = BookingType.values.firstWhere(
              (t) => t.name.toLowerCase() == tyName.toLowerCase(),
              orElse: () => BookingType.stay,
            );
            return TripBooking(
              id: (b['id'] ?? 'sync-bk-${entry.key}').toString(),
              type: bType,
              title: (b['n'] ?? 'Group Booking').toString(),
              provider: (b['pr'] ?? 'Partner').toString(),
              pnrOrRef: (b['pnr'] ?? 'SYNCED').toString(),
              status: (b['st'] ?? 'Confirmed').toString(),
              dateLabel: (b['dt'] ?? 'Upcoming').toString(),
              departureTime: (b['dp'] ?? '').toString(),
              arrivalTime: (b['ar'] ?? '').toString(),
              durationLabel: '',
              originCode: '',
              originCity: '',
              destCode: '',
              destCity: destination,
              seatOrRoom: (b['sr'] ?? '').toString(),
              gateOrTerminal: '',
              locationQuery: destination,
              priceInr: (b['p'] as num?)?.toDouble() ?? 0,
              notes: 'Synced via Group QR from $leaderName',
              isUserAdded: true,
            );
          })
          .toList();

      final expenses = (decoded['ex'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList()
          .asMap()
          .entries
          .map((entry) {
            final e = entry.value;
            return TripExpense(
              id: (e['id'] ?? 'sync-exp-${entry.key}').toString(),
              title: (e['n'] ?? 'Group Expense').toString(),
              paidBy: (e['pb'] ?? leaderName).toString(),
              amount: (e['a'] as num?)?.toDouble() ?? 0,
              splitAmong: (e['sa'] as List? ?? members).map((m) => m.toString()).toList(),
              category: (e['c'] ?? 'Misc').toString(),
              timestampLabel: (e['tl'] ?? 'Synced').toString(),
              isSettlement: e['s'] == true,
              place: (e['pl'] ?? '').toString(),
            );
          })
          .toList();

      final packingItems = (decoded['pk'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList()
          .asMap()
          .entries
          .map((entry) {
            final p = entry.value;
            return PackingItem(
              id: (p['id'] ?? 'sync-pk-${entry.key}').toString(),
              name: (p['n'] ?? 'Essential').toString(),
              category: (p['c'] ?? 'Essentials').toString(),
              checked: p['ck'] == true,
              weatherTriggered: p['wt'] == true,
            );
          })
          .toList();

      final trip = TripPlan(
        id: tripId,
        destination: destination,
        vibe: (decoded['vb'] ?? 'Group Trip').toString(),
        days: (decoded['dy'] as num?)?.toInt() ?? 4,
        totalBudget: (decoded['bd'] as num?)?.toDouble() ?? 24000,
        members: members.isEmpty ? [leaderName] : members,
        weatherStatus: (decoded['ws'] ?? 'Clear · 26°C').toString(),
        weatherRiskScore: (decoded['wr'] as num?)?.toInt() ?? 15,
        isDisruptionActive: decoded['da'] == true,
        activities: activities,
      );

      return GroupTripSyncPayload(
        trip: trip,
        bookings: bookings,
        expenses: expenses,
        packingItems: packingItems,
        leaderName: leaderName,
        leaderPhone: (decoded['lp'] ?? '').toString(),
        joinCode: (decoded['jc'] ?? computeJoinCode(tripId)).toString(),
        syncedAt: DateTime.tryParse((decoded['ts'] ?? '').toString()) ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  static String buildShareInviteMessage({
    required TripPlan trip,
    required List<TripBooking> bookings,
    required List<TripExpense> expenses,
    required String leaderName,
  }) {
    final joinCode = computeJoinCode(trip.id);
    final stats = SettlementEngine.computeMemberStats(
      members: trip.members,
      expenses: expenses,
    );
    final totalSpent = stats.fold<double>(0, (sum, s) => sum + s.paidTotal);
    final paidLines = stats
        .map((s) => '• ${s.name}: ₹${s.paidTotal.toStringAsFixed(0)} paid')
        .join('\n');

    return 'Travora AI Group Trip Invite!\n'
        'Leader: $leaderName\n'
        'Destination: ${trip.destination} (${trip.days} Days)\n'
        'Join Code: $joinCode\n'
        'Bookings Synced: ${bookings.length} | Total Spend: ₹${totalSpent.toStringAsFixed(0)}\n\n'
        'Member Spend:\n$paidLines\n\n'
        'Open Travora AI -> Group QR / Scan -> Join with Code or Scan Leader QR!';
  }
}
