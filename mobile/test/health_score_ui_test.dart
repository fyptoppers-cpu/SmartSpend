// Step 6.2: Health Score gauge, dashboard card and details screen (FR-10), with a fake server.
// No network: Session gets a MockClient. Run with `flutter test`.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:smartspend_mobile/core/models.dart';
import 'package:smartspend_mobile/core/session.dart';
import 'package:smartspend_mobile/screens/dashboard_screen.dart';
import 'package:smartspend_mobile/screens/health_score_screen.dart';
import 'package:smartspend_mobile/theme/app_theme.dart';
import 'package:smartspend_mobile/widgets/health_gauge.dart';

/// Shape copied from the Step 6.1 API (test HA01: 93.33 GREEN, Food over budget).
Map<String, dynamic> hsJson({
  String score = '93.33',
  String band = 'GREEN',
  List<String> messages = const ['Food is PKR 5,000.00 over budget', 'Spending is forecast to rise 8.3% over last month'],
  String? weakest = 'budget',
}) =>
    {
      'score': score,
      'band': band,
      'b': '0.8571',
      's': '1.0000',
      't': '0.9167',
      'a': '0.0000',
      'computed_at': '2026-12-11T09:30:00+05:00',
      'explanation': {
        'month': '2026-12-01',
        'predictor': 'moving_average_3m',
        'weakest': weakest,
        'messages': messages,
        'components': {
          'budget': {
            'value': '0.8571', 'weight': '0.35', 'weighted_points': '30.00', 'total_budget': '35000.00',
            'total_overspend': '5000.00',
            'overspent': [
              {'category': 'Food', 'limit': '20000.00', 'spent': '25000.00', 'over': '5000.00'}
            ],
          },
          'savings': {
            'value': '1.0000', 'weight': '0.25', 'weighted_points': '25.00', 'income': '100000.00',
            'month_spend': '37000.00', 'savings_rate': '0.6300', 'target': '0.20',
          },
          'trend': {
            'value': '0.9167', 'weight': '0.20', 'weighted_points': '18.33', 'last_month': '60000.00',
            'predicted': '65000.00', 'change_pct': '8.33',
          },
          'anomaly': {'value': '0.0000', 'weight': '0.20', 'weighted_points': '20.00', 'anomalous': 0, 'total': 3},
        },
      },
    };

const historyJson = [
  {'hs_id': 'h2', 'score': '93.33', 'band': 'GREEN', 'b': '0.8571', 's': '1.0000', 't': '0.9167', 'a': '0.0000',
   'computed_at': '2026-12-11T09:30:00+05:00'},
  {'hs_id': 'h1', 'score': '65.00', 'band': 'YELLOW', 'b': '1.0000', 's': '0.0000', 't': '0.5000', 'a': '0.0000',
   'computed_at': '2026-12-10T18:05:00+05:00'},
];

const summaryJson = {
  'current_balance': '163000.00', 'monthly_income': '100000.00', 'emergency_reserve': '10000.00',
  'next_salary_date': null, 'days_to_salary': null, 'month_income': '200000.00', 'month_expense': '37000.00',
  'safe_to_spend': null,
};

/// Fake backend: [routes] maps a path to (status, body). Records every call as "METHOD /path".
MockClient fakeServer(Map<String, (int, Object)> routes, List<String> calls) => MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      final r = routes[req.url.path];
      if (r == null) return http.Response('{"error":{"code":"NOT_FOUND","message":"x","fields":{}}}', 404);
      return http.Response(jsonEncode(r.$2), r.$1, headers: {'content-type': 'application/json'});
    });

Future<void> pumpApp(WidgetTester tester, Widget home, MockClient server) async {
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = Session(httpClient: server)..api.baseUrl = 'https://api.test';
  await tester.pumpWidget(ChangeNotifierProvider<Session>.value(
    value: session,
    child: MaterialApp(home: home), // plain theme: AppTheme.light() would fetch Inter from the network
  ));
  await tester.pumpAndSettle();
}

Color arcColor(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(find.byKey(const Key('health_gauge_arc')).first);
  return (paint.painter as GaugePainter).color;
}

