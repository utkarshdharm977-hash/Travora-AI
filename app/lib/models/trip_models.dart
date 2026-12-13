import 'dart:typed_data';

enum UserRole {
  organizer('Organizer'),
  member('Member'),
  guest('Guest');

  const UserRole(this.label);
  final String label;
}

enum ActivityCategory {
  beach('Beach'),
  adventure('Adventure'),
  indoor('Indoor'),
  food('Food'),
  heritage('Heritage'),
  picnic('Picnic');

  const ActivityCategory(this.label);
  final String label;
}

class ItineraryActivity {
  const ItineraryActivity({
    required this.id,
    required this.day,
    required this.timeSlot,
    required this.title,
    required this.location,
    required this.category,
    required this.isOutdoor,
    required this.estimatedCost,
    required this.safetyScore,
    required this.insiderTip,
    this.isSwappedForWeather = false,
    this.originalTitle,
  });

  final String id;
  final int day;
  final String timeSlot;
  final String title;
  final String location;
  final ActivityCategory category;
  final bool isOutdoor;
  final double estimatedCost;
  final int safetyScore;
  final String insiderTip;
  final bool isSwappedForWeather;
  final String? originalTitle;

  ItineraryActivity copyWith({
    String? title,
    String? location,
    ActivityCategory? category,
    bool? isOutdoor,
    double? estimatedCost,
    int? safetyScore,
    String? insiderTip,
    bool? isSwappedForWeather,
    String? originalTitle,
  }) {
    return ItineraryActivity(
      id: id,
      day: day,
      timeSlot: timeSlot,
      title: title ?? this.title,
      location: location ?? this.location,
      category: category ?? this.category,
      isOutdoor: isOutdoor ?? this.isOutdoor,
      estimatedCost: estimatedCost ?? this.estimatedCost,
      safetyScore: safetyScore ?? this.safetyScore,
      insiderTip: insiderTip ?? this.insiderTip,
      isSwappedForWeather: isSwappedForWeather ?? this.isSwappedForWeather,
      originalTitle: originalTitle ?? this.originalTitle,
    );
  }
}

class TripExpense {
  const TripExpense({
    required this.id,
    required this.title,
    required this.paidBy,
    required this.amount,
    required this.splitAmong,
    required this.category,
    required this.timestampLabel,
    this.customShares,
    this.isSettlement = false,
    this.place = '',
    this.isPoolDeposit = false,
    this.paidFromPool = false,
    this.verifiedBy = const [],
    this.receiptNote = '',
    this.receiptBytes,
  });

  final String id;
  final String title;
  final String paidBy;
  final double amount;
  final List<String> splitAmong;
  final String category;
  final String timestampLabel;
  final Map<String, double>? customShares;
  final bool isSettlement;
  final String place;
  final bool isPoolDeposit;
  final bool paidFromPool;
  final List<String> verifiedBy;
  final String receiptNote;
  final Uint8List? receiptBytes;

  TripExpense copyWith({
    String? title,
    String? paidBy,
    double? amount,
    List<String>? splitAmong,
    String? category,
    String? timestampLabel,
    Map<String, double>? customShares,
    bool? isSettlement,
    String? place,
    bool? isPoolDeposit,
    bool? paidFromPool,
    List<String>? verifiedBy,
    String? receiptNote,
    Uint8List? receiptBytes,
  }) {
    return TripExpense(
      id: id,
      title: title ?? this.title,
      paidBy: paidBy ?? this.paidBy,
      amount: amount ?? this.amount,
      splitAmong: splitAmong ?? this.splitAmong,
      category: category ?? this.category,
      timestampLabel: timestampLabel ?? this.timestampLabel,
      customShares: customShares ?? this.customShares,
      isSettlement: isSettlement ?? this.isSettlement,
      place: place ?? this.place,
      isPoolDeposit: isPoolDeposit ?? this.isPoolDeposit,
      paidFromPool: paidFromPool ?? this.paidFromPool,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      receiptNote: receiptNote ?? this.receiptNote,
      receiptBytes: receiptBytes ?? this.receiptBytes,
    );
  }
}

