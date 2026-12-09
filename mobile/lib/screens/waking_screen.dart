import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shown at app start while ApiClient.wakeUp() waits for the cloud server
/// (Render free tier sleeps when idle and can take about a minute to start).
class WakingScreen extends StatelessWidget {
  const WakingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.dark,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.darkCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.darkBorder),
                  ),
                  child: const Icon(Icons.account_balance_wallet_outlined, color: AppColors.accent, size: 28),
                ),
                const SizedBox(height: 20),
                Text('SmartSpend AI', style: AppTheme.heading(22, color: Colors.white)),
                const SizedBox(height: 28),
                const CircularProgressIndicator(color: AppColors.accent),
                const SizedBox(height: 24),
                const Text(
                  'Waking up the server…',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                const Text(
                  '(first start can take up to a minute)',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.onDarkMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
