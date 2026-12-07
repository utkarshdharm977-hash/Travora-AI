import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/main.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/place_media_service.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
import 'package:tripcraft_ai/widgets/animated_hero_headline.dart';
import 'package:tripcraft_ai/widgets/animated_mountain_hero.dart';

void main() {
  group('SettlementEngine Minimum Cashflow Graph Tests', () {
    test('calculates minimal transfers for balanced split', () {
      final members = ['Utkarsh', 'Rohan', 'Aman', 'Priya'];
      final expenses = [
        TripExpense(
          id: 'e1',
          title: 'Stay',
          paidBy: 'Utkarsh',
          amount: 4000,
          splitAmong: members,
          category: 'Stay',
          timestampLabel: 'Now',
        ),
      ];

      final transfers = SettlementEngine.calculateMinTransfers(
        members: members,
        expenses: expenses,
      );

      expect(transfers.length, 3);
      final totalMoved = transfers.fold<double>(0, (sum, t) => sum + t.amount);
      expect(totalMoved, 3000);
      expect(transfers.every((t) => t.to == 'Utkarsh'), true);
    });

    test('parses natural language expense with exclusion accurately', () {
      final exp = SettlementEngine.parseNaturalExpense(
        input: 'Dinner 1800 paid by Rohan except Aman',
        members: ['Utkarsh', 'Rohan', 'Aman'],
      );

      expect(exp.paidBy, 'Rohan');
      expect(exp.amount, 1800);
      expect(exp.category, 'Food');
      expect(exp.splitAmong, ['Utkarsh', 'Rohan']);
    });

    test('generates valid UPI deep link format', () {
      const transfer = SettlementTransfer(from: 'Aman', to: 'Utkarsh', amount: 750);
      expect(transfer.upiDeepLink.contains('upi://pay?'), true);
      expect(transfer.upiDeepLink.contains('am=750'), true);
    });
  });

  group('TripSeedData Dynamic Planner & Weather Shield Tests', () {
    test('generates custom destination itinerary dynamically', () {
      final plan = TripSeedData.generatePresetTrip(
        destination: 'Ladakh, India',
        days: 3,
        budget: 28000,
        vibe: 'Adventure',
      );
      expect(plan.destination, 'Ladakh, India');
      expect(plan.activities.length, 6);
    });

    test('swaps outdoor activity to indoor alternative on weather disruption', () {
      final trip = TripSeedData.createInitialTrip();
      final outdoorDay2 = trip.activities.firstWhere((a) => a.day == 2 && a.isOutdoor);
      final swapped = TripSeedData.swapToIndoorAlternative(outdoorDay2);

      expect(swapped.isOutdoor, false);
      expect(swapped.isSwappedForWeather, true);
      expect(swapped.originalTitle, outdoorDay2.title);
    });

    test('adds mountain thermal gear for Manali packing list', () {
      final items = TripSeedData.packingForDestination('Manali, Himachal');
      expect(items.any((i) => i.name.contains('Thermal Fleece')), true);
    });

    test('parses arbitrary custom destinations from natural language prompts without forcing Goa', () {
      final shimla = TripSeedData.parseTripPrompt('Plan 4 days Shimla adventure under 18k');
      expect(shimla.destination, 'Shimla, Himachal');
      expect(shimla.days, 4);
      expect(shimla.budget, 18000);

      final custom = TripSeedData.parseTripPrompt('Plan 5 days Spiti Valley trip under 25000');
      expect(custom.destination.toLowerCase().contains('spiti valley'), true);
      expect(custom.days, 5);
      expect(custom.budget, 25000);
    });

    test('generates destination-matched expenses and airport codes for non-Goa trips', () {
      final plan = TripSeedData.generatePresetTrip(
        destination: 'Rishikesh, Uttarakhand',
        days: 3,
        budget: 14000,
        vibe: 'Spiritual & Peace',
      );
      expect(plan.airportCode, 'DED');
      expect(plan.activities.length, 6);
      final expenses = TripSeedData.expensesForDestination(plan.destination, plan.members);
      expect(expenses.any((e) => e.title.contains('Thalassa')), false);
    });

    test('provides full Ujjain & Manali curated activities, picnic spots, and real prices', () {
      final ujjain = TripSeedData.generatePresetTrip(
        destination: 'Ujjain',
        days: 4,
        budget: 12000,
        vibe: 'Spiritual & Peace',
      );
      expect(ujjain.destination, 'Ujjain, Madhya Pradesh');
      expect(ujjain.activities.length, 8);
      expect(ujjain.activities.any((a) => a.title.contains('Mahakaleshwar')), true);
      expect(ujjain.activities.any((a) => a.category == ActivityCategory.picnic), true);

      final manaliSpots = TripSeedData.recommendedSpotsForDestination('Manali, Himachal');
      expect(manaliSpots.any((a) => a.title.contains('Van Vihar') && a.category == ActivityCategory.picnic), true);
      expect(manaliSpots.any((a) => a.title.contains('Rohtang')), true);
    });
  });

  testWidgets('TripCraftApp renders editorial home screen', (WidgetTester tester) async {
    await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
    await tester.pump(const Duration(milliseconds: 1400));
    expect(find.byType(AnimatedMountainHero), findsOneWidget);
    expect(find.byType(AnimatedHeroHeadline), findsOneWidget);
    expect(find.text('Your Journey,'), findsOneWidget);
    expect(find.text('Intelligently'), findsOneWidget);
    expect(find.text('Planned.'), findsOneWidget);
    expect(find.text('Inspiring Destinations'), findsOneWidget);
    expect(find.text('Where do you want to go?'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Quick Actions'), findsOneWidget);
  });

  testWidgets('Profile circle opens user profile sheet and floating nav switches tabs', (WidgetTester tester) async {
    await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Itinerary'), findsOneWidget);
    expect(find.text('Bookings'), findsOneWidget);
    expect(find.text('Split'), findsOneWidget);
    expect(find.byKey(const Key('floating_ai_nav_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('profile_avatar_button')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Travora ID · utkarsh@okaxis'), findsOneWidget);
    expect(find.text('Active Access Role'), findsOneWidget);

    await tester.tapAt(const Offset(20, 20));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('floating_ai_nav_button')));
    await tester.pumpAndSettle();
    expect(find.text('Split, Insider & AI Hub'), findsOneWidget);
  });

  testWidgets('User can switch to any custom destination directly from Itinerary tab', (WidgetTester tester) async {
    await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Itinerary'));
    await tester.pumpAndSettle();

    expect(find.text('Your Itinerary'), findsOneWidget);
    expect(find.byKey(const Key('edit_destination_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit_destination_button')));
    await tester.pumpAndSettle();

    expect(find.text('Plan Any Destination'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('trip_planner_destination_input')), 'Spiti Valley');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('build_smart_itinerary_button')));
    await tester.pumpAndSettle();

    expect(find.text('Spiti Valley, Himachal'), findsOneWidget);
    expect(find.textContaining('Key Monastery'), findsOneWidget);
  });

  testWidgets('Add Activity opens curated spots & picnic picker with real prices', (WidgetTester tester) async {
    await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Itinerary'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manali'));
    await tester.pumpAndSettle();

    final addBtn = find.byKey(const Key('add_activity_button'));
    await tester.scrollUntilVisible(addBtn, 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();

    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    expect(find.text('Add Spots in Manali'), findsOneWidget);
    expect(find.text('Picnic Spots'), findsOneWidget);
    expect(find.textContaining('Gulaba Meadow'), findsOneWidget);
  });

  group('PlaceMediaService Real Photos & Videos Tests', () {
    test('cleans spot titles and parses real Wikimedia photos, videos & YouTube results', () async {
      expect(
        PlaceMediaService.cleanPlaceTitle('Kaliadeh Palace Shipra Island Picnic Spot'),
        'Kaliadeh Palace Shipra Island',
      );
      expect(
        PlaceMediaService.cleanPlaceTitle('Mahakaleshwar Jyotirlinga & Mahakal Lok'),
        'Mahakaleshwar Jyotirlinga',
      );

      final mockClient = MockClient((request) async {
        final host = request.url.host;
        if (host == 'commons.wikimedia.org' && request.url.queryParameters['gsrsearch']!.contains('filetype:bitmap')) {
          return http.Response(
            '{"query":{"pages":{"1":{"index":1,"title":"File:Mahakaleshwar Temple, Ujjain.jpg","imageinfo":[{"mime":"image/jpeg","thumburl":"https://example.org/thumb.jpg","url":"https://example.org/full.jpg"}]}}}}',
            200,
          );
        }
        if (host == 'commons.wikimedia.org' && request.url.queryParameters['gsrsearch']!.contains('filetype:video')) {
          return http.Response(
            '{"query":{"pages":{"2":{"index":1,"title":"File:Ram Ghat Ujjain.webm","imageinfo":[{"mime":"video/webm","url":"https://example.org/ramghat.webm"}]}}}}',
            200,
          );
        }
        if (host == 'en.wikipedia.org') {
          return http.Response(
            '{"query":{"pages":{"3":{"title":"Mahakaleshwar Jyotirlinga","extract":"Famous Jyotirlinga shrine in Ujjain.","fullurl":"https://en.wikipedia.org/wiki/Mahakaleshwar_Jyotirlinga"}}}}',
            200,
          );
        }
        if (host == 'www.youtube.com') {
          return http.Response(
            '<script>var ytInitialData = {"contents":{"videoRenderer":{"videoId":"abc12345678","title":{"runs":[{"text":"Mahakaleshwar Ujjain Darshan Guide"}]},"ownerText":{"runs":[{"text":"Travel India"}]},"lengthText":{"simpleText":"08:15"}}}};</script>',
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final bundle = await PlaceMediaService.fetchRealPlaceMedia(
        activityTitle: 'Mahakaleshwar Jyotirlinga & Mahakal Lok',
        location: 'Mahakal Corridor',
        destination: 'Ujjain, Madhya Pradesh',
        client: mockClient,
      );

      expect(bundle.photos.length, 1);
      expect(bundle.photos.first.thumbUrl, 'https://example.org/thumb.jpg');
      expect(bundle.videos.length, 2);
      expect(bundle.videos.any((v) => v.sourceLabel == 'YouTube' && v.videoUrl.contains('abc12345678')), true);
      expect(bundle.videos.any((v) => v.isDirectPlayable && v.videoUrl.endsWith('.webm')), true);
      expect(bundle.wikiSummary, 'Famous Jyotirlinga shrine in Ujjain.');
    });
  });

  testWidgets('Itinerary cards display compact Review button opening real media sheet', (WidgetTester tester) async {
    await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Itinerary'));
    await tester.pumpAndSettle();

    expect(find.text('Review · Photos & Video'), findsWidgets);
    await tester.tap(find.text('Review · Photos & Video').first);
    await tester.pumpAndSettle();

    expect(find.text('Original Photos'), findsOneWidget);
    expect(find.text('Real Videos & Vlogs'), findsOneWidget);
    expect(find.text('Maps Reviews'), findsOneWidget);
    expect(find.text('All Real Videos'), findsOneWidget);
  });

  group('Auth & Dynamic User WhatsApp n8n Integration Tests', () {
    test('normalizes Indian mobile numbers cleanly for Meta WhatsApp API', () {
      expect(AppUser.normalizePhone('8087412366'), '918087412366');
      expect(AppUser.normalizePhone('+91 98765-43210'), '919876543210');
      expect(AppUser.normalizePhone('09876543210'), '919876543210');
      expect(AppUser.isValidWhatsAppPhone('9876543210'), true);
      expect(AppUser.isValidWhatsAppPhone('12345'), false);
    });

    testWidgets('User registers with their own mobile number and Search Goa sends n8n event to that exact number', (WidgetTester tester) async {
      final capturedPayloads = <Map<String, dynamic>>[];
      final mockClient = MockClient((request) async {
        capturedPayloads.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'status': 'processed',
            'whatsapp_sent': true,
            'whatsapp_preview': 'Goa Instant Brief sent!',
          }),
          200,
        );
      });

      await tester.pumpWidget(TripCraftApp(httpClient: mockClient));
      await tester.pumpAndSettle();

      // Should launch on Login / Register screen
      expect(find.text('Register & Start Planning'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('auth_name_input')), 'Rohan');
      await tester.enterText(find.byKey(const Key('auth_phone_input')), '9876543210');
      await tester.enterText(find.byKey(const Key('auth_password_input')), '1234');

      await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
      await tester.tap(find.byKey(const Key('auth_submit_button')));
      await tester.pump(const Duration(milliseconds: 600));

      // Now on HomeShell with Rohan's profile
      expect(find.text('Your Journey,'), findsOneWidget);

      // Search / open planner for Goa and build plan
      await tester.tap(find.text('Itinerary'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_destination_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('trip_planner_destination_input')), 'Goa');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('build_smart_itinerary_button')));
      await tester.pumpAndSettle();

      expect(capturedPayloads.isNotEmpty, true);
      expect(capturedPayloads.last['event_type'], 'DESTINATION_SEARCH');
      expect(capturedPayloads.last['destination'], 'Goa, India');
      expect(capturedPayloads.last['whatsapp_phone'], '919876543210');
      expect(capturedPayloads.last['user_name'], 'Rohan');

      // Send a query from n8n Query & Error Desk
      await tester.tap(find.byKey(const Key('floating_ai_nav_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('n8n_query_input')));
      await tester.enterText(find.byKey(const Key('n8n_query_input')), 'Goa scam alert');
      await tester.ensureVisible(find.byKey(const Key('n8n_send_query_button')));
      await tester.tap(find.byKey(const Key('n8n_send_query_button')));
      await tester.pumpAndSettle();

      expect(capturedPayloads.last['event_type'], 'USER_QUERY');
      expect(capturedPayloads.last['query'], 'Goa scam alert');
      expect(capturedPayloads.last['whatsapp_phone'], '919876543210');
      expect(find.text('Goa Instant Brief sent!'), findsOneWidget);

      // Switch user / logout returns to AuthScreen
      await tester.tap(find.text('Home'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const Key('profile_avatar_button')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('WhatsApp: +91 98765 43210'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('logout_switch_user_button')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('logout_switch_user_button')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Register & Start Planning'), findsOneWidget);
    });
  });
}
