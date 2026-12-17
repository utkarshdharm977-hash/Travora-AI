import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/live_weather_service.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';

class AiChatMessage {
  const AiChatMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.sourceLabel,
    required this.timestamp,
    this.isError = false,
  });

  final String id;
  final bool isUser;
  final String text;
  final String sourceLabel;
  final DateTime timestamp;
  final bool isError;
}

class AppAiContext {
  const AppAiContext({
    required this.user,
    required this.trip,
    required this.expenses,
    required this.packingItems,
    required this.bookings,
    required this.guides,
    this.backendBaseUrl = '',
  });

  final AppUser user;
  final TripPlan trip;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final List<TripBooking> bookings;
  final List<InsiderGuide> guides;
  final String backendBaseUrl;

  String toCompactSummary() {
    final totalSpent = expenses
        .where((e) => !e.isSettlement)
        .fold<double>(0, (sum, e) => sum + e.amount);
    final transfers = SettlementEngine.calculateMinTransfers(
      members: trip.members,
      expenses: expenses,
    );
    final transferStr = transfers.isEmpty
        ? 'All settled'
        : transfers.map((t) => '${t.from}->${t.to}: Rs ${t.amount.round()}').join('; ');
    final activitiesStr = trip.activities
        .take(10)
        .map((a) => 'Day ${a.day} (${a.timeSlot}): ${a.title} @ ${a.location} [Rs ${a.estimatedCost.round()}]')
        .join(' | ');
    final bookingsStr = bookings
        .take(8)
        .map((b) => '${b.type.label}: ${b.title} (${b.provider}, PNR ${b.pnrOrRef}, ${b.status})')
        .join(' | ');
    final packedCount = packingItems.where((p) => p.checked).length;

    final expensesStr = expenses
        .where((e) => !e.isSettlement)
        .take(10)
        .map((e) => '${e.title} Rs ${e.amount.round()} paid by ${e.paidBy} (split: ${e.splitAmong.join(", ")})')
        .join(' | ');
    final packingStr = packingItems
        .take(15)
        .map((p) => '${p.name}[${p.checked ? "packed" : "pending"}]')
        .join(', ');
    final guidesStr = guides
        .take(6)
        .map((g) => '${g.destination}: ${g.title} — ${g.actionAdvice}')
        .join(' | ');

    return [
      'App: Travora AI (TripCraft AI) — Smart Group Travel & Companion App.',
      'App Modules: (1) Home/Explore: destination carousel, search bar Q&A, voice trip prompt, profile & role switcher (Organizer/Member/Guest); (2) Itinerary: day-wise activities, real Wikimedia photos/videos, Storm Shield weather auto-swap Day 2 outdoor->indoor; (3) Bookings: ticket vault, QR/Barcode scanner, SMS/PNR parser, weather packing checklist; (4) Split & UPI: natural language expense parser, Min-Cashflow settlement graph, 1-Tap UPI QR; (5) Scam RAG: scam/fare risk analyzer, fair city rates, vector insider guides; (6) AI Chat + n8n & MCP Hub: Universal AI, 5 MCP tools (get_trip_itinerary, add_trip_expense, calculate_min_settlement, replan_weather_conflict, update_packing_checklist), WhatsApp webhook & Safe Return Check-In SOS timer (112/1363/1930).',
      'User: ${user.name} | Role: ${user.role.label} | UPI: ${user.upiHandle} | WhatsApp: ${user.formattedPhone}',
      'Active Trip: ${trip.destination} (${trip.days} days, Vibe: ${trip.vibe}, Stay: ${trip.stayName}, Airport: ${trip.airportCode}, Budget: Rs ${trip.totalBudget.round()}, Spent: Rs ${totalSpent.round()}, Remaining: Rs ${(trip.totalBudget - totalSpent).round()}, Members: ${trip.members.join(", ")})',
      'Weather: ${trip.weatherStatus} (Risk ${trip.weatherRiskScore}/100, Storm Shield active: ${trip.isDisruptionActive})',
      'Itinerary: $activitiesStr',
      'Expenses: $expensesStr',
      'Min-Cashflow Settlements: $transferStr',
      'Bookings (${bookings.length}): $bookingsStr',
      'Packing ($packedCount/${packingItems.length} packed): $packingStr',
      'Scam RAG Guides: $guidesStr',
    ].join('\n');
  }
}

class AiAssistantService {
  static const String _envGeminiKey =
      String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');
  static const String _envOpenAiKey =
      String.fromEnvironment('OPENAI_API_KEY', defaultValue: '');
  static const String _envGroqKey =
      String.fromEnvironment('GROQ_API_KEY', defaultValue: '');

  static String _runtimeProvider = 'auto'; // 'auto' | 'gemini' | 'openai' | 'groq'
  static String _runtimeApiKey = '';

  static String get runtimeProvider => _runtimeProvider;
  static String get runtimeApiKey => _runtimeApiKey;

  static bool get hasLlmKey => _effectiveKeyAndProvider() != null;

  static String get activeEngineBadge {
    final cfg = _effectiveKeyAndProvider();
    if (cfg == null) return 'App + Web AI';
    switch (cfg.provider) {
      case 'gemini':
        return 'Gemini + App AI';
      case 'groq':
        return 'Groq + App AI';
      default:
        return 'OpenAI + App AI';
    }
  }

  static void configureLlm({
    required String provider,
    required String apiKey,
  }) {
    _runtimeProvider = provider.trim().toLowerCase();
    _runtimeApiKey = apiKey.trim();
  }

  static ({String provider, String apiKey})? _effectiveKeyAndProvider() {
    if (_runtimeApiKey.isNotEmpty) {
      var prov = _runtimeProvider;
      if (prov == 'auto') {
        if (_runtimeApiKey.startsWith('AIza') || _runtimeApiKey.startsWith('AQ.')) {
          prov = 'gemini';
        } else if (_runtimeApiKey.startsWith('gsk_')) {
          prov = 'groq';
        } else {
          prov = 'openai';
        }
      }
      return (provider: prov, apiKey: _runtimeApiKey);
    }
    if (_envGeminiKey.isNotEmpty) return (provider: 'gemini', apiKey: _envGeminiKey);
    if (_envGroqKey.isNotEmpty) return (provider: 'groq', apiKey: _envGroqKey);
    if (_envOpenAiKey.isNotEmpty) return (provider: 'openai', apiKey: _envOpenAiKey);
    return null;
  }

