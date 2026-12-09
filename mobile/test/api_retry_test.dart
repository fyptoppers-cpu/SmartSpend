// ApiClient retry / timeout / wake-up rules, with a fake HTTP client (no network).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartspend_mobile/core/api_client.dart';

/// Fails the first [failures] calls (network error or hang), then answers 200.
MockClient _flaky(List<String> calls, {int failures = 1, bool hang = false}) {
  return MockClient((req) async {
    calls.add('${req.method} ${req.url.path}');
    if (calls.length <= failures) {
      if (hang) {
        await Future<void>.delayed(const Duration(seconds: 5));
      } else {
        throw http.ClientException('connection reset');
      }
    }
    return http.Response(jsonEncode({'ok': true}), 200);
  });
}

ApiClient _client(http.Client c, {Duration timeout = const Duration(seconds: 15)}) =>
    ApiClient(tokenProvider: () => null, onUnauthorized: () {}, httpClient: c, timeout: timeout)
      ..baseUrl = 'https://api.test';

void main() {
  test('default base URL is the Render cloud server', () {
    expect(defaultApiBaseUrl, 'https://smartspend-jc57.onrender.com');
  });

  group('GET retries once', () {
    test('network error then success -> 2 calls, returns body', () async {
      final calls = <String>[];
      final res = await _client(_flaky(calls)).get('/wallet/summary');
      expect(res, {'ok': true});
      expect(calls, ['GET /wallet/summary', 'GET /wallet/summary']);
    });

    test('timeout then success -> 2 calls', () async {
      final calls = <String>[];
      final res = await _client(_flaky(calls, hang: true), timeout: const Duration(milliseconds: 50))
          .get('/categories');
      expect(res, {'ok': true});
      expect(calls.length, 2);
    });

    test('fails twice -> throws NETWORK after exactly 2 calls (no third try)', () async {
      final calls = <String>[];
      await expectLater(_client(_flaky(calls, failures: 5)).get('/auth/me'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NETWORK')));
      expect(calls.length, 2);
    });

    test('HTTP error (404) is not retried', () async {
      var n = 0;
      final c = MockClient((_) async {
        n++;
        return http.Response(jsonEncode({'error': {'code': 'NOT_FOUND', 'message': 'x'}}), 404);
      });
      await expectLater(_client(c).get('/transactions/1'), throwsA(isA<ApiException>()));
      expect(n, 1);
    });
  });

  group('POST / PUT / PATCH never retry', () {
    for (final method in ['POST', 'PUT', 'PATCH']) {
      test('$method network error -> 1 call, throws', () async {
        final calls = <String>[];
        final api = _client(_flaky(calls));
        final body = {'amount': '1500.00', 'client_ref': '5f0c1d2e-0000-4000-8000-000000000001'};
        final f = switch (method) {
          'POST' => api.post('/transactions/expense', body),
          'PUT' => api.put('/profile', body),
          _ => api.patch('/transactions/1/category', body),
        };
        await expectLater(f, throwsA(isA<ApiException>().having((e) => e.status, 'status', 0)));
        expect(calls.length, 1);
      });
    }

    test('POST timeout -> 1 call, generic timeout text', () async {
      final calls = <String>[];
      await expectLater(
          _client(_flaky(calls, hang: true), timeout: const Duration(milliseconds: 50))
              .post('/transactions/income', {'amount': '50000.00'}),
          throwsA(isA<ApiException>()
              .having((e) => e.code, 'code', 'TIMEOUT')
              .having((e) => e.message, 'message', isNot(wakingUpMessage))));
      expect(calls.length, 1);
    });
  });

  group('login / register timeout says the server is waking up', () {
    for (final path in ['/auth/login', '/auth/register']) {
      test(path, () async {
        final calls = <String>[];
        await expectLater(
            _client(_flaky(calls, hang: true), timeout: const Duration(milliseconds: 50))
                .post(path, {'email': 'ali.raza@example.pk', 'password': 'Passw0rd!'}),
            throwsA(isA<ApiException>()
                .having((e) => e.message, 'message', 'The server is waking up, please try again in a few seconds.')));
        expect(calls.length, 1);
      });
    }
  });

  group('wakeUp()', () {
    test('defaults to a 75 s timeout', () {
      expect(ApiClient(tokenProvider: () => null, onUnauthorized: () {}).wakeTimeout,
          const Duration(seconds: 75));
    });

    test('calls GET /health and returns true on 200', () async {
      final calls = <String>[];
      final ok = await _client(MockClient((req) async {
        calls.add('${req.method} ${req.url}');
        return http.Response('{"api":"ok","database":"connected"}', 200);
      })).wakeUp();
      expect(ok, isTrue);
      expect(calls, ['GET https://api.test/health']);
    });

    test('returns false (does not throw) on network error', () async {
      final ok = await _client(MockClient((_) async => throw http.ClientException('down'))).wakeUp();
      expect(ok, isFalse);
    });

    test('returns false on its own timeout', () async {
      final api = ApiClient(
        tokenProvider: () => null,
        onUnauthorized: () {},
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(seconds: 5));
          return http.Response('', 200);
        }),
        wakeTimeout: const Duration(milliseconds: 50),
      )..baseUrl = 'https://api.test';
      expect(await api.wakeUp(), isFalse);
    });
  });
}
