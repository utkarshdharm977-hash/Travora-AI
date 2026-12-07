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
  });

  final String id;
  final String title;
  final String paidBy;
  final double amount;
  final List<String> splitAmong;
  final String category;
  final String timestampLabel;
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

  String get upiDeepLink =>
      'upi://pay?pa=${to.toLowerCase()}@okaxis&pn=$to&am=${amount.toStringAsFixed(0)}&cu=INR&tn=Travora%20Settlement';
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
  });

  final String name;
  final String whatsappPhone;
  final String email;
  final UserRole role;
  final bool whatsappAlertsEnabled;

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

  AppUser copyWith({
    String? name,
    String? whatsappPhone,
    String? email,
    UserRole? role,
    bool? whatsappAlertsEnabled,
  }) {
    return AppUser(
      name: name ?? this.name,
      whatsappPhone: whatsappPhone ?? this.whatsappPhone,
      email: email ?? this.email,
      role: role ?? this.role,
      whatsappAlertsEnabled: whatsappAlertsEnabled ?? this.whatsappAlertsEnabled,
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
      );
}
