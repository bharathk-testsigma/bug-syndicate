// Pieces shared across screens: the transaction row, the transaction details sheet and receipts.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/client.dart';
import '../core/files.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';

class TxnRow extends StatelessWidget {
  const TxnRow(this.t, {super.key, this.onTap, this.timeOnly = false, this.idPrefix = 'txn'});
  final Json t;
  final VoidCallback? onTap;
  final bool timeOnly;
  final String idPrefix;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final credit = t['direction'] == 'credit';
    final status = t.s('status');
    final voided = status == 'failed' || status == 'reversed';
    final amount = t.i('amount');
    final at = t.i('createdAt');
    final id = t.s('id');
    final label = '${t.s('counterparty')}, ${credit ? 'received' : 'paid'} ${usd(amount)}, ${relDay(at)}${status != 'success' ? ', $status' : ''}';
    final row = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.s('counterparty'), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, FontWeight.w700, p.text)),
            const SizedBox(height: 2),
            Text('${t.s('category')} · ${timeOnly ? fmtTime(at) : relDay(at)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, FontWeight.w500, p.text2)),
          ]),
        ),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Tid(
            '$idPrefix-$id-amount',
            child: Text('${credit ? '+' : '−'}${usd(amount)}',
                style: ts(15, FontWeight.w800, voided ? p.text2 : (credit ? p.credit : p.text), deco: voided ? TextDecoration.lineThrough : null, features: tabular)),
          ),
          if (status != 'success') Padding(padding: const EdgeInsets.only(top: 4), child: StatusBadge(status, testId: '$idPrefix-$id-status')),
        ]),
      ]),
    );
    if (onTap == null) return Tid.box('$idPrefix-$id', child: row);
    return Tid.tap(
      '$idPrefix-$id',
      child: Semantics(
        label: label,
        button: true,
        child: InkWell(onTap: onTap, child: row),
      ),
    );
  }
}

String receiptText(Json t, Json? account) {
  final credit = t['direction'] == 'credit';
  return [
    'BUG SYNDICATE - TRANSACTION RECEIPT',
    '(Simulated bank for testing. Not a real transaction.)',
    '',
    'Reference: ${t.s('id')}',
    'Date: ${fmtDateTime(t.i('createdAt'))}',
    'Type: ${credit ? 'Money in' : 'Money out'}',
    '${credit ? 'From' : 'To'}: ${t.s('counterparty')}',
    'Amount: \$${(t.i('amount') / 100).toStringAsFixed(2)}',
    'Status: ${t.s('status')}',
    'Method: ${t.s('method')}',
    'Category: ${t.s('category')}',
    if (account != null) 'Account: ${account.s('name')} ${account.s('number')}',
    if (t.s('remarks').isNotEmpty) 'Note: ${t.s('remarks')}',
    if (t.s('failureReason').isNotEmpty) 'Reason: ${t.s('failureReason')}',
  ].join('\n');
}

Future<void> saveTextFile(BuildContext context, String name, String text, {String title = 'Receipt saved'}) async {
  final toast = context.toast;
  try {
    await saveDownload(name, utf8.encode(text));
    toast.success(title, 'Saved to Downloads as $name.');
  } catch (e) {
    toast.error('Couldn’t save the file', '$e');
  }
}

/// The last note shown in the details sheet, so a quick look at the next one stays in context.
({String user, String text}) _lastNote = (user: '', text: '');

/// Transaction details, as a sheet ("txn-drawer").
Future<void> showTxnDetails(BuildContext context, String id) {
  return showBsSheet<void>(context, title: 'Transaction details', testId: 'txn-drawer', builder: (ctx) => _TxnDetails(id: id));
}

class _TxnDetails extends StatefulWidget {
  const _TxnDetails({required this.id});
  final String id;
  @override
  State<_TxnDetails> createState() => _TxnDetailsState();
}

