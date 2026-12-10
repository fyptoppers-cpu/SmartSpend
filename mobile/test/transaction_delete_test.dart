// Step 2.3: delete a transaction from the Transactions list, with a fake server (no network).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:smartspend_mobile/core/models.dart';
import 'package:smartspend_mobile/core/session.dart';
import 'package:smartspend_mobile/screens/transactions_screen.dart';

const _expenseId = '6f1c2d3e-0000-4000-8000-000000000001';
const _incomeId = '6f1c2d3e-0000-4000-8000-000000000002';

Map<String, dynamic> txJson(String id, String type, String merchant, String amount) => {
      'transaction_id': id,
      'tx_type': type,
      'merchant': merchant,
      'amount': amount,
      'tx_date': '2026-12-10',
      'category': type == 'EXPENSE' ? {'category_id': 1, 'name': 'Food'} : null,
      'category_source': type == 'EXPENSE' ? 'USER' : null,
      'ai_confidence': null,
      'is_manual_override': false,
      'needs_confirmation': false,
      'is_anomaly': false,
      'created_at': '2026-12-10T12:00:00+05:00',
    };

/// Stateful fake backend: GET /transactions lists [rows]; DELETE answers with [deleteReply]
/// (or the default success) and removes the row on 200.
class FakeServer {
  FakeServer() {
    rows = [
      txJson(_expenseId, 'EXPENSE', 'KFC Gulberg', '1450.00'),
      txJson(_incomeId, 'INCOME', 'Monthly salary', '50000.00'),
    ];
  }

  late List<Map<String, dynamic>> rows;
  final calls = <String>[];
  (int, Object)? deleteReply;
  Completer<void>? holdDelete; // keeps a DELETE in flight until completed
  bool deleteThrows = false;

  MockClient get client => MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        final path = req.url.path;
        if (req.method == 'GET' && path == '/categories') {
          return _json(200, [
            {'category_id': 1, 'name': 'Food'}
          ]);
        }
        if (req.method == 'GET' && path == '/transactions') {
          return _json(200, {'items': rows, 'total': rows.length, 'page': 1, 'page_size': 20});
        }
        if (req.method == 'DELETE' && path.startsWith('/transactions/')) {
          if (holdDelete != null) await holdDelete!.future;
          if (deleteThrows) throw http.ClientException('connection reset');
          final id = path.split('/').last;
          final reply = deleteReply ??
              (200,
                  {
                    'transaction_id': id,
                    'tx_type': rows.firstWhere((r) => r['transaction_id'] == id)['tx_type'],
                    'amount': rows.firstWhere((r) => r['transaction_id'] == id)['amount'],
                    'deleted_at': '2026-12-11T10:00:00+05:00',
                    'current_balance': '50000.00',
                  });
          if (reply.$1 == 200) rows = rows.where((r) => r['transaction_id'] != id).toList();
          return _json(reply.$1, reply.$2);
        }
        return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'x', 'fields': {}}});
      });

  http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  int count(String call) => calls.where((c) => c == call).length;
}

/// Hosts TransactionsScreen like HomeShell does: onChanged bumps refreshTick, which reloads the list.
class _Host extends StatefulWidget {
  const _Host({required this.onChangedCalls});
  final List<int> onChangedCalls;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int _tick = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: TransactionsScreen(
          refreshTick: _tick,
          onChanged: () => setState(() => widget.onChangedCalls.add(++_tick)),
        ),
      );
}

