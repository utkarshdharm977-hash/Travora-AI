import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tripcraft_ai/data/trip_seed_data.dart';
import 'package:tripcraft_ai/main.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';
import 'package:tripcraft_ai/services/group_trip_sync_service.dart';
import 'package:tripcraft_ai/services/live_weather_service.dart';
import 'package:tripcraft_ai/services/n8n_service.dart';
import 'package:tripcraft_ai/services/place_media_service.dart';
import 'package:tripcraft_ai/services/scam_rag_engine.dart';
import 'package:tripcraft_ai/services/settlement_engine.dart';
import 'package:tripcraft_ai/services/ticket_parser_service.dart';
import 'package:tripcraft_ai/services/trip_alarm_service.dart';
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

    test('assigns distinct famous landmark cover images per destination', () {
      final covers = [
        TripSeedData.imageForDestination('Ujjain, Madhya Pradesh'),
        TripSeedData.imageForDestination('Jaipur, Rajasthan'),
        TripSeedData.imageForDestination('Kerala, India'),
        TripSeedData.imageForDestination('Ladakh, India'),
        TripSeedData.imageForDestination('Udaipur, Rajasthan'),
        TripSeedData.imageForDestination('Rishikesh, Uttarakhand'),
        TripSeedData.imageForDestination('Manali, Himachal'),
        TripSeedData.imageForDestination('Goa, India'),
      ];
      expect(covers.toSet().length, covers.length);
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
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Live Trip Pulse'), findsOneWidget);
    expect(find.text('Weather Shield ON'), findsOneWidget);
    expect(find.text('Safe SOS'), findsOneWidget);
    expect(find.text('Scam Guide'), findsOneWidget);
    expect(find.text("Today's Plan"), findsOneWidget);
  });

  testWidgets('Profile circle opens user profile sheet and floating nav switches tabs', (WidgetTester tester) async {
    await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Itinerary'), findsOneWidget);
    expect(find.text('Bookings'), findsOneWidget);
    expect(find.text('Split'), findsOneWidget);
    expect(find.byKey(const Key('floating_ai_nav_button')), findsOneWidget);

    expect(find.byIcon(Icons.menu_rounded), findsNothing);

    await tester.tap(find.byKey(const Key('profile_avatar_button')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Travora ID · utkarsh@okaxis'), findsOneWidget);
    expect(find.text('Active Access Role'), findsNothing);

    await tester.tapAt(const Offset(20, 20));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('floating_ai_nav_button')));
    await tester.pumpAndSettle();
    expect(find.text('Travora Universal AI'), findsOneWidget);

    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
    expect(find.text('Split & Scam Shield'), findsOneWidget);
    expect(find.text('Split & UPI'), findsOneWidget);
    expect(find.text('Scam RAG'), findsOneWidget);
    expect(find.text('AI Chat'), findsNothing);
    expect(find.text('n8n & MCP'), findsNothing);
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

    test('fetches spot-specific Commons photo instead of repeating generic city photo', () async {
      final queries = PlaceMediaService.buildThumbnailQueries(
        'Ram Ghat Shipra Aarti',
        cityHint: 'Ujjain, Madhya Pradesh',
      );
      expect(queries.first, 'Ram Ghat Ujjain');
      expect(queries.any((q) => q == 'Shipra River Ujjain'), true);

      final mockClient = MockClient((request) async {
        if (request.url.host == 'commons.wikimedia.org') {
          final gsr = request.url.queryParameters['gsrsearch'] ?? '';
          if (gsr.contains('Ram Ghat Ujjain')) {
            return http.Response(
              '{"query":{"pages":{"1":{"index":1,"title":"File:Ram Ghat, Ujjain 01.jpg","imageinfo":[{"mime":"image/jpeg","thumburl":"https://example.org/ramghat.jpg","url":"https://example.org/ramghat_full.jpg"}]}}}}',
              200,
            );
          }
        }
        return http.Response('{}', 200);
      });

      final thumb = await PlaceMediaService.fetchBestThumbnailUrl(
        'Ram Ghat Shipra Aarti',
        cityHint: 'Ujjain, Madhya Pradesh',
        client: mockClient,
      );
      expect(thumb, 'https://example.org/ramghat.jpg');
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
      await tester.pump(const Duration(milliseconds: 1200));

      // Should launch on Login / Register screen
      expect(find.text('Register & Start Planning'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('auth_name_input')), 'Rohan');
      await tester.enterText(find.byKey(const Key('auth_phone_input')), '9876543210');
      await tester.enterText(find.byKey(const Key('auth_email_input')), 'rohan@travora.ai');
      await tester.enterText(find.byKey(const Key('auth_password_input')), '1234');

      await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
      await tester.tap(find.byKey(const Key('auth_submit_button')));
      await tester.pump(const Duration(milliseconds: 600));

      // Verify Email OTP dialog appears & complete OTP check
      expect(find.text('Verify Email OTP'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('auth_otp_input')), '482910');
      await tester.tap(find.byKey(const Key('auth_otp_verify_button')));
      await tester.pump(const Duration(milliseconds: 600));

      // Now on HomeShell with Rohan's profile
      expect(find.text('Your Journey,'), findsOneWidget);

      // Ask a hotel/radius question directly in Home Search Bar
      await tester.enterText(find.byKey(const Key('home_search_input')), 'any hotel near Ujjain');
      await tester.tap(find.byKey(const Key('home_search_submit')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('TripCraft n8n Answer'), findsOneWidget);
      expect(capturedPayloads.last['event_type'], 'USER_QUERY');
      expect(capturedPayloads.last['query'], 'any hotel near Ujjain');
      expect(capturedPayloads.last['whatsapp_phone'], '919876543210');
      await tester.ensureVisible(find.text('Done'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Done'));
      await tester.pump(const Duration(milliseconds: 500));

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

      // Verify floating AI button opens Travora Universal AI cleanly (without n8n & MCP hub pill)
      await tester.tap(find.byKey(const Key('floating_ai_nav_button')));
      await tester.pumpAndSettle();
      expect(find.text('Travora Universal AI'), findsOneWidget);
      expect(find.text('n8n & MCP'), findsNothing);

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

  group('Real-Base Ticket Scanner, PNR Vault & Live Weather Tests', () {
    test('generates destination-matched stays & permits without fake pre-filled boarding passes', () {
      final goaTrip = TripSeedData.createInitialTrip();
      final goaBookings = TripSeedData.bookingsForTrip(goaTrip);
      expect(goaBookings.any((b) => b.type.isTransit), false);
      expect(goaBookings.any((b) => b.type == BookingType.stay), true);

      final ujjainTrip = TripSeedData.generatePresetTrip(
        destination: 'Ujjain',
        days: 3,
        budget: 12000,
        vibe: 'Spiritual & Peace',
      );
      final ujjainBookings = TripSeedData.bookingsForTrip(ujjainTrip);
      expect(ujjainBookings.any((b) => b.title.contains('Mahakaleshwar')), true);
    });

    test('TicketParserService decodes IATA BCBP boarding pass, IRCTC QR & Bus JSON QR', () {
      const bcbp = 'M1SHARMA/UTKARSH       E6E8K9PNAGIDR6E 0422 342Y014A0012 100';
      final flight = TicketParserService.parseRawTicketPayload(bcbp);
      expect(flight, isNotNull);
      expect(flight!.type, BookingType.flight);
      expect(flight.passengerName, 'Utkarsh Sharma');
      expect(flight.pnrOrRef, '6E8K9P');
      expect(flight.originCode, 'NAG');
      expect(flight.destCode, 'IDR');
      expect(flight.title, 'IndiGo 6E-422');
      expect(flight.seatOrRoom, contains('14A'));
      expect(flight.rawQrData, bcbp);

      const irctcQr =
          'PNR No:4528819204, Train No:20912, Train Name:VANDE BHARAT EXP, Date Of Journey:12-12-2026, From:BPL, To:UJN, Class:CC, Status:CNF/C4/21';
      final train = TicketParserService.parseRawTicketPayload(irctcQr);
      expect(train, isNotNull);
      expect(train!.type, BookingType.train);
      expect(train.pnrOrRef, '4528819204');
      expect(train.originCode, 'BPL');
      expect(train.destCode, 'UJN');
      expect(train.title, contains('20912'));
      expect(train.seatOrRoom, contains('CNF/C4/21'));

      const busQr =
          '{"type":"bus","operator":"Zingbus","pnr":"ZB774920","from":"Delhi","to":"Manali","seat":"9A","fare":"1350"}';
      final bus = TicketParserService.parseRawTicketPayload(busQr);
      expect(bus, isNotNull);
      expect(bus!.type, BookingType.bus);
      expect(bus.provider, 'Zingbus');
      expect(bus.pnrOrRef, 'ZB774920');
      expect(bus.priceInr, 1350);

      // Official IRCTC PDF QR with dot before colon (PNR No.:) and an old 2024 date
      const oldIrctcQr =
          'Transaction ID:1000049281726,PNR No.:2634518902,Train No.:12951,Train Name:MUMBAI RAJDHANI,Date of Journey:15-03-2024,From:MMCT,To:NDLS,Scheduled Departure:17:00,Class:3A,Status:CNF/B2/45';
      final oldTrain = TicketParserService.parseRawTicketPayload(
        oldIrctcQr,
        referenceNow: DateTime(2026, 12, 10),
      );
      expect(oldTrain, isNotNull);
      expect(oldTrain!.pnrOrRef, '2634518902');
      expect(oldTrain.originCode, 'MMCT');
      expect(oldTrain.destCode, 'NDLS');
      expect(oldTrain.isExpired, true);
      expect(oldTrain.status, 'Expired');
      expect(oldTrain.expiryLabel, contains('15 Mar 2024'));

      // URL QR & Opaque QR always decode cleanly instead of returning null
      final urlTicket = TicketParserService.parseRawTicketPayload(
        'https://m.redbus.in/t/RB928172?doj=10-01-2024',
        referenceNow: DateTime(2026, 12, 10),
      );
      expect(urlTicket, isNotNull);
      expect(urlTicket!.type, BookingType.bus);
      expect(urlTicket.pnrOrRef, 'RB928172');
      expect(urlTicket.isExpired, true);

      final opaqueTicket = TicketParserService.parseRawTicketPayload('UTS9981726354MMCT');
      expect(opaqueTicket, isNotNull);

      // Flight BCBP without 'E' indicator and unassigned seat '0000'
      const bcbpNoE = 'M1SHARMA/UTKARSH      K8P4M2 NAGGOI6E 0422 342Y00000012 100';
      final fltNoE = TicketParserService.parseRawTicketPayload(bcbpNoE);
      expect(fltNoE, isNotNull);
      expect(fltNoE!.type, BookingType.flight);
      expect(fltNoE.pnrOrRef, 'K8P4M2');
      expect(fltNoE.originCode, 'NAG');
      expect(fltNoE.destCode, 'GOI');

      // Flight E-Ticket PDF QR text with (NAG) -> (GOI) and NON-STOP false positive guard
      const flightPdfText =
          'PNR: K8P4M2\nFlight: 6E-422 (NON-STOP)\nFrom: Nagpur (NAG)\nTo: Goa (GOI)\nDate: 15-03-2024\nDep: 08:40 AM\nSeats: 14A, 14B\nPassenger: Utkarsh Sharma';
      final fltPdf = TicketParserService.parseRawTicketPayload(
        flightPdfText,
        referenceNow: DateTime(2026, 12, 10),
      );
      expect(fltPdf, isNotNull);
      expect(fltPdf!.type, BookingType.flight);
      expect(fltPdf.originCode, 'NAG');
      expect(fltPdf.destCode, 'GOI');
      expect(fltPdf.pnrOrRef, 'K8P4M2');
      expect(fltPdf.seatOrRoom, contains('14A, 14B'));
      expect(fltPdf.isExpired, true);

      // Multi-line RedBus / VRL Bus Ticket QR
      const redbusText =
          'Ticket No: TU4R892104\nService: VRL Travels\nFrom: Pune\nTo: Goa\nDOJ: 15-03-2024\nDep: 10:30 PM\nSeats: U4, U5\nFare: Rs. 1450';
      final redbus = TicketParserService.parseRawTicketPayload(
        redbusText,
        referenceNow: DateTime(2026, 12, 10),
      );
      expect(redbus, isNotNull);
      expect(redbus!.type, BookingType.bus);
      expect(redbus.pnrOrRef, 'TU4R892104');
      expect(redbus.provider, 'VRL Travels');
      expect(redbus.originCode, 'PNQ');
      expect(redbus.destCode, 'GOI');
      expect(redbus.seatOrRoom, contains('U4, U5'));
      expect(redbus.priceInr, 1450);
      expect(redbus.isExpired, true);

      // Pipe-delimited Bus QR
      const pipeBus = 'RB992817|Pune|Mumbai|12-12-2026|07:30 AM|L4|MSRTC Shivneri';
      final pBus = TicketParserService.parseRawTicketPayload(pipeBus);
      expect(pBus, isNotNull);
      expect(pBus!.type, BookingType.bus);
      expect(pBus.originCode, 'PNQ');
      expect(pBus.destCode, 'BOM');
      expect(pBus.pnrOrRef, 'RB992817');
    });

    test('TicketParserService.lookupTicketByNumber handles live backend response', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/tickets/lookup');
        return http.Response(
          jsonEncode({
            'found': true,
            'api_configured': true,
            'ticket': {
              'title': 'IndiGo 6E-422',
              'provider': 'IndiGo',
              'pnr': '6E422',
              'status': 'ACTIVE',
              'date_label': '2026-12-08',
              'departure_time': '08:40',
              'arrival_time': '10:35',
              'origin_code': 'NAG',
              'origin_city': 'Nagpur Airport',
              'dest_code': 'GOI',
              'dest_city': 'Goa Dabolim',
              'seat_or_coach': 'Check-in / Gate',
              'gate_or_terminal': 'T1 · Gate A12',
              'source': 'AviationStack Live API',
            },
          }),
          200,
        );
      });

      final res = await TicketParserService.lookupTicketByNumber(
        type: BookingType.flight,
        numberOrPnr: '6E-422',
        backendBaseUrl: 'http://localhost:8000',
        client: mockClient,
      );
      expect(res.liveFetched, true);
      expect(res.booking, isNotNull);
      expect(res.booking!.originCode, 'NAG');
      expect(res.booking!.destCode, 'GOI');
    });

    test('LiveWeatherService parses real Open-Meteo forecast JSON cleanly', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.host, 'api.open-meteo.com');
        return http.Response(
          jsonEncode({
            'current': {
              'temperature_2m': 28.4,
              'relative_humidity_2m': 64,
              'apparent_temperature': 30.1,
              'weather_code': 1,
              'wind_speed_10m': 12.2,
            },
            'daily': {
              'time': ['2026-12-08', '2026-12-09', '2026-12-10'],
              'weather_code': [1, 61, 0],
              'temperature_2m_max': [31.0, 27.2, 30.5],
              'temperature_2m_min': [22.1, 21.0, 21.8],
              'precipitation_probability_max': [10, 80, 5],
            },
          }),
          200,
        );
      });

      final report = await LiveWeatherService.fetchLiveWeather(
        'Goa, India',
        client: mockClient,
        forceRefresh: true,
      );
      expect(report, isNotNull);
      expect(report!.temperatureC, 28);
      expect(report.humidityPct, 64);
      expect(report.conditionLabel, 'Partly Cloudy');
      expect(report.daily.length, 3);
      expect(report.daily[1].isStormy, true);
    });

    testWidgets('Bookings tab starts with Ticket Vault importer (no fake boarding pass) and displays real scanned ticket', (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'api.open-meteo.com') {
          return http.Response(
            jsonEncode({
              'current': {
                'temperature_2m': 30.0,
                'relative_humidity_2m': 60,
                'apparent_temperature': 31.0,
                'weather_code': 0,
                'wind_speed_10m': 11.0,
              },
              'daily': {
                'time': ['2026-12-08', '2026-12-09'],
                'weather_code': [0, 1],
                'temperature_2m_max': [32.0, 31.0],
                'temperature_2m_min': [23.0, 22.0],
                'precipitation_probability_max': [5, 10],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      await tester.pumpWidget(
        TripCraftApp(
          initialUser: AppUser.demoDefault(),
          httpClient: mockClient,
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Bookings'));
      await tester.pumpAndSettle();

      expect(find.text('Bookings & Wallet'), findsOneWidget);
      expect(find.text('Import Your Real Ticket'), findsOneWidget);
      expect(find.text('BOARDING PASS · INDIGO'), findsNothing);
      expect(find.text('Anjuna Palms Boutique Villa'), findsOneWidget);

      // User pastes/enters an OLD IRCTC QR/SMS payload directly in the vault box
      await tester.enterText(
        find.byKey(const Key('ticket_number_input')),
        'PNR No.:4528819204, Train No.:20912, Train Name:VANDE BHARAT EXP, Date of Journey:15-03-2024, From:BPL, To:UJN, Class:CC, Status:CNF/C4/21',
      );
      await tester.tap(find.byKey(const Key('load_ticket_button')));
      await tester.pumpAndSettle();

      expect(find.text('RAIL E-TICKET · IRCTC'), findsOneWidget);
      expect(find.text('4528819204'), findsOneWidget);
      expect(find.text('EXPIRED'), findsOneWidget);
      expect(find.textContaining('15 Mar 2024'), findsWidgets);
      expect(find.text('Ticket goes to Ujjain · Tap to sync trip & weather'), findsOneWidget);
    });
  });

  group('Upgraded Split, Scam RAG & Executable MCP Hub Tests', () {
    test('SettlementEngine parses comma currency, custom shares & settlement clearing', () {
      final exp = SettlementEngine.parseNaturalExpense(
        input: 'Rohan paid ₹1,800 for dinner split between Utkarsh and Aman',
        members: ['Utkarsh', 'Rohan', 'Aman', 'Priya'],
      );
      expect(exp.paidBy, 'Rohan');
      expect(exp.amount, 1800);
      expect(exp.category, 'Food');
      expect(exp.splitAmong, ['Utkarsh', 'Aman']);

      final members = ['Utkarsh', 'Aman'];
      final customExp = TripExpense(
        id: 'c1',
        title: 'Stay',
        paidBy: 'Utkarsh',
        amount: 3000,
        splitAmong: members,
        category: 'Stay',
        timestampLabel: 'Now',
        customShares: const {'Utkarsh': 1000, 'Aman': 2000},
      );
      final transfers = SettlementEngine.calculateMinTransfers(
        members: members,
        expenses: [customExp],
      );
      expect(transfers.length, 1);
      expect(transfers.first.from, 'Aman');
      expect(transfers.first.to, 'Utkarsh');
      expect(transfers.first.amount, 2000);

      final settled = SettlementEngine.createSettlementExpense(transfers.first);
      final afterSettle = SettlementEngine.calculateMinTransfers(
        members: members,
        expenses: [customExp, settled],
      );
      expect(afterSettle, isEmpty);
    });

    test('N8nWebhookService handles broken WhatsApp tunnel gracefully & pings backend health', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/health') {
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'database': 'sqlite-local',
              'rag_guides': 12,
              'mcp_tools': ['get_trip_itinerary', 'add_trip_expense'],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'status': 'whatsapp_api_error_handled',
            'whatsapp_sent': false,
            'whatsapp_error': {
              'code': 'ENOTFOUND',
              'hostname': 'dead-tunnel.trycloudflare.com',
            },
            'fallback_reply_preview': 'Goa scam alert: verify scooter video first.',
          }),
          200,
        );
      });

      final n8nRes = await N8nWebhookService.sendTripEvent(
        webhookUrl: 'https://example.com/webhook/tripcraft-event',
        payload: {
          'event_type': 'USER_QUERY',
          'destination': 'Goa, India',
          'query': 'Goa scam',
        },
        client: mockClient,
      );
      expect(n8nRes.success, true);
      expect(n8nRes.whatsappSent, false);
      expect(n8nRes.whatsappErrorReason, contains('ENOTFOUND'));
      expect(n8nRes.whatsappPreview, contains('Goa scam alert'));

      final health = await N8nWebhookService.pingBackendHealth(
        'https://my-railway.up.railway.app',
        client: mockClient,
      );
      expect(health.reachable, true);
      expect(health.ragGuidesCount, 12);
      expect(health.mcpTools.length, 2);
    });

    testWidgets('Split UPI QR sheet marks debt settled & Advanced Scam RAG scans threats, overcharge & grounded KB', (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({'whatsapp_sent': false, 'fallback_reply_preview': 'OK'}),
          200,
        );
      });

      await tester.pumpWidget(
        TripCraftApp(
          initialUser: AppUser.demoDefault(),
          httpClient: mockClient,
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Navigate to Split tab and verify only Split & UPI + Scam RAG pills exist
      await tester.tap(find.text('Split'));
      await tester.pumpAndSettle();

      expect(find.text('Split & Scam Shield'), findsOneWidget);
      expect(find.text('AI Chat'), findsNothing);
      expect(find.text('n8n & MCP'), findsNothing);
      expect(find.text('Squad Ledger'), findsOneWidget);
      expect(find.text('UPI Pay'), findsWidgets);

      // Open UPI Pay sheet for first transfer -> tap Mark Settled
      await tester.ensureVisible(find.text('UPI Pay').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('UPI Pay').first);
      await tester.pumpAndSettle();
      expect(find.text('1-Tap UPI Settlement'), findsOneWidget);
      expect(find.text('Pay in UPI App'), findsOneWidget);
      await tester.ensureVisible(find.text('Mark Settled'));
      await tester.tap(find.text('Mark Settled'));
      await tester.pumpAndSettle();
      expect(find.text('UPI Settled: Aman → Utkarsh'), findsOneWidget);
      expect(find.text('Aman pays Utkarsh'), findsNothing);

      // Scroll back up to switch to Scam RAG tab and scan a suspicious rental + UPI message
      await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scam RAG'));
      await tester.pumpAndSettle();
      expect(find.text('AI Scam & UPI Shield'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rental ID Trap'));
      await tester.pumpAndSettle();
      expect(find.text('CRITICAL SCAM ALERT'), findsOneWidget);
      expect(find.textContaining('UPI: scootergoa@ybl'), findsOneWidget);
      expect(find.textContaining('Overcharge'), findsWidgets);
      expect(find.text('Cited RAG Intelligence:'), findsOneWidget);

      // Test interactive Quote Fairness Comparator
      await tester.ensureVisible(find.byKey(const Key('rag_quote_compare_input')));
      await tester.enterText(find.byKey(const Key('rag_quote_compare_input')), '1500');
      await tester.pumpAndSettle();
      expect(find.text('+200% OVERCHARGE'), findsOneWidget);

      // Test Grounded RAG Q&A
      await tester.scrollUntilVisible(
        find.byKey(const Key('rag_ask_button')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('rag_kb_search_input')), 'aadhar deposit');
      await tester.tap(find.byKey(const Key('rag_ask_button')));
      await tester.pumpAndSettle();
      expect(find.text('On-Device Hybrid Vector RAG'), findsOneWidget);
      expect(find.textContaining('[1] Original Aadhaar / Passport Deposit Rule'), findsOneWidget);
    });

    testWidgets('Upgraded Split shows Spend Hero, Member Ledger, Graph Explainer & CSV/Reminder helpers', (WidgetTester tester) async {
      const t = SettlementTransfer(from: 'Aman', to: 'Utkarsh', amount: 3200);
      final reminder = SettlementEngine.buildMemberPaymentReminder(
        destination: 'Goa, India',
        transfer: t,
        customVpa: 'utkarsh.trip@okicici',
      );
      expect(reminder, contains('Aman'));
      expect(reminder, contains('₹3200'));
      expect(reminder, contains('utkarsh.trip@okicici'));

      final csv = SettlementEngine.buildLedgerCsv(
        destination: 'Goa, India',
        expenses: TripSeedData.initialExpenses(),
        transfers: [t],
      );
      expect(csv, contains('Trip,Title,Place,Category,Funding,Paid By,Amount (INR)'));
      expect(csv, contains('Pending Settlement From,To,Amount (INR),UPI VPA'));

      await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Split'));
      await tester.pumpAndSettle();

      expect(find.textContaining('You get back +₹4000'), findsOneWidget);
      expect(find.text('Scan QR'), findsOneWidget);
      expect(find.text('Share on WhatsApp'), findsOneWidget);
      expect(find.textContaining('via n8n'), findsNothing);

      await tester.ensureVisible(find.text('Graph Algo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Graph Algo'));
      await tester.pumpAndSettle();
      expect(find.text('Min-Cashflow Graph Engine'), findsOneWidget);
      expect(find.text('Live Cashflow Graph'), findsOneWidget);
      await tester.ensureVisible(find.text('Got it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();

      // Test Trip Kitty Pool Fund collection + Zero-Dispute Final Audit Sheet
      await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('open_kitty_sheet_button')));
      await tester.tap(find.byKey(const Key('open_kitty_sheet_button')));
      await tester.pumpAndSettle();
      expect(find.text('Trip Kitty · Collect Pool Fund'), findsOneWidget);
      await tester.tap(find.byKey(const Key('kitty_collect_all_button')));
      await tester.pumpAndSettle();
      expect(find.text('Total Jama'), findsOneWidget);
      expect(find.text('₹12000'), findsWidgets);

      await tester.ensureVisible(find.byKey(const Key('open_audit_sheet_button')));
      await tester.tap(find.byKey(const Key('open_audit_sheet_button')));
      await tester.pumpAndSettle();
      expect(find.text('Zero-Dispute Trip Audit'), findsOneWidget);
      expect(find.text('1. Member-Wise Ledger (Jama + Paid vs Share)'), findsOneWidget);
      expect(find.text('2. Where Money Was Spent (Kahan Kitna Kharch)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('copy_audit_report_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('copy_audit_report_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Custom Split'));
      await tester.tap(find.text('Custom Split'));
      await tester.pumpAndSettle();
      expect(find.text('By %'), findsOneWidget);
      expect(find.text('Shares'), findsOneWidget);
      expect(find.text('+18%'), findsOneWidget);
      expect(find.text('Where spent? (Place)'), findsOneWidget);
    });

    test('SettlementEngine Trip Kitty Pool, Place-Wise Spend & Zero-Dispute Audit math is exact', () {
      final members = ['Utkarsh', 'Rohan', 'Aman', 'Priya'];
      final expenses = [
        for (final m in members)
          SettlementEngine.createPoolDepositExpense(member: m, amount: 3000),
        const TripExpense(
          id: 'e-kitty-1',
          title: 'Villa Stay',
          paidBy: 'Utkarsh',
          amount: 4000,
          splitAmong: ['Utkarsh', 'Rohan', 'Aman', 'Priya'],
          category: 'Stay',
          timestampLabel: 'Paid from Kitty',
          paidFromPool: true,
          place: 'Candolim Villa',
        ),
        const TripExpense(
          id: 'e-direct-1',
          title: 'Shack Dinner',
          paidBy: 'Rohan',
          amount: 2000,
          splitAmong: ['Utkarsh', 'Rohan', 'Aman', 'Priya'],
          category: 'Food',
          timestampLabel: 'Just now',
          place: 'Baga Shack',
        ),
      ];

      final pool = SettlementEngine.computePoolSummary(members: members, expenses: expenses);
      expect(pool.totalCollected, 12000);
      expect(pool.totalSpentFromPool, 4000);
      expect(pool.cashRemaining, 8000);

      final net = SettlementEngine.computeNetBalances(members: members, expenses: expenses);
      expect(net['Utkarsh']!.round(), -6500);
      expect(net['Rohan']!.round(), 3500);
      expect(net['Aman']!.round(), 1500);
      expect(net['Priya']!.round(), 1500);

      final transfers = SettlementEngine.calculateMinTransfers(members: members, expenses: expenses);
      expect(transfers.every((t) => t.from == 'Utkarsh'), true);
      expect(transfers.fold<double>(0, (s, t) => s + t.amount), 6500);

      final places = SettlementEngine.computePlaceStats(expenses);
      expect(places.length, 2);
      expect(places.first.place, 'Candolim Villa');
      expect(places.first.totalAmount, 4000);

      final parsed = SettlementEngine.parseNaturalExpense(
        input: 'Dinner 1600 at Anjuna Beach from kitty except Aman',
        members: members,
      );
      expect(parsed.paidFromPool, true);
      expect(parsed.place, 'Anjuna Beach');
      expect(parsed.amount, 1600);
      expect(parsed.splitAmong, ['Utkarsh', 'Rohan', 'Priya']);

      final audit = SettlementEngine.buildZeroDisputeAuditReport(
        destination: 'Goa, India',
        members: members,
        expenses: expenses,
        transfers: transfers,
      );
      expect(audit, contains('Candolim Villa'));
      expect(audit, contains('Baga Shack'));
      expect(audit, contains('Kitty ₹3000'));

      // Scam-Shield fairness check inside Split + Merchant QR parser
      const overpricedCab = TripExpense(
        id: 'e-taxi',
        title: 'Airport Taxi',
        paidBy: 'Rohan',
        amount: 2800,
        splitAmong: ['Utkarsh', 'Rohan'],
        category: 'Transport',
        timestampLabel: 'Now',
      );
      final fairCheck = ScamRagEngine.checkExpenseFairness(
        expense: overpricedCab,
        destination: 'Goa, India',
      );
      expect(fairCheck, isNotNull);
      expect(fairCheck!.overchargePercent, greaterThan(50));

      final qr = ScamRagEngine.parseMerchantUpiQr(
        'upi://pay?pa=shackgoa@okaxis&pn=Baga%20Beach%20Shack&am=1450&tn=Dinner',
      );
      expect(qr.vpa, 'shackgoa@okaxis');
      expect(qr.merchantName, 'Baga Beach Shack');
      expect(qr.amount, 1450);
    });
  });

  group('BackendApiService Supabase Bridge Tests', () {
    tearDown(() {
      BackendApiService.clearSession();
      BackendApiService.configure('');
    });

    test('authenticates, hydrates trip/bookings/expenses, and creates booking', () async {
      BackendApiService.configure('http://localhost:8000');

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return http.Response(
            jsonEncode({
              'token': 'jwt-demo-token',
              'user': {
                'id': 'usr-utkarsh',
                'name': 'Utkarsh',
                'email': 'utkarsh@travora.ai',
                'whatsapp_phone': '918087412366',
                'role': 'Organizer',
                'whatsapp_alerts_enabled': true,
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/trips' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'count': 1,
              'trips': [
                {'id': 'TRIP-GOA-2026', 'destination': 'Goa, India'},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/trips/TRIP-GOA-2026' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'trip': {
                'id': 'TRIP-GOA-2026',
                'destination': 'Goa, India',
                'vibe': 'Coastal + Thrill',
                'days': 4,
                'total_budget': 24000,
                'members': ['Utkarsh', 'Rohan'],
                'weather_status': 'Coastal Breeze · 29°C',
                'weather_risk_score': 18,
                'is_disruption_active': false,
                'activities': [],
                'expenses': [
                  {
                    'id': 'exp-1',
                    'title': 'Villa Advance',
                    'paid_by': 'Utkarsh',
                    'amount': 6400,
                    'split_among': ['Utkarsh', 'Rohan'],
                    'category': 'Stay',
                    'timestamp_label': 'Day 1',
                  },
                ],
                'checklist': [
                  {
                    'id': 'pk-1',
                    'name': 'Aadhaar ID',
                    'category': 'Docs',
                    'checked': true,
                    'weather_triggered': false,
                  },
                ],
                'bookings': [
                  {
                    'id': 'bk-1',
                    'type': 'stay',
                    'title': 'Candolim Villa',
                    'provider': 'Airbnb',
                    'pnr_or_ref': 'MMT-849252',
                    'status': 'Confirmed',
                    'date_label': '3 Nights',
                    'departure_time': '01:00 PM',
                    'arrival_time': '11:00 AM',
                    'duration_label': '3 Nights',
                    'origin_code': 'GOI',
                    'origin_city': 'Goa',
                    'dest_code': 'GOI',
                    'dest_city': 'Goa',
                    'seat_or_room': '2 Rooms',
                    'gate_or_terminal': 'Prepaid',
                    'location_query': 'Goa',
                    'price_inr': 14400,
                    'notes': '',
                    'is_user_added': false,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/rag/insider-search') {
          return http.Response(jsonEncode({'results': []}), 200);
        }
        if (request.url.path == '/api/trips/TRIP-GOA-2026/bookings' && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'booking': body}), 201);
        }
        return http.Response('{}', 404);
      });

      final auth = await BackendApiService.authenticate(
        isRegister: false,
        name: 'Utkarsh',
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
        whatsappPhone: '918087412366',
        role: UserRole.organizer,
        client: mockClient,
      );
      expect(auth, isNotNull);
      expect(auth!.token, 'jwt-demo-token');

      final hydrated = await BackendApiService.hydrateActiveTrip(
        AppUser.demoDefault(),
        client: mockClient,
      );
      expect(hydrated, isNotNull);
      expect(hydrated!.trip.id, 'TRIP-GOA-2026');
      expect(hydrated.expenses.length, 1);
      expect(hydrated.bookings.length, 1);
      expect(hydrated.packingItems.length, 1);

      final savedBooking = await BackendApiService.addBooking(
        'TRIP-GOA-2026',
        hydrated.bookings.first,
        client: mockClient,
      );
      expect(savedBooking, isNotNull);
      expect(savedBooking!.pnrOrRef, 'MMT-849252');
    });
  });

  testWidgets('Animated AuthScreen switches cleanly between Register & Login with live indicators', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TripCraftApp());
    await tester.pump(const Duration(milliseconds: 1200));

    // Compact layout fits within a standard mobile screen without scrolling
    final submitRect = tester.getRect(find.byKey(const Key('auth_submit_button')));
    expect(submitRect.bottom <= 844.0, true);

    // Register mode hero + fields
    expect(find.text('Explore Beyond,'), findsOneWidget);
    expect(find.text('Effortlessly.'), findsOneWidget);
    expect(find.byKey(const Key('auth_name_input')), findsOneWidget);
    expect(find.byKey(const Key('auth_email_input')), findsOneWidget);

    // Password strength feedback updates dynamically
    await tester.enterText(find.byKey(const Key('auth_password_input')), '1234');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('PIN ready'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('auth_password_input')), 'travora-pass');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Very strong'), findsOneWidget);

    // Role selector is intentionally omitted from AuthScreen for a cleaner form
    expect(find.text('Access Role (RBAC)'), findsNothing);

    // Switch to Login tab smoothly hides registration-only fields & updates hero
    await tester.ensureVisible(find.byKey(const Key('auth_tab_login')));
    await tester.tap(find.byKey(const Key('auth_tab_login')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Welcome Back,'), findsOneWidget);
    expect(find.text('Journey Awaits.'), findsOneWidget);
    expect(find.text('Login to Travora AI'), findsOneWidget);
    expect(find.byKey(const Key('auth_name_input')), findsNothing);
    expect(find.byKey(const Key('auth_email_input')), findsNothing);

    // Demo Fill button removed; manual credentials + Login authenticates into HomeShell
    expect(find.byKey(const Key('auth_demo_fill_button')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('auth_phone_input')),
      '8087412366',
    );
    await tester.enterText(
      find.byKey(const Key('auth_password_input')),
      'travora-demo-pass',
    );
    await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
    await tester.tap(find.byKey(const Key('auth_submit_button')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Your Journey,'), findsOneWidget);
  });

  testWidgets('Upgraded Profile Hub supports photo studio, inline edit, QR pass, safety AI & Log Out', (WidgetTester tester) async {
    await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('profile_avatar_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Hero & Log Out label present
    expect(find.textContaining('TRAVORA PASS'), findsOneWidget);
    expect(find.text('Log Out'), findsOneWidget);
    expect(find.text('+ Add Photo'), findsOneWidget);

    // Photo Studio opens with Gallery, Camera & Quick Studio Avatars
    await tester.ensureVisible(find.byKey(const Key('profile_photo_edit_button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('profile_photo_edit_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Profile Photo Studio'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Sage Peak'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Sage Peak'));
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Change Photo'), findsOneWidget);

    // Inline profile editor updates name without breaking session
    await tester.ensureVisible(find.byKey(const Key('profile_edit_toggle_button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('profile_edit_toggle_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.enterText(find.widgetWithText(TextField, 'Display Name'), 'Aarav');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('profile_save_details_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('profile_save_details_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Aarav'), findsOneWidget);
    expect(find.text('Travora ID · aarav@okaxis'), findsOneWidget);

    // Switch to Pass & QR tab
    await tester.ensureVisible(find.byKey(const Key('profile_tab_1')));
    await tester.tap(find.byKey(const Key('profile_tab_1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Smart Traveler QR & UPI'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);

    // Switch to Safety & AI tab
    await tester.ensureVisible(find.byKey(const Key('profile_tab_2')));
    await tester.tap(find.byKey(const Key('profile_tab_2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Emergency SOS Guardian'), findsOneWidget);
    expect(find.text('AI Travel DNA & Guardrails'), findsOneWidget);

    // Log Out returns to AuthScreen
    await tester.ensureVisible(find.byKey(const Key('logout_switch_user_button')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('logout_switch_user_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Register & Start Planning'), findsOneWidget);
  });

  testWidgets('AuthScreen enforces mandatory email, 1-number-1-account guard, and 3-attempt OTP lockout', (WidgetTester tester) async {
    BackendApiService.clearSession();
    BackendApiService.configure('');

    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TripCraftApp());
    await tester.pump(const Duration(milliseconds: 1200));

    // 1. Submitting without email shows validation error
    await tester.enterText(find.byKey(const Key('auth_name_input')), 'Priya');
    await tester.enterText(find.byKey(const Key('auth_phone_input')), '9123456780');
    await tester.enterText(find.byKey(const Key('auth_password_input')), '1234');
    await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
    await tester.tap(find.byKey(const Key('auth_submit_button')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Enter a valid email for OTP'), findsOneWidget);

    // 2. Trying to register a second email with Utkarsh's existing number (8087412366) is blocked
    await tester.enterText(find.byKey(const Key('auth_phone_input')), '8087412366');
    await tester.enterText(find.byKey(const Key('auth_email_input')), 'second.email@travora.ai');
    await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
    await tester.tap(find.byKey(const Key('auth_submit_button')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('This mobile number is already linked to another email. Use a different number or Login.'),
      findsOneWidget,
    );

    // 3. Unique number + valid email opens OTP dialog and locks after 3 wrong attempts
    await tester.enterText(find.byKey(const Key('auth_phone_input')), '9123456789');
    await tester.enterText(find.byKey(const Key('auth_email_input')), 'priya.unique@travora.ai');
    await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
    await tester.tap(find.byKey(const Key('auth_submit_button')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Verify Email OTP'), findsOneWidget);

    for (var attempt = 1; attempt <= 2; attempt++) {
      await tester.enterText(find.byKey(const Key('auth_otp_input')), '000000');
      await tester.tap(find.byKey(const Key('auth_otp_verify_button')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('${3 - attempt}/3 attempts left'), findsOneWidget);
    }

    await tester.enterText(find.byKey(const Key('auth_otp_input')), '000000');
    await tester.tap(find.byKey(const Key('auth_otp_verify_button')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('0/3 attempts left'), findsOneWidget);
    expect(find.text('3 wrong OTP attempts entered. Verification locked for 5 minutes.'), findsOneWidget);
  });

  test('BackendApiService requestRegistrationOtp and verifyRegistrationOtp handle OTP and 409 phone conflict', () async {
    BackendApiService.configure('http://localhost:8000');
    addTearDown(() {
      BackendApiService.clearSession();
      BackendApiService.configure('');
    });

    final mockClient = MockClient((request) async {
      if (request.url.path == '/api/auth/register/request-otp') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['whatsapp_phone'] == '918087412366') {
          return http.Response(
            jsonEncode({
              'error': 'PHONE_ALREADY_EXISTS',
              'message': 'An account with this mobile number already exists.',
            }),
            409,
          );
        }
        return http.Response(
          jsonEncode({
            'status': 'OTP_SENT',
            'email': body['email'],
            'expires_in_seconds': 600,
            'max_attempts': 3,
            'lockout_seconds': 300,
            'delivery_channel': 'SMTP',
          }),
          200,
        );
      }
      if (request.url.path == '/api/auth/register/verify-otp') {
        return http.Response(
          jsonEncode({
            'token': 'jwt-otp-verified',
            'user': {
              'id': 'usr-priya',
              'name': 'Priya',
              'email': 'priya@travora.ai',
              'whatsapp_phone': '919123456789',
              'role': 'Organizer',
              'whatsapp_alerts_enabled': true,
            },
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });

    final conflict = await BackendApiService.requestRegistrationOtp(
      name: 'Alt',
      email: 'alt@travora.ai',
      password: 'password123',
      whatsappPhone: '918087412366',
      role: UserRole.organizer,
      client: mockClient,
    );
    expect(conflict.ok, false);
    expect(conflict.errorCode, 'PHONE_ALREADY_EXISTS');

    final sent = await BackendApiService.requestRegistrationOtp(
      name: 'Priya',
      email: 'priya@travora.ai',
      password: 'password123',
      whatsappPhone: '919123456789',
      role: UserRole.organizer,
      client: mockClient,
    );
    expect(sent.ok, true);
    expect(sent.expiresInSeconds, 600);
    expect(sent.maxAttempts, 3);

    final verified = await BackendApiService.verifyRegistrationOtp(
      email: 'priya@travora.ai',
      otp: '123456',
      client: mockClient,
    );
    expect(verified.isSuccess, true);
    expect(verified.auth!.token, 'jwt-otp-verified');
    expect(verified.auth!.user.whatsappPhone, '919123456789');
  });

  group('Home Packing Sheet & Trip Alarm Tests', () {
    test('TripAlarmService schedules pre-departure and departure alarms even with 0 packed items', () async {
      final service = TripAlarmService();
      addTearDown(service.dispose);

      final fixedNow = DateTime(2026, 12, 14, 6, 0);
      final entries = await service.scheduleDepartureAlarms(
        label: 'Morning Bus',
        mode: 'Bus',
        destination: 'Goa, India',
        departureTime: const TimeOfDay(hour: 8, minute: 0),
        leadMinutes: [60, 30, 0],
        triggerEvenIfUnpacked: true,
        intensity: AlarmIntensity.extreme,
        playSound: true,
        speakVoiceWarning: true,
        packingItems: const [
          PackingItem(id: 'p1', name: 'ID Card', category: 'Docs', checked: false),
          PackingItem(id: 'p2', name: 'Charger', category: 'Tech', checked: false),
        ],
        nowOverride: fixedNow,
      );

      expect(entries.length, 3);
      expect(entries[0].triggerAt, DateTime(2026, 12, 14, 7, 0));
      expect(entries[0].minutesBefore, 60);
      expect(entries[1].triggerAt, DateTime(2026, 12, 14, 7, 30));
      expect(entries[1].minutesBefore, 30);
      expect(entries[2].triggerAt, DateTime(2026, 12, 14, 8, 0));
      expect(entries[2].minutesBefore, 0);

      final warning = TripAlarmService.buildPackingWarning(
        const [
          PackingItem(id: 'p1', name: 'ID Card', category: 'Docs', checked: false),
          PackingItem(id: 'p2', name: 'Charger', category: 'Tech', checked: false),
        ],
        'Morning Bus',
      );
      expect(warning, contains('URGENT: Nothing is packed yet (0/2)'));

      await service.cancelAll();
      expect(service.hasActiveAlarms, false);
    });

    testWidgets('Tapping Packing pill opens quick modal sheet over Home without switching tabs', (WidgetTester tester) async {
      await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
      await tester.pump(const Duration(milliseconds: 600));

      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pump(const Duration(milliseconds: 500));

      final packingPill = find.textContaining('Packing ');
      expect(packingPill, findsOneWidget);
      await tester.tap(packingPill);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Packing Checklist'), findsOneWidget);
      expect(find.text('Ticket Vault'), findsNothing);

      await tester.ensureVisible(find.byType(TextField).last);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField).last, 'Travel Neck Pillow');
      await tester.ensureVisible(find.text('Add'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Add'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Travel Neck Pillow'), findsOneWidget);
    });

    testWidgets('Tapping Alarm pill opens Trip & Packing Alarm sheet and Test Alarm rings extreme alert', (WidgetTester tester) async {
      await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
      await tester.pump(const Duration(milliseconds: 600));

      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Alarm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Trip & Packing Alarm'), findsOneWidget);
      expect(find.text('1 hr before'), findsOneWidget);
      expect(find.text('30m before'), findsOneWidget);

      await tester.ensureVisible(find.text('EXTREME MAX'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('EXTREME MAX'), findsOneWidget);

      await tester.ensureVisible(find.text('Test Alarm'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Test Alarm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('EXTREME MAX VIBRATE'), findsOneWidget);
      expect(find.text('Stop Alarm'), findsOneWidget);

      await tester.tap(find.text('Stop Alarm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Stop Alarm'), findsNothing);
    });
  });

  group('Group Trip QR Connect & Live Sync Tests', () {
    test('GroupTripSyncService encodes and decodes leader QR payload with bookings and expenses', () {
      final leaderTrip = TripSeedData.generatePresetTrip(
        destination: 'Manali, Himachal',
        days: 3,
        budget: 18000,
        vibe: 'Mountains',
      );
      final bookings = [
        const TripBooking(
          id: 'bk-manali-bus',
          type: BookingType.bus,
          title: 'HRTC Volvo AC',
          provider: 'HRTC',
          pnrOrRef: 'HRTC-4421',
          status: 'Confirmed',
          dateLabel: 'Dec 21',
          departureTime: '08:00 AM',
          arrivalTime: '04:00 PM',
          durationLabel: '8h',
          originCode: 'DEL',
          originCity: 'Delhi',
          destCode: 'KUU',
          destCity: 'Manali',
          seatOrRoom: 'Seat 12',
          gateOrTerminal: 'Kashmere Gate',
          locationQuery: 'Manali',
          priceInr: 2200,
          notes: '',
        ),
      ];
      final expenses = [
        const TripExpense(
          id: 'exp-1',
          title: 'Bus Tickets',
          paidBy: 'Rohan',
          amount: 4400,
          splitAmong: ['Rohan', 'Utkarsh'],
          category: 'Travel',
          timestampLabel: 'Today',
        ),
      ];
      const packing = [
        PackingItem(id: 'pk-1', name: 'Winter Jacket', category: 'Apparel', checked: true),
      ];

      final qrData = GroupTripSyncService.encodeInvitePayload(
        trip: leaderTrip,
        bookings: bookings,
        expenses: expenses,
        packingItems: packing,
        leaderName: 'Rohan',
      );
      expect(qrData.startsWith(GroupTripSyncService.qrPrefix), true);

      final decoded = GroupTripSyncService.decodeInvitePayload(qrData);
      expect(decoded, isNotNull);
      expect(decoded!.leaderName, 'Rohan');
      expect(decoded.trip.destination, 'Manali, Himachal');
      expect(decoded.bookings.length, 1);
      expect(decoded.bookings.first.title, 'HRTC Volvo AC');
      expect(decoded.expenses.length, 1);
      expect(decoded.expenses.first.paidBy, 'Rohan');
      expect(decoded.expenses.first.amount, 4400);
      expect(decoded.packingItems.first.name, 'Winter Jacket');
    });

    test('BackendApiService.joinTripByQr connects member via POST /api/trips/join', () async {
      BackendApiService.configure('http://mock.travora.test');
      addTearDown(() {
        BackendApiService.clearSession();
        BackendApiService.configure('');
      });

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/auth/login') {
          return http.Response(
            jsonEncode({
              'token': 'jwt-join-test',
              'user': {'name': 'Utkarsh', 'email': 'u@t.ai', 'whatsapp_phone': '918087412366', 'role': 'Member'},
            }),
            200,
          );
        }
        if (req.url.path == '/api/trips/join' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['join_code'], 'TRV-MANALI');
          expect(body['member_name'], 'Utkarsh');
          return http.Response(
            jsonEncode({
              'join_code': 'TRV-MANALI',
              'trip': {
                'id': 'TRIP-MANALI-1',
                'destination': 'Manali, Himachal',
                'vibe': 'Mountains',
                'days': 3,
                'total_budget': 18000,
                'members': ['Rohan', 'Utkarsh'],
                'weather_status': 'Cold · 9°C',
                'weather_risk_score': 14,
                'is_disruption_active': false,
                'activities': [],
                'bookings': [
                  {
                    'id': 'bk-1',
                    'type': 'bus',
                    'title': 'Volvo Sleeper',
                    'provider': 'HRTC',
                    'pnr_or_ref': 'PNR77',
                    'status': 'Confirmed',
                    'date_label': 'Dec 21',
                    'price_inr': 1800,
                  }
                ],
                'expenses': [
                  {
                    'id': 'ex-1',
                    'title': 'Volvo Sleeper',
                    'paid_by': 'Rohan',
                    'amount': 1800,
                    'split_among': ['Rohan', 'Utkarsh'],
                    'category': 'Travel',
                    'timestamp_label': 'Today',
                  }
                ],
                'checklist': [],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      await BackendApiService.authenticate(
        isRegister: false,
        name: 'Utkarsh',
        email: 'u@t.ai',
        password: 'password123',
        whatsappPhone: '918087412366',
        role: UserRole.member,
        client: mockClient,
      );
      final res = await BackendApiService.joinTripByQr(
        joinCode: 'TRV-MANALI',
        memberName: 'Utkarsh',
        client: mockClient,
      );
      expect(res, isNotNull);
      expect(res!.trip.destination, 'Manali, Himachal');
      expect(res.trip.members, contains('Utkarsh'));
      expect(res.bookings.first.title, 'Volvo Sleeper');
      expect(res.expenses.first.paidBy, 'Rohan');
    });

    testWidgets('Tapping QR / Scan opens Group Trip QR sheet, shows Who Paid How Much, and syncs friend QR', (WidgetTester tester) async {
      await tester.pumpWidget(TripCraftApp(initialUser: AppUser.demoDefault()));
      await tester.pump(const Duration(milliseconds: 600));

      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('QR / Scan'), findsOneWidget);
      await tester.tap(find.text('QR / Scan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Group Trip QR & Sync'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('Who Paid How Much (Live Split)'), findsOneWidget);

      await tester.tap(find.text('Scan & Join'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Open Camera Scanner'), findsOneWidget);

      // Prepare another leader's QR payload and sync into current app
      final otherTrip = TripSeedData.generatePresetTrip(
        destination: 'Jaipur, Rajasthan',
        days: 3,
        budget: 15000,
        vibe: 'Heritage',
      );
      final qrPayload = GroupTripSyncService.encodeInvitePayload(
        trip: otherTrip,
        bookings: const [],
        expenses: const [
          TripExpense(
            id: 'e-jai',
            title: 'Amer Fort Guide',
            paidBy: 'Priya',
            amount: 1200,
            splitAmong: ['Priya', 'Utkarsh'],
            category: 'Tickets',
            timestampLabel: 'Just now',
          ),
        ],
        packingItems: const [],
        leaderName: 'Priya',
      );

      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, qrPayload);
      await tester.ensureVisible(find.text('Connect'));
      await tester.tap(find.text('Connect'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Jaipur, Rajasthan'), findsWidgets);
      expect(find.textContaining('Synced · Leader: Priya'), findsOneWidget);
    });
  });
}
