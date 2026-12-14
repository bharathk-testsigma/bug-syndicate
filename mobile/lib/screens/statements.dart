// Statements: monthly statements per account, viewed in the app or saved as PDF or CSV.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../api/client.dart';
import '../core/files.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/forms.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';

String _pad(String v, int n) => (v.length > n ? '${v.substring(0, n - 1)}.' : v).padRight(n);

/// The statement as a plain text PDF, laid out like the web app's.
Future<List<int>> statementPdf(Json s) async {
  final account = s.m('account');
  final rows = s.l('rows');
  final listed = rows.where((t) => t.s('category') != 'Refund').toList();
  final lines = <String>[
    'BUG SYNDICATE - ACCOUNT STATEMENT',
    'Simulated bank for testing. Not a real statement.',
    '',
    'Account holder : ${s.s('holder')}',
    'Address        : ${s.s('address').isEmpty ? '-' : s.s('address')}',
    'Account        : ${account.s('name')} ${account.s('number')}',
    'Routing number : ${account.s('routing')}',
    'Branch         : ${account.s('branch')}',
    'Period         : ${monthLabel(s.s('month'))}',
    '',
    'Opening balance: USD ${plainAmount(s.i('opening'))}',
    'Money in       : USD ${plainAmount(s.i('totalIn'))}',
    'Money out      : USD ${plainAmount(s.i('totalOut'))}',
    'Closing balance: USD ${plainAmount(s.i('closing'))}',
    '',
    '**${_pad('Date', 12)}${_pad('Description', 32)}${_pad('Reference', 13)}${_pad('Status', 10)}${'Amount (USD)'.padLeft(15)}',
    '-' * 84,
    if (listed.isEmpty) 'No transactions in this period.',
    for (final t in listed)
      _pad(numericDate(t.i('createdAt')), 12) +
          _pad(t.s('counterparty'), 32) +
          _pad(t.s('id'), 13) +
          _pad(t.s('status'), 10) +
          ('${t['direction'] == 'credit' ? '+' : '-'}${plainAmount(t.i('amount'))}').padLeft(15),
    '-' * 84,
    '',
    'Generated ${fmtDateTime(s.i('generatedAt'))}',
  ];
  final doc = pw.Document(title: 'Statement ${s.s('month')} ${maskAccount(account.s('number'))}', author: 'Bug Syndicate');
  final mono = pw.Font.courier();
  final bold = pw.Font.courierBold();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.letter,
    margin: const pw.EdgeInsets.all(36),
    build: (_) => [
      for (final l in lines)
        pw.Text(l.startsWith('**') ? l.substring(2) : l, style: pw.TextStyle(font: l.startsWith('**') || lines.indexOf(l) == 0 ? bold : mono, fontSize: 8.6, lineSpacing: 1.5)),
    ],
  ));
  return doc.save();
}

String statementCsv(Json s) {
  String esc(String v) => '"${v.replaceAll('"', '""')}"';
  return [
    'Date (local),Description,Reference,Category,Status,Direction,Amount (USD)',
    for (final t in s.l('rows'))
      [csvTimestamp(t.i('createdAt')), esc(t.s('counterparty')), t.s('id'), esc(t.s('category')), t.s('status'), t.s('direction'), (t.i('amount') / 100).toStringAsFixed(2)].join(','),
    '',
    'Opening balance,,,,,,${(s.i('opening') / 100).toStringAsFixed(2)}',
    'Closing balance,,,,,,${(s.i('closing') / 100).toStringAsFixed(2)}',
  ].join('\n');
}

class StatementsScreen extends StatefulWidget {
  const StatementsScreen({super.key, this.accountId});
  final String? accountId;
  @override
  State<StatementsScreen> createState() => _StatementsScreenState();
}

