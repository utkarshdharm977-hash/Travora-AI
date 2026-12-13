import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';

class TicketLookupResult {
  const TicketLookupResult({
    required this.liveFetched,
    required this.message,
    this.booking,
    this.apiConfigured = false,
  });

  final bool liveFetched;
  final bool apiConfigured;
  final String message;
  final TripBooking? booking;
}

class TicketExpiryInfo {
  const TicketExpiryInfo({
    this.travelDate,
    this.isExpired = false,
    this.expiryLabel,
    this.formattedDate,
  });

  final DateTime? travelDate;
  final bool isExpired;
  final String? expiryLabel;
  final String? formattedDate;
}

class TicketParserService {
  static const Map<String, String> _airlineNames = {
    '6E': 'IndiGo',
    'AI': 'Air India',
    'UK': 'Air India (Vistara)',
    'QP': 'Akasa Air',
    'SG': 'SpiceJet',
    'IX': 'Air India Express',
    'I5': 'AIX Connect',
    '9I': 'Alliance Air',
    'S5': 'Star Air',
  };

  static const Map<String, String> _stationOrAirportCities = {
    'NAG': 'Nagpur',
    'DEL': 'New Delhi',
    'NDLS': 'New Delhi',
    'NZM': 'Hazrat Nizamuddin (Delhi)',
    'BOM': 'Mumbai',
    'MMCT': 'Mumbai Central',
    'CSMT': 'Mumbai CSMT',
    'LTT': 'Mumbai LTT',
    'BLR': 'Bengaluru',
    'SBC': 'Bengaluru',
    'HYD': 'Hyderabad',
    'SC': 'Secunderabad',
    'MAA': 'Chennai',
    'CCU': 'Kolkata',
    'HWH': 'Howrah',
    'GOI': 'Goa (Dabolim)',
    'GOX': 'Goa (Mopa)',
    'MAO': 'Madgaon (Goa)',
    'THVM': 'Thivim (Goa)',
    'IDR': 'Indore',
    'INDB': 'Indore',
    'UJN': 'Ujjain',
    'BPL': 'Bhopal',
    'RKMP': 'Bhopal (Rani Kamalapati)',
    'JAI': 'Jaipur',
    'JP': 'Jaipur',
    'UDR': 'Udaipur',
    'UDZ': 'Udaipur',
    'KUU': 'Kullu / Manali',
    'IXC': 'Chandigarh',
    'CDG': 'Chandigarh',
    'DED': 'Dehradun / Rishikesh',
    'HW': 'Haridwar',
    'VNS': 'Varanasi',
    'BSB': 'Varanasi',
    'IXL': 'Leh (Ladakh)',
    'SXR': 'Srinagar (Kashmir)',
    'COK': 'Kochi (Kerala)',
    'ERS': 'Ernakulam (Kerala)',
    'ATQ': 'Amritsar',
    'ASR': 'Amritsar',
    'AGR': 'Agra',
    'AGC': 'Agra Cantt',
    'PNQ': 'Pune',
    'PUNE': 'Pune',
    'AMD': 'Ahmedabad',
    'ADI': 'Ahmedabad',
    'ST': 'Surat',
    'BRC': 'Vadodara',
    'NGP': 'Nagpur',
  };

  static const Map<String, int> _monthMap = {
    'JAN': 1,
    'FEB': 2,
    'MAR': 3,
    'APR': 4,
    'MAY': 5,
    'JUN': 6,
    'JUL': 7,
    'AUG': 8,
    'SEP': 9,
    'OCT': 10,
    'NOV': 11,
    'DEC': 12,
  };

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String cityForCode(String code, {String fallback = ''}) {
    final upper = code.trim().toUpperCase();
    return _stationOrAirportCities[upper] ?? (fallback.isNotEmpty ? fallback : upper);
  }

  static String formatDateShort(DateTime d) {
    return '${d.day} ${_monthNames[d.month - 1]} ${d.year}';
  }