  static Future<AiChatMessage> ask({
    required String query,
    required AppAiContext context,
    List<AiChatMessage> history = const [],
    bool voiceReply = false,
    http.Client? client,
  }) async {
    final trimmed = query.trim();
    final now = DateTime.now();
    if (trimmed.isEmpty) {
      return AiChatMessage(
        id: 'ai-${now.microsecondsSinceEpoch}',
        isUser: false,
        text: 'Kuch bhi poochiye — apni trip, split/UPI, bookings, app features, ya duniya ka koi bhi general sawal!',
        sourceLabel: 'Travora AI',
        timestamp: now,
      );
    }

    final activeClient = client ?? http.Client();
    final shouldClose = client == null;

    try {
      // 1. Instant local exact answers for math / unit conversion / date-time
      final quickLocal = _trySolveMathUnitsOrTime(trimmed);
      if (quickLocal != null) {
        return AiChatMessage(
          id: 'ai-${now.microsecondsSinceEpoch}',
          isUser: false,
          text: quickLocal.text,
          sourceLabel: quickLocal.source,
          timestamp: now,
        );
      }

      // 2. If a real LLM key (Gemini / Groq / OpenAI) is configured, use it with full live App Context first!
      final llmCfg = _effectiveKeyAndProvider();
      if (llmCfg != null) {
        final llmReply = await _askConfiguredLlm(
          provider: llmCfg.provider,
          apiKey: llmCfg.apiKey,
          query: trimmed,
          context: context,
          history: history,
          voiceReply: voiceReply,
          client: activeClient,
        );
        if (llmReply != null && llmReply.isNotEmpty) {
          return AiChatMessage(
            id: 'ai-${now.microsecondsSinceEpoch}',
            isUser: false,
            text: llmReply,
            sourceLabel: llmCfg.provider == 'gemini'
                ? 'Gemini AI'
                : (llmCfg.provider == 'groq' ? 'Groq LLM' : 'OpenAI'),
            timestamp: now,
          );
        }
      }

      // 3. Backend AI (Gemini / Groq / OpenAI) with full live App Context when connected
      if (context.backendBaseUrl.trim().isNotEmpty) {
        final backendReply = await _tryBackendAiChat(
          backendBaseUrl: context.backendBaseUrl,
          query: trimmed,
          context: context,
          client: activeClient,
        );
        if (backendReply != null) {
          return AiChatMessage(
            id: 'ai-${now.microsecondsSinceEpoch}',
            isUser: false,
            text: backendReply.text,
            sourceLabel: backendReply.source,
            timestamp: now,
          );
        }
      }

      // 4. App-related & Live Trip State questions (100% accurate live data fallback!)
      final appAnswer = _tryAnswerAppAndTripQuestion(trimmed, context);
      if (appAnswer != null) {
        return AiChatMessage(
          id: 'ai-${now.microsecondsSinceEpoch}',
          isUser: false,
          text: appAnswer.text,
          sourceLabel: appAnswer.source,
          timestamp: now,
        );
      }

      // 5. Conversational greetings / small-talk
      final greetingReply = _tryGreetingOrMeta(trimmed, context);
      if (greetingReply != null) {
        return AiChatMessage(
          id: 'ai-${now.microsecondsSinceEpoch}',
          isUser: false,
          text: greetingReply,
          sourceLabel: 'Travora AI',
          timestamp: now,
        );
      }

      // 6. Live external / world knowledge (Open-Meteo Weather, Nominatim Places, Dictionary, DuckDuckGo, Wikipedia)
      final worldReply = await _answerExternalWorldQuestion(
        query: trimmed,
        context: context,
        client: activeClient,
      );
      return AiChatMessage(
        id: 'ai-${now.microsecondsSinceEpoch}',
        isUser: false,
        text: worldReply.text,
        sourceLabel: worldReply.source,
        timestamp: now,
      );
    } finally {
      if (shouldClose) activeClient.close();
    }
  }

  // =========================================================================
  // 1. MATH, UNIT CONVERSIONS & DATE/TIME
  // =========================================================================
  static ({String text, String source})? _trySolveMathUnitsOrTime(String raw) {
    final lower = raw.toLowerCase().trim();

    // Percentage: e.g. "15% of 2400"
    final pctMatch = RegExp(r'^(\d+(?:\.\d+)?)\s*%\s*(?:of|ka)\s*(\d+(?:\.\d+)?)\s*\??$')
        .firstMatch(lower);
    if (pctMatch != null) {
      final p = double.parse(pctMatch.group(1)!);
      final base = double.parse(pctMatch.group(2)!);
      final ans = (p / 100.0) * base;
      return (
        text: '**${_fmtNum(p)}% of ${_fmtNum(base)} = ${_fmtNum(ans)}**',
        source: 'Math Solver',
      );
    }

    // Unit conversion: km <-> miles, c <-> f, kg <-> lbs
    final unitMatch = RegExp(
      r'^(?:convert\s+)?(\d+(?:\.\d+)?)\s*(km|kms|kilometer|kilometers|mi|mile|miles|c|celsius|f|fahrenheit|kg|kilogram|lbs|lb|pound|pounds)\s+(?:to|in|into|me|mein)\s+(km|kms|kilometer|kilometers|mi|mile|miles|c|celsius|f|fahrenheit|kg|kilogram|lbs|lb|pound|pounds)\s*\??$',
    ).firstMatch(lower);
    if (unitMatch != null) {
      final val = double.parse(unitMatch.group(1)!);
      final from = unitMatch.group(2)!;
      final to = unitMatch.group(3)!;
      final converted = _convertUnit(val, from, to);
      if (converted != null) {
        return (
          text: '**${_fmtNum(val)} $from = ${_fmtNum(converted)} $to**',
          source: 'Unit Converter',
        );
      }
    }

    // Date / Day / Time queries
    if (RegExp(r'\b(today date|aaj ki date|what is the date|aaj kya date|what day is today|aaj kaun sa din|current time|abhi kitne baje)\b')
        .hasMatch(lower)) {
      final now = DateTime.now();
      const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final dayName = weekdays[now.weekday - 1];
      final dateStr = '${now.day} ${months[now.month - 1]} ${now.year}';
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      return (
        text: '📅 **$dayName, $dateStr**\n🕒 Local device time: **$hh:$mm**',
        source: 'Device Clock',
      );
    }

    // Arithmetic expression (must contain digits & operators, or sqrt)
    var exprCandidate = lower
        .replaceAll(RegExp(r'\b(what is|calculate|solve|kitna hota hai|kitna hoga|equals|=|\?)\b'), '')
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .trim();
    if (RegExp(r'^[\d\s+\-*/^().%sqrt]+$').hasMatch(exprCandidate) &&
        RegExp(r'[\+\-\*/\^]|sqrt').hasMatch(exprCandidate) &&
        RegExp(r'\d').hasMatch(exprCandidate)) {
      try {
        final result = _MathParser(exprCandidate).parse();
        if (result.isFinite) {
          return (
            text: '🧮 **$exprCandidate = ${_fmtNum(result)}**',
            source: 'Math Solver',
          );
        }
      } catch (_) {}
    }

    return null;
  }

  static double? _convertUnit(double v, String from, String to) {
    bool isKm(String u) => u.startsWith('km') || u.startsWith('kilometer');
    bool isMi(String u) => u == 'mi' || u.startsWith('mile');
    bool isC(String u) => u == 'c' || u == 'celsius';
    bool isF(String u) => u == 'f' || u == 'fahrenheit';
    bool isKg(String u) => u == 'kg' || u == 'kilogram';
    bool isLb(String u) => u.startsWith('lb') || u.startsWith('pound');

    if (isKm(from) && isMi(to)) return v * 0.621371;
    if (isMi(from) && isKm(to)) return v / 0.621371;
    if (isC(from) && isF(to)) return (v * 9 / 5) + 32;
    if (isF(from) && isC(to)) return (v - 32) * 5 / 9;
    if (isKg(from) && isLb(to)) return v * 2.20462;
    if (isLb(from) && isKg(to)) return v / 2.20462;
    return null;
  }

