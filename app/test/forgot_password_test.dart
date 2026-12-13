import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/screens/auth_screen.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';

void main() {
  group('Forgot Password BackendApiService Tests', () {
    setUp(() => BackendApiService.configure('http://127.0.0.1:8000'));
    tearDown(() => BackendApiService.configure(''));

    test('calls forgot-password OTP & reset endpoints cleanly', () async {
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path == '/api/auth/forgot-password/request-otp') {
          expect(body['email'], 'utkarsh@travora.ai');
          return http.Response(
            jsonEncode({
              'status': 'OTP_SENT',
              'email': 'utkarsh@travora.ai',
              'expires_in_seconds': 600,
              'max_attempts': 3,
              'lockout_seconds': 300,
              'delivery_channel': 'DEV_CONSOLE',
              'dev_otp': '654321',
            }),
            200,
          );
        }
        if (request.url.path == '/api/auth/forgot-password/reset') {
          if (body['otp'] == '000000') {
            return http.Response(
              jsonEncode({
                'error': 'INVALID_OTP',
                'message': 'Incorrect OTP. 2 attempts remaining.',
                'attempts_remaining': 2,
              }),
              400,
            );
          }
          expect(body['otp'], '654321');
          expect(body['new_password'], 'travel2026');
          return http.Response(
            jsonEncode({
              'status': 'PASSWORD_RESET',
              'email': 'utkarsh@travora.ai',
              'message': 'Password updated successfully.',
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final otpRes = await BackendApiService.requestPasswordResetOtp(
        email: 'utkarsh@travora.ai',
        client: mockClient,
      );
      expect(otpRes.ok, isTrue);
      expect(otpRes.devOtp, '654321');

      final badReset = await BackendApiService.resetPasswordWithOtp(
        email: 'utkarsh@travora.ai',
        otp: '000000',
        newPassword: 'travel2026',
        client: mockClient,
      );
      expect(badReset.ok, isFalse);
      expect(badReset.errorCode, 'INVALID_OTP');
      expect(badReset.attemptsRemaining, 2);

      final goodReset = await BackendApiService.resetPasswordWithOtp(
        email: 'utkarsh@travora.ai',
        otp: '654321',
        newPassword: 'travel2026',
        client: mockClient,
      );
      expect(goodReset.ok, isTrue);
      expect(goodReset.email, 'utkarsh@travora.ai');

      final failingClient = MockClient((_) async {
        throw Exception('Connection refused');
      });
      final offlineRes = await BackendApiService.requestPasswordResetOtp(
        email: 'utkarsh@travora.ai',
        client: failingClient,
      );
      expect(offlineRes.ok, isFalse);
      expect(offlineRes.networkUnreachable, isTrue);

      BackendApiService.configure('');
      BackendApiService.configureDefaultIfUnset();
      expect(
        BackendApiService.baseUrl,
        'https://travora-ai-production.up.railway.app',
      );
    });
  });

  group('Forgot Password AuthScreen Flow Tests', () {
    testWidgets(
      'Login shows Forgot Password -> Email -> OTP -> New & Confirm Password -> Login works',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        AppUser? loggedInUser;

        await tester.pumpWidget(
          MaterialApp(
            home: AuthScreen(
              onAuthenticated: (user) => loggedInUser = user,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 1200));

        // Demo Fill is removed & Register mode hides Forgot Password
        expect(find.byKey(const Key('auth_demo_fill_button')), findsNothing);
        expect(find.byKey(const Key('forgot_password_button')), findsNothing);

        // Switch to Login mode
        await tester.tap(find.byKey(const Key('auth_tab_login')));
        await tester.pump(const Duration(milliseconds: 600));

        // Login mode keeps auth_email_input hidden and shows Forgot Password
        expect(find.byKey(const Key('auth_email_input')), findsNothing);
        expect(find.byKey(const Key('forgot_password_button')), findsOneWidget);

        // Open Forgot Password dialog
        await tester.ensureVisible(find.byKey(const Key('forgot_password_button')));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.byKey(const Key('forgot_password_button')));
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byKey(const Key('forgot_email_input')), findsOneWidget);
        expect(find.byKey(const Key('forgot_send_otp_button')), findsOneWidget);

        // Enter registered email & tap Send OTP
        await tester.enterText(
          find.byKey(const Key('forgot_email_input')),
          'utkarsh@travora.ai',
        );
        await tester.tap(find.byKey(const Key('forgot_send_otp_button')));
        await tester.pump(const Duration(milliseconds: 350));

        // Step 2: OTP, New Password, Confirm Password visible
        expect(find.byKey(const Key('forgot_otp_input')), findsOneWidget);
        expect(
          find.byKey(const Key('forgot_new_password_input')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('forgot_confirm_password_input')),
          findsOneWidget,
        );

        // Extract Dev / Offline OTP shown in dialog
        final devOtpTextFinder = find.textContaining('Dev / Offline OTP: ');
        expect(devOtpTextFinder, findsOneWidget);
        final devOtpLabel = tester.widget<Text>(devOtpTextFinder).data!;
        final devOtp = devOtpLabel.split('Dev / Offline OTP: ').last.trim();
        expect(devOtp.length, 6);

        // Test password mismatch validation
        await tester.enterText(find.byKey(const Key('forgot_otp_input')), devOtp);
        await tester.enterText(
          find.byKey(const Key('forgot_new_password_input')),
          'myNewPass9',
        );
        await tester.enterText(
          find.byKey(const Key('forgot_confirm_password_input')),
          'differentPass',
        );
        await tester.tap(find.byKey(const Key('forgot_reset_submit_button')));
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.text('New password and confirm password do not match.'),
          findsOneWidget,
        );

        // Fix confirm password & submit
        await tester.enterText(
          find.byKey(const Key('forgot_confirm_password_input')),
          'myNewPass9',
        );
        await tester.tap(find.byKey(const Key('forgot_reset_submit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        // Dialog closes & SnackBar confirms reset
        expect(find.byKey(const Key('forgot_reset_submit_button')), findsNothing);
        expect(
          find.textContaining('Password reset for utkarsh@travora.ai'),
          findsOneWidget,
        );

        // Logging in with old demo password fails
        await tester.enterText(
          find.byKey(const Key('auth_phone_input')),
          '8087412366',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_input')),
          'travora-demo-pass',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(loggedInUser, isNull);
        expect(
          find.textContaining('Incorrect password'),
          findsOneWidget,
        );

        // Logging in with new password succeeds
        await tester.enterText(
          find.byKey(const Key('auth_password_input')),
          'myNewPass9',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(loggedInUser, isNotNull);
        expect(loggedInUser!.email, 'utkarsh@travora.ai');
      },
    );
  });
}
