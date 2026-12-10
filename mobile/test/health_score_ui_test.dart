// Health Score gauge, dashboard card and details screen (FR-10), D24 version (income vs expenses),
// with a fake server. No network: Session gets a MockClient. Run with `flutter test`.
// Replaces the Step 6.2 tests of the four-part formula and the D21/D22 savings colours (user decision 2026-12-11).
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

/// Shape copied from the D24 API (backend test HA01: 100,000 income, 81,000 spent → 19.00 RED).
Map<String, dynamic> hsJson({
  String score = '19.00',
  String band = 'RED',
  String income = '100000.00',
  String expense = '81000.00',
  String left = '19000.00',
  String? spentPct = '81.00',
  List<String> messages = const [
    "You have PKR 19,000.00 (19%) of this month's income left.",
    'Green means keeping at least 70% of your income: spending at most PKR 30,000.00 of PKR 100,000.00.',
  ],
}) =>
    {
      'score': score,
      'band': band,
      'month': '2026-12-01',
      'month_income': income,
      'month_expense': expense,
      'left': left,
      'spent_pct': spentPct,
      'messages': messages,
      'computed_at': '2026-12-11T09:30:00+05:00',
    };

Map<String, dynamic> greenJson() => hsJson(
    score: '85.00',
    band: 'GREEN',
    expense: '15000.00',
    left: '85000.00',
    spentPct: '15.00',
    messages: ["You have PKR 85,000.00 (85%) of this month's income left."]);

const historyJson = [
  {'hs_id': 'h2', 'score': '19.00', 'band': 'RED', 'computed_at': '2026-12-11T09:30:00+05:00'},
  {'hs_id': 'h1', 'score': '65.00', 'band': 'YELLOW', 'computed_at': '2026-12-10T18:05:00+05:00'},
];

