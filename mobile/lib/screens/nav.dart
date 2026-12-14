// Navigation helpers: the shell's tab controller, pushing screens, deep-link paths and the
// scaffold every pushed screen uses.
import 'package:flutter/material.dart';

import '../ui/logo.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import 'accounts.dart';
import 'auth/forgot.dart';
import 'auth/register.dart';
import 'bills.dart';
import 'notifications.dart';
import 'playground.dart';
import 'profile.dart';
import 'recipients.dart';
import 'statements.dart';
import 'support.dart';
import 'transactions.dart';
import 'whats_new.dart';

/// What to prefill on Send money.
class TransferArgs {
  const TransferArgs({this.fromAccountId, this.recipientId, this.amount, this.own = false});
  final String? fromAccountId;
  final String? recipientId;
  final String? amount;
  final bool own;
}

enum ShellTab { home, accounts, send, cards }

/// The bottom-bar tab on show, and the prefill for a fresh Send money form.
class ShellController extends ChangeNotifier {
  ShellTab tab = ShellTab.home;
  TransferArgs transferArgs = const TransferArgs();
  int transferGen = 0;
  int homeGen = 0;

  void go(ShellTab t, {TransferArgs? transfer, bool freshTransfer = false}) {
    if (t == ShellTab.send && (transfer != null || freshTransfer || tab != ShellTab.send)) {
      transferArgs = transfer ?? const TransferArgs();
      transferGen++;
    }
    tab = t;
    notifyListeners();
  }
}

final shell = ShellController();

/// Closes any pushed screens and shows a tab.
void goTab(BuildContext context, ShellTab t, {TransferArgs? transfer}) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  shell.go(t, transfer: transfer, freshTransfer: t == ShellTab.send);
}

void openTransfer(BuildContext context, [TransferArgs args = const TransferArgs()]) => goTab(context, ShellTab.send, transfer: args);

Future<T?> push<T>(BuildContext context, Widget screen, String name) =>
    Navigator.of(context).push<T>(MaterialPageRoute(settings: RouteSettings(name: name), builder: (_) => screen));

class ScreenSpec {
  const ScreenSpec(this.builder, {this.public = false});
  final WidgetBuilder builder;
  final bool public;
}

/// Screens a deep link can open.
ScreenSpec? screenForPath(Uri uri) {
  final q = uri.queryParameters;
  final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  final first = segs.isEmpty ? '' : segs.first;
  switch (first) {
    case 'transactions':
      return ScreenSpec((_) => TransactionsScreen(openId: q['open'], accountId: q['accountId']));
    case 'recipients':
      return ScreenSpec((_) => RecipientsScreen(add: q['add'] == '1'));
    case 'bills':
      return ScreenSpec((_) => BillsScreen(tab: q['tab'] ?? 'pay'));
    case 'statements':
      return ScreenSpec((_) => StatementsScreen(accountId: q['account']));
    case 'notifications':
      return ScreenSpec((_) => const NotificationsScreen());
    case 'support':
      return segs.length > 1 ? ScreenSpec((_) => TicketScreen(id: segs[1])) : ScreenSpec((_) => const SupportScreen());
    case 'profile':
      return ScreenSpec((_) => const ProfileScreen());
    case 'settings':
      return ScreenSpec((_) => const SettingsScreen());
    case 'accounts':
      return segs.length > 1 ? ScreenSpec((_) => AccountDetailScreen(id: segs[1])) : ScreenSpec((_) => const _TabRedirect(ShellTab.accounts));
    case 'transfer':
      return ScreenSpec((_) => _TabRedirect(ShellTab.send, transfer: TransferArgs(fromAccountId: q['from'], recipientId: q['to'], amount: q['amount'], own: q['type'] == 'own')));
    case 'cards':
      return ScreenSpec((_) => const _TabRedirect(ShellTab.cards));
    case 'home':
    case 'dashboard':
      return ScreenSpec((_) => const _TabRedirect(ShellTab.home));
    case 'playground':
      return ScreenSpec((_) => PlaygroundScreen(resetOnOpen: q['reset'] == '1'), public: true);
    case 'whats-new':
      return ScreenSpec((_) => const WhatsNewScreen(), public: true);
    case 'register':
      return ScreenSpec((_) => const RegisterScreen(), public: true);
    case 'forgot-password':
      return ScreenSpec((_) => const ForgotScreen(), public: true);
  }
  return null;
}

class _TabRedirect extends StatefulWidget {
  const _TabRedirect(this.tab, {this.transfer});
  final ShellTab tab;
  final TransferArgs? transfer;

  @override
  State<_TabRedirect> createState() => _TabRedirectState();
}

class _TabRedirectState extends State<_TabRedirect> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) goTab(context, widget.tab, transfer: widget.transfer);
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox.shrink());
}

/// Scaffold for pushed screens: a white bar with the back button and the brand, then the page.
class BsScaffold extends StatelessWidget {
  const BsScaffold({super.key, required this.title, required this.body, this.testId, this.actions = const [], this.floating});
  final String title;
  final Widget body;
  final String? testId;
  final List<Widget> actions;
  final Widget? floating;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop()
            ? Tid.tap('nav-back', child: IconButton(tooltip: 'Back', icon: Icon(Icons.arrow_back_rounded, color: p.ink), onPressed: () => Navigator.of(context).maybePop()))
            : null,
        titleSpacing: Navigator.of(context).canPop() ? 0 : 16,
        title: Semantics(
          label: '$title, Bug Syndicate',
          excludeSemantics: true,
          child: const Row(mainAxisSize: MainAxisSize.min, children: [LogoMark(size: 26), SizedBox(width: 8), Wordmark(size: 16)]),
        ),
        actions: actions,
      ),
      floatingActionButton: floating,
      body: testId == null ? body : Tid.box(testId!, child: body),
    );
  }
}
