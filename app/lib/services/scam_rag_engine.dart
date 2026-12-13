import 'dart:math' as math;
import 'package:tripcraft_ai/models/trip_models.dart';

class TariffBenchmarkItem {
  const TariffBenchmarkItem({
    required this.item,
    required this.fairRate,
    required this.minInr,
    required this.maxInr,
    required this.unit,
    required this.authority,
    this.keywords = const [],
  });

  final String item;
  final String fairRate;
  final double minInr;
  final double maxInr;
  final String unit;
  final String authority;
  final List<String> keywords;

  factory TariffBenchmarkItem.fromJson(Map<String, dynamic> j) {
    return TariffBenchmarkItem(
      item: (j['item'] ?? '').toString(),
      fairRate: (j['fair_rate'] ?? '').toString(),
      minInr: (j['min_inr'] as num?)?.toDouble() ?? 0,
      maxInr: (j['max_inr'] as num?)?.toDouble() ?? 0,
      unit: (j['unit'] ?? '').toString(),
      authority: (j['authority'] ?? 'Official Counter').toString(),
    );
  }
}

class ScamRiskBreakdown {
  const ScamRiskBreakdown({
    required this.payment,
    required this.pricing,
    required this.identity,
    required this.touting,
  });

  final int payment;
  final int pricing;
  final int identity;
  final int touting;

  factory ScamRiskBreakdown.fromJson(Map<String, dynamic> j) {
    return ScamRiskBreakdown(
      payment: (j['payment'] as num?)?.toInt() ?? 5,
      pricing: (j['pricing'] as num?)?.toInt() ?? 5,
      identity: (j['identity'] as num?)?.toInt() ?? 5,
      touting: (j['touting'] as num?)?.toInt() ?? 5,
    );
  }
}

class ExtractedThreatEntities {
  const ExtractedThreatEntities({
    this.quotedAmount,
    this.matchedItem,
    this.fairRange,
    this.overchargePercent,
    this.upiVpa,
    this.upiPayee,
    this.urls = const [],
  });

  final double? quotedAmount;
  final String? matchedItem;
  final String? fairRange;
  final int? overchargePercent;
  final String? upiVpa;
  final String? upiPayee;
  final List<String> urls;

  factory ExtractedThreatEntities.fromJson(Map<String, dynamic> j) {
    return ExtractedThreatEntities(
      quotedAmount: (j['quoted_amount'] as num?)?.toDouble(),
      matchedItem: j['matched_item']?.toString(),
      fairRange: j['fair_range']?.toString(),
      overchargePercent: (j['overcharge_percent'] as num?)?.toInt(),
      upiVpa: j['upi_vpa']?.toString(),
      upiPayee: j['upi_payee']?.toString(),
      urls: (j['urls'] as List? ?? const []).map((e) => e.toString()).toList(),
    );
  }
}

class ScamRagAnalysisResult {
  const ScamRagAnalysisResult({
    required this.riskScore,
    required this.verdict,
    required this.destination,
    required this.breakdown,
    required this.entities,
    required this.redFlags,
    required this.safetyActions,
    required this.counterScriptEn,
    required this.counterScriptHi,
    required this.cyberReportTemplate,
    required this.citations,
    required this.tariffs,
    required this.engineLabel,
  });

  final int riskScore;
  final String verdict;
  final String destination;
  final ScamRiskBreakdown breakdown;
  final ExtractedThreatEntities entities;
  final List<String> redFlags;
  final List<String> safetyActions;
  final String counterScriptEn;
  final String counterScriptHi;
  final String cyberReportTemplate;
  final List<({InsiderGuide guide, int matchPercent})> citations;
  final List<TariffBenchmarkItem> tariffs;
  final String engineLabel;

