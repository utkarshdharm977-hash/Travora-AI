import 'package:tripcraft_ai/data/destination_catalog.dart';
import 'package:tripcraft_ai/models/trip_models.dart';

class TripPromptIntent {
  const TripPromptIntent({
    required this.destination,
    required this.days,
    required this.budget,
    required this.vibe,
  });

  final String destination;
  final int days;
  final double budget;
  final String vibe;
}

class TripSeedData {
  static const List<String> defaultMembers = ['Utkarsh', 'Rohan', 'Aman', 'Priya'];

  static const List<String> popularDestinations = [
    'Manali, Himachal',
    'Ujjain, Madhya Pradesh',
    'Jaipur, Rajasthan',
    'Kerala, India',
    'Ladakh, India',
    'Udaipur, Rajasthan',
    'Rishikesh, Uttarakhand',
    'Shimla, Himachal',
    'Varanasi, Uttar Pradesh',
    'Kashmir, India',
    'Coorg, Karnataka',
    'Ooty, Tamil Nadu',
    'Darjeeling, West Bengal',
    'Pune, Maharashtra',
    'Indore, Madhya Pradesh',
    'Goa, India',
  ];

  static const List<String> availableVibes = [
    'Coastal + Thrill',
    'Mountain Escape',
    'Heritage & Royal',
    'Spiritual & Peace',
    'Food & Culture',
    'Budget Backpack',
  ];

  static TripPlan createEmptyTrip({String memberName = 'Traveler'}) {
    final cleanMember = memberName.trim().isEmpty ? 'Traveler' : memberName.trim();
    return TripPlan(
      id: 'TRIP-USER-${DateTime.now().millisecondsSinceEpoch}',
      destination: '',
      vibe: '',
      days: 0,
      totalBudget: 0,
      members: [cleanMember],
      weatherStatus: 'No destination selected',
      weatherRiskScore: 0,
      isDisruptionActive: false,
      distanceKm: 0,
      temperatureC: 0,
      airportCode: '---',
      stayName: '',
      flightDuration: '',
      activities: const [],
    );
  }

  static TripPlan createInitialTrip() {
    final goa = DestinationCatalog.profiles['goa']!;
    return TripPlan(
      id: 'TRIP-GOA-2026',
      destination: goa.canonicalName,
      vibe: goa.defaultVibe,
      days: 4,
      totalBudget: 24000,
      members: defaultMembers,
      weatherStatus: goa.weatherStatus,
      weatherRiskScore: goa.riskScore,
      isDisruptionActive: false,
      distanceKm: goa.baseDistanceKm,
      temperatureC: goa.temperatureC,
      airportCode: goa.airportCode,
      stayName: goa.stayName,
      flightDuration: goa.flightDuration,
      activities: goa.spots.where((a) => a.day <= 4).take(6).toList(),
    );
  }

