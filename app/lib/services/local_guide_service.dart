import 'dart:convert';
import 'package:http/http.dart' as http;

class GuideContact {
  const GuideContact({
    required this.officeName,
    required this.authority,
    required this.phone,
    required this.address,
    required this.services,
    this.secondaryPhone,
    this.hours = '10:00 AM – 6:00 PM',
    this.isTollFree = false,
  });

  final String officeName;
  final String authority;
  final String phone;
  final String? secondaryPhone;
  final String address;
  final String services;
  final String hours;
  final bool isTollFree;
}

class DestinationGuideBundle {
  const DestinationGuideBundle({
    required this.destination,
    required this.tourismBoard,
    required this.languages,
    required this.standardGuideFee,
    required this.highlights,
    required this.verificationTip,
    required this.contacts,
    this.wikiOverview,
  });

  final String destination;
  final String tourismBoard;
  final String languages;
  final String standardGuideFee;
  final String highlights;
  final String verificationTip;
  final List<GuideContact> contacts;
  final String? wikiOverview;
}

class LocalGuideService {
  static DestinationGuideBundle getBundleForDestination(String destination) {
    final lower = destination.toLowerCase().trim();

    if (lower.contains('ujjain')) {
      return const DestinationGuideBundle(
        destination: 'Ujjain, Madhya Pradesh',
        tourismBoard: 'Madhya Pradesh Tourism (MPTDC)',
        languages: 'Hindi · English · Malwi',
        standardGuideFee: '₹600 – ₹1,200 (Half-Day) · ₹1,500 – ₹2,000 (Full-Day)',
        highlights: 'Mahakaleshwar Corridor, Bhasma Aarti process, Ram Ghat, Kal Bhairav & Sandipani Ashram',
        verificationTip: 'Mahakal Lok & temple corridor me sirf MPTDC / Shri Mahakaleshwar Temple Trust authorized guides aur official darshan counters hi use karein.',
        contacts: [
          GuideContact(
            officeName: 'MPT Ujjaini / Regional Tourist Office',
            authority: 'MP Tourism Development Corp (MPTDC)',
            phone: '0734-2555687',
            secondaryPhone: '+91 7880108543',
            address: 'Ujjain, Madhya Pradesh',
            services: 'Official city guides, Mahakal Lok info, temple circuit & MPT bookings',
          ),
          GuideContact(
            officeName: 'MP Tourism Toll-Free Helpline',
            authority: 'Govt. of Madhya Pradesh Tourism',
            phone: '1800-233-7777',
            address: 'Statewide Tourism Desk (Bhopal / Ujjain)',
            services: '24x7 tourism support, guide verification & complaint desk',
            hours: '24 Hours',
            isTollFree: true,
          ),
        ],
      );
    }

    if (lower.contains('goa')) {
      return const DestinationGuideBundle(
        destination: 'Goa, India',
        tourismBoard: 'Goa Tourism Development Corp (GTDC)',
        languages: 'Hindi · English · Konkani · Marathi',
        standardGuideFee: '₹1,000 – ₹1,800 (Half-Day) · ₹2,200 – ₹3,000 (Full-Day)',
        highlights: 'Old Goa UNESCO Churches, Fontainhas Latin Quarter, Fort Aguada, Spice Plantations & Dudhsagar',
        verificationTip: 'Heritage walks aur Dudhsagar trips ke liye Goa Tourism registered guide badge ya GTDC official counter verify karein.',
        contacts: [
          GuideContact(
            officeName: 'GTDC Head Office & Tourist Desk',
            authority: 'Goa Tourism Development Corporation',
            phone: '0832-2437132',
            secondaryPhone: '0832-2438866',
            address: 'Paryatan Bhavan, Patto, Panaji, Goa',
            services: 'Licensed heritage guides, GTDC sightseeing & Dudhsagar booking desk',
          ),
          GuideContact(
            officeName: 'Goa Tourism Helpline',
            authority: 'Dept. of Tourism, Govt. of Goa',
            phone: '1364',
            address: 'Panaji / North & South Goa Counters',
            services: 'Tourist assistance, beach safety & fair tariff helpline',
            hours: '24 Hours',
            isTollFree: true,
          ),
        ],
      );
    }

    if (lower.contains('manali')) {
      return const DestinationGuideBundle(
        destination: 'Manali, Himachal',
        tourismBoard: 'Himachal Pradesh Tourism (HPTDC)',
        languages: 'Hindi · English · Pahadi',
        standardGuideFee: '₹800 – ₹1,500 (Day Sightseeing) · ₹1,800 – ₹2,500 (Snow/Trek Guide)',
        highlights: 'Hadimba Temple, Old Manali, Solang Valley, Atal Tunnel, Rohtang Pass & Naggar Castle',
        verificationTip: 'Snow treks aur Solang/Rohtang travel ke liye Himachal Tourism registered guide ya Manali Mountaineering / Taxi Union counter check karein.',
        contacts: [
          GuideContact(
            officeName: 'Tourist Information Center, Manali',
            authority: 'Himachal Pradesh Tourism',
            phone: '01902-252175',
            address: 'The Mall, Manali, Himachal Pradesh',
            services: 'Rohtang / Atal Tunnel permit guidance, local trekking guides & union rates',
          ),
          GuideContact(
            officeName: 'HPTDC Marketing Office, Manali',
            authority: 'Himachal Pradesh Tourism Dev. Corp.',
            phone: '01902-253531',
            secondaryPhone: '01902-253225',
            address: 'Mall Road, Manali',
            services: 'HPTDC bus tours, stays & authorized sightseeing packages',
          ),
        ],
      );
    }

    if (lower.contains('jaipur')) {
      return const DestinationGuideBundle(
        destination: 'Jaipur, Rajasthan',
        tourismBoard: 'Rajasthan Tourism (RTDC)',
        languages: 'Hindi · English · Rajasthani',
        standardGuideFee: '₹1,200 – ₹1,800 (Half-Day) · ₹2,200 – ₹3,000 (Full-Day Fort Circuit)',
        highlights: 'Amer Fort, Hawa Mahal, City Palace, Jantar Mantar, Nahargarh & Jaigarh',
        verificationTip: 'Forts & palaces par Ministry of Tourism (IITG) ya Rajasthan Tourism Department photo-ID card wale licensed guides hi hire karein.',
        contacts: [
          GuideContact(
            officeName: 'RTDC Head Office & Tourist Info',
            authority: 'Rajasthan Tourism Development Corp.',
            phone: '0141-2209860',
            secondaryPhone: '0141-2371641',
            address: 'Paryatan Bhawan, Khasa Kothi Circle, Jaipur',
            services: 'Govt-approved fort guides, city tours & RTDC heritage stays',
          ),
          GuideContact(
            officeName: 'Rajasthan Tourism Toll-Free Desk',
            authority: 'Dept. of Tourism, Govt. of Rajasthan',
            phone: '1800-103-3500',
            address: 'Jaipur / Statewide Tourist Assistance',
            services: 'Guide verification, tariff guidance & tourist assistance',
            hours: '10:00 AM – 5:00 PM',
            isTollFree: true,
          ),
        ],
      );
    }

    if (lower.contains('udaipur')) {
      return const DestinationGuideBundle(
        destination: 'Udaipur, Rajasthan',
        tourismBoard: 'Rajasthan Tourism (RTDC)',
        languages: 'Hindi · English · Mewari',
        standardGuideFee: '₹1,000 – ₹1,600 (Half-Day) · ₹2,000 – ₹2,800 (Full-Day)',
        highlights: 'City Palace, Lake Pichola, Jagdish Temple, Sajjangarh & Kumbhalgarh Day Trips',
        verificationTip: 'City Palace aur Fateh Sagar ke paas RTDC photo-ID badge wale certified heritage guides prefer karein.',
        contacts: [
          GuideContact(
            officeName: 'Udaipur Regional Tourist Office',
            authority: 'Rajasthan Tourism (RTDC)',
            phone: '0294-2411535',
            secondaryPhone: '0294-2412984',
            address: 'Fateh Memorial, Surajpole, Udaipur',
            services: 'Licensed heritage guides, City Palace & Kumbhalgarh tour info',
          ),
          GuideContact(
            officeName: 'Rajasthan Tourism Helpline & WhatsApp',
            authority: 'RTDC Support Desk',
            phone: '1800-103-3500',
            secondaryPhone: '+91 9928311999',
            address: 'Udaipur / Rajasthan Central Desk',
            services: 'Toll-free tourist help & RTDC bookings',
            isTollFree: true,
          ),
        ],
      );
    }

    if (lower.contains('kerala') || lower.contains('kochi') || lower.contains('munnar')) {
      return const DestinationGuideBundle(
        destination: 'Kerala, India',
        tourismBoard: 'Kerala Tourism (KTDC)',
        languages: 'Malayalam · English · Hindi',
        standardGuideFee: '₹1,200 – ₹2,000 (Half-Day) · ₹2,200 – ₹3,200 (Full-Day)',
        highlights: 'Fort Kochi Heritage Walk, Munnar Tea Trails, Periyar Wildlife & Alleppey Backwaters',
        verificationTip: 'Houseboat aur eco-trail guides book karte waqt Kerala Tourism (DTPC / KTDC) approval aur itemized tariff zaroor check karein.',
        contacts: [
          GuideContact(
            officeName: 'KTDC Central Reservations & Info',
            authority: 'Kerala Tourism Development Corp.',
            phone: '1800-425-0123',
            secondaryPhone: '+91 9400008585',
            address: 'Mascot Square, Thiruvananthapuram, Kerala',
            services: 'KTDC approved circuits, houseboat & Munnar guided tours',
            isTollFree: true,
          ),
          GuideContact(
            officeName: 'KTDC Corporate Tourist Office',
            authority: 'Kerala Tourism',
            phone: '+91 471-2721243',
            address: 'Thiruvananthapuram / Regional DTPC Counters',
            services: 'Certified local guides & state tourism support',
          ),
        ],
      );
    }

    if (lower.contains('ladakh') || lower.contains('leh')) {
      return const DestinationGuideBundle(
        destination: 'Ladakh, India',
        tourismBoard: 'Directorate of Tourism, UT Ladakh',
        languages: 'Ladakhi · Hindi · English',
        standardGuideFee: '₹1,500 – ₹2,500 (Leh Circuit) · ₹2,500 – ₹3,500 (High-Pass Expedition)',
        highlights: 'Shanti Stupa, Leh Palace, Nubra Valley, Pangong Tso & Monasteries',
        verificationTip: 'High-altitude passes & monastery tours ke liye ALTOA / Ladakh Tourism registered local guides aur official Inner Line Permit desk use karein.',
        contacts: [
          GuideContact(
            officeName: 'Tourist Information Centre, Leh',
            authority: 'Directorate of Tourism, UT Ladakh',
            phone: '01982-257788',
            address: 'Tourist Reception Centre, Leh, Ladakh',
            services: 'Inner Line Permit info, registered guides & high-altitude advisories',
          ),
          GuideContact(
            officeName: 'Kargil Tourism Information Office',
            authority: 'UT Ladakh Tourism',
            phone: '01985-233968',
            address: 'Tourist Reception Centre, Kargil, Ladakh',
            services: 'Zanskar / Kargil route info & regional guide support',
          ),
        ],
      );
    }

    if (lower.contains('rishikesh')) {
      return const DestinationGuideBundle(
        destination: 'Rishikesh, Uttarakhand',
        tourismBoard: 'Uttarakhand Tourism (UTDB)',
        languages: 'Hindi · English · Garhwali',
        standardGuideFee: '₹700 – ₹1,400 (Ghat & Yoga Walk) · ₹1,500+ (Certified Raft/Trek)',
        highlights: 'Laxman Jhula, Triveni Ghat Aarti, Beatles Ashram, Neer Garh Waterfall & Shivpuri Rafting',
        verificationTip: 'Rafting aur Himalayan trails ke liye Uttarakhand Tourism Development Board (UTDB) certified river/trek guides ka license number check karein.',
        contacts: [
          GuideContact(
            officeName: 'Uttarakhand Tourism Helpline',
            authority: 'Uttarakhand Tourism Dev. Board (UTDB)',
            phone: '1364',
            secondaryPhone: '0135-2559898',
            address: 'Rishikesh / Dehradun Tourist Control Room',
            services: 'Certified rafting operators, trek guides & Yatra route support',
            hours: '24 Hours',
            isTollFree: true,
          ),
        ],
      );
    }

    if (lower.contains('varanasi')) {
      return const DestinationGuideBundle(
        destination: 'Varanasi, Uttar Pradesh',
        tourismBoard: 'Uttar Pradesh Tourism (UPSTDC)',
        languages: 'Hindi · English · Bhojpuri',
        standardGuideFee: '₹800 – ₹1,500 (Ghat Walk) · ₹1,800 – ₹2,500 (Kashi + Sarnath Full-Day)',
        highlights: 'Dashashwamedh Ganga Aarti, Kashi Vishwanath Corridor, Boat Sunrise & Sarnath',
        verificationTip: 'Ghat walks aur Sarnath ke liye UP Tourism / Govt-approved badge wale heritage guides hi choose karein.',
        contacts: [
          GuideContact(
            officeName: 'Regional Tourist Office, Varanasi',
            authority: 'UP Tourism (UPSTDC)',
            phone: '0542-2505033',
            secondaryPhone: '0542-2208545',
            address: 'Chandkaghat / Cantt, Varanasi',
            services: 'Kashi heritage guides, Sarnath info & UPSTDC bookings',
          ),
        ],
      );
    }

    if (lower.contains('shimla')) {
      return const DestinationGuideBundle(
        destination: 'Shimla, Himachal',
        tourismBoard: 'Himachal Pradesh Tourism (HPTDC)',
        languages: 'Hindi · English · Pahadi',
        standardGuideFee: '₹700 – ₹1,300 (Mall & Heritage Walk) · ₹1,600 – ₹2,200 (Kufri/Chail)',
        highlights: 'The Ridge, Christ Church, Jakhu Temple, Viceregal Lodge & Kufri',
        verificationTip: 'Mall Road & Viceregal Lodge par Himachal Tourism certified heritage walk guides use karein.',
        contacts: [
          GuideContact(
            officeName: 'HPTDC Shimla Helpline & Info',
            authority: 'Himachal Pradesh Tourism',
            phone: '0177-2800073',
            secondaryPhone: '0177-2625924',
            address: 'Ritz Annexe / Mall Road, Shimla',
            services: 'Heritage walk guides, HPTDC tours & local transit guidance',
          ),
        ],
      );
    }

    if (lower.contains('delhi')) {
      return const DestinationGuideBundle(
        destination: 'Delhi, India',
        tourismBoard: 'Delhi Tourism (DTTDC)',
        languages: 'Hindi · English · Punjabi',
        standardGuideFee: '₹1,200 – ₹2,000 (Half-Day) · ₹2,500 – ₹3,500 (Full-Day)',
        highlights: 'Red Fort, Humayun Tomb, Qutub Minar, Old Delhi Food Walk & India Gate',
        verificationTip: 'ASI monuments par Ministry of Tourism (IITG) yellow/blue photo-ID wale official guides hi hire karein.',
        contacts: [
          GuideContact(
            officeName: 'DTTDC Central Tourist Office',
            authority: 'Delhi Tourism & Transportation Dev. Corp.',
            phone: '011-23365358',
            secondaryPhone: '011-23363607',
            address: 'Baba Kharak Singh Marg, Connaught Place, New Delhi',
            services: 'City tour buses, licensed monument guides & travel info',
          ),
          GuideContact(
            officeName: 'Airport T1 / Railway Tourist Counter',
            authority: 'Delhi Tourism Counters',
            phone: '011-25675609',
            secondaryPhone: '011-23741871',
            address: 'IGI Airport T1 / New Delhi Railway Station',
            services: 'Arrival tourist help & prepaid guidance',
          ),
        ],
      );
    }

    if (lower.contains('agra')) {
      return const DestinationGuideBundle(
        destination: 'Agra, Uttar Pradesh',
        tourismBoard: 'Uttar Pradesh Tourism (UPSTDC)',
        languages: 'Hindi · English',
        standardGuideFee: '₹1,200 – ₹1,800 (Taj + Fort Half-Day) · ₹2,200 – ₹3,000 (Full-Day)',
        highlights: 'Taj Mahal, Agra Fort, Mehtab Bagh & Fatehpur Sikri',
        verificationTip: 'Taj Mahal & Agra Fort ke liye sirf ASI / Ministry of Tourism approved photo-ID badge wale guides hi hire karein; Taj Friday ko band rehta hai.',
        contacts: [
          GuideContact(
            officeName: 'UP Tourism Regional Tourist Office',
            authority: 'Uttar Pradesh Tourism',
            phone: '0562-2226431',
            secondaryPhone: '0562-2421204',
            address: '64 Taj Road / Agra Cantt Railway Counter, Agra',
            services: 'ASI-licensed Taj guides, night viewing & Fatehpur Sikri info',
          ),
        ],
      );
    }

    if (lower.contains('amritsar')) {
      return const DestinationGuideBundle(
        destination: 'Amritsar, Punjab',
        tourismBoard: 'Punjab Tourism',
        languages: 'Punjabi · Hindi · English',
        standardGuideFee: '₹700 – ₹1,200 (Heritage Walk) · ₹1,500 – ₹2,200 (Full-Day + Wagah)',
        highlights: 'Golden Temple, Jallianwala Bagh, Partition Museum & Attari-Wagah Border',
        verificationTip: 'Golden Temple Complex ke andar SGPC sewa & info counters free guidance dete hain; city walks ke liye Punjab Tourism info desk use karein.',
        contacts: [
          GuideContact(
            officeName: 'Amritsar Tourist Information Office',
            authority: 'Punjab Tourism',
            phone: '0183-2553954',
            secondaryPhone: '104',
            address: 'Near Golden Temple / Heritage Street, Amritsar',
            services: 'Heritage street guides, Partition Museum & Wagah timing info',
          ),
        ],
      );
    }

    if (lower.contains('kashmir') || lower.contains('srinagar') || lower.contains('gulmarg')) {
      return const DestinationGuideBundle(
        destination: 'Kashmir, India',
        tourismBoard: 'J&K Tourism (JKTDC)',
        languages: 'Kashmiri · Hindi · Urdu · English',
        standardGuideFee: '₹1,200 – ₹2,000 (Day Circuit) · ₹2,000 – ₹3,000 (Gulmarg/Pahalgam)',
        highlights: 'Dal Lake Shikara, Mughal Gardens, Gulmarg Gondola, Pahalgam & Sonamarg',
        verificationTip: 'Shikara & pony rides ke liye J&K Tourism printed rate card aur Tourist Reception Centre (TRC) Srinagar verified guides follow karein.',
        contacts: [
          GuideContact(
            officeName: 'JKTDC Tourist Reception Centre (TRC)',
            authority: 'J&K Tourism Development Corporation',
            phone: '0194-2502274',
            secondaryPhone: '+91 7006756428',
            address: 'Residency Road, Srinagar, J&K',
            services: 'Registered local guides, Shikara rate card & JKTDC bookings',
          ),
        ],
      );
    }

    if (lower.contains('mumbai')) {
      return const DestinationGuideBundle(
        destination: 'Mumbai, Maharashtra',
        tourismBoard: 'Maharashtra Tourism (MTDC)',
        languages: 'Marathi · Hindi · English',
        standardGuideFee: '₹1,200 – ₹2,000 (South Mumbai Walk) · ₹2,200 – ₹3,200 (Full-Day + Elephanta)',
        highlights: 'Gateway of India, Elephanta Caves, Kala Ghoda, Marine Drive & CST Heritage',
        verificationTip: 'Elephanta Caves & South Mumbai heritage walks ke liye MTDC / Ministry of Tourism approved photo-ID guides hire karein.',
        contacts: [
          GuideContact(
            officeName: 'MTDC Tourist Information & Helpline',
            authority: 'Maharashtra Tourism Dev. Corp.',
            phone: '022-41580902',
            secondaryPhone: '022-22044040',
            address: 'Opp. LIC Yogakshema, Churchgate, Mumbai',
            services: 'Heritage walks, Elephanta ferry/guide guidance & MTDC bookings',
          ),
        ],
      );
    }

    final cleanCity = destination.trim().isEmpty ? 'India' : destination.trim();
    return DestinationGuideBundle(
      destination: cleanCity,
      tourismBoard: 'Incredible India · Ministry of Tourism',
      languages: 'Hindi · English · Local Language',
      standardGuideFee: '₹800 – ₹1,800 (Half-Day) · ₹1,800 – ₹2,800 (Full-Day)',
      highlights: '$cleanCity heritage sites, local markets, viewpoints & regional culture',
      verificationTip: '$cleanCity me hamesha State Tourism / IITG (Incredible India Tourist Guide) verified photo-ID badge check karke hi guide hire karein.',
      contacts: const [
        GuideContact(
          officeName: 'Incredible India 24x7 National Tourist Helpline',
          authority: 'Ministry of Tourism, Govt. of India',
          phone: '1800-11-1363',
          secondaryPhone: '1363',
          address: 'All-India 24x7 Multilingual Tourist Assistance',
          services: 'Licensed guide verification, travel support in 12 languages & complaint desk',
          hours: '24 Hours',
          isTollFree: true,
        ),
      ],
    );
  }