  factory ScamRagAnalysisResult.fromJson(Map<String, dynamic> j) {
    final citationsRaw = (j['citations'] as List? ?? const []).whereType<Map<String, dynamic>>();
    final citations = citationsRaw.map((c) {
      final rawSim = (c['similarity_score'] as num?)?.toDouble() ?? 0.0;
      final pct = (rawSim <= 1 ? rawSim * 100 : rawSim).round().clamp(0, 99);
      return (
        guide: InsiderGuide(
          id: (c['id'] ?? '').toString(),
          destination: (c['destination'] ?? '').toString(),
          title: (c['title'] ?? '').toString(),
          type: (c['type'] ?? 'SCAM_ALERT').toString(),
          summary: (c['summary'] ?? '').toString(),
          actionAdvice: (c['action_advice'] ?? '').toString(),
          sourceRef: (c['source_ref'] ?? '').toString(),
          tags: (c['tags'] as List? ?? const []).map((e) => e.toString()).toList(),
        ),
        matchPercent: pct,
      );
    }).toList();

    final tariffs = (j['tariffs'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TariffBenchmarkItem.fromJson)
        .toList();

    return ScamRagAnalysisResult(
      riskScore: (j['risk_score'] as num?)?.toInt() ?? 20,
      verdict: (j['verdict'] ?? 'MODERATE CAUTION').toString(),
      destination: (j['destination'] ?? 'India').toString(),
      breakdown: ScamRiskBreakdown.fromJson(
        (j['breakdown'] as Map<String, dynamic>?) ?? const {},
      ),
      entities: ExtractedThreatEntities.fromJson(
        (j['extracted_entities'] as Map<String, dynamic>?) ?? const {},
      ),
      redFlags: (j['red_flags'] as List? ?? const []).map((e) => e.toString()).toList(),
      safetyActions: (j['safety_actions'] as List? ?? const []).map((e) => e.toString()).toList(),
      counterScriptEn: (j['counter_script_en'] ?? '').toString(),
      counterScriptHi: (j['counter_script_hi'] ?? '').toString(),
      cyberReportTemplate: (j['cyber_report_template'] ?? '').toString(),
      citations: citations,
      tariffs: tariffs,
      engineLabel: (j['engine'] ?? 'Backend Hybrid RAG').toString(),
    );
  }
}

class RagGroundedAnswerResult {
  const RagGroundedAnswerResult({
    required this.query,
    required this.destination,
    required this.confidence,
    required this.answer,
    required this.citations,
    required this.tariffs,
    required this.sourceLabel,
  });

  final String query;
  final String destination;
  final int confidence;
  final String answer;
  final List<({InsiderGuide guide, int matchPercent})> citations;
  final List<TariffBenchmarkItem> tariffs;
  final String sourceLabel;

  factory RagGroundedAnswerResult.fromJson(Map<String, dynamic> j) {
    final citations = (j['citations'] as List? ?? const []).whereType<Map<String, dynamic>>().map((c) {
      final rawSim = (c['similarity_score'] as num?)?.toDouble() ?? 0.0;
      final pct = (rawSim <= 1 ? rawSim * 100 : rawSim).round().clamp(0, 99);
      return (
        guide: InsiderGuide(
          id: (c['id'] ?? '').toString(),
          destination: (c['destination'] ?? '').toString(),
          title: (c['title'] ?? '').toString(),
          type: (c['type'] ?? 'SCAM_ALERT').toString(),
          summary: (c['summary'] ?? '').toString(),
          actionAdvice: (c['action_advice'] ?? '').toString(),
          sourceRef: (c['source_ref'] ?? '').toString(),
          tags: (c['tags'] as List? ?? const []).map((e) => e.toString()).toList(),
        ),
        matchPercent: pct,
      );
    }).toList();

    final tariffs = (j['tariffs'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TariffBenchmarkItem.fromJson)
        .toList();

    return RagGroundedAnswerResult(
      query: (j['query'] ?? '').toString(),
      destination: (j['destination'] ?? 'India').toString(),
      confidence: (j['confidence'] as num?)?.toInt() ?? 80,
      answer: (j['answer'] ?? '').toString(),
      citations: citations,
      tariffs: tariffs,
      sourceLabel: 'Live Backend Vector RAG',
    );
  }
}

class QuoteFairnessCheck {
  const QuoteFairnessCheck({
    required this.statusLabel,
    required this.detail,
    required this.isOvercharge,
    required this.overchargePercent,
  });

  final String statusLabel;
  final String detail;
  final bool isOvercharge;
  final int overchargePercent;
}

/// Hybrid Local + Backend RAG Threat Analyzer, Tariff Comparator, and Grounded Q&A Engine.
class ScamRagEngine {
  static const Set<String> _stopwords = {
    'the', 'a', 'an', 'and', 'or', 'of', 'in', 'to', 'for', 'on', 'at', 'by', 'with',
    'is', 'are', 'was', 'be', 'from', 'that', 'this', 'it', 'as', 'ke', 'ki', 'ka',
    'mein', 'hai', 'kya', 'kaise', 'aur', 'se',
  };

