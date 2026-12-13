import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/main.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/ai_assistant_service.dart';
import 'package:tripcraft_ai/widgets/ai_brand_icon.dart';

AppAiContext _sampleContext() {
  final trip = TripSeedData.createInitialTrip();
  return AppAiContext(
    user: AppUser.demoDefault(),
    trip: trip,
    expenses: TripSeedData.initialExpenses(),
    packingItems: TripSeedData.initialPackingList(),
    bookings: TripSeedData.bookingsForTrip(trip),
    guides: TripSeedData.insiderGuides(),
  );
}

void main() {
  group('AiAssistantService App + World Q&A Tests', () {
    test('answers live app questions accurately (split, bookings, storm shield, app guide)', () async {
      final ctx = _sampleContext();

      final splitAns = await AiAssistantService.ask(
        query: 'Split me kisne kisko paise dene hain?',
        context: ctx,
      );
      expect(splitAns.sourceLabel, 'Live App Data');
      expect(splitAns.text, contains('Min-Cashflow Settlement'));
      expect(splitAns.text, contains('Total Budget'));

      final bookingAns = await AiAssistantService.ask(
        query: 'Mere bookings aur PNR dikhao',
        context: ctx,
      );
      expect(bookingAns.sourceLabel, 'Live App Data');
      expect(bookingAns.text, contains('Trip Wallet & Bookings'));

      final stormAns = await AiAssistantService.ask(
        query: 'How does Storm Shield work?',
        context: ctx,
      );
      expect(stormAns.sourceLabel, 'Live App Data');
      expect(stormAns.text, contains('Storm Shield'));

      final guideAns = await AiAssistantService.ask(
        query: 'How to use this app?',
        context: ctx,
      );
      expect(guideAns.sourceLabel, 'App Guide');
      expect(guideAns.text, contains('Travora AI'));
    });

    test('solves math, percentages and unit conversions locally', () async {
      final ctx = _sampleContext();

      final mathAns = await AiAssistantService.ask(query: '25 * 48 + 120', context: ctx);
      expect(mathAns.text, contains('1320'));
      expect(mathAns.sourceLabel, 'Math Solver');

      final pctAns = await AiAssistantService.ask(query: '15% of 2400', context: ctx);
      expect(pctAns.text, contains('360'));

      final unitAns = await AiAssistantService.ask(query: '10 km in miles', context: ctx);
      expect(unitAns.text, contains('6.2137'));
      expect(unitAns.sourceLabel, 'Unit Converter');
    });

    test('answers outside general-knowledge and weather questions via live APIs without hijacking', () async {
      final ctx = _sampleContext();
      final mockClient = MockClient((request) async {
        final host = request.url.host;
        if (host == 'geocoding-api.open-meteo.com') {
          return http.Response(
            jsonEncode({
              'results': [
                {'name': 'Tokyo', 'country': 'Japan', 'latitude': 35.6762, 'longitude': 139.6503},
              ],
            }),
            200,
          );
        }
        if (host == 'api.open-meteo.com') {
          return http.Response(
            jsonEncode({
              'current': {
                'temperature_2m': 21.5,
                'apparent_temperature': 21.0,
                'relative_humidity_2m': 54,
                'wind_speed_10m': 11.2,
                'weather_code': 1,
              },
              'daily': {
                'temperature_2m_max': [24.0],
                'temperature_2m_min': [15.0],
                'precipitation_probability_max': [10],
              },
            }),
            200,
          );
        }
        if (host == 'en.wikipedia.org' && request.url.path.contains('/w/api.php')) {
          return http.Response(
            jsonEncode({
              'query': {
                'search': [
                  {'title': 'Quantum computing', 'snippet': 'Quantum computing uses qubits.'},
                ],
              },
            }),
            200,
          );
        }
        if (host == 'en.wikipedia.org' && request.url.path.contains('/page/summary/')) {
          return http.Response(
            jsonEncode({
              'title': 'Quantum computing',
              'description': 'Computing paradigm using quantum mechanics',
              'extract': 'A quantum computer exploits quantum phenomena such as superposition and entanglement.',
            }),
            200,
          );
        }
        if (host == 'api.duckduckgo.com') {
          return http.Response(jsonEncode({'AbstractText': '', 'Answer': ''}), 200);
        }
        return http.Response('{}', 200);
      });

      final weatherAns = await AiAssistantService.ask(
        query: 'Weather in Tokyo',
        context: ctx,
        client: mockClient,
      );
      expect(weatherAns.sourceLabel, 'Open-Meteo Live');
      expect(weatherAns.text, contains('Tokyo, Japan'));
      expect(weatherAns.text, contains('21.5°C'));

      final wikiAns = await AiAssistantService.ask(
        query: 'What is Quantum Computing?',
        context: ctx,
        client: mockClient,
      );
      expect(wikiAns.sourceLabel, 'Wikipedia · Live');
      expect(wikiAns.text, contains('superposition'));

      // Ensure "how to split a string in python" is NOT hijacked by Split & UPI app tab
      final pythonAns = await AiAssistantService.ask(
        query: 'how to split a string in python',
        context: ctx,
        client: mockClient,
      );
      expect(pythonAns.sourceLabel, isNot('Live App Data'));
    });

    test('detects AQ. Gemini key in auto mode and answers both app & general questions via Gemini', () async {
      final ctx = _sampleContext();
      String? capturedSystemPrompt;
      String? capturedHeaderKey;

      AiAssistantService.configureLlm(
        provider: 'auto',
        apiKey: 'AQ.Ab8TestFakeGeminiKey123',
      );
      addTearDown(() => AiAssistantService.configureLlm(provider: 'auto', apiKey: ''));

      expect(AiAssistantService.hasLlmKey, true);
      expect(AiAssistantService.activeEngineBadge, 'Gemini + App AI');

      final mockClient = MockClient((request) async {
        capturedHeaderKey = request.headers['x-goog-api-key'];
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final sysInst = body['systemInstruction'] as Map<String, dynamic>?;
        final sysParts = sysInst?['parts'] as List?;
        capturedSystemPrompt = (sysParts != null && sysParts.isNotEmpty)
            ? (sysParts[0] as Map<String, dynamic>)['text']?.toString()
            : null;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Gemini live answer with full app context!'}
                  ],
                },
              }
            ],
          }),
          200,
        );
      });

      final ans = await AiAssistantService.ask(
        query: 'Compare my Goa trip budget with Shimla',
        context: ctx,
        client: mockClient,
      );
      expect(ans.sourceLabel, 'Gemini AI');
      expect(ans.text, 'Gemini live answer with full app context!');
      expect(capturedHeaderKey, 'AQ.Ab8TestFakeGeminiKey123');
      expect(capturedSystemPrompt, contains('Active Trip: Goa, India'));
    });

    test('extracts city in free-order weather queries and avoids Goa->Genoa mismatch', () async {
      final ctx = _sampleContext();
      final queriedCities = <String>[];

      final mockClient = MockClient((request) async {
        if (request.url.host == 'geocoding-api.open-meteo.com') {
          final name = request.url.queryParameters['name'] ?? '';
          queriedCities.add(name);
          if (name.toLowerCase() == 'nagpur') {
            return http.Response(
              jsonEncode({
                'results': [
                  {'name': 'Nagpur', 'country': 'India', 'latitude': 21.1463, 'longitude': 79.0849},
                ],
              }),
              200,
            );
          }
          // Even if geocoding mistakenly returns Genoa first for Goa, knownCoords handles Goa!
          return http.Response(
            jsonEncode({
              'results': [
                {'name': 'Genoa', 'country': 'Italy', 'latitude': 44.4048, 'longitude': 8.9444},
              ],
            }),
            200,
          );
        }
        if (request.url.host == 'api.open-meteo.com') {
          final lat = double.tryParse(request.url.queryParameters['latitude'] ?? '') ?? 0;
          final isNagpur = (lat - 21.1463).abs() < 0.2;
          return http.Response(
            jsonEncode({
              'current': {
                'temperature_2m': isNagpur ? 28.4 : 30.1,
                'apparent_temperature': isNagpur ? 27.9 : 31.0,
                'relative_humidity_2m': 48,
                'wind_speed_10m': 9.0,
                'weather_code': 0,
              },
              'daily': {
                'temperature_2m_max': [31.0],
                'temperature_2m_min': [18.0],
                'precipitation_probability_max': [5],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final nagpur1 = await AiAssistantService.ask(
        query: "today's weather Nagpur",
        context: ctx,
        client: mockClient,
      );
      expect(nagpur1.text, contains('Nagpur, India'));
      expect(nagpur1.text, contains('28.4°C'));

      final nagpur2 = await AiAssistantService.ask(
        query: 'today nagpur weather',
        context: ctx,
        client: mockClient,
      );
      expect(nagpur2.text, contains('Nagpur, India'));
      expect(nagpur2.text, contains('28.4°C'));
      expect(queriedCities.every((c) => c.toLowerCase() == 'nagpur'), true);

      // Generic weather query with no city uses active trip Goa (NOT Genoa, Italy)
      final goaWeather = await AiAssistantService.ask(
        query: "yes today's weather",
        context: ctx,
        client: mockClient,
      );
      expect(goaWeather.text, contains('Goa, India'));
      expect(goaWeather.text, isNot(contains('Genoa')));

      // Offline / failing weather API gives clear weather fallback rather than Wikipedia miss
      final failingClient = MockClient((_) async => http.Response('err', 500));
      final offlineNagpur = await AiAssistantService.ask(
        query: 'today nagpur weather',
        context: ctx,
        client: failingClient,
      );
      expect(offlineNagpur.sourceLabel, 'Weather Fallback');
      expect(offlineNagpur.text, contains('Nagpur'));
      expect(offlineNagpur.text, isNot(contains('Quantum computing')));
    });
  });

  testWidgets('AI floating button opens Travora Universal AI chat and answers both app & general questions',
      (WidgetTester tester) async {
    final mockClient = MockClient((request) async {
      return http.Response(jsonEncode({'whatsapp_sent': false, 'fallback_reply_preview': 'OK'}), 200);
    });

    await tester.pumpWidget(
      TripCraftApp(
        initialUser: AppUser.demoDefault(),
        httpClient: mockClient,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('floating_ai_nav_button')));
    await tester.pumpAndSettle();

    expect(find.text('Travora Universal AI'), findsOneWidget);
    // Ensure old n8n/MCP boxes are NOT below the chatbot screen
    expect(find.text('Live n8n & Backend Bridge'), findsNothing);
    expect(find.text('Live MCP Server Console'), findsNothing);

    await tester.enterText(find.byKey(const Key('ai_chat_input')), '25 * 48 + 120');
    await tester.tap(find.byKey(const Key('ai_chat_send_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1320'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('ai_chat_input')), 'Mera trip & budget?');
    await tester.tap(find.byKey(const Key('ai_chat_send_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Live Split & Budget'), findsOneWidget);

    // Top-right AI Call button in AI Travel Studio opens AI Voice Call dialog
    final aiCallBtn = find.byKey(const Key('ai_tab_voice_call_button'));
    expect(aiCallBtn, findsOneWidget);
    await tester.tap(aiCallBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Travora AI Calling...'), findsOneWidget);
  });

  testWidgets('FlipkartStyleAiOrb rotates smoothly when animate is enabled', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: FlipkartStyleAiOrb(size: 58, animate: true),
          ),
        ),
      ),
    );
    expect(find.byType(FlipkartStyleAiIcon), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(FlipkartStyleAiIcon), findsOneWidget);
  });
}
