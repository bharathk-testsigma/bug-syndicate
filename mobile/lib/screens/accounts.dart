// Accounts: balances with this month's in and out, and each account's details and recent activity.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';
import 'shared.dart';
import 'statements.dart';
import 'transactions.dart';

class AccountsTab extends StatefulWidget {
  const AccountsTab({super.key});
  @override
  State<AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<AccountsTab> {
  List<Json>? _accounts;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/accounts');
      if (mounted) setState(() => _accounts = r.l('accounts'));
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ScreenBody(
      testId: 'accounts-screen',
      onRefresh: _load,
      band: const Band(title: 'Accounts', subtitle: 'Your balances and account details.'),
      children: [
        if (_error != null) LoadError(_error!, onRetry: _load, testId: 'accounts-error'),
        if (_accounts == null && _error == null) const Loading(),
        if (_accounts != null)
          Tid.box(
            'accounts-list',
            child: Column(children: gapped([
              for (final a in _accounts!) _AccountCard(a),
            ], 22)),
          ),
        if (_accounts != null) Text('Account numbers are simulated. Routing number 112000134 is Bug Syndicate.', style: ts(13, FontWeight.w500, p.text2)),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard(this.a);
  final Json a;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final type = a.s('type');
    final net = a.i('monthIn') - a.i('monthOut');
    final hasMonth = a.i('monthIn') > 0 || a.i('monthOut') > 0;
    return Stack(clipBehavior: Clip.none, children: [
      Panel(
        hard: true,
        testId: 'account-card-$type',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: Text(a.s('name'), style: ts(22, FontWeight.w800, p.text))),
          Text('${maskAccount(a.s('number'))}, routing ${a.s('routing')}', style: ts(13.5, FontWeight.w500, p.text2, features: tabular)),
          Text(a.s('branch'), style: ts(13.5, FontWeight.w500, p.text2)),
          if (a.s('status') != 'active') Padding(padding: const EdgeInsets.only(top: 6), child: Align(alignment: Alignment.centerLeft, child: StatusBadge(a.s('status')))),
          const SizedBox(height: 12),
          Text('Available balance', style: ts(13.5, FontWeight.w600, p.text2)),
          Figure(a.i('balance'), size: 36, testId: 'account-$type-balance'),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('In this month', style: ts(12.5, FontWeight.w600, p.text2)),
                Tid('account-$type-month-in', child: Text(a.i('monthIn') > 0 ? '+${usd(a.i('monthIn'))}' : '—', style: ts(15, FontWeight.w800, p.credit, features: tabular))),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Out this month', style: ts(12.5, FontWeight.w600, p.text2)),
                Tid('account-$type-month-out', child: Text(a.i('monthOut') > 0 ? '−${usd(a.i('monthOut'))}' : '—', style: ts(15, FontWeight.w800, p.text, features: tabular))),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Btn('Send money', expand: true, testId: 'account-send-$type', onPressed: () => openTransfer(context, TransferArgs(fromAccountId: a.s('id'))))),
            const SizedBox(width: 8),
            Expanded(child: Btn('Details', expand: true, kind: BtnKind.secondary, testId: 'account-details-$type', onPressed: () => push(context, AccountDetailScreen(id: a.s('id')), '/accounts/${a.s('id')}'))),
          ]),
        ]),
      ),
      if (hasMonth)
        Positioned(
          top: -12,
          right: 16,
          child: Transform.rotate(
            angle: -0.05,
            child: Tid(
              'account-net-$type',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: net < 0 ? p.coral : p.mint,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.dark ? Colors.black : p.ink, width: 1.5),
                  boxShadow: [BoxShadow(color: p.hardShadow, offset: const Offset(2, 2))],
                ),
                child: Text('${net < 0 ? '↓' : '↑'} ${usd(net.abs())} this month', style: ts(12, FontWeight.w800, const Color(0xFF0E1B33), features: tabular)),
              ),
            ),
          ),
        ),
    ]);
  }
}