  static final Map<String, List<TariffBenchmarkItem>> _cityTariffs = {
    'goa': [
      const TariffBenchmarkItem(
        item: 'Activa / Scooter (24h)',
        fairRate: '₹350 – ₹500 / 24h',
        minInr: 350,
        maxInr: 500,
        unit: '/ 24h',
        authority: 'Goa Rental Union',
        keywords: ['scooter', 'activa', 'scooty', 'bike', 'rental', 'two wheeler'],
      ),
      const TariffBenchmarkItem(
        item: 'Airport / Point Cab',
        fairRate: '₹900 – ₹1,500 / trip',
        minInr: 900,
        maxInr: 1500,
        unit: '/ trip',
        authority: 'GoaMiles / Prepaid Counter',
        keywords: ['taxi', 'cab', 'airport', 'drop', 'pickup', 'calangute', 'baga', 'anjuna'],
      ),
      const TariffBenchmarkItem(
        item: 'Water-Sports Combo (5 Rides)',
        fairRate: '₹1,200 – ₹1,800 / person',
        minInr: 1200,
        maxInr: 1800,
        unit: '/ person',
        authority: 'GTDC Approved Kiosk',
        keywords: ['parasailing', 'jet ski', 'watersports', 'water sports', 'combo', 'banana'],
      ),
    ],
    'manali': [
      const TariffBenchmarkItem(
        item: 'Solang / Local Union Cab',
        fairRate: '₹1,800 – ₹2,400 / day',
        minInr: 1800,
        maxInr: 2400,
        unit: '/ day',
        authority: 'Himachal Taxi Union',
        keywords: ['cab', 'taxi', 'solang', 'atal', 'rohtang', 'sumo'],
      ),
      const TariffBenchmarkItem(
        item: 'Paragliding (Union Certified)',
        fairRate: '₹1,800 – ₹3,200 / flight',
        minInr: 1800,
        maxInr: 3200,
        unit: '/ flight',
        authority: 'HP Tourism Aero Board',
        keywords: ['paragliding', 'gliding', 'fly', 'dobhi', 'solang'],
      ),
      const TariffBenchmarkItem(
        item: 'Snow Suit + Boots Rent',
        fairRate: '₹250 – ₹400 / day',
        minInr: 250,
        maxInr: 400,
        unit: '/ day',
        authority: 'Solang Dress Union',
        keywords: ['snow', 'suit', 'boots', 'jacket'],
      ),
    ],
    'jaipur': [
      const TariffBenchmarkItem(
        item: 'City Auto / E-Rickshaw',
        fairRate: '₹60 – ₹160 / ride',
        minInr: 60,
        maxInr: 160,
        unit: '/ ride',
        authority: 'JCTSL / Metered Auto',
        keywords: ['auto', 'rickshaw', 'tuk', 'cab'],
      ),
      const TariffBenchmarkItem(
        item: 'Half-Day Heritage Tuk-Tuk',
        fairRate: '₹700 – ₹1,000 / 4h',
        minInr: 700,
        maxInr: 1000,
        unit: '/ 4h',
        authority: 'RTDC Fair Tariff',
        keywords: ['tour', 'half day', 'amer', 'hawa mahal', 'sightseeing'],
      ),
    ],
    'ujjain': [
      const TariffBenchmarkItem(
        item: 'Bhasma Aarti / Shigra Pass',
        fairRate: 'Free – ₹250 / person',
        minInr: 0,
        maxInr: 250,
        unit: '/ person',
        authority: 'shrimahakaleshwar.com',
        keywords: ['bhasma', 'aarti', 'darshan', 'mahakal', 'vip', 'pass', 'temple'],
      ),
      const TariffBenchmarkItem(
        item: 'E-Rickshaw Point-to-Point',
        fairRate: '₹20 – ₹60 / seat',
        minInr: 20,
        maxInr: 60,
        unit: '/ seat',
        authority: 'Ujjain Municipal Rate',
        keywords: ['auto', 'rickshaw', 'e-rickshaw', 'ghat', 'station'],
      ),
    ],
    'varanasi': [
      const TariffBenchmarkItem(
        item: 'Shared / Private Ghat Boat',
        fairRate: '₹150 – ₹350 / person',
        minInr: 150,
        maxInr: 350,
        unit: '/ person',
        authority: 'Varanasi Nagar Nigam',
        keywords: ['boat', 'ghat', 'aarti', 'assi', 'dashashwamedh'],
      ),
    ],
    'ladakh': [
      const TariffBenchmarkItem(
        item: 'Himalayan / Adventure Bike',
        fairRate: '₹1,600 – ₹2,200 / day',
        minInr: 1600,
        maxInr: 2200,
        unit: '/ day',
        authority: 'Leh Bike Rental Union',
        keywords: ['bike', 'himalayan', 'enfield', 'scooter', 'rental'],
      ),
      const TariffBenchmarkItem(
        item: 'Oxygen Cylinder (Small)',
        fairRate: '₹400 – ₹650 / day',
        minInr: 400,
        maxInr: 650,
        unit: '/ day',
        authority: 'LAHDC Medical Rate',
        keywords: ['oxygen', 'cylinder', 'medical'],
      ),
    ],
    'kerala': [
      const TariffBenchmarkItem(
        item: 'Shared Shikara / Ferry Ride',
        fairRate: '₹500 – ₹900 / hour',
        minInr: 500,
        maxInr: 900,
        unit: '/ hour',
        authority: 'DTPC Alleppey',
        keywords: ['shikara', 'houseboat', 'boat', 'alleppey', 'ferry'],
      ),
    ],
    'rishikesh': [
      const TariffBenchmarkItem(
        item: '16 km Ganga Rafting',
        fairRate: '₹600 – ₹1,000 / person',
        minInr: 600,
        maxInr: 1000,
        unit: '/ person',
        authority: 'Uttarakhand Tourism',
        keywords: ['rafting', 'raft', 'ganga', 'shivpuri'],
      ),
    ],
    'kashmir': [
      const TariffBenchmarkItem(
        item: 'Gulmarg Gondola Phase 1',
        fairRate: '₹740 – ₹950 / person',
        minInr: 740,
        maxInr: 950,
        unit: '/ person',
        authority: 'JKCCC Official Portal',
        keywords: ['gondola', 'cable', 'phase', 'gulmarg', 'shikara', 'pony'],
      ),
    ],
  };

