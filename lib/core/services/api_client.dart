import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants/api_config.dart';
import '../errors/app_exception.dart';
import 'debug_log.dart';

/// Talks JSON to the EduTrack backend and adds the JWT to every request.
///
/// Throws [NetworkException] when the server can't be reached, and
/// [ApiException] (with the server's message) for any error reply.
/// When a logged-in request gets 401, [onUnauthorized] is called so the
/// app can log the user out (e.g. Admin turned their access off).
class ApiClient {
  ApiClient({
    this.baseUrl = ApiConfig.defaultBaseUrl,
    http.Client? httpClient,
    this.timeout = ApiConfig.timeout,
  }) : _http = httpClient ?? http.Client();

  /// Can be changed at runtime (Debug screen → Server address).
  String baseUrl;
  final Duration timeout;
  final http.Client _http;

  /// The JWT of the logged-in user, or null.
  String? token;

  /// Main admin only: work inside this department instead of their own
  /// (sent as "X-Department-Id"; the server ignores it for everyone else).
  int? departmentOverride;

  void Function(String message)? onUnauthorized;

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body, Duration? wait]) =>
      send('POST', path, body: body, wait: wait);

  Future<dynamic> put(String path, [Object? body]) =>
      send('PUT', path, body: body);

  Future<dynamic> patch(String path, [Object? body]) =>
      send('PATCH', path, body: body);

  Future<dynamic> delete(String path) => send('DELETE', path);

  Future<dynamic> send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    Duration? wait,
  }) async {
    final limit = wait ?? timeout;
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    if (ApiConfig.apiKey.isNotEmpty) {
      request.headers['X-API-Key'] = ApiConfig.apiKey;
    }
    final sentToken = token;
    if (sentToken != null) {
      request.headers['Authorization'] = 'Bearer $sentToken';
    }
    final dept = departmentOverride;
    if (dept != null) request.headers['X-Department-Id'] = '$dept';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final log = DebugLog.instance;
    final watch = Stopwatch()..start();
    log.info('API', '→ $method $uri');

    final http.Response res;
    try {
      res = await http.Response.fromStream(
        await _http.send(request).timeout(limit),
      ).timeout(limit);
    } on TimeoutException {
      log.error(
        'API',
        '✗ $method $path timed out after ${limit.inSeconds}s. '
            'Server $baseUrl did not answer — wrong IP, or phone and '
            'computer are not on the same Wi-Fi, or firewall is blocking.',
      );
      throw const NetworkException(
        'The server is taking too long to answer. Please try again.',
      );
    } catch (e) {
      // ClientException, SocketException, HandshakeException, …
      log.error('API', '✗ $method $uri failed: $e');
      throw NetworkException(
        'Cannot reach the EduTrack server at $baseUrl. '
        'Check the server address (bug button) and Wi-Fi.',
      );
    }

    final decoded = res.body.isEmpty ? null : _tryDecode(res.body);
    final ms = watch.elapsedMilliseconds;
    if (res.statusCode >= 200 && res.statusCode < 300) {
      log.info('API', '← ${res.statusCode} $method $path (${ms}ms)');
      return decoded;
    }
    log.error(
      'API',
      '← ${res.statusCode} $method $path (${ms}ms): ${_short(res.body)}',
    );

    final message = decoded is Map && decoded['error'] is String
        ? decoded['error'] as String
        : 'Server error (${res.statusCode}).';
    // Only kick out if this token is still the current one.
    if (res.statusCode == 401 && sentToken != null && sentToken == token) {
      onUnauthorized?.call(message);
    }
    throw ApiException(res.statusCode, message);
  }

  static String _short(String body) =>
      body.length > 300 ? '${body.substring(0, 300)}…' : body;

  static dynamic _tryDecode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }
}
