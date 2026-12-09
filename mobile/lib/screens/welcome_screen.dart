import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'auth_screens.dart';
import 'server_dialog.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void _open(BuildContext context, {required bool register}) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AuthScreen(register: register)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.dark,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 56),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.darkCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.darkBorder),
                          ),
                          child: const Icon(Icons.account_balance_wallet_outlined,
                              color: AppColors.accent),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('SmartSpend AI',
                                style: AppTheme.heading(20, color: Colors.white)),
                            const Text('Simulated digital wallet',
                                style: TextStyle(fontSize: 13, color: AppColors.onDarkMuted)),
                          ],
                        ),
                        const Spacer(),
                        const ServerSettingsButton(color: AppColors.onDarkMuted),
                      ],
                    ),
                    const SizedBox(height: 48),
                    Text('Check before\nyou spend.',
                        style: AppTheme.heading(38, color: Colors.white)
                            .copyWith(height: 1.12)),
                    const SizedBox(height: 16),
                    const Text(
                      'Your Spending Health Score, a Green / Yellow / Red check on '
                      'every planned purchase, and a Rescue Plan when money gets tight.',
                      style: TextStyle(fontSize: 16, height: 1.5, color: Color(0xFFB7D3CF)),
                    ),
                    const SizedBox(height: 32),
                    const _FeatureTile(
                      icon: Icons.speed,
                      title: 'Spending Health Score',
                      subtitle: '0–100, with plain-language reasons',
                    ),
                    const SizedBox(height: 12),
                    const _FeatureTile(
                      icon: Icons.traffic_outlined,
                      title: 'Pre-Purchase Simulator',
                      subtitle: 'Know if you can afford it, before you pay',
                    ),
                    const SizedBox(height: 12),
                    const _FeatureTile(
                      icon: Icons.verified_user_outlined,
                      title: 'Bills & reserve protected',
                      subtitle: 'Rescue Plans cut only flexible budgets',
                    ),
                    const Spacer(),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 56,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: const Color(0xFF062A2A),
                          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () => _open(context, register: true),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Create account'),
                            SizedBox(width: 8),
                            Icon(Icons.arrow_forward, size: 20),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => _open(context, register: false),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFCFE7E3),
                        minimumSize: const Size.fromHeight(44),
                      ),
                      child: const Text('I already have an account · Log in'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF10292F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(color: Color(0xFF0E4F4A), shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: AppColors.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
                Text(subtitle,
                    style: const TextStyle(fontSize: 13, color: AppColors.onDarkMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
