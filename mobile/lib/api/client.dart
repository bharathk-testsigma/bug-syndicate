// HTTP client for the Bug Syndicate API: the same server the web app uses in its real-server mode
// (Netlify Function + Postgres). Each install gets its own isolated sandbox through the X-Sandbox header,
// so a tester's data never mixes with anyone else's.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const defaultApiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://bug-syndicate.netlify.app/api');
const networkMessage = 'We couldn’t reach the bank. Check your connection and try again.';
const serverMessage = 'Something went wrong on our side. Please try again.';

class ApiError implements Exception {
  ApiError(this.code, this.message, this.status, {this.field, this.data});
  final String code;
  final String message;
  final int status;
  final String? field;
  final dynamic data;

  bool get isOtp => code.startsWith('OTP_');

  @override
  String toString() => 'ApiError($code, $status): $message';
}

typedef Json = Map<String, dynamic>;

class Api {
  Api(this._prefs) {
    _sandbox = _prefs.getString(_sandboxKey) ?? _newSandbox();
    _prefs.setString(_sandboxKey, _sandbox);
    _token = _prefs.getString(_tokenKey);
    _base = _prefs.getString(_baseKey) ?? defaultApiBase;
  }

  static const _sandboxKey = 'bs.sandbox';
  static const _tokenKey = 'bs.token';
  static const _baseKey = 'bs.apiBase';

  final SharedPreferences _prefs;
  late String _sandbox;
  late String _base;
  String? _token;
  http.Client _http = http.Client();

  /// Called when a protected call comes back 401 (signed out, session expired).
  void Function(ApiError error)? onUnauthorized;

  /// Every call, newest first, for the playground's log on this device.
  final List<String> callLog = [];

  String get sandbox => _sandbox;
  String get base => _base;
  String? get token => _token;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  static String _newSandbox() {
    final r = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final id = List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
    return 'sb_m$id${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
  }

  set token(String? t) {
    _token = t;
    if (t == null || t.isEmpty) {
      _prefs.remove(_tokenKey);
    } else {
      _prefs.setString(_tokenKey, t);
    }
  }

  /// Points the app at another server (staging, a local test server). Keeps the sandbox.
  Future<void> setBase(String url) async {
    _base = url.trim().replaceAll(RegExp(r'/+$'), '');
    await _prefs.setString(_baseKey, _base);
  }

  Future<void> resetBase() async {
    _base = defaultApiBase;
    await _prefs.remove(_baseKey);
  }

  /// Starts a brand new sandbox for this install (a fresh copy of the seed data on the server).
  Future<void> newSandbox() async {
    _sandbox = _newSandbox();
    await _prefs.setString(_sandboxKey, _sandbox);
  }

  Future<T> get<T>(String path, {Map<String, Object?>? query}) => call<T>('GET', path, query: query);
  Future<T> post<T>(String path, [Object? body]) => call<T>('POST', path, body: body);
  Future<T> patch<T>(String path, [Object? body]) => call<T>('PATCH', path, body: body);
  Future<T> put<T>(String path, [Object? body]) => call<T>('PUT', path, body: body);
  Future<T> delete<T>(String path) => call<T>('DELETE', path);

  Future<T> call<T>(String method, String path, {Object? body, Map<String, Object?>? query}) async {
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) q[k] = v.toString();
    });
    final uri = Uri.parse('$_base$path').replace(queryParameters: q.isEmpty ? null : q);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'X-Sandbox': _sandbox,
      if (hasToken) 'Authorization': 'Bearer $_token',
    };
    final started = DateTime.now();
    http.Response res;
    try {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      final streamed = await _http.send(req).timeout(const Duration(seconds: 45));
      res = await http.Response.fromStream(streamed).timeout(const Duration(seconds: 45));
    } catch (_) {
      _log(method, path, 0, started);
      // A dropped connection can leave the client unusable; start over with a fresh one.
      _http.close();
      _http = http.Client();
      throw ApiError('NETWORK', networkMessage, 0);
    }
    _log(method, path, res.statusCode, started);
    if (res.headers['x-simulated'] == 'network') throw ApiError('NETWORK', networkMessage, 0);

    dynamic payload;
    try {
      payload = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      payload = null;
    }
    if (res.statusCode >= 400 || payload is! Map || payload['error'] != null) {
      final e = payload is Map && payload['error'] is Map ? payload['error'] as Map : const {'code': 'SERVER_ERROR', 'message': serverMessage};
      final err = ApiError(
        (e['code'] ?? 'SERVER_ERROR').toString(),
        (e['message'] ?? serverMessage).toString(),
        res.statusCode,
        field: e['field']?.toString(),
        data: e['data'],
      );
      if (res.statusCode == 401 && path != '/auth/login') onUnauthorized?.call(err);
      throw err;
    }
    return StatusMemory.steady(payload['data']) as T;
  }

  void _log(String method, String path, int status, DateTime started) {
    final ms = DateTime.now().difference(started).inMilliseconds;
    callLog.insert(0, '${started.toIso8601String().substring(11, 19)}  $method $path  ${status == 0 ? 'NET' : status}  ${ms}ms');
    if (callLog.length > 100) callLog.removeRange(100, callLog.length);
  }
}

/// Keeps transaction status steady between screens, so lists don't flicker while a payment settles.
class StatusMemory {
  static final Map<String, String> _seen = {};

  static dynamic steady(dynamic x, [int depth = 0]) {
    if (depth > 4 || x == null) return x;
    if (x is List) {
      for (final v in x) {
        steady(v, depth + 1);
      }
      return x;
    }
    if (x is Map) {
      final id = x['id'];
      final status = x['status'];
      if (id is String && id.startsWith('BGS') && status is String && x.containsKey('direction')) {
        final before = _seen[id];
        if (before == 'pending') {
          x['status'] = 'pending';
        } else {
          _seen[id] = status;
        }
      }
      for (final v in x.values) {
        if (v is Map || v is List) steady(v, depth + 1);
      }
    }
    return x;
  }
}

/// Small typed helpers over decoded JSON.
extension JsonX on Map {
  String s(String k, [String d = '']) => this[k]?.toString() ?? d;
  int i(String k, [int d = 0]) {
    final v = this[k];
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse('${v ?? ''}') ?? d;
  }

  bool b(String k) => this[k] == true;
  Map<String, dynamic> m(String k) => (this[k] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
  List<Map<String, dynamic>> l(String k) =>
      ((this[k] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
}

extension FirstOrNoneX<T> on Iterable<T> {
  /// The first element, or null when empty.
  T? get firstOrNone {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }
}