class _TxnDetailsState extends State<_TxnDetails> {
  Json? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final r = await context.api.get<Json>('/transactions/${Uri.encodeComponent(widget.id)}');
      if (mounted) setState(() => _data = r);
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = _data?.m('txn');
    final account = _data?['account'] is Map ? _data!.m('account') : null;
    Widget content;
    if (_error != null) {
      content = BsAlert(_error, tone: Tone.error, testId: 'txn-drawer-error');
    } else if (t == null) {
      content = const Loading(height: 220);
    } else {
      final credit = t['direction'] == 'credit';
      final status = t.s('status');
      final voided = status == 'failed' || status == 'reversed';
      final carry = _lastNote.user == t.s('userId') ? _lastNote.text : '';
      final shownNote = t.s('remarks').isNotEmpty ? t.s('remarks') : carry;
      if (t.s('remarks').isNotEmpty) _lastNote = (user: t.s('userId'), text: t.s('remarks'));
      content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(alignment: Alignment.centerLeft, child: StatusBadge(status, testId: 'txn-detail-status')),
        const SizedBox(height: 10),
        Tid(
          'txn-detail-amount',
          child: Text('${credit ? '+' : '−'}${usd(t.i('amount'))}',
              style: ts(32, FontWeight.w800, credit ? p.credit : p.text, deco: voided ? TextDecoration.lineThrough : null, features: tabular)),
        ),
        Text.rich(TextSpan(style: ts(15, FontWeight.w500, p.text2), children: [
          TextSpan(text: credit ? 'From ' : 'To '),
          TextSpan(text: t.s('counterparty'), style: ts(15, FontWeight.w800, p.text)),
        ])),
        const SizedBox(height: 12),
        if (status == 'failed') BsAlert(t.s('failureReason').isNotEmpty ? t.s('failureReason') : 'No money left your account.', tone: Tone.error, title: 'This transaction failed', testId: 'txn-detail-failed'),
        if (status == 'pending')
          BsAlert(
            t['settleAt'] != null
                ? 'The money has left your account and is on its way. Most transfers complete within a minute.'
                : 'The money has left your account. The bank is still processing this payment; we’ll notify you when it completes.',
            tone: Tone.warning,
            title: 'Processing',
            testId: 'txn-detail-pending',
          ),
        if (status == 'reversed') const BsAlert('The money was returned to your account.', tone: Tone.info, title: 'Reversed', testId: 'txn-detail-reversed'),
        const SizedBox(height: 6),
        Kv([
          KvRow('Reference', t.s('id'),
              testId: 'txn-detail-ref',
              trailing: IconBtn(Icons.copy_rounded, tooltip: 'Copy reference', testId: 'txn-copy-ref', size: 18, onPressed: () {
                Clipboard.setData(ClipboardData(text: t.s('id')));
                context.toast.success('Reference copied');
              })),
          KvRow('Date', fmtDateTime(t.i('createdAt'))),
          KvRow('Account', account != null ? '${account.s('name')} ${account.s('number')}' : '—'),
          KvRow('Method', t.s('method')),
          KvRow('Category', t.s('category')),
          if (shownNote.isNotEmpty) KvRow('Note', shownNote, testId: 'txn-detail-note'),
          if (t['balanceAfter'] != null && status != 'failed') KvRow('Balance after', usd(t.i('balanceAfter')), testId: 'txn-detail-balance-after'),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Btn('Receipt', kind: BtnKind.secondary, icon: Icons.download_rounded, testId: 'txn-download-receipt', onPressed: () => saveTextFile(context, 'receipt-${t.s('id')}.txt', receiptText(t, account))),
          if (t['recipientId'] != null && !credit)
            Btn('Send again', icon: Icons.repeat_rounded, testId: 'txn-repeat', onPressed: () {
              final amount = t.i('amount');
              openTransfer(context, TransferArgs(recipientId: t.s('recipientId'), amount: amount % 100 == 0 ? '${amount ~/ 100}' : (amount / 100).toStringAsFixed(2)));
            }),
        ]),
      ]);
    }
    return SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), child: content);
  }
}
