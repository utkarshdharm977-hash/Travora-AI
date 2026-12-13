import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/screens/auth_screen.dart';
import 'package:tripcraft_ai/screens/home_shell.dart';
import 'package:tripcraft_ai/services/backend_api_service.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  BackendApiService.configureDefaultIfUnset();
  runApp(const TripCraftApp());
}

class TripCraftApp extends StatefulWidget {
  const TripCraftApp({
    super.key,
    this.initialUser,
    this.httpClient,
  });

  final AppUser? initialUser;
  final http.Client? httpClient;

  @override
  State<TripCraftApp> createState() => _TripCraftAppState();
}

class _TripCraftAppState extends State<TripCraftApp> {
  late AppUser? _currentUser;
  int _sessionEpoch = 0;

  @override
  void initState() {
    super.initState();
    _currentUser = widget.initialUser;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Travora AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: AppColors.bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.sage,
          brightness: Brightness.light,
          surface: AppColors.card,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: AppColors.ink,
          elevation: 0,
        ),
      ),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: _currentUser == null
            ? AuthScreen(
                key: const ValueKey('auth_screen'),
                onAuthenticated: (user) => setState(() {
                  _sessionEpoch++;
                  _currentUser = user;
                }),
              )
            : HomeShell(
                key: ValueKey('home_shell_$_sessionEpoch'),
                currentUser: _currentUser,
                httpClient: widget.httpClient,
                onUserUpdated: (updated) {
                  AuthScreen.syncSavedProfile(updated);
                  setState(() => _currentUser = updated);
                },
                onLogout: () => setState(() {
                  _sessionEpoch++;
                  _currentUser = null;
                }),
              ),
      ),
    );
  }
}
