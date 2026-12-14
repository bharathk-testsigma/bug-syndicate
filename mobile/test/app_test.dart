import 'package:bug_syndicate/api/client.dart';
import 'package:bug_syndicate/app.dart';
import 'package:bug_syndicate/core/session.dart';
import 'package:bug_syndicate/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Session> _session(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final api = Api(p);
  final s = Session(api, p);
  await s.init();
  return s;
}

void main() {
  testWidgets('signed out, the app opens on Sign in with the test-id controls', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = await _session({});
    await tester.pumpWidget(BugSyndicateApp(api: s.api, session: s, toaster: Toaster()));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsWidgets);
    for (final id in ['login-email', 'login-password', 'login-submit', 'login-id', 'login-register-link', 'login-forgot-link', 'login-use-avery', 'login-use-leo', 'login-playground-link']) {
      expect(find.byKey(ValueKey(id)), findsOneWidget, reason: id);
    }
  });

  testWidgets('empty sign-in shows both field errors', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = await _session({});
    await tester.pumpWidget(BugSyndicateApp(api: s.api, session: s, toaster: Toaster()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
  });

  testWidgets('the last email used on this device is filled in', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = await _session({'bs_last_email': 'avery@bugsyndicate.test'});
    await tester.pumpWidget(BugSyndicateApp(api: s.api, session: s, toaster: Toaster()));
    await tester.pumpAndSettle();
    expect(find.text('avery@bugsyndicate.test'), findsWidgets);
  });

  testWidgets('picking a test customer fills email and password', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = await _session({});
    await tester.pumpWidget(BugSyndicateApp(api: s.api, session: s, toaster: Toaster()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login-use-paige')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login-use-paige')));
    await tester.pumpAndSettle();
    expect(find.text('paige@bugsyndicate.test'), findsWidgets);
  });
}