  static const List<TariffBenchmarkItem> _defaultTariffs = [
    TariffBenchmarkItem(
      item: 'Local Auto / App Cab (5 km)',
      fairRate: '₹80 – ₹180 / trip',
      minInr: 80,
      maxInr: 180,
      unit: '/ trip',
      authority: 'Official Meter / Ola-Uber',
      keywords: ['auto', 'cab', 'taxi', 'rickshaw'],
    ),
    TariffBenchmarkItem(
      item: 'Scooter / Two-Wheeler Rent',
      fairRate: '₹400 – ₹600 / 24h',
      minInr: 400,
      maxInr: 600,
      unit: '/ 24h',
      authority: 'Verified Rental + Masked ID',
      keywords: ['scooter', 'bike', 'activa', 'rental'],
    ),
    TariffBenchmarkItem(
      item: 'Monument / Temple Entry Pass',
      fairRate: '₹50 – ₹500 / person',
      minInr: 50,
      maxInr: 500,
      unit: '/ person',
      authority: 'Govt Counter / Official App',
      keywords: ['pass', 'ticket', 'darshan', 'vip', 'entry'],
    ),
  ];

  static String resolveCityKey(String destination) {
    final lower = destination.toLowerCase();
    if (lower.contains('goa')) return 'goa';
    if (lower.contains('manali') || lower.contains('shimla') || lower.contains('kasol')) return 'manali';
    if (lower.contains('jaipur') || lower.contains('udaipur')) return 'jaipur';
    if (lower.contains('ujjain')) return 'ujjain';
    if (lower.contains('varanasi') || lower.contains('kashi')) return 'varanasi';
    if (lower.contains('ladakh') || lower.contains('leh')) return 'ladakh';
    if (lower.contains('kerala') || lower.contains('alleppey') || lower.contains('kochi')) return 'kerala';
    if (lower.contains('rishikesh') || lower.contains('haridwar')) return 'rishikesh';
    if (lower.contains('kashmir') || lower.contains('gulmarg') || lower.contains('srinagar')) return 'kashmir';
    return 'default';
  }

  static List<TariffBenchmarkItem> tariffsForCity(String destination) {
    final key = resolveCityKey(destination);
    return _cityTariffs[key] ?? _defaultTariffs;
  }

  static QuoteFairnessCheck evaluateQuote({
    required TariffBenchmarkItem benchmark,
    required double quoteInr,
  }) {
    if (quoteInr <= 0) {
      return const QuoteFairnessCheck(
        statusLabel: 'Enter quote',
        detail: 'Type any quoted amount to compare.',
        isOvercharge: false,
        overchargePercent: 0,
      );
    }
    final upper = benchmark.maxInr <= 0 ? 250.0 : benchmark.maxInr;
    if (quoteInr <= upper) {
      return QuoteFairnessCheck(
        statusLabel: 'FAIR RATE',
        detail: 'Within ${benchmark.authority} range (${benchmark.fairRate}). Still confirm GST receipt.',
        isOvercharge: false,
        overchargePercent: 0,
      );
    }
    final pct = (((quoteInr - upper) / upper) * 100).round();
    return QuoteFairnessCheck(
      statusLabel: '+$pct% OVERCHARGE',
      detail: 'Fair ${benchmark.authority} rate is ${benchmark.fairRate}. You could save ₹${(quoteInr - upper).toStringAsFixed(0)}.',
      isOvercharge: true,
      overchargePercent: pct,
    );
  }

  static List<String> tokenize(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1 && !_stopwords.contains(w))
        .toList();
  }

