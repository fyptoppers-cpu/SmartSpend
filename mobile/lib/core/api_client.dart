import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// 10.0.2.2 = your laptop as seen from the Android emulator.
/// Real phone: flutter run --dart-define=API_BASE_URL=http://<laptop-ip>:8000
const String apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000');

/// Error in the backend's format {"error": {"code", "message", "fields"}}.
class ApiException implements Exception {
  ApiException(this.status, this.code, this.message, [this.fields = const {}]);

  final int status;
  final String code;
  final String message;
  final Map<String, dynamic> fields;

  /// Message for one form field, if the backend flagged it.
  String? field(String name) => fields[name]?.toString();

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({required this.tokenProvider, required this.onUnauthorized});

  final String? Function() tokenProvider;
  final void Function() onUnauthorized;
  final http.Client _http = http.Client();

  Future<dynamic> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);
  Future<dynamic> post(String path, Map<String, dynamic> body) => _send('POST', path, body: body);
  Future<dynamic> put(String path, Map<String, dynamic> body) => _send('PUT', path, body: body);
  Future<dynamic> patch(String path, Map<String, dynamic> body) => _send('PATCH', path, body: body);

  Future<dynamic> _send(String method, String path,
      {Map<String, String>? query, Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$apiBaseUrl$path').replace(queryParameters: query);
    final request = http.Request(method, uri);
    request.headers['Content-Type'] = 'application/json';
    final token = tokenProvider();
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    http.Response res;
    try {
      res = await http.Response.fromStream(
          await _http.send(request).timeout(const Duration(seconds: 15)));
    } on TimeoutException {
      throw ApiException(0, 'TIMEOUT', 'The server took too long to answer. Try again.');
    } on SocketException {
      throw ApiException(0, 'NETWORK', 'Cannot reach the SmartSpend server. Is the backend running?');
    } on http.ClientException {
      throw ApiException(0, 'NETWORK', 'Cannot reach the SmartSpend server. Is the backend running?');
    }

    dynamic decoded;
    try {
      decoded = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      decoded = null;
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;

    final err = (decoded is Map && decoded['error'] is Map) ? decoded['error'] as Map : const {};
    final ex = ApiException(
      res.statusCode,
      (err['code'] ?? 'HTTP_${res.statusCode}').toString(),
      (err['message'] ?? 'Something went wrong (${res.statusCode}).').toString(),
      Map<String, dynamic>.from((err['fields'] as Map?) ?? const {}),
    );
    if (res.statusCode == 401 && token != null) onUnauthorized();
    throw ex;
  }
}
