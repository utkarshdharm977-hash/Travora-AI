import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/ai_assistant_service.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';
import 'package:tripcraft_ai/services/voice_call_service.dart';
import 'package:tripcraft_ai/widgets/ai_voice_call_sheet.dart';
import 'package:tripcraft_ai/widgets/profile_hub_sheet.dart';

void main() {
  tearDown(() {
    BackendApiService.configure('');
  });

  group('VoiceCallService Hybrid SIM -> Internet Fallback Tests', () {
    test('falls back cleanly to local in-app internet call when backend is unconfigured', () async {
      BackendApiService.configure('');
      final session = await VoiceCallService.triggerHybridCall(
        user: AppUser.demoDefault(),
        trip: TripSeedData.createInitialTrip(),
        callPurpose: 'WEATHER_ALERT',
      );

      expect(session.activeChannel, 'INTERNET_CALL');
      expect(session.fallbackTriggered, true);
      expect(session.fallbackReason, 'BACKEND_OFFLINE_LOCAL_MODE');
      expect(session.transcript.isNotEmpty, true);
      expect(session.transcript.first.isAi, true);
    });

    test('parses backend SIM->Internet fallback response and processes multi-turn voice reply', () async {
      BackendApiService.configure('http://127.0.0.1:8000');
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/calls/trigger') {
          return http.Response(
            jsonEncode({
              'call': {
                'id': 'call-test-01',
                'trip_id': 'TRIP-GOA-2026',
                'user_name': 'Utkarsh',
                'phone_number': '+919876543210',
                'call_purpose': 'WEATHER_ALERT',
                'preferred_channel': 'HYBRID_SIM_FIRST',
                'active_channel': 'INTERNET_CALL',
                'status': 'RINGING_IN_APP',
                'fallback_triggered': true,
                'fallback_reason': 'SIM_BALANCE_OR_LIMIT_EXHAUSTED',
                'transcript': [
                  {
                    'speaker': 'ai',
                    'text': 'Namaste Utkarsh, weather alert hai. Indoor plan swap kar dein?',
                    'timestamp': '2026-12-13T00:00:00Z',
                  }
                ],
                'action_taken': null,
                'outcome_summary': null,
              },
            }),
            201,
          );
        }
        if (request.url.path == '/api/calls/call-test-01/turn') {
          return http.Response(
            jsonEncode({
              'call': {
                'id': 'call-test-01',
                'trip_id': 'TRIP-GOA-2026',
                'user_name': 'Utkarsh',
                'phone_number': '+919876543210',
                'call_purpose': 'WEATHER_ALERT',
                'preferred_channel': 'HYBRID_SIM_FIRST',
                'active_channel': 'INTERNET_CALL',
                'status': 'IN_PROGRESS_IN_APP',
                'fallback_triggered': true,
                'fallback_reason': 'SIM_BALANCE_OR_LIMIT_EXHAUSTED',
                'transcript': [
                  {
                    'speaker': 'ai',
                    'text': 'Namaste Utkarsh, weather alert hai. Indoor plan swap kar dein?',
                    'timestamp': '2026-12-13T00:00:00Z',
                  },
                  {
                    'speaker': 'user',
                    'text': 'Haan swap kardo',
                    'timestamp': '2026-12-13T00:00:05Z',
                  },
                  {
                    'speaker': 'ai',
                    'text': 'Done! Indoor plan update ho gaya hai.',
                    'timestamp': '2026-12-13T00:00:06Z',
                  }
                ],
                'action_taken': 'WEATHER_REPLANNED (2 swapped)',
                'outcome_summary': 'Swapped outdoor plans',
              },
              'reply': 'Done! Indoor plan update ho gaya hai.',
              'should_hangup': false,
              'action_taken': 'WEATHER_REPLANNED (2 swapped)',
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final session = await VoiceCallService.triggerHybridCall(
        user: AppUser.demoDefault(),
        trip: TripSeedData.createInitialTrip(),
        callPurpose: 'WEATHER_ALERT',
        client: mockClient,
      );

      expect(session.id, 'call-test-01');
      expect(session.isInternetCall, true);
      expect(session.fallbackTriggered, true);

      final turn = await VoiceCallService.sendTurn(
        session: session,
        userMessage: 'Haan swap kardo',
        client: mockClient,
      );

      expect(turn.actionTaken, 'WEATHER_REPLANNED (2 swapped)');
      expect(turn.reply, 'Done! Indoor plan update ho gaya hai.');
      expect(turn.session.transcript.length, 3);
    });

    testWidgets('AiVoiceCallDialog renders incoming call with fallback badge and accepts call', (tester) async {
      final session = VoiceCallSession(
        id: 'local-call-1',
        tripId: 'TRIP-GOA-2026',
        userName: 'Utkarsh',
        phoneNumber: '+91 98765 43210',
        callPurpose: 'WEATHER_ALERT',
        preferredChannel: 'HYBRID_SIM_FIRST',
        activeChannel: 'INTERNET_CALL',
        status: 'RINGING_IN_APP',
        fallbackTriggered: true,
        fallbackReason: 'SIM_NO_ANSWER',
        transcript: const [
          VoiceCallTurnItem(
            speaker: 'ai',
            text: 'Namaste Utkarsh, weather alert hai!',
            timestamp: '2026-12-13T00:00:00Z',
          ),
        ],
        actionTaken: null,
        outcomeSummary: null,
        isLocalOffline: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiVoiceCallDialog(initialSession: session),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Travora AI Calling...'), findsOneWidget);
      expect(find.text('IN-APP INTERNET CALL (₹0 FREE)'), findsOneWidget);
      expect(find.text('SIM call unanswered -> Auto-switched to Internet Call'), findsOneWidget);
      expect(find.text('Answer AI'), findsOneWidget);

      await tester.tap(find.text('Answer AI'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Namaste Utkarsh, weather alert hai!'), findsOneWidget);
      expect(find.text('End Call'), findsOneWidget);
    });

    test('BackendApiService.authenticate registers welcome_call when SIM falls back to internet call', () async {
      BackendApiService.configure('http://127.0.0.1:8000');
      VoiceCallService.takePendingStartupCall(); // clear any prior state
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/register') {
          return http.Response(
            jsonEncode({
              'token': 'jwt-demo-token',
              'user': {
                'id': 'u-99',
                'name': 'Rohan',
                'email': 'rohan@travora.ai',
                'whatsapp_phone': '919876543210',
                'role': 'Member',
                'whatsapp_alerts_enabled': true,
              },
              'welcome_call': {
                'id': 'call-welcome-99',
                'trip_id': 'TRIP-GOA-2026',
                'user_name': 'Rohan',
                'phone_number': '+919876543210',
                'call_purpose': 'WELCOME_ONBOARDING',
                'preferred_channel': 'HYBRID_SIM_FIRST',
                'active_channel': 'INTERNET_CALL',
                'status': 'RINGING_IN_APP',
                'fallback_triggered': true,
                'fallback_reason': 'SIM_TRIAL_UNVERIFIED_NUMBER',
                'transcript': [
                  {
                    'speaker': 'ai',
                    'text': 'Namaste Rohan, Travora AI mein welcome! Main Ananya hoon.',
                    'timestamp': '2026-12-13T00:00:00Z',
                  }
                ],
              },
            }),
            201,
          );
        }
        return http.Response('{}', 404);
      });

      final auth = await BackendApiService.authenticate(
        isRegister: true,
        name: 'Rohan',
        email: 'rohan@travora.ai',
        password: 'password123',
        whatsappPhone: '919876543210',
        role: UserRole.member,
        client: mockClient,
      );

      expect(auth, isNotNull);
      final startupCall = VoiceCallService.takePendingStartupCall();
      expect(startupCall, isNotNull);
      expect(startupCall!.callPurpose, 'WELCOME_ONBOARDING');
      expect(startupCall.activeChannel, 'INTERNET_CALL');
      expect(startupCall.fallbackReason, 'SIM_TRIAL_UNVERIFIED_NUMBER');
    });

    testWidgets('ProfileHubSheet shows pinned Traveler Hub bar and triggers AI Voice Call cleanly', (tester) async {
      var called = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showProfileHubSheet(
                  context: ctx,
                  currentUser: AppUser.demoDefault(),
                  trip: TripSeedData.createInitialTrip(),
                  role: UserRole.organizer,
                  totalSpent: 12800,
                  bookingsCount: 3,
                  packedCount: 2,
                  totalPackingCount: 5,
                  onRoleChange: (_) {},
                  onUserUpdated: (_) {},
                  onNavigateToTab: (_, {subToolIndex}) {},
                  onLogout: () {},
                  onTriggerAiCall: () async {
                    called = true;
                  },
                ),
                child: const Text('Open Hub'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Hub'));
      await tester.pumpAndSettle();

      expect(find.text('Traveler Hub'), findsOneWidget);
      expect(find.byKey(const Key('profile_header_ai_call_button')), findsOneWidget);
      expect(find.byKey(const Key('profile_overview_ai_call_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('profile_header_ai_call_button')));
      await tester.pumpAndSettle();
      expect(called, true);
    });

    test('local voice call handles free-order Nagpur weather without Goa fallback or query pollution', () async {
      BackendApiService.configure('');
      final trip = TripSeedData.createInitialTrip();
      final user = AppUser.demoDefault();
      final session = await VoiceCallService.triggerHybridCall(
        user: user,
        trip: trip,
        callPurpose: 'WELCOME_ONBOARDING',
      );

      final ctx = AppAiContext(
        user: user,
        trip: trip,
        expenses: TripSeedData.initialExpenses(),
        packingItems: TripSeedData.initialPackingList(),
        bookings: TripSeedData.bookingsForTrip(trip),
        guides: TripSeedData.insiderGuides(),
      );

      final mockClient = MockClient((request) async {
        if (request.url.host == 'geocoding-api.open-meteo.com') {
          expect(request.url.queryParameters['name']?.toLowerCase(), 'nagpur');
          return http.Response(
            jsonEncode({
              'results': [
                {'name': 'Nagpur', 'country': 'India', 'latitude': 21.1463, 'longitude': 79.0849},
              ],
            }),
            200,
          );
        }
        if (request.url.host == 'api.open-meteo.com') {
          return http.Response(
            jsonEncode({
              'current': {
                'temperature_2m': 27.2,
                'apparent_temperature': 27.0,
                'relative_humidity_2m': 45,
                'wind_speed_10m': 8.0,
                'weather_code': 0,
              },
              'daily': {
                'temperature_2m_max': [30.0],
                'temperature_2m_min': [17.0],
                'precipitation_probability_max': [0],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final turn = await VoiceCallService.sendTurn(
        session: session,
        userMessage: "today's weather Nagpur",
        localContext: ctx,
        client: mockClient,
      );
      expect(turn.shouldHangup, false);
      expect(turn.reply, contains('Nagpur, India'));
      expect(turn.reply, isNot(contains('Genoa')));
      expect(turn.reply, isNot(contains('Voice call reply')));
    });

    test('CUSTOM call purpose greets for any question without weather alert lock and answers general questions', () async {
      BackendApiService.configure('');
      final trip = TripSeedData.createInitialTrip();
      final user = AppUser.demoDefault();
      final session = await VoiceCallService.triggerHybridCall(
        user: user,
        trip: trip,
        callPurpose: 'CUSTOM',
      );

      expect(session.transcript.first.text, isNot(contains('weather alert')));
      expect(session.transcript.first.text, contains('kisi bhi destination'));

      final ctx = AppAiContext(
        user: user,
        trip: trip,
        expenses: TripSeedData.initialExpenses(),
        packingItems: TripSeedData.initialPackingList(),
        bookings: TripSeedData.bookingsForTrip(trip),
        guides: TripSeedData.insiderGuides(),
      );

      final mockClient = MockClient((request) async {
        if (request.url.host == 'api.duckduckgo.com') {
          return http.Response(
            jsonEncode({
              'Heading': 'Thailand',
              'AbstractText': 'Thailand is a popular Southeast Asian destination famous for Bangkok, Phuket, and Chiang Mai.',
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final turn = await VoiceCallService.sendTurn(
        session: session,
        userMessage: 'Haan mujhe Thailand trip plan batao',
        localContext: ctx,
        client: mockClient,
      );
      expect(turn.shouldHangup, false);
      expect(turn.reply, contains('Thailand'));
    });
  });
}
