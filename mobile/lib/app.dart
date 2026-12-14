// App root: theme, session gate, navigation and deep links (bugsyndicate://app/<path>, e.g.
// bugsyndicate://app/transactions?open=BGS20001234).
import 'package:flutter/material.dart';

import 'api/client.dart';
import 'core/scope.dart';
import 'core/session.dart';
import 'screens/auth/login.dart';
import 'screens/nav.dart';
import 'screens/shell.dart';
import 'ui/logo.dart';
import 'ui/theme.dart';
import 'ui/tid.dart';
import 'ui/widgets.dart';

final navKey = GlobalKey<NavigatorState>();
final _lightTheme = buildTheme(Palette.light);
final _darkTheme = buildTheme(Palette.night);

class BugSyndicateApp extends StatefulWidget {
  const BugSyndicateApp({super.key, required this.api, required this.session, required this.toaster});
  final Api api;
  final Session session;
  final Toaster toaster;

  @override
  State<BugSyndicateApp> createState() => _BugSyndicateAppState();
}

class _BugSyndicateAppState extends State<BugSyndicateApp> {
  bool _wasSignedIn = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  void _onSession() {
    final now = widget.session.signedIn;
    if (now != _wasSignedIn) {
      _wasSignedIn = now;
      // Signing in or out always lands on the root: Home, or the sign-in screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = navKey.currentState;
        if (nav == null) return;
        nav.popUntil((r) => r.isFirst);
        final pending = widget.session.pendingRoute;
        if (now && pending != null) {
          widget.session.pendingRoute = null;
          nav.pushNamed(pending);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) => MaterialApp(
        title: 'Bug Syndicate',
        debugShowCheckedModeBanner: false,
        navigatorKey: navKey,
        theme: _lightTheme,
        darkTheme: _darkTheme,
        themeMode: widget.session.signedIn ? widget.session.themeMode : ThemeMode.light,
        builder: (context, child) => AppScope(
          api: widget.api,
          session: widget.session,
          toaster: widget.toaster,
          child: ToastHost(toaster: widget.toaster, child: child ?? const SizedBox.shrink()),
        ),
        home: const RootGate(),
        onGenerateRoute: (settings) {
          final name = settings.name ?? '/';
          if (name == '/' || name.isEmpty) return null;
          return MaterialPageRoute(settings: settings, builder: (_) => DeepLinkGate(location: name));
        },
        onUnknownRoute: (settings) => MaterialPageRoute(settings: settings, builder: (_) => const NotFoundScreen()),
      ),
    );
  }
}

/// Sign-in screen, Home, or the offline notice, depending on the session.
class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.ready) return const Splash();
        if (!session.signedIn && session.offline != null && session.api.hasToken) return const OfflineScreen();
        if (!session.signedIn) return const LoginScreen();
        return const AppShell();
      },
    );
  }
}

/// Opens a deep link once the session is known; signed-out links wait until after sign-in.
class DeepLinkGate extends StatelessWidget {
  const DeepLinkGate({super.key, required this.location});
  final String location;

  @override
  Widget build(BuildContext context) {
    final session = context.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.ready) return const Splash();
        final open = screenForPath(normalizeDeepLink(location));
        if (open == null) return const NotFoundScreen();
        if (open.public || session.signedIn) return open.builder(context);
        session.pendingRoute = location;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (Navigator.of(context).canPop()) Navigator.of(context).pop();
        });
        return const Splash();
      },
    );
  }
}

/// Turns what the platform hands over ("/transactions?open=…", or a full "bugsyndicate://app/…" link)
/// into an app path. The host part of a bugsyndicate:// link is ignored, so "bugsyndicate://app/cards"
/// and "bugsyndicate:///cards" both open Cards.
Uri normalizeDeepLink(String location) {
  var uri = Uri.tryParse(location) ?? Uri(path: '/');
  final segs = <String>[...uri.pathSegments.where((x) => x.isNotEmpty)];
  if (uri.scheme == 'bugsyndicate' && uri.host.isNotEmpty && uri.host != 'app') segs.insert(0, uri.host);
  if (segs.isNotEmpty && segs.first == 'app') segs.removeAt(0);
  if (segs.isEmpty && uri.queryParameters.containsKey('open')) segs.add('transactions');
  return Uri(path: '/${segs.join('/')}', queryParameters: uri.queryParameters.isEmpty ? null : uri.queryParameters);
}

class Splash extends StatelessWidget {
  const Splash({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Tid.box(
          'app-loading',
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const LogoMark(size: 64),
              const SizedBox(height: 16),
              const Wordmark(size: 20),
              const SizedBox(height: 24),
              SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: context.pal.ink)),
            ]),
          ),
        ),
      );
}

class OfflineScreen extends StatefulWidget {
  const OfflineScreen({super.key});
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        child: Tid.box(
          'app-offline',
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Center(child: LogoMark(size: 56)),
              const SizedBox(height: 20),
              Text('We couldn’t reach the bank', textAlign: TextAlign.center, style: ts(24, FontWeight.w800, p.text)),
              const SizedBox(height: 8),
              Text('Check your connection and try again. You’re still signed in.', textAlign: TextAlign.center, style: ts(15, FontWeight.w500, p.text2, height: 1.45)),
              const SizedBox(height: 20),
              Btn('Try again', loading: _busy, testId: 'app-offline-retry', onPressed: () async {
                setState(() => _busy = true);
                await context.session.refresh();
                if (mounted) setState(() => _busy = false);
              }),
            ]),
          ),
        ),
      ),
    );
  }
}

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) => BsScaffold(
        title: 'Page not found',
        testId: 'not-found',
        body: ScreenBody(
          band: const Band(title: 'Page not found', subtitle: 'This page or action doesn’t exist.'),
          children: [
            Btn('Go to Home', testId: 'not-found-home', onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst)),
          ],
        ),
      );
}