  /// Fetches a short live Wikipedia destination brief so custom cities also show real local context.
  static Future<DestinationGuideBundle> loadForDestination(
    String destination, {
    http.Client? client,
  }) async {
    final base = getBundleForDestination(destination);
    final city = destination.split(',').first.trim();
    if (city.isEmpty) return base;

    final activeClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final searchUri = Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': '$city tourism',
        'srlimit': '1',
        'format': 'json',
      });
      final searchRes = await activeClient
          .get(searchUri, headers: {'User-Agent': 'TravoraAI/1.0 (support@travora.ai)'})
          .timeout(const Duration(seconds: 5));
      if (searchRes.statusCode == 200) {
        final searchJson = jsonDecode(utf8.decode(searchRes.bodyBytes));
        final hits = searchJson['query']?['search'] as List?;
        final title = (hits != null && hits.isNotEmpty && hits.first is Map)
            ? hits.first['title']?.toString() ?? city
            : city;
        final sumUri = Uri.parse(
          'https://en.wikipedia.org/api/rest_v1/page/summary/${Uri.encodeComponent(title.replaceAll(' ', '_'))}',
        );
        final sumRes = await activeClient
            .get(sumUri, headers: {'User-Agent': 'TravoraAI/1.0 (support@travora.ai)'})
            .timeout(const Duration(seconds: 5));
        if (sumRes.statusCode == 200) {
          final sumJson = jsonDecode(utf8.decode(sumRes.bodyBytes));
          final extract = (sumJson['extract'] ?? '').toString().trim();
          if (extract.isNotEmpty) {
            return DestinationGuideBundle(
              destination: base.destination,
              tourismBoard: base.tourismBoard,
              languages: base.languages,
              standardGuideFee: base.standardGuideFee,
              highlights: base.highlights,
              verificationTip: base.verificationTip,
              contacts: base.contacts,
              wikiOverview: extract,
            );
          }
        }
      }
    } catch (_) {
      // Offline or rate-limited: return verified local guide bundle seamlessly.
    } finally {
      if (shouldClose) activeClient.close();
    }
    return base;
  }
}