const summaryJson = {
  'current_balance': '163000.00', 'monthly_income': '100000.00', 'emergency_reserve': '10000.00',
  'next_salary_date': null, 'days_to_salary': null, 'month_income': '100000.00', 'month_expense': '81000.00',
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

Map<String, (int, Object)> dashboardRoutes(Object health) => {
      '/wallet/summary': (200, summaryJson),
      '/transactions': (200, {'items': <Object>[], 'total': 0, 'page': 1, 'page_size': 3}),
      '/health-score': (200, health),
      '/health-score/history': (200, historyJson),
    };

void main() {
  group('models and texts', () {
    test('UI-01 HealthScore.fromJson keeps the API strings', () {
      final h = HealthScore.fromJson(hsJson());
      expect((h.score, h.band, h.month, h.monthIncome, h.monthExpense, h.left, h.spentPct),
          ('19.00', 'RED', '2026-12-01', '100000.00', '81000.00', '19000.00', '81.00'));
      expect(h.messages, hasLength(2));
      expect(h.hasIncome, isTrue);
    });

    test('UI-02 no income: spent_pct null', () {
      final h = HealthScore.fromJson(hsJson(score: '0.00', income: '0.00', expense: '1450.00', left: '-1450.00',
          spentPct: null, messages: ['No income recorded this month yet. Add your income to see your score.']));
      expect((h.spentPct, h.hasIncome), (null, false));
    });

    test('UI-03 HealthHistoryItem.fromJson', () {
      final h = HealthHistoryItem.fromJson(historyJson[1]);
      expect((h.id, h.score, h.band), ('h1', '65.00', 'YELLOW'));
    });

    test('UI-04 formatPct trims only trailing zeros', () {
      expect([for (final p in ['81.00', '12.50', '0.01', '100.00', '120.00', '0.00', '7.05']) formatPct(p)],
          ['81%', '12.5%', '0.01%', '100%', '120%', '0%', '7.05%']);
    });

    test('UI-05 healthSpentLine: the wording the user asked for', () {
      expect(healthSpentLine(HealthScore.fromJson(hsJson())),
          'Spent 81% of income (Rs 81,000.00 of Rs 100,000.00)');
      expect(
          healthSpentLine(HealthScore.fromJson(
              hsJson(income: '50000.00', expense: '60000.00', left: '-10000.00', spentPct: '120.00'))),
          'Spent 120% of income (Rs 60,000.00 of Rs 50,000.00)');
      expect(
          healthSpentLine(HealthScore.fromJson(
              hsJson(income: '0.00', expense: '1450.00', left: '-1450.00', spentPct: null))),
          'No income recorded this month · Rs 1,450.00 spent');
    });

    test('UI-06 healthChangeText: drop, rise, no change, one hundredth', () {
      expect(healthChangeText('100.00', '87.50'), 'Health Score: 87.50 (−12.50)');
      expect(healthChangeText('87.50', '100.00'), 'Health Score: 100.00 (+12.50)');
      expect(healthChangeText('19.00', '19.00'), 'Health Score: 19.00 (no change)');
      expect(healthChangeText('70.00', '69.99'), 'Health Score: 69.99 (−0.01)');
      expect(healthChangeText('29.99', '30.00'), 'Health Score: 30.00 (+0.01)');
    });
  });

  group('gauge colour follows the server band (D24: 70 / 30)', () {
    for (final (score, band, color, label) in [
      ('100.00', 'GREEN', AppColors.green, 'Green'),
      ('70.00', 'GREEN', AppColors.green, 'Green'),
      ('69.99', 'YELLOW', AppColors.warning, 'Amber'),
      ('30.00', 'YELLOW', AppColors.warning, 'Amber'),
      ('29.99', 'RED', AppColors.red, 'Red'),
      ('0.00', 'RED', AppColors.red, 'Red'),
    ]) {
      testWidgets('UI-07 $score $band', (tester) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: HealthGauge(score: score, band: band))));
        expect(arcColor(tester), color);
        expect(find.text(score), findsOneWidget);
        expect(find.bySemanticsLabel('Health score $score out of 100, $label'), findsOneWidget);
      });
    }

    testWidgets('UI-08 band wins over the number (no client-side thresholds)', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: HealthGauge(score: '75.00', band: 'RED'))));
      expect(arcColor(tester), AppColors.red);
    });
  });

  group('details screen', () {
    testWidgets('UI-09 score, band, this month, messages, history newest first; no recompute', (tester) async {
      final calls = <String>[];
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(hsJson())),
          fakeServer({'/health-score/history': (200, historyJson)}, calls));

      expect(find.text('19.00'), findsWidgets);
      expect(tester.widget<Text>(find.descendant(of: find.byKey(const Key('band_chip')), matching: find.byType(Text))).data,
          'Red');
      expect(arcColor(tester), AppColors.red);
      expect(tester.widget<Text>(find.byKey(const ValueKey('row_income'))).data, 'Rs 100,000.00');
      expect(tester.widget<Text>(find.byKey(const ValueKey('row_expenses'))).data, 'Rs 81,000.00');
      expect(tester.widget<Text>(find.byKey(const ValueKey('row_left'))).data, 'Rs 19,000.00');
      final line = tester.widget<Text>(find.byKey(const Key('details_spend_line')));
      expect((line.data, line.style!.color), ('Spent 81% of income (Rs 81,000.00 of Rs 100,000.00)', AppColors.red));
      final bar = tester.widget<LinearProgressIndicator>(find.byKey(const Key('spent_bar')));
      expect(bar.value, closeTo(0.81, 1e-9));
      expect(bar.color, AppColors.red);
      expect(find.text("You have PKR 19,000.00 (19%) of this month's income left."), findsOneWidget);
      expect(find.textContaining('Green means keeping at least 70%'), findsOneWidget);
      expect(find.byKey(const Key('formula_note')), findsOneWidget);
      expect(find.text('Score breakdown'), findsNothing, reason: 'the four-part breakdown is gone (D24)');

      final h2 = tester.getTopLeft(find.byKey(const ValueKey('history_h2'))).dy;
      final h1 = tester.getTopLeft(find.byKey(const ValueKey('history_h1'))).dy;
      expect(h2 < h1, isTrue, reason: 'server order (newest first) is kept');
      expect(calls, ['GET /health-score/history'], reason: 'opening details must not recompute (no extra log row)');
    });

    testWidgets('UI-10 green: tick icon, green bar, empty history', (tester) async {
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(greenJson())),
          fakeServer({'/health-score/history': (200, <Object>[])}, []));
      expect(arcColor(tester), AppColors.green);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(find.byKey(const Key('spent_bar'))).color, AppColors.green);
      expect(find.text('No scores yet.'), findsOneWidget);
    });

    testWidgets('UI-11 overspent: negative "Left" in red, bar full', (tester) async {
      await pumpApp(
          tester,
          HealthScoreScreen(
              initial: HealthScore.fromJson(hsJson(score: '0.00', income: '50000.00', expense: '60000.00',
                  left: '-10000.00', spentPct: '120.00',
                  messages: ['You have spent PKR 10,000.00 more than your income this month.']))),
          fakeServer({'/health-score/history': (200, <Object>[])}, []));
      final left = tester.widget<Text>(find.byKey(const ValueKey('row_left')));
      expect((left.data, left.style!.color), ('−Rs 10,000.00', AppColors.red));
      expect(tester.widget<LinearProgressIndicator>(find.byKey(const Key('spent_bar'))).value, 1.0);
    });

    testWidgets('UI-12 no income: no bar, "No income recorded" line', (tester) async {
      await pumpApp(
          tester,
          HealthScoreScreen(
              initial: HealthScore.fromJson(hsJson(score: '0.00', income: '0.00', expense: '0.00', left: '0.00',
                  spentPct: null,
                  messages: ['No income recorded this month yet. Add your income to see your score.']))),
          fakeServer({'/health-score/history': (200, <Object>[])}, []));
      expect(find.byKey(const Key('spent_bar')), findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('details_spend_line'))).data,
          'No income recorded this month · Rs 0.00 spent');
      expect(find.text('No income recorded this month yet. Add your income to see your score.'), findsOneWidget);
    });

    testWidgets('UI-13 history error shows Retry and keeps the score visible', (tester) async {
      final calls = <String>[];
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(hsJson())),
          fakeServer({'/health-score/history': (500, {'error': {'code': 'X', 'message': 'Server error', 'fields': {}}})},
              calls));
      expect(find.text('Server error'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('19.00'), findsWidgets);
      expect(calls, ['GET /health-score/history'], reason: 'an HTTP 500 is a real answer: GET is not retried');
    });

    testWidgets('UI-14 pull to refresh recomputes once and shows the new score', (tester) async {
      final calls = <String>[];
      await pumpApp(tester, HealthScoreScreen(initial: HealthScore.fromJson(hsJson())),
          fakeServer({
            '/health-score/history': (200, historyJson),
            '/health-score': (200, hsJson(score: '50.00', band: 'YELLOW', expense: '50000.00', left: '50000.00',
                spentPct: '50.00')),
          }, calls));
      // RefreshIndicator arms after ~25% of the viewport height (2400 px here), so pull 1000 px
      await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c == 'GET /health-score').length, 1);
      expect(find.text('Amber'), findsOneWidget);
      expect(arcColor(tester), AppColors.warning);
      expect(tester.widget<Text>(find.byKey(const Key('details_spend_line'))).data,
          'Spent 50% of income (Rs 50,000.00 of Rs 100,000.00)');
    });
  });

  group('dashboard card', () {
    Widget dashboard() => DashboardScreen(onSimulate: () {}, onChanged: () {}, refreshTick: 0);

    testWidgets('UI-15 gauge, status and the spent line, all in the band colour; tap opens details',
        (tester) async {
      final calls = <String>[];
      await pumpApp(tester, Scaffold(body: dashboard()), fakeServer(dashboardRoutes(hsJson()), calls));
      final card = find.byKey(const Key('health_card'));
      expect(find.descendant(of: card, matching: find.text('19.00')), findsOneWidget);
      expect(arcColor(tester), AppColors.red);
      final status = tester.widget<Text>(find.byKey(const Key('health_status_label')));
      expect((status.data, status.style!.color), ('Red', AppColors.red));
      final line = tester.widget<Text>(find.byKey(const Key('health_spend_line')));
      expect((line.data, line.style!.color), ('Spent 81% of income (Rs 81,000.00 of Rs 100,000.00)', AppColors.red));
      expect(find.descendant(of: card, matching: find.textContaining('Green means keeping at least 70%')),
          findsOneWidget);
      expect(calls.where((c) => c == 'GET /health-score').length, 1);

      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(HealthScoreScreen), findsOneWidget);
      expect(calls.where((c) => c == 'GET /health-score').length, 1, reason: 'details reuses the loaded score');
    });

    testWidgets('UI-16 green month: everything green, no hint line', (tester) async {
      await pumpApp(tester, Scaffold(body: dashboard()), fakeServer(dashboardRoutes(greenJson()), []));
      expect(arcColor(tester), AppColors.green);
      final line = tester.widget<Text>(find.byKey(const Key('health_spend_line')));
      expect((line.data, line.style!.color), ('Spent 15% of income (Rs 15,000.00 of Rs 100,000.00)', AppColors.green));
      expect(find.textContaining('Green means keeping'), findsNothing);
    });

    testWidgets('UI-17 Health Score failure does not hide the balance', (tester) async {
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

    testWidgets('UI-18 a data change announces the re-checked score; first load does not', (tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var health = greenJson();
      var healthCalls = 0;
      final server = MockClient((req) async {
        final body = switch (req.url.path) {
          '/wallet/summary' => summaryJson,
          '/transactions' => {'items': <Object>[], 'total': 0, 'page': 1, 'page_size': 3},
          '/health-score' => health,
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

      health = hsJson(); // an expense was saved: 85.00 → 19.00
      await tester.pumpWidget(app(1));
      await tester.pumpAndSettle();
      expect(find.text('Health Score: 19.00 (−66.00)'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('health_card')), matching: find.text('19.00')), findsOneWidget);
      expect(arcColor(tester), AppColors.red);

      await tester.pump(const Duration(seconds: 4)); // let the first message time out
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(2)); // another change that doesn't move the score
      await tester.pumpAndSettle();
      expect(find.text('Health Score: 19.00 (no change)'), findsOneWidget);
      expect(healthCalls, 3);
    });
  });
}