  static int computeSemanticScore({
    required InsiderGuide guide,
    required String query,
    required String destination,
  }) {
    final city = destination.split(',').first.trim().toLowerCase();
    final cityHit = guide.destination.toLowerCase().contains(city) ||
        city.contains(guide.destination.toLowerCase());
    if (query.trim().isEmpty) {
      return cityHit ? 96 : 82;
    }

    final qTokens = tokenize(query);
    final docText = '${guide.destination} ${guide.title} ${guide.summary} ${guide.actionAdvice} ${guide.tags.join(' ')}';
    final dTokens = tokenize(docText);
    if (qTokens.isEmpty || dTokens.isEmpty) return cityHit ? 90 : 75;

    final qFreq = <String, double>{};
    for (var i = 0; i < qTokens.length; i++) {
      qFreq[qTokens[i]] = (qFreq[qTokens[i]] ?? 0) + 1.0;
      if (i + 1 < qTokens.length) {
        final bg = '${qTokens[i]}_${qTokens[i + 1]}';
        qFreq[bg] = (qFreq[bg] ?? 0) + 0.7;
      }
    }

    final dFreq = <String, double>{};
    for (var i = 0; i < dTokens.length; i++) {
      dFreq[dTokens[i]] = (dFreq[dTokens[i]] ?? 0) + 1.0;
      if (i + 1 < dTokens.length) {
        final bg = '${dTokens[i]}_${dTokens[i + 1]}';
        dFreq[bg] = (dFreq[bg] ?? 0) + 0.7;
      }
    }

    var dot = 0.0;
    var normQ = 0.0;
    var normD = 0.0;
    qFreq.forEach((k, v) {
      normQ += v * v;
      if (dFreq.containsKey(k)) {
        dot += v * dFreq[k]!;
      }
    });
    dFreq.forEach((_, v) => normD += v * v);

    final cosine = (normQ == 0 || normD == 0) ? 0.0 : dot / (math.sqrt(normQ) * math.sqrt(normD));
    final hay = docText.toLowerCase();
    var hits = 0;
    for (final w in qTokens) {
      if (hay.contains(w)) hits++;
    }
    final lexical = hits / qTokens.length;
    final hybrid = (cosine * 0.52) + (lexical * 0.38) + (cityHit && (cosine > 0 || hits > 0) ? 0.10 : 0.0);
    return (hybrid * 100).round().clamp(0, 99);
  }

  static bool isCasualNonTravelInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return true;
    final hasAmount = RegExp(r'\d{2,}').hasMatch(trimmed);
    final hasLinkOrUpi = RegExp(r'upi://|@[a-z]{2,}|https?://|\.(com|in|xyz|apk|ly)\b', caseSensitive: false)
        .hasMatch(trimmed);
    final hasHint = RegExp(
      r'\b(scam|fraud|upi|qr|pin|otp|refund|collect|pay|paytm|gpay|phonepe|aadhar|aadhaar|passport|pan|license|dl|id|advance|deposit|token|cash|bill|receipt|gst|vip|backdoor|bypass|agent|tout|pass|darshan|ticket|permit|scooter|activa|scooty|bike|cab|taxi|auto|rickshaw|boat|shikara|houseboat|rafting|paragliding|gondola|hotel|villa|hostel|stay|room|booking|rent|rental|price|rate|quote|fare|charge|inr|rs|rupee|goa|manali|ujjain|jaipur|udaipur|ladakh|leh|kerala|rishikesh|kashmir|shimla|varanasi|mahakal)\b',
      caseSensitive: false,
    ).hasMatch(trimmed);
    if (hasAmount || hasLinkOrUpi || hasHint) return false;
    if (RegExp(r'^(?:hi+|hello+|hey+|hlo+|kkrh|hlw|ok+|okay|okh|hmm+|lol|bro|bhai|haan|ha|nahi|na|bye|gm|gn|thanks?|thx|test|testing|asdf|qwerty|\W+)$',
            caseSensitive: false)
        .hasMatch(trimmed)) {
      return true;
    }
    return tokenize(trimmed).length <= 2;
  }

  static List<({InsiderGuide guide, int matchPercent})> retrieveTopGuides({
    required List<InsiderGuide> guides,
    required String query,
    required String destination,
    String? typeFilter,
    int limit = 4,
    int minMatchPercent = 12,
  }) {
    final hasQuery = query.trim().isNotEmpty;
    final scored = guides
        .where((g) => typeFilter == null || typeFilter == 'ALL' || g.type == typeFilter)
        .map((g) => (
              guide: g,
              matchPercent: computeSemanticScore(
                guide: g,
                query: query,
                destination: destination,
              ),
            ))
        .where((item) => !hasQuery || item.matchPercent >= minMatchPercent)
        .toList()
      ..sort((a, b) => b.matchPercent.compareTo(a.matchPercent));
    return scored.take(limit).toList();
  }

  static List<double> _extractAmounts(String text) {
    final amounts = <double>[];
    final rupeePattern = RegExp(r'(?:₹|rs\.?|inr)\s*(\d+(?:,\d{3})*(?:\.\d+)?)\s*(k)?', caseSensitive: false);
    for (final m in rupeePattern.allMatches(text)) {
      final base = double.tryParse((m.group(1) ?? '').replaceAll(',', ''));
      if (base != null && base > 0) {
        amounts.add(m.group(2) != null ? base * 1000 : base);
      }
    }
    if (amounts.isEmpty) {
      for (final m in RegExp(r'\b(\d{3,6})\b').allMatches(text)) {
        final n = double.tryParse(m.group(1) ?? '');
        if (n != null && n >= 50 && n <= 200000 && !(n >= 2020 && n <= 2030)) {
          amounts.add(n);
        }
      }
    }
    return amounts;
  }