  static String _formatPassengerName(String rawName) {
    final cleaned = rawName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return '';
    String ordered = cleaned;
    if (cleaned.contains('/')) {
      final parts = cleaned.split('/').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (parts.length >= 2) {
        ordered = '${parts.sublist(1).join(' ')} ${parts.first}';
      }
    }
    return ordered
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  static DateTime _julianDayToDate(String julianStr, DateTime now) {
    final dayOfYear = int.tryParse(julianStr.trim());
    if (dayOfYear == null || dayOfYear < 1 || dayOfYear > 366) return now;
    return DateTime(now.year, 1, 1).add(Duration(days: dayOfYear - 1));
  }

  static String _julianDayToLabel(String julianStr, DateTime now) {
    final dayOfYear = int.tryParse(julianStr.trim());
    if (dayOfYear == null || dayOfYear < 1 || dayOfYear > 366) return 'Boarding Pass';
    final date = _julianDayToDate(julianStr, now);
    return '${date.day} ${_monthNames[date.month - 1]}';
  }

  static String _cabinName(String code) {
    switch (code.toUpperCase()) {
      case 'C':
      case 'J':
        return 'Business';
      case 'W':
        return 'Premium Econ';
      case 'F':
        return 'First';
      default:
        return 'Economy';
    }
  }

  /// Extracts a real DateTime from raw ticket text or date labels.
  static DateTime? extractTravelDate(String raw, {DateTime? referenceNow}) {
    final now = referenceNow ?? DateTime.now();

    final labeled = RegExp(
      r'(?:DATE(?:\s*OF\s*(?:JOURNEY|BOARDING|TRAVEL))?|DOJ|JOURNEY\s*DATE|TRAVEL\s*DATE|DEP(?:\s*DATE)?|VALID\s*(?:ON|TILL))[:.\s-]*([0-9]{1,4}[-/. ][A-Za-z0-9]{2,4}[-/. ]?[0-9]{0,4})',
      caseSensitive: false,
    ).firstMatch(raw);

    if (labeled != null) {
      final parsed = _parseDateToken(labeled.group(1)!, now);
      if (parsed != null) return parsed;
    }

    final isoMatch = RegExp(r'\b(20\d{2})[-/](\d{1,2})[-/](\d{1,2})\b').firstMatch(raw);
    if (isoMatch != null) {
      final parsed = _safeDate(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
      if (parsed != null) return parsed;
    }

    final dmyFull = RegExp(r'\b(\d{1,2})[-/.](\d{1,2})[-/.](20\d{2}|19\d{2})\b').firstMatch(raw);
    if (dmyFull != null) {
      final parsed = _safeDate(
        int.parse(dmyFull.group(3)!),
        int.parse(dmyFull.group(2)!),
        int.parse(dmyFull.group(1)!),
      );
      if (parsed != null) return parsed;
    }

    final dMonY = RegExp(
      r'\b(\d{1,2})[-\s](JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[A-Z]*[-\s,]*(20\d{2}|\d{2})?\b',
      caseSensitive: false,
    ).firstMatch(raw);
    if (dMonY != null) {
      final day = int.parse(dMonY.group(1)!);
      final month = _monthMap[dMonY.group(2)!.toUpperCase().substring(0, 3)]!;
      final yRaw = dMonY.group(3);
      int year = now.year;
      if (yRaw != null && yRaw.isNotEmpty) {
        year = yRaw.length == 2 ? 2000 + int.parse(yRaw) : int.parse(yRaw);
      }
      final parsed = _safeDate(year, month, day);
      if (parsed != null) return parsed;
    }

    final dmyShort = RegExp(r'\b(\d{1,2})[-/](\d{1,2})[-/](\d{2})\b').firstMatch(raw);
    if (dmyShort != null) {
      final parsed = _safeDate(
        2000 + int.parse(dmyShort.group(3)!),
        int.parse(dmyShort.group(2)!),
        int.parse(dmyShort.group(1)!),
      );
      if (parsed != null) return parsed;
    }

    return null;
  }

  static DateTime? _parseDateToken(String token, DateTime now) {
    final t = token.trim();
    final iso = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})').firstMatch(t);
    if (iso != null) {
      return _safeDate(int.parse(iso.group(1)!), int.parse(iso.group(2)!), int.parse(iso.group(3)!));
    }
    final dmy = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})').firstMatch(t);
    if (dmy != null) {
      var yr = int.parse(dmy.group(3)!);
      if (yr < 100) yr += 2000;
      return _safeDate(yr, int.parse(dmy.group(2)!), int.parse(dmy.group(1)!));
    }
    final dMon = RegExp(
      r'^(\d{1,2})[-\s](JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[A-Z]*[-\s,]*(\d{2,4})?',
      caseSensitive: false,
    ).firstMatch(t);
    if (dMon != null) {
      final d = int.parse(dMon.group(1)!);
      final m = _monthMap[dMon.group(2)!.toUpperCase().substring(0, 3)]!;
      var yr = now.year;
      if (dMon.group(3) != null) {
        yr = int.parse(dMon.group(3)!);
        if (yr < 100) yr += 2000;
      }
      return _safeDate(yr, m, d);
    }
    return null;
  }

  static DateTime? _safeDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    return dt;
  }

  /// Evaluates whether a parsed travelDate has already passed / is an old ticket.
  static TicketExpiryInfo evaluateExpiry(
    DateTime? travelDate, {
    DateTime? referenceNow,
    bool isJulianNoYear = false,
  }) {
    if (travelDate == null) return const TicketExpiryInfo();
    final now = referenceNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final journey = DateTime(travelDate.year, travelDate.month, travelDate.day);
    final diffDays = today.difference(journey).inDays;
    final formatted = isJulianNoYear
        ? '${journey.day} ${_monthNames[journey.month - 1]}'
        : formatDateShort(journey);

    if (isJulianNoYear) {
      if (diffDays > 3 && diffDays < 330) {
        return TicketExpiryInfo(
          travelDate: journey,
          isExpired: true,
          formattedDate: formatted,
          expiryLabel: _formatPastAge(diffDays, formatted),
        );
      }
      if (diffDays == 0) {
        return TicketExpiryInfo(
          travelDate: journey,
          isExpired: false,
          formattedDate: formatted,
          expiryLabel: 'Today · Active Boarding Pass',
        );
      }
      return TicketExpiryInfo(travelDate: journey, isExpired: false, formattedDate: formatted);
    }

    if (diffDays > 0) {
      return TicketExpiryInfo(
        travelDate: journey,
        isExpired: true,
        formattedDate: formatted,
        expiryLabel: _formatPastAge(diffDays, formatted),
      );
    }

    if (diffDays == 0) {
      return TicketExpiryInfo(
        travelDate: journey,
        isExpired: false,
        formattedDate: formatted,
        expiryLabel: 'Today · Active Journey',
      );
    }

    return TicketExpiryInfo(
      travelDate: journey,
      isExpired: false,
      formattedDate: formatted,
    );
  }

  static String _formatPastAge(int diffDays, String formattedDate) {
    if (diffDays == 1) {
      return 'Expired · Yesterday ($formattedDate)';
    }
    if (diffDays < 30) {
      return 'Expired · $diffDays days ago ($formattedDate)';
    }
    if (diffDays < 365) {
      final months = (diffDays / 30).floor().clamp(1, 11);
      return 'Old Ticket · $months ${months == 1 ? 'month' : 'months'} ago ($formattedDate)';
    }
    final years = (diffDays / 365).floor();
    return 'Old Ticket · $years ${years == 1 ? 'year' : 'years'} ago ($formattedDate)';
  }

  static TripBooking _applyExpiryMetadata(
    TripBooking booking, {
    DateTime? explicitDate,
    DateTime? referenceNow,
    bool isJulianNoYear = false,
  }) {
    final now = referenceNow ?? DateTime.now();
    final detectedDate = explicitDate ??
        extractTravelDate(booking.dateLabel, referenceNow: now) ??
        extractTravelDate(booking.rawQrData ?? '', referenceNow: now);
    final info = evaluateExpiry(
      detectedDate,
      referenceNow: now,
      isJulianNoYear: isJulianNoYear,
    );

    if (!info.isExpired && info.expiryLabel == null && info.travelDate == null) {
      return booking;
    }

    final updatedStatus = info.isExpired
        ? (booking.status.toLowerCase().contains('expired')
            ? booking.status
            : 'Expired')
        : booking.status;

    return booking.copyWith(
      status: updatedStatus,
      dateLabel: info.formattedDate ?? booking.dateLabel,
      travelDate: info.travelDate,
      isExpired: info.isExpired,
      expiryLabel: info.expiryLabel,
    );
  }

  /// Parses ANY real QR/Barcode payload (IATA BCBP, IRCTC QR, JSON, URL, Pipe/Key-Value, UTS/Short QR, or Ticket SMS).
  static TripBooking? parseRawTicketPayload(
    String rawInput, {
    BookingType? hintType,
    String defaultCity = 'Goa',
    DateTime? referenceNow,
  }) {
    final raw = rawInput.trim();
    if (raw.isEmpty) return null;
    final now = referenceNow ?? DateTime.now();

    final bcbp = _tryParseIataBcbp(raw, now: now);
    if (bcbp != null) return bcbp;

    if (raw.startsWith('{') && raw.endsWith('}')) {
      final jsonBooking = _tryParseJsonQr(raw, hintType: hintType, defaultCity: defaultCity, now: now);
      if (jsonBooking != null) return jsonBooking;
    }

    final irctc = _tryParseIrctcQrOrText(raw, now: now);
    if (irctc != null) return irctc;

    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(raw)) {
      return _parseUrlQr(raw, hintType: hintType, defaultCity: defaultCity, now: now);
    }

    return _tryParseGenericTicketText(raw, hintType: hintType, defaultCity: defaultCity, now: now);
  }

  static TripBooking? _tryParseIataBcbp(String raw, {required DateTime now}) {
    if (!RegExp(r'^M[1-4]').hasMatch(raw) || raw.length < 48) return null;

    String passengerRaw = '';
    String pnr = '';
    String origin = '';
    String dest = '';
    String carrier = '';
    String flightNum = '';
    String julian = '';
    String cabin = 'Y';
    String seat = '';

    final compactMatch = RegExp(
      r'^M[1-4](.{20})E([A-Z0-9\s]{7})([A-Z]{3})([A-Z]{3})([A-Z0-9\s]{3})([0-9A-Z\s]{5})([0-9]{3})([A-Z])([0-9A-Z\s]{4})',
    ).firstMatch(raw);

    if (compactMatch != null) {
      passengerRaw = compactMatch.group(1)!;
      pnr = compactMatch.group(2)!.trim();
      origin = compactMatch.group(3)!.trim();
      dest = compactMatch.group(4)!.trim();
      carrier = compactMatch.group(5)!.trim();
      flightNum = compactMatch.group(6)!.trim().replaceFirst(RegExp(r'^0+'), '');
      julian = compactMatch.group(7)!;
      cabin = compactMatch.group(8)!;
      seat = compactMatch.group(9)!.trim().replaceFirst(RegExp(r'^0+'), '');
    } else {
      final flexMatch = RegExp(
        r'^M[1-4]([A-Z/\s]{3,24}?)\s+E?([A-Z0-9]{5,7}?)\s*([A-Z]{3})([A-Z]{3})([A-Z0-9]{2})\s*([0-9]{2,4})\s*([0-9]{3})([A-Z])(?:0*([0-9]{1,3}[A-Z])|0000|INF|SBY|NONE)?',
      ).firstMatch(raw.toUpperCase());
      if (flexMatch == null) return null;
      passengerRaw = flexMatch.group(1)!;
      pnr = flexMatch.group(2)!;
      origin = flexMatch.group(3)!;
      dest = flexMatch.group(4)!;
      carrier = flexMatch.group(5)!;
      flightNum = flexMatch.group(6)!.replaceFirst(RegExp(r'^0+'), '');
      julian = flexMatch.group(7)!;
      cabin = flexMatch.group(8)!;
      seat = flexMatch.group(9) ?? '';
    }

    final airline = _airlineNames[carrier] ?? carrier;
    final passenger = _formatPassengerName(passengerRaw);
    final destCity = cityForCode(dest, fallback: dest);
    final originCity = cityForCode(origin, fallback: origin);
    final flightCode = flightNum.isEmpty ? carrier : '$carrier-$flightNum';
    final julianDate = _julianDayToDate(julian, now);

    final base = TripBooking(
      id: 'bk-bcbp-${now.millisecondsSinceEpoch}',
      type: BookingType.flight,
      title: '$airline $flightCode',
      provider: airline,
      pnrOrRef: pnr.isEmpty ? 'BCBP' : pnr,
      status: 'Boarding Pass',
      dateLabel: _julianDayToLabel(julian, now),
      departureTime: 'Check-in Open',
      arrivalTime: destCity,
      durationLabel: _cabinName(cabin),
      originCode: origin,
      originCity: originCity,
      destCode: dest,
      destCity: destCity,
      seatOrRoom: seat.isEmpty ? _cabinName(cabin) : 'Seat $seat · ${_cabinName(cabin)}',
      gateOrTerminal: 'Airport Gate · $origin',
      locationQuery: '$originCity Airport $origin',
      priceInr: 0,
      notes: 'Decoded directly from IATA BCBP boarding pass barcode.',
      isUserAdded: true,
      rawQrData: raw,
      passengerName: passenger.isEmpty ? null : passenger,
      verificationSource: 'QR Scan · IATA BCBP',
    );

    return _applyExpiryMetadata(
      base,
      explicitDate: julianDate,
      referenceNow: now,
      isJulianNoYear: true,
    );
  }

  static TripBooking? _tryParseJsonQr(
    String raw, {
    BookingType? hintType,
    String defaultCity = 'Goa',
    required DateTime now,
  }) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      String pick(List<String> keys) {
        for (final k in keys) {
          final v = decoded[k];
          if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
        }
        return '';
      }

      final modeRaw = pick(['type', 'mode', 'transport']).toLowerCase();
      BookingType type = hintType ?? BookingType.bus;
      if (modeRaw.contains('train') || modeRaw.contains('rail')) type = BookingType.train;
      if (modeRaw.contains('flight') || modeRaw.contains('air')) type = BookingType.flight;
      if (modeRaw.contains('stay') || modeRaw.contains('hotel')) type = BookingType.stay;

      final pnr = pick(['pnr', 'pnrNo', 'tin', 'ticketNo', 'ticket_no', 'bookingId', 'ref', 'id']);
      final provider = pick(['operator', 'operatorName', 'travelsName', 'provider', 'airline', 'travels']);
      final title = pick(['title', 'busName', 'busType', 'trainName', 'flightNo']);
      final origin = pick(['from', 'origin', 'src', 'source', 'sourceCity', 'boarding', 'boardingPoint']);
      final dest = pick(['to', 'dest', 'dst', 'destination', 'destinationCity', 'drop', 'droppingPoint']);
      final seat = pick(['seat', 'seatNo', 'seatNumbers', 'seats', 'coach', 'berth']);
      final time = pick(['time', 'departure', 'depTime', 'boardingTime', 'departureTime']);
      final date = pick(['date', 'doj', 'journeyDate', 'travelDate']);
      final passenger = pick(['passenger', 'passengerName', 'name', 'pax']);
      final fare = double.tryParse(pick(['fare', 'totalFare', 'amount', 'price']).replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;

      final originCode = origin.isNotEmpty ? _codeForCityOrToken(origin, 'ORG') : 'ORG';
      final destCity = dest.isNotEmpty ? dest : defaultCity;
      final destCode = _codeForCityOrToken(destCity, 'DST');

      final base = TripBooking(
        id: 'bk-qr-${now.millisecondsSinceEpoch}',
        type: type,
        title: title.isNotEmpty ? title : '${provider.isNotEmpty ? provider : type.label} Ticket',
        provider: provider.isNotEmpty ? provider : type.label,
        pnrOrRef: pnr.isNotEmpty ? pnr.toUpperCase() : 'QR-PASS',
        status: 'Confirmed',
        dateLabel: date.isNotEmpty ? date : 'Scanned QR',
        departureTime: time.isNotEmpty ? time : 'Scheduled',
        arrivalTime: destCity,
        durationLabel: type.label,
        originCode: originCode,
        originCity: origin.isNotEmpty ? origin : 'Boarding Point',
        destCode: destCode,
        destCity: destCity,
        seatOrRoom: seat.isNotEmpty ? 'Seat $seat' : 'Confirmed',
        gateOrTerminal: origin.isNotEmpty ? origin : 'Verified QR',
        locationQuery: origin.isNotEmpty ? origin : destCity,
        priceInr: fare,
        notes: 'Imported from ticket QR payload.',
        isUserAdded: true,
        rawQrData: raw,
        passengerName: passenger.isEmpty ? null : passenger,
        verificationSource: 'QR Scan · Verified',
      );

      return _applyExpiryMetadata(
        base,
        explicitDate: extractTravelDate(date.isNotEmpty ? date : raw, referenceNow: now),
        referenceNow: now,
      );
    } catch (_) {
      return null;
    }
  }

  static TripBooking? _tryParseIrctcQrOrText(String raw, {required DateTime now}) {
    final upper = raw.toUpperCase();
    final looksLikeTrain = upper.contains('IRCTC') ||
        upper.contains('TRAIN NO') ||
        upper.contains('TRN:') ||
        upper.contains('RAIL') ||
        upper.contains('UTS') ||
        (upper.contains('PNR') && RegExp(r'\b\d{10}\b').hasMatch(raw));

    if (!looksLikeTrain) return null;

    final pnrMatch = RegExp(r'(?:PNR(?:\s*NO\.?)?[:.\s#-]*)\s*(\d{10}|\d{3}-\d{7}|[A-Z0-9]{6,12})', caseSensitive: false).firstMatch(raw) ??
        RegExp(r'\b(\d{10})\b').firstMatch(raw);
    final trainNoMatch = RegExp(r'(?:TRAIN(?:\s*NO\.?)?|TRN)[:.\s#-]*(\d{4,5})', caseSensitive: false).firstMatch(raw);
    final trainNameMatch = RegExp(r'TRAIN\s*NAME[:.\s-]+([^,\n]+)', caseSensitive: false).firstMatch(raw);
    final fromMatch = RegExp(r'(?:FROM|BOARDING(?:\s*STATION)?|SOURCE)[:.\s-]+([A-Z]{2,5}|[A-Za-z\s]{3,24})', caseSensitive: false).firstMatch(raw);
    final toMatch = RegExp(r'(?:TO|DEST(?:INATION)?)[:.\s-]+([A-Z]{2,5}|[A-Za-z\s]{3,24})', caseSensitive: false).firstMatch(raw);
    final routeDashMatch = RegExp(r'\b([A-Z]{2,5})\s*(?:->|TO|-)\s*([A-Z]{2,5})\b').firstMatch(upper);
    final dojMatch = RegExp(
      r'(?:DATE(?:\s*OF\s*(?:JOURNEY|BOARDING))?|DOJ)[:.\s-]+([0-9]{1,4}[-/.][0-9A-Za-z]{1,3}[-/.][0-9]{2,4}|[0-9]{1,2}\s+[A-Za-z]{3}(?:\s+\d{2,4})?)',
      caseSensitive: false,
    ).firstMatch(raw);
    final classMatch = RegExp(r'(?:CLASS)[:.\s-]+([A-Z0-9]{2,3})', caseSensitive: false).firstMatch(raw) ??
        RegExp(r'\b(1A|2A|3A|3E|CC|EC|SL|2S)\b').firstMatch(upper);
    final statusSeatMatch = RegExp(r'(?:STATUS|SEAT|COACH)[:.\s-]+((?:CNF|RAC|WL)[/\sA-Z0-9-]+|[A-Z]\d+[/-]\d+)', caseSensitive: false).firstMatch(raw) ??
        RegExp(r'\b(CNF/[A-Z0-9]+/\d+|CNF|[A-Z]\d+-\d+)\b').firstMatch(upper);
    final passengerMatch = RegExp(r'(?:PASSENGER(?:\s*NAME)?|NAME)[:.\s-]+([^,\n]+)', caseSensitive: false).firstMatch(raw);
    final timeMatch = RegExp(r'(?:SCHEDULED\s*DEPARTURE|DEP(?:ARTURE)?|TIME)[:.\s-]*(\d{1,2}:\d{2}(?:\s*(?:AM|PM))?)', caseSensitive: false).firstMatch(raw) ??
        RegExp(r'\b(\d{1,2}:\d{2}(?:\s*(?:AM|PM))?)\b', caseSensitive: false).firstMatch(raw);
    final fareMatch = RegExp(r'(?:₹|RS\.?|INR|FARE|TOTAL)[:.\s]*([\d,]+)', caseSensitive: false).firstMatch(raw);

    final pnr = pnrMatch?.group(1)?.toUpperCase() ?? 'IRCTC-QR';
    final trainNo = trainNoMatch?.group(1) ?? '';
    final trainName = trainNameMatch?.group(1)?.trim() ?? (trainNo.isNotEmpty ? 'Train $trainNo' : 'Indian Railways');
    final originRaw = (fromMatch?.group(1) ?? routeDashMatch?.group(1) ?? 'ORG').trim().split(RegExp(r'[,\n]')).first.trim();
    final destRaw = (toMatch?.group(1) ?? routeDashMatch?.group(2) ?? 'DST').trim().split(RegExp(r'[,\n]')).first.trim();
    final originCode = originRaw.length <= 5 ? originRaw.toUpperCase() : originRaw.substring(0, 3).toUpperCase();
    final destCode = destRaw.length <= 5 ? destRaw.toUpperCase() : destRaw.substring(0, 3).toUpperCase();
    final originCity = cityForCode(originCode, fallback: originRaw);
    final destCity = cityForCode(destCode, fallback: destRaw);
    final coachSeat = statusSeatMatch?.group(1)?.trim() ?? '';
    final cls = classMatch?.group(1)?.trim() ?? 'Rail';
    final dateStr = dojMatch?.group(1)?.trim() ?? 'Scheduled';

    final base = TripBooking(
      id: 'bk-rail-${now.millisecondsSinceEpoch}',
      type: BookingType.train,
      title: trainNo.isNotEmpty && !trainName.contains(trainNo) ? '$trainName · $trainNo' : trainName,
      provider: 'IRCTC',
      pnrOrRef: pnr,
      status: coachSeat.startsWith('WL') ? 'Waitlist' : (coachSeat.startsWith('RAC') ? 'RAC' : 'CNF / Confirmed'),
      dateLabel: dateStr,
      departureTime: timeMatch?.group(1)?.trim() ?? 'As per chart',
      arrivalTime: destCity,
      durationLabel: cls,
      originCode: originCode,
      originCity: originCity,
      destCode: destCode,
      destCity: destCity,
      seatOrRoom: coachSeat.isNotEmpty ? '$coachSeat · $cls' : 'Class $cls',
      gateOrTerminal: 'Station · $originCity',
      locationQuery: '$originCity Railway Station',
      priceInr: double.tryParse(fareMatch?.group(1)?.replaceAll(',', '') ?? '') ?? 0,
      notes: 'Decoded from IRCTC E-Ticket QR/SMS. Carry original Govt ID while boarding.',
      isUserAdded: true,
      rawQrData: raw,
      passengerName: passengerMatch != null ? _formatPassengerName(passengerMatch.group(1)!) : null,
      verificationSource: 'IRCTC QR / SMS',
    );

    return _applyExpiryMetadata(
      base,
      explicitDate: extractTravelDate(dateStr != 'Scheduled' ? dateStr : raw, referenceNow: now),
      referenceNow: now,
    );
  }

  static TripBooking _parseUrlQr(
    String raw, {
    BookingType? hintType,
    required String defaultCity,
    required DateTime now,
  }) {
    final uri = Uri.tryParse(raw);
    final host = uri?.host.replaceFirst('www.', '') ?? 'Ticket Link';
    final lower = raw.toLowerCase();

    BookingType type = hintType ?? BookingType.bus;
    if (lower.contains('irctc') || lower.contains('rail') || lower.contains('train')) {
      type = BookingType.train;
    } else if (lower.contains('indigo') || lower.contains('airindia') || lower.contains('flight') || lower.contains('akasa')) {
      type = BookingType.flight;
    } else if (lower.contains('redbus') || lower.contains('zingbus') || lower.contains('abhibus') || lower.contains('bus')) {
      type = BookingType.bus;
    }

    String ref = '';
    if (uri != null) {
      for (final key in ['pnr', 'ticket', 'ticketId', 'tin', 'id', 'ref', 'bookingId']) {
        final v = uri.queryParameters[key];
        if (v != null && v.trim().isNotEmpty) {
          ref = v.trim().toUpperCase();
          break;
        }
      }
      if (ref.isEmpty && uri.pathSegments.isNotEmpty) {
        final lastSeg = uri.pathSegments.lastWhere((s) => s.trim().isNotEmpty, orElse: () => '');
        if (lastSeg.length >= 4 && lastSeg.length <= 20) {
          ref = lastSeg.toUpperCase();
        }
      }
    }
    if (ref.isEmpty) ref = 'QR-${now.millisecond}';

    final base = TripBooking(
      id: 'bk-url-${now.millisecondsSinceEpoch}',
      type: type,
      title: '${type.label} QR · $host',
      provider: host,
      pnrOrRef: ref,
      status: 'QR Scanned',
      dateLabel: 'Digital Pass',
      departureTime: 'Check Portal',
      arrivalTime: defaultCity,
      durationLabel: type.label,
      originCode: 'QR',
      originCity: host,
      destCode: defaultCity.length >= 3 ? defaultCity.substring(0, 3).toUpperCase() : 'DST',
      destCity: defaultCity,
      seatOrRoom: 'Verified URL QR',
      gateOrTerminal: 'Tap to view QR / Edit',
      locationQuery: defaultCity,
      priceInr: 0,
      notes: 'Scanned from ticket QR link: $raw',
      isUserAdded: true,
      rawQrData: raw,
      verificationSource: 'URL QR Scanned',
    );

    return _applyExpiryMetadata(
      base,
      explicitDate: extractTravelDate(raw, referenceNow: now),
      referenceNow: now,
    );
  }

  static String _codeForCityOrToken(String raw, String fallback) {
    final trimmed = raw.trim();
    final parenCode = RegExp(r'\(([A-Z]{3,4})\)').firstMatch(trimmed.toUpperCase());
    if (parenCode != null) return parenCode.group(1)!;
    final lower = trimmed.toLowerCase();
    for (final entry in _stationOrAirportCities.entries) {
      final valLower = entry.value.toLowerCase();
      if (valLower == lower || lower.contains(valLower) || (lower.length >= 3 && valLower.startsWith(lower))) {
        return entry.key;
      }
    }
    if (RegExp(r'^[A-Z]{3,4}$').hasMatch(trimmed.toUpperCase())) {
      return trimmed.toUpperCase();
    }
    return trimmed.length >= 3 ? trimmed.substring(0, 3).toUpperCase() : fallback;
  }

  static TripBooking _tryParseGenericTicketText(
    String raw, {
    BookingType? hintType,
    String defaultCity = 'Goa',
    required DateTime now,
  }) {
    final upper = raw.toUpperCase();
    BookingType type = hintType ?? BookingType.bus;
    if (upper.contains('6E') || upper.contains('AI-') || upper.contains('INDIGO') || upper.contains('AIR INDIA') || upper.contains('AKASA') || upper.contains('SPICEJET') || upper.contains('FLIGHT') || upper.contains('AIRPORT')) {
      type = BookingType.flight;
    } else if (upper.contains('IRCTC') || upper.contains('TRAIN') || upper.contains('EXPRESS') || upper.contains('RAIL')) {
      type = BookingType.train;
    } else if (upper.contains('VOLVO') ||
        upper.contains('REDBUS') ||
        upper.contains('ABHIBUS') ||
        upper.contains('ZINGBUS') ||
        upper.contains('INTRCITY') ||
        upper.contains('NUEGO') ||
        upper.contains('HRTC') ||
        upper.contains('MSRTC') ||
        upper.contains('KSRTC') ||
        upper.contains('GSRTC') ||
        upper.contains('TSRTC') ||
        upper.contains('APSRTC') ||
        upper.contains('RSRTC') ||
        upper.contains('TNSTC') ||
        upper.contains('SHIVNERI') ||
        upper.contains('VRL') ||
        upper.contains('SRS') ||
        upper.contains('TIN') ||
        upper.contains('BUS')) {
      type = BookingType.bus;
    }

    final pnrMatch = RegExp(r'(?:PNR(?:\s*NO\.?)?|TICKET(?:\s*NO\.?)?|TIN(?:\s*NO\.?)?|REF|BOOKING(?:\s*ID)?)[:.\s#-]*([A-Z0-9-]{4,18})', caseSensitive: false).firstMatch(raw);
    final flightMatch = RegExp(r'\b(6E|AI|UK|QP|SG|IX|I5|9I)[-\s]?(\d{2,4})\b', caseSensitive: false).firstMatch(raw);
    final parenCodes = RegExp(r'\(([A-Z]{3})\)').allMatches(upper).map((m) => m.group(1)!).toList();
    final routeMatch = RegExp(r'\b(?!NON-STOP\b)(?!ONE-WAY\b)([A-Z]{3,4})\s*(?:->|TO|-)\s*(?!STOP\b)(?!WAY\b)([A-Z]{3,4})\b').firstMatch(upper);
    final fromLineMatch = RegExp(r'(?:^|\n|\||,|;)\s*(?:FROM|SOURCE|SRC|BOARDING(?:\s*(?:POINT|AT))?)[:.\s-]+([^,\n|;]+)', caseSensitive: false).firstMatch(raw);
    final toLineMatch = RegExp(r'(?:^|\n|\||,|;)\s*(?:TO|DEST(?:INATION)?|DROPPING(?:\s*(?:POINT|AT))?|DROP)[:.\s-]+([^,\n|;]+)', caseSensitive: false).firstMatch(raw);
    final serviceMatch = RegExp(r'(?:^|\n|\||,|;)\s*(?:SERVICE|OPERATOR|TRAVELS)[:.\s-]+([^,\n|;]+)', caseSensitive: false).firstMatch(raw);
    final timeMatch = RegExp(r'\b(\d{1,2}:\d{2}\s*(?:AM|PM)?)\b', caseSensitive: false).firstMatch(raw);
    final seatMatch = RegExp(r'(?:SEATS?(?:\s*NO\.?)?|BERTHS?|COACH)[:.\s#-]*([A-Z0-9,/\s-]{1,20})', caseSensitive: false).firstMatch(raw);
    final fareMatch = RegExp(r'(?:₹|RS\.?|INR|FARE|TOTAL)[:.\s]*([\d,]+)', caseSensitive: false).firstMatch(raw);
    final paxMatch = RegExp(r'(?:PASSENGER|PAX|NAME)[:.\s-]+([^,\n|;]+)', caseSensitive: false).firstMatch(raw);

    final parts = raw.contains('|')
        ? raw.split('|').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
        : (raw.contains(';')
            ? raw.split(';').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
            : <String>[]);

    String provider = type == BookingType.flight
        ? (flightMatch != null
            ? (_airlineNames[flightMatch.group(1)!.toUpperCase()] ?? 'Airline')
            : (upper.contains('INDIGO')
                ? 'IndiGo'
                : upper.contains('AIR INDIA')
                    ? 'Air India'
                    : upper.contains('AKASA')
                        ? 'Akasa Air'
                        : 'Airline'))
        : (serviceMatch != null
            ? serviceMatch.group(1)!.trim()
            : (upper.contains('ZINGBUS')
                ? 'Zingbus'
                : upper.contains('INTRCITY')
                    ? 'IntrCity SmartBus'
                    : upper.contains('NUEGO')
                        ? 'NueGo'
                        : upper.contains('HRTC')
                            ? 'HRTC'
                            : upper.contains('KSRTC')
                                ? 'KSRTC'
                                : upper.contains('GSRTC')
                                    ? 'GSRTC'
                                    : upper.contains('MSRTC') || upper.contains('SHIVNERI')
                                        ? 'MSRTC'
                                        : upper.contains('VRL')
                                            ? 'VRL Travels'
                                            : upper.contains('REDBUS')
                                                ? 'RedBus'
                                                : (parts.length >= 7 ? parts.last : type.label)));

    final originCode = routeMatch != null
        ? routeMatch.group(1)!
        : (fromLineMatch != null
            ? _codeForCityOrToken(fromLineMatch.group(1)!, 'QR')
            : (parenCodes.length >= 2
                ? parenCodes[0]
                : (parts.length >= 3 ? _codeForCityOrToken(parts[1], 'QR') : 'QR')));
    final destCode = routeMatch != null
        ? routeMatch.group(2)!
        : (toLineMatch != null
            ? _codeForCityOrToken(toLineMatch.group(1)!, 'DST')
            : (parenCodes.length >= 2
                ? parenCodes[1]
                : (parts.length >= 3
                    ? _codeForCityOrToken(parts[2], 'DST')
                    : (defaultCity.length >= 3 ? defaultCity.substring(0, 3).toUpperCase() : 'DST'))));
    final originCity = cityForCode(originCode, fallback: fromLineMatch?.group(1)?.trim() ?? (parts.length >= 3 ? parts[1] : 'Scanned QR'));
    final destCity = cityForCode(destCode, fallback: toLineMatch?.group(1)?.trim() ?? (parts.length >= 3 ? parts[2] : defaultCity));

    final firstLine = raw.split('\n').first.trim();
    final isOpaqueCode = !raw.contains(' ') && raw.length >= 12 && pnrMatch == null && routeMatch == null && parts.isEmpty;

    final title = flightMatch != null
        ? '$provider ${flightMatch.group(1)!.toUpperCase()}-${flightMatch.group(2)}'
        : (type == BookingType.bus && originCity != 'Scanned QR')
            ? '$provider · $originCity → $destCity'
            : isOpaqueCode
                ? '${type.label} QR Ticket'
                : (firstLine.length > 36 ? '${firstLine.substring(0, 36)}...' : firstLine);
    final pnr = pnrMatch?.group(1)?.toUpperCase() ??
        (flightMatch != null
            ? '${flightMatch.group(1)!.toUpperCase()}${flightMatch.group(2)}'
            : (parts.isNotEmpty && parts.first.length <= 18
                ? parts.first.toUpperCase()
                : (raw.length <= 16 ? raw.toUpperCase() : 'QR-${raw.hashCode.abs().toString().substring(0, 6)}')));

    final detectedDate = extractTravelDate(raw, referenceNow: now);

    final base = TripBooking(
      id: 'bk-scan-${now.millisecondsSinceEpoch}',
      type: type,
      title: title,
      provider: provider,
      pnrOrRef: pnr,
      status: 'QR Scanned',
      dateLabel: detectedDate != null ? formatDateShort(detectedDate) : 'Scanned QR',
      departureTime: timeMatch?.group(1)?.toUpperCase() ?? 'Scheduled',
      arrivalTime: destCity,
      durationLabel: type.label,
      originCode: originCode,
      originCity: originCity,
      destCode: destCode,
      destCity: destCity,
      seatOrRoom: seatMatch != null ? 'Seat ${seatMatch.group(1)!.toUpperCase()}' : 'QR Attached',
      gateOrTerminal: '$originCity Hub',
      locationQuery: '$destCity ${type == BookingType.flight ? 'Airport' : (type == BookingType.train ? 'Railway Station' : 'Bus Stand')}',
      priceInr: double.tryParse(fareMatch?.group(1)?.replaceAll(',', '') ?? '') ?? 0,
      notes: isOpaqueCode
          ? 'Encoded ticket QR saved (${raw.length} chars). Tap Edit Details to add route/seat if needed.'
          : 'Imported from ticket scanner / SMS payload.',
      isUserAdded: true,
      rawQrData: raw,
      passengerName: paxMatch != null ? _formatPassengerName(paxMatch.group(1)!) : null,
      verificationSource: 'QR / Text Import',
    );

    return _applyExpiryMetadata(
      base,
      explicitDate: detectedDate,
      referenceNow: now,
    );
  }

  /// Optional backend live lookup (uses AviationStack / RapidAPI IRCTC if configured on backend,
  /// otherwise returns cleanly so the app works 100% free without API keys).
  static Future<TicketLookupResult> lookupTicketByNumber({
    required BookingType type,
    required String numberOrPnr,
    String? backendBaseUrl,
    String defaultCity = 'Goa',
    http.Client? client,
  }) async {
    final cleaned = numberOrPnr.trim().toUpperCase();
    if (cleaned.isEmpty) {
      return const TicketLookupResult(
        liveFetched: false,
        message: 'Enter a valid PNR, Flight No., or Ticket Number.',
      );
    }

    if (backendBaseUrl != null && backendBaseUrl.trim().isNotEmpty) {
      final activeClient = client ?? http.Client();
      final shouldClose = client == null;
      try {
        final uri = Uri.parse('${backendBaseUrl.replaceAll(RegExp(r'/+$'), '')}/api/tickets/lookup');
        final res = await activeClient
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'type': type.name,
                'number': cleaned,
              }),
            )
            .timeout(const Duration(seconds: 6));

        if (res.statusCode >= 200 && res.statusCode < 300) {
          final json = jsonDecode(res.body) as Map<String, dynamic>;
          if (json['found'] == true && json['ticket'] is Map<String, dynamic>) {
            final t = json['ticket'] as Map<String, dynamic>;
            final base = TripBooking(
              id: 'bk-live-${DateTime.now().millisecondsSinceEpoch}',
              type: type,
              title: (t['title'] ?? cleaned).toString(),
              provider: (t['provider'] ?? type.label).toString(),
              pnrOrRef: (t['pnr'] ?? cleaned).toString(),
              status: (t['status'] ?? 'Confirmed').toString(),
              dateLabel: (t['date_label'] ?? 'Live Status').toString(),
              departureTime: (t['departure_time'] ?? 'Scheduled').toString(),
              arrivalTime: (t['arrival_time'] ?? 'On Arrival').toString(),
              durationLabel: (t['duration'] ?? type.label).toString(),
              originCode: (t['origin_code'] ?? 'ORG').toString(),
              originCity: (t['origin_city'] ?? 'Origin').toString(),
              destCode: (t['dest_code'] ?? 'DST').toString(),
              destCity: (t['dest_city'] ?? defaultCity).toString(),
              seatOrRoom: (t['seat_or_coach'] ?? 'Confirmed').toString(),
              gateOrTerminal: (t['gate_or_terminal'] ?? 'Live API').toString(),
              locationQuery: '${t['dest_city'] ?? defaultCity}',
              priceInr: (t['price_inr'] as num?)?.toDouble() ?? 0,
              notes: (t['notes'] ?? 'Fetched via live backend API.').toString(),
              isUserAdded: true,
              rawQrData: cleaned,
              passengerName: t['passenger_name']?.toString(),
              verificationSource: (t['source'] ?? 'Live Backend API').toString(),
            );
            final withExpiry = _applyExpiryMetadata(base);
            return TicketLookupResult(
              liveFetched: true,
              apiConfigured: true,
              message: withExpiry.isExpired
                  ? 'Loaded old ticket (${withExpiry.expiryLabel})'
                  : 'Live ${type.label} ticket loaded!',
              booking: withExpiry,
            );
          }
          return TicketLookupResult(
            liveFetched: false,
            apiConfigured: json['api_configured'] == true,
            message: (json['message'] ?? 'Live API key not set — complete details below or scan QR.').toString(),
          );
        }
      } catch (_) {
        // Fallback gracefully to offline/manual vault mode
      } finally {
        if (shouldClose) activeClient.close();
      }
    }

    return const TicketLookupResult(
      liveFetched: false,
      apiConfigured: false,
      message: 'Saved to local Ticket Vault (scan QR/SMS for instant auto-fill).',
    );
  }
}