class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({super.key, required this.id});
  final String id;
  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  Json? _data;
  String? _error;
  bool _reveal = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/accounts/${widget.id}');
      if (mounted) setState(() => _data = r);
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    context.toast.success('$what copied');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final a = _data?.m('account');
    final recent = _data?.l('recent') ?? const <Json>[];
    return BsScaffold(
      title: a?.s('name') ?? 'Account',
      testId: 'account-screen',
      body: ScreenBody(
        onRefresh: _load,
        band: Band(
          title: a?.s('name') ?? 'Account',
          subtitle: a == null ? null : '${maskAccount(a.s('number'))}, ${a.s('branch')}',
          actions: a == null
              ? const []
              : [
                  Btn('Send money', small: true, icon: Icons.send_rounded, testId: 'account-send', onPressed: () => openTransfer(context, TransferArgs(fromAccountId: a.s('id')))),
                  Btn('Statements', small: true, kind: BtnKind.secondary, icon: Icons.description_outlined, testId: 'account-statements', onPressed: () => push(context, StatementsScreen(accountId: a.s('id')), '/statements')),
                ],
        ),
        children: [
          if (_error != null) LoadError(_error!, onRetry: _load, testId: 'account-error'),
          if (a == null && _error == null) const Loading(),
          if (a != null) ...[
            Panel(
              title: 'Balance',
              hard: true,
              testId: 'account-balance-card',
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Tid('account-balance', child: Text(usd(a.i('balance')), style: ts(34, FontWeight.w800, p.text, features: tabular))),
                const SizedBox(height: 4),
                Row(children: [Text('Available now ', style: ts(13.5, FontWeight.w600, p.text2)), StatusBadge(a.s('status'), testId: 'account-status')]),
              ]),
            ),
            Panel(
              title: 'Account details',
              testId: 'account-details',
              child: Kv([
                KvRow(
                  'Account number',
                  null,
                  child: Row(children: [
                    Expanded(
                      child: Tid(
                        'account-number',
                        child: Text(_reveal ? a.s('number') : maskAccount(a.s('number')).padLeft(12, '•'), style: ts(14.5, FontWeight.w700, p.text, features: tabular)),
                      ),
                    ),
                    IconBtn(_reveal ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        tooltip: _reveal ? 'Hide account number' : 'Show account number', testId: 'account-number-toggle', size: 18, onPressed: () => setState(() => _reveal = !_reveal)),
                    IconBtn(Icons.copy_rounded, tooltip: 'Copy account number', testId: 'account-number-copy', size: 18, onPressed: () => _copy(a.s('number'), 'Account number')),
                  ]),
                ),
                KvRow(
                  'Routing number',
                  null,
                  child: Row(children: [
                    Expanded(child: Tid('account-routing', child: Text(a.s('routing'), style: ts(14.5, FontWeight.w700, p.text, features: tabular)))),
                    IconBtn(Icons.copy_rounded, tooltip: 'Copy routing number', testId: 'account-routing-copy', size: 18, onPressed: () => _copy(a.s('routing'), 'Routing number')),
                  ]),
                ),
                KvRow('Type', capitalize(a.s('type'))),
                KvRow('Branch', a.s('branch')),
                KvRow('Opened', fmtDate(a.i('openedAt'))),
              ]),
            ),
            Panel(
              padding: EdgeInsets.zero,
              testId: 'account-recent',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionHead('Recent transactions',
                    action: LinkBtn('See all', small: true, testId: 'account-all-transactions', onTap: () => push(context, TransactionsScreen(accountId: a.s('id')), '/transactions'))),
                if (recent.isEmpty)
                  const EmptyState(icon: Icons.swap_horiz_rounded, title: 'No transactions yet', message: 'Transactions on this account will show up here.', testId: 'account-recent-empty')
                else
                  for (final t in recent) TxnRow(t, onTap: () => showTxnDetails(context, t.s('id'))),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}
