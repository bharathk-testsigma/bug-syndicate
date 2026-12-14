// Signed-in shell: top bar (brand, help, notifications, account menu), the current tab, and the bottom bar
// (Home, Accounts, Send, Cards, More), mirroring the web app's phone layout and its test ids.
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/scope.dart';
import '../ui/logo.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'accounts.dart';
import 'bills.dart';
import 'cards.dart';
import 'home.dart';
import 'nav.dart';
import 'notifications.dart';
import 'playground.dart';
import 'profile.dart';
import 'recipients.dart';
import 'statements.dart';
import 'support.dart';
import 'transactions.dart';
import 'transfer.dart';
import 'whats_new.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  @override
  void initState() {
    super.initState();
    shell.tab = ShellTab.home;
    shell.addListener(_changed);
  }

  @override
  void dispose() {
    shell.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Widget _body() {
    switch (shell.tab) {
      case ShellTab.home:
        return HomeTab(key: ValueKey('home-${shell.homeGen}'));
      case ShellTab.accounts:
        return const AccountsTab();
      case ShellTab.send:
        return TransferScreen(key: ValueKey('transfer-${shell.transferGen}'), args: shell.transferArgs);
      case ShellTab.cards:
        return const CardsTab();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final session = context.session;
    return PopScope(
      canPop: shell.tab == ShellTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.go(ShellTab.home);
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 12,
          title: Tid.tap(
            'brand-home',
            child: Semantics(
              label: 'Bug Syndicate home',
              button: true,
              excludeSemantics: true,
              child: InkWell(
                onTap: () => shell.go(ShellTab.home),
                child: const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisSize: MainAxisSize.min, children: [LogoMark(size: 28), SizedBox(width: 8), Wordmark(size: 16.5)])),
              ),
            ),
          ),
          actions: [
            IconBtn(Icons.help_outline_rounded, tooltip: 'Help', testId: 'nav-support', onPressed: () => push(context, const SupportScreen(), '/support')),
            ListenableBuilder(
              listenable: session,
              builder: (context, _) {
                final n = session.unread;
                return Tid.tap(
                  'nav-notifications',
                  child: Semantics(
                    label: n > 0 ? 'Notifications, $n unread' : 'Notifications',
                    button: true,
                    excludeSemantics: true,
                    onTap: () => push(context, const NotificationsScreen(), '/notifications'),
                    child: IconButton(
                      onPressed: () => push(context, const NotificationsScreen(), '/notifications'),
                      icon: Badge(
                        isLabelVisible: n > 0,
                        backgroundColor: p.coral,
                        textColor: const Color(0xFF0E1B33),
                        label: Tid('notifications-unread', child: Text(n > 99 ? '99+' : '$n', style: ts(11, FontWeight.w800, const Color(0xFF0E1B33)))),
                        child: Icon(Icons.notifications_none_rounded, color: p.ink),
                      ),
                    ),
                  ),
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10, left: 2),
              child: ListenableBuilder(
                listenable: session,
                builder: (context, _) => Tid.tap(
                  'user-menu',
                  child: Semantics(
                    label: 'Account menu, ${session.name}',
                    button: true,
                    excludeSemantics: true,
                    onTap: () => _userMenu(context),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _userMenu(context),
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.sun, shape: BoxShape.circle, border: Border.all(color: p.dark ? Colors.black : p.ink, width: 2)),
                        child: Text(initials(session.name), style: ts(13, FontWeight.w800, const Color(0xFF0E1B33))),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: _body(),
        bottomNavigationBar: _BottomBar(onMore: () => _moreMenu(context)),
      ),
    );
  }

  Future<void> _userMenu(BuildContext context) async {
    final session = context.session;
    final p = context.pal;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Tid.box(
        'user-menu-list',
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(session.name, style: ts(17, FontWeight.w800, p.text)),
                Text(session.email, style: ts(14, FontWeight.w500, p.text2)),
              ]),
            ),
            const Divider(),
            _menuItem(ctx, 'menu-profile', Icons.person_outline_rounded, 'Profile', 'profile'),
            _menuItem(ctx, 'menu-settings', Icons.settings_outlined, 'Settings', 'settings'),
            _menuItem(ctx, 'menu-logout', Icons.logout_rounded, 'Sign out', 'logout'),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'profile':
        push(context, const ProfileScreen(), '/profile');
      case 'settings':
        push(context, const SettingsScreen(), '/settings');
      case 'logout':
        await session.signOut('You’ve signed out.');
    }
  }

  Widget _menuItem(BuildContext ctx, String id, IconData icon, String label, String value) => Tid.tap(
        id,
        child: ListTile(leading: Icon(icon, color: ctx.pal.ink), title: Text(label, style: ts(16, FontWeight.w700, ctx.pal.text)), onTap: () => Navigator.of(ctx).pop(value)),
      );

  Future<void> _moreMenu(BuildContext context) async {
    final items = <(String, IconData, String)>[
      ('dashboard', Icons.home_outlined, 'Home'),
      ('accounts', Icons.account_balance_wallet_outlined, 'Accounts'),
      ('transfer', Icons.send_outlined, 'Send money'),
      ('recipients', Icons.people_outline_rounded, 'Recipients'),
      ('transactions', Icons.swap_horiz_rounded, 'Transactions'),
      ('cards', Icons.credit_card_rounded, 'Cards'),
      ('bills', Icons.bolt_rounded, 'Bills'),
      ('statements', Icons.description_outlined, 'Statements'),
      ('', Icons.remove, ''),
      ('notifications', Icons.notifications_none_rounded, 'Notifications'),
      ('support', Icons.help_outline_rounded, 'Help'),
      ('profile', Icons.person_outline_rounded, 'Profile'),
      ('settings', Icons.settings_outlined, 'Settings'),
      ('', Icons.remove, ''),
      ('playground', Icons.science_outlined, 'Testing playground'),
      ('whats-new', Icons.new_releases_outlined, 'What’s new'),
      ('logout', Icons.logout_rounded, 'Sign out'),
    ];
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Tid.box(
        'mobile-menu',
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 6), child: Semantics(header: true, child: Text('Menu', style: ts(20, FontWeight.w800, ctx.pal.text)))),
            for (final (id, icon, label) in items)
              if (id.isEmpty) const Divider(height: 12) else _menuItem(ctx, 'drawer-nav-$id', icon, label, id),
          ]),
        ),
      ),
    );
    if (!context.mounted || picked == null) return;
    switch (picked) {
      case 'dashboard':
        shell.go(ShellTab.home);
      case 'accounts':
        shell.go(ShellTab.accounts);
      case 'transfer':
        shell.go(ShellTab.send, freshTransfer: true);
      case 'cards':
        shell.go(ShellTab.cards);
      case 'recipients':
        push(context, const RecipientsScreen(), '/recipients');
      case 'transactions':
        push(context, const TransactionsScreen(), '/transactions');
      case 'bills':
        push(context, const BillsScreen(), '/bills');
      case 'statements':
        push(context, const StatementsScreen(), '/statements');
      case 'notifications':
        push(context, const NotificationsScreen(), '/notifications');
      case 'support':
        push(context, const SupportScreen(), '/support');
      case 'profile':
        push(context, const ProfileScreen(), '/profile');
      case 'settings':
        push(context, const SettingsScreen(), '/settings');
      case 'playground':
        push(context, const PlaygroundScreen(), '/playground');
      case 'whats-new':
        push(context, const WhatsNewScreen(), '/whats-new');
      case 'logout':
        await context.session.signOut('You’ve signed out.');
    }
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.onMore});
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget item(String id, IconData icon, IconData active, String label, ShellTab? tab, VoidCallback onTap) {
      final on = tab != null && shell.tab == tab;
      return Expanded(
        child: Tid.tap(
          id,
          child: Semantics(
            selected: on,
            button: true,
            label: label,
            excludeSemantics: true,
            onTap: onTap,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    decoration: BoxDecoration(color: on ? p.sun : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                    child: Icon(on ? active : icon, size: 22, color: on ? const Color(0xFF0E1B33) : p.ink),
                  ),
                  const SizedBox(height: 3),
                  Text(label, style: ts(11.5, on ? FontWeight.w800 : FontWeight.w600, p.ink)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.edge))),
      child: SafeArea(
        top: false,
        child: Tid.box(
          'bottom-nav',
          child: Row(children: [
            item('mnav-dashboard', Icons.home_outlined, Icons.home_rounded, 'Home', ShellTab.home, () => shell.go(ShellTab.home)),
            item('mnav-accounts', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Accounts', ShellTab.accounts, () => shell.go(ShellTab.accounts)),
            item('mnav-transfer', Icons.send_outlined, Icons.send_rounded, 'Send', ShellTab.send, () => shell.go(ShellTab.send)),
            item('mnav-cards', Icons.credit_card_outlined, Icons.credit_card_rounded, 'Cards', ShellTab.cards, () => shell.go(ShellTab.cards)),
            item('mnav-more', Icons.menu_rounded, Icons.menu_rounded, 'More', null, onMore),
          ]),
        ),
      ),
    );
  }
}
