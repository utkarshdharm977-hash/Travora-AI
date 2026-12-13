import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/live_weather_service.dart';
import 'package:tripcraft_ai/services/ticket_parser_service.dart';
import 'package:tripcraft_ai/widgets/animated_budget_ring.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';
import 'package:tripcraft_ai/widgets/booking_sheets.dart';
import 'package:tripcraft_ai/widgets/smart_place_image.dart';
import 'package:tripcraft_ai/widgets/ticket_scanner_sheet.dart';

class BookingsTab extends StatefulWidget {
  const BookingsTab({
    super.key,
    required this.trip,
    required this.totalSpent,
    required this.packingItems,
    required this.onTogglePacking,
    required this.onAddPacking,
    required this.onSyncN8nTicket,
    this.role = UserRole.organizer,
    this.bookings,
    this.onAddBooking,
    this.onUpdateBooking,
    this.onDeleteBooking,
    this.onLogBookingToSplit,
    this.onJumpToSplit,
    this.onSwitchDestination,
    this.backendBaseUrl,
    this.httpClient,
  });

  final TripPlan trip;
  final UserRole role;
  final double totalSpent;
  final List<TripBooking>? bookings;
  final List<PackingItem> packingItems;
  final void Function(String id) onTogglePacking;
  final void Function(String name, String category) onAddPacking;
  final void Function(TripBooking booking)? onAddBooking;
  final void Function(TripBooking updated)? onUpdateBooking;
  final void Function(String id)? onDeleteBooking;
  final void Function(TripBooking booking)? onLogBookingToSplit;
  final VoidCallback? onJumpToSplit;
  final void Function(String destination)? onSwitchDestination;
  final Future<void> Function() onSyncN8nTicket;
  final String? backendBaseUrl;
  final http.Client? httpClient;

  @override
  State<BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<BookingsTab> {
  final TextEditingController _packController = TextEditingController();
  final TextEditingController _pnrQuickController = TextEditingController();
  bool _syncing = false;
  bool _weatherLoading = false;
  bool _lookingUpTicket = false;
  int _filterIndex = 0; // 0: All, 1: Stays, 2: Cabs & Passes
  BookingType _quickMode = BookingType.train;
  LiveWeatherReport? _liveWeather;
  late List<TripBooking> _fallbackBookings;

  List<TripBooking> get _activeBookings => widget.bookings ?? _fallbackBookings;

  @override
  void initState() {
    super.initState();
    _fallbackBookings = TripSeedData.bookingsForTrip(widget.trip);
    _loadLiveWeather();
  }

  @override
  void didUpdateWidget(covariant BookingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.destination != widget.trip.destination ||
        oldWidget.trip.id != widget.trip.id) {
      _fallbackBookings = TripSeedData.bookingsForTrip(widget.trip);
      _liveWeather = null;
      _loadLiveWeather();
    }
  }

  @override
  void dispose() {
    _packController.dispose();
    _pnrQuickController.dispose();
    super.dispose();
  }

  Future<void> _loadLiveWeather({bool forceRefresh = false}) async {
    if (_weatherLoading || widget.trip.destination.trim().isEmpty) return;
    setState(() => _weatherLoading = true);
    final report = await LiveWeatherService.fetchLiveWeather(
      widget.trip.destination,
      client: widget.httpClient,
      forceRefresh: forceRefresh,
    );
    if (!mounted) return;
    setState(() {
      _liveWeather = report ?? _liveWeather;
      _weatherLoading = false;
    });
  }

  void _handleAddBooking(TripBooking booking) {
    if (widget.onAddBooking != null) {
      widget.onAddBooking!(booking);
    } else {
      setState(() => _fallbackBookings = [booking, ..._fallbackBookings]);
    }
  }

  void _handleUpdateBooking(TripBooking updated) {
    if (widget.onUpdateBooking != null) {
      widget.onUpdateBooking!(updated);
    } else {
      setState(() {
        _fallbackBookings = _fallbackBookings.map((b) => b.id == updated.id ? updated : b).toList();
      });
    }
  }

