import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/live_weather_service.dart';
import 'package:tripcraft_ai/services/ticket_parser_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> openBookingInMaps(BuildContext context, String query) async {
  final encoded = Uri.encodeComponent(query.trim());
  final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded');
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!launched && context.mounted) {
    await launchUrl(uri, mode: LaunchMode.platformDefault);
  }
}

void copyBookingRef(BuildContext context, String ref) {
  Clipboard.setData(ClipboardData(text: ref));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      content: Text('Copied "$ref" to clipboard', style: const TextStyle(color: Colors.white, fontSize: 12)),
    ),
  );
}

void showLiveWeatherSheet({
  required BuildContext context,
  required TripPlan trip,
  required LiveWeatherReport? liveReport,
  required bool loading,
  required VoidCallback onRefresh,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${trip.destination.split(',').first} Weather',
                        style: const TextStyle(color: AppColors.ink, fontSize: 19, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                      ),
                      Text(
                        liveReport != null ? 'Source: ${liveReport.source}' : 'Catalog Weather & OpenClaw Guard',
                        style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                SoftPillBadge(
                  label: trip.isDisruptionActive
                      ? 'STORM SHIELD'
                      : (liveReport?.isStormy == true ? 'RAIN ALERT' : 'LIVE CLEAR'),
                  color: trip.isDisruptionActive || liveReport?.isStormy == true ? AppColors.amber : AppColors.sage,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Icon(
                    trip.isDisruptionActive || (liveReport?.isStormy ?? false)
                        ? Icons.thunderstorm_rounded
                        : Icons.wb_sunny_rounded,
                    size: 36,
                    color: trip.isDisruptionActive || (liveReport?.isStormy ?? false)
                        ? AppColors.amber
                        : const Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${trip.isDisruptionActive ? (trip.temperatureC - 5).clamp(2, 30) : (liveReport?.temperatureC ?? trip.temperatureC)}°C · ${trip.isDisruptionActive ? 'Heavy Rain Shielded' : (liveReport?.conditionLabel ?? trip.weatherStatus)}',
                          style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          liveReport != null
                              ? 'Feels like ${liveReport.feelsLikeC}°C · Humidity ${liveReport.humidityPct}% · Wind ${liveReport.windKmh} km/h · Rain ${liveReport.rainChancePct}%'
                              : 'Risk Score: ${trip.weatherRiskScore}/100 · Tap refresh for live Open-Meteo probe',
                          style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (liveReport != null && liveReport.daily.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('4-Day Outlook', style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(
                children: liveReport.daily.map((d) {
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Text(d.dayLabel, style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Icon(
                            d.isStormy ? Icons.water_drop_rounded : Icons.wb_sunny_outlined,
                            size: 16,
                            color: d.isStormy ? AppColors.amber : AppColors.sage,
                          ),
                          const SizedBox(height: 4),
                          Text('${d.maxC}°/${d.minC}°', style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w700)),
                          Text('${d.rainChancePct}% rain', style: const TextStyle(color: AppColors.muted, fontSize: 9.5)),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.sageDark,
                      side: BorderSide(color: AppColors.sage.withValues(alpha: 0.35)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    onPressed: loading
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            onRefresh();
                          },
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(loading ? 'Probing...' : 'Refresh Live', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sage,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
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

void showBookingDetailSheet({
  required BuildContext context,
  required TripBooking booking,
  required List<String> travelers,
  required UserRole role,
  required void Function(TripBooking updated) onEdit,
  required void Function(String id) onDelete,
  required void Function(TripBooking booking) onLogToSplit,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.86),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SoftPillBadge(label: '${booking.type.label} · ${booking.provider}', color: AppColors.sage),
                  SoftPillBadge(
                    label: booking.isExpired ? 'EXPIRED' : booking.status,
                    color: booking.isExpired
                        ? AppColors.coral
                        : (booking.status.toLowerCase().contains('pending') ? AppColors.amber : AppColors.emerald),
                  ),
                ],
              ),
              if (booking.isExpired) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.coral.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.coral.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 17, color: AppColors.coral),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          booking.expiryLabel ?? 'Old / Expired Ticket — Travel date has already passed.',
                          style: const TextStyle(color: AppColors.coral, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                booking.title,
                style: const TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'serif'),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: () => copyBookingRef(context, booking.pnrOrRef),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.confirmation_number_outlined, size: 14, color: AppColors.sageDark),
                      const SizedBox(width: 6),
                      Text(
                        'Ref / PNR: ${booking.pnrOrRef}',
                        style: const TextStyle(color: AppColors.sageDark, fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.copy_rounded, size: 13, color: AppColors.sageDark),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    if (booking.type.isTransit || booking.type == BookingType.transfer) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(booking.originCode, style: const TextStyle(color: AppColors.ink, fontSize: 22, fontWeight: FontWeight.w800)),
                              Text(booking.originCity, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                              const SizedBox(height: 2),
                              Text(booking.departureTime, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                            ],
                          ),
                          Column(
                            children: [
                              Icon(
                                booking.type == BookingType.flight
                                    ? Icons.flight_rounded
                                    : booking.type == BookingType.train
                                        ? Icons.train_rounded
                                        : Icons.directions_bus_rounded,
                                color: AppColors.sage,
                              ),
                              const SizedBox(height: 2),
                              Text(booking.durationLabel, style: const TextStyle(color: AppColors.muted, fontSize: 10.5, fontWeight: FontWeight.w600)),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(booking.destCode, style: const TextStyle(color: AppColors.ink, fontSize: 22, fontWeight: FontWeight.w800)),
                              Text(booking.destCity, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                              const SizedBox(height: 2),
                              Text(booking.arrivalTime, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: AppColors.border),
                      ),
                    ],
                    _DetailRow(label: 'Schedule', value: '${booking.dateLabel} · ${booking.departureTime}'),
                    const SizedBox(height: 6),
                    _DetailRow(label: 'Seat / Room', value: booking.seatOrRoom),
                    const SizedBox(height: 6),
                    _DetailRow(label: 'Gate / Info', value: booking.gateOrTerminal),
                    if (booking.passengerName != null && booking.passengerName!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _DetailRow(label: 'Passenger', value: booking.passengerName!),
                    ],
                    if (booking.priceInr > 0) ...[
                      const SizedBox(height: 6),
                      _DetailRow(label: 'Total Fare', value: '₹${booking.priceInr.toStringAsFixed(0)}'),
                    ],
                  ],
                ),
              ),
              if (booking.type.isTransit || booking.rawQrData != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      QrImageView(
                        data: booking.rawQrData ?? '${booking.provider}:${booking.pnrOrRef}:${booking.originCode}-${booking.destCode}',
                        version: QrVersions.auto,
                        size: 92,
                        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.ink),
                        dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: AppColors.ink),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              booking.verificationSource ?? 'Ticket QR Code',
                              style: const TextStyle(color: AppColors.sageDark, fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Show this QR at boarding gate / TTE / conductor check.',
                              style: const TextStyle(color: AppColors.muted, fontSize: 11, height: 1.35),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'PNR: ${booking.pnrOrRef}',
                              style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (travelers.isNotEmpty) ...[
                const Text('Linked Travelers', style: TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: travelers
                      .map((m) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(m, style: const TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w600)),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 12),
              ],
              if (booking.notes.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.sageSoft, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.verified_outlined, size: 16, color: AppColors.sageDark),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(booking.notes, style: const TextStyle(color: AppColors.ink, fontSize: 12, height: 1.35)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                      onPressed: () => openBookingInMaps(ctx, booking.locationQuery),
                      icon: const Icon(Icons.map_outlined, size: 16),
                      label: const Text('Maps', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  if (booking.priceInr > 0) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.sageDark,
                          backgroundColor: AppColors.sageSoft,
                          side: BorderSide(color: AppColors.sage.withValues(alpha: 0.3)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          onLogToSplit(booking);
                        },
                        icon: const Icon(Icons.call_split_rounded, size: 16),
                        label: const Text('Split Cost', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        showBookingFormSheet(
                          context: context,
                          existing: booking,
                          defaultCity: booking.destCity,
                          onSave: onEdit,
                        );
                      },
                      icon: const Icon(Icons.edit_outlined, size: 16, color: AppColors.sageDark),
                      label: const Text('Edit Details', style: TextStyle(color: AppColors.sageDark, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onDelete(booking.id);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.coral),
                      label: const Text('Remove', style: TextStyle(color: AppColors.coral, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

void showBookingFormSheet({
  required BuildContext context,
  required String defaultCity,
  required void Function(TripBooking booking) onSave,
  TripBooking? existing,
  BookingType? initialType,
  String? initialPnr,
  String? initialTitle,
}) {
  BookingType selectedType = existing?.type ?? initialType ?? BookingType.flight;
  final pasteCtrl = TextEditingController();
  final titleCtrl = TextEditingController(text: existing?.title ?? initialTitle ?? '');
  final providerCtrl = TextEditingController(
    text: existing?.provider ??
        (selectedType == BookingType.train ? 'IRCTC' : (selectedType == BookingType.bus ? 'RedBus' : '')),
  );
  final pnrCtrl = TextEditingController(text: existing?.pnrOrRef ?? initialPnr ?? '');
  final originCtrl = TextEditingController(text: existing?.originCode ?? 'NAG');
  final destCtrl = TextEditingController(text: existing?.destCode ?? (defaultCity.length >= 3 ? defaultCity.substring(0, 3).toUpperCase() : 'DST'));
  final dateCtrl = TextEditingController(text: existing?.dateLabel ?? 'Day 1');
  final timeCtrl = TextEditingController(text: existing?.departureTime ?? '09:00 AM');
  final seatCtrl = TextEditingController(text: existing?.seatOrRoom ?? '');
  final priceCtrl = TextEditingController(text: existing != null && existing.priceInr > 0 ? existing.priceInr.toStringAsFixed(0) : '');
  final locationCtrl = TextEditingController(text: existing?.locationQuery ?? defaultCity);
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');
  const statusOptions = ['Confirmed', 'On Time', 'Check-in Open', 'Permit Ready', 'Pending', 'Expired'];
  String status = (existing != null && statusOptions.contains(existing.status))
      ? existing.status
      : (existing?.isExpired == true ? 'Expired' : 'Confirmed');

  void smartParseSms(String raw, StateSetter setModalState) {
    final parsed = TicketParserService.parseRawTicketPayload(
      raw,
      hintType: selectedType,
      defaultCity: defaultCity,
    );
    if (parsed == null) return;
    selectedType = parsed.type;
    titleCtrl.text = parsed.title;
    providerCtrl.text = parsed.provider;
    pnrCtrl.text = parsed.pnrOrRef;
    originCtrl.text = parsed.originCode;
    destCtrl.text = parsed.destCode;
    dateCtrl.text = parsed.dateLabel;
    timeCtrl.text = parsed.departureTime;
    seatCtrl.text = parsed.seatOrRoom;
    if (parsed.priceInr > 0) priceCtrl.text = parsed.priceInr.toStringAsFixed(0);
    locationCtrl.text = parsed.locationQuery;
    notesCtrl.text = parsed.notes;
    status = parsed.status;
    setModalState(() {});
  }

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 14,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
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
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                existing == null ? 'Add Real Booking' : 'Edit Booking',
                style: const TextStyle(color: AppColors.ink, fontSize: 19, fontWeight: FontWeight.w800, fontFamily: 'serif'),
              ),
              const Text(
                'Save your actual flight, train PNR, stay voucher, or pass.',
                style: TextStyle(color: AppColors.muted, fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              if (existing == null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: pasteCtrl,
                          style: const TextStyle(color: AppColors.ink, fontSize: 11.5),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: 'Paste ticket SMS (e.g. IndiGo 6E-512 PNR AB12CD NAG to GOI 06:30 AM ₹4200)',
                            hintStyle: TextStyle(color: AppColors.muted, fontSize: 11),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.sage,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => smartParseSms(pasteCtrl.text, setModalState),
                        child: const Text('Auto-fill', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: BookingType.values.map((t) {
                  final active = t == selectedType;
                  return ChoiceChip(
                    label: Text(t.label),
                    selected: active,
                    selectedColor: AppColors.sage,
                    backgroundColor: AppColors.bg,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : AppColors.ink,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                    side: BorderSide(color: active ? AppColors.sage : AppColors.border),
                    onSelected: (_) => setModalState(() => selectedType = t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              _FormInput(
                controller: titleCtrl,
                label: selectedType == BookingType.stay ? 'Hotel / Villa Name' : 'Flight / Train / Booking Title',
                hint: selectedType == BookingType.stay ? 'e.g. Zostel Goa Anjuna' : 'e.g. IndiGo 6E-422 / Vande Bharat 20912',
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _FormInput(controller: providerCtrl, label: 'Provider', hint: 'IndiGo / IRCTC / Airbnb')),
                  const SizedBox(width: 8),
                  Expanded(child: _FormInput(controller: pnrCtrl, label: 'PNR / Ref ID', hint: 'e.g. K8P4M2')),
                ],
              ),
              const SizedBox(height: 8),
              if (selectedType.isTransit || selectedType == BookingType.transfer) ...[
                Row(
                  children: [
                    Expanded(child: _FormInput(controller: originCtrl, label: 'From Code', hint: 'NAG')),
                    const SizedBox(width: 8),
                    Expanded(child: _FormInput(controller: destCtrl, label: 'To Code', hint: 'GOI')),
                    const SizedBox(width: 8),
                    Expanded(child: _FormInput(controller: timeCtrl, label: 'Time', hint: '08:40 AM')),
                  ],
                ),
                const SizedBox(height: 8),
              ] else ...[
                Row(
                  children: [
                    Expanded(child: _FormInput(controller: dateCtrl, label: 'Dates / Nights', hint: '12–15 Dec')),
                    const SizedBox(width: 8),
                    Expanded(child: _FormInput(controller: timeCtrl, label: 'Check-in / Slot', hint: '01:00 PM')),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(child: _FormInput(controller: seatCtrl, label: 'Seat / Coach / Room', hint: '14A / 2 Rooms')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _FormInput(
                      controller: priceCtrl,
                      label: 'Cost (₹)',
                      hint: 'e.g. 3400',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _FormInput(controller: locationCtrl, label: 'Maps Address / Hub', hint: 'Dabolim Airport Goa')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: status,
                      decoration: InputDecoration(
                        labelText: 'Status',
                        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
                        filled: true,
                        fillColor: AppColors.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                      ),
                      items: statusOptions
                          .map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 12))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => status = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _FormInput(controller: notesCtrl, label: 'Notes / Baggage / Check-in Rule', hint: 'Optional details'),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('save_booking_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () {
                    final title = titleCtrl.text.trim();
                    if (title.isEmpty) return;
                    final rawDateLabel = dateCtrl.text.trim().isEmpty ? 'Day 1' : dateCtrl.text.trim();
                    final parsedDate = TicketParserService.extractTravelDate(rawDateLabel);
                    final expiryInfo = TicketParserService.evaluateExpiry(parsedDate);
                    final saved = TripBooking(
                      id: existing?.id ?? 'bk-usr-${DateTime.now().millisecondsSinceEpoch}',
                      type: selectedType,
                      title: title,
                      provider: providerCtrl.text.trim().isEmpty ? selectedType.label : providerCtrl.text.trim(),
                      pnrOrRef: pnrCtrl.text.trim().isEmpty ? 'REF-${DateTime.now().millisecond}' : pnrCtrl.text.trim().toUpperCase(),
                      status: expiryInfo.isExpired ? 'Expired' : status,
                      dateLabel: expiryInfo.formattedDate ?? rawDateLabel,
                      departureTime: timeCtrl.text.trim().isEmpty ? '09:00 AM' : timeCtrl.text.trim(),
                      arrivalTime: existing?.arrivalTime ?? (selectedType == BookingType.stay ? 'Check-out 11:00 AM' : 'On Arrival'),
                      durationLabel: existing?.durationLabel ?? (selectedType == BookingType.stay ? 'Stay' : 'Direct'),
                      originCode: originCtrl.text.trim().isEmpty ? 'ORG' : originCtrl.text.trim().toUpperCase(),
                      originCity: existing?.originCity ?? 'Origin',
                      destCode: destCtrl.text.trim().isEmpty ? 'DST' : destCtrl.text.trim().toUpperCase(),
                      destCity: defaultCity,
                      seatOrRoom: seatCtrl.text.trim().isEmpty ? 'Standard' : seatCtrl.text.trim(),
                      gateOrTerminal: existing?.gateOrTerminal ?? 'Verified Booking',
                      locationQuery: locationCtrl.text.trim().isEmpty ? '$title, $defaultCity' : locationCtrl.text.trim(),
                      priceInr: double.tryParse(priceCtrl.text.trim()) ?? 0,
                      notes: notesCtrl.text.trim(),
                      isUserAdded: true,
                      rawQrData: existing?.rawQrData,
                      passengerName: existing?.passengerName,
                      verificationSource: existing?.verificationSource,
                      travelDate: expiryInfo.travelDate,
                      isExpired: expiryInfo.isExpired,
                      expiryLabel: expiryInfo.expiryLabel,
                    );
                    Navigator.pop(ctx);
                    onSave(saved);
                  },
                  child: Text(existing == null ? 'Save to Trip Wallet' : 'Update Booking', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _FormInput extends StatelessWidget {
  const _FormInput({
    required this.controller,
    required this.label,
    required this.hint,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: AppColors.ink, fontSize: 12.5),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 11.5),
        hintStyle: TextStyle(color: AppColors.muted.withValues(alpha: 0.7), fontSize: 11.5),
        filled: true,
        fillColor: AppColors.bg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
      ),
    );
  }
}