class _StatementsScreenState extends State<StatementsScreen> {
  List<Json>? _accounts;
  String _accountId = '';
  List<Json>? _months;
  String? _error;
  String? _monthsError;
  String? _busy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAccounts());
  }

  Future<void> _loadAccounts() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/accounts');
      if (!mounted) return;
      final list = r.l('accounts');
      setState(() {
        _accounts = list;
        _accountId = widget.accountId ?? (list.isNotEmpty ? list.first.s('id') : '');
      });
      _loadMonths();
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  Future<void> _loadMonths() async {
    if (_accountId.isEmpty) {
      setState(() => _months = const []);
      return;
    }
    setState(() {
      _months = null;
      _monthsError = null;
    });
    try {
      final r = await context.api.get<Json>('/statements/$_accountId');
      if (mounted) setState(() => _months = r.l('months'));
    } catch (e) {
      if (mounted) setState(() => _monthsError = splitError(e).message);
    }
  }

  Future<Json> _get(String month) => context.api.get<Json>('/statements/$_accountId/$month');

  Future<void> _download(Json m, String fmt) async {
    final month = m.s('month');
    setState(() => _busy = '$month$fmt');
    final toast = context.toast;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 900)); // statements take a moment to generate
      if (m.i('count') > 30) await Completer<void>().future; // large months are generated in the background
      final s = await _get(month);
      final name = 'bug-syndicate-statement-$month.$fmt';
      await saveDownload(name, fmt == 'pdf' ? await statementPdf(s) : utf8.encode(statementCsv(s)));
      toast.success('Statement downloaded', '${monthLabel(month)} as ${fmt.toUpperCase()}.');
    } catch (e) {
      toast.error('Download failed', splitError(e).message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _view(Json m) async {
    final month = m.s('month');
    setState(() => _busy = '${month}view');
    try {
      final s = await _get(month);
      if (!mounted) return;
      setState(() => _busy = null);
      await showBsSheet<void>(context, title: '${monthLabel(month)} statement', testId: 'statement-modal', builder: (ctx) => _StatementView(s));
    } catch (e) {
      if (mounted) context.toast.error('Couldn’t open statement', splitError(e).message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return BsScaffold(
      title: 'Statements',
      testId: 'statements-screen',
      body: ScreenBody(
        onRefresh: _loadMonths,
        band: const Band(title: 'Statements', subtitle: 'Monthly statements for each account, as PDF or CSV.'),
        children: [
          if (_error != null) LoadError(_error!, onRetry: _loadAccounts, testId: 'statements-error'),
          if (_accounts != null)
            SelectField<String>(
              label: 'Account',
              value: _accountId,
              options: [for (final a in _accounts!) Opt(a.s('id'), '${a.s('name')} ${maskAccount(a.s('number'))}')],
              onChanged: (v) {
                setState(() => _accountId = v);
                _loadMonths();
              },
              testId: 'statement-account',
            ),
          if (_monthsError != null) LoadError(_monthsError!, onRetry: _loadMonths, testId: 'months-error'),
          Tid.box(
            'statements-table',
            child: _months == null
                ? (_monthsError == null ? const Loading() : const SizedBox.shrink())
                : _months!.isEmpty
                    ? const EmptyState(icon: Icons.description_outlined, title: 'No statements yet', message: 'Your first statement will be ready at the end of the month.', testId: 'statements-empty')
                    : Column(children: gapped([
                        for (final m in _months!)
                          Panel(
                            testId: 'statement-${m.s('month')}',
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Row(children: [
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(monthLabel(m.s('month')), style: ts(16, FontWeight.w800, p.text)),
                                    if (m['partial'] == true) Text('Month to date', style: ts(13, FontWeight.w600, p.text2)),
                                  ]),
                                ),
                                Tid('statement-${m.s('month')}-count',
                                    child: Text('${grouped(m.i('count'))} transaction${m.i('count') == 1 ? '' : 's'}', style: ts(13.5, FontWeight.w600, p.text2, features: tabular))),
                              ]),
                              const SizedBox(height: 10),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                Btn('View', small: true, kind: BtnKind.ghost, loading: _busy == '${m.s('month')}view', testId: 'statement-${m.s('month')}-view', onPressed: () => _view(m)),
                                Btn('PDF', small: true, kind: BtnKind.secondary, icon: Icons.picture_as_pdf_outlined, loading: _busy == '${m.s('month')}pdf', testId: 'statement-${m.s('month')}-pdf', onPressed: () => _download(m, 'pdf')),
                                Btn('CSV', small: true, kind: BtnKind.secondary, icon: Icons.table_chart_outlined, loading: _busy == '${m.s('month')}csv', testId: 'statement-${m.s('month')}-csv', onPressed: () => _download(m, 'csv')),
                              ]),
                            ]),
                          ),
                      ], 10)),
          ),
        ],
      ),
    );
  }
}

class _StatementView extends StatelessWidget {
  const _StatementView(this.s);
  final Json s;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final rows = s.l('rows');
    Widget stat(String label, String value, {String? id, Color? color}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: ts(12.5, FontWeight.w600, p.text2)),
              tid(id, Text(value, style: ts(15.5, FontWeight.w800, color ?? p.text, features: tabular))),
            ]),
          ),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          stat('Opening', usd(s.i('opening')), id: 'statement-opening'),
          const SizedBox(width: 8),
          stat('Money in', '${s.i('totalIn') > 0 ? '+' : ''}${usd(s.i('totalIn'))}', id: 'statement-in', color: s.i('totalIn') > 0 ? p.credit : null),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          stat('Money out', '${s.i('totalOut') > 0 ? '−' : ''}${usd(s.i('totalOut'))}', id: 'statement-out'),
          const SizedBox(width: 8),
          stat('Closing', usd(s.i('closing')), id: 'statement-closing'),
        ]),
        const SizedBox(height: 14),
        if (rows.isEmpty)
          const BsAlert('No transactions in this month.', tone: Tone.info, testId: 'statement-no-txns')
        else
          Tid.box(
            'statement-rows',
            child: Column(children: [
              for (final t in rows)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.s('counterparty'), style: ts(14.5, FontWeight.w700, p.text)),
                        Text(fmtDate(t.i('createdAt')), style: ts(12.5, FontWeight.w500, p.text2)),
                      ]),
                    ),
                    StatusBadge(t.s('status')),
                    const SizedBox(width: 8),
                    Text('${t['direction'] == 'credit' ? '+' : '−'}${usd(t.i('amount'))}', style: ts(14.5, FontWeight.w800, t['direction'] == 'credit' ? p.credit : p.text, features: tabular)),
                  ]),
                ),
            ]),
          ),
        const SizedBox(height: 14),
        Builder(
          builder: (ctx) => Btn('Download PDF', icon: Icons.download_rounded, testId: 'statement-modal-pdf', onPressed: () async {
            final toast = ctx.toast;
            final name = 'bug-syndicate-statement-${s.s('month')}.pdf';
            try {
              await saveDownload(name, await statementPdf(s));
              toast.success('Statement downloaded', '${monthLabel(s.s('month'))} as PDF.');
            } catch (e) {
              toast.error('Download failed', '$e');
            }
          }),
        ),
      ]),
    );
  }
}