class SettlementTransfer {
  const SettlementTransfer({
    required this.from,
    required this.to,
    required this.amount,
  });

  final String from;
  final String to;
  final double amount;

  String get defaultVpa {
    final slug = to.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '${slug.isEmpty ? 'traveler' : slug}@okaxis';
  }

  String upiDeepLinkWithVpa([String? customVpa]) {
    final vpa = (customVpa != null && customVpa.contains('@'))
        ? customVpa.trim()
        : defaultVpa;
    final encodedName = Uri.encodeComponent(to);
    final encodedNote = Uri.encodeComponent('Travora Settlement from $from');
    return 'upi://pay?pa=$vpa&pn=$encodedName&am=${amount.toStringAsFixed(0)}&cu=INR&tn=$encodedNote';
  }

  String get upiDeepLink => upiDeepLinkWithVpa();
}

class InsiderGuide {
  const InsiderGuide({
    required this.id,
    required this.destination,
    required this.title,
    required this.type, // 'SCAM_ALERT' | 'HIDDEN_GEM' | 'PERMIT_RULE'
    required this.summary,
    required this.actionAdvice,
    required this.sourceRef,
    required this.tags,
  });

  final String id;
  final String destination;
  final String title;
  final String type;
  final String summary;
  final String actionAdvice;
  final String sourceRef;
  final List<String> tags;
}

class PackingItem {
  const PackingItem({
    required this.id,
    required this.name,
    required this.category,
    required this.checked,
    this.weatherTriggered = false,
  });

  final String id;
  final String name;
  final String category;
  final bool checked;
  final bool weatherTriggered;

  PackingItem copyWith({bool? checked}) {
    return PackingItem(
      id: id,
      name: name,
      category: category,
      checked: checked ?? this.checked,
      weatherTriggered: weatherTriggered,
    );
  }
}

class TripPlan {
  const TripPlan({
    required this.id,
    required this.destination,
    required this.vibe,
    required this.days,
    required this.totalBudget,
    required this.members,
    required this.weatherStatus,
    required this.weatherRiskScore,
    required this.isDisruptionActive,
    required this.activities,
    this.distanceKm = 142,
    this.temperatureC = 26,
    this.airportCode = 'IXC',
    this.stayName = 'Heritage Boutique Stay',
    this.flightDuration = '1h 55m',
  });

  final String id;
  final String destination;
  final String vibe;
  final int days;
  final double totalBudget;
  final List<String> members;
  final String weatherStatus;
  final int weatherRiskScore;
  final bool isDisruptionActive;
  final List<ItineraryActivity> activities;
  final int distanceKm;
  final int temperatureC;
  final String airportCode;
  final String stayName;
  final String flightDuration;

  TripPlan copyWith({
    String? destination,
    String? vibe,
    int? days,
    double? totalBudget,
    List<String>? members,
    String? weatherStatus,
    int? weatherRiskScore,
    bool? isDisruptionActive,
    List<ItineraryActivity>? activities,
    int? distanceKm,
    int? temperatureC,
    String? airportCode,
    String? stayName,
    String? flightDuration,
  }) {
    return TripPlan(
      id: id,
      destination: destination ?? this.destination,
      vibe: vibe ?? this.vibe,
      days: days ?? this.days,
      totalBudget: totalBudget ?? this.totalBudget,
      members: members ?? this.members,
      weatherStatus: weatherStatus ?? this.weatherStatus,
      weatherRiskScore: weatherRiskScore ?? this.weatherRiskScore,
      isDisruptionActive: isDisruptionActive ?? this.isDisruptionActive,
      activities: activities ?? this.activities,
      distanceKm: distanceKm ?? this.distanceKm,
      temperatureC: temperatureC ?? this.temperatureC,
      airportCode: airportCode ?? this.airportCode,
      stayName: stayName ?? this.stayName,
      flightDuration: flightDuration ?? this.flightDuration,
    );
  }
}