  static String _fmtNum(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-9) {
      return v.round().toString();
    }
    return v.toStringAsFixed(4).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  // =========================================================================
  // 2. LIVE APP & TRIP-CONTEXT ANSWERS
  // =========================================================================
  static ({String text, String source})? _tryAnswerAppAndTripQuestion(
    String raw,
    AppAiContext ctx,
  ) {
    final q = raw.toLowerCase().trim();
    final city = ctx.trip.destination.split(',').first.trim();

    // Strong app-specific keyword detection
    final mentionsAppName = RegExp(
      r'\b(travora|tripcraft|this app|is app|ye app|yeh app|app me|app mein|app ke|app ka|app ki|app kaise|features?|tabs?)\b',
    ).hasMatch(q);

    final mentionsAppModule = RegExp(
      r'\b(storm shield|scam rag|scam shield|scam detector|mcp|n8n|safe check|sos timer|night sos|upi pay|min cashflow|minimum cashflow|ticket scanner|qr scan|sms parse|rag guide|insider guide|packing checklist|packing list|organizer|member role|guest role|role switch|whatsapp alert)\b',
    ).hasMatch(q);

    final mentionsPersonalTrip = RegExp(
      r'\b(my trip|mera trip|mere trip|hamara trip|current trip|active trip|my itinerary|mera itinerary|current itinerary|active itinerary|mera plan|my plan|(?:my|mera|mere|hamara|current|active)\s+trip\s+plan|my expense|mere expense|my expenses|total spent|kitna kharcha|kharcha|hisab|who owes|kisne kisko|kisko dena|split\s*&?\s*upi|split tab|expense split|split bill|split money|mera split|my split|split kaise|my budget|mera budget|remaining budget|trip budget|my booking|mere booking|my bookings|my ticket|mere ticket|pnr|my packing|mere packing|kya pack|my profile|mera profile|my role|my upi|mera upi|mera number|day\s*[1-7]\s*(?:plan|itinerary|activities|kya))\b',
    ).hasMatch(q);

    final isErrorQuery = RegExp(
      r'^(error:|bug:)|\b(app error|app crash|upi fail|upi failed|payment failed|n8n fail|n8n failed|webhook fail|not working in app|app not working)\b',
    ).hasMatch(q);

    if (!mentionsAppName && !mentionsAppModule && !mentionsPersonalTrip && !isErrorQuery) {
      // Also check if user asks about scam in current trip destination
      if (RegExp(r'\b(scam|fraud|fare|fair price|overcharge|tout)\b').hasMatch(q)) {
        return _buildScamRagAnswer(q, ctx, city);
      }
      return null;
    }

    // Error / Troubleshooting
    if (isErrorQuery) {
      if (q.contains('upi') || q.contains('pay') || q.contains('split')) {
        return (
          text: '🛠️ **Travora Troubleshooter · Split & UPI**\n'
              '1. Receiver ka UPI ID verify karein (e.g. `name@okaxis` / `@ybl`).\n'
              '2. Amount ₹1 – ₹1,00,000 ke beech rakhein.\n'
              '3. Agar UPI deep-link phone me open na ho (e.g. emulator me UPI app na ho), toh QR Code scan karein ya **"Mark Settled"** tap karein.',
          source: 'App Support',
        );
      }
      if (q.contains('n8n') || q.contains('webhook') || q.contains('whatsapp') || q.contains('backend')) {
        return (
          text: '🛠️ **Travora Troubleshooter · n8n & Backend**\n'
              '1. Verify karein n8n workflow Published hai (`/webhook/tripcraft-event`).\n'
              '2. Neeche **Live n8n & Backend Bridge** me URL check karke **Ping** tap karein.\n'
              '3. Agar WhatsApp cloud gateway down ho, toh har reply par **"Open in WhatsApp"** fallback button ready rehta hai.',
          source: 'App Support',
        );
      }
      return (
        text: '🛠️ **Travora App Troubleshooter**\n'
            'Aapka issue note kar liya: `"$raw"`\n'
            '• **Offline-First**: Itinerary, Split & UPI, Ticket Vault aur Scam RAG bina server ke bhi 100% kaam karte hain.\n'
            '• **Weather/Media**: Live internet check karein.\n'
            '• **Role Check**: Agar edit button disabled hai, toh Home screen top-left menu se role **Organizer** par switch karein.',
        source: 'App Support',
      );
    }

    // Split / Expenses / Who owes whom / UPI
    if (RegExp(r'\b(split|upi|owe|owes|settlement|kharcha|hisab|expense|expenses|kisne|kisko|budget|spent)\b')
        .hasMatch(q)) {
      final totalSpent = ctx.expenses
          .where((e) => !e.isSettlement)
          .fold<double>(0, (sum, e) => sum + e.amount);
      final remaining = ctx.trip.totalBudget - totalSpent;
      final transfers = SettlementEngine.calculateMinTransfers(
        members: ctx.trip.members,
        expenses: ctx.expenses,
      );
      final naive = SettlementEngine.countNaivePairwiseEdges(ctx.expenses);

      final transferLines = transfers.isEmpty
          ? '• Sabhi group members ka hisab settled hai! ✅'
          : transfers
              .map((t) => '• **${t.from} → ${t.to}**: ₹${t.amount.toStringAsFixed(0)} (`${t.defaultVpa}`)')
              .join('\n');

      final recentExpenses = ctx.expenses
          .where((e) => !e.isSettlement)
          .take(4)
          .map((e) => '• ${e.title}: ₹${e.amount.toStringAsFixed(0)} (paid by ${e.paidBy})')
          .join('\n');

      return (
        text: '💸 **Live Split & Budget (${ctx.trip.destination})**\n'
            '• **Total Budget**: ₹${ctx.trip.totalBudget.round()} | **Total Spent**: ₹${totalSpent.round()} | **Remaining**: ₹${remaining.round()}\n'
            '• **Squad (${ctx.trip.members.length})**: ${ctx.trip.members.join(', ')}\n\n'
            '**Min-Cashflow Settlement** (${transfers.length} transfers vs $naive naive edges):\n$transferLines\n\n'
            '**Recent Expenses**:\n${recentExpenses.isEmpty ? '• Abhi koi expense add nahi hai.' : recentExpenses}\n\n'
            '💡 *Tip*: **Split** tab me natural text likh sakte ho jaise `"Dinner 1200 paid by Priya except Aman"` ya **UPI Pay** tap karke QR se settle kar sakte ho.',
        source: 'Live App Data',
      );
    }

    // Bookings / Tickets / PNR / Scanner
    if (RegExp(r'\b(booking|bookings|ticket|tickets|pnr|qr|scan|scanner|flight|train|stay|hotel booked)\b')
        .hasMatch(q) &&
        (mentionsAppName || mentionsAppModule || mentionsPersonalTrip || q.contains('booking') || q.contains('pnr') || q.contains('ticket'))) {
      final lines = ctx.bookings.isEmpty
          ? '• Abhi Trip Wallet me koi booking save nahi hai.'
          : ctx.bookings.take(6).map((b) {
              final expNote = b.isExpired ? ' [Expired]' : '';
              return '• **${b.type.label}**: ${b.title} (${b.provider}) · Ref: `${b.pnrOrRef}` · ${b.dateLabel}$expNote';
            }).join('\n');

      return (
        text: '🎫 **Trip Wallet & Bookings (${ctx.bookings.length} saved)**\n$lines\n\n'
            '📲 **Naya Ticket Add Karne ke liye**:\n'
            '1. Bottom bar me **Bookings** tab kholo.\n'
            '2. **Scan QR / Barcode** dabao ya **Paste SMS / PNR** me IRCTC/Flight confirmation SMS paste karo — AI auto-parse karke wallet me save kar dega!',
        source: 'Live App Data',
      );
    }

    // Packing Checklist
    if (RegExp(r'\b(pack|packing|checklist|luggage|carry)\b').hasMatch(q)) {
      final packed = ctx.packingItems.where((p) => p.checked).length;
      final pending = ctx.packingItems.where((p) => !p.checked).map((p) => '• ${p.name}${p.weatherTriggered ? ' ⛈️' : ''}').take(8).join('\n');
      return (
        text: '🎒 **Live Packing Checklist (${ctx.trip.destination})**\n'
            'Progress: **$packed / ${ctx.packingItems.length} items packed**\n\n'
            '${pending.isEmpty ? '✅ Saare items pack ho chuke hain!' : '**Remaining Items**:\n$pending'}\n\n'
            '💡 *Note*: **Bookings** tab me Weather-Triggered Packing list milti hai. Storm Shield active hone par Raincoat + Waterproof Pouch auto-add ho jata hai.',
        source: 'Live App Data',
      );
    }

    // Storm Shield / Weather Disruption in App
    if (RegExp(r'\b(storm shield|replan|weather shield|disruption|indoor alternative)\b').hasMatch(q)) {
      final swapped = ctx.trip.activities.where((a) => a.isSwappedForWeather).toList();
      final swappedText = swapped.isEmpty
          ? 'Abhi koi activity swap nahi hui hai (Storm Shield standby par hai).'
          : swapped.map((a) => '• Day ${a.day}: **${a.title}** (was *${a.originalTitle ?? "Outdoor"}*)').join('\n');

      return (
        text: '⛈️ **Storm Shield · ${ctx.trip.destination}**\n'
            '• **Weather Status**: ${ctx.trip.weatherStatus}\n'
            '• **Risk Score**: ${ctx.trip.weatherRiskScore}/100 (${ctx.trip.isDisruptionActive ? "DISRUPTION ACTIVE" : "NORMAL"})\n\n'
            '**Swapped Indoor Activities**:\n$swappedText\n\n'
            '⚙️ **Kaise chalaye**: **Itinerary** tab me **"Simulate Storm Shield"** tap karein (Organizer role required) — Day 2 ke saare outdoor spots indoor alternatives se swap ho jayenge!',
        source: 'Live App Data',
      );
    }

    // Scam RAG / Insider Guides
    if (RegExp(r'\b(scam|rag|insider|fraud|fair fare|fair price|tout)\b').hasMatch(q)) {
      return _buildScamRagAnswer(q, ctx, city);
    }

    // MCP Tools & n8n
    if (RegExp(r'\b(mcp|n8n|webhook|agent|agents)\b').hasMatch(q)) {
      return (
        text: '🤖 **n8n & MCP Architecture in Travora AI**\n'
            '• **5 Live MCP Tools** (isi screen me neeche Console me executable hain):\n'
            '  1. `get_trip_itinerary()` — Active trip summary\n'
            '  2. `add_trip_expense()` — Natural language expense add & split\n'
            '  3. `calculate_min_settlement()` — Min-Cashflow UPI graph\n'
            '  4. `replan_weather_conflict()` — Storm Shield Day 2 swap\n'
            '  5. `update_packing_checklist()` — Add/toggle packing gear\n'
            '• **n8n Cloud Bridge**: WhatsApp briefs, SOS alerts aur destination queries dispatch karta hai.',
        source: 'App Guide',
      );
    }

    // SOS / Safety
    if (RegExp(r'\b(sos|safe check|night travel|emergency|helpline)\b').hasMatch(q)) {
      return (
        text: '🚨 **Safe Return Check-In SOS**\n'
            '• Isi **AI Hub** me neeche **Safe Return Check-In SOS** card hai.\n'
            '• Aap **15m / 30m / 60m** ka Night Travel Timer set kar sakte ho — timer khatam hone se pehle **"I\'m Safe"** nahi dabaya toh group ko auto-SOS ping chala jata hai.\n'
            '• **India Helplines**: Emergency `112` · Tourist `1363` · Cyber Fraud `1930`.',
        source: 'App Guide',
      );
    }

    // User Profile
    if (RegExp(r'\b(profile|my upi|mera upi|whatsapp|switch user)\b').hasMatch(q)) {
      return (
        text: '👤 **Your Profile**\n'
            '• **Name**: ${ctx.user.name}\n'
            '• **UPI Handle**: `${ctx.user.upiHandle}`\n'
            '• **WhatsApp**: ${ctx.user.formattedPhone} (${ctx.user.whatsappAlertsEnabled ? "Alerts ON" : "Paused"})\n\n'
            'Home screen par top-right **Profile icon** se aap apna profile, photo, UPI QR ya user switch kar sakte hain.',
        source: 'Live App Data',
      );
    }

    // Itinerary / Day 1..N / Current Trip Overview
    if (RegExp(r'\b(itinerary|plan|schedule|activities|day\s*[1-7]|my trip|mera trip|mere trip|current trip)\b')
        .hasMatch(q)) {
      final dayMatch = RegExp(r'day\s*([1-7])').firstMatch(q);
      final targetDay = dayMatch != null ? int.tryParse(dayMatch.group(1)!) : null;
      final acts = targetDay != null
          ? ctx.trip.activities.where((a) => a.day == targetDay).toList()
          : ctx.trip.activities;

      final actLines = acts.isEmpty
          ? '• Is din ke liye koi activity listed nahi hai.'
          : acts.take(10).map((a) {
              final tag = a.isOutdoor ? 'Outdoor' : 'Indoor';
              return '• **Day ${a.day} (${a.timeSlot})**: ${a.title} — ${a.location} ($tag · ₹${a.estimatedCost.round()})';
            }).join('\n');

      return (
        text: '🗺️ **Active Trip: ${ctx.trip.destination}**\n'
            '• **Duration**: ${ctx.trip.days} Days | **Vibe**: ${ctx.trip.vibe}\n'
            '• **Stay**: ${ctx.trip.stayName} | **Airport**: ${ctx.trip.airportCode} | **Weather**: ${ctx.trip.weatherStatus}\n\n'
            '${targetDay != null ? '**Day $targetDay Plan**:' : '**Planned Activities**:'}\n$actLines\n\n'
            '💡 **Itinerary** tab me aap naye picnic/famous spots add kar sakte ho, real photos/videos dekh sakte ho, ya Storm Shield test kar sakte ho.',
        source: 'Live App Data',
      );
    }

    // General App Guide ("ye app kya karta hai" / "how to use this app")
    return (
      text: '✨ **Travora AI (TripCraft AI) — Complete App Guide**\n'
          'Abhi aapki active trip **${ctx.trip.destination}** (${ctx.trip.days} days, ₹${ctx.trip.totalBudget.round()}) chal rahi hai.\n\n'
          '**App ke 5 Main Modules**:\n'
          '1. **Home (Explore)**: Koi bhi city search karo, AI Voice prompt se trip banao, ya search bar me koi bhi sawal poocho.\n'
          '2. **Itinerary**: Day-wise plan, real photos/videos, naye spots add karna, aur **Storm Shield** (barish me indoor swap).\n'
          '3. **Bookings**: Flight/Train/Hotel vault, **QR/Barcode Scanner**, SMS/PNR parser & Weather Packing Checklist.\n'
          '4. **Split & UPI**: Natural language expense add karo (`Coffee 450 paid by Priya`) aur **Min-Cashflow Graph** + **1-Tap UPI QR** se settle karo.\n'
          '5. **Scam RAG & AI Hub**: Scam & Fare Detector, Local Fair Rates, **Universal AI Chat** (App + World), 5 MCP tools aur Night SOS timer.',
      source: 'App Guide',
    );
  }

