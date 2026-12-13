import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripcraft_ai/main.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/services/local_guide_service.dart';

void main() {
  group('LocalGuideService Real Destination Contacts Tests', () {
    test('returns destination-matched official tourism guide contacts', () {
      final ujjain = LocalGuideService.getBundleForDestination('Ujjain, Madhya Pradesh');
      expect(ujjain.tourismBoard, contains('Madhya Pradesh Tourism'));
      expect(ujjain.contacts.first.phone, '0734-2555687');

      final goa = LocalGuideService.getBundleForDestination('Goa, India');
      expect(goa.tourismBoard, contains('Goa Tourism'));
      expect(goa.contacts.first.phone, '0832-2437132');

      final manali = LocalGuideService.getBundleForDestination('Manali, Himachal');
      expect(manali.contacts.first.phone, '01902-252175');

      final jaipur = LocalGuideService.getBundleForDestination('Jaipur, Rajasthan');
      expect(jaipur.contacts.first.phone, '0141-2209860');

      final custom = LocalGuideService.getBundleForDestination('Coorg, Karnataka');
      expect(custom.contacts.first.phone, '1800-11-1363');
    });

    test('loads optional live Wikipedia overview for destination', () async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'en.wikipedia.org' && request.url.path.contains('/w/api.php')) {
          return http.Response(
            jsonEncode({
              'query': {
                'search': [
                  {'title': 'Ujjain'},
                ],
              },
            }),
            200,
          );
        }
        if (request.url.host == 'en.wikipedia.org' && request.url.path.contains('/page/summary/')) {
          return http.Response(
            jsonEncode({
              'title': 'Ujjain',
              'extract': 'Ujjain is an ancient city beside the Kshipra River in Madhya Pradesh.',
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final bundle = await LocalGuideService.loadForDestination(
        'Ujjain, Madhya Pradesh',
        client: mockClient,
      );
      expect(bundle.wikiOverview, contains('Kshipra River'));
    });
  });

  testWidgets('Itinerary hides old 3 pills, shows destination Local Guide, and Change -> Remove blanks screen',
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

    // Switch to Itinerary tab
    await tester.tap(find.text('Itinerary'));
    await tester.pumpAndSettle();

    // Old 3 pills must be gone, replaced by Local Guide
    expect(find.text('Local Guide'), findsOneWidget);
    expect(find.text('Split & UPI'), findsNothing);
    expect(find.text('Scam RAG'), findsNothing);
    expect(find.text('n8n / MCP'), findsNothing);

    // Switch destination to Ujjain and check Local Guide
    await tester.tap(find.text('Ujjain'));
    await tester.pumpAndSettle();
    expect(find.text('Ujjain, Madhya Pradesh'), findsOneWidget);

    await tester.ensureVisible(find.text('Local Guide'));
    await tester.tap(find.text('Local Guide'));
    await tester.pumpAndSettle();

    expect(find.text('Ujjain Verified Local Guide Desk'), findsOneWidget);
    expect(find.textContaining('0734-2555687'), findsOneWidget);

    // Tap Change -> Remove -> screen becomes blank (no destination selected)
    await tester.drag(find.byType(ListView).first, const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit_destination_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('remove_destination_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('remove_destination_button')));
    await tester.pumpAndSettle();

    expect(find.text('No destination selected'), findsOneWidget);
    expect(find.byKey(const Key('edit_destination_button')), findsOneWidget);
    expect(find.text('Ujjain, Madhya Pradesh'), findsNothing);
    expect(find.text('AI Route Optimized'), findsNothing);
  });

  testWidgets('Fresh registration starts completely empty with zero dummy trip, expenses, or bookings',
      (WidgetTester tester) async {
    const freshUser = AppUser(
      name: 'Kabir',
      whatsappPhone: '919988776655',
      email: 'kabir@example.com',
      role: UserRole.organizer,
      isFreshRegistration: true,
    );

    await tester.pumpWidget(const TripCraftApp(initialUser: freshUser));
    await tester.pump(const Duration(milliseconds: 500));

    // Scroll down on Home to verify zero dummy trip/packing/spend
    await tester.scrollUntilVisible(
      find.text('No Active Trip Yet'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('No Active Trip Yet'), findsOneWidget);
    expect(find.text('Packing 0/0'), findsOneWidget);
    expect(find.text('Goa, India'), findsNothing);

    // Itinerary tab is blank waiting for user's own destination
    await tester.tap(find.text('Itinerary'));
    await tester.pumpAndSettle();
    expect(find.text('No destination selected'), findsOneWidget);

    // Bookings tab has zero dummy stays or packing items
    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Candolim'), findsNothing);
    expect(find.text('0 of 0 packed'), findsOneWidget);

    // Split tab has zero dummy expenses and only Kabir in squad
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
    expect(find.text('Kabir'), findsWidgets);
    expect(find.textContaining('Villa Advance'), findsNothing);
    expect(find.textContaining('Thalassa'), findsNothing);
    expect(find.text('Utkarsh'), findsNothing);
  });
}