void main() {
  group('models', () {
    test('HealthScore.fromJson keeps API strings and parses the explanation', () {
      final h = HealthScore.fromJson(hsJson());
      expect((h.score, h.band, h.b, h.s, h.t, h.a), ('93.33', 'GREEN', '0.8571', '1.0000', '0.9167', '0.0000'));
      expect(h.messages.first, 'Food is PKR 5,000.00 over budget');
      expect(h.weakest, 'budget');
      expect(h.month, '2026-12-01');
      expect(h.components.keys, ['budget', 'savings', 'trend', 'anomaly']);
      expect(h.components.values.map((c) => c.maxPoints), ['35', '25', '20', '20']);
      expect(h.components['trend']!.weightedPoints, '18.33');
    });

    test('weakest null (all on track) is allowed', () {
      final h = HealthScore.fromJson(hsJson(weakest: null, messages: ['All four areas are on track.']));
      expect(h.weakest, isNull);
    });

    test('HealthHistoryItem.fromJson', () {
      final h = HealthHistoryItem.fromJson(historyJson[1]);
      expect((h.id, h.score, h.band), ('h1', '65.00', 'YELLOW'));
    });
  });

  group('gauge colour follows the server band', () {
    for (final (score, band, color) in [
      ('70.00', 'GREEN', AppColors.green),
      ('69.99', 'YELLOW', AppColors.warning),
      ('40.00', 'YELLOW', AppColors.warning),
      ('39.99', 'RED', AppColors.red),
    ]) {
      testWidgets('$score $band', (tester) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: HealthGauge(score: score, band: band))));
        expect(arcColor(tester), color);
        expect(find.text(score), findsOneWidget);
        expect(find.bySemanticsLabel('Health score $score out of 100, ${bandLabel(band)}'), findsOneWidget);
      });
    }

    testWidgets('band wins over the number (no client-side thresholds)', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: HealthGauge(score: '75.00', band: 'RED'))));
      expect(arcColor(tester), AppColors.red);
    });
  });

  group('details screen', () {
    testWidgets('shows score, band, messages, 4 components with points, history newest first', (tester) async {
      final calls = <String>[];
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(hsJson())),
          fakeServer({'/health-score/history': (200, historyJson)}, calls));

      expect(find.text('93.33'), findsWidgets);
      expect(find.byKey(const Key('band_chip')), findsOneWidget);
      expect(find.text('Green'), findsOneWidget);
      expect(find.text('Food is PKR 5,000.00 over budget'), findsOneWidget);
      expect(find.text('Spending is forecast to rise 8.3% over last month'), findsOneWidget);
      for (final (key, points) in [('budget', '30.00 / 35'), ('savings', '25.00 / 25'), ('trend', '18.33 / 20'),
          ('anomaly', '20.00 / 20')]) {
        expect(find.descendant(of: find.byKey(ValueKey('component_$key')), matching: find.text(points)),
            findsOneWidget, reason: key);
      }
      expect(find.text('Over budget: Food'), findsOneWidget);
      expect(find.text('Saving 63% of income (target 20%)'), findsOneWidget);
      expect(find.text('Forecast Rs 65,000.00 vs Rs 60,000.00 last month'), findsOneWidget);
      expect(find.text('0 of 3 expenses this month'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('component_budget')), matching: find.text('Needs attention')),
          findsOneWidget);
      expect(find.text('Needs attention'), findsOneWidget);

      final h2 = tester.getTopLeft(find.byKey(const ValueKey('history_h2'))).dy;
      final h1 = tester.getTopLeft(find.byKey(const ValueKey('history_h1'))).dy;
      expect(h2 < h1, isTrue, reason: 'server order (newest first) is kept');
      expect(calls, ['GET /health-score/history'], reason: 'opening details must not recompute (no extra log row)');
    });

    testWidgets('all on track: no "Needs attention", tick icon', (tester) async {
      await pumpApp(
          tester,
          HealthScoreScreen(
              initial: HealthScore.fromJson(hsJson(score: '100.00', weakest: null,
                  messages: ['All four areas are on track.']))),
          fakeServer({'/health-score/history': (200, <Object>[])}, []));
      expect(find.text('All four areas are on track.'), findsOneWidget);
      expect(find.text('Needs attention'), findsNothing);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.text('No scores yet.'), findsOneWidget);
    });

    testWidgets('history error shows Retry and keeps the score visible', (tester) async {
      final calls = <String>[];
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(hsJson())),
          fakeServer({'/health-score/history': (500, {'error': {'code': 'X', 'message': 'Server error', 'fields': {}}})},
              calls));
      expect(find.text('Server error'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('93.33'), findsWidgets);
      expect(calls, ['GET /health-score/history'], reason: 'an HTTP 500 is a real answer: GET is not retried');
    });

    testWidgets('pull to refresh recomputes once and shows the new score', (tester) async {
      final calls = <String>[];
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(hsJson())),
          fakeServer({
            '/health-score/history': (200, historyJson),
            '/health-score': (200, hsJson(score: '65.00', band: 'YELLOW')),
          }, calls));
      // RefreshIndicator arms after ~25% of the viewport height (2400 px here), so pull 1000 px
      await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c == 'GET /health-score').length, 1);
      expect(find.text('Yellow'), findsOneWidget);
      expect(arcColor(tester), AppColors.warning);
    });
  });

  group('dashboard card', () {
    Widget dashboard() => DashboardScreen(onSimulate: () {}, onChanged: () {}, refreshTick: 0);

    testWidgets('shows gauge, band and top message; tap opens details', (tester) async {
      final calls = <String>[];
      await pumpApp(
          tester,
          Scaffold(body: dashboard()),
          fakeServer({
            '/wallet/summary': (200, summaryJson),
            '/transactions': (200, {'items': <Object>[], 'total': 0, 'page': 1, 'page_size': 3}),
            '/health-score': (200, hsJson()),
            '/health-score/history': (200, historyJson),
          }, calls));
      final card = find.byKey(const Key('health_card'));
      expect(find.descendant(of: card, matching: find.text('93.33')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Green')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Food is PKR 5,000.00 over budget')), findsOneWidget);
      expect(calls.where((c) => c == 'GET /health-score').length, 1);

      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(HealthScoreScreen), findsOneWidget);
      expect(calls.where((c) => c == 'GET /health-score').length, 1, reason: 'details reuses the loaded score');
    });

    testWidgets('Health Score failure does not hide the balance', (tester) async {
      await pumpApp(
          tester,
          Scaffold(body: dashboard()),
          fakeServer({
            '/wallet/summary': (200, summaryJson),
            '/transactions': (200, {'items': <Object>[], 'total': 0, 'page': 1, 'page_size': 3}),
            '/health-score': (500, {'error': {'code': 'X', 'message': 'Server error', 'fields': {}}}),
          }, []));
      expect(find.text("Couldn't load your Health Score."), findsOneWidget);
      expect(find.text('Rs 163,000.00'), findsOneWidget);
      expect(find.byType(HealthGauge), findsNothing);
    });
  });

  group('live line (A) and change message (B)', () {
    test('healthChangeText: drop, rise, no change, one hundredth', () {
      expect(healthChangeText('100.00', '87.50'), 'Health Score: 87.50 (−12.50)');
      expect(healthChangeText('87.50', '100.00'), 'Health Score: 100.00 (+12.50)');
      expect(healthChangeText('100.00', '100.00'), 'Health Score: 100.00 (no change)');
      expect(healthChangeText('75.00', '74.99'), 'Health Score: 74.99 (−0.01)');
      expect(healthChangeText('39.99', '40.00'), 'Health Score: 40.00 (+0.01)');
    });

    test('healthSpendLine uses the savings component the server sent', () {
      expect(healthSpendLine(HealthScore.fromJson(hsJson())),
          'Saving 63% of income this month · Rs 37,000.00 spent');
      final noIncome = hsJson();
      final sv = ((noIncome['explanation'] as Map)['components'] as Map)['savings'] as Map;
      sv['income'] = '0.00';
      sv['savings_rate'] = '0.0000';
      expect(healthSpendLine(HealthScore.fromJson(noIncome)),
          'Rs 37,000.00 spent this month · set your income to score savings');
    });

    testWidgets('card shows the live savings line', (tester) async {
      await pumpApp(
          tester,
          Scaffold(body: DashboardScreen(onSimulate: () {}, onChanged: () {}, refreshTick: 0)),
          fakeServer({
            '/wallet/summary': (200, summaryJson),
            '/transactions': (200, {'items': <Object>[], 'total': 0, 'page': 1, 'page_size': 3}),
            '/health-score': (200, hsJson()),
          }, []));
      expect(tester.widget<Text>(find.byKey(const Key('health_spend_line'))).data,
          'Saving 63% of income this month · Rs 37,000.00 spent');
    });

    testWidgets('a data change announces the re-checked score; first load does not', (tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var score = '100.00';
      var band = 'GREEN';
      var healthCalls = 0;
      final server = MockClient((req) async {
        final body = switch (req.url.path) {
          '/wallet/summary' => summaryJson,
          '/transactions' => {'items': <Object>[], 'total': 0, 'page': 1, 'page_size': 3},
          '/health-score' => hsJson(score: score, band: band),
          _ => <String, Object>{},
        };
        if (req.url.path == '/health-score') healthCalls++;
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      });
      final session = Session(httpClient: server)..api.baseUrl = 'https://api.test';
      Widget app(int tick) => ChangeNotifierProvider<Session>.value(
            value: session,
            child: MaterialApp(
                home: Scaffold(body: DashboardScreen(onSimulate: () {}, onChanged: () {}, refreshTick: tick))),
          );
      const snack = Key('health_change_snackbar');

      await tester.pumpWidget(app(0));
      await tester.pumpAndSettle();
      expect(find.byKey(snack), findsNothing, reason: 'first load is not a change');

      score = '87.50';
      await tester.pumpWidget(app(1)); // e.g. an expense was saved
      await tester.pumpAndSettle();
      expect(find.text('Health Score: 87.50 (−12.50)'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('health_card')), matching: find.text('87.50')), findsOneWidget);

      await tester.pump(const Duration(seconds: 4)); // let the first message time out
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(2)); // another change that doesn't move the score
      await tester.pumpAndSettle();
      expect(find.text('Health Score: 87.50 (no change)'), findsOneWidget);
      expect(healthCalls, 3);
    });
  });

  group('D21 savings colour (display only)', () {
    Map<String, dynamic> withRate(String rate, {String income = '100000.00'}) {
      final j = hsJson();
      final sv = ((j['explanation'] as Map)['components'] as Map)['savings'] as Map;
      sv['savings_rate'] = rate;
      sv['income'] = income;
      return j;
    }

    test('exact boundaries at 10% and 20%', () {
      for (final (rate, level) in [
        ('0.0000', SavingsLevel.low),
        ('0.0500', SavingsLevel.low),
        ('0.0999', SavingsLevel.low),
        ('0.1000', SavingsLevel.medium),
        ('0.1999', SavingsLevel.medium),
        ('0.2000', SavingsLevel.good),
        ('0.6300', SavingsLevel.good),
        ('1.0000', SavingsLevel.good),
      ]) {
        expect(savingsLevel(HealthScore.fromJson(withRate(rate))), level, reason: rate);
      }
      expect(savingsLevel(HealthScore.fromJson(withRate('0.0000', income: '0.00'))), SavingsLevel.none);
      expect([for (final l in SavingsLevel.values) savingsColor(l)],
          [AppColors.muted, AppColors.red, AppColors.warning, AppColors.green]);
    });

    // Requirement changed by the user (D22): the arc now follows low savings, so this test was
    // updated from "gauge stays green" to "gauge turns red, status 'Low savings'".
    testWidgets('card: 5% savings → line, arc and status are all red', (tester) async {
      await pumpApp(
          tester,
          Scaffold(body: DashboardScreen(onSimulate: () {}, onChanged: () {}, refreshTick: 0)),
          fakeServer({
            '/wallet/summary': (200, summaryJson),
            '/transactions': (200, {'items': <Object>[], 'total': 0, 'page': 1, 'page_size': 3}),
            '/health-score': (200, withRate('0.0500')..['score'] = '81.25'),
          }, []));
      final line = tester.widget<Text>(find.byKey(const Key('health_spend_line')));
      expect(line.data, startsWith('Saving 5% of income this month'));
      expect(line.style!.color, AppColors.red);
      expect(arcColor(tester), AppColors.red, reason: 'D22: low savings overrides the green band colour');
      final status = tester.widget<Text>(find.byKey(const Key('health_status_label')));
      expect((status.data, status.style!.color), ('Low savings', AppColors.red));
      expect(find.text('81.25'), findsOneWidget, reason: 'the score itself is unchanged');
    });

    testWidgets('details: savings bar amber at 10%, other bars keep their colours', (tester) async {
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(withRate('0.1000'))),
          fakeServer({'/health-score/history': (200, <Object>[])}, []));
      Color barColor(String key) => tester
          .widget<LinearProgressIndicator>(find.descendant(
              of: find.byKey(ValueKey('component_$key')), matching: find.byType(LinearProgressIndicator)))
          .color!;
      expect(barColor('savings'), AppColors.warning);
      expect(tester.widget<Text>(find.byKey(const ValueKey('component_detail_savings'))).style!.color,
          AppColors.warning);
      expect(barColor('budget'), AppColors.primary, reason: 'weakest keeps its highlight');
      expect(barColor('trend'), AppColors.green);
    });
  });

  group('D22 gauge follows the more serious of band and savings', () {
    HealthScore hs(String band, String rate, {String income = '100000.00'}) {
      final j = hsJson(band: band);
      final sv = ((j['explanation'] as Map)['components'] as Map)['savings'] as Map;
      sv['savings_rate'] = rate;
      sv['income'] = income;
      return HealthScore.fromJson(j);
    }

    test('combinations', () {
      for (final (band, rate, color, label, overrides) in [
        ('GREEN', '0.6300', AppColors.green, 'Green', false), // savings fine → band
        ('GREEN', '0.2000', AppColors.green, 'Green', false), // exactly on target
        ('GREEN', '0.1999', AppColors.warning, 'Savings below target', true),
        ('GREEN', '0.1000', AppColors.warning, 'Savings below target', true),
        ('GREEN', '0.0999', AppColors.red, 'Low savings', true),
        ('GREEN', '0.0500', AppColors.red, 'Low savings', true),
        ('YELLOW', '0.1500', AppColors.warning, 'Yellow', false), // same severity → band wins
        ('YELLOW', '0.0500', AppColors.red, 'Low savings', true),
        ('RED', '0.1500', AppColors.red, 'Red', false), // band already more serious
        ('RED', '0.6300', AppColors.red, 'Red', false),
      ]) {
        final h = hs(band, rate);
        expect((displayColor(h), displayLabel(h), savingsOverridesBand(h)), (color, label, overrides),
            reason: '$band $rate');
      }
      final noIncome = hs('GREEN', '0.0000', income: '0.00');
      expect((displayColor(noIncome), displayLabel(noIncome)), (AppColors.green, 'Green'),
          reason: 'no income set: savings not scored, no override');
    });

    testWidgets('details: 10% savings → amber arc + chip, official band still shown', (tester) async {
      await pumpApp(tester, HealthScoreScreen(initial: hs('GREEN', '0.1000')), fakeServer({'/health-score/history': (200, <Object>[])}, []));
      expect(arcColor(tester), AppColors.warning);
      expect(find.text('Savings below target'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('official_band'))).data, 'Score band: Green');
      expect(find.bySemanticsLabel(RegExp('Savings below target')), findsOneWidget);
    });

    testWidgets('details: savings on target → no override text', (tester) async {
      await pumpApp(tester, HealthScoreScreen(initial: hs('GREEN', '0.6300')), fakeServer({'/health-score/history': (200, <Object>[])}, []));
      expect(arcColor(tester), AppColors.green);
      expect(find.byKey(const Key('official_band')), findsNothing);
    });
  });
}
