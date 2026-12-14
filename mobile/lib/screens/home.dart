// Home: total balance, last-30-days in and out, quick actions, the 30-day balance line, accounts,
// recent activity by day, where the money went, upcoming bills and cards.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/logo.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'accounts.dart';
import 'bills.dart';
import 'nav.dart';
import 'playground.dart';
import 'recipients.dart';
import 'shared.dart';
import 'transactions.dart';
import 'whats_new.dart';

/// Home figures are kept for a couple of minutes so the screen opens instantly.
class HomeCache {
  static final Map<String, ({int at, Json data})> _hits = {};
  static const ttl = Duration(minutes: 2);

  static Future<Json> load(Api api, String userId) async {
    final hit = _hits[userId];
    if (hit != null && DateTime.now().millisecondsSinceEpoch - hit.at < ttl.inMilliseconds) return hit.data;
    final data = await api.get<Json>('/dashboard');
    _hits[userId] = (at: DateTime.now().millisecondsSinceEpoch, data: data);
    return data;
  }
}

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  Json? _data;
  ApiError? _error;
  bool _loading = true;
  int _gen = 0;
  bool _welcome = false;
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    final session = context.session;
    _welcome = session.welcome;
    session.welcome = false;
    if (session.freshSignIn) {
      session.freshSignIn = false;
      // Session settings arrive just after sign-in, and Home sets itself up again once they have.
      _settle = Timer(const Duration(milliseconds: 700), () {
        if (mounted) setState(() => _gen++);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await HomeCache.load(context.api, context.session.userId);
      if (mounted) setState(() => _data = d);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: ValueKey('home-body-$_gen'), child: _body(context));

  Widget _body(BuildContext context) {
    final p = context.pal;
    final d = _data;
    final first = firstName(context.session.name);
    final accounts = d?.l('accounts') ?? const [];
    final n = accounts.length;
    final spend = d?.l('spend') ?? const [];
    final spendTotal = spend.fold<int>(0, (s, x) => s + x.i('amount'));
    return RefreshIndicator(
      onRefresh: _load,
      color: p.ink,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: 28 + MediaQuery.paddingOf(context).bottom),
        children: [
          Tid.box(
            'dashboard-hero',
            child: Container(
              decoration: BoxDecoration(color: p.band, border: Border(bottom: BorderSide(color: p.ink.withValues(alpha: 0.12)))),
              child: CustomPaint(
                painter: GuillochePainter(p.ink.withValues(alpha: p.dark ? 0.06 : 0.075)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_welcome)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: BsAlert('Welcome to Bug Syndicate, $first. Your checking account and debit card are ready.', tone: Tone.success, title: 'Your account is open', testId: 'welcome-alert'),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: BsAlert(_error!.message, tone: Tone.error, title: 'We couldn’t load your accounts', testId: 'dashboard-error', actions: [AlertAction('Try again', _load, testId: 'dashboard-retry')]),
                      ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      decoration: BoxDecoration(color: p.surface.withValues(alpha: 0.86), borderRadius: BorderRadius.circular(10), border: Border.all(color: p.ink.withValues(alpha: 0.14))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Semantics(header: true, child: Text('Total balance', style: ts(15, FontWeight.w800, p.bandLabel))),
                        const SizedBox(height: 4),
                        if (d == null)
                          (_loading ? const SizedBox(height: 56, child: Align(alignment: Alignment.centerLeft, child: LinearProgressIndicator())) : Tid('dashboard-total-unavailable', child: Text('Balance unavailable', style: ts(20, FontWeight.w700, p.text2))))
                        else
                          Figure(d.i('total'), size: 44, testId: 'dashboard-total'),
                        if (d != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Tid(
                              'dashboard-flows',
                              child: Text.rich(TextSpan(style: ts(14, FontWeight.w600, p.text2), children: [
                                TextSpan(text: 'Last 30 days, $n account${n == 1 ? '' : 's'}  '),
                                TextSpan(text: '+${usd(d.i('moneyIn'))} in', style: ts(14, FontWeight.w800, p.credit, features: tabular)),
                                const TextSpan(text: '  '),
                                TextSpan(text: '−${usd(d.i('moneyOut'))} out', style: ts(14, FontWeight.w800, p.text, features: tabular)),
                              ])),
                            ),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    Tid.box(
                      'quick-actions',
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        Btn('Send money', testId: 'quick-send', small: true, onPressed: () => openTransfer(context)),
                        Btn('Pay a bill', testId: 'quick-pay-bill', small: true, kind: BtnKind.secondary, onPressed: () => push(context, const BillsScreen(), '/bills')),
                        Btn('Add a recipient', testId: 'quick-add-recipient', small: true, kind: BtnKind.secondary, onPressed: () => push(context, const RecipientsScreen(add: true), '/recipients')),
                        Btn('Cards', testId: 'quick-cards', small: true, kind: BtnKind.secondary, onPressed: () => shell.go(ShellTab.cards)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          if (d != null || _loading)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
                if (d != null && d.l('trend').length > 1) BalanceLine(points: d.l('trend')),
                Panel(
                  hard: true,
                  padding: EdgeInsets.zero,
                  testId: 'dashboard-accounts',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionHead('Accounts', action: LinkBtn('View all', small: true, testId: 'dashboard-all-accounts', onTap: () => shell.go(ShellTab.accounts))),
                    if (d == null)
                      const Loading(height: 120)
                    else
                      for (final a in accounts) _AccountRow(a),
                  ]),
                ),
                Panel(
                  padding: EdgeInsets.zero,
                  testId: 'recent-transactions',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionHead('Recent transactions', action: LinkBtn('See all', small: true, testId: 'dashboard-all-transactions', onTap: () => push(context, const TransactionsScreen(), '/transactions'))),
                    if (d == null)
                      const Loading(height: 160)
                    else if (d.l('recent').isEmpty)
                      Tid.box(
                        'recent-empty',
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('No transactions yet', style: ts(16, FontWeight.w800, p.text)),
                            const SizedBox(height: 4),
                            Text('Money you send and receive will show up here, grouped by day.', style: ts(14, FontWeight.w500, p.text2, height: 1.4)),
                            const SizedBox(height: 10),
                            Btn('Send money', small: true, testId: 'empty-send-money', onPressed: () => openTransfer(context)),
                          ]),
                        ),
                      )
                    else
                      for (final g in _byDay(d.l('recent'))) ...[
                        Container(
                          color: p.surface2,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          child: Row(children: [
                            Expanded(child: Text(g.label, style: ts(13, FontWeight.w800, p.text))),
                            Text('${g.net >= 0 ? '+' : '−'}${usd(g.net.abs())}', style: ts(13, FontWeight.w700, p.text2, features: tabular)),
                          ]),
                        ),
                        for (final t in g.items) TxnRow(t, timeOnly: true, onTap: () => push(context, TransactionsScreen(openId: t.s('id')), '/transactions')),
                      ],
                  ]),
                ),
                Panel(
                  testId: 'dashboard-spending',
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionHead('Where it went', padding: const EdgeInsets.only(top: 10, bottom: 2), action: Tid('spend-total', child: Text(usd(spendTotal), style: ts(17, FontWeight.w800, p.text, features: tabular)))),
                    Text('Spending in the last 30 days, by category.', style: ts(13.5, FontWeight.w500, p.text2)),
                    const SizedBox(height: 10),
                    if (d == null)
                      const Loading(height: 100)
                    else if (spend.isEmpty)
                      Tid('spend-empty', child: Text('Nothing spent in the last 30 days.', style: ts(14.5, FontWeight.w500, p.text2)))
                    else
                      SpendList(rows: spend, total: spendTotal),
                  ]),
                ),
                Panel(
                  testId: 'upcoming-payments',
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionHead('Coming up', padding: const EdgeInsets.only(top: 10, bottom: 4), action: LinkBtn('Manage', small: true, testId: 'dashboard-scheduled', onTap: () => push(context, const BillsScreen(tab: 'scheduled'), '/bills'))),
                    if (d != null && d.l('upcoming').isEmpty)
                      Tid('upcoming-empty', child: Text('No scheduled payments.', style: ts(14.5, FontWeight.w500, p.text2)))
                    else
                      for (final u in d?.l('upcoming') ?? const <Json>[])
                        Tid.box(
                          'upcoming-${u.s('id')}',
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(u.s('nickname'), style: ts(15, FontWeight.w700, p.text)),
                                  Text('${u.s('billerName')}, ${isoToShort(u.s('scheduledFor'))}', style: ts(13, FontWeight.w500, p.text2)),
                                ]),
                              ),
                              Text(usd(u.i('amount')), style: ts(15, FontWeight.w800, p.text, features: tabular)),
                            ]),
                          ),
                        ),
                  ]),
                ),
                Panel(
                  testId: 'dashboard-cards',
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionHead('Cards', padding: const EdgeInsets.only(top: 10, bottom: 4), action: LinkBtn('Manage', small: true, testId: 'dashboard-manage-cards', onTap: () => shell.go(ShellTab.cards))),
                    for (final c in d?.l('cards') ?? const <Json>[])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${c.s('network')} ${c.s('kind')}', style: ts(15, FontWeight.w700, p.text)),
                              Text('•••• ${c.s('last4')}, expires ${c.s('expiry')}', style: ts(13, FontWeight.w500, p.text2, features: tabular)),
                            ]),
                          ),
                          StatusBadge(c.s('status'), testId: 'dashboard-card-${c.s('last4')}-status'),
                        ]),
                      ),
                  ]),
                ),
                Tid.box(
                  'dashboard-fineprint',
                  child: Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: p.ink.withValues(alpha: 0.2)))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Bug Syndicate is a simulated bank for testing. No real money moves. Need a clean slate?', style: ts(13, FontWeight.w500, p.text2, height: 1.45)),
                      Wrap(spacing: 14, children: [
                        LinkBtn('Reset everything in the playground', small: true, testId: 'dashboard-playground-link', onTap: () => push(context, const PlaygroundScreen(), '/playground')),
                        LinkBtn('What’s new', small: true, testId: 'dashboard-whats-new-link', onTap: () => push(context, const WhatsNewScreen(), '/whats-new')),
                      ]),
                    ]),
                  ),
                ),
              ], 16)),
            ),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow(this.a);
  final Json a;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final type = a.s('type');
    return InkWell(
      onTap: () => push(context, AccountDetailScreen(id: a.s('id')), '/accounts/${a.s('id')}'),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Tid.tap(
                'account-tile-$type',
                child: Semantics(
                  button: true,
                  onTap: () => push(context, AccountDetailScreen(id: a.s('id')), '/accounts/${a.s('id')}'),
                  child: Text(a.s('name'), style: ts(16, FontWeight.w800, p.link, deco: TextDecoration.underline)),
                ),
              ),
              Row(children: [
                Text(maskAccount(a.s('number')), style: ts(13, FontWeight.w500, p.text2, features: tabular)),
                if (a.s('status') != 'active') Padding(padding: const EdgeInsets.only(left: 6), child: StatusBadge(a.s('status'))),
              ]),
              const SizedBox(height: 4),
              Text.rich(TextSpan(style: ts(12.5, FontWeight.w600, p.text2, features: tabular), children: [
                const TextSpan(text: 'In this month '),
                TextSpan(text: a.i('monthIn') > 0 ? '+${usd(a.i('monthIn'))}' : '—', style: ts(12.5, FontWeight.w800, p.credit, features: tabular)),
                const TextSpan(text: '   Out '),
                TextSpan(text: a.i('monthOut') > 0 ? '−${usd(a.i('monthOut'))}' : '—', style: ts(12.5, FontWeight.w800, p.text, features: tabular)),
              ])),
            ]),
          ),
          Figure(a.i('balance'), size: 22, testId: 'account-balance-$type'),
        ]),
      ),
    );
  }
}