  static String _titleCase(String text) {
    return text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  static TripPromptIntent parseTripPrompt(String prompt, {String fallbackDestination = 'Manali, Himachal'}) {
    final raw = prompt.trim();
    final lower = raw.toLowerCase();

    final daysMatch = RegExp(r'(\d+)\s*(?:days?|d\b)').firstMatch(lower);
    final hasWeek = lower.contains('week');
    final days = daysMatch != null
        ? (int.tryParse(daysMatch.group(1)!) ?? 4).clamp(2, 7)
        : (hasWeek ? 7 : 4);

    double budget = 22000;
    final kMatch = RegExp(r'(\d+(?:\.\d+)?)\s*k\b').firstMatch(lower);
    final numBudgetMatch = RegExp(r'(?:under|budget|within|below|₹|rs\.?|inr)\s*([\d,]+)').firstMatch(lower);
    if (kMatch != null) {
      final base = double.tryParse(kMatch.group(1)!) ?? 22;
      budget = (base * 1000).clamp(5000, 150000);
    } else if (numBudgetMatch != null) {
      final cleaned = numBudgetMatch.group(1)!.replaceAll(',', '');
      budget = (double.tryParse(cleaned) ?? 22000).clamp(5000, 150000);
    }

    String vibe = 'AI Smart Plan';
    if (lower.contains('adventure') || lower.contains('trek') || lower.contains('thrill')) {
      vibe = 'Mountain Escape';
    } else if (lower.contains('beach') || lower.contains('coast') || lower.contains('island')) {
      vibe = 'Coastal + Thrill';
    } else if (lower.contains('heritage') || lower.contains('fort') || lower.contains('royal') || lower.contains('palace')) {
      vibe = 'Heritage & Royal';
    } else if (lower.contains('spiritual') || lower.contains('temple') || lower.contains('peace') || lower.contains('yoga') || lower.contains('jyotirlinga')) {
      vibe = 'Spiritual & Peace';
    } else if (lower.contains('food') || lower.contains('cafe') || lower.contains('culture')) {
      vibe = 'Food & Culture';
    } else if (lower.contains('budget') || lower.contains('backpack') || lower.contains('cheap')) {
      vibe = 'Budget Backpack';
    }

    const extraCities = [
      'spiti valley',
      'mount abu',
      'bangalore',
      'bengaluru',
      'hyderabad',
      'gangtok',
      'sikkim',
      'mussoorie',
      'kodaikanal',
      'gokarna',
      'varkala',
      'lonavala',
      'mahabaleshwar',
      'mysore',
      'bali',
      'dubai',
      'thailand',
      'bangkok',
      'vietnam',
      'singapore',
      'paris',
      'tokyo',
    ];

    final matched = DestinationCatalog.matchProfile(raw);
    String destination = '';
    if (matched != null) {
      destination = matched.canonicalName;
    } else {
      for (final city in extraCities) {
        if (lower.contains(city)) {
          destination = _titleCase(city);
          break;
        }
      }
    }

    if (destination.isEmpty) {
      var cleaned = lower
          .replaceAll(RegExp(r'\b\d+\s*(?:days?|d|nights?|n)\b'), ' ')
          .replaceAll(RegExp(r'(?:under|below|within|budget|around|rs\.?|inr|₹)\s*[\d,]+k?'), ' ')
          .replaceAll(RegExp(r'\b\d+(?:\.\d+)?k\b'), ' ')
          .replaceAll(
            RegExp(
              r'\b(?:plan|make|create|build|craft|give|me|a|an|the|trip|itinerary|tour|journey|vacation|holiday|to|for|in|at|with|friends|family|solo|couple|adventure|heritage|coastal|beach|spiritual|budget|relaxing|relaxed|chilled|weekend|week|please|bhai)\b',
            ),
            ' ',
          )
          .replaceAll(RegExp(r'[^a-zA-Z\s,]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (cleaned.isNotEmpty) {
        destination = _titleCase(cleaned);
      } else {
        destination = fallbackDestination;
      }
    }

    return TripPromptIntent(
      destination: destination,
      days: days,
      budget: budget,
      vibe: vibe,
    );
  }

  static String _airportCodeFor(String destination) {
    final profile = DestinationCatalog.matchProfile(destination);
    if (profile != null) return profile.airportCode;
    final l = destination.toLowerCase();
    const map = {
      'kolkata': 'CCU',
      'chennai': 'MAA',
      'bangalore': 'BLR',
      'bengaluru': 'BLR',
      'hyderabad': 'HYD',
      'gangtok': 'IXB',
      'sikkim': 'IXB',
      'kodaikanal': 'IXM',
      'mysore': 'MYQ',
      'bali': 'DPS',
      'dubai': 'DXB',
      'bangkok': 'BKK',
      'singapore': 'SIN',
      'paris': 'CDG',
      'tokyo': 'HND',
    };
    for (final e in map.entries) {
      if (l.contains(e.key)) return e.value;
    }
    final letters = destination.split(',').first.replaceAll(RegExp(r'[^a-zA-Z]'), '').toUpperCase();
    if (letters.length >= 3) return letters.substring(0, 3);
    return letters.padRight(3, 'X');
  }

  static bool _isMountainLike(String destination, String vibe) {
    final l = '$destination $vibe'.toLowerCase();
    return l.contains('manali') ||
        l.contains('ladakh') ||
        l.contains('shimla') ||
        l.contains('kashmir') ||
        l.contains('coorg') ||
        l.contains('ooty') ||
        l.contains('darjeeling') ||
        l.contains('spiti') ||
        l.contains('gangtok') ||
        l.contains('sikkim') ||
        l.contains('nainital') ||
        l.contains('mussoorie') ||
        l.contains('munnar') ||
        l.contains('mountain') ||
        l.contains('rishikesh');
  }

  static bool _isCoastalLike(String destination, String vibe) {
    final l = '$destination $vibe'.toLowerCase();
    return l.contains('goa') ||
        l.contains('kerala') ||
        l.contains('andaman') ||
        l.contains('pondicherry') ||
        l.contains('gokarna') ||
        l.contains('varkala') ||
        l.contains('mumbai') ||
        l.contains('bali') ||
        l.contains('coastal') ||
        l.contains('beach');
  }

  static String imageForDestination(String destination, {ActivityCategory? category}) {
    final l = destination.toLowerCase();
    if (l.contains('ujjain') || l.contains('mahakal')) return 'assets/images/dest_ujjain.jpg';
    if (l.contains('kerala') || l.contains('alleppey') || l.contains('munnar') || l.contains('kochi')) {
      return 'assets/images/dest_kerala.jpg';
    }
    if (l.contains('ladakh') || l.contains('leh') || l.contains('pangong') || l.contains('spiti')) {
      return 'assets/images/dest_ladakh.jpg';
    }
    if (l.contains('udaipur') || l.contains('pichola')) return 'assets/images/dest_udaipur.jpg';
    if (l.contains('rishikesh') || l.contains('haridwar')) return 'assets/images/dest_rishikesh.jpg';
    if (l.contains('varanasi') || l.contains('banaras') || l.contains('kashi')) {
      return 'assets/images/dest_varanasi.jpg';
    }
    if (l.contains('kashmir') || l.contains('srinagar') || l.contains('gulmarg')) {
      return 'assets/images/dest_kashmir.jpg';
    }
    if (l.contains('shimla') || l.contains('nainital') || l.contains('mussoorie') || l.contains('darjeeling') || l.contains('ooty')) {
      return 'assets/images/dest_shimla.jpg';
    }
    if (l.contains('agra') || l.contains('taj')) return 'assets/images/dest_agra.jpg';
    if (l.contains('delhi')) return 'assets/images/dest_delhi.jpg';
    if (l.contains('mumbai')) return 'assets/images/dest_mumbai.jpg';
    if (l.contains('amritsar')) return 'assets/images/dest_amritsar.jpg';
    if (l.contains('manali') || l.contains('coorg') || l.contains('gangtok')) {
      return 'assets/images/dest_manali.jpg';
    }
    if (l.contains('jaipur') ||
        l.contains('jodhpur') ||
        l.contains('jaisalmer') ||
        l.contains('hampi') ||
        l.contains('indore') ||
        l.contains('bhopal') ||
        l.contains('pune')) {
      return 'assets/images/dest_jaipur.jpg';
    }
    if (l.contains('goa') || l.contains('andaman') || l.contains('pondicherry') || l.contains('gokarna')) {
      return 'assets/images/dest_goa.jpg';
    }
    return category == ActivityCategory.adventure || category == ActivityCategory.picnic
        ? 'assets/images/dest_manali.jpg'
        : 'assets/images/hero_journey.jpg';
  }

  /// Returns all curated real activities & picnic spots for any destination
  /// (used by the attractive "+ Add Activity" Spot Picker as well as itinerary generation).
  static List<ItineraryActivity> recommendedSpotsForDestination(String destination) {
    final cleanDest = destination.trim().isEmpty ? 'Manali, Himachal' : destination.trim();
    final profile = DestinationCatalog.matchProfile(cleanDest);
    if (profile != null) {
      return profile.spots;
    }

    final city = cleanDest.split(',').first.trim();
    final mountain = _isMountainLike(cleanDest, '');
    final coastal = _isCoastalLike(cleanDest, '');
    return [
      ItineraryActivity(
        id: 'rec-$city-1',
        day: 1,
        timeSlot: '09:00 AM',
        title: '$city Old Town & Main Temple / Fort Walk',
        location: '$city Heritage Core',
        category: ActivityCategory.heritage,
        isOutdoor: true,
        estimatedCost: 200,
        safetyScore: 97,
        insiderTip: 'Start early before 10 AM; local heritage monuments usually charge ₹20–₹100 entry.',
      ),
      ItineraryActivity(
        id: 'rec-$city-2',
        day: 1,
        timeSlot: '04:30 PM',
        title: '$city Central Lake / Riverside Garden Picnic',
        location: '$city Lakefront Park',
        category: ActivityCategory.picnic,
        isOutdoor: true,
        estimatedCost: 150,
        safetyScore: 97,
        insiderTip: 'Shaded green lawns & sunset benches ideal for an affordable group picnic.',
      ),
      ItineraryActivity(
        id: 'rec-$city-3',
        day: 2,
        timeSlot: '09:30 AM',
        title: mountain
            ? '$city Valley Ridge Trek & Waterfall Spot'
            : coastal
                ? '$city Main Beach Walk & Water Sports'
                : '$city Hilltop Viewpoint & Nature Trail',
        location: '$city Scenic Ridge',
        category: ActivityCategory.adventure,
        isOutdoor: true,
        estimatedCost: coastal ? 900 : 350,
        safetyScore: 93,
        insiderTip: 'Confirm official union/tourism tariff board before booking rides or guides.',
      ),
      ItineraryActivity(
        id: 'rec-$city-4',
        day: 2,
        timeSlot: '04:00 PM',
        title: '$city Botanical Park & Dam Sunset Picnic',
        location: '$city Outskirts',
        category: ActivityCategory.picnic,
        isOutdoor: true,
        estimatedCost: 200,
        safetyScore: 96,
        insiderTip: 'Carry a picnic mat & light snacks; best golden-hour views between 4:30–6 PM.',
      ),
      ItineraryActivity(
        id: 'rec-$city-5',
        day: 3,
        timeSlot: '10:30 AM',
        title: '$city City Museum & Local Craft Gallery',
        location: '$city Cultural Hub',
        category: ActivityCategory.indoor,
        isOutdoor: false,
        estimatedCost: 150,
        safetyScore: 98,
        insiderTip: 'Great midday indoor stop with ₹20–₹100 museum pass & student discount.',
      ),
      ItineraryActivity(
        id: 'rec-$city-6',
        day: 3,
        timeSlot: '06:00 PM',
        title: '$city Famous Bazaar & Street Food Crawl',
        location: '$city Main Market',
        category: ActivityCategory.food,
        isOutdoor: true,
        estimatedCost: 400,
        safetyScore: 97,
        insiderTip: 'Pick busy family-run stalls with fresh batches & pay via verified UPI QR.',
      ),
      ItineraryActivity(
        id: 'rec-$city-7',
        day: 4,
        timeSlot: '09:00 AM',
        title: '$city Eco Sanctuary & Forest Picnic Lawn',
        location: '$city Green Belt',
        category: ActivityCategory.picnic,
        isOutdoor: true,
        estimatedCost: 250,
        safetyScore: 96,
        insiderTip: 'Quiet morning nature spot for cycling, birdwatching & picnic breakfast.',
      ),
      ItineraryActivity(
        id: 'rec-$city-8',
        day: 4,
        timeSlot: '04:30 PM',
        title: '$city Traditional Thali & Rooftop Sunset',
        location: '$city Old Quarter',
        category: ActivityCategory.food,
        isOutdoor: false,
        estimatedCost: 500,
        safetyScore: 98,
        insiderTip: 'Try regional specialities & sweets from century-old local kitchens.',
      ),
    ];
  }

  static TripPlan generatePresetTrip({
    required String destination,
    required int days,
    required double budget,
    required String vibe,
  }) {
    final cleanDest = destination.trim().isEmpty ? 'Manali, Himachal' : destination.trim();
    final city = cleanDest.split(',').first.trim();
    final profile = DestinationCatalog.matchProfile(cleanDest);
    final effectiveVibe = vibe.trim().isEmpty ? (profile?.defaultVibe ?? 'Curated AI Plan') : vibe;

    if (profile != null) {
      final activities = <ItineraryActivity>[
        ...profile.spots.where((a) => a.day <= days),
      ];

      final coveredDays = activities.map((a) => a.day).toSet();
      for (int d = 1; d <= days; d++) {
        if (!coveredDays.contains(d)) {
          activities.addAll(_buildDynamicDayActivities(
            city: city,
            day: d,
            days: days,
            budget: budget,
            vibe: effectiveVibe,
          ));
        }
      }
      activities.sort((a, b) => a.day.compareTo(b.day));

      return TripPlan(
        id: 'TRIP-${profile.airportCode}-${DateTime.now().millisecond}',
        destination: profile.canonicalName,
        vibe: effectiveVibe,
        days: days,
        totalBudget: budget,
        members: defaultMembers,
        weatherStatus: profile.weatherStatus,
        weatherRiskScore: profile.riskScore,
        isDisruptionActive: false,
        distanceKm: (profile.baseDistanceKm * (days / 3.5)).round().clamp(45, 650),
        temperatureC: profile.temperatureC,
        airportCode: profile.airportCode,
        stayName: profile.stayName,
        flightDuration: profile.flightDuration,
        activities: activities,
      );
    }

    // Dynamic AI Generator for ANY custom destination entered by user
    final catalog = recommendedSpotsForDestination(cleanDest);
    final generatedActivities = <ItineraryActivity>[];
    for (int d = 1; d <= days; d++) {
      final matches = catalog.where((a) => a.day == d).toList();
      if (matches.isNotEmpty) {
        generatedActivities.addAll(matches);
      } else {
        generatedActivities.addAll(
          _buildDynamicDayActivities(
            city: city,
            day: d,
            days: days,
            budget: budget,
            vibe: effectiveVibe,
          ),
        );
      }
    }

    final mountain = _isMountainLike(cleanDest, effectiveVibe);
    final coastal = _isCoastalLike(cleanDest, effectiveVibe);
    final temp = mountain ? 14 : (coastal ? 29 : 25);
    final weatherText = mountain
        ? 'Crisp Mountain Air in $city · $temp°C'
        : coastal
            ? 'Sunny Coastal Breeze in $city · $temp°C'
            : 'Pleasant Skies in $city · $temp°C';

    return TripPlan(
      id: 'TRIP-${city.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '')}-${DateTime.now().millisecond}',
      destination: cleanDest,
      vibe: effectiveVibe,
      days: days,
      totalBudget: budget,
      members: defaultMembers,
      weatherStatus: weatherText,
      weatherRiskScore: mountain ? 20 : 14,
      isDisruptionActive: false,
      distanceKm: (days * 34 + 22),
      temperatureC: temp,
      airportCode: _airportCodeFor(cleanDest),
      stayName: '$city Central Boutique Stay',
      flightDuration: '1h 50m',
      activities: generatedActivities,
    );
  }

  static List<ItineraryActivity> _buildDynamicDayActivities({
    required String city,
    required int day,
    required int days,
    required double budget,
    required String vibe,
  }) {
    final mountain = _isMountainLike(city, vibe);
    final coastal = _isCoastalLike(city, vibe);
    final spiritual = vibe.toLowerCase().contains('spiritual');

    final amTitle = switch (day) {
      1 => mountain
          ? '$city Ridge Walk & Pine Viewpoint'
          : coastal
              ? '$city Shoreline Sunrise & Lighthouse Trail'
              : spiritual
                  ? '$city Morning Temple & Ghat Walk'
                  : '$city Old Town & Heritage Walk',
      2 => mountain
          ? '$city Valley Adventure & Waterfall Trek'
          : coastal
              ? '$city Bay Kayaking & Beach Tour'
              : '$city Scenic Viewpoint & Outdoor Trail',
      3 => '$city Botanical Park & Lakeside Picnic',
      4 => '$city Nature Reserve & Sunset Picnic Lawn',
      _ => day == days
          ? '$city Panorama Point & Souvenir Market'
          : '$city Dam / Riverside Picnic & Heritage Stop',
    };

    final pmTitle = switch (day) {
      1 => 'Authentic $city Street Food & Cafe Trail',
      2 => '$city City Museum & Cultural Walk',
      3 => '$city Artisan Bazaar & Evening Chaat',
      _ => '$city Regional Thali & Group Farewell',
    };

    return [
      ItineraryActivity(
        id: 'dyn-$day-am',
        day: day,
        timeSlot: '09:30 AM',
        title: amTitle,
        location: '$city Central',
        category: day == 3 || day == 4
            ? ActivityCategory.picnic
            : day == 2
                ? ActivityCategory.adventure
                : coastal
                    ? ActivityCategory.beach
                    : ActivityCategory.heritage,
        isOutdoor: true,
        estimatedCost: day == 3 || day == 4 ? 200 : 350,
        safetyScore: day == 2 ? 91 : 96,
        insiderTip: 'Check local transit rates & verified tips in $city RAG Guide before heading out.',
      ),
      ItineraryActivity(
        id: 'dyn-$day-pm',
        day: day,
        timeSlot: '04:00 PM',
        title: pmTitle,
        location: '$city Bazaar',
        category: ActivityCategory.food,
        isOutdoor: false,
        estimatedCost: 400,
        safetyScore: 97,
        insiderTip: 'Prefer verified family-run eateries & UPI QR receipts in $city.',
      ),
    ];
  }

  static List<PackingItem> packingForDestination(String destination) {
    final l = destination.toLowerCase();
    final base = List<PackingItem>.from(initialPackingList());
    if (_isMountainLike(l, '')) {
      base.insert(
        0,
        const PackingItem(
          id: 'pk-cold-1',
          name: 'Thermal Fleece Jacket + Wool Gloves',
          category: 'Mountain Gear',
          checked: false,
        ),
      );
      base.insert(
        1,
        const PackingItem(
          id: 'pk-cold-2',
          name: 'Grippy Trekking Shoes + Lip Balm',
          category: 'Mountain Gear',
          checked: false,
        ),
      );
    } else if (_isCoastalLike(l, '')) {
      base.insert(
        0,
        const PackingItem(
          id: 'pk-coast-1',
          name: 'Quick-Dry Swimwear + Waterproof Pouch',
          category: 'Coastal Gear',
          checked: false,
        ),
      );
    } else if (l.contains('varanasi') || l.contains('ujjain') || l.contains('rishikesh') || l.contains('jaipur') || l.contains('udaipur')) {
      base.insert(
        0,
        const PackingItem(
          id: 'pk-cult-1',
          name: 'Light Cotton Layer + Easy Slip-On Footwear',
          category: 'Cultural Gear',
          checked: false,
        ),
      );
    }
    return base;
  }

  static List<TripExpense> expensesForDestination(String destination, List<String> members) {
    final l = destination.toLowerCase();
    final city = destination.split(',').first.trim();
    if (l.contains('goa')) return initialExpenses();

    if (l.contains('manali') || l.contains('shimla') || l.contains('kashmir') || l.contains('ladakh')) {
      return [
        TripExpense(
          id: 'exp-$city-1',
          title: '$city Mountain Stay (3 Nights)',
          paidBy: members.first,
          amount: 5400,
          splitAmong: members,
          category: 'Stay',
          timestampLabel: 'Yesterday',
        ),
        TripExpense(
          id: 'exp-$city-2',
          title: 'Union Cab & Solang Pass',
          paidBy: members.length > 1 ? members[1] : members.first,
          amount: 2200,
          splitAmong: members,
          category: 'Transport',
          timestampLabel: '3 hrs ago',
        ),
        TripExpense(
          id: 'exp-$city-3',
          title: 'Old $city Cafe & Siddu Dinner',
          paidBy: members.last,
          amount: 1600,
          splitAmong: members,
          category: 'Food',
          timestampLabel: '1 hr ago',
        ),
      ];
    }

    return [
      TripExpense(
        id: 'exp-$city-1',
        title: '$city Heritage Stay Booking',
        paidBy: members.first,
        amount: 4800,
        splitAmong: members,
        category: 'Stay',
        timestampLabel: 'Yesterday',
      ),
      TripExpense(
        id: 'exp-$city-2',
        title: 'Local Auto & Sightseeing Cab',
        paidBy: members.length > 1 ? members[1] : members.first,
        amount: 1400,
        splitAmong: members,
        category: 'Transport',
        timestampLabel: '3 hrs ago',
      ),
      TripExpense(
        id: 'exp-$city-3',
        title: 'Authentic $city Group Thali',
        paidBy: members.last,
        amount: 1600,
        splitAmong: members,
        category: 'Food',
        timestampLabel: '1 hr ago',
      ),
    ];
  }

  static List<TripExpense> initialExpenses() {
    return const [
      TripExpense(
        id: 'exp-1',
        title: 'Airbnb Villa Booking (3 Nights)',
        paidBy: 'Utkarsh',
        amount: 7200,
        splitAmong: defaultMembers,
        category: 'Stay',
        timestampLabel: 'Yesterday',
      ),
      TripExpense(
        id: 'exp-2',
        title: '4 Scooters + Full Tank Petrol',
        paidBy: 'Rohan',
        amount: 2400,
        splitAmong: defaultMembers,
        category: 'Transport',
        timestampLabel: '3 hrs ago',
      ),
      TripExpense(
        id: 'exp-3',
        title: 'Thalassa Coastal Dinner',
        paidBy: 'Priya',
        amount: 3200,
        splitAmong: defaultMembers,
        category: 'Food',
        timestampLabel: '1 hr ago',
      ),
    ];
  }

  static List<InsiderGuide> insiderGuides() {
    return const [
      InsiderGuide(
        id: 'rag-1',
        destination: 'Goa',
        title: 'Scooter Rental Scratch & Deposit Scam',
        type: 'SCAM_ALERT',
        summary: 'Unverified beach-side vendors claim pre-existing scratches during return to withhold ₹2,000+ security deposit.',
        actionAdvice: 'Record a 360° walkaround video with timestamp + vendor face before handing over cash.',
        sourceRef: 'rag/goa_scam_shield.md · 96% match',
        tags: ['goa', 'scooter', 'scam', 'deposit', 'rental'],
      ),
      InsiderGuide(
        id: 'rag-2',
        destination: 'Goa',
        title: 'Fake Water-Sports Combo Voucher Trap',
        type: 'SCAM_ALERT',
        summary: 'Highway touts sell cheap ₹999 "all-in-one" passes that only include a 30-second boat ride at the beach.',
        actionAdvice: 'Pay only at Goa Tourism approved kiosks displaying official tariff board & GST bill.',
        sourceRef: 'rag/goa_water_safety.md · 93% match',
        tags: ['goa', 'baga', 'watersports', 'scam', 'ticket'],
      ),
      InsiderGuide(
        id: 'rag-3',
        destination: 'Manali',
        title: 'Rohtang / Atal Tunnel Permit & Black Ice Advisory',
        type: 'PERMIT_RULE',
        summary: 'Heavy snow or rain after 4 PM triggers sudden Lahaul valley fog and slippery road closures.',
        actionAdvice: 'Verify live Himachal Police & IMD advisory via OpenClaw before departing Old Manali.',
        sourceRef: 'rag/himachal_permits.md · 95% match',
        tags: ['manali', 'permit', 'snow', 'weather', 'road'],
      ),
      InsiderGuide(
        id: 'rag-4',
        destination: 'Ujjain',
        title: 'Mahakal Bhasma Aarti & Official Darshan Pass',
        type: 'PERMIT_RULE',
        summary: 'Touts outside Mahakal Lok sell fake VIP Bhasma Aarti entry slips at ₹1,500+.',
        actionAdvice: 'Book free/₹250 Shigra Darshan & Bhasma Aarti strictly on official shrimahakaleshwar.com portal.',
        sourceRef: 'rag/ujjain_mahakal.md · 98% match',
        tags: ['ujjain', 'mahakal', 'bhasma', 'temple', 'permit'],
      ),
      InsiderGuide(
        id: 'rag-5',
        destination: 'Ujjain',
        title: 'Shipra Boat Tariff & Kaliadeh Picnic Spot',
        type: 'HIDDEN_GEM',
        summary: 'Skip crowded Ram Ghat boat touts; Kaliadeh Palace river island offers clean lawns and calm Shipra streams.',
        actionAdvice: 'Carry your own water & picnic snacks to Kaliadeh Palace before 5 PM.',
        sourceRef: 'rag/ujjain_insider.md · 94% match',
        tags: ['ujjain', 'shipra', 'picnic', 'kaliadeh', 'hidden'],
      ),
      InsiderGuide(
        id: 'rag-6',
        destination: 'Jaipur',
        title: 'Student Composite Entry Pass Trick',
        type: 'HIDDEN_GEM',
        summary: 'College ID unlocks composite entry across Amber Fort, Hawa Mahal, Jantar Mantar & Albert Hall at huge discount.',
        actionAdvice: 'Carry original College ID card and buy ticket at Amer counter before 9:30 AM.',
        sourceRef: 'rag/jaipur_student_hacks.md · 94% match',
        tags: ['jaipur', 'student', 'ticket', 'budget', 'fort'],
      ),
      InsiderGuide(
        id: 'rag-7',
        destination: 'Ladakh',
        title: 'Inner Line Permit & Postpaid SIM Rule',
        type: 'PERMIT_RULE',
        summary: 'Prepaid mobile SIMs from outside J&K/Ladakh lose signal immediately at Leh airport; Pangong & Nubra require permit.',
        actionAdvice: 'Carry Airtel/BSNL postpaid SIM and download digital LAHDC permit PDF before leaving Leh.',
        sourceRef: 'rag/ladakh_permits.md · 97% match',
        tags: ['ladakh', 'leh', 'permit', 'sim', 'pangong'],
      ),
      InsiderGuide(
        id: 'rag-8',
        destination: 'Kerala',
        title: 'Houseboat & Shikara Tariff Verification',
        type: 'SCAM_ALERT',
        summary: 'Unofficial dock brokers quote inflated private houseboat prices and skip AC hours overnight.',
        actionAdvice: 'Verify DTPC Alleppey approved rate sheet & confirm AC operating hours on written receipt.',
        sourceRef: 'rag/kerala_backwaters.md · 94% match',
        tags: ['kerala', 'alleppey', 'houseboat', 'scam', 'ferry'],
      ),
      InsiderGuide(
        id: 'rag-9',
        destination: 'Rishikesh',
        title: 'Certified Ganga Rafting & Ashram Timings',
        type: 'HIDDEN_GEM',
        summary: 'Unlicensed roadside rafting stalls skip safety kayakers on Grade III+ rapids near Marine Drive.',
        actionAdvice: 'Book only Uttarakhand Tourism registered rafting operators with helmet & safety raft.',
        sourceRef: 'rag/rishikesh_safety.md · 93% match',
        tags: ['rishikesh', 'rafting', 'ganga', 'safety', 'spiritual'],
      ),
      InsiderGuide(
        id: 'rag-10',
        destination: 'Udaipur',
        title: 'Sunset Boat Queue & Heritage Ghat Eats',
        type: 'HIDDEN_GEM',
        summary: 'Private hotel jetty rides charge 3x the official government ferry rate at Lake Pichola.',
        actionAdvice: 'Board from Rameshwar Ghat municipal counter before 4:15 PM for sunset views.',
        sourceRef: 'rag/udaipur_insider.md · 92% match',
        tags: ['udaipur', 'lake', 'boat', 'budget', 'heritage'],
      ),
      InsiderGuide(
        id: 'rag-11',
        destination: 'Varanasi',
        title: 'Official Ghat Boat Rate & Temple Locker Rule',
        type: 'SCAM_ALERT',
        summary: 'Unregulated touts quote per-person rates that are 4x higher than Varanasi Nagar Nigam boat tariffs.',
        actionAdvice: 'Agree on total boat fare upfront at Assi Ghat & store phones/leather at official temple lockers.',
        sourceRef: 'rag/varanasi_ghats.md · 95% match',
        tags: ['varanasi', 'ghat', 'boat', 'temple', 'scam'],
      ),
      InsiderGuide(
        id: 'rag-12',
        destination: 'Kashmir',
        title: 'Official Gulmarg Gondola & Shikara Rate Board',
        type: 'SCAM_ALERT',
        summary: 'Private pony & sled brokers pressure tourists with fake "Phase 2 closed" claims near Gondola gate.',
        actionAdvice: 'Check live status at official JKCCC ticket counter & book Gondola Phase 1/2 online.',
        sourceRef: 'rag/kashmir_shield.md · 96% match',
        tags: ['kashmir', 'gulmarg', 'gondola', 'shikara', 'scam'],
      ),
      InsiderGuide(
        id: 'rag-13',
        destination: 'India',
        title: 'UPI Refund / Cashback QR & PIN Trap',
        type: 'SCAM_ALERT',
        summary: 'Fake hotel/cab support agents send a QR or UPI Collect request claiming you must enter PIN to receive a refund.',
        actionAdvice: 'NEVER enter UPI PIN or scan QR to receive money; call 1930 Cyber Fraud Helpline immediately.',
        sourceRef: 'rag/npci_upi_shield.md · 99% match',
        tags: ['upi', 'qr', 'refund', 'pin', 'advance', 'cyber', '1930'],
      ),
      InsiderGuide(
        id: 'rag-14',
        destination: 'India',
        title: 'Original Aadhaar / Passport Deposit Rule (UIDAI)',
        type: 'PERMIT_RULE',
        summary: 'Bike/scooter renters often demand original Aadhaar or Passport as security deposit, risking identity theft.',
        actionAdvice: 'Provide UIDAI Masked Aadhaar (last 4 digits) or watermarked DigiLocker copy + refundable UPI deposit with receipt.',
        sourceRef: 'rag/uidai_id_shield.md · 98% match',
        tags: ['aadhar', 'aadhaar', 'passport', 'id', 'scooter', 'deposit', 'rental'],
      ),
      InsiderGuide(
        id: 'rag-15',
        destination: 'Goa',
        title: 'GoaMiles App vs Unmetered Airport / Beach Cabs',
        type: 'HIDDEN_GEM',
        summary: 'Unmetered cabs outside Calangute, Baga & Mopa/Dabolim often quote 2x–3x standard per-km fares at night.',
        actionAdvice: 'Compare quote against GoaMiles official app or Prepaid Taxi counter before boarding.',
        sourceRef: 'rag/goa_transit_fares.md · 96% match',
        tags: ['goa', 'taxi', 'cab', 'goamiles', 'airport', 'calangute', 'overcharge'],
      ),
    ];
  }

  static List<PackingItem> initialPackingList() {
    return const [
      PackingItem(id: 'pk-1', name: 'College ID + Aadhaar / Driving License', category: 'Docs', checked: true),
      PackingItem(id: 'pk-2', name: '20,000mAh Power Bank + Type-C Cable', category: 'Tech', checked: true),
      PackingItem(id: 'pk-3', name: 'SPF 50 Sunscreen & Polarized Sunglasses', category: 'Essentials', checked: false),
      PackingItem(id: 'pk-4', name: 'First-Aid Kit + Motion Sickness Tabs', category: 'Essentials', checked: false),
      PackingItem(id: 'pk-5', name: 'Offline Maps Downloaded (Google Maps)', category: 'Tech', checked: false),
    ];
  }

  static ItineraryActivity swapToIndoorAlternative(ItineraryActivity outdoor, {String? destination}) {
    final profile = destination != null ? DestinationCatalog.matchProfile(destination) : null;
    if (profile != null) {
      return outdoor.copyWith(
        originalTitle: outdoor.title,
        title: profile.indoorFallbackTitle,
        location: profile.indoorFallbackLocation,
        category: ActivityCategory.indoor,
        isOutdoor: false,
        estimatedCost: 450,
        safetyScore: 98,
        insiderTip: 'Auto-swapped by RAG+MCP Disruption Shield for ${profile.canonicalName} weather alert.',
        isSwappedForWeather: true,
      );
    }

    if (outdoor.day == 2 && outdoor.title.contains('Parasailing')) {
      return outdoor.copyWith(
        originalTitle: outdoor.title,
        title: 'Fontainhas Art Walk & Indoor Heritage Cafe Hop',
        location: 'Panjim Latin Quarter',
        category: ActivityCategory.indoor,
        isOutdoor: false,
        estimatedCost: 450,
        safetyScore: 98,
        insiderTip: 'Auto-swapped by RAG+MCP Disruption Shield due to coastal storm alert.',
        isSwappedForWeather: true,
      );
    }

    return outdoor.copyWith(
      originalTitle: outdoor.title,
      title: 'Indoor Cultural Museum & Local Artisan Cafe (${outdoor.location})',
      location: outdoor.location,
      category: ActivityCategory.indoor,
      isOutdoor: false,
      estimatedCost: 350,
      safetyScore: 99,
      insiderTip: 'Indoor backup activated automatically via n8n + OpenClaw storm rule.',
      isSwappedForWeather: true,
    );
  }

  static List<TripBooking> bookingsForTrip(TripPlan trip) {
    final dest = trip.destination;
    final lower = dest.toLowerCase();
    final city = dest.split(',').first.trim();
    final travelers = trip.members.length;
    final rooms = (travelers / 2).ceil().clamp(1, 4);
    final nights = (trip.days - 1).clamp(1, 14);

    // Stay Recommendation / Voucher
    final stay = TripBooking(
      id: 'bk-stay-${trip.id}',
      type: BookingType.stay,
      title: trip.stayName,
      provider: lower.contains('goa') || lower.contains('udaipur') ? 'Airbnb Verified' : 'MakeMyTrip Stay',
      pnrOrRef: 'MMT-${849200 + city.length * 13}',
      status: 'Confirmed',
      dateLabel: '$nights Nights · $travelers Guests',
      departureTime: 'Check-in 01:00 PM',
      arrivalTime: 'Check-out 11:00 AM',
      durationLabel: '$nights Nights',
      originCode: trip.airportCode,
      originCity: city,
      destCode: trip.airportCode,
      destCity: city,
      seatOrRoom: '$rooms Deluxe ${rooms == 1 ? 'Room' : 'Rooms'} · Breakfast incl.',
      gateOrTerminal: 'Pay at Hotel / Prepaid',
      locationQuery: '${trip.stayName}, $dest',
      priceInr: (nights * rooms * 2400).toDouble(),
      notes: 'Free cancellation up to 24h prior. Carry valid Govt ID for all $travelers guests.',
    );

    // Local Mobility / Transfer
    final transfer = TripBooking(
      id: 'bk-transfer-${trip.id}',
      type: BookingType.transfer,
      title: lower.contains('goa')
          ? 'Airport Cab + 2x Activa 6G Rental'
          : lower.contains('ladakh')
              ? 'Leh Airport Cab & Royal Enfield Pass'
              : lower.contains('ujjain')
                  ? 'E-Rickshaw & Corridor Shuttle Pass'
                  : '$city Arrival Cab Pickup',
      provider: lower.contains('goa') ? 'GoaMiles Verified' : 'Local Union Pre-Paid',
      pnrOrRef: lower.contains('goa') ? 'GM-30921' : 'TRV-CAB-402',
      status: 'Scheduled',
      dateLabel: 'Day 1 Arrival',
      departureTime: '11:00 AM',
      arrivalTime: 'Drop at Stay',
      durationLabel: '35 mins',
      originCode: trip.airportCode,
      originCity: city,
      destCode: 'STAY',
      destCity: trip.stayName,
      seatOrRoom: lower.contains('goa') ? '4-Seater + 2 Scooters' : '4-Seater Sedan',
      gateOrTerminal: 'Arrival Gate Pickup',
      locationQuery: '${trip.stayName}, $dest',
      priceInr: lower.contains('goa') ? 2400 : (lower.contains('ujjain') ? 400 : 950),
      notes: lower.contains('goa')
          ? 'Driving License required for two-wheelers. Take 360° video before pickup.'
          : 'Pre-agreed union tariff; driver details shared 2h before arrival.',
    );

    // Key Permit / Activity E-Pass
    final pass = TripBooking(
      id: 'bk-pass-${trip.id}',
      type: BookingType.pass,
      title: lower.contains('ujjain')
          ? 'Mahakaleshwar Darshan & Bhasma Aarti E-Pass'
          : lower.contains('ladakh')
              ? 'Leh-Ladakh Inner Line Permit (ILP)'
              : lower.contains('manali')
                  ? 'Atal Tunnel & Rohtang NGT Permit'
                  : lower.contains('jaipur')
                      ? 'Composite Heritage Fort & Palace Pass'
                      : '$city Top Spots Entry E-Pass',
      provider: lower.contains('ujjain')
          ? 'Shri Mahakaleshwar Trust'
          : lower.contains('ladakh')
              ? 'LAHDCLeh Portal'
              : 'State Tourism Portal',
      pnrOrRef: 'PASS-${city.substring(0, city.length.clamp(0, 3)).toUpperCase()}-2026',
      status: lower.contains('ladakh') || lower.contains('ujjain') ? 'Permit Ready' : 'Active Pass',
      dateLabel: 'Day 2 · Morning',
      departureTime: lower.contains('ujjain') ? '04:00 AM' : '09:00 AM',
      arrivalTime: 'Valid All Day',
      durationLabel: 'Group of $travelers',
      originCode: trip.airportCode,
      originCity: city,
      destCode: 'PASS',
      destCity: city,
      seatOrRoom: '$travelers Travelers Linked',
      gateOrTerminal: 'QR Gate Entry',
      locationQuery: trip.activities.isNotEmpty ? '${trip.activities.first.title}, $dest' : dest,
      priceInr: lower.contains('ujjain') ? 250 : (lower.contains('ladakh') ? travelers * 400.0 : 550),
      notes: lower.contains('ujjain')
          ? 'Traditional attire mandatory for Bhasma Aarti. Carry printed/PDF QR & Aadhaar.'
          : 'Keep downloaded offline QR + original Govt ID ready at checkpoint.',
    );

    return [stay, transfer, pass];
  }
}
