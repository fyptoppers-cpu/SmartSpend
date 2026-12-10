import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// The SmartSpend backend on Render (HTTPS). Works on any phone and network.
const String cloudApiBaseUrl = 'https://smartspend-jc57.onrender.com';

/// Default server. Override for local testing with
/// `--dart-define=API_BASE_URL=http://10.0.2.2:8000` (emulator) or the laptop's IP.
/// Users can also change it in the app (⚙ Server address).
const String defaultApiBaseUrl =
    String.fromEnvironment('API_BASE_URL', defaultValue: cloudApiBaseUrl);

/// Auth POSTs whose timeout most likely means the Render server is still waking up.
const _wakeSensitivePaths = {'/auth/login', '/auth/register'};
const String wakingUpMessage = 'The server is waking up, please try again in a few seconds.';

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
  ApiClient({
    required this.tokenProvider,
    required this.onUnauthorized,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
    this.wakeTimeout = const Duration(seconds: 75),
  }) : _http = httpClient ?? http.Client();

  /// Backend address; changed at runtime from the saved server address.
  String baseUrl = defaultApiBaseUrl;

  final String? Function() tokenProvider;
  final void Function() onUnauthorized;
  final http.Client _http;

  /// Normal per-request timeout.
  final Duration timeout;

  /// Timeout for [wakeUp]: a sleeping Render free-tier server takes up to ~60 s to start.
  final Duration wakeTimeout;

  /// Calls GET /health with a long timeout so a sleeping server can start.
  /// Returns true if the server answered 200.
  Future<bool> wakeUp() async {
    try {
      final res = await _http.get(Uri.parse('$baseUrl/health')).timeout(wakeTimeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);
  Future<dynamic> post(String path, Map<String, dynamic> body) => _send('POST', path, body: body);
  Future<dynamic> put(String path, Map<String, dynamic> body) => _send('PUT', path, body: body);
  Future<dynamic> patch(String path, Map<String, dynamic> body) => _send('PATCH', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  ApiException _unreachable() => ApiException(0, 'NETWORK',
      'Cannot reach the SmartSpend server at $baseUrl. Is the backend running? Check the server address (⚙).');

  /// GET is retried once on a timeout or network error. POST/PUT/PATCH/DELETE are never
  /// retried automatically (client_ref already protects against duplicates; a retried DELETE
  /// whose first attempt did go through would show a confusing "not found").
  Future<dynamic> _send(String method, String path,
      {Map<String, String>? query, Map<String, dynamic>? body}) async {
    if (method != 'GET') return _sendOnce(method, path, query: query, body: body);
    try {
      return await _sendOnce(method, path, query: query, body: body);
    } on ApiException catch (e) {
      if (e.status != 0) rethrow; // a real HTTP answer: don't retry
      return _sendOnce(method, path, query: query, body: body);
    }
  }

  Future<dynamic> _sendOnce(String method, String path,
      {Map<String, String>? query, Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final request = http.Request(method, uri);
    request.headers['Content-Type'] = 'application/json';
    final token = tokenProvider();
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(request).timeout(timeout));
    } on TimeoutException {
      if (method == 'POST' && _wakeSensitivePaths.contains(path)) {
        throw ApiException(0, 'TIMEOUT', wakingUpMessage);
      }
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
