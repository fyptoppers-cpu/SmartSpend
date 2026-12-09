// Pure Dart tests for the in-app server address (no network): run with `flutter test`.
import 'package:flutter_test/flutter_test.dart';
import 'package:smartspend_mobile/core/api_client.dart';

void main() {
  group('normalizeServerUrl', () {
    test('bare IP gets http and port 8000',
        () => expect(normalizeServerUrl('192.168.137.194'), 'http://192.168.137.194:8000'));
    test('IP with port gets http', () => expect(normalizeServerUrl('192.168.1.5:9000'), 'http://192.168.1.5:9000'));
    test('full URL kept', () => expect(normalizeServerUrl('http://10.0.2.2:8000'), 'http://10.0.2.2:8000'));
    test('trailing slashes removed', () => expect(normalizeServerUrl('http://10.0.2.2:8000//'), 'http://10.0.2.2:8000'));
    test('https without port kept as is',
        () => expect(normalizeServerUrl('https://api.example.com'), 'https://api.example.com'));
    test('surrounding spaces trimmed', () => expect(normalizeServerUrl('  localhost:8000 '), 'http://localhost:8000'));
    test('empty rejected', () => expect(normalizeServerUrl(''), isNull));
    test('null rejected', () => expect(normalizeServerUrl(null), isNull));
    test('inner space rejected', () => expect(normalizeServerUrl('192.168 .1.5'), isNull));
    test('path rejected', () => expect(normalizeServerUrl('http://10.0.2.2:8000/health'), isNull));
    test('query rejected', () => expect(normalizeServerUrl('http://10.0.2.2:8000?x=1'), isNull));
    test('scheme only rejected', () => expect(normalizeServerUrl('http://'), isNull));
  });
}
