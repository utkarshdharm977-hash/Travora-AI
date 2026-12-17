import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/ai_assistant_service.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';

class VoiceCallTurnItem {
  const VoiceCallTurnItem({
    required this.speaker,
    required this.text,
    required this.timestamp,
  });

  final String speaker; // 'ai' | 'user'
  final String text;
  final String timestamp;

  bool get isAi => speaker == 'ai';

  factory VoiceCallTurnItem.fromJson(Map<String, dynamic> json) {
    return VoiceCallTurnItem(
      speaker: (json['speaker'] ?? 'ai').toString(),
      text: (json['text'] ?? '').toString(),
      timestamp: (json['timestamp'] ?? '').toString(),
    );
  }
}

class VoiceCallSession {
  const VoiceCallSession({
    required this.id,
    required this.tripId,
    required this.userName,
    required this.phoneNumber,
    required this.callPurpose,
    required this.preferredChannel,
    required this.activeChannel,
    required this.status,
    required this.fallbackTriggered,
    required this.fallbackReason,
    required this.transcript,
    required this.actionTaken,
    required this.outcomeSummary,
    this.isLocalOffline = false,
  });

  final String id;
  final String? tripId;
  final String userName;
  final String phoneNumber;
  final String callPurpose;
  final String preferredChannel;
  final String activeChannel; // 'SIM' | 'INTERNET_CALL'
  final String status;
  final bool fallbackTriggered;
  final String? fallbackReason;
  final List<VoiceCallTurnItem> transcript;
  final String? actionTaken;
  final String? outcomeSummary;
  final bool isLocalOffline;

  bool get isInternetCall => activeChannel == 'INTERNET_CALL';

  String get purposeLabel {
    switch (callPurpose) {
      case 'WELCOME_ONBOARDING':
        return 'Welcome & Query Support';
      case 'WEATHER_ALERT':
        return 'Weather Storm Alert';
      case 'SAFE_CHECKIN':
        return 'Night Safe Check-In';
      case 'SETTLEMENT_REMINDER':
        return 'Group Settlement Reminder';
      default:
        return 'Travora AI Assistant';
    }
  }

  String get readableFallbackReason {
    switch (fallbackReason) {
      case 'TWILIO_CREDENTIALS_NOT_CONFIGURED':
        return 'SIM gateway not configured -> Switched to Free Internet Call';
      case 'PUBLIC_BASE_URL_REQUIRED_FOR_SIM_WEBHOOK':
        return 'Local backend tunnel missing -> Switched to Free Internet Call';
      case 'SIM_BALANCE_OR_LIMIT_EXHAUSTED':
        return 'SIM limit/balance finished -> Switched to Free Internet Call';
      case 'SIM_RATE_OR_TRIAL_LIMIT_REACHED':
        return 'SIM trial quota reached -> Switched to Free Internet Call';
      case 'SIM_TRIAL_UNVERIFIED_NUMBER':
        return 'Unverified SIM trial number -> Switched to Free Internet Call';
      case 'SIM_NO_ANSWER':
        return 'SIM call unanswered -> Auto-switched to Internet Call';
      case 'SIM_BUSY':
        return 'SIM line busy -> Auto-switched to Internet Call';
      case 'SIM_FAILED':
        return 'SIM network failed -> Auto-switched to Internet Call';
      case 'BACKEND_OFFLINE_LOCAL_MODE':
        return 'Backend offline -> Free In-App AI Call ready';
      default:
        return fallbackReason == null || fallbackReason!.isEmpty
            ? 'Free In-App Internet Call'
            : '${fallbackReason!} -> Auto-switched to Internet Call';
    }
  }

