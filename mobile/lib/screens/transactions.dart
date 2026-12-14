// Transactions: search, filters, sort, pages, details and CSV export. Opens one transaction directly
// when given a reference (bugsyndicate://app/transactions?open=<reference>).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../api/client.dart';
import '../core/files.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/forms.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';
import 'shared.dart';

const _statusNames = {'success': 'Completed', 'pending': 'Pending', 'failed': 'Failed', 'reversed': 'Reversed'};
const _sorts = {'date:desc': 'Newest first', 'date:asc': 'Oldest first', 'amount:asc': 'Amount, smallest first', 'amount:desc': 'Amount, largest first'};

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, this.openId, this.accountId});
  final String? openId;
  final String? accountId;
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late final Map<String, String> _f = {if (widget.accountId != null) 'accountId': widget.accountId!};
  final _q = TextEditingController();
  Timer? _debounce;
  Json? _page;
  List<Json> _accounts = const [];
  String? _error;
  bool _loading = true;
  bool _exporting = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      context.api.get<Json>('/accounts').then((r) {
        if (mounted) setState(() => _accounts = r.l('accounts'));
      }).catchError((_) {});
      if (widget.openId != null && widget.openId!.isNotEmpty) showTxnDetails(context, widget.openId!);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Map<String, Object?> get _query => {'pageSize': _f['pageSize'] ?? '10', ..._f};

  bool get _filtered => _f.keys.any((k) => !const ['sort', 'dir', 'page', 'pageSize'].contains(k) && (_f[k] ?? '').isNotEmpty);

  Future<void> _load() async {
    final my = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await context.api.get<Json>('/transactions', query: _query);
      if (mounted && my == _seq) setState(() => _page = r);
    } catch (e) {
      if (mounted && my == _seq) setState(() => _error = splitError(e).message);
    } finally {
      if (mounted && my == _seq) setState(() => _loading = false);
    }
  }

  void _update(Map<String, String?> patch) {
    setState(() {
      patch.forEach((k, v) {
        if (v == null || v.isEmpty) {
          _f.remove(k);
        } else {
          _f[k] = v;
        }
      });
    });
    _load();
  }

  void _clear() {
    _q.clear();
    setState(() => _f.removeWhere((k, _) => true));
    _load();
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if ((_f['q'] ?? '') != v) _update({'q': v, 'page': null});
    });
    setState(() {});
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    final toast = context.toast;
    try {
      final r = await context.api.get<Json>('/transactions/export', query: _f);
      final items = r.l('items');
      String esc(String v) => '"${v.replaceAll('"', '""')}"';
      final lines = [
        'Reference,Date (local),Description,Category,Method,Direction,Amount (USD),Status,Note',
        for (final t in items)
          [t.s('id'), csvTimestamp(t.i('createdAt')), esc(t.s('counterparty')), esc(t.s('category')), t.s('method'), t.s('direction'), (t.i('amount') / 100).toStringAsFixed(2), t.s('status'), esc(t.s('remarks'))].join(','),
      ];
      final name = 'bug-syndicate-transactions-${localIso()}.csv';
      await saveDownload(name, utf8.encode(lines.join('\n')));
      toast.success('Export ready', '${grouped(items.length)} transactions downloaded as CSV.');
    } catch (e) {
      toast.error('Export failed', splitError(e).message);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _pickDate(String key) async {
    final now = DateTime.now();
    final current = DateTime.tryParse(_f[key] ?? '');
    final first = key == 'to' && _f['from'] != null ? DateTime.tryParse(_f['from']!) ?? DateTime(now.year - 3) : DateTime(now.year - 3);
    final last = key == 'from' && _f['to'] != null ? DateTime.tryParse(_f['to']!) ?? now : now;
    final d = await showDatePicker(
      context: context,
      initialDate: current != null && !current.isBefore(first) && !current.isAfter(last) ? current : last,
      firstDate: first,
      lastDate: last,
      helpText: key == 'from' ? 'From date' : 'To date',
    );
    if (d != null) _update({key: isoOf(d), 'page': null});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final counts = _page?['counts'] is Map ? _page!.m('counts') : null;
    final items = _page?.l('items') ?? const <Json>[];
    final total = _page?.i('total') ?? 0;
    final sortKey = '${_f['sort'] ?? 'date'}:${_f['dir'] ?? 'desc'}';
    return BsScaffold(
      title: 'Transactions',
      testId: 'transactions-screen',
      body: ScreenBody(
        onRefresh: _load,
        band: Band(
          title: 'Transactions',
          subtitle: 'Search, filter and export your history.',
          actions: [Btn('Export CSV', small: true, kind: BtnKind.secondary, icon: Icons.download_rounded, loading: _exporting, testId: 'txn-export', onPressed: _export)],
        ),
        children: [
          SearchBox(controller: _q, onChanged: _search, placeholder: 'Search by name, reference or note', testId: 'txn-search', loading: _loading && (_f['q'] ?? '').isNotEmpty),
          Panel(
            testId: 'txn-filters',
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
              SelectField<String>(
                label: 'Account',
                value: _f['accountId'] ?? '',
                options: [const Opt('', 'All accounts'), for (final a in _accounts) Opt(a.s('id'), '${a.s('name')} ${maskAccount(a.s('number'))}')],
                onChanged: (v) => _update({'accountId': v, 'page': null}),
                testId: 'txn-filter-account',
              ),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: SelectField<String>(
                    label: 'Type',
                    value: _f['direction'] ?? '',
                    options: const [Opt('', 'All types'), Opt('credit', 'Money in'), Opt('debit', 'Money out')],
                    onChanged: (v) => _update({'direction': v, 'page': null}),
                    testId: 'txn-filter-type',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SelectField<String>(
                    label: 'Status',
                    value: _f['status'] ?? '',
                    options: [
                      const Opt('', 'Any status'),
                      for (final s in _statusNames.keys) Opt(s, '${_statusNames[s]}${counts != null ? ' (${counts.i(s)})' : ''}'),
                    ],
                    onChanged: (v) => _update({'status': v, 'page': null}),
                    testId: 'txn-filter-status',
                  ),
                ),
              ]),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: SelectField<String>(
                    label: 'Category',
                    value: _f['category'] ?? '',
                    options: [const Opt('', 'All categories'), for (final c in (_page?['categories'] as List? ?? const [])) Opt('$c', '$c')],
                    onChanged: (v) => _update({'category': v, 'page': null}),
                    testId: 'txn-filter-category',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SelectField<String>(
                    label: 'Sort',
                    value: sortKey,
                    options: [for (final e in _sorts.entries) Opt(e.key, e.value)],
                    onChanged: (v) {
                      final parts = v.split(':');
                      _update({'sort': parts[0], 'dir': parts[1], 'page': null});
                    },
                    testId: 'txn-sort',
                  ),
                ),
              ]),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: DateBox(label: 'From date', value: _f['from'], testId: 'txn-filter-from', onTap: () => _pickDate('from'), onClear: () => _update({'from': null, 'page': null}))),
                const SizedBox(width: 10),
                Expanded(child: DateBox(label: 'To date', value: _f['to'], testId: 'txn-filter-to', onTap: () => _pickDate('to'), onClear: () => _update({'to': null, 'page': null}))),
              ]),
              Row(children: [
                SizedBox(
                  width: 150,
                  child: SelectField<String>(
                    label: 'Rows per page',
                    value: _f['pageSize'] ?? '10',
                    options: const [Opt('10', '10'), Opt('25', '25'), Opt('50', '50')],
                    onChanged: (v) => _update({'pageSize': v, 'page': null}),
                    testId: 'txn-page-size',
                  ),
                ),
                const Spacer(),
                if (_filtered) Btn('Clear filters', kind: BtnKind.ghost, small: true, testId: 'txn-clear-filters', onPressed: _clear),
              ]),
            ], 12)),
          ),
          if (_error != null) LoadError(_error!, onRetry: _load, testId: 'txn-error'),
          Tid.box(
            'txn-table',
            child: Panel(
              padding: EdgeInsets.zero,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_page == null && _loading)
                  const Loading(height: 240)
                else if (items.isEmpty && _error == null)
                  (_filtered
                      ? EmptyState(
                          icon: Icons.search_off_rounded,
                          title: (_f['q'] ?? '').isNotEmpty ? 'No transactions match “${_f['q']}”' : 'No transactions match these filters',
                          message: 'Check the spelling or clear the filters.',
                          testId: 'txn-no-results',
                          actions: [Btn('Clear filters', kind: BtnKind.secondary, testId: 'txn-empty-clear', onPressed: _clear)],
                        )
                      : const EmptyState(title: 'No transactions yet', message: 'Money you send and receive will show up here.', testId: 'txn-empty'))
                else
                  Opacity(
                    opacity: _loading ? 0.55 : 1,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final t in items) _TxnTableRow(t, onTap: () => showTxnDetails(context, t.s('id')))]),
                  ),
              ]),
            ),
          ),
          if (_page != null && total > 0)
            Pager(
              page: _page!.i('page', 1),
              pageSize: _page!.i('pageSize', 10),
              total: total,
              onChange: (n) => _update({'page': '$n'}),
              testId: 'txn-pager',
            ),
          Text('Statements for each month are under Statements.', style: ts(13, FontWeight.w500, p.text2)),
        ],
      ),
    );
  }
}