  static ({String? vpa, String? payee, double? amount}) _parseUpi(String text) {
    final uriMatch = RegExp(r'upi://pay\?[^\s]+', caseSensitive: false).firstMatch(text);
    if (uriMatch != null) {
      final parsed = Uri.tryParse(uriMatch.group(0)!);
      if (parsed != null) {
        final pa = parsed.queryParameters['pa']?.trim();
        final pn = parsed.queryParameters['pn']?.trim();
        final am = double.tryParse(parsed.queryParameters['am'] ?? '');
        return (
          vpa: (pa != null && pa.isNotEmpty) ? pa : null,
          payee: (pn != null && pn.isNotEmpty) ? pn : null,
          amount: (am != null && am > 0) ? am : null,
        );
      }
    }
    final vpaMatch = RegExp(r'\b([a-z0-9._-]{2,}@[a-z]{2,})\b', caseSensitive: false).firstMatch(text);
    return (vpa: vpaMatch?.group(1), payee: null, amount: null);
  }

  static ScamRagAnalysisResult analyzeLocal({
    required String text,
    required String destination,
    required List<InsiderGuide> guides,
  }) {
    final raw = text.trim();
    final lower = raw.toLowerCase();
    final cityTariffs = tariffsForCity(destination);
    if (isCasualNonTravelInput(raw)) {
      return ScamRagAnalysisResult(
        riskScore: 0,
        verdict: 'NO THREAT SIGNAL · ENTER QUOTE / MSG',
        destination: destination,
        breakdown: const ScamRiskBreakdown(payment: 0, pricing: 0, identity: 0, touting: 0),
        entities: const ExtractedThreatEntities(),
        redFlags: const [
          'Please enter a driver quote, UPI link, or message to scan.',
        ],
        safetyActions: const [
          'Example: "Scooter ₹1500/day + leave original Aadhar card" or paste a UPI QR payload.',
        ],
        counterScriptEn: 'Verification tip: Paste an actual vendor quote, UPI link, or message to analyze.',
        counterScriptHi: 'Tip: Scan karne ke liye kisi driver ka rate, rental rule, UPI link ya message paste karein.',
        cyberReportTemplate: 'No threat scan performed for casual/non-travel input: "$raw".',
        citations: const [],
        tariffs: cityTariffs,
        engineLabel: 'Hybrid Vector RAG · Input Guard',
      );
    }
    final upi = _parseUpi(raw);
    final amounts = _extractAmounts(raw);
    final quoted = upi.amount ?? (amounts.isNotEmpty ? amounts.first : null);
    final urls = RegExp(r'https?://[^\s]+|\b[a-z0-9-]+\.(?:com|in|xyz|top|apk|ly|co)\b[^\s]*', caseSensitive: false)
        .allMatches(raw)
        .map((m) => m.group(0)!)
        .toList();

    final pool = [...cityTariffs, ..._defaultTariffs];
    TariffBenchmarkItem? matchedBench;
    for (final b in pool) {
      if (b.keywords.any((kw) => lower.contains(kw))) {
        matchedBench = b;
        break;
      }
    }

    int paymentRisk = 5;
    int pricingRisk = 5;
    int identityRisk = 5;
    int toutingRisk = 5;
    final redFlags = <String>[];
    final safetyActions = <String>[];

    if (RegExp(r'\b(aadhar|aadhaar|passport|pan card|original id|original document|driving license)\b').hasMatch(lower)) {
      identityRisk = 92;
      redFlags.add('Demands original Govt ID (Aadhaar/Passport/DL) — high identity theft & deposit-blackmail risk.');
      safetyActions.add('Share only UIDAI Masked Aadhaar (last 4 digits) or watermarked DigiLocker copy.');
    }

    if (RegExp(r'\b(pin|otp|refund|cashback|receive money|collect request|scan to receive)\b').hasMatch(lower)) {
      paymentRisk = math.max(paymentRisk, 96);
      redFlags.add('UPI Refund/PIN Trap — you NEVER enter UPI PIN or scan QR to receive money.');
      safetyActions.add('Reject collect request immediately and report handle on 1930 Cyber Helpline.');
    }
    if (RegExp(r'\b(advance|deposit|qr|upi link|token|booking amount|paytm now|urgent|last slot)\b').hasMatch(lower) ||
        upi.vpa != null) {
      paymentRisk = math.max(paymentRisk, upi.vpa != null ? 78 : 70);
      redFlags.add(
        upi.vpa != null
            ? 'Requests upfront UPI payment to "${upi.vpa}" before physical/counter verification.'
            : 'Pressures for upfront UPI/QR advance before physical verification.',
      );
      safetyActions.add('Pay only after inspecting vehicle/room or via verified GST portal.');
    }
    if (RegExp(r'\b(cash only|no bill|no receipt|meter broken|without gst)\b').hasMatch(lower)) {
      paymentRisk = math.max(paymentRisk, 62);
      redFlags.add('Refuses official meter or GST receipt — eliminates dispute proof.');
      safetyActions.add('Insist on itemized receipt or switch to official metered/app transit.');
    }

    if (RegExp(r'\b(vip|backdoor|bypass|agent|special pass|no queue|shortcut|closed today)\b').hasMatch(lower)) {
      toutingRisk = math.max(toutingRisk, 86);
      redFlags.add('Claims unofficial "VIP/bypass" or says official counter is closed — common tout scam.');
      safetyActions.add('Check real status directly at official govt kiosk or portal.');
    }
    if (urls.any((u) => RegExp(r'\.(apk|xyz|top|click)|bit\.ly|tinyurl|wa\.me', caseSensitive: false).hasMatch(u))) {
      toutingRisk = math.max(toutingRisk, 92);
      redFlags.add('Suspicious shortlink/APK URL (${urls.first}) — phishing or malware risk.');
      safetyActions.add('Do NOT open unverified shortlinks or install external APKs.');
    }

    int? overchargePct;
    String? fairRange;
    if (matchedBench != null) {
      fairRange = matchedBench.fairRate;
      if (quoted != null && matchedBench.maxInr > 0 && quoted > matchedBench.maxInr) {
        overchargePct = (((quoted - matchedBench.maxInr) / matchedBench.maxInr) * 100).round();
        pricingRisk = (35 + (overchargePct * 0.45).round()).clamp(40, 95);
        redFlags.add(
          'Quoted ₹${quoted.toStringAsFixed(0)} for ${matchedBench.item} is +$overchargePct% above fair ${matchedBench.authority} rate ($fairRange).',
        );
        safetyActions.add('Negotiate around $fairRange or book via ${matchedBench.authority}.');
      } else if (quoted != null && matchedBench.maxInr == 0 && quoted > 250) {
        overchargePct = 100;
        pricingRisk = 88;
        redFlags.add('Official ${matchedBench.item} is Free/₹250 max; ₹${quoted.toStringAsFixed(0)} is tout markup.');
      }
    } else if (quoted != null &&
        quoted >= 1500 &&
        RegExp(r'\b(scooter|auto|cab|taxi|pass|darshan|boat)\b').hasMatch(lower)) {
      pricingRisk = 65;
      redFlags.add('Quoted ₹${quoted.toStringAsFixed(0)} looks elevated — verify union tariff board.');
    }

    final citations = retrieveTopGuides(
      guides: guides,
      query: raw,
      destination: destination,
      limit: 3,
    );

    final maxAxis = [paymentRisk, pricingRisk, identityRisk, toutingRisk].reduce(math.max);
    final avgAxis = (paymentRisk + pricingRisk + identityRisk + toutingRisk) / 4.0;
    final riskScore = ((maxAxis * 0.62) + (avgAxis * 0.38)).round().clamp(12, 99);

    final verdict = riskScore >= 82
        ? 'CRITICAL SCAM ALERT'
        : (riskScore >= 64
            ? 'HIGH SCAM RISK'
            : (riskScore >= 40 ? 'MODERATE CAUTION' : 'LOW RISK · VERIFY RECEIPT'));

    if (redFlags.isEmpty) {
      redFlags.add('No major scam signatures triggered — still confirm official tariff board & GST bill.');
    }
    if (safetyActions.isEmpty) {
      safetyActions.add('Record a quick 360° condition video for rentals and keep digital payment proof.');
    }

    final scriptEn = riskScore >= 65
        ? 'Counter-script: "I only book via the official counter / verified app with an itemized GST receipt, and I can only share Masked Aadhaar (no original ID handover)."'
        : 'Verification check: "Please show the official tariff card and confirm the final price with taxes before proceeding."';

    final scriptHi = riskScore >= 65
        ? 'Hinglish reply: "Bhaiya main sirf official counter / app se GST bill ke saath book karta hoon, aur original Aadhaar nahi sirf Masked copy hi dunga."'
        : 'Hinglish check: "Bhaiya pehle official rate card dikha dijiye aur final bill tax ke saath confirm kar dijiye."';

    final report = [
      'TRAVORA SCAM / CYBER INCIDENT BRIEF ($destination)',
      'Risk Score: $riskScore% ($verdict)',
      if (quoted != null) 'Quoted Amount: INR ${quoted.toStringAsFixed(0)}',
      if (upi.vpa != null) 'Suspicious UPI VPA: ${upi.vpa}${upi.payee != null ? ' (${upi.payee})' : ''}',
      if (urls.isNotEmpty) 'Suspicious Links: ${urls.join(', ')}',
      'Observed Text: "$raw"',
      'Key Flags: ${redFlags.join(' | ')}',
      'Helplines: 1930 (Cyber/UPI) · 1363 (Tourist) · 112 (Emergency)',
    ].join('\n');

    return ScamRagAnalysisResult(
      riskScore: riskScore,
      verdict: verdict,
      destination: destination,
      breakdown: ScamRiskBreakdown(
        payment: paymentRisk,
        pricing: pricingRisk,
        identity: identityRisk,
        touting: toutingRisk,
      ),
      entities: ExtractedThreatEntities(
        quotedAmount: quoted,
        matchedItem: matchedBench?.item,
        fairRange: fairRange,
        overchargePercent: overchargePct,
        upiVpa: upi.vpa,
        upiPayee: upi.payee,
        urls: urls,
      ),
      redFlags: redFlags,
      safetyActions: safetyActions,
      counterScriptEn: scriptEn,
      counterScriptHi: scriptHi,
      cyberReportTemplate: report,
      citations: citations,
      tariffs: cityTariffs,
      engineLabel: 'On-Device Hybrid Vector RAG + Tariff Engine',
    );
  }

