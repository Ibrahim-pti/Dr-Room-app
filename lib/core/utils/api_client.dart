import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

/// Thrown when the server rejects the stored token. Callers that want to react
/// (rather than just show an error) can catch this specifically.
class UnauthorizedException implements Exception {
  final String message;
  const UnauthorizedException([this.message = 'Session expired']);

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._();

  static String get baseUrl => AppConfig.baseUrl;
  static String get storageUrl => AppConfig.storageUrl;

  static String getImageUrl(String? path) {
    if (path == null || path.trim().isEmpty) return '';
    final trimmed = path.trim();
    final origin = AppConfig.baseUrl.replaceAll(RegExp(r'/api/?$'), '');

    if (trimmed.contains('localhost') || trimmed.contains('127.0.0.1') || trimmed.contains('10.0.2.2')) {
      return trimmed.replaceFirst(RegExp(r'^https?://(localhost|127\.0\.0\.1|10\.0\.2\.2)(:\d+)?'), origin);
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) return trimmed;
    if (trimmed.startsWith('assets/')) return trimmed;
    
    final cleanPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    // Handle the case where path already contains /storage
    if (cleanPath.startsWith('/storage')) {
        return '$origin$cleanPath';
    }
    return '$origin/storage$cleanPath';
  }

  static ImageProvider? getImageProvider(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final trimmed = path.trim();
    if (trimmed.startsWith('assets/')) {
      return AssetImage(trimmed);
    }
    if (trimmed.startsWith('/') && !trimmed.startsWith('/storage') && !trimmed.startsWith('/profiles')) {
      try {
        final file = File(trimmed);
        if (file.existsSync()) {
          return FileImage(file);
        }
      } catch (_) {}
    }
    final url = getImageUrl(trimmed);
    if (url.isEmpty) return null;
    return NetworkImage(url);
  }

  /// Invoked when any request comes back 401 so the app can clear its session
  /// and send the user back to login. Wired up in main().
  static void Function()? onUnauthorized;

  /// Cached [SharedPreferences] instance — avoids the async overhead of
  /// [SharedPreferences.getInstance] on every single API call.
  static SharedPreferences? _prefs;

  static Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  static Future<bool> hasAuthToken() async {
    final prefs = await _getPrefs();
    final token = prefs.getString('auth_token');
    return token != null && token.trim().isNotEmpty;
  }

  static String? _activeLocale;

  static String get activeLocale => normalizeLocale(_activeLocale ?? 'ckb');

  static String normalizeLocale(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    if (cleaned.startsWith('kmr') || cleaned.startsWith('bdn')) return 'kmr';
    if (cleaned.startsWith('ar')) return 'ar';
    if (cleaned.startsWith('en')) return 'en';
    if (cleaned.startsWith('ckb') || cleaned.startsWith('ku')) return 'ckb';
    return 'ckb';
  }

  static Future<void> setActiveLocale(String? localeCode, {bool syncBackend = false}) async {
    final normalized = normalizeLocale(localeCode);
    _activeLocale = normalized;
    final prefs = await _getPrefs();
    await prefs.setString('locale', normalized);
    if (syncBackend) {
      await syncLocaleToBackend(normalized);
    }
  }

  static Future<void> syncLocaleToBackend([String? localeCode]) async {
    try {
      final prefs = await _getPrefs();
      final token = prefs.getString('auth_token');
      if (token == null || token.isEmpty) return;
      final normalized = normalizeLocale(localeCode ?? activeLocale);
      await put('/profile', body: {'locale': normalized});
    } catch (_) {}
  }

  static Future<Map<String, String>> _getHeaders() async {
    final prefs = await _getPrefs();
    final token = prefs.getString('auth_token');
    final stored = _activeLocale ?? prefs.getString('locale') ?? prefs.getString('easy_localization') ?? 'ckb';
    final lang = normalizeLocale(stored);
    _activeLocale ??= lang;

    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Accept-Language': lang,
      'X-App-Locale': lang,
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }


  /// Endpoints where a 401 means "wrong credentials", not "session expired".
  ///
  /// Signing in with a wrong password answers 401 as well, and routing that
  /// through [onUnauthorized] would reset the whole app back to a blank login
  /// screen instead of letting the screen show the server's message.
  static const Set<String> _publicAuthEndpoints = {
    '/login',
    '/login-otp',
    '/register',
    '/verify-otp',
    '/resend-otp',
    '/forgot-password',
    '/reset-password',
  };

  static bool _isPublicAuthEndpoint(String endpoint) {
    final path = endpoint.split('?').first;
    return _publicAuthEndpoints.contains(path);
  }