class AppUser {
  const AppUser({
    required this.name,
    required this.whatsappPhone,
    this.email = '',
    this.role = UserRole.organizer,
    this.whatsappAlertsEnabled = true,
    this.avatarBytes,
    this.homeCity = '',
    this.travelStyle = 'Coastal & Adventure',
    this.bio = '',
    this.emergencyContactName = '',
    this.emergencyContactPhone = '',
    this.travelTags = const ['AI Planner', 'Budget Smart'],
    this.stormShieldAlerts = true,
    this.scamRadarAlerts = true,
    this.isFreshRegistration = false,
  });

  final String name;
  final String whatsappPhone;
  final String email;
  final UserRole role;
  final bool whatsappAlertsEnabled;
  final Uint8List? avatarBytes;
  final String homeCity;
  final String travelStyle;
  final String bio;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final List<String> travelTags;
  final bool stormShieldAlerts;
  final bool scamRadarAlerts;
  final bool isFreshRegistration;

  String get id {
    if (email.trim().isNotEmpty) return email.trim().toLowerCase();
    if (whatsappPhone.trim().isNotEmpty) return whatsappPhone.trim();
    final slug = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return slug.isEmpty ? 'traveler' : slug;
  }

  String get upiHandle {
    final slug = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '${slug.isEmpty ? 'traveler' : slug}@okaxis';
  }

  String get formattedPhone {
    if (whatsappPhone.length == 12 && whatsappPhone.startsWith('91')) {
      return '+91 ${whatsappPhone.substring(2, 7)} ${whatsappPhone.substring(7)}';
    }
    return whatsappPhone.isEmpty ? 'Not set' : '+$whatsappPhone';
  }

  int get profileCompletionScore {
    var score = 30;
    if (name.trim().isNotEmpty) score += 10;
    if (whatsappPhone.isNotEmpty) score += 10;
    if (email.trim().isNotEmpty) score += 10;
    if (avatarBytes != null) score += 15;
    if (homeCity.trim().isNotEmpty) score += 10;
    if (emergencyContactPhone.trim().isNotEmpty) score += 10;
    if (whatsappAlertsEnabled) score += 5;
    return score.clamp(0, 100);
  }

  AppUser copyWith({
    String? name,
    String? whatsappPhone,
    String? email,
    UserRole? role,
    bool? whatsappAlertsEnabled,
    Uint8List? avatarBytes,
    bool clearAvatar = false,
    String? homeCity,
    String? travelStyle,
    String? bio,
    String? emergencyContactName,
    String? emergencyContactPhone,
    List<String>? travelTags,
    bool? stormShieldAlerts,
    bool? scamRadarAlerts,
    bool? isFreshRegistration,
  }) {
    return AppUser(
      name: name ?? this.name,
      whatsappPhone: whatsappPhone ?? this.whatsappPhone,
      email: email ?? this.email,
      role: role ?? this.role,
      whatsappAlertsEnabled: whatsappAlertsEnabled ?? this.whatsappAlertsEnabled,
      avatarBytes: clearAvatar ? null : (avatarBytes ?? this.avatarBytes),
      homeCity: homeCity ?? this.homeCity,
      travelStyle: travelStyle ?? this.travelStyle,
      bio: bio ?? this.bio,
      emergencyContactName: emergencyContactName ?? this.emergencyContactName,
      emergencyContactPhone: emergencyContactPhone ?? this.emergencyContactPhone,
      travelTags: travelTags ?? this.travelTags,
      stormShieldAlerts: stormShieldAlerts ?? this.stormShieldAlerts,
      scamRadarAlerts: scamRadarAlerts ?? this.scamRadarAlerts,
      isFreshRegistration: isFreshRegistration ?? this.isFreshRegistration,
    );
  }

  static String normalizePhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0') && digits.length == 11) {
      digits = digits.substring(1);
    }
    if (digits.length == 10) {
      return '91$digits';
    }
    return digits;
  }

  static bool isValidWhatsAppPhone(String raw) {
    final digits = normalizePhone(raw);
    return digits.length >= 11 && digits.length <= 15;
  }

  factory AppUser.demoDefault() => const AppUser(
        name: 'Utkarsh',
        whatsappPhone: '918087412366',
        email: 'utkarsh@travora.ai',
        role: UserRole.organizer,
        whatsappAlertsEnabled: true,
        homeCity: 'Mumbai, IN',
        travelStyle: 'Coastal & Adventure',
        bio: 'Curating smart group escapes with AI & UPI split.',
        travelTags: ['AI Planner', 'Budget Smart', 'Hidden Gems'],
      );
}

