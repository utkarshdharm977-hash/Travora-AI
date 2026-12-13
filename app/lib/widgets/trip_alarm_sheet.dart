import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/trip_alarm_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

Future<void> showTripAlarmSheet({
  required BuildContext context,
  required TripAlarmService alarmService,
  required String destination,
  required List<PackingItem> packingItems,
  VoidCallback? onOpenPackingSheet,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _TripAlarmSheet(
      alarmService: alarmService,
      destination: destination,
      packingItems: packingItems,
      onOpenPackingSheet: onOpenPackingSheet,
    ),
  );
}

Future<void> showTripAlarmRingingDialog({
  required BuildContext context,
  required TripAlarmService alarmService,
  required TripAlarmEntry entry,
  required List<PackingItem> packingItems,
  VoidCallback? onOpenPackingSheet,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _TripAlarmRingingDialog(
      alarmService: alarmService,
      entry: entry,
      packingItems: packingItems,
      onOpenPackingSheet: onOpenPackingSheet,
    ),
  );
}

class _TripAlarmSheet extends StatefulWidget {
  const _TripAlarmSheet({
    required this.alarmService,
    required this.destination,
    required this.packingItems,
    this.onOpenPackingSheet,
  });

  final TripAlarmService alarmService;
  final String destination;
  final List<PackingItem> packingItems;
  final VoidCallback? onOpenPackingSheet;

  @override
  State<_TripAlarmSheet> createState() => _TripAlarmSheetState();
}

class _TripAlarmSheetState extends State<_TripAlarmSheet> {
  final TextEditingController _labelCtrl = TextEditingController(text: 'Morning Bus');
  String _mode = 'Bus';
  TimeOfDay _departureTime = const TimeOfDay(hour: 8, minute: 0);
  final Set<int> _selectedLeadMinutes = {60, 30, 0};
  bool _triggerEvenIfUnpacked = true;
  AlarmIntensity _intensity = AlarmIntensity.extreme;
  bool _playSound = true;
  bool _speakVoiceWarning = true;
  bool _saving = false;

  static const _modes = [
    ('Bus', Icons.directions_bus_outlined),
    ('Train', Icons.train_outlined),
    ('Flight', Icons.flight_takeoff_outlined),
    ('Trip', Icons.explore_outlined),
  ];

  static const _leadOptions = [
    (60, '1 hr before'),
    (30, '30m before'),
    (15, '15m before'),
    (0, 'At Departure'),
  ];

