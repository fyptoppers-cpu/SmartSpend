import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'models.dart';

enum SessionStatus { loading, signedOut, signedIn }

/// Holds the logged-in user and the JWT (stored in the Android Keystore via
/// flutter_secure_storage, SRDS Fig 5.4). Logout = forget the token.
class Session extends ChangeNotifier {
  /// [httpClient] is for tests (a fake server); the app uses the default client.
  Session({http.Client? httpClient}) {
    api = ApiClient(tokenProvider: () => _token, onUnauthorized: _expire, httpClient: httpClient);
  }

  static const _tokenKey = 'smartspend_token';

  /// Address the user chose on purpose in the ⚙ dialog (v0.3.0+).
  static const _serverKey = 'smartspend_server_url_v2';

  /// Address saved by builds before v0.3.0 (usually a laptop IP or localhost).
  /// Release builds ignore and delete it so the cloud default wins; debug builds still use it.
  static const _legacyServerKey = 'smartspend_server_url';
  final _storage = const FlutterSecureStorage();
  late final ApiClient api;

  String? _token;
  AppUser? user;
  SessionStatus status = SessionStatus.loading;
  String? notice; // e.g. "Session expired" shown once on the login screen

  /// True while restore() waits for a sleeping server to wake up.
  bool waking = false;

  bool get isAdmin => user?.role == 'ADMIN';

  String get serverUrl => api.baseUrl;

  /// Saves the backend address on the phone. [url] must already be normalized.
  /// Saving the default address removes the override, so the app follows the default.
  Future<void> setServerUrl(String url) async {
    api.baseUrl = url;
    notice = null;
    try {
      if (url == defaultApiBaseUrl) {
        await _storage.delete(key: _serverKey);
      } else {
        await _storage.write(key: _serverKey, value: url);
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _loadServerUrl() async {
    try {
      var saved = normalizeServerUrl(await _storage.read(key: _serverKey));
      final legacy = normalizeServerUrl(await _storage.read(key: _legacyServerKey));
      if (legacy != null) {
        if (kReleaseMode) {
          await _storage.delete(key: _legacyServerKey);
        } else {
          saved ??= legacy;
        }
      }
      if (saved != null) api.baseUrl = saved;
    } catch (_) {}
  }

  Future<void> restore() async {
    await _loadServerUrl();
    // A Render free-tier server sleeps when idle; GET /health wakes it (up to ~60 s).
    waking = true;
    notifyListeners();
    await api.wakeUp();
    waking = false;
    try {
      _token = await _storage.read(key: _tokenKey);
    } catch (_) {
      _token = null;
    }
    if (_token == null) {
      _set(SessionStatus.signedOut);
      return;
    }
    try {
      await refreshUser();
      _set(SessionStatus.signedIn);
    } on ApiException catch (e) {
      if (e.status == 0) {
        // server unreachable: keep the stored token so a later restart can still restore it
        notice = e.message;
        _token = null;
      } else {
        await _clear(); // token expired / user suspended
      }
      _set(SessionStatus.signedOut);
    }
  }

  Future<void> refreshUser() async {
    user = AppUser.fromJson(await api.get('/auth/me'));
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final res = await api.post('/auth/login', {'email': email, 'password': password});
    await _accept(res);
  }

  Future<void> register(String name, String email, String password) async {
    final res = await api.post('/auth/register', {'full_name': name, 'email': email, 'password': password});
    await _accept(res);
  }

  Future<void> logout() async {
    await _clear();
    _set(SessionStatus.signedOut);
  }

  Future<void> _accept(dynamic res) async {
    _token = res['access_token'] as String;
    await _storage.write(key: _tokenKey, value: _token);
    user = AppUser.fromJson(res['user'] as Map<String, dynamic>);
    notice = null;
    _set(SessionStatus.signedIn);
  }

  void _expire() {
    notice = 'Your session expired. Please log in again.';
    _clear();
    _set(SessionStatus.signedOut);
  }

  Future<void> _clear() async {
    _token = null;
    user = null;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
  }

  void _set(SessionStatus s) {
    status = s;
    notifyListeners();
  }
}