enum BookingType {
  flight('Flight'),
  train('Train'),
  bus('Bus'),
  stay('Stay'),
  transfer('Transfer'),
  pass('Pass');

  const BookingType(this.label);
  final String label;

  bool get isTransit => this == flight || this == train || this == bus;
}

class TripBooking {
  const TripBooking({
    required this.id,
    required this.type,
    required this.title,
    required this.provider,
    required this.pnrOrRef,
    required this.status,
    required this.dateLabel,
    required this.departureTime,
    required this.arrivalTime,
    required this.durationLabel,
    required this.originCode,
    required this.originCity,
    required this.destCode,
    required this.destCity,
    required this.seatOrRoom,
    required this.gateOrTerminal,
    required this.locationQuery,
    required this.priceInr,
    required this.notes,
    this.isUserAdded = false,
    this.rawQrData,
    this.passengerName,
    this.verificationSource,
    this.travelDate,
    this.isExpired = false,
    this.expiryLabel,
  });

  final String id;
  final BookingType type;
  final String title;
  final String provider;
  final String pnrOrRef;
  final String status;
  final String dateLabel;
  final String departureTime;
  final String arrivalTime;
  final String durationLabel;
  final String originCode;
  final String originCity;
  final String destCode;
  final String destCity;
  final String seatOrRoom;
  final String gateOrTerminal;
  final String locationQuery;
  final double priceInr;
  final String notes;
  final bool isUserAdded;
  final String? rawQrData;
  final String? passengerName;
  final String? verificationSource;
  final DateTime? travelDate;
  final bool isExpired;
  final String? expiryLabel;

  TripBooking copyWith({
    BookingType? type,
    String? title,
    String? provider,
    String? pnrOrRef,
    String? status,
    String? dateLabel,
    String? departureTime,
    String? arrivalTime,
    String? durationLabel,
    String? originCode,
    String? originCity,
    String? destCode,
    String? destCity,
    String? seatOrRoom,
    String? gateOrTerminal,
    String? locationQuery,
    double? priceInr,
    String? notes,
    bool? isUserAdded,
    String? rawQrData,
    String? passengerName,
    String? verificationSource,
    DateTime? travelDate,
    bool? isExpired,
    String? expiryLabel,
  }) {
    return TripBooking(
      id: id,
      type: type ?? this.type,
      title: title ?? this.title,
      provider: provider ?? this.provider,
      pnrOrRef: pnrOrRef ?? this.pnrOrRef,
      status: status ?? this.status,
      dateLabel: dateLabel ?? this.dateLabel,
      departureTime: departureTime ?? this.departureTime,
      arrivalTime: arrivalTime ?? this.arrivalTime,
      durationLabel: durationLabel ?? this.durationLabel,
      originCode: originCode ?? this.originCode,
      originCity: originCity ?? this.originCity,
      destCode: destCode ?? this.destCode,
      destCity: destCity ?? this.destCity,
      seatOrRoom: seatOrRoom ?? this.seatOrRoom,
      gateOrTerminal: gateOrTerminal ?? this.gateOrTerminal,
      locationQuery: locationQuery ?? this.locationQuery,
      priceInr: priceInr ?? this.priceInr,
      notes: notes ?? this.notes,
      isUserAdded: isUserAdded ?? this.isUserAdded,
      rawQrData: rawQrData ?? this.rawQrData,
      passengerName: passengerName ?? this.passengerName,
      verificationSource: verificationSource ?? this.verificationSource,
      travelDate: travelDate ?? this.travelDate,
      isExpired: isExpired ?? this.isExpired,
      expiryLabel: expiryLabel ?? this.expiryLabel,
    );
  }
}
