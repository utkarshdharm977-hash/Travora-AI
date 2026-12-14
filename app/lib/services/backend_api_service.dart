import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/scam_rag_engine.dart';
import 'package:tripcraft_ai/services/voice_call_service.dart';

class BackendAuthResult {
  const BackendAuthResult({
    required this.user,
    required this.token,
  });

  final AppUser user;
  final String token;
}

class BackendOtpRequestResult {
  const BackendOtpRequestResult({
    required this.ok,
    this.email = '',
    this.expiresInSeconds = 600,
    this.maxAttempts = 3,
    this.lockoutSeconds = 300,
    this.deliveryChannel = '',
    this.devOtp,
    this.errorCode,
    this.errorMessage,
    this.retryAfterSeconds,
    this.networkUnreachable = false,
  });

  final bool ok;
  final String email;
  final int expiresInSeconds;
  final int maxAttempts;
  final int lockoutSeconds;
  final String deliveryChannel;
  final String? devOtp;
  final String? errorCode;
  final String? errorMessage;
  final int? retryAfterSeconds;
  final bool networkUnreachable;
}

class BackendAuthAttemptResult {
  const BackendAuthAttemptResult({
    this.auth,
    this.errorCode,
    this.errorMessage,
    this.attemptsRemaining,
    this.retryAfterSeconds,
    this.networkUnreachable = false,
  });

  final BackendAuthResult? auth;
  final String? errorCode;
  final String? errorMessage;
  final int? attemptsRemaining;
  final int? retryAfterSeconds;
  final bool networkUnreachable;

  bool get isSuccess => auth != null;
}

class BackendPasswordResetResult {
  const BackendPasswordResetResult({
    required this.ok,
    this.email = '',
    this.message = '',
    this.errorCode,
    this.errorMessage,
    this.attemptsRemaining,
    this.retryAfterSeconds,
    this.networkUnreachable = false,
  });

  final bool ok;
  final String email;
  final String message;
  final String? errorCode;
  final String? errorMessage;
  final int? attemptsRemaining;
  final int? retryAfterSeconds;
  final bool networkUnreachable;
}

class BackendHydrationPayload {
  const BackendHydrationPayload({
    required this.trip,
    required this.expenses,
    required this.packingItems,
    required this.bookings,
    required this.guides,
  });

  final TripPlan trip;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final List<TripBooking> bookings;
  final List<InsiderGuide> guides;
}

class GroupJoinBackendResult {
  const GroupJoinBackendResult({
    required this.trip,
    required this.expenses,
    required this.packingItems,
    required this.bookings,
    required this.joinCode,
  });

  final TripPlan trip;
  final List<TripExpense> expenses;
  final List<PackingItem> packingItems;
  final List<TripBooking> bookings;
  final String joinCode;
}

/// Bridges the Flutter app to the Travora Node.js + Supabase (PostgreSQL + pgvector) backend.
/// When no backend URL is configured, every method returns cleanly so offline mode works seamlessly.
class BackendApiService {
  static const String envBackendUrl = String.fromEnvironment('BACKEND_URL', defaultValue: '');
  static const String defaultProductionUrl = 'https://travora-ai-production.up.railway.app';

  static String _baseUrl = envBackendUrl.trim();
  static String? _authToken;

  static String get baseUrl => _baseUrl;
  static String? get authToken => _authToken;
  static bool get isConfigured => _baseUrl.isNotEmpty;

  static void configure(String url) {
    _baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
  }

  static void configureDefaultIfUnset() {
    if (_baseUrl.isNotEmpty) return;
    _baseUrl = defaultProductionUrl;
  }

  static void clearSession() {
    _authToken = null;
  }

  static Map<String, String> _headers({bool withAuth = true}) => {
        'Content-Type': 'application/json',
        if (withAuth && _authToken != null && _authToken!.isNotEmpty)
          'Authorization': 'Bearer $_authToken',
      };

  static Uri? _uri(String path, [Map<String, String>? query]) {
    if (_baseUrl.isEmpty) return null;
    try {
      final parsed = Uri.parse('$_baseUrl$path');
      return query == null ? parsed : parsed.replace(queryParameters: query);
    } catch (_) {
      return null;
    }
  }

