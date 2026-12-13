import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tripcraft_ai/models/trip_models.dart';

enum AlarmIntensity {
  standard('standard', 'Standard'),
  high('high', 'High'),
  extreme('extreme', 'EXTREME MAX');

  const AlarmIntensity(this.wireValue, this.label);
  final String wireValue;
  final String label;
}

class TripAlarmEntry {
  const TripAlarmEntry({
    required this.id,
    required this.nativeRequestCode,
    required this.label,
    required this.mode,
    required this.destination,
    required this.departureAt,
    required this.triggerAt,
    required this.minutesBefore,
    required this.triggerEvenIfUnpacked,
    required this.intensity,
    required this.playSound,
    required this.speakVoiceWarning,
  });

  final String id;
  final int nativeRequestCode;
  final String label;
  final String mode;
  final String destination;
  final DateTime departureAt;
  final DateTime triggerAt;
  final int minutesBefore;
  final bool triggerEvenIfUnpacked;
  final AlarmIntensity intensity;
  final bool playSound;
  final bool speakVoiceWarning;

  bool get isPreAlert => minutesBefore > 0;

  String get stageHeadline => isPreAlert
      ? '$minutesBefore min before $mode'
      : '$mode Departure Time!';
}

class TripAlarmService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel('com.tripcraft.tripcraft_ai/alarm');

  final List<TripAlarmEntry> _entries = [];
  final Map<String, Timer> _timers = {};
  void Function(TripAlarmEntry entry)? onAlarmTriggered;
  int _nextRequestCode = 4100;

  List<TripAlarmEntry> get entries => List.unmodifiable(_entries);
  bool get hasActiveAlarms => _entries.isNotEmpty;

  TripAlarmEntry? get nextUpcomingEntry {
    if (_entries.isEmpty) return null;
    final sorted = List<TripAlarmEntry>.from(_entries)
      ..sort((a, b) => a.triggerAt.compareTo(b.triggerAt));
    return sorted.first;
  }

  static DateTime resolveNextDeparture(TimeOfDay time, {DateTime? now}) {
    final base = now ?? DateTime.now();
    var candidate = DateTime(base.year, base.month, base.day, time.hour, time.minute);
    if (!candidate.isAfter(base)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  static String formatTime(DateTime dt) {
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour12.toString().padLeft(2, '0')}:$minute $period';
  }

  static String formatTimeOfDay(TimeOfDay time) {
    final hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'PM' : 'AM';
    return '${hour12.toString().padLeft(2, '0')}:$minute $period';
  }

  static String buildPackingWarning(List<PackingItem> packingItems, String tripLabel) {
    final total = packingItems.length;
    final unpacked = packingItems.where((p) => !p.checked).toList();
    final packedCount = total - unpacked.length;
    if (total == 0) {
      return 'No items in packing list yet — check essentials before $tripLabel!';
    }
    if (packedCount == 0) {
      return 'URGENT: Nothing is packed yet (0/$total)! Grab your essentials before $tripLabel.';
    }
    if (unpacked.isNotEmpty) {
      final preview = unpacked.take(3).map((e) => e.name).join(', ');
      final extra = unpacked.length > 3 ? ' +${unpacked.length - 3} more' : '';
      return '${unpacked.length} items still unpacked ($preview$extra)!';
    }
    return 'All $total items packed! Ready for $tripLabel.';
  }

  Future<List<TripAlarmEntry>> scheduleDepartureAlarms({
    required String label,
    required String mode,
    required String destination,
    required TimeOfDay departureTime,
    required List<int> leadMinutes,
    required bool triggerEvenIfUnpacked,
    required AlarmIntensity intensity,
    required bool playSound,
    required bool speakVoiceWarning,
    required List<PackingItem> packingItems,
    DateTime? nowOverride,
  }) async {
    await cancelAll();
    await _invokeSafe('requestNotificationPermission');

    final now = nowOverride ?? DateTime.now();
    final departureAt = resolveNextDeparture(departureTime, now: now);
    final uniqueLeads = leadMinutes.toSet().toList()..sort((a, b) => b.compareTo(a));
    if (uniqueLeads.isEmpty) uniqueLeads.add(0);

    final created = <TripAlarmEntry>[];
    for (final mins in uniqueLeads) {
      final triggerAt = departureAt.subtract(Duration(minutes: mins));
      if (!triggerAt.isAfter(now)) continue;

      final code = _nextRequestCode++;
      final entry = TripAlarmEntry(
        id: 'alarm-$code-${triggerAt.millisecondsSinceEpoch}',
        nativeRequestCode: code,
        label: label,
        mode: mode,
        destination: destination,
        departureAt: departureAt,
        triggerAt: triggerAt,
        minutesBefore: mins,
        triggerEvenIfUnpacked: triggerEvenIfUnpacked,
        intensity: intensity,
        playSound: playSound,
        speakVoiceWarning: speakVoiceWarning,
      );
      created.add(entry);
      _entries.add(entry);
      _armTimer(entry, now: now);

      final warning = buildPackingWarning(packingItems, label);
      await _invokeSafe('scheduleAlarm', {
        'id': code,
        'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
        'title': '${entry.stageHeadline} · ${formatTime(departureAt)}',
        'body': warning,
        'intensity': intensity.wireValue,
        'playSound': playSound,
      });
    }

    notifyListeners();
    return created;
  }

  Future<TripAlarmEntry> scheduleQuickCountdown({
    required String label,
    required String mode,
    required String destination,
    required Duration delay,
    required bool triggerEvenIfUnpacked,
    required AlarmIntensity intensity,
    required bool playSound,
    required bool speakVoiceWarning,
    required List<PackingItem> packingItems,
    int minutesBefore = 0,
  }) async {
    final now = DateTime.now();
    final triggerAt = now.add(delay);
    final code = _nextRequestCode++;
    final entry = TripAlarmEntry(
      id: 'alarm-quick-$code',
      nativeRequestCode: code,
      label: label,
      mode: mode,
      destination: destination,
      departureAt: triggerAt.add(Duration(minutes: minutesBefore)),
      triggerAt: triggerAt,
      minutesBefore: minutesBefore,
      triggerEvenIfUnpacked: triggerEvenIfUnpacked,
      intensity: intensity,
      playSound: playSound,
      speakVoiceWarning: speakVoiceWarning,
    );
    _entries.add(entry);
    _armTimer(entry, now: now);
    await _invokeSafe('scheduleAlarm', {
      'id': code,
      'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
      'title': '${entry.stageHeadline} · $label',
      'body': buildPackingWarning(packingItems, label),
      'intensity': intensity.wireValue,
      'playSound': playSound,
    });
    notifyListeners();
    return entry;
  }

  Future<void> triggerNow(TripAlarmEntry entry) async {
    onAlarmTriggered?.call(entry);
    await startNativeRinging(
      intensity: entry.intensity,
      playSound: entry.playSound,
    );
  }

  Future<void> snooze(TripAlarmEntry entry, List<PackingItem> packingItems, {int minutes = 5}) async {
    await stopNativeRinging();
    await scheduleQuickCountdown(
      label: entry.label,
      mode: entry.mode,
      destination: entry.destination,
      delay: Duration(minutes: minutes),
      triggerEvenIfUnpacked: entry.triggerEvenIfUnpacked,
      intensity: entry.intensity,
      playSound: entry.playSound,
      speakVoiceWarning: entry.speakVoiceWarning,
      packingItems: packingItems,
      minutesBefore: entry.minutesBefore,
    );
  }

  Future<void> cancelEntry(String id) async {
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final entry = _entries.removeAt(idx);
    _timers.remove(id)?.cancel();
    await _invokeSafe('cancelAlarm', {'id': entry.nativeRequestCode});
    notifyListeners();
  }

  Future<void> cancelAll() async {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    final copy = List<TripAlarmEntry>.from(_entries);
    _entries.clear();
    for (final entry in copy) {
      await _invokeSafe('cancelAlarm', {'id': entry.nativeRequestCode});
    }
    notifyListeners();
  }

  Future<void> startNativeRinging({
    AlarmIntensity intensity = AlarmIntensity.extreme,
    bool playSound = true,
  }) async {
    await _invokeSafe('startAlarm', {
      'intensity': intensity.wireValue,
      'playSound': playSound,
    });
  }

  Future<void> stopNativeRinging() async {
    await _invokeSafe('stopAlarm');
  }

  Future<void> pulseVibration({AlarmIntensity intensity = AlarmIntensity.extreme}) async {
    await _invokeSafe('vibratePulse', {'intensity': intensity.wireValue});
  }

  void _armTimer(TripAlarmEntry entry, {required DateTime now}) {
    final delay = entry.triggerAt.difference(now);
    if (delay.isNegative) return;
    _timers[entry.id]?.cancel();
    _timers[entry.id] = Timer(delay, () {
      _timers.remove(entry.id);
      _entries.removeWhere((e) => e.id == entry.id);
      notifyListeners();
      unawaited(triggerNow(entry));
    });
  }

  Future<void> _invokeSafe(String method, [Map<String, dynamic>? args]) async {
    try {
      await _channel.invokeMethod<dynamic>(method, args);
    } on MissingPluginException {
      // Safe on test/non-Android platforms.
    } on PlatformException {
      // Safe fallback.
    }
  }

  @override
  void dispose() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }
}