  static RagGroundedAnswerResult askLocal({
    required String query,
    required String destination,
    required List<InsiderGuide> guides,
    String? typeFilter,
  }) {
    final tariffs = tariffsForCity(destination);
    if (isCasualNonTravelInput(query)) {
      return RagGroundedAnswerResult(
        query: query,
        destination: destination,
        confidence: 0,
        answer:
            'Please ask a specific travel, scam, permit, or fair-tariff question for $destination (for example: "scooter deposit rule" or "official darshan pass").',
        citations: const [],
        tariffs: tariffs,
        sourceLabel: 'On-Device Hybrid Vector RAG · Input Guard',
      );
    }

    final citations = retrieveTopGuides(
      guides: guides,
      query: query,
      destination: destination,
      typeFilter: typeFilter,
      limit: 3,
    );
    final confidence = citations.isEmpty ? 0 : citations.first.matchPercent;

    if (citations.isEmpty) {
      return RagGroundedAnswerResult(
        query: query,
        destination: destination,
        confidence: confidence,
        answer:
            'No exact local doc matched "$query" for $destination. Never surrender original ID, insist on GST bills, and check ${tariffs.first.authority}.',
        citations: const [],
        tariffs: tariffs,
        sourceLabel: 'On-Device Hybrid Vector RAG',
      );
    }

    final lines = <String>[];
    for (var i = 0; i < citations.length; i++) {
      final g = citations[i].guide;
      lines.add('[${i + 1}] ${g.title} (${g.destination}): ${g.summary} → Action: ${g.actionAdvice}');
    }

    return RagGroundedAnswerResult(
      query: query,
      destination: destination,
      confidence: confidence,
      answer: lines.join('\n\n'),
      citations: citations,
      tariffs: tariffs,
      sourceLabel: 'On-Device Hybrid Vector RAG',
    );
  }

