// Bug Syndicate ID: sign in inside a web page (a WebView), then hand the session back to the app.
// Automation has to switch into the web context and back, like the web app's sign-in popup window.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../api/client.dart';
import '../../core/scope.dart';
import '../../ui/theme.dart';
import '../../ui/tid.dart';

/// Lets Appium and browser devtools attach to in-app web pages.
Future<void> enableWebDebugging(WebViewController c) async {
  try {
    final platform = c.platform;
    if (platform is AndroidWebViewController) {
      await AndroidWebViewController.enableDebugging(true);
    } else if (platform is WebKitWebViewController) {
      await platform.setInspectable(true);
    }
  } catch (e) {
    debugPrint('web debugging not enabled: $e');
  }
}

class IdSignInScreen extends StatefulWidget {
  const IdSignInScreen({super.key});
  @override
  State<IdSignInScreen> createState() => _IdSignInScreenState();
}

class _IdSignInScreenState extends State<IdSignInScreen> {
  late final WebViewController _web;
  Json? _challenge;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFBFAF6))
      ..addJavaScriptChannel('BugSyndicateID', onMessageReceived: (m) => _onMessage(m.message))
      ..loadFlutterAsset('assets/web/id.html');
    enableWebDebugging(_web);
  }

  Future<void> _js(String code) async {
    try {
      await _web.runJavaScript(code);
    } catch (_) {/* page gone */}
  }

  Future<void> _onMessage(String raw) async {
    Map msg;
    try {
      msg = jsonDecode(raw) as Map;
    } catch (_) {
      return;
    }
    final api = context.api;
    switch (msg['type']) {
      case 'login':
        try {
          final r = await api.post<Json>('/auth/login', {'email': msg['email'] ?? '', 'password': msg['password'] ?? ''});
          if (r.b('otpRequired') && r['challenge'] != null) {
            _challenge = r.m('challenge');
            await _js('window.bsid.otp(${jsonEncode(_challenge!.s('sentTo'))})');
          } else {
            _finish(r);
          }
        } catch (e) {
          await _js('window.bsid.error(${jsonEncode(splitError(e).message)})');
        }
      case 'verify':
        final ch = _challenge;
        if (ch == null) return;
        try {
          final r = await api.post<Json>('/auth/login/verify', {'challengeId': ch['id'], 'code': msg['code'] ?? ''});
          _finish(r);
        } on ApiError catch (e) {
          if (e.code == 'OTP_LOCKED' || e.code == 'CHALLENGE_GONE') {
            _challenge = null;
            await _js('window.bsid.reset(${jsonEncode(e.message)})');
          } else {
            await _js('window.bsid.otpError(${jsonEncode(e.message)})');
          }
        }
    }
  }

  void _finish(Json r) {
    if (!mounted) return;
    Navigator.of(context).pop<Json>({'token': r.s('token'), 'user': r.m('user')});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Tid.tap('id-close', child: IconButton(tooltip: 'Close', icon: Icon(Icons.close_rounded, color: p.ink), onPressed: () => Navigator.of(context).pop())),
        title: const Text('Bug Syndicate ID'),
      ),
      body: Tid.box('id-webview', child: WebViewWidget(controller: _web)),
    );
  }
}