class _DayGroup {
  _DayGroup(this.key, this.label);
  final String key;
  final String label;
  int net = 0;
  final List<Json> items = [];
}

List<_DayGroup> _byDay(List<Json> txns) {
  final groups = <_DayGroup>[];
  for (final t in txns) {
    final d = local(t.i('createdAt'));
    final k = '${d.year}-${d.month}-${d.day}';
    if (groups.isEmpty || groups.last.key != k) groups.add(_DayGroup(k, dayLabel(t.i('createdAt'))));
    final g = groups.last;
    g.items.add(t);
    final st = t.s('status');
    if (st == 'success' || st == 'pending') g.net += t['direction'] == 'credit' ? t.i('amount') : -t.i('amount');
  }
  return groups;
}

/// 30-day total balance line; drag across it to read any day.
class BalanceLine extends StatefulWidget {
  const BalanceLine({super.key, required this.points});
  final List<Json> points;
  @override
  State<BalanceLine> createState() => _BalanceLineState();
}

class _BalanceLineState extends State<BalanceLine> {
  int? _hover;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pts = widget.points;
    final vals = pts.map((x) => x.i('balance')).toList();
    final lo = vals.reduce(math.min);
    final lowI = vals.indexOf(lo);
    final cur = _hover ?? pts.length - 1;
    void at(Offset o, double w) => setState(() => _hover = ((o.dx / w) * (pts.length - 1)).round().clamp(0, pts.length - 1));
    return Tid.box(
      'balance-line',
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            liveRegion: true,
            child: Row(children: [
              Text(_hover == null ? 'Today' : isoToShort(pts[cur].s('date')), style: ts(13.5, FontWeight.w600, p.text2)),
              const SizedBox(width: 8),
              Tid('balance-line-value', child: Text(usd(vals[cur]), style: ts(16, FontWeight.w800, p.text, features: tabular))),
            ]),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, c) {
            return Semantics(
              label: 'Total balance over the last 30 days, from ${usd(vals.first)} to ${usd(vals.last)}, lowest ${usd(lo)} on ${isoToShort(pts[lowI].s('date'))}',
              child: GestureDetector(
                onHorizontalDragUpdate: (e) => at(e.localPosition, c.maxWidth),
                onTapDown: (e) => at(e.localPosition, c.maxWidth),
                onHorizontalDragEnd: (_) => setState(() => _hover = null),
                onTapUp: (_) => Future.delayed(const Duration(seconds: 2), () {
                  if (mounted) setState(() => _hover = null);
                }),
                child: CustomPaint(size: Size(c.maxWidth, 110), painter: _LinePainter(vals, cur, p)),
              ),
            );
          }),
          const SizedBox(height: 6),
          Row(children: [
            Text(isoToShort(pts.first.s('date')), style: ts(12, FontWeight.w600, p.text2)),
            const Spacer(),
            Text('Low ${usd(lo)}, ${isoToShort(pts[lowI].s('date'))}', style: ts(12, FontWeight.w600, p.text2, features: tabular)),
            const Spacer(),
            Text(isoToShort(pts.last.s('date')), style: ts(12, FontWeight.w600, p.text2)),
          ]),
        ]),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.vals, this.cur, this.p);
  final List<int> vals;
  final int cur;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = vals.reduce(math.min), hi = vals.reduce(math.max);
    final span = (hi - lo) == 0 ? 1 : hi - lo;
    double x(int i) => i / (vals.length - 1) * size.width;
    double y(int v) => size.height - 6 - (v - lo) / span * (size.height - 12);
    final base = Paint()
      ..color = p.border
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, y(lo)), Offset(size.width, y(lo)), base);
    final path = Path();
    for (var i = 0; i < vals.length; i++) {
      if (i == 0) {
        path.moveTo(x(i), y(vals[i]));
      } else {
        path.lineTo(x(i), y(vals[i]));
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = p.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    final c = Offset(x(cur), y(vals[cur]));
    canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, size.height), Paint()
      ..color = p.ink.withValues(alpha: 0.25)
      ..strokeWidth = 1);
    canvas.drawCircle(c, 7, Paint()..color = p.sun);
    canvas.drawCircle(c, 7, Paint()
      ..color = p.dark ? Colors.black : p.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.vals != vals || old.cur != cur || old.p != p;
}