  static const _quickTimes = [
    TimeOfDay(hour: 6, minute: 0),
    TimeOfDay(hour: 8, minute: 0),
    TimeOfDay(hour: 10, minute: 0),
    TimeOfDay(hour: 21, minute: 0),
  ];

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDepartureTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _departureTime,
    );
    if (picked != null && mounted) {
      setState(() => _departureTime = picked);
    }
  }

  List<DateTime> _previewRingTimes() {
    final now = DateTime.now();
    final departureAt = TripAlarmService.resolveNextDeparture(_departureTime, now: now);
    final leads = _selectedLeadMinutes.toList()..sort((a, b) => b.compareTo(a));
    return leads
        .map((m) => departureAt.subtract(Duration(minutes: m)))
        .where((dt) => dt.isAfter(now))
        .toList();
  }

  Future<void> _armAlarms() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final title = _labelCtrl.text.trim().isEmpty ? '$_mode Departure' : _labelCtrl.text.trim();
      final created = await widget.alarmService.scheduleDepartureAlarms(
        label: title,
        mode: _mode,
        destination: widget.destination,
        departureTime: _departureTime,
        leadMinutes: _selectedLeadMinutes.isEmpty ? [0] : _selectedLeadMinutes.toList(),
        triggerEvenIfUnpacked: _triggerEvenIfUnpacked,
        intensity: _intensity,
        playSound: _playSound,
        speakVoiceWarning: _speakVoiceWarning,
        packingItems: widget.packingItems,
      );
      await widget.alarmService.pulseVibration(intensity: _intensity);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            created.isEmpty
                ? 'Selected reminder times already passed. Pick a later time.'
                : '${created.length} high-vibration alarm(s) set for ${TripAlarmService.formatTimeOfDay(_departureTime)}!',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testExtremeAlarmNow() async {
    final title = _labelCtrl.text.trim().isEmpty ? '$_mode Departure' : _labelCtrl.text.trim();
    final now = DateTime.now();
    final departureAt = TripAlarmService.resolveNextDeparture(_departureTime, now: now);
    final sampleLead = _selectedLeadMinutes.where((m) => m > 0).toList()..sort();
    final leadMin = sampleLead.isNotEmpty ? sampleLead.first : 30;
    final entry = TripAlarmEntry(
      id: 'alarm-test-${now.millisecondsSinceEpoch}',
      nativeRequestCode: 9999,
      label: title,
      mode: _mode,
      destination: widget.destination,
      departureAt: departureAt,
      triggerAt: now,
      minutesBefore: leadMin,
      triggerEvenIfUnpacked: _triggerEvenIfUnpacked,
      intensity: _intensity,
      playSound: _playSound,
      speakVoiceWarning: _speakVoiceWarning,
    );
    Navigator.pop(context);
    await widget.alarmService.triggerNow(entry);
  }

  @override
  Widget build(BuildContext context) {
    final packedCount = widget.packingItems.where((i) => i.checked).length;
    final totalPack = widget.packingItems.length;
    final previewTimes = _previewRingTimes();
    final activeEntries = widget.alarmService.entries;

    return DraggableScrollableSheet(
      initialChildSize: 0.84,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) => Container(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          controller: scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.coral.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.alarm_on_rounded, color: AppColors.coral, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Trip & Packing Alarm',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Pre-departure alerts + extreme hardware vibration',
                        style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: _modes.map((m) {
                final selected = _mode == m.$1;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _mode = m.$1;
                          if (_labelCtrl.text.trim().isEmpty ||
                              _labelCtrl.text.startsWith('Morning ')) {
                            _labelCtrl.text = 'Morning ${m.$1}';
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: selected ? AppColors.sage : AppColors.bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? AppColors.sage : AppColors.border,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(m.$2, size: 17, color: selected ? Colors.white : AppColors.sage),
                            const SizedBox(height: 3),
                            Text(
                              m.$1,
                              style: TextStyle(
                                color: selected ? Colors.white : AppColors.ink,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _labelCtrl,
              style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                labelText: 'Alarm Label (e.g. Morning Bus to Goa)',
                labelStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                filled: true,
                fillColor: AppColors.bg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDepartureTime,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.sageSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.sage.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.access_time_filled_rounded, color: AppColors.sage, size: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$_mode Departure Time',
                            style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            TripAlarmService.formatTimeOfDay(_departureTime),
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Change',
                        style: TextStyle(color: AppColors.sage, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _quickTimes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final t = _quickTimes[idx];
                  final selected = t.hour == _departureTime.hour && t.minute == _departureTime.minute;
                  return ChoiceChip(
                    label: Text(
                      TripAlarmService.formatTimeOfDay(t),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppColors.ink,
                      ),
                    ),
                    selected: selected,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.bg,
                    onSelected: (_) => setState(() => _departureTime = t),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Pre-Departure Alarms (Uske Pahle Bhi Baje)',
              style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _leadOptions.map((opt) {
                final active = _selectedLeadMinutes.contains(opt.$1);
                return FilterChip(
                  label: Text(
                    opt.$2,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.ink,
                    ),
                  ),
                  selected: active,
                  selectedColor: AppColors.sage,
                  checkmarkColor: Colors.white,
                  backgroundColor: AppColors.bg,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedLeadMinutes.add(opt.$1);
                      } else if (_selectedLeadMinutes.length > 1) {
                        _selectedLeadMinutes.remove(opt.$1);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            if (previewTimes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Will ring at: ${previewTimes.map(TripAlarmService.formatTime).join('  ·  ')}',
                style: const TextStyle(
                  color: AppColors.sageDark,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: packedCount == 0
                    ? AppColors.coral.withValues(alpha: 0.08)
                    : AppColors.bg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: packedCount == 0
                      ? AppColors.coral.withValues(alpha: 0.3)
                      : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ring even if packing is empty / incomplete',
                          style: TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          packedCount == 0
                              ? 'Abhi 0/$totalPack items packed hain — alarm phir bhi high-alert ke saath bajega!'
                              : 'Currently $packedCount/$totalPack packed · Unpacked items alert included',
                          style: const TextStyle(color: AppColors.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    activeThumbColor: AppColors.sage,
                    value: _triggerEvenIfUnpacked,
                    onChanged: (v) => setState(() => _triggerEvenIfUnpacked = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Mobile Vibration Intensity',
              style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Row(
              children: AlarmIntensity.values.map((level) {
                final selected = _intensity == level;
                final isExtreme = level == AlarmIntensity.extreme;
                final activeColor = isExtreme ? AppColors.coral : AppColors.sage;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      onTap: () {
                        setState(() => _intensity = level);
                        unawaited(widget.alarmService.pulseVibration(intensity: level));
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                        decoration: BoxDecoration(
                          color: selected ? activeColor : AppColors.bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? activeColor : AppColors.border,
                          ),
                        ),
                        child: Text(
                          level.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: selected ? Colors.white : AppColors.ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Loud Alarm Ringtone + Voice Warning',
                        style: TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Plays device alarm stream + speaks unpacked bag reminder',
                        style: TextStyle(color: AppColors.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  activeThumbColor: AppColors.sage,
                  value: _playSound && _speakVoiceWarning,
                  onChanged: (v) => setState(() {
                    _playSound = v;
                    _speakVoiceWarning = v;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _testExtremeAlarmNow,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.coral,
                      side: const BorderSide(color: AppColors.coral),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.vibration_rounded, size: 17),
                    label: const Text(
                      'Test Alarm',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _armAlarms,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sage,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.alarm_add_rounded, size: 18),
                    label: Text(
                      _saving ? 'Setting...' : 'Set Trip Alarm',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
            if (activeEntries.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Armed Alarms (${activeEntries.length})',
                    style: const TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  TextButton(
                    onPressed: () async {
                      await widget.alarmService.cancelAll();
                      if (mounted) setState(() {});
                    },
                    child: const Text('Clear all', style: TextStyle(color: AppColors.coral, fontSize: 11.5)),
                  ),
                ],
              ),
              ...activeEntries.map(
                (entry) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.alarm_rounded, color: AppColors.sage, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${TripAlarmService.formatTime(entry.triggerAt)} · ${entry.stageHeadline}',
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${entry.label} · ${entry.intensity.label} vibrate',
                              style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
                        onPressed: () async {
                          await widget.alarmService.cancelEntry(entry.id);
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TripAlarmRingingDialog extends StatefulWidget {
  const _TripAlarmRingingDialog({
    required this.alarmService,
    required this.entry,
    required this.packingItems,
    this.onOpenPackingSheet,
  });

  final TripAlarmService alarmService;
  final TripAlarmEntry entry;
  final List<PackingItem> packingItems;
  final VoidCallback? onOpenPackingSheet;

  @override
  State<_TripAlarmRingingDialog> createState() => _TripAlarmRingingDialogState();
}

class _TripAlarmRingingDialogState extends State<_TripAlarmRingingDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  final FlutterTts _tts = FlutterTts();

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..repeat(reverse: true);
    if (widget.entry.speakVoiceWarning) {
      unawaited(_speakAlert());
    }
  }

  Future<void> _speakAlert() async {
    try {
      await _tts.setLanguage('en-IN');
      await _tts.setSpeechRate(0.48);
      final warning = TripAlarmService.buildPackingWarning(
        widget.packingItems,
        widget.entry.label,
      );
      await _tts.speak(
        'Attention! ${widget.entry.stageHeadline}. ${widget.entry.label} at '
        '${TripAlarmService.formatTime(widget.entry.departureAt)}. $warning',
      );
    } catch (_) {
      // Safe on headless/test environments without native TTS.
    }
  }

  void _stopAudioAndVibrate() {
    try {
      unawaited(_tts.stop());
    } catch (_) {}
    unawaited(widget.alarmService.stopNativeRinging());
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    try {
      _tts.stop();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unpacked = widget.packingItems.where((p) => !p.checked).toList();
    final packedCount = widget.packingItems.length - unpacked.length;
    final warningText = TripAlarmService.buildPackingWarning(
      widget.packingItems,
      widget.entry.label,
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.coral.withValues(alpha: 0.45), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: AppColors.coral.withValues(alpha: 0.25),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (context, child) {
                final scale = 1.0 + _pulseCtrl.value * 0.14;
                return Transform.scale(scale: scale, child: child);
              },
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.coral.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.notifications_active_rounded, color: AppColors.coral, size: 36),
              ),
            ),
            const SizedBox(height: 12),
            SoftPillBadge(
              label: '${widget.entry.intensity.label} VIBRATE',
              color: AppColors.coral,
              backgroundColor: AppColors.coral.withValues(alpha: 0.12),
              icon: Icons.vibration_rounded,
            ),
            const SizedBox(height: 10),
            Text(
              widget.entry.stageHeadline,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.entry.label} · ${TripAlarmService.formatTime(widget.entry.departureAt)} · ${widget.entry.destination}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: unpacked.isNotEmpty
                    ? AppColors.amber.withValues(alpha: 0.12)
                    : AppColors.sageSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: unpacked.isNotEmpty
                      ? AppColors.amber.withValues(alpha: 0.35)
                      : AppColors.sage.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        unpacked.isNotEmpty ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
                        size: 18,
                        color: unpacked.isNotEmpty ? AppColors.amber : AppColors.sage,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'Packing Status: $packedCount/${widget.packingItems.length} packed',
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    warningText,
                    style: const TextStyle(color: AppColors.ink, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.onOpenPackingSheet != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        _stopAudioAndVibrate();
                        Navigator.pop(context);
                        widget.onOpenPackingSheet!.call();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      icon: const Icon(Icons.backpack_outlined, size: 16, color: AppColors.sage),
                      label: const Text('Pack Now', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                if (widget.onOpenPackingSheet != null) const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _stopAudioAndVibrate();
                      unawaited(
                        widget.alarmService.snooze(widget.entry, widget.packingItems, minutes: 5),
                      );
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Snoozed for 5 minutes!')),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.ink,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    child: const Text('Snooze 5m', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  _stopAudioAndVibrate();
                  Navigator.pop(context);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.coral,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.alarm_off_rounded, size: 18),
                label: const Text('Stop Alarm', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