  static UserRole _parseRole(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'member':
        return UserRole.member;
      case 'guest':
        return UserRole.guest;
      default:
        return UserRole.organizer;
    }
  }

  static ActivityCategory _parseCategory(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'beach':
        return ActivityCategory.beach;
      case 'adventure':
        return ActivityCategory.adventure;
      case 'indoor':
        return ActivityCategory.indoor;
      case 'food':
        return ActivityCategory.food;
      case 'picnic':
        return ActivityCategory.picnic;
      default:
        return ActivityCategory.heritage;
    }
  }

  static BookingType _parseBookingType(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'flight':
        return BookingType.flight;
      case 'train':
        return BookingType.train;
      case 'bus':
        return BookingType.bus;
      case 'transfer':
        return BookingType.transfer;
      case 'pass':
        return BookingType.pass;
      default:
        return BookingType.stay;
    }
  }

  static AppUser _userFromJson(Map<String, dynamic> j) {
    return AppUser(
      name: (j['name'] ?? 'Traveler').toString(),
      whatsappPhone: (j['whatsapp_phone'] ?? '').toString(),
      email: (j['email'] ?? '').toString(),
      role: _parseRole(j['role']?.toString()),
      whatsappAlertsEnabled: j['whatsapp_alerts_enabled'] != false,
    );
  }

  static ItineraryActivity _activityFromJson(Map<String, dynamic> j) {
    return ItineraryActivity(
      id: (j['id'] ?? '').toString(),
      day: (j['day'] as num?)?.toInt() ?? 1,
      timeSlot: (j['time_slot'] ?? '10:00 AM').toString(),
      title: (j['title'] ?? '').toString(),
      location: (j['location'] ?? '').toString(),
      category: _parseCategory(j['category']?.toString()),
      isOutdoor: j['is_outdoor'] == true,
      estimatedCost: (j['estimated_cost'] as num?)?.toDouble() ?? 0,
      safetyScore: (j['safety_score'] as num?)?.toInt() ?? 95,
      insiderTip: (j['insider_tip'] ?? '').toString(),
      isSwappedForWeather: j['is_swapped_for_weather'] == true,
      originalTitle: j['original_title']?.toString(),
    );
  }

  static TripExpense _expenseFromJson(Map<String, dynamic> j) {
    Map<String, double>? customShares;
    final rawShares = j['custom_shares'];
    if (rawShares is Map) {
      customShares = rawShares.map(
        (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
      );
    }
    return TripExpense(
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? 'Expense').toString(),
      paidBy: (j['paid_by'] ?? 'Utkarsh').toString(),
      amount: (j['amount'] as num?)?.toDouble() ?? 0,
      splitAmong: (j['split_among'] as List? ?? const []).map((e) => e.toString()).toList(),
      category: (j['category'] ?? 'Misc').toString(),
      timestampLabel: (j['timestamp_label'] ?? 'Just now').toString(),
      customShares: customShares,
      isSettlement: j['is_settlement'] == true,
    );
  }

  static PackingItem _packingFromJson(Map<String, dynamic> j) {
    return PackingItem(
      id: (j['id'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      category: (j['category'] ?? 'Essentials').toString(),
      checked: j['checked'] == true,
      weatherTriggered: j['weather_triggered'] == true,
    );
  }

  static TripBooking _bookingFromJson(Map<String, dynamic> j) {
    final travelDateRaw = j['travel_date']?.toString();
    return TripBooking(
      id: (j['id'] ?? '').toString(),
      type: _parseBookingType(j['type']?.toString()),
      title: (j['title'] ?? '').toString(),
      provider: (j['provider'] ?? '').toString(),
      pnrOrRef: (j['pnr_or_ref'] ?? '').toString(),
      status: (j['status'] ?? 'Confirmed').toString(),
      dateLabel: (j['date_label'] ?? '').toString(),
      departureTime: (j['departure_time'] ?? '').toString(),
      arrivalTime: (j['arrival_time'] ?? '').toString(),
      durationLabel: (j['duration_label'] ?? '').toString(),
      originCode: (j['origin_code'] ?? '').toString(),
      originCity: (j['origin_city'] ?? '').toString(),
      destCode: (j['dest_code'] ?? '').toString(),
      destCity: (j['dest_city'] ?? '').toString(),
      seatOrRoom: (j['seat_or_room'] ?? '').toString(),
      gateOrTerminal: (j['gate_or_terminal'] ?? '').toString(),
      locationQuery: (j['location_query'] ?? '').toString(),
      priceInr: (j['price_inr'] as num?)?.toDouble() ?? 0,
      notes: (j['notes'] ?? '').toString(),
      isUserAdded: j['is_user_added'] == true,
      rawQrData: j['raw_qr_data']?.toString(),
      passengerName: j['passenger_name']?.toString(),
      verificationSource: j['verification_source']?.toString(),
      travelDate: travelDateRaw != null && travelDateRaw.isNotEmpty
          ? DateTime.tryParse(travelDateRaw)
          : null,
      isExpired: j['is_expired'] == true,
      expiryLabel: j['expiry_label']?.toString(),
    );
  }

  static InsiderGuide _guideFromJson(Map<String, dynamic> j) {
    return InsiderGuide(
      id: (j['id'] ?? '').toString(),
      destination: (j['destination'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      type: (j['type'] ?? 'HIDDEN_GEM').toString(),
      summary: (j['summary'] ?? '').toString(),
      actionAdvice: (j['action_advice'] ?? '').toString(),
      sourceRef: (j['source_ref'] ?? '').toString(),
      tags: (j['tags'] as List? ?? const []).map((e) => e.toString()).toList(),
    );
  }

  static TripPlan _tripFromJson(Map<String, dynamic> j) {
    final activities = (j['activities'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(_activityFromJson)
        .toList();
    return TripPlan(
      id: (j['id'] ?? '').toString(),
      destination: (j['destination'] ?? '').toString(),
      vibe: (j['vibe'] ?? 'AI Smart Plan').toString(),
      days: (j['days'] as num?)?.toInt() ?? 4,
      totalBudget: (j['total_budget'] as num?)?.toDouble() ?? 24000,
      members: (j['members'] as List? ?? const []).map((e) => e.toString()).toList(),
      weatherStatus: (j['weather_status'] ?? 'Clear · 26°C').toString(),
      weatherRiskScore: (j['weather_risk_score'] as num?)?.toInt() ?? 18,
      isDisruptionActive: j['is_disruption_active'] == true,
      activities: activities,
      distanceKm: (j['distance_km'] as num?)?.toInt() ?? 142,
      temperatureC: (j['temperature_c'] as num?)?.toInt() ?? 26,
      airportCode: (j['airport_code'] ?? 'IXC').toString(),
      stayName: (j['stay_name'] ?? 'Heritage Boutique Stay').toString(),
      flightDuration: (j['flight_duration'] ?? '1h 55m').toString(),
    );
  }

  static Future<http.Response?> _postWithLocalFallback({
    required String path,
    required Map<String, dynamic> body,
    http.Client? client,
  }) async {
    final uri = _uri(path);
    if (uri == null) return null;
    final activeClient = client ?? http.Client();
    final authTimeout = _baseUrl == 'http://10.0.2.2:8000'
        ? const Duration(seconds: 10)
        : const Duration(seconds: 18);
    try {
      try {
        return await activeClient
            .post(uri, headers: _headers(withAuth: false), body: jsonEncode(body))
            .timeout(authTimeout);
      } catch (_) {
        // Fallback for physical Android devices using `adb reverse tcp:8000 tcp:8000`.
        if (_baseUrl == 'http://10.0.2.2:8000' && client == null) {
          try {
            final localhostUri = Uri.parse('http://localhost:8000$path');
            final res = await activeClient
                .post(localhostUri, headers: _headers(withAuth: false), body: jsonEncode(body))
                .timeout(const Duration(seconds: 3));
            _baseUrl = 'http://localhost:8000';
            return res;
          } catch (_) {
            return null;
          }
        }
        return null;
      }
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Map<String, dynamic> _tryDecodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }

  static BackendAuthResult? _consumeAuthResponse(Map<String, dynamic> decoded) {
    final token = decoded['token']?.toString() ?? '';
    final userMap = decoded['user'] as Map<String, dynamic>?;
    final welcomeMap = decoded['welcome_call'] as Map<String, dynamic>?;
    if (welcomeMap != null) {
      VoiceCallService.registerPendingStartupCall(
        VoiceCallSession.fromJson(welcomeMap),
      );
    }
    if (token.isNotEmpty && userMap != null) {
      _authToken = token;
      return BackendAuthResult(user: _userFromJson(userMap), token: token);
    }
    return null;
  }

  static Future<BackendOtpRequestResult> requestRegistrationOtp({
    required String name,
    required String email,
    required String password,
    required String whatsappPhone,
    required UserRole role,
    bool whatsappAlertsEnabled = true,
    http.Client? client,
  }) async {
    if (!isConfigured) {
      return const BackendOtpRequestResult(
        ok: false,
        networkUnreachable: true,
        errorCode: 'BACKEND_UNCONFIGURED',
        errorMessage: 'Backend URL is not configured.',
      );
    }

    final res = await _postWithLocalFallback(
      path: '/api/auth/register/request-otp',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'whatsapp_phone': whatsappPhone.trim(),
        'role': role.label,
        'whatsapp_alerts_enabled': whatsappAlertsEnabled,
      },
      client: client,
    );

    if (res == null) {
      return const BackendOtpRequestResult(
        ok: false,
        networkUnreachable: true,
        errorCode: 'NETWORK_UNREACHABLE',
        errorMessage: 'Could not reach server. Please check your connection.',
      );
    }

    return _parseOtpRequestResponse(res, fallbackEmail: email);
  }

  static BackendOtpRequestResult _parseOtpRequestResponse(
    http.Response res, {
    required String fallbackEmail,
  }) {
    final decoded = _tryDecodeMap(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return BackendOtpRequestResult(
        ok: true,
        email: (decoded['email'] ?? fallbackEmail.trim()).toString(),
        expiresInSeconds: (decoded['expires_in_seconds'] as num?)?.toInt() ?? 600,
        maxAttempts: (decoded['max_attempts'] as num?)?.toInt() ?? 3,
        lockoutSeconds: (decoded['lockout_seconds'] as num?)?.toInt() ?? 300,
        deliveryChannel: (decoded['delivery_channel'] ?? '').toString(),
        devOtp: decoded['dev_otp']?.toString(),
      );
    }

    return BackendOtpRequestResult(
      ok: false,
      errorCode: decoded['error']?.toString(),
      errorMessage: decoded['message']?.toString() ??
          (res.statusCode == 404
              ? 'OTP endpoint not found. Restart backend server.'
              : 'Could not send OTP (${res.statusCode}).'),
      retryAfterSeconds: (decoded['retry_after_seconds'] as num?)?.toInt(),
    );
  }

  static Future<BackendOtpRequestResult> requestPasswordResetOtp({
    required String email,
    http.Client? client,
  }) async {
    if (!isConfigured) {
      return const BackendOtpRequestResult(
        ok: false,
        networkUnreachable: true,
        errorCode: 'BACKEND_UNCONFIGURED',
        errorMessage: 'Backend URL is not configured.',
      );
    }

    final res = await _postWithLocalFallback(
      path: '/api/auth/forgot-password/request-otp',
      body: {'email': email.trim()},
      client: client,
    );

    if (res == null) {
      return const BackendOtpRequestResult(
        ok: false,
        networkUnreachable: true,
        errorCode: 'NETWORK_UNREACHABLE',
        errorMessage: 'Could not reach server. Please check your connection.',
      );
    }

    return _parseOtpRequestResponse(res, fallbackEmail: email);
  }

  static Future<BackendPasswordResetResult> resetPasswordWithOtp({
    required String email,
    required String otp,
    required String newPassword,
    http.Client? client,
  }) async {
    if (!isConfigured) {
      return const BackendPasswordResetResult(
        ok: false,
        networkUnreachable: true,
        errorCode: 'BACKEND_UNCONFIGURED',
        errorMessage: 'Backend URL is not configured.',
      );
    }

    final res = await _postWithLocalFallback(
      path: '/api/auth/forgot-password/reset',
      body: {
        'email': email.trim(),
        'otp': otp.trim(),
        'new_password': newPassword,
      },
      client: client,
    );

    if (res == null) {
      return const BackendPasswordResetResult(
        ok: false,
        networkUnreachable: true,
        errorCode: 'NETWORK_UNREACHABLE',
        errorMessage: 'Could not reach server. Please check your connection.',
      );
    }

    final decoded = _tryDecodeMap(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return BackendPasswordResetResult(
        ok: true,
        email: (decoded['email'] ?? email.trim()).toString(),
        message: (decoded['message'] ?? 'Password reset successfully.').toString(),
      );
    }

    return BackendPasswordResetResult(
      ok: false,
      errorCode: decoded['error']?.toString(),
      errorMessage: decoded['message']?.toString() ?? 'Could not reset password.',
      attemptsRemaining: (decoded['attempts_remaining'] as num?)?.toInt(),
      retryAfterSeconds: (decoded['retry_after_seconds'] as num?)?.toInt(),
    );
  }

  static Future<BackendAuthAttemptResult> verifyRegistrationOtp({
    required String email,
    required String otp,
    http.Client? client,
  }) async {
    if (!isConfigured) {
      return const BackendAuthAttemptResult(
        networkUnreachable: true,
        errorCode: 'BACKEND_UNCONFIGURED',
        errorMessage: 'Backend URL is not configured.',
      );
    }

    final res = await _postWithLocalFallback(
      path: '/api/auth/register/verify-otp',
      body: {
        'email': email.trim(),
        'otp': otp.trim(),
      },
      client: client,
    );

    if (res == null) {
      return const BackendAuthAttemptResult(
        networkUnreachable: true,
        errorCode: 'NETWORK_UNREACHABLE',
        errorMessage: 'Could not reach server. Please check your connection.',
      );
    }

    final decoded = _tryDecodeMap(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final auth = _consumeAuthResponse(decoded);
      if (auth != null) {
        return BackendAuthAttemptResult(auth: auth);
      }
    }

    return BackendAuthAttemptResult(
      errorCode: decoded['error']?.toString(),
      errorMessage: decoded['message']?.toString() ?? 'OTP verification failed.',
      attemptsRemaining: (decoded['attempts_remaining'] as num?)?.toInt(),
      retryAfterSeconds: (decoded['retry_after_seconds'] as num?)?.toInt(),
    );
  }

  static Future<BackendAuthAttemptResult> loginWithDetails({
    String email = '',
    String whatsappPhone = '',
    required String password,
    http.Client? client,
  }) async {
    final trimmedEmail = email.trim();
    final digitsPhone = whatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (!isConfigured || password.isEmpty || (trimmedEmail.isEmpty && digitsPhone.isEmpty)) {
      return const BackendAuthAttemptResult(networkUnreachable: true);
    }

    final res = await _postWithLocalFallback(
      path: '/api/auth/login',
      body: {
        if (trimmedEmail.isNotEmpty) 'email': trimmedEmail,
        if (digitsPhone.isNotEmpty) 'whatsapp_phone': whatsappPhone.trim(),
        'password': password,
      },
      client: client,
    );

    if (res == null) {
      return const BackendAuthAttemptResult(
        networkUnreachable: true,
        errorCode: 'NETWORK_UNREACHABLE',
        errorMessage: 'Could not reach server.',
      );
    }

    final decoded = _tryDecodeMap(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final auth = _consumeAuthResponse(decoded);
      if (auth != null) {
        return BackendAuthAttemptResult(auth: auth);
      }
    }

    return BackendAuthAttemptResult(
      errorCode: decoded['error']?.toString(),
      errorMessage: decoded['message']?.toString() ?? 'Invalid credentials.',
    );
  }

  static Future<BackendAuthResult?> authenticate({
    required bool isRegister,
    required String name,
    required String email,
    required String password,
    required String whatsappPhone,
    required UserRole role,
    http.Client? client,
  }) async {
    final path = isRegister ? '/api/auth/register' : '/api/auth/login';
    final digitsPhone = whatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final trimmedEmail = email.trim();
    final effectiveEmail = trimmedEmail.isNotEmpty
        ? trimmedEmail
        : (digitsPhone.isNotEmpty ? '$digitsPhone@whatsapp.travora.ai' : '');

    if (!isConfigured || password.isEmpty) return null;
    if (isRegister && effectiveEmail.isEmpty) return null;
    if (!isRegister && effectiveEmail.isEmpty && digitsPhone.isEmpty) return null;

    final body = isRegister
        ? {
            'name': name.trim(),
            'email': effectiveEmail,
            'password': password,
            'whatsapp_phone': whatsappPhone,
            'role': role.label,
          }
        : {
            if (trimmedEmail.isNotEmpty) 'email': trimmedEmail,
            if (digitsPhone.isNotEmpty) 'whatsapp_phone': whatsappPhone,
            'password': password,
          };

    final res = await _postWithLocalFallback(path: path, body: body, client: client);
    if (res != null && res.statusCode >= 200 && res.statusCode < 300) {
      return _consumeAuthResponse(_tryDecodeMap(res.body));
    }
    return null;
  }

  static Future<bool> ensureDemoOrUserSession(AppUser user, {http.Client? client}) async {
    if (_authToken != null && _authToken!.isNotEmpty) return true;
    // Never silently fall back to the shared demo account for a freshly registered user.
    if (user.isFreshRegistration) return false;
    final email = user.email.trim().isNotEmpty
        ? user.email.trim()
        : '${user.name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}@travora.ai';

    final loginRes = await authenticate(
      isRegister: false,
      name: user.name,
      email: email,
      password: 'travora-demo-pass',
      whatsappPhone: user.whatsappPhone,
      role: user.role,
      client: client,
    );
    if (loginRes != null) return true;

    final demoRes = await authenticate(
      isRegister: false,
      name: 'Utkarsh',
      email: 'utkarsh@travora.ai',
      password: 'travora-demo-pass',
      whatsappPhone: '918087412366',
      role: UserRole.organizer,
      client: client,
    );
    return demoRes != null;
  }

  static Future<void> updateProfile(AppUser user, {http.Client? client}) async {
    final uri = _uri('/api/auth/me');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient
          .patch(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'name': user.name,
              'whatsapp_phone': user.whatsappPhone,
              'whatsapp_alerts_enabled': user.whatsappAlertsEnabled,
              'role': user.role.label,
            }),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback keeps local profile active
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<List<InsiderGuide>> fetchRagGuides({
    int limit = 25,
    http.Client? client,
  }) async {
    final ragUri = _uri('/api/rag/insider-search', {'limit': '$limit'});
    if (ragUri == null || _authToken == null) return const [];
    final activeClient = client ?? http.Client();
    try {
      final ragRes = await activeClient
          .get(ragUri, headers: _headers())
          .timeout(const Duration(seconds: 12));
      if (ragRes.statusCode == 200) {
        final ragJson = jsonDecode(ragRes.body) as Map<String, dynamic>;
        return (ragJson['results'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_guideFromJson)
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<BackendHydrationPayload?> hydrateActiveTrip(
    AppUser user, {
    String? preferredTripId,
    http.Client? client,
  }) async {
    if (!isConfigured) return null;
    final activeClient = client ?? http.Client();
    try {
      final hasSession = await ensureDemoOrUserSession(user, client: activeClient);
      if (!hasSession) return null;

      final listUri = _uri('/api/trips');
      if (listUri == null) return null;
      final listRes = await activeClient
          .get(listUri, headers: _headers())
          .timeout(const Duration(seconds: 12));
      if (listRes.statusCode != 200) return null;

      final listDecoded = jsonDecode(listRes.body) as Map<String, dynamic>;
      final tripsList = (listDecoded['trips'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      if (tripsList.isEmpty) return null;

      final normalizedUserName = user.name.trim().toLowerCase();
      Map<String, dynamic>? picked;
      if (preferredTripId != null) {
        for (final t in tripsList) {
          if (t['id'] == preferredTripId) {
            picked = t;
            break;
          }
        }
      }
      if (picked == null && normalizedUserName.isNotEmpty) {
        for (final t in tripsList) {
          final members = (t['members'] as List? ?? const [])
              .map((m) => m.toString().trim().toLowerCase())
              .toList();
          if (members.contains(normalizedUserName)) {
            picked = t;
            break;
          }
        }
      }
      picked ??= tripsList.firstWhere(
        (t) => t['id'] == 'TRIP-GOA-2026',
        orElse: () => tripsList.first,
      );
      final targetId = picked['id'].toString();

      final detailUri = _uri('/api/trips/$targetId');
      final ragUri = _uri('/api/rag/insider-search', {'limit': '25'});
      if (detailUri == null || ragUri == null) return null;

      final detailRes = await activeClient.get(detailUri, headers: _headers()).timeout(const Duration(seconds: 12));
      if (detailRes.statusCode != 200) return null;
      final detailJson = (jsonDecode(detailRes.body) as Map<String, dynamic>)['trip'] as Map<String, dynamic>;

      final expenses = (detailJson['expenses'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(_expenseFromJson)
          .toList();
      final packing = (detailJson['checklist'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(_packingFromJson)
          .toList();
      final bookings = (detailJson['bookings'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(_bookingFromJson)
          .toList();

      var guides = const <InsiderGuide>[];
      final ragRes = await activeClient.get(ragUri, headers: _headers()).timeout(const Duration(seconds: 12));
      if (ragRes.statusCode == 200) {
        final ragJson = jsonDecode(ragRes.body) as Map<String, dynamic>;
        guides = (ragJson['results'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_guideFromJson)
            .toList();
      }

      return BackendHydrationPayload(
        trip: _tripFromJson(detailJson),
        expenses: expenses,
        packingItems: packing,
        bookings: bookings,
        guides: guides,
      );
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<TripPlan?> createTrip({
    required String destination,
    required int days,
    required double budget,
    required String vibe,
    required List<String> members,
    http.Client? client,
  }) async {
    final uri = _uri('/api/trips');
    if (uri == null || _authToken == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'destination': destination,
              'days': days,
              'total_budget': budget,
              'vibe': vibe.isEmpty ? 'AI Smart Plan' : vibe,
              'members': members,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 201) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return _tripFromJson(decoded['trip'] as Map<String, dynamic>);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> updateTripMembers(String tripId, List<String> members, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient
          .patch(uri, headers: _headers(), body: jsonEncode({'members': members}))
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Ignore offline error
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<ItineraryActivity?> addActivity(
    String tripId,
    ItineraryActivity activity, {
    http.Client? client,
  }) async {
    final uri = _uri('/api/trips/$tripId/activities');
    if (uri == null || _authToken == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'day': activity.day,
              'time_slot': activity.timeSlot,
              'title': activity.title,
              'location': activity.location,
              'category': activity.category.label,
              'is_outdoor': activity.isOutdoor,
              'estimated_cost': activity.estimatedCost,
              'safety_score': activity.safetyScore,
              'insider_tip': activity.insiderTip,
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 201) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return _activityFromJson(decoded['activity'] as Map<String, dynamic>);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> deleteActivity(String tripId, String activityId, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/activities/$activityId');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient.delete(uri, headers: _headers()).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> replanTrip(String tripId, {String weatherCondition = 'HEAVY_RAIN', http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/replan');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({'weather_condition': weatherCondition, 'day_number': 2}),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<TripExpense?> addExpense(String tripId, TripExpense expense, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/expenses');
    if (uri == null || _authToken == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'title': expense.title,
              'paid_by': expense.paidBy,
              'amount': expense.amount,
              'split_among': expense.splitAmong,
              'category': expense.category,
              'timestamp_label': expense.timestampLabel,
              'custom_shares': expense.customShares,
              'is_settlement': expense.isSettlement,
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 201) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return _expenseFromJson(decoded['expense'] as Map<String, dynamic>);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> updateExpense(String tripId, TripExpense expense, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/expenses/${expense.id}');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient
          .patch(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'title': expense.title,
              'paid_by': expense.paidBy,
              'amount': expense.amount,
              'split_among': expense.splitAmong,
              'category': expense.category,
              'timestamp_label': expense.timestampLabel,
              'custom_shares': expense.customShares,
            }),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> deleteExpense(String tripId, String expenseId, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/expenses/$expenseId');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient.delete(uri, headers: _headers()).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> togglePackingItem(String tripId, String itemId, bool checked, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/checklist');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient
          .patch(
            uri,
            headers: _headers(),
            body: jsonEncode({'item_id': itemId, 'checked': checked}),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<List<PackingItem>?> addPackingItem(
    String tripId,
    String name,
    String category, {
    http.Client? client,
  }) async {
    final uri = _uri('/api/trips/$tripId/checklist');
    if (uri == null || _authToken == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .patch(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'add_item': {'name': name, 'category': category},
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return (decoded['checklist'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_packingFromJson)
            .toList();
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<TripBooking?> addBooking(String tripId, TripBooking b, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/bookings');
    if (uri == null || _authToken == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'id': b.id,
              'type': b.type.name,
              'title': b.title,
              'provider': b.provider,
              'pnr_or_ref': b.pnrOrRef,
              'status': b.status,
              'date_label': b.dateLabel,
              'departure_time': b.departureTime,
              'arrival_time': b.arrivalTime,
              'duration_label': b.durationLabel,
              'origin_code': b.originCode,
              'origin_city': b.originCity,
              'dest_code': b.destCode,
              'dest_city': b.destCity,
              'seat_or_room': b.seatOrRoom,
              'gate_or_terminal': b.gateOrTerminal,
              'location_query': b.locationQuery,
              'price_inr': b.priceInr,
              'notes': b.notes,
              'is_user_added': b.isUserAdded,
              'raw_qr_data': b.rawQrData,
              'passenger_name': b.passengerName,
              'verification_source': b.verificationSource,
              'travel_date': b.travelDate?.toIso8601String(),
              'is_expired': b.isExpired,
              'expiry_label': b.expiryLabel,
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 201) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return _bookingFromJson(decoded['booking'] as Map<String, dynamic>);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> updateBooking(String tripId, TripBooking b, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/bookings/${b.id}');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient
          .patch(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'type': b.type.name,
              'title': b.title,
              'provider': b.provider,
              'pnr_or_ref': b.pnrOrRef,
              'status': b.status,
              'date_label': b.dateLabel,
              'departure_time': b.departureTime,
              'arrival_time': b.arrivalTime,
              'duration_label': b.durationLabel,
              'origin_code': b.originCode,
              'origin_city': b.originCity,
              'dest_code': b.destCode,
              'dest_city': b.destCity,
              'seat_or_room': b.seatOrRoom,
              'gate_or_terminal': b.gateOrTerminal,
              'location_query': b.locationQuery,
              'price_inr': b.priceInr,
              'notes': b.notes,
              'travel_date': b.travelDate?.toIso8601String(),
              'is_expired': b.isExpired,
              'expiry_label': b.expiryLabel,
            }),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> deleteBooking(String tripId, String bookingId, {http.Client? client}) async {
    final uri = _uri('/api/trips/$tripId/bookings/$bookingId');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient.delete(uri, headers: _headers()).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<void> addRagGuide(InsiderGuide guide, {http.Client? client}) async {
    final uri = _uri('/api/rag/guides');
    if (uri == null || _authToken == null) return;
    final activeClient = client ?? http.Client();
    try {
      await activeClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'destination': guide.destination,
              'title': guide.title,
              'type': guide.type,
              'summary': guide.summary,
              'action_advice': guide.actionAdvice,
              'source_ref': guide.sourceRef,
              'tags': guide.tags,
            }),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Offline fallback
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<ScamRagAnalysisResult?> analyzeScamWithRag({
    required String text,
    required String destination,
    http.Client? client,
  }) async {
    final uri = _uri('/api/rag/analyze');
    if (uri == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .post(
            uri,
            headers: _headers(withAuth: _authToken != null),
            body: jsonEncode({
              'text': text,
              'destination': destination,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return ScamRagAnalysisResult.fromJson(decoded);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<RagGroundedAnswerResult?> askRagGrounded({
    required String query,
    required String destination,
    String? typeFilter,
    http.Client? client,
  }) async {
    final uri = _uri('/api/rag/ask');
    if (uri == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .post(
            uri,
            headers: _headers(withAuth: _authToken != null),
            body: jsonEncode({
              'query': query,
              'destination': destination,
              if (typeFilter != null && typeFilter != 'ALL' && typeFilter != 'THIS_TRIP')
                'type': typeFilter,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return RagGroundedAnswerResult.fromJson(decoded);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<GroupJoinBackendResult?> joinTripByQr({
    String? tripId,
    String? joinCode,
    required String memberName,
    http.Client? client,
  }) async {
    final uri = _uri('/api/trips/join');
    if (uri == null || _authToken == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              if (tripId != null && tripId.trim().isNotEmpty) 'trip_id': tripId.trim(),
              if (joinCode != null && joinCode.trim().isNotEmpty) 'join_code': joinCode.trim(),
              'member_name': memberName.trim(),
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final tripMap = decoded['trip'] as Map<String, dynamic>?;
        if (tripMap == null) return null;
        return GroupJoinBackendResult(
          trip: _tripFromJson(tripMap),
          expenses: (tripMap['expenses'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(_expenseFromJson)
              .toList(),
          packingItems: (tripMap['checklist'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(_packingFromJson)
              .toList(),
          bookings: (tripMap['bookings'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(_bookingFromJson)
              .toList(),
          joinCode: (decoded['join_code'] ?? '').toString(),
        );
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  static Future<GroupJoinBackendResult?> fetchTripBundleById({
    required String tripId,
    http.Client? client,
  }) async {
    final uri = _uri('/api/trips/${Uri.encodeComponent(tripId)}');
    if (uri == null || _authToken == null) return null;
    final activeClient = client ?? http.Client();
    try {
      final res = await activeClient
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final tripMap = decoded['trip'] as Map<String, dynamic>?;
        if (tripMap == null) return null;
        final clean = tripId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
        final codeSuffix = clean.length >= 6 ? clean.substring(clean.length - 6) : clean.padLeft(6, '0');
        return GroupJoinBackendResult(
          trip: _tripFromJson(tripMap),
          expenses: (tripMap['expenses'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(_expenseFromJson)
              .toList(),
          packingItems: (tripMap['checklist'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(_packingFromJson)
              .toList(),
          bookings: (tripMap['bookings'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(_bookingFromJson)
              .toList(),
          joinCode: 'TRV-$codeSuffix',
        );
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) activeClient.close();
    }
  }
}
