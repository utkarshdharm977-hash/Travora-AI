import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:tripcraft_ai/models/trip_models.dart';
import 'package:tripcraft_ai/screens/auth_screen.dart';
import 'package:tripcraft_ai/screens/home_shell.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

void main() {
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
      home: _currentUser == null
          ? AuthScreen(
              onAuthenticated: (user) => setState(() => _currentUser = user),
            )
          : HomeShell(
              key: ValueKey('${_currentUser!.name}-${_currentUser!.whatsappPhone}'),
              currentUser: _currentUser,
              httpClient: widget.httpClient,
              onUserUpdated: (updated) => setState(() => _currentUser = updated),
              onLogout: () => setState(() => _currentUser = null),
            ),
    );
  }
}