  void _handleDeleteBooking(String id) {
    if (widget.onDeleteBooking != null) {
      widget.onDeleteBooking!(id);
    } else {
      setState(() {
        _fallbackBookings = _fallbackBookings.where((b) => b.id != id).toList();
      });
    }
  }

  Future<void> _openScanner() async {
    final city = widget.trip.destination.split(',').first.trim();
    final scanned = await showTicketScannerSheet(
      context: context,
      defaultCity: city,
      initialType: _quickMode,
    );
    if (scanned != null && mounted) {
      _handleAddBooking(scanned);
      if (scanned.isExpired) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.amber,
            content: Text(
              scanned.expiryLabel ?? 'Old ticket — travel date has already passed.',
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        );
      }
    }
  }

  Future<void> _handleQuickLookup() async {
    final raw = _pnrQuickController.text.trim();
    if (raw.isEmpty) {
      showBookingFormSheet(
        context: context,
        defaultCity: widget.trip.destination.split(',').first.trim(),
        initialType: _quickMode,
        onSave: _handleAddBooking,
      );
      return;
    }

    // First check if user pasted full QR/SMS string directly into the quick box
    if (raw.length > 20 || raw.contains(' ') || raw.startsWith('M1') || raw.contains(':')) {
      final parsed = TicketParserService.parseRawTicketPayload(
        raw,
        hintType: _quickMode,
        defaultCity: widget.trip.destination.split(',').first.trim(),
      );
      if (parsed != null) {
        _pnrQuickController.clear();
        _handleAddBooking(parsed);
        return;
      }
    }

    setState(() => _lookingUpTicket = true);
    final city = widget.trip.destination.split(',').first.trim();
    final result = await TicketParserService.lookupTicketByNumber(
      type: _quickMode,
      numberOrPnr: raw,
      backendBaseUrl: widget.backendBaseUrl,
      defaultCity: city,
      client: widget.httpClient,
    );
    if (!mounted) return;
    setState(() => _lookingUpTicket = false);

    if (result.liveFetched && result.booking != null) {
      _pnrQuickController.clear();
      _handleAddBooking(result.booking!);
      return;
    }

    // No paid live API key configured -> open prefilled form with user's exact PNR/Number
    final isFlightNo = _quickMode == BookingType.flight &&
        RegExp(r'^[A-Z0-9]{2}[-\s]?\d{2,4}$', caseSensitive: false).hasMatch(raw);
    _pnrQuickController.clear();
    showBookingFormSheet(
      context: context,
      defaultCity: city,
      initialType: _quickMode,
      initialPnr: isFlightNo ? '' : raw.toUpperCase(),
      initialTitle: isFlightNo ? raw.toUpperCase() : '',
      onSave: _handleAddBooking,
    );
  }

  void _openDetail(TripBooking booking) {
    showBookingDetailSheet(
      context: context,
      booking: booking,
      travelers: widget.trip.members,
      role: widget.role,
      onEdit: _handleUpdateBooking,
      onDelete: _handleDeleteBooking,
      onLogToSplit: (b) => widget.onLogBookingToSplit?.call(b),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final topPad = MediaQuery.of(context).padding.top;
    final city = trip.destination.split(',').first.trim();
    final allBookings = _activeBookings;
    final transitBookings = allBookings.where((b) => b.type.isTransit).toList();
    final nonTransitBookings = allBookings.where((b) => !b.type.isTransit).toList();
    final visibleNonTransit = _filterIndex == 1
        ? nonTransitBookings.where((b) => b.type == BookingType.stay).toList()
        : (_filterIndex == 2
            ? nonTransitBookings.where((b) => b.type == BookingType.transfer || b.type == BookingType.pass).toList()
            : nonTransitBookings);

    final bookedTotal = allBookings.fold<double>(0, (sum, b) => sum + b.priceInr);
    final packedCount = widget.packingItems.where((i) => i.checked).length;
    final totalPack = widget.packingItems.length;
    final packProgress = totalPack == 0 ? 0.0 : packedCount / totalPack;
    final budgetRatio = (widget.totalSpent / trip.totalBudget).clamp(0.0, 1.0);

    final effectiveTemp = trip.isDisruptionActive
        ? (trip.temperatureC - 5).clamp(2, 30)
        : (_liveWeather?.temperatureC ?? trip.temperatureC);
    final weatherStormy = trip.isDisruptionActive || (_liveWeather?.isStormy ?? false);
    final weatherSub = trip.isDisruptionActive
        ? 'Storm Shield Active'
        : _liveWeather != null
            ? '${_liveWeather!.conditionLabel} · ${_liveWeather!.rainChancePct}% rain'
            : (_weatherLoading ? 'Checking live...' : trip.weatherStatus);

    // Check if primary scanned ticket points to a different city
    final primaryTransit = transitBookings.isNotEmpty ? transitBookings.first : null;
    final showCitySwitchBanner = primaryTransit != null &&
        primaryTransit.destCity.isNotEmpty &&
        !primaryTransit.destCity.toLowerCase().contains(city.toLowerCase()) &&
        !city.toLowerCase().contains(primaryTransit.destCity.toLowerCase()) &&
        widget.onSwitchDestination != null;

    return ListView(
      padding: EdgeInsets.fromLTRB(20, topPad + 10, 20, 138),
      children: [
        // Header
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bookings & Wallet',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'serif',
                    ),
                  ),
                  Text(
                    city.isEmpty
                        ? 'Personal Ticket Vault · ${trip.members.length} Traveler${trip.members.length == 1 ? '' : 's'}'
                        : '$city · ${trip.days}D/${(trip.days - 1).clamp(1, 14)}N · ${trip.members.length} Travelers',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            InkWell(
              key: const Key('header_scan_ticket_button'),
              onTap: _openScanner,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.sageSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.qr_code_scanner_rounded, size: 14, color: AppColors.sageDark),
                    SizedBox(width: 4),
                    Text(
                      'Scan',
                      style: TextStyle(color: AppColors.sageDark, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              key: const Key('add_booking_button'),
              onTap: () => showBookingFormSheet(
                context: context,
                defaultCity: city,
                onSave: _handleAddBooking,
              ),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 15, color: Colors.white),
                    SizedBox(width: 3),
                    Text(
                      'Add',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // HERO: Real Ticket Vault (Scanner + PNR Lookup OR User's Real Scanned Tickets)
        if (transitBookings.isEmpty)
          _TicketImporterHeroCard(
            selectedMode: _quickMode,
            controller: _pnrQuickController,
            loading: _lookingUpTicket,
            onModeChanged: (m) => setState(() => _quickMode = m),
            onLookupSubmit: _handleQuickLookup,
            onOpenScanner: _openScanner,
            onOpenPasteForm: () => showBookingFormSheet(
              context: context,
              defaultCity: city,
              initialType: _quickMode,
              onSave: _handleAddBooking,
            ),
          )
        else ...[
          ...transitBookings.map(
            (booking) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PerforatedTransitCard(
                booking: booking,
                onTap: () => _openDetail(booking),
                onCopyPnr: () => copyBookingRef(context, booking.pnrOrRef),
              ),
            ),
          ),
          if (showCitySwitchBanner)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => widget.onSwitchDestination!(primaryTransit.destCity),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.sage.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.sageDark),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Ticket goes to ${primaryTransit.destCity} · Tap to sync trip & weather',
                          style: const TextStyle(color: AppColors.sageDark, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Icon(Icons.arrow_forward_rounded, size: 15, color: AppColors.sageDark),
                    ],
                  ),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.sageDark,
                    side: BorderSide(color: AppColors.sage.withValues(alpha: 0.3)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: _openScanner,
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 15),
                  label: const Text('Scan Another Ticket', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () => showBookingFormSheet(
                    context: context,
                    defaultCity: city,
                    initialType: _quickMode,
                    onSave: _handleAddBooking,
                  ),
                  icon: const Icon(Icons.confirmation_number_outlined, size: 15),
                  label: const Text('Enter PNR / No.', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 14),

        // Live Weather & Budget Overview Duo
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => showLiveWeatherSheet(
                  context: context,
                  trip: trip,
                  liveReport: _liveWeather,
                  loading: _weatherLoading,
                  onRefresh: () => _loadLiveWeather(forceRefresh: true),
                ),
                child: CleanCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: weatherStormy ? AppColors.amber.withValues(alpha: 0.5) : AppColors.border,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              '$city Live',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: weatherStormy ? AppColors.amber.withValues(alpha: 0.14) : AppColors.sageSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _liveWeather != null ? 'LIVE' : 'GUARD',
                              style: TextStyle(
                                color: weatherStormy ? AppColors.amber : AppColors.sageDark,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$effectiveTemp°',
                            style: const TextStyle(color: AppColors.ink, fontSize: 27, fontWeight: FontWeight.w800),
                          ),
                          Icon(
                            weatherStormy ? Icons.thunderstorm_rounded : Icons.wb_sunny_rounded,
                            color: weatherStormy ? AppColors.amber : const Color(0xFFF59E0B),
                            size: 30,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        weatherSub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: widget.onJumpToSplit,
                child: CleanCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Trip Budget', style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                          Text(
                            '₹${(bookedTotal / 1000).toStringAsFixed(1)}k bkd',
                            style: const TextStyle(color: AppColors.sageDark, fontSize: 10, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: AnimatedBudgetRing(
                          progress: budgetRatio,
                          centerTitle: '${(budgetRatio * 100).round()}%',
                          centerSubtitle: '₹${(widget.totalSpent / 1000).toStringAsFixed(1)}k',
                          size: 70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // Stays, Mobility & Permits Section
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterChip(
                label: 'Stays & Passes (${nonTransitBookings.length})',
                active: _filterIndex == 0,
                onTap: () => setState(() => _filterIndex = 0),
              ),
              const SizedBox(width: 7),
              _FilterChip(
                label: 'Stays (${nonTransitBookings.where((b) => b.type == BookingType.stay).length})',
                active: _filterIndex == 1,
                onTap: () => setState(() => _filterIndex = 1),
              ),
              const SizedBox(width: 7),
              _FilterChip(
                label: 'Cabs & Permits (${nonTransitBookings.where((b) => b.type == BookingType.transfer || b.type == BookingType.pass).length})',
                active: _filterIndex == 2,
                onTap: () => setState(() => _filterIndex = 2),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        ...visibleNonTransit.map((booking) {
          if (booking.type == BookingType.stay) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _StayBookingCard(
                booking: booking,
                destination: trip.destination,
                onTap: () => _openDetail(booking),
                onCopyRef: () => copyBookingRef(context, booking.pnrOrRef),
                onOpenMaps: () => openBookingInMaps(context, booking.locationQuery),
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _MobilityOrPassCard(
              booking: booking,
              onTap: () => _openDetail(booking),
              onCopyRef: () => copyBookingRef(context, booking.pnrOrRef),
            ),
          );
        }),

        const SizedBox(height: 4),

        // Packing Checklist Card
        CleanCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Packing Checklist', style: TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w700)),
                  Text('$packedCount of $totalPack packed', style: const TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: packProgress,
                  minHeight: 7,
                  backgroundColor: AppColors.sageSoft,
                  valueColor: const AlwaysStoppedAnimation<Color>(AppColors.sage),
                ),
              ),
              const SizedBox(height: 12),
              ...widget.packingItems.map(
                (item) => InkWell(
                  onTap: () => widget.onTogglePacking(item.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Icon(
                          item.checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                          size: 18,
                          color: item.checked ? AppColors.sage : AppColors.muted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.name,
                            style: TextStyle(
                              color: item.checked ? AppColors.muted : AppColors.ink,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              decoration: item.checked ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                        if (item.weatherTriggered) const SoftPillBadge(label: 'Storm Gear', color: AppColors.amber),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _packController,
                      style: const TextStyle(color: AppColors.ink, fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'Add packing item...',
                        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
                        filled: true,
                        fillColor: AppColors.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                      ),
                      onSubmitted: (v) {
                        if (v.trim().isNotEmpty) {
                          widget.onAddPacking(v.trim(), 'Essentials');
                          _packController.clear();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.sageSoft,
                      foregroundColor: AppColors.sage,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      final v = _packController.text.trim();
                      if (v.isNotEmpty) {
                        widget.onAddPacking(v, 'Essentials');
                        _packController.clear();
                      }
                    },
                    child: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Cloud / WhatsApp Sync CTA
        CleanCard(
          padding: const EdgeInsets.all(14),
          backgroundColor: AppColors.sageSoft.withValues(alpha: 0.65),
          borderColor: AppColors.sage.withValues(alpha: 0.25),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppColors.sage, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.cloud_done_outlined, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sync E-Tickets & Weather',
                      style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Dispatch PNR, stay & forecast via n8n',
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.sage,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                onPressed: _syncing
                    ? null
                    : () async {
                        setState(() => _syncing = true);
                        await widget.onSyncN8nTicket();
                        if (mounted) setState(() => _syncing = false);
                      },
                child: Text(
                  _syncing ? 'Syncing...' : 'Sync',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TicketImporterHeroCard extends StatelessWidget {
  const _TicketImporterHeroCard({
    required this.selectedMode,
    required this.controller,
    required this.loading,
    required this.onModeChanged,
    required this.onLookupSubmit,
    required this.onOpenScanner,
    required this.onOpenPasteForm,
  });

  final BookingType selectedMode;
  final TextEditingController controller;
  final bool loading;
  final void Function(BookingType mode) onModeChanged;
  final VoidCallback onLookupSubmit;
  final VoidCallback onOpenScanner;
  final VoidCallback onOpenPasteForm;

  String get _hint {
    switch (selectedMode) {
      case BookingType.train:
        return 'IRCTC 10-digit PNR or Train No. (e.g. 4528819204)';
      case BookingType.flight:
        return 'Flight No. or PNR (e.g. 6E-422 or K8P4M2)';
      default:
        return 'Bus Ticket / PNR No. (e.g. ZB774920)';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A221B).withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: const BoxDecoration(
              color: AppColors.sage,
              borderRadius: BorderRadius.vertical(top: Radius.circular(21)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'MY TICKET VAULT',
                  style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.9),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.qr_code_2_rounded, size: 12, color: Colors.white),
                      SizedBox(width: 4),
                      Text('Real QR / PNR', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Import Your Real Ticket',
                  style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w800, fontFamily: 'serif'),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Scan your Train, Flight or Bus QR/Barcode, or enter your PNR number to show your live pass here.',
                  style: TextStyle(color: AppColors.muted, fontSize: 11.5, height: 1.35),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _ModePill(
                      icon: Icons.train_rounded,
                      label: 'Train',
                      active: selectedMode == BookingType.train,
                      onTap: () => onModeChanged(BookingType.train),
                    ),
                    const SizedBox(width: 6),
                    _ModePill(
                      icon: Icons.flight_rounded,
                      label: 'Flight',
                      active: selectedMode == BookingType.flight,
                      onTap: () => onModeChanged(BookingType.flight),
                    ),
                    const SizedBox(width: 6),
                    _ModePill(
                      icon: Icons.directions_bus_rounded,
                      label: 'Bus',
                      active: selectedMode == BookingType.bus,
                      onTap: () => onModeChanged(BookingType.bus),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('ticket_number_input'),
                        controller: controller,
                        style: const TextStyle(color: AppColors.ink, fontSize: 12),
                        decoration: InputDecoration(
                          hintText: _hint,
                          hintStyle: const TextStyle(color: AppColors.muted, fontSize: 11),
                          filled: true,
                          fillColor: AppColors.bg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                        ),
                        onSubmitted: (_) => onLookupSubmit(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('load_ticket_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sage,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: loading ? null : onLookupSubmit,
                      child: Text(loading ? '...' : 'Load', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('scan_ticket_qr_button'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.sageDark,
                          backgroundColor: AppColors.sageSoft,
                          side: BorderSide(color: AppColors.sage.withValues(alpha: 0.3)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: onOpenScanner,
                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                        label: const Text('Scan QR / Photo', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('paste_ticket_sms_button'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.ink,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: onOpenPasteForm,
                        icon: const Icon(Icons.sms_outlined, size: 16),
                        label: const Text('Paste Ticket SMS', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: active ? AppColors.sage : AppColors.bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? AppColors.sage : AppColors.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: active ? Colors.white : AppColors.muted),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : AppColors.ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: active ? AppColors.sage : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? AppColors.sage : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : AppColors.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _PerforatedTransitCard extends StatelessWidget {
  const _PerforatedTransitCard({
    required this.booking,
    required this.onTap,
    required this.onCopyPnr,
  });

  final TripBooking booking;
  final VoidCallback onTap;
  final VoidCallback onCopyPnr;

  Color get _headerColor {
    if (booking.isExpired) return const Color(0xFF7C3A3A);
    switch (booking.type) {
      case BookingType.train:
        return const Color(0xFF2D4F57);
      case BookingType.bus:
        return const Color(0xFF5B4B3A);
      default:
        return AppColors.sage;
    }
  }

  IconData get _modeIcon {
    switch (booking.type) {
      case BookingType.train:
        return Icons.train_rounded;
      case BookingType.bus:
        return Icons.directions_bus_rounded;
      default:
        return Icons.flight_rounded;
    }
  }

  String get _headerLabel {
    switch (booking.type) {
      case BookingType.train:
        return 'RAIL E-TICKET';
      case BookingType.bus:
        return 'BUS E-TICKET';
      default:
        return 'BOARDING PASS';
    }
  }

  @override
  Widget build(BuildContext context) {
    final qrPayload = booking.rawQrData ?? '${booking.provider}:${booking.pnrOrRef}:${booking.originCode}-${booking.destCode}';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1A221B).withValues(alpha: 0.05),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: _headerColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(21)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      '$_headerLabel · ${booking.provider.toUpperCase()}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: booking.isExpired
                          ? Colors.black.withValues(alpha: 0.28)
                          : Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          booking.isExpired ? 'EXPIRED' : booking.status,
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          booking.isExpired ? Icons.history_toggle_off_rounded : _modeIcon,
                          size: 12,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (booking.isExpired || (booking.expiryLabel != null && booking.expiryLabel!.isNotEmpty))
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                color: booking.isExpired
                    ? AppColors.coral.withValues(alpha: 0.1)
                    : AppColors.emerald.withValues(alpha: 0.1),
                child: Row(
                  children: [
                    Icon(
                      booking.isExpired ? Icons.warning_amber_rounded : Icons.verified_rounded,
                      size: 14,
                      color: booking.isExpired ? AppColors.coral : AppColors.emerald,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        booking.expiryLabel ?? 'Expired · Travel date has passed',
                        style: TextStyle(
                          color: booking.isExpired ? AppColors.coral : AppColors.emerald,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          booking.originCity.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                        Text(booking.originCode, style: const TextStyle(color: AppColors.ink, fontSize: 23, fontWeight: FontWeight.w800)),
                        Text(booking.departureTime, style: const TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Icon(_modeIcon, color: _headerColor, size: 20),
                      const SizedBox(height: 2),
                      Text(booking.durationLabel, style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                      Text(booking.dateLabel, style: const TextStyle(color: AppColors.muted, fontSize: 9.5)),
                    ],
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          booking.destCity.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                        Text(booking.destCode, style: const TextStyle(color: AppColors.ink, fontSize: 23, fontWeight: FontWeight.w800)),
                        Text(booking.arrivalTime, style: const TextStyle(color: AppColors.ink, fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 18,
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.horizontal(right: Radius.circular(9)),
                    ),
                  ),
                  Expanded(
                    child: CustomPaint(
                      painter: _DashedLinePainter(color: AppColors.border),
                      size: const Size(double.infinity, 1),
                    ),
                  ),
                  Container(
                    width: 9,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.horizontal(left: Radius.circular(9)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(booking.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        if (booking.passengerName != null && booking.passengerName!.isNotEmpty)
                          Text('Pax: ${booking.passengerName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w600)),
                        Text('${booking.gateOrTerminal} · ${booking.seatOrRoom}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            InkWell(
                              onTap: onCopyPnr,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: AppColors.sageSoft, borderRadius: BorderRadius.circular(8)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(booking.pnrOrRef, style: const TextStyle(color: AppColors.sageDark, fontSize: 10.5, fontWeight: FontWeight.w800)),
                                    const SizedBox(width: 4),
                                    const Icon(Icons.copy_rounded, size: 11, color: AppColors.sageDark),
                                  ],
                                ),
                              ),
                            ),
                            if (booking.verificationSource != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border)),
                                child: Text(booking.verificationSource!, style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  QrImageView(
                    data: qrPayload,
                    version: QrVersions.auto,
                    size: 54,
                    padding: EdgeInsets.zero,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.ink),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: AppColors.ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StayBookingCard extends StatelessWidget {
  const _StayBookingCard({
    required this.booking,
    required this.destination,
    required this.onTap,
    required this.onCopyRef,
    required this.onOpenMaps,
  });

  final TripBooking booking;
  final String destination;
  final VoidCallback onTap;
  final VoidCallback onCopyRef;
  final VoidCallback onOpenMaps;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CleanCard(
        padding: const EdgeInsets.all(13),
        child: Column(
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SmartPlaceImage(
                    placeQuery: booking.title,
                    cityHint: destination,
                    fallbackAsset: TripSeedData.imageForDestination(destination),
                    width: 66,
                    height: 62,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('Stay · ${booking.provider}', style: const TextStyle(color: AppColors.muted, fontSize: 10.5)),
                          const Spacer(),
                          SoftPillBadge(label: booking.status, color: AppColors.emerald),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(booking.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.ink, fontSize: 14, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('${booking.dateLabel} · ${booking.departureTime}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.sageDark, fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                InkWell(
                  onTap: onCopyRef,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(booking.pnrOrRef, style: const TextStyle(color: AppColors.ink, fontSize: 10.5, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 4),
                        const Icon(Icons.copy_rounded, size: 11, color: AppColors.muted),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: onOpenMaps,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.border)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.directions_outlined, size: 13, color: AppColors.ink),
                        SizedBox(width: 4),
                        Text('Maps', style: TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.sageSoft, borderRadius: BorderRadius.circular(999)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Voucher', style: TextStyle(color: AppColors.sageDark, fontSize: 11, fontWeight: FontWeight.w700)),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 14, color: AppColors.sageDark),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MobilityOrPassCard extends StatelessWidget {
  const _MobilityOrPassCard({
    required this.booking,
    required this.onTap,
    required this.onCopyRef,
  });

  final TripBooking booking;
  final VoidCallback onTap;
  final VoidCallback onCopyRef;

  @override
  Widget build(BuildContext context) {
    final isTransfer = booking.type == BookingType.transfer;
    return GestureDetector(
      onTap: onTap,
      child: CleanCard(
        padding: const EdgeInsets.all(13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: isTransfer ? AppColors.sageSoft : AppColors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isTransfer ? Icons.directions_car_filled_outlined : Icons.qr_code_2_rounded,
                color: isTransfer ? AppColors.sageDark : AppColors.amber,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${booking.type.label} · ${booking.provider}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SoftPillBadge(label: booking.status, color: isTransfer ? AppColors.sage : AppColors.amber),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(booking.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text('${booking.dateLabel} · ${booking.departureTime}', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                      if (booking.priceInr > 0) ...[
                        const Text(' · ', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                        Text('₹${booking.priceInr.toStringAsFixed(0)}', style: const TextStyle(color: AppColors.ink, fontSize: 11, fontWeight: FontWeight.w700)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copy Ref',
              onPressed: onCopyRef,
              icon: const Icon(Icons.copy_rounded, size: 16, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    const dashWidth = 5.0;
    const dashSpace = 4.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset((x + dashWidth).clamp(0, size.width), 0), paint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
