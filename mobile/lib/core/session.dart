// Who is signed in, the unread count, the theme, and the messages the sign-in screen shows after a sign-out.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/client.dart';

class Session extends ChangeNotifier {
  Session(this.api, this.prefs) {
    api.onUnauthorized = _onUnauthorized;
  }

  final Api api;
  final SharedPreferences prefs;

  Json? user;
  int unread = 0;
  bool ready = false;

  /// Set when the bank can't be reached while a session is still stored.
  String? offline;

  /// Shown once on the sign-in screen (signed out, session expired, password changed).
  String? notice;

  /// A deep link that arrived while signed out; opened after sign-in.
  String? pendingRoute;

  /// Set by a fresh sign-in; Home reads and clears it.
  bool freshSignIn = false;

  /// Set when an account was just opened; Home shows a welcome message once.
  bool welcome = false;

  bool get signedIn => user != null;
  String get userId => user?['id']?.toString() ?? '';
  String get name => user?['name']?.toString() ?? '';
  String get email => user?['email']?.toString() ?? '';
  Json get prefsMap => (user?['prefs'] as Map?)?.cast<String, dynamic>() ?? const {};
  int get perTxnLimit => (user?['perTxnLimit'] as num?)?.round() ?? 500000;
  int get dailyLimit => (user?['dailyLimit'] as num?)?.round() ?? 1000000;

  ThemeMode get themeMode {
    switch (prefsMap['theme']) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.light;
    }
  }

  /// The email of the last person who signed in on this device.
  String get lastEmail => prefs.getString('bs_last_email') ?? '';

  Future<void> init() async {
    if (api.hasToken) await refresh();
    ready = true;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (!api.hasToken) {
      user = null;
      notifyListeners();
      return;
    }
    try {
      final r = await api.get<Json>('/me');
      user = r.m('user');
      unread = r.i('unreadNotifications');
      offline = null;
    } on ApiError catch (e) {
      // 401s are handled by onUnauthorized; anything else means the bank couldn't be reached, so keep the session.
      if (e.status != 401) offline = e.message;
    }
    notifyListeners();
  }

  void signIn(String token, Json u, {bool fresh = true}) {
    api.token = token;
    user = u;
    notice = null;
    offline = null;
    if (fresh) {
      freshSignIn = true;
      final e = u['email']?.toString() ?? '';
      if (e.isNotEmpty) prefs.setString('bs_last_email', e);
    }
    notifyListeners();
    refresh();
  }

  void setUser(Json u) {
    user = u;
    notifyListeners();
  }

  void setNotice(String? n) {
    notice = n;
    notifyListeners();
  }

  void setUnread(int n) {
    unread = n;
    notifyListeners();
  }

  Future<void> signOut([String? reason]) async {
    try {
      await api.post<dynamic>('/auth/logout');
    } catch (_) {/* ignore */}
    api.token = null;
    user = null;
    notice = reason;
    notifyListeners();
  }

  /// Forgets the session locally (playground reset signs everyone out on the server).
  void dropSession([String? reason]) {
    api.token = null;
    user = null;
    notice = reason;
    notifyListeners();
  }

  void _onUnauthorized(ApiError e) {
    if (user == null && !api.hasToken) return;
    api.token = null;
    user = null;
    if (e.code == 'SESSION_EXPIRED') notice = e.message;
    notifyListeners();
  }
}