  /// Checks whether a logged Split expense exceeds the city's fair market tariff.
  static ({int overchargePercent, String fairRange, String item})? checkExpenseFairness({
    required TripExpense expense,
    required String destination,
  }) {
    if (expense.isSettlement || expense.isPoolDeposit || expense.amount <= 0) {
      return null;
    }
    final lower = '${expense.title} ${expense.place}'.toLowerCase();
    final tariffs = tariffsForCity(destination);
    TariffBenchmarkItem? match;
    for (final t in tariffs) {
      if (t.keywords.any((kw) => lower.contains(kw))) {
        match = t;
        break;
      }
    }
    if (match == null || match.maxInr <= 0) return null;

    // Account for multi-quantity rentals/tickets like "(4 Bikes)" or "2x"
    double qty = 1.0;
    final qtyMatch = RegExp(r'(\d+)\s*(?:bikes?|scooters?|persons?|tickets?|x\b)', caseSensitive: false).firstMatch(lower);
    if (qtyMatch != null) {
      qty = (double.tryParse(qtyMatch.group(1) ?? '1') ?? 1.0).clamp(1.0, 20.0);
    } else if (match.unit.contains('person') && expense.splitAmong.length > 1) {
      qty = expense.splitAmong.length.toDouble();
    }

    final perUnit = expense.amount / qty;
    if (perUnit <= match.maxInr * 1.25) return null; // allow 25% tolerance for peak/night
    final pct = (((perUnit - match.maxInr) / match.maxInr) * 100).round();
    if (pct < 25) return null;

    return (
      overchargePercent: pct,
      fairRange: match.fairRate,
      item: match.item,
    );
  }

  /// Parses a scanned Merchant UPI QR payload (`upi://pay?pa=...&pn=...&am=...`).
  static ({String? vpa, String? merchantName, double? amount, String? note}) parseMerchantUpiQr(String raw) {
    final parsed = _parseUpi(raw);
    String? note;
    final uriMatch = RegExp(r'upi://pay\?[^\s]+', caseSensitive: false).firstMatch(raw);
    if (uriMatch != null) {
      note = Uri.tryParse(uriMatch.group(0)!)?.queryParameters['tn']?.trim();
    }
    return (
      vpa: parsed.vpa,
      merchantName: parsed.payee,
      amount: parsed.amount,
      note: (note != null && note.isNotEmpty) ? note : null,
    );
  }
}
