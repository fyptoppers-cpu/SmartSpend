import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/session.dart';
import 'screens/admin_users_screen.dart';
import 'screens/home_shell.dart';
import 'screens/profile_screen.dart';
import 'screens/waking_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => Session()..restore(),
      child: const SmartSpendApp(),
    ),
  );
}

class SmartSpendApp extends StatelessWidget {
  const SmartSpendApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartSpend AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const _Root(),
    );
  }
}

/// Decides the first screen from the session: welcome → profile setup → user app / admin.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    switch (session.status) {
      case SessionStatus.loading:
        if (session.waking) return const WakingScreen();
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case SessionStatus.signedOut:
        return const WelcomeScreen();
      case SessionStatus.signedIn:
        if (session.isAdmin) return const AdminUsersScreen();
        if (!(session.user?.profileComplete ?? false)) return const ProfileScreen(firstTime: true);
        return const HomeShell();
    }
  }
}