/// Ranked spending: one hue, magnitude only, values in text ink.
class SpendList extends StatelessWidget {
  const SpendList({super.key, required this.rows, required this.total, this.limit = 5});
  final List<Json> rows;
  final int total;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final top = rows.take(limit).map((r) => (r.s('category'), r.i('amount'))).toList();
    final rest = rows.skip(limit).fold<int>(0, (s, r) => s + r.i('amount'));
    final all = [...top, if (rest > 0) ('Everything else', rest)];
    final max = all.fold<int>(1, (m, r) => math.max(m, r.$2));
    return Tid.box(
      'spend-bars',
      child: Column(children: [
        for (final (cat, amt) in all)
          Tid.box(
            'spend-${cat.replaceAll(RegExp(r'\W+'), '-').toLowerCase()}',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(cat, style: ts(14.5, FontWeight.w700, p.text))),
                  Text('${(amt / (total == 0 ? 1 : total) * 100).round()}%', style: ts(13, FontWeight.w600, p.text2, features: tabular)),
                  const SizedBox(width: 10),
                  Text(usd(amt), style: ts(14.5, FontWeight.w800, p.text, features: tabular)),
                ]),
                const SizedBox(height: 4),
                ExcludeSemantics(
                  child: Container(
                    height: 10,
                    decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(999), border: Border.all(color: p.ink, width: 1)),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: math.max(0.015, amt / max),
                      child: Container(decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(999))),
                    ),
                  ),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