  static ({String text, String source}) _buildScamRagAnswer(
    String q,
    AppAiContext ctx,
    String city,
  ) {
    final cityLower = city.toLowerCase();
    final matching = ctx.guides.where((g) {
      final hay = '${g.destination} ${g.title} ${g.summary} ${g.tags.join(' ')}'.toLowerCase();
      if (hay.contains(cityLower)) return true;
      return q.split(RegExp(r'\s+')).any((w) => w.length > 3 && hay.contains(w));
    }).toList();

    final picked = (matching.isNotEmpty ? matching : ctx.guides).take(3).toList();
    final guideLines = picked
        .map((g) => '• **${g.title}** (${g.destination}): ${g.summary}\n  ✅ *Action*: ${g.actionAdvice}')
        .join('\n\n');

    return (
      text: '🛡️ **Scam RAG & Safety Intel ($city)**\n'
          '${guideLines.isEmpty ? '• Always verify official government/union tariff and never surrender original Aadhaar/Passport.' : guideLines}\n\n'
          '📲 **Scam RAG** tab me aap koi bhi suspicious message/rate paste karke instant **Risk Score (0–98%)** aur counter-script paa sakte ho.',
      source: 'Scam RAG KB',
    );
  }

  // =========================================================================
  // 3. OPTIONAL TRUE LLM (GEMINI / OPENAI / GROQ)
  // =========================================================================
  static Future<String?> _askConfiguredLlm({
    required String provider,
    required String apiKey,
    required String query,
    required AppAiContext context,
    required List<AiChatMessage> history,
    bool voiceReply = false,
    required http.Client client,
  }) async {
    final voiceHint = voiceReply
        ? ' Keep your answer under 2 short spoken sentences with no markdown formatting.'
        : '';
    final systemPrompt =
        'You are Travora Universal AI inside the Travora AI (TripCraft AI) mobile app. '
        'Answer ANY question accurately: if it is about the user\'s app, features, or trip state, '
        'use the live app context below; if it is an outside/general-knowledge question (science, coding, history, math, daily life, world facts, etc.), '
        'answer clearly and concisely in the user\'s language (English or Hinglish).$voiceHint\n\n'
        '--- LIVE APP CONTEXT ---\n${context.toCompactSummary()}';

    final priorHistory = (history.isNotEmpty &&
            history.last.isUser &&
            history.last.text.trim() == query.trim())
        ? history.sublist(0, history.length - 1)
        : history;
    final recentHistory = priorHistory.length > 8
        ? priorHistory.sublist(priorHistory.length - 8)
        : priorHistory;

    try {
      if (provider == 'gemini') {
        final contents = <Map<String, dynamic>>[
          for (final m in recentHistory)
            {
              'role': m.isUser ? 'user' : 'model',
              'parts': [
                {'text': m.text}
              ],
            },
          {
            'role': 'user',
            'parts': [
              {'text': query}
            ],
          },
        ];
        const geminiModels = [
          'gemini-3.5-flash-lite',
          'gemini-3.5-flash',
        ];
        for (final model in geminiModels) {
          final uri = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
          );
          final res = await client
              .post(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'x-goog-api-key': apiKey,
                },
                body: jsonEncode({
                  'systemInstruction': {
                    'parts': [
                      {'text': systemPrompt}
                    ]
                  },
                  'contents': contents,
                }),
              )
              .timeout(const Duration(seconds: 20));
          if (res.statusCode >= 200 && res.statusCode < 300) {
            final decoded = jsonDecode(utf8.decode(res.bodyBytes));
            final candidates = decoded['candidates'];
            if (candidates is List && candidates.isNotEmpty) {
              final first = candidates[0];
              final content = first is Map ? first['content'] : null;
              final parts = content is Map ? content['parts'] : null;
              if (parts is List && parts.isNotEmpty) {
                final part0 = parts[0];
                final text = part0 is Map ? part0['text'] : null;
                if (text is String && text.trim().isNotEmpty) {
                  return text.trim();
                }
              }
            }
          }
        }
        return null;
      }