  VoiceCallSession copyWith({
    String? activeChannel,
    String? status,
    bool? fallbackTriggered,
    String? fallbackReason,
    List<VoiceCallTurnItem>? transcript,
    String? actionTaken,
    String? outcomeSummary,
  }) {
    return VoiceCallSession(
      id: id,
      tripId: tripId,
      userName: userName,
      phoneNumber: phoneNumber,
      callPurpose: callPurpose,
      preferredChannel: preferredChannel,
      activeChannel: activeChannel ?? this.activeChannel,
      status: status ?? this.status,
      fallbackTriggered: fallbackTriggered ?? this.fallbackTriggered,
      fallbackReason: fallbackReason ?? this.fallbackReason,
      transcript: transcript ?? this.transcript,
      actionTaken: actionTaken ?? this.actionTaken,
      outcomeSummary: outcomeSummary ?? this.outcomeSummary,
      isLocalOffline: isLocalOffline,
    );
  }

  factory VoiceCallSession.fromJson(Map<String, dynamic> json) {
    final rawTranscript = (json['transcript'] as List?) ?? const [];
    return VoiceCallSession(
      id: (json['id'] ?? '').toString(),
      tripId: json['trip_id']?.toString(),
      userName: (json['user_name'] ?? 'Traveler').toString(),
      phoneNumber: (json['phone_number'] ?? '').toString(),
      callPurpose: (json['call_purpose'] ?? 'WEATHER_ALERT').toString(),
      preferredChannel: (json['preferred_channel'] ?? 'HYBRID_SIM_FIRST').toString(),
      activeChannel: (json['active_channel'] ?? 'INTERNET_CALL').toString(),
      status: (json['status'] ?? 'RINGING_IN_APP').toString(),
      fallbackTriggered: json['fallback_triggered'] == true,
      fallbackReason: json['fallback_reason']?.toString(),
      transcript: rawTranscript
          .whereType<Map>()
          .map((e) => VoiceCallTurnItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      actionTaken: json['action_taken']?.toString(),
      outcomeSummary: json['outcome_summary']?.toString(),
    );
  }
}

class VoiceTurnResponse {
  const VoiceTurnResponse({
    required this.session,
    required this.reply,
    required this.shouldHangup,
    this.actionTaken,
  });

  final VoiceCallSession session;
  final String reply;
  final bool shouldHangup;
  final String? actionTaken;
}

class VoiceCallService {
  static VoiceCallSession? _pendingStartupCall;
  static final Set<String> _welcomedLocalUsers = {};

  static void registerPendingStartupCall(VoiceCallSession session) {
    if (session.isInternetCall && session.status == 'RINGING_IN_APP') {
      _pendingStartupCall = session;
    }
  }

  static VoiceCallSession? takePendingStartupCall() {
    final next = _pendingStartupCall;
    _pendingStartupCall = null;
    return next;
  }

  static void queueOfflineWelcomeIfFirstTime(
    AppUser user, {
    required bool isRegister,
  }) {
    if (!user.whatsappAlertsEnabled) return;
    final key = user.email.trim().isNotEmpty
        ? user.email.trim().toLowerCase()
        : user.whatsappPhone.trim();
    if (!isRegister && _welcomedLocalUsers.contains(key)) return;
    _welcomedLocalUsers.add(key);
    _pendingStartupCall = VoiceCallSession(
      id: 'local-welcome-${DateTime.now().millisecondsSinceEpoch}',
      tripId: null,
      userName: user.name,
      phoneNumber: user.formattedPhone,
      callPurpose: 'WELCOME_ONBOARDING',
      preferredChannel: 'HYBRID_SIM_FIRST',
      activeChannel: 'INTERNET_CALL',
      status: 'RINGING_IN_APP',
      fallbackTriggered: true,
      fallbackReason: 'BACKEND_OFFLINE_LOCAL_MODE',
      transcript: [
        VoiceCallTurnItem(
          speaker: 'ai',
          text:
              'Namaste ${user.name}, Travora AI mein welcome! Main Ananya hoon. Aapko trip planning, weather alert, ya app use karne mein koi query ya help chahiye?',
          timestamp: DateTime.now().toIso8601String(),
        ),
      ],
      actionTaken: null,
      outcomeSummary: null,
      isLocalOffline: true,
    );
  }