class _TxnTableRow extends StatelessWidget {
  const _TxnTableRow(this.t, {required this.onTap});
  final Json t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final id = t.s('id');
    final credit = t['direction'] == 'credit';
    final status = t.s('status');
    final voided = status == 'failed' || status == 'reversed';
    return Tid.tap(
      'txn-row-$id',
      child: Semantics(
        button: true,
        label: '${t.s('counterparty')}, ${usd(t.i('amount'))}, $status. Open details',
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.s('counterparty'), style: ts(15, FontWeight.w800, p.text)),
                  Text('${t.s('category')}, ${t.s('method')}, $id', style: ts(12.5, FontWeight.w500, p.text2, features: tabular)),
                  Text(fmtDateTime(t.i('createdAt')), style: ts(12.5, FontWeight.w500, p.text2)),
                ]),
              ),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Tid(
                  'txn-row-$id-amount',
                  child: Text('${credit ? '+' : '−'}${usd(t.i('amount'))}',
                      style: ts(15, FontWeight.w800, credit ? p.credit : p.text, deco: voided ? TextDecoration.lineThrough : null, features: tabular)),
                ),
                const SizedBox(height: 4),
                status == 'success'
                    ? Tid('txn-row-$id-status', child: Text('Completed', style: ts(12.5, FontWeight.w600, p.text2)))
                    : StatusBadge(status, testId: 'txn-row-$id-status'),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Kept for screens that only need to jump here.
void openTransactions(BuildContext context, {String? openId, String? accountId}) =>
    push(context, TransactionsScreen(openId: openId, accountId: accountId), '/transactions');
