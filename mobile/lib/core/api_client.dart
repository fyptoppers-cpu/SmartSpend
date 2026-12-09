import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Default server. 10.0.2.2 = your laptop as seen from the Android emulator.
/// On a real phone, set the address in the app (⚙ Server address); it is saved on the phone.
const String defaultApiBaseUrl =
    String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000');

/// Turns what the user typed into a base URL, or returns null if it is not usable.
/// "192.168.1.5" -> "http://192.168.1.5:8000"; "https://x.com/" -> "https://x.com".
String? normalizeServerUrl(String? input) {
  var v = (input ?? '').trim();
  if (v.isEmpty || v.contains(' ')) return null;
  final hasScheme = v.startsWith('http://') || v.startsWith('https://');
  if (!hasScheme) v = 'http://$v';
  while (v.endsWith('/')) {
    v = v.substring(0, v.length - 1);
  }
  final uri = Uri.tryParse(v);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.path.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
  if (!hasScheme && !uri.hasPort) v = '$v:8000';
  return v;
}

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

  /// Backend address; changed at runtime from the saved server address.
  String baseUrl = defaultApiBaseUrl;

  final String? Function() tokenProvider;
  final void Function() onUnauthorized;
  final http.Client _http = http.Client();

  Future<dynamic> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);
  Future<dynamic> post(String path, Map<String, dynamic> body) => _send('POST', path, body: body);
  Future<dynamic> put(String path, Map<String, dynamic> body) => _send('PUT', path, body: body);
  Future<dynamic> patch(String path, Map<String, dynamic> body) => _send('PATCH', path, body: body);

  ApiException _unreachable() => ApiException(0, 'NETWORK',
      'Cannot reach the SmartSpend server at $baseUrl. Is the backend running? Check the server address (⚙).');

  Future<dynamic> _send(String method, String path,
      {Map<String, String>? query, Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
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
      throw _unreachable();
    } on http.ClientException {
      throw _unreachable();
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