  static Uri? _uri(String path, [Map<String, String>? query]) {
    final base = BackendApiService.baseUrl;
    if (base.isEmpty) return null;
    try {
      final parsed = Uri.parse('$base$path');
      return query == null ? parsed : parsed.replace(queryParameters: query);
    } catch (_) {
      return null;
    }
  }

  static Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        if (BackendApiService.authToken != null && BackendApiService.authToken!.isNotEmpty)
          'Authorization': 'Bearer ${BackendApiService.authToken}',
      };

  static Future<VoiceCallSession> triggerHybridCall({
    required AppUser user,
    required TripPlan trip,
    required String callPurpose,
    String preferredChannel = 'HYBRID_SIM_FIRST',
    String? customMessage,
    http.Client? client,
  }) async {
    final uri = _uri('/api/calls/trigger');
    if (uri != null) {
      final httpClient = client ?? http.Client();
      try {
        final resp = await httpClient
            .post(
              uri,
              headers: _headers(),
              body: jsonEncode({
                'trip_id': trip.id,
                'user_id': user.email,
                'user_name': user.name,
                'phone_number': user.whatsappPhone,
                'call_purpose': callPurpose,
                'preferred_channel': preferredChannel,
                'language': 'en-IN',
                if (customMessage != null && customMessage.trim().isNotEmpty)
                  'custom_message': customMessage.trim(),
              }),
            )
            .timeout(const Duration(seconds: 12));

        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          final json = jsonDecode(resp.body) as Map<String, dynamic>;
          final callMap = json['call'] as Map<String, dynamic>?;
          if (callMap != null) {
            return VoiceCallSession.fromJson(callMap);
          }
        }
      } catch (_) {
        // Fall through to local in-app internet call fallback cleanly.
      } finally {
        if (client == null) httpClient.close();
      }
    }