      final endpoint = provider == 'groq'
          ? 'https://api.groq.com/openai/v1/chat/completions'
          : 'https://api.openai.com/v1/chat/completions';
      final model = provider == 'groq' ? 'llama-3.3-70b-versatile' : 'gpt-4o-mini';

      final messages = <Map<String, String>>[
        {'role': 'system', 'content': systemPrompt},
        for (final m in recentHistory)
          {'role': m.isUser ? 'user' : 'assistant', 'content': m.text},
        {'role': 'user', 'content': query},
      ];

      final res = await client
          .post(
            Uri.parse(endpoint),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode({'model': model, 'messages': messages, 'temperature': 0.4}),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        final text = decoded['choices']?.firstOrNull?['message']?['content'];
        if (text is String && text.trim().isNotEmpty) {
          return text.trim();
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static Future<({String text, String source})?> _tryBackendAiChat({
    required String backendBaseUrl,
    required String query,
    required AppAiContext context,
    required http.Client client,
  }) async {
    final base = backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return null;
    try {
      final res = await client
          .post(
            Uri.parse('$base/api/ai/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'query': query,
              'app_context': context.toCompactSummary(),
              'destination': context.trip.destination,
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          final ans = decoded['answer']?.toString().trim() ?? '';
          if (ans.isNotEmpty) {
            return (
              text: ans,
              source: (decoded['source'] ?? 'Backend AI').toString(),
            );
          }
        }
      }
    } catch (_) {}
    return null;
  }

  // =========================================================================
  // 4. CONVERSATIONAL GREETINGS / META
  // =========================================================================
  static String? _tryGreetingOrMeta(String raw, AppAiContext ctx) {
    final q = raw.toLowerCase().replaceAll(RegExp(r'[!.,?]+'), '').trim();
    if (RegExp(r'^(hi|hello|hey|hii|namaste|yo|good morning|good evening|good afternoon|kya haal|kaise ho|how are you)$')
        .hasMatch(q)) {
      return '👋 **Namaste ${ctx.user.name}!** Main **Travora Universal AI** hoon.\n'
          'Aap mujhse **2 tarah ke sawal** pooch sakte ho:\n'
          '• **App & Trip**: *"Mera itinerary aur budget kya hai?"*, *"Split me kisne kisko paise dene hain?"*, *"Bookings / Storm Shield / Scam RAG kaise use kare?"*\n'
          '• **Bahar ka kuch bhi**: *"What is quantum computing?"*, *"Weather in Tokyo"*, *"Taj Mahal kisne banwaya?"*, *"25 * 48 + 120"*';
    }
    if (RegExp(r'^(thanks|thank you|shukriya|dhanyawad|thx|ok thanks)$').hasMatch(q)) {
      return '😊 You\'re welcome, ${ctx.user.name}! Jab bhi trip ya kisi bhi topic par help chahiye ho, bas pooch lena.';
    }
    if (RegExp(r'^(who are you|tum kaun ho|what can you do|kya kar sakte ho)$').hasMatch(q)) {
      return '🤖 Main **Travora AI** hoon — aapka **App + World Assistant**!\n'
          '• App ki live trips, expenses, UPI settlements, bookings, packing & scam guides ke exact answers deta hoon.\n'
          '• Saath hi live weather, places, math, unit conversions, definitions aur DuckDuckGo/Wikipedia (ya Gemini/OpenAI key) se kisi bhi external topic ka jawab deta hoon!';
    }
    return null;
  }

  // =========================================================================
  // 5. LIVE EXTERNAL / WORLD KNOWLEDGE ENGINE (NO KEY REQUIRED)
  // =========================================================================
  static Future<({String text, String source})> _answerExternalWorldQuestion({
    required String query,
    required AppAiContext context,
    required http.Client client,
  }) async {
    final lower = query.toLowerCase();

    // 5A. Live Weather for ANY city in the world via Open-Meteo
    if (RegExp(r'\b(weather|temperature|forecast|mausam|temp|barish|rain)\b').hasMatch(lower)) {
      final extractedCity = _extractLocationEntity(query);
      final city = extractedCity ?? context.trip.destination.split(',').first.trim();
      final weatherReply = await _fetchLiveWeather(city, client);
      if (weatherReply != null) {
        return (text: weatherReply, source: 'Open-Meteo Live');
      }
      if (extractedCity == null && context.trip.weatherStatus.trim().isNotEmpty) {
        return (
          text: '🌤️ **Trip Weather · ${context.trip.destination}**\n'
              '• **Status**: ${context.trip.weatherStatus}\n'
              '• **Storm Shield Risk**: ${context.trip.weatherRiskScore}/100\n'
              '*(Live Open-Meteo server abhi unreachable hai — internet connection check karein.)*',
          source: 'Offline Trip Weather',
        );
      }
      final displayCity = _titleCaseCity(city);
      return (
        text: '🌤️ **$displayCity** ka live weather abhi fetch nahi ho paya (network/timeout error).\n'
            '• Internet connection check karke dobara try karein (e.g. `"Weather in $displayCity"`).',
        source: 'Weather Fallback',
      );
    }

    // 5B. Live Places / Hotels / Food / Nearby via Nominatim
    if (RegExp(r'\b(hotel|hotels|stay|resort|restaurant|restaurants|cafe|cafes|places near|places within|nearby|around)\b')
        .hasMatch(lower)) {
      final city = _extractLocationEntity(query) ?? context.trip.destination.split(',').first.trim();
      final isHotel = RegExp(r'\b(hotel|hotels|stay|resort|hostel)\b').hasMatch(lower);
      final isFood = RegExp(r'\b(restaurant|restaurants|cafe|cafes|food)\b').hasMatch(lower);
      final poiReply = await _fetchLivePlaces(
        city: city,
        category: isHotel ? 'hotel' : (isFood ? 'restaurant' : 'tourist attraction'),
        client: client,
      );
      if (poiReply != null) {
        return (text: poiReply, source: 'OpenStreetMap Live');
      }
    }

    // 5C. Word Definition ("define X", "meaning of X", "X ka matlab")
    final defWord = _extractDefinitionWord(query);
    if (defWord != null) {
      final dictReply = await _fetchDictionaryDefinition(defWord, client);
      if (dictReply != null) {
        return (text: dictReply, source: 'Dictionary API');
      }
    }

    // 5D. General Knowledge via DuckDuckGo Instant Answer + Wikipedia Search/Summary in parallel
    final cleanTopic = _extractSearchTopic(query);
    final ddgFuture = _fetchDuckDuckGoAnswer(cleanTopic.isNotEmpty ? cleanTopic : query, client);
    final wikiFuture = _fetchWikipediaAnswer(cleanTopic.isNotEmpty ? cleanTopic : query, query, client);

    final results = await Future.wait([ddgFuture, wikiFuture]);
    final ddg = results[0];
    final wiki = results[1];

    if (ddg != null && wiki != null) {
      // Combine if they add complementary detail, avoid duplicate identical text
      final ddgPrefix = ddg.toLowerCase().substring(0, math.min(40, ddg.length));
      if (wiki.toLowerCase().contains(ddgPrefix)) {
        return (text: wiki, source: 'Wikipedia · Live');
      }
      return (
        text: '$ddg\n\n📚 **More Context (Wikipedia)**:\n$wiki',
        source: 'Web Knowledge',
      );
    }
    if (wiki != null) {
      return (text: wiki, source: 'Wikipedia · Live');
    }
    if (ddg != null) {
      return (text: ddg, source: 'DuckDuckGo · Live');
    }

    return (
      text: '🌐 Is exact sawal (`"$query"`) par abhi live web summary nahi mil paya.\n'
          '• Tip: Thoda specific keyword likh kar try karein (e.g. `"Quantum computing"`, `"Capital of Japan"`, `"Weather in Delhi"`), ya apni internet / backend connection check karein.',
      source: 'Travora AI',
    );
  }

  static const Set<String> _locationStopWords = {
    // Question / filler / conversational words
    'what', 'whats', 'is', 'are', 'was', 'will', 'would', 'can', 'could',
    'tell', 'show', 'give', 'check', 'get', 'find', 'please', 'pls', 'hey',
    'hi', 'hello', 'yes', 'yeah', 'haan', 'ha', 'han', 'ok', 'okay', 'bhai',
    'yaar', 'sir', 'bro', 'the', 'a', 'an', 'and', 'or', 'in', 'at', 'on',
    'to', 'of', 'for', 'from', 'by', 'with', 'near', 'around', 'nearby',
    'here', 'there', 'me', 'my', 'our', 'your', 'this', 'that', 'it', 'how',
    'much', 'many', 'kya', 'hai', 'hoga', 'hogi', 'hain', 'ho', 'ka', 'ki',
    'ke', 'ko', 'se', 'mein', 'par', 'pe', 'batao', 'bata', 'btana', 'batana',
    'dekh', 'dikhao', 'karo', 'kaisa', 'kaise', 'kaisi', 'paas', 'padegi',
    'milega', 'chahiye', 'city', 'town', 'area', 'trip', 'destination',
    'location', 'be', 'been', 'being', 'do', 'does', 'did', 'have', 'has',
    'had', 'go', 'going', 'come', 'coming', 'expect', 'expected', 'need',
    'want', 'like', 'look', 'looks', 'looking', 'feel', 'feels', 'seem',
    'seems', 'about', 'any', 'some', 'umbrella', 'raincoat', 'outside',
    'outdoor', 'indoor', 'we', 'you', 'they', 'he', 'she', 'so', 'very',
    'bad', 'worst', 'nice', 'pleasant', 'heavy', 'chance', 'chances',
    'probability', 'alert', 'alerts', 'warning', 'update', 'report',
    'conditions', 'condition', 'status', 'chal', 'raha', 'rahi', 'rahe',
    'sakti', 'sakta',
    // Time words
    'today', 'todays', 'tomorrow', 'tonight', 'yesterday', 'now', 'current',
    'currently', 'live', 'right', 'week', 'weekend', 'day', 'days', 'next',
    'morning', 'evening', 'afternoon', 'night', 'aaj', 'kal', 'abhi',
    // Weather & places intent words
    'weather', 'temperature', 'temp', 'forecast', 'mausam', 'climate',
    'humidity', 'wind', 'rain', 'raining', 'barish', 'baarish', 'storm',
    'sunny', 'cloudy', 'warm', 'cold', 'hot', 'hotel', 'hotels', 'stay',
    'stays', 'resort', 'resorts', 'hostel', 'hostels', 'restaurant',
    'restaurants', 'cafe', 'cafes', 'food', 'eat', 'places', 'place', 'spot',
    'spots', 'attraction', 'attractions', 'visit', 'best', 'good', 'top',
    'famous', 'cheap', 'budget', 'within', 'km', 'kms',
  };

  static String _stripNonLocationWords(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r"['’]s\b", caseSensitive: false), '')
        .replaceAll(RegExp(r'[^a-zA-Z\s\-]'), ' ');
    final kept = cleaned
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && !_locationStopWords.contains(w.toLowerCase()))
        .toList();
    return kept.join(' ').trim();
  }

  static String _titleCaseCity(String city) {
    return city
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  static String? _extractLocationEntity(String query) {
    // 1. Prepositional pattern: "weather in Nagpur", "hotels near Manali"
    final m = RegExp(
      r'(?:in|at|near|around|of|for|mein|me|ke paas)\s+([a-zA-Z][a-zA-Z\s\-]{1,28}?)(?:\s+(?:today|tomorrow|now|ka|ki|ke|me|mein|weather|temperature|temp|forecast|mausam|rain|barish|hotel|hotels|stay|resort|restaurant|restaurants|cafe|cafes|places|near|nearby|\?)|$)',
      caseSensitive: false,
    ).firstMatch(query);
    if (m != null && m.group(1) != null) {
      final cleaned = _stripNonLocationWords(m.group(1)!);
      if (cleaned.length >= 2) return cleaned;
    }

    // 2. Free-order queries without preposition:
    //    "today's weather Nagpur", "today nagpur weather", "nagpur ka mausam"
    final fallback = _stripNonLocationWords(query);
    if (fallback.length >= 2 && fallback.split(RegExp(r'\s+')).length <= 3) {
      return fallback;
    }
    return null;
  }

  static String? _extractDefinitionWord(String query) {
    final m1 = RegExp(r'^(?:define|meaning of|what is the meaning of|what does)\s+([a-zA-Z\-]+)(?:\s+mean)?\s*\??$',
            caseSensitive: false)
        .firstMatch(query.trim());
    if (m1 != null) return m1.group(1);
    final m2 = RegExp(r'^([a-zA-Z\-]+)\s+(?:ka matlab|meaning|definition)\s*(?:kya hai|batao)?\s*\??$',
            caseSensitive: false)
        .firstMatch(query.trim());
    if (m2 != null) return m2.group(1);
    return null;
  }

  static String _extractSearchTopic(String raw) {
    var s = raw.trim();
    // Handle common question patterns
    s = s.replaceAll(RegExp(r'[?!.]+$'), '').trim();
    s = s.replaceAll(
      RegExp(
        r'^(?:please\s+|can you\s+|tell me\s+|explain\s+|batao\s+|mujhe batao\s+|what is the\s+|what is\s+|what are\s+|who is the\s+|who is\s+|who was\s+|where is\s+|when was\s+|why is\s+|how does\s+|how do\s+|how to\s+|define\s+)',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(
      RegExp(
        r'\b(kya hai|kya hota hai|kya hoti hai|kaun hai|kaun tha|kahan hai|kab hua|kisne banwaya|kisne likha|in hindi|in english|batao|samjhao|ka|ki|ke)\b',
        caseSensitive: false,
      ),
      ' ',
    );
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static Future<String?> _fetchLiveWeather(String city, http.Client client) async {
    try {
      double? lat;
      double? lon;
      String label;

      final known = LiveWeatherService.knownCoordsFor(city);
      if (known != null) {
        lat = known.$1;
        lon = known.$2;
        label = '${_titleCaseCity(city)}, India';
      } else {
        final geoUri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
          'name': city,
          'count': '5',
          'language': 'en',
          'format': 'json',
        });
        final geoRes = await client.get(geoUri).timeout(const Duration(seconds: 6));
        if (geoRes.statusCode != 200) return null;
        final geoJson = jsonDecode(utf8.decode(geoRes.bodyBytes));
        final results = geoJson['results'] as List?;
        if (results == null || results.isEmpty) return null;

        final cityLower = city.trim().toLowerCase();
        Map<String, dynamic>? picked;
        for (final r in results) {
          if (r is Map<String, dynamic> &&
              (r['name'] ?? '').toString().trim().toLowerCase() == cityLower) {
            picked = r;
            break;
          }
        }
        final loc = picked ?? Map<String, dynamic>.from(results.first as Map);
        lat = (loc['latitude'] as num?)?.toDouble();
        lon = (loc['longitude'] as num?)?.toDouble();
        if (lat == null || lon == null) return null;
        label = [loc['name'], loc['country']].where((e) => e != null).join(', ');
      }

      final weatherUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '$lat',
        'longitude': '$lon',
        'current': 'temperature_2m,relative_humidity_2m,apparent_temperature,wind_speed_10m,weather_code',
        'daily': 'temperature_2m_max,temperature_2m_min,precipitation_probability_max',
        'timezone': 'auto',
      });
      final wRes = await client.get(weatherUri).timeout(const Duration(seconds: 6));
      if (wRes.statusCode != 200) return null;
      final wJson = jsonDecode(utf8.decode(wRes.bodyBytes));
      final current = wJson['current'] as Map<String, dynamic>?;
      final daily = wJson['daily'] as Map<String, dynamic>?;
      if (current == null) return null;

      final temp = current['temperature_2m'];
      final feels = current['apparent_temperature'];
      final humidity = current['relative_humidity_2m'];
      final wind = current['wind_speed_10m'];
      final code = (current['weather_code'] as num?)?.toInt() ?? 0;
      final maxT = (daily?['temperature_2m_max'] as List?)?.firstOrNull;
      final minT = (daily?['temperature_2m_min'] as List?)?.firstOrNull;
      final rainProb = (daily?['precipitation_probability_max'] as List?)?.firstOrNull;

      return '🌤️ **Live Weather · $label**\n'
          '• **Condition**: ${_weatherLabel(code)}\n'
          '• **Temperature**: $temp°C (Feels like $feels°C)\n'
          '• **Today Range**: $minT°C – $maxT°C | **Rain Chance**: ${rainProb ?? 0}%\n'
          '• **Humidity**: $humidity% | **Wind**: $wind km/h';
    } catch (_) {
      return null;
    }
  }

  static String _weatherLabel(int code) {
    if (code == 0) return 'Clear Sky ☀️';
    if (code <= 3) return 'Partly Cloudy ⛅';
    if (code == 45 || code == 48) return 'Foggy 🌫️';
    if (code >= 51 && code <= 67) return 'Rain / Drizzle 🌧️';
    if (code >= 71 && code <= 77) return 'Snowfall ❄️';
    if (code >= 80 && code <= 82) return 'Rain Showers 🌦️';
    if (code >= 95) return 'Thunderstorm ⛈️';
    return 'Moderate Weather';
  }

  static Future<String?> _fetchLivePlaces({
    required String city,
    required String category,
    required http.Client client,
  }) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': '$category in $city',
        'format': 'json',
        'limit': '5',
      });
      final res = await client
          .get(uri, headers: {'User-Agent': 'TravoraAI/1.0 (support@travora.ai)'})
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! List || decoded.isEmpty) return null;
      final lines = <String>[];
      for (final item in decoded.take(5)) {
        if (item is Map) {
          final disp = (item['display_name'] ?? '').toString();
          final parts = disp.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          if (parts.isNotEmpty) {
            final title = parts.first;
            final area = parts.skip(1).take(2).join(', ');
            lines.add('• **$title**${area.isNotEmpty ? ' — $area' : ''}');
          }
        }
      }
      if (lines.isEmpty) return null;
      return '📍 **Live $category results near $city**\n${lines.join('\n')}';
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _fetchDictionaryDefinition(String word, http.Client client) async {
    try {
      final uri = Uri.https('api.dictionaryapi.dev', '/api/v2/entries/en/$word');
      final res = await client.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! List || decoded.isEmpty) return null;
      final entry = decoded.first as Map<String, dynamic>;
      final meanings = entry['meanings'] as List?;
      if (meanings == null || meanings.isEmpty) return null;
      final lines = <String>[];
      for (final m in meanings.take(2)) {
        final pos = m['partOfSpeech']?.toString() ?? '';
        final defs = m['definitions'] as List?;
        final defText = defs?.firstOrNull?['definition']?.toString();
        if (defText != null && defText.isNotEmpty) {
          lines.add('• *($pos)* $defText');
        }
      }
      if (lines.isEmpty) return null;
      return '📖 **${entry['word']}**\n${lines.join('\n')}';
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _fetchDuckDuckGoAnswer(String query, http.Client client) async {
    try {
      final uri = Uri.https('api.duckduckgo.com', '/', {
        'q': query,
        'format': 'json',
        'no_html': '1',
        'skip_disambig': '1',
      });
      final res = await client.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map<String, dynamic>) return null;

      final answer = (decoded['Answer'] ?? '').toString().trim();
      final abs = (decoded['AbstractText'] ?? '').toString().trim();
      final def = (decoded['Definition'] ?? '').toString().trim();
      final heading = (decoded['Heading'] ?? '').toString().trim();

      if (answer.isNotEmpty) return answer;
      if (abs.isNotEmpty) {
        return heading.isNotEmpty ? '**$heading**\n$abs' : abs;
      }
      if (def.isNotEmpty) return def;

      final related = decoded['RelatedTopics'] as List?;
      if (related != null && related.isNotEmpty) {
        final bullets = <String>[];
        for (final r in related.take(3)) {
          if (r is Map && r['Text'] != null && r['Text'].toString().trim().isNotEmpty) {
            bullets.add('• ${r['Text'].toString().trim()}');
          }
        }
        if (bullets.isNotEmpty) {
          return '**$query — Related Info**\n${bullets.join('\n')}';
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _fetchWikipediaAnswer(
    String topicQuery,
    String rawQuery,
    http.Client client,
  ) async {
    try {
      final searchUri = Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': topicQuery,
        'srlimit': '2',
        'format': 'json',
      });
      final searchRes = await client
          .get(searchUri, headers: {'User-Agent': 'TravoraAI/1.0 (support@travora.ai)'})
          .timeout(const Duration(seconds: 6));
      if (searchRes.statusCode != 200) return null;
      final searchJson = jsonDecode(utf8.decode(searchRes.bodyBytes));
      final hits = searchJson['query']?['search'] as List?;
      if (hits == null || hits.isEmpty) return null;

      final title = hits.first['title']?.toString() ?? '';
      if (title.isEmpty) return null;

      final encodedTitle = Uri.encodeComponent(title.replaceAll(' ', '_'));
      final sumUri = Uri.parse('https://en.wikipedia.org/api/rest_v1/page/summary/$encodedTitle');
      final sumRes = await client
          .get(sumUri, headers: {'User-Agent': 'TravoraAI/1.0 (support@travora.ai)'})
          .timeout(const Duration(seconds: 6));
      if (sumRes.statusCode == 200) {
        final sumJson = jsonDecode(utf8.decode(sumRes.bodyBytes));
        final extract = (sumJson['extract'] ?? '').toString().trim();
        final desc = (sumJson['description'] ?? '').toString().trim();
        if (extract.isNotEmpty) {
          final header = desc.isNotEmpty ? '**$title** *($desc)*' : '**$title**';
          return '$header\n$extract';
        }
      }

      // Fallback to search snippet if REST summary unavailable
      final snippet = (hits.first['snippet'] ?? '')
          .toString()
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .trim();
      if (snippet.isNotEmpty) {
        return '**$title**\n$snippet...';
      }
    } catch (_) {}
    return null;
  }
}

class _MathParser {
  _MathParser(this.input);
  final String input;
  int pos = 0;

  void _skipWs() {
    while (pos < input.length && input[pos].trim().isEmpty) {
      pos++;
    }
  }

  double parse() {
    final v = _parseExpr();
    _skipWs();
    if (pos < input.length) {
      throw const FormatException('Unexpected trailing characters');
    }
    return v;
  }

  double _parseExpr() {
    var left = _parseTerm();
    while (true) {
      _skipWs();
      if (pos < input.length && (input[pos] == '+' || input[pos] == '-')) {
        final op = input[pos++];
        final right = _parseTerm();
        left = op == '+' ? left + right : left - right;
      } else {
        break;
      }
    }
    return left;
  }

  double _parseTerm() {
    var left = _parsePower();
    while (true) {
      _skipWs();
      if (pos < input.length && (input[pos] == '*' || input[pos] == '/' || input[pos] == '%')) {
        final op = input[pos++];
        final right = _parsePower();
        if (op == '*') left *= right;
        if (op == '/') left /= right;
        if (op == '%') left %= right;
      } else {
        break;
      }
    }
    return left;
  }

  double _parsePower() {
    var base = _parseUnary();
    _skipWs();
    if (pos < input.length && input[pos] == '^') {
      pos++;
      final exp = _parsePower();
      return math.pow(base, exp).toDouble();
    }
    return base;
  }

  double _parseUnary() {
    _skipWs();
    if (pos < input.length && input[pos] == '-') {
      pos++;
      return -_parseUnary();
    }
    if (pos < input.length && input[pos] == '+') {
      pos++;
      return _parseUnary();
    }
    return _parsePrimary();
  }

  double _parsePrimary() {
    _skipWs();
    if (input.startsWith('sqrt(', pos)) {
      pos += 5;
      final inner = _parseExpr();
      _skipWs();
      if (pos >= input.length || input[pos] != ')') {
        throw const FormatException('Missing )');
      }
      pos++;
      return math.sqrt(inner);
    }
    if (pos < input.length && input[pos] == '(') {
      pos++;
      final inner = _parseExpr();
      _skipWs();
      if (pos >= input.length || input[pos] != ')') {
        throw const FormatException('Missing )');
      }
      pos++;
      return inner;
    }
    final start = pos;
    while (pos < input.length && (RegExp(r'[0-9.]').hasMatch(input[pos]))) {
      pos++;
    }
    if (start == pos) {
      throw const FormatException('Expected number');
    }
    return double.parse(input.substring(start, pos));
  }
}