  /// Runs [request], enforcing the shared timeout and handling token expiry.
  ///
  /// On 401 the stored credentials are cleared and [onUnauthorized] fires
  /// before the exception propagates, so a stale token can't leave the app in
  /// a state where every subsequent call silently fails. [_publicAuthEndpoints]
  /// are exempt — there a 401 is handed back to the caller as an ordinary
  /// response.
  static Future<http.Response> _send(
    String endpoint,
    Future<http.Response> Function(Map<String, String> headers) request,
  ) async {
    final headers = await _getHeaders();
    final hadAuth = headers.containsKey('Authorization') &&
        (headers['Authorization'] ?? '').isNotEmpty;

    final response = await request(headers).timeout(
      AppConfig.requestTimeout,
      onTimeout: () => throw TimeoutException(
        'The server took too long to respond.',
        AppConfig.requestTimeout,
      ),
    );

    if (response.statusCode == 401 && !_isPublicAuthEndpoint(endpoint)) {
      // Only clear session and kick user out if an actual token was sent and rejected.
      // Unauthenticated requests (e.g. guest calls or startup races) must never bounce to login.
      if (hadAuth) {
        final prefs = await _getPrefs();
        final currentToken = prefs.getString('auth_token');
        if (currentToken != null &&
            currentToken.isNotEmpty &&
            headers['Authorization'] == 'Bearer $currentToken') {
          await _clearSession();
          onUnauthorized?.call();
        }
      }
      throw const UnauthorizedException();
    }

    return response;
  }

  static Future<void> _clearSession() async {
    final prefs = await _getPrefs();
    for (final key in const [
      'auth_token',
      'user_role',
      'user_name',
      'user_phone',
      'user_profile_image',
      'profile_image',
      'user_dob',
      'saved_user_addresses',
      'submitted_feedback_survey_ids_v1',
      'dr_room_pharmacy_cart_v1',
      'dr_room_core_cart_items_v1',
      'dr_room_core_cart_service_type_v1',
      'dr_room_core_cart_extra_fee_v1',
      'user_health_gender',
      'user_health_blood_type',
      'user_health_age',
      'payment_methods',
      'transactions',
      'is_admin',
      'ai_medicine_scans',
    ]) {
      await prefs.remove(key);
    }
  }

  static Uri _uri(String endpoint) {
    final rawUri = Uri.parse('$baseUrl$endpoint');
    final params = Map<String, String>.from(rawUri.queryParameters);
    if (!params.containsKey('lang') && !params.containsKey('locale')) {
      params['lang'] = activeLocale;
      return rawUri.replace(queryParameters: params);
    }
    return rawUri;
  }

  static Future<http.Response> get(String endpoint) =>
      _send(endpoint, (headers) => http.get(_uri(endpoint), headers: headers));

  static Future<http.Response> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) =>
      _send(endpoint, (headers) => http.post(
            _uri(endpoint),
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          ));

  static Future<http.Response> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) =>
      _send(endpoint, (headers) => http.put(
            _uri(endpoint),
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          ));

  static Future<http.Response> patch(
    String endpoint, {
    Map<String, dynamic>? body,
  }) =>
      _send(endpoint, (headers) => http.patch(
            _uri(endpoint),
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          ));

  static Future<http.Response> delete(
    String endpoint, {
    Map<String, dynamic>? body,
  }) =>
      _send(endpoint, (headers) => http.delete(
            _uri(endpoint),
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          ));

  static Future<http.Response> uploadMultipart(
    String endpoint, {
    String method = 'POST',
    Map<String, String>? fields,
    String? fileField,
    String? filePath,
    Map<String, String>? files,
  }) async {
    final prefs = await _getPrefs();
    final token = prefs.getString('auth_token');
    final hadAuth = token != null && token.isNotEmpty;
    final lang = activeLocale;

    final uri = _uri(endpoint);
    final request = http.MultipartRequest(method, uri);

    request.headers.addAll({
      'Accept': 'application/json',
      'Accept-Language': lang,
      'X-App-Locale': lang,
      if (hadAuth) 'Authorization': 'Bearer $token',
    });

    if (fields != null) {
      request.fields.addAll(fields);
    }

    if (fileField != null && filePath != null && filePath.isNotEmpty) {
      request.files.add(await http.MultipartFile.fromPath(fileField, filePath));
    }

    if (files != null) {
      for (final entry in files.entries) {
        if (entry.value.isNotEmpty) {
          request.files.add(
            await http.MultipartFile.fromPath(entry.key, entry.value),
          );
        }
      }
    }

    final streamedResponse = await request.send().timeout(
      AppConfig.requestTimeout,
      onTimeout: () => throw TimeoutException(
        'The server took too long to respond.',
        AppConfig.requestTimeout,
      ),
    );
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 401 && !_isPublicAuthEndpoint(endpoint)) {
      if (hadAuth) {
        final currentToken = prefs.getString('auth_token');
        if (currentToken != null && currentToken == token) {
          await _clearSession();
          onUnauthorized?.call();
        }
      }
      throw const UnauthorizedException();
    }

    return response;
  }
}