    return _buildLocalFallbackSession(
      user: user,
      trip: trip,
      callPurpose: callPurpose,
      preferredChannel: preferredChannel,
      customMessage: customMessage,
    );
  }

  static Future<List<VoiceCallSession>> fetchPendingInAppCalls({
    String? userId,
    http.Client? client,
  }) async {
    final uri = _uri(
      '/api/calls/pending',
      userId != null && userId.isNotEmpty ? {'user_id': userId} : null,
    );
    if (uri == null) return const [];

    final httpClient = client ?? http.Client();
    try {
      final resp = await httpClient
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode != 200) return const [];
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final raw = (data['calls'] as List?) ?? const [];
      return raw
          .whereType<Map>()
          .map((e) => VoiceCallSession.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static Future<VoiceCallSession?> acceptCall(
    VoiceCallSession session, {
    http.Client? client,
  }) async {
    if (session.isLocalOffline) {
      return session.copyWith(status: 'IN_PROGRESS_IN_APP');
    }
    final uri = _uri('/api/calls/${session.id}/accept');
    if (uri == null) return session.copyWith(status: 'IN_PROGRESS_IN_APP');

    final httpClient = client ?? http.Client();
    try {
      final resp = await httpClient
          .post(uri, headers: _headers())
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return VoiceCallSession.fromJson(data['call'] as Map<String, dynamic>);
      }
    } catch (_) {
      // ignore
    } finally {
      if (client == null) httpClient.close();
    }
    return session.copyWith(status: 'IN_PROGRESS_IN_APP');
  }

  static Future<void> declineCall(
    VoiceCallSession session, {
    http.Client? client,
  }) async {
    if (session.isLocalOffline) return;
    final uri = _uri('/api/calls/${session.id}/decline');
    if (uri == null) return;
    final httpClient = client ?? http.Client();
    try {
      await httpClient
          .post(uri, headers: _headers())
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // ignore
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static Future<void> hangupCall(
    VoiceCallSession session, {
    http.Client? client,
  }) async {
    if (session.isLocalOffline) return;
    final uri = _uri('/api/calls/${session.id}/hangup');
    if (uri == null) return;
    final httpClient = client ?? http.Client();
    try {
      await httpClient
          .post(uri, headers: _headers(), body: jsonEncode({}))
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // ignore
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static Future<VoiceTurnResponse> sendTurn({
    required VoiceCallSession session,
    required String userMessage,
    AppAiContext? localContext,
    http.Client? client,
  }) async {
    if (!session.isLocalOffline) {
      final uri = _uri('/api/calls/${session.id}/turn');
      if (uri != null) {
        final httpClient = client ?? http.Client();
        try {
          final resp = await httpClient
              .post(
                uri,
                headers: _headers(),
                body: jsonEncode({'user_message': userMessage}),
              )
              .timeout(const Duration(seconds: 12));
          if (resp.statusCode == 200) {
            final data = jsonDecode(resp.body) as Map<String, dynamic>;
            return VoiceTurnResponse(
              session: VoiceCallSession.fromJson(data['call'] as Map<String, dynamic>),
              reply: (data['reply'] ?? '').toString(),
              shouldHangup: data['should_hangup'] == true,
              actionTaken: data['action_taken']?.toString(),
            );
          }
        } catch (_) {
          // Fall back to local voice response if backend drops mid-call.
        } finally {
          if (client == null) httpClient.close();
        }
      }
    }

    return _localVoiceTurn(
      session: session,
      userMessage: userMessage,
      localContext: localContext,
      client: client,
    );
  }

  static VoiceCallSession _buildLocalFallbackSession({
    required AppUser user,
    required TripPlan trip,
    required String callPurpose,
    required String preferredChannel,
    String? customMessage,
  }) {
    final now = DateTime.now().toIso8601String();
    String greeting;
    if (customMessage != null && customMessage.trim().isNotEmpty) {
      greeting = 'Hi ${user.name}, Travora AI bol raha hoon. ${customMessage.trim()}';
    } else if (callPurpose == 'WELCOME_ONBOARDING') {
      greeting =
          'Namaste ${user.name}, Travora AI mein welcome! Main Ananya hoon. Aap mujhse kisi bhi destination, trip planning, hotels, weather ya koi bhi sawal pooch sakte hain — bataiye kya help chahiye?';
    } else if (callPurpose == 'WEATHER_ALERT') {
      greeting =
          'Namaste ${user.name}, main Travora AI bol raha hoon. ${trip.destination} mein weather alert hai, kya main aapke outdoor plans indoor spots se swap kar doon?';
    } else if (callPurpose == 'SAFE_CHECKIN') {
      greeting =
          'Hi ${user.name}, Travora Safe Check-In call hai. ${trip.destination} mein aap aur aapka group bilkul safe hain na?';
    } else if (callPurpose == 'SETTLEMENT_REMINDER') {
      greeting =
          'Hi ${user.name}, Travora AI se bol raha hoon. ${trip.destination} trip ka group split aur UPI settlement ready hai. Kya main detail sunaun?';
    } else {
      greeting =
          'Namaste ${user.name}, main Ananya hoon Travora AI se. Aap mujhse kisi bhi destination, travel plan, hotel, weather ya koi bhi general sawal pooch sakte hain — bataiye main aapki kya help karun?';
    }

    return VoiceCallSession(
      id: 'local-call-${DateTime.now().millisecondsSinceEpoch}',
      tripId: trip.id,
      userName: user.name,
      phoneNumber: user.formattedPhone,
      callPurpose: callPurpose,
      preferredChannel: preferredChannel,
      activeChannel: 'INTERNET_CALL',
      status: 'RINGING_IN_APP',
      fallbackTriggered: preferredChannel != 'INTERNET_ONLY',
      fallbackReason: preferredChannel == 'INTERNET_ONLY'
          ? null
          : 'BACKEND_OFFLINE_LOCAL_MODE',
      transcript: [
        VoiceCallTurnItem(speaker: 'ai', text: greeting, timestamp: now),
      ],
      actionTaken: null,
      outcomeSummary: null,
      isLocalOffline: true,
    );
  }

  static Future<VoiceTurnResponse> _localVoiceTurn({
    required VoiceCallSession session,
    required String userMessage,
    AppAiContext? localContext,
    http.Client? client,
  }) async {
    final now = DateTime.now().toIso8601String();
    final lower = userMessage.toLowerCase().trim();
    final isEmergency =
        RegExp(r'\b(help|emergency|sos|danger|bachao|accident)\b').hasMatch(lower);
    final isQuestion = lower.contains('?') ||
        RegExp(
          r'\b(weather|mausam|temperature|temp|forecast|rain|barish|what|why|how|where|when|who|which|kya|kaise|kahan|kaun|kab|kitna|batao|bata|explain|tell|suggest|recommend|chahiye)\b',
        ).hasMatch(lower);
    final isYes = !isQuestion &&
        RegExp(r'\b(yes|yeah|haan|ha|han|ok|okay|sure|kardo|kar do|swap|safe|theek)\b')
            .hasMatch(lower);
    final isBye = RegExp(
          r'^(?:ok\s+|okay\s+|alright\s+|theek hai\s+|fine\s+)?(?:bye|goodbye|bas|thank you|thanks|shukriya|cut|no|nahi|nope|no thanks|nahi chahiye|nothing else)[!.,\s]*$',
        ).hasMatch(lower) ||
        RegExp(r'\b(bye|goodbye|hang up|end call)\b').hasMatch(lower);

    String reply;
    String? actionTaken = session.actionTaken;
    bool shouldHangup = false;

    if (isEmergency) {
      reply =
          'Main turant high-priority SOS alert aapke group organizer ko bhej raha hoon. Safe jagah par rahiye!';
      actionTaken = 'SOS_ESCALATED';
    } else if (session.callPurpose == 'WEATHER_ALERT' &&
        isYes &&
        actionTaken == null) {
      reply =
          'Done! Maine outdoor spots ko curated indoor alternatives se swap kar diya hai. Aur kuch help chahiye?';
      actionTaken = 'WEATHER_REPLANNED';
    } else if (session.callPurpose == 'SAFE_CHECKIN' &&
        isYes &&
        actionTaken == null) {
      reply =
          'Bahut badhiya! Maine aapka Safe Check-In confirm mark kar diya hai. Safe travels, bye!';
      actionTaken = 'SAFE_CHECKIN_CONFIRMED';
      shouldHangup = true;
    } else if (isBye) {
      reply = 'Theek hai, safe travels! Travora AI hamesha ready hai. Bye!';
      shouldHangup = true;
    } else if (localContext != null) {
      final aiMsg = await AiAssistantService.ask(
        query: userMessage,
        context: localContext,
        voiceReply: true,
        client: client,
      );
      reply = aiMsg.text.replaceAll(RegExp(r'[*#•`]+'), '').trim();
      if (reply.length > 260) {
        reply = '${reply.substring(0, 250)}...';
      }
    } else {
      reply = 'Samajh gaya! Kya main aapki trip itinerary ya weather plan mein kuch update karun?';
    }

    final updatedTranscript = [
      ...session.transcript,
      VoiceCallTurnItem(speaker: 'user', text: userMessage.trim(), timestamp: now),
      VoiceCallTurnItem(speaker: 'ai', text: reply, timestamp: DateTime.now().toIso8601String()),
    ];

    return VoiceTurnResponse(
      session: session.copyWith(
        transcript: updatedTranscript,
        actionTaken: actionTaken,
        status: shouldHangup ? 'COMPLETED' : 'IN_PROGRESS_IN_APP',
      ),
      reply: reply,
      shouldHangup: shouldHangup,
      actionTaken: actionTaken,
    );
  }
}