Future<List<int>> pumpList(WidgetTester tester, FakeServer server) async {
  tester.view.physicalSize = const Size(420, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final changed = <int>[];
  final session = Session(httpClient: server.client)..api.baseUrl = 'https://api.test';
  await tester.pumpWidget(ChangeNotifierProvider<Session>.value(
    value: session,
    child: MaterialApp(home: _Host(onChangedCalls: changed)),
  ));
  await tester.pumpAndSettle();
  return changed;
}

Finder binFor(String id) => find.byKey(Key('delete_$id'));

void main() {
  group('texts', () {
    test('TD-01 confirm text: expense goes back, income comes out', () {
      final exp = TxItem.fromJson(txJson(_expenseId, 'EXPENSE', 'KFC Gulberg', '1450.00'));
      final inc = TxItem.fromJson(txJson(_incomeId, 'INCOME', 'Monthly salary', '50000.00'));
      expect(deleteConfirmText(exp), 'Rs 1,450.00 will be added back to your balance.');
      expect(deleteConfirmText(inc),
          'Rs 50,000.00 will be taken out of your balance. If your balance is lower than that, the delete will be refused.');
    });

    test('TD-02 snackbar text from the DELETE response', () {
      expect(deletedText({'tx_type': 'EXPENSE', 'current_balance': '50000.00'}), 'Expense deleted. Balance: Rs 50,000.00');
      expect(deletedText({'tx_type': 'INCOME', 'current_balance': '0.00'}), 'Income deleted. Balance: Rs 0.00');
    });
  });

  group('Transactions list', () {
    testWidgets('TD-03 every row has a visible Delete button', (tester) async {
      await pumpList(tester, FakeServer());
      expect(binFor(_expenseId), findsOneWidget);
      expect(binFor(_incomeId), findsOneWidget);
      expect(find.byTooltip('Delete'), findsNWidgets(2));
      expect(find.text('Tap a category tag to correct it, or the bin icon to delete'), findsOneWidget);
    });

    testWidgets('TD-04 Cancel sends nothing', (tester) async {
      final server = FakeServer();
      final changed = await pumpList(tester, server);
      await tester.tap(binFor(_expenseId));
      await tester.pumpAndSettle();
      expect(find.text('Delete this expense?'), findsOneWidget);
      expect(find.text('KFC Gulberg · Rs 1,450.00 · 2026-12-10'), findsOneWidget);
      expect(find.text('Rs 1,450.00 will be added back to your balance.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.count('DELETE /transactions/$_expenseId'), 0);
      expect(changed, isEmpty);
      expect(find.text('KFC Gulberg'), findsOneWidget);
    });

    testWidgets('TD-05 confirm deletes once, shows the new balance, refreshes everything', (tester) async {
      final server = FakeServer();
      final changed = await pumpList(tester, server);
      final listCallsBefore = server.count('GET /transactions');
      await tester.tap(binFor(_expenseId));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete')));
      await tester.pumpAndSettle();
      expect(server.count('DELETE /transactions/$_expenseId'), 1);
      expect(find.text('Expense deleted. Balance: Rs 50,000.00'), findsOneWidget);
      expect(changed, [1]); // HomeShell's tick → dashboard balance + Health Score reload
      expect(server.count('GET /transactions'), listCallsBefore + 1);
      expect(find.text('KFC Gulberg'), findsNothing);
      expect(find.text('Monthly salary'), findsOneWidget);
    });

    testWidgets('TD-06 income delete refused by the server: message shown, row kept, nothing refreshed',
        (tester) async {
      const msg = "Can't delete this income: it is 50000.00 but your balance is only 48550.00. "
          'Deleting it would make the balance negative.';
      final server = FakeServer()
        ..deleteReply = (400, {'error': {'code': 'INSUFFICIENT_BALANCE', 'message': msg, 'fields': {}}});
      final changed = await pumpList(tester, server);
      await tester.tap(binFor(_incomeId));
      await tester.pumpAndSettle();
      expect(find.text('Delete this income?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_delete')));
      await tester.pumpAndSettle();
      expect(find.text(msg), findsOneWidget);
      expect(changed, isEmpty);
      expect(find.text('Monthly salary'), findsOneWidget);
      expect(binFor(_incomeId), findsOneWidget); // spinner gone, button back
    });

    testWidgets('TD-07 already deleted elsewhere (404): message shown and the list reloads', (tester) async {
      final server = FakeServer()
        ..deleteReply = (404, {'error': {'code': 'NOT_FOUND', 'message': 'Transaction not found.', 'fields': {}}});
      final changed = await pumpList(tester, server);
      final before = server.count('GET /transactions');
      await tester.tap(binFor(_expenseId));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete')));
      await tester.pumpAndSettle();
      expect(find.text('Transaction not found.'), findsOneWidget);
      expect(server.count('GET /transactions'), before + 1);
      expect(changed, isEmpty);
    });

    testWidgets('TD-08 while a delete is in flight the row shows a spinner and cannot be deleted again',
        (tester) async {
      final server = FakeServer()..holdDelete = Completer<void>();
      await pumpList(tester, server);
      await tester.tap(binFor(_expenseId));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete')));
      await tester.pump();
      expect(binFor(_expenseId), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(binFor(_incomeId), findsOneWidget); // other rows unaffected
      server.holdDelete!.complete();
      await tester.pumpAndSettle();
      expect(server.count('DELETE /transactions/$_expenseId'), 1);
    });

    testWidgets('TD-09 network error: DELETE is not retried and the error is shown', (tester) async {
      final server = FakeServer()..deleteThrows = true;
      final changed = await pumpList(tester, server);
      await tester.tap(binFor(_expenseId));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete')));
      await tester.pumpAndSettle();
      expect(server.count('DELETE /transactions/$_expenseId'), 1);
      expect(find.textContaining('Cannot reach the SmartSpend server'), findsOneWidget);
      expect(changed, isEmpty);
      expect(find.text('KFC Gulberg'), findsOneWidget);
    });
  });
}
