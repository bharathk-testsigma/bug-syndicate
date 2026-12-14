// Send money: to a saved recipient (Instant or Standard ACH, confirmed with a code) or between your own
// accounts; review; result. A printed-check preview follows the form, as on the web.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/forms.dart';
import '../ui/logo.dart';
import '../ui/otp.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';
import 'recipients.dart';
import 'shared.dart';

enum _Stage { details, review, result }

class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key, this.args = const TransferArgs()});
  final TransferArgs args;
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  /// A fresh random part for this screen's field ids, like the web form's generated ids and names.
  final String _salt = 'f${math.Random().nextInt(1 << 30).toRadixString(36)}';

  List<Json>? _accounts;
  List<Json>? _recipients;
  String? _loadError;

  _Stage _stage = _Stage.details;
  late String _toType = widget.args.own ? 'own' : 'recipient';
  String _from = '';
  late String _recipient = widget.args.recipientId ?? '';
  String _toAccount = '';
  late final _amount = TextEditingController(text: widget.args.amount ?? '');
  final _note = TextEditingController();
  String _mode = 'Instant';
  String _lastAmount = '';

  final Map<String, String> _errors = {};
  String? _formError;
  bool _busy = false;
  Json? _review;
  Json? _challenge;
  bool _otpRequired = true;
  ({Json txn, String? error})? _result;

  @override
  void initState() {
    super.initState();
    _lastAmount = _amount.text;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    final api = context.api;
    if (!quiet) setState(() => _loadError = null);
    try {
      final results = await Future.wait([api.get<Json>('/accounts'), api.get<Json>('/recipients')]);
      if (!mounted) return;
      setState(() {
        _accounts = results[0].l('accounts');
        _recipients = results[1].l('recipients');
        if (_from.isEmpty && _accounts!.isNotEmpty) {
          final want = widget.args.fromAccountId;
          _from = _accounts!.any((a) => a['id'] == want) ? want! : _accounts!.first.s('id');
        }
      });
    } catch (e) {
      if (mounted && !quiet) setState(() => _loadError = splitError(e).message);
    }
  }

  Json? get _fromAcct => _accounts?.where((a) => a['id'] == _from).firstOrNone;
  Json? get _ben => _recipients?.where((b) => b['id'] == _recipient).firstOrNone;
  List<Json> get _ownTargets => (_accounts ?? const []).where((a) => a['id'] != _from).toList();
  int get _amountCents {
    final c = parseAmount(_amount.text.isEmpty ? '0' : _amount.text);
    return c == null || c > 10000000000 ? 0 : c;
  }

  void _amountChanged(String v) {
    // A pasted number is taken as it is, the way the web form takes it.
    final before = _lastAmount;
    var pre = 0;
    while (pre < before.length && pre < v.length && before[pre] == v[pre]) {
      pre++;
    }
    var suf = 0;
    while (suf < before.length - pre && suf < v.length - pre && before[before.length - 1 - suf] == v[v.length - 1 - suf]) {
      suf++;
    }
    final inserted = v.substring(pre, v.length - suf);
    if (inserted.length >= 2) {
      final n = jsNumberString(inserted);
      if (n != null && n != v) {
        _amount.value = TextEditingValue(text: n, selection: TextSelection.collapsed(offset: n.length));
        v = n;
      }
    }
    _lastAmount = v;
    setState(() => _errors.remove('amount'));
  }

  Map<String, String> _clientCheck() {
    final e = <String, String>{};
    if (_from.isEmpty) e['fromAccountId'] = 'Choose an account to send from.';
    if (_toType == 'recipient' && _recipient.isEmpty) e['recipientId'] = 'Choose who to send money to.';
    if (_toType == 'own' && _toAccount.isEmpty) e['toAccountId'] = 'Choose an account to send to.';
    if (_amount.text.trim().isEmpty) {
      e['amount'] = 'Enter an amount.';
    } else if (parseAmount(_amount.text) == null) {
      e['amount'] = 'Enter an amount in dollars, like 250 or 250.50.';
    }
    if (_note.text.length > 50) e['remarks'] = 'Keep the note to 50 characters or fewer.';
    return e;
  }

  Future<void> _prepare({bool confirmDuplicate = false}) async {
    setState(() => _formError = null);
    final e = _clientCheck();
    setState(() {
      _errors
        ..clear()
        ..addAll(e);
    });
    if (e.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await context.api.post<Json>('/transfers', {
        'fromAccountId': _from,
        'toType': _toType,
        'recipientId': _recipient,
        'toAccountId': _toAccount,
        'amount': _amount.text,
        'remarks': _note.text,
        'mode': _mode,
        'confirmDuplicate': confirmDuplicate,
      });
      if (!mounted) return;
      setState(() {
        _review = r.m('review');
        _challenge = r.m('challenge');
        _otpRequired = r['otpRequired'] != false;
        _stage = _Stage.review;
      });
    } catch (err) {
      final s = splitError(err);
      if (!mounted) return;
      if (s.code == 'DUPLICATE_TRANSFER') {
        _askDuplicate(s.message);
      } else {
        setState(() {
          if (s.field != null && const ['fromAccountId', 'recipientId', 'toAccountId', 'amount', 'remarks'].contains(s.field)) {
            _errors[s.field!] = s.message;
          } else {
            _formError = s.message;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _askDuplicate(String message) {
    showBsDialog<void>(
      context,
      title: 'Send this again?',
      testId: 'duplicate-modal',
      body: (ctx) => Tid('duplicate-message', child: Text(message)),
      actions: (ctx) => [
        Btn('Don’t send', kind: BtnKind.secondary, testId: 'duplicate-cancel', onPressed: () => Navigator.of(ctx).pop()),
        Btn('Yes, send again', testId: 'duplicate-confirm', onPressed: () {
          Navigator.of(ctx).pop();
          _prepare(confirmDuplicate: true);
        }),
      ],
    );
  }

  /// Confirms the transfer. The bank takes a moment to accept a transfer.
  Future<void> _confirm(String? code) async {
    final api = context.api;
    final session = context.session;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    try {
      final r = await api.post<Json>('/transfers/confirm', {'challengeId': _challenge?['id'], 'code': code});
      if (!mounted) return;
      setState(() {
        _result = (txn: r.m('txn'), error: null);
        _stage = _Stage.result;
      });
      session.refresh();
    } on ApiError catch (e) {
      if (e.isOtp && e.code != 'OTP_LOCKED') rethrow;
      if (!mounted) return;
      if (e.code == 'TRANSFER_FAILED') {
        final txn = e.data is Map ? (e.data as Map)['txn'] : null;
        setState(() {
          _result = (txn: txn is Map ? txn.cast<String, dynamic>() : <String, dynamic>{}, error: 'Something went wrong. Please try again.');
          _stage = _Stage.result;
        });
        session.refresh();
        return;
      }
      setState(() {
        _stage = _Stage.details;
        if (e.code == 'OTP_LOCKED' || e.code == 'CHALLENGE_GONE') {
          _formError = e.message;
        } else if (e.field != null && const ['fromAccountId', 'recipientId', 'toAccountId', 'amount', 'remarks'].contains(e.field)) {
          _errors[e.field!] = e.message;
        } else {
          _formError = e.message;
        }
      });
    }
  }

  Future<void> _onConfirmTap() async {
    final review = _review!;
    if (_otpRequired) {
      await showOtpDialog(
        context,
        title: 'Confirm with the code we sent you',
        challenge: _challenge!,
        testId: 'transfer-otp',
        quick: true,
        confirmLabel: 'Confirm and send ${usd(review.i('amount'))}',
        onVerify: (code) => _confirm(code),
        onAbort: (m) => setState(() {
          _stage = _Stage.details;
          _formError = m;
        }),
      );
      return;
    }
    await _confirm(null);
  }

  void _reset({bool keep = false}) {
    setState(() {
      _stage = _Stage.details;
      _review = null;
      _challenge = null;
      _result = null;
      if (!keep) {
        _amount.clear();
        _lastAmount = '';
        _note.clear();
      }
    });
    _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_accounts == null) {
      return ScreenBody(
        testId: 'transfer-screen',
        band: const Band(title: 'Send money'),
        children: [if (_loadError != null) LoadError(_loadError!, onRetry: _load, testId: 'transfer-load-error') else const Loading(height: 300)],
      );
    }
    switch (_stage) {
      case _Stage.result:
        return _resultView(context);
      case _Stage.review:
        return _reviewView(context);
      case _Stage.details:
        return _detailsView(context);
    }
  }

  Widget _resultView(BuildContext context) {
    final p = context.pal;
    final t = _result!.txn;
    final failed = _result!.error != null;
    final tone = failed ? 'failed' : (t['status'] == 'pending' ? 'pending' : 'success');
    final heading = tone == 'failed' ? 'Transfer failed' : (tone == 'pending' ? 'Transfer is processing' : 'Money sent');
    final icon = tone == 'failed' ? Icons.error_outline_rounded : (tone == 'pending' ? Icons.schedule_rounded : Icons.check_circle_outline_rounded);
    final color = tone == 'failed' ? p.coral : (tone == 'pending' ? p.sun : p.mint);
    return ScreenBody(
      testId: 'transfer-screen',
      band: const Band(title: 'Send money'),
      children: [
        Panel(
          hard: true,
          testId: 'transfer-result',
          child: Column(children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: p.dark ? Colors.black : p.ink, width: 2)),
              child: Icon(icon, size: 34, color: const Color(0xFF0E1B33)),
            ),
            const SizedBox(height: 12),
            Tid('transfer-result-title', child: Semantics(liveRegion: true, header: true, child: Text(heading, style: ts(24, FontWeight.w800, p.text)))),
            const SizedBox(height: 6),
            Tid(
              'transfer-result-amount',
              child: Text(usd(t.i('amount')), style: ts(36, FontWeight.w800, p.text, deco: failed ? TextDecoration.lineThrough : null, features: tabular)),
            ),
            Text.rich(TextSpan(style: ts(15, FontWeight.w500, p.text2), children: [
              const TextSpan(text: 'to '),
              TextSpan(text: t.s('counterparty'), style: ts(15, FontWeight.w800, p.text)),
            ])),
            const SizedBox(height: 12),
            if (failed) BsAlert(_result!.error, tone: Tone.error, testId: 'transfer-result-error'),
            if (tone == 'pending')
              const BsAlert('The money has left your account and should arrive within a minute. We’ll notify you when it completes.', tone: Tone.warning, testId: 'transfer-result-pending'),
            const SizedBox(height: 8),
            Kv([
              KvRow('Reference', t.s('id'), testId: 'transfer-result-ref'),
              KvRow('Date', t['createdAt'] == null ? '—' : fmtDateTime(t.i('createdAt'))),
              KvRow('Method', t.s('method')),
              if (t.s('remarks').isNotEmpty) KvRow('Note', t.s('remarks')),
            ]),
            const SizedBox(height: 14),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              if (!failed)
                Btn('Download receipt', kind: BtnKind.secondary, icon: Icons.download_rounded, testId: 'transfer-download-receipt', onPressed: () {
                  saveTextFile(
                    context,
                    'receipt-${t.s('id')}.txt',
                    'BUG SYNDICATE - TRANSFER RECEIPT\n(Simulated bank. Not a real transaction.)\n\nReference: ${t.s('id')}\nDate: ${fmtDateTime(t.i('createdAt'))}\nTo: ${t.s('counterparty')}\nAmount: \$${(t.i('amount') / 100).toStringAsFixed(2)}\nStatus: ${t.s('status')}\nMethod: ${t.s('method')}\n',
                  );
                }),
              if (failed)
                Btn('Try again', testId: 'transfer-try-again', onPressed: () => _reset(keep: true))
              else
                Btn('Send another', kind: BtnKind.secondary, testId: 'transfer-send-another', onPressed: () => _reset()),
              Btn('Go to dashboard', kind: failed ? BtnKind.secondary : BtnKind.primary, testId: 'transfer-done', onPressed: () => goTab(context, ShellTab.home)),
            ]),
          ]),
        ),
      ],
    );
  }

  Widget _reviewView(BuildContext context) {
    final p = context.pal;
    final r = _review!;
    final to = r.m('to');
    final from = r.m('from');
    return ScreenBody(
      testId: 'transfer-screen',
      band: const Band(title: 'Review transfer', subtitle: 'Check the details before you send. You can’t cancel a transfer once it’s sent.'),
      children: [
        Panel(
          hard: true,
          testId: 'transfer-review',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Eyebrow('You’re sending'),
            Tid('review-amount', child: Text(usd(r.i('amount')), style: ts(36, FontWeight.w800, p.text, features: tabular))),
            const SizedBox(height: 8),
            Kv([
              KvRow('To', null,
                  child: Tid(
                    'review-to',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(to.s('name'), style: ts(15, FontWeight.w800, p.text)),
                      Text('${to.s('bank')} ${to.s('detail')}', style: ts(13.5, FontWeight.w500, p.text2)),
                    ]),
                  )),
              KvRow('From', null,
                  child: Tid(
                    'review-from',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${from.s('name')} ${from.s('number')}', style: ts(15, FontWeight.w700, p.text)),
                      Text('Balance after: ${usd(from.i('balance') - r.i('amount'))}', style: ts(13.5, FontWeight.w500, p.text2, features: tabular)),
                    ]),
                  )),
              KvRow('Transfer type', r.s('mode'), testId: 'review-mode'),
              KvRow('Fee', usd(r.i('fee')), testId: 'review-fee'),
              if (r.s('remarks').isNotEmpty) KvRow('Note', r.s('remarks'), testId: 'review-note'),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Btn('Edit', kind: BtnKind.secondary, testId: 'review-edit', onPressed: () => setState(() => _stage = _Stage.details)),
              const SizedBox(width: 8),
              Expanded(child: Btn('Send ${usd(r.i('amount'))}', expand: true, testId: 'review-confirm', onPressed: _onConfirmTap)),
            ]),
          ]),
        ),
      ],
    );
  }

  Widget _detailsView(BuildContext context) {
    final p = context.pal;
    final session = context.session;
    final accounts = _accounts!;
    final recipients = _recipients ?? const <Json>[];
    final from = _fromAcct;
    final ben = _ben;
    final cents = _amountCents;
    String acctLabel(Json a) => '${a.s('name')} ${maskAccount(a.s('number'))}, ${usd(a.i('balance'))}';
    return ScreenBody(
      testId: 'transfer-screen',
      band: const Band(title: 'Send money', subtitle: 'Transfer to a saved recipient or between your own accounts.'),
      children: [
        if (_formError != null) BsAlert(_formError, tone: Tone.error, testId: 'transfer-error', onDismiss: () => setState(() => _formError = null)),
        Panel(
          hard: true,
          testId: 'transfer-form-card',
          child: Tid.box(
            'transfer-form',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
              SelectField<String>(
                label: 'From',
                value: _from.isEmpty ? null : _from,
                options: [for (final a in accounts) Opt(a.s('id'), acctLabel(a))],
                onChanged: (v) => setState(() {
                  _from = v;
                  _errors.remove('fromAccountId');
                  if (_toAccount == v) _toAccount = '';
                }),
                error: _errors['fromAccountId'],
                hint: from == null ? null : 'Available balance: ${usd(from.i('balance'))}',
                testId: 'transfer-from',
                semanticsId: '$_salt-from',
              ),
              RadioChoices<String>(
                label: 'To',
                value: _toType,
                testId: 'transfer-to-type',
                options: [const Opt('recipient', 'A saved recipient'), Opt('own', 'Between my accounts', disabled: accounts.length < 2)],
                onChanged: (v) => setState(() {
                  _toType = v;
                  _errors.clear();
                }),
              ),
              if (_toType == 'recipient') _recipientPart(context, recipients, ben) else _ownPart(),
              Field(
                label: 'Amount (\$)',
                placeholder: '0.00',
                controller: _amount,
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                onChanged: _amountChanged,
                error: _errors['amount'],
                hint: _toType == 'recipient' ? 'Up to ${usd(session.perTxnLimit)} per transfer and ${usd(session.dailyLimit)} a day.' : 'Moves instantly between your accounts.',
                testId: 'transfer-amount',
                semanticsId: '$_salt-amount',
              ),
              Field(
                label: 'Note (optional)',
                controller: _note,
                maxLength: 60,
                onChanged: (_) => setState(() => _errors.remove('remarks')),
                error: _errors['remarks'],
                hint: '${_note.text.length}/50 characters',
                testId: 'transfer-note',
                semanticsId: '$_salt-note',
              ),
              if (_toType == 'recipient')
                RadioChoices<String>(
                  label: 'Transfer type',
                  value: _mode,
                  testId: 'transfer-mode',
                  options: const [Opt('Instant', 'Instant', detail: 'Arrives in seconds, any day'), Opt('ACH', 'Standard ACH', detail: '1 to 3 business days')],
                  onChanged: (v) => setState(() => _mode = v),
                ),
              Row(children: [
                Btn('Cancel', kind: BtnKind.secondary, testId: 'transfer-cancel', onPressed: () => goTab(context, ShellTab.home)),
                const SizedBox(width: 8),
                Expanded(child: Btn('Continue', expand: true, loading: _busy, testId: 'transfer-continue', onPressed: () => _prepare())),
              ]),
            ], 16)),
          ),
        ),
        _CheckPreview(
          holder: session.name,
          from: from == null ? 'Choose an account' : '${from.s('name')} ${maskAccount(from.s('number'))}',
          payTo: _toType == 'own' ? (_ownTargets.where((a) => a['id'] == _toAccount).firstOrNone?.s('name') ?? '') : (ben?.s('name') ?? ''),
          cents: cents,
          memo: _note.text,
          routing: _toType == 'recipient' && ben != null ? ben.s('routing') : '112000134',
          account: _toType == 'recipient'
              ? (ben != null ? maskAccount(ben.s('accountNumber')) : '—')
              : (_ownTargets.where((a) => a['id'] == _toAccount).firstOrNone != null ? maskAccount(_ownTargets.firstWhere((a) => a['id'] == _toAccount).s('number')) : '—'),
        ),
        Tid.box(
          'transfer-facts',
          child: Panel(
            child: Column(children: [
              Kv([
                KvRow('Arrives', _toType == 'own' || _mode == 'Instant' ? 'In seconds' : '1 to 3 business days'),
                const KvRow('Fee', '\$0.00'),
                KvRow('Balance after', null,
                    child: Tid(
                      'summary-balance-after',
                      child: Text(from == null ? '—' : usd(from.i('balance') - cents),
                          style: ts(14.5, FontWeight.w700, from != null && cents > from.i('balance') ? p.error : p.text, features: tabular)),
                    )),
              ]),
              const SizedBox(height: 4),
              Text(
                _toType == 'recipient' ? 'Limits: ${usd(session.perTxnLimit)} per transfer and ${usd(session.dailyLimit)} a day.' : 'Moves instantly between your own accounts.',
                style: ts(13, FontWeight.w500, p.text2),
              ),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _recipientPart(BuildContext context, List<Json> recipients, Json? ben) {
    if (_recipients == null) return const Loading(height: 56);
    if (recipients.isEmpty) {
      return EmptyState(
        icon: Icons.person_add_alt_rounded,
        title: 'No recipients yet',
        message: 'Add someone before you send them money.',
        testId: 'transfer-no-recipients',
        actions: [Btn('Add a recipient', testId: 'transfer-add-recipient-empty', onPressed: () => push(context, const RecipientsScreen(add: true), '/recipients'))],
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SelectField<String>(
        label: 'Recipient',
        placeholder: 'Choose a recipient',
        value: _recipient.isEmpty ? null : _recipient,
        options: [
          for (final b in recipients)
            Opt(b.s('id'),
                '${b.s('name')}${b.s('nickname').isNotEmpty ? ' (${b.s('nickname')})' : ''}, ${b.s('bank')} ${maskAccount(b.s('accountNumber'))}${b['verified'] == true ? '' : ', unverified'}'),
        ],
        onChanged: (v) => setState(() {
          _recipient = v;
          _errors.remove('recipientId');
        }),
        error: _errors['recipientId'],
        testId: 'transfer-recipient',
        semanticsId: '$_salt-recipient',
      ),
      if (ben != null && ben['verified'] != true)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: BsAlert(
            '${ben.s('name')} isn’t verified yet, so you can send up to \$1,000.00. Verify them to send more.',
            tone: Tone.warning,
            testId: 'transfer-unverified-warning',
            actions: [AlertAction('Verify them', () => push(context, const RecipientsScreen(), '/recipients'), testId: 'transfer-verify-recipient')],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: LinkBtn('Add a recipient', small: true, testId: 'transfer-add-recipient', onTap: () => push(context, const RecipientsScreen(add: true), '/recipients')),
      ),
    ]);
  }

  Widget _ownPart() {
    String acctLabel(Json a) => '${a.s('name')} ${maskAccount(a.s('number'))}, ${usd(a.i('balance'))}';
    return SelectField<String>(
      label: 'To account',
      placeholder: 'Choose an account',
      value: _toAccount.isEmpty ? null : _toAccount,
      options: [for (final a in _ownTargets) Opt(a.s('id'), acctLabel(a))],
      onChanged: (v) => setState(() {
        _toAccount = v;
        _errors.remove('toAccountId');
      }),
      error: _errors['toAccountId'],
      testId: 'transfer-to-account',
      semanticsId: '$_salt-to-account',
    );
  }
}

/// The transfer drawn as a printed check. Not a real check :)
class _CheckPreview extends StatelessWidget {
  const _CheckPreview({required this.holder, required this.from, required this.payTo, required this.cents, required this.memo, required this.routing, required this.account});
  final String holder, from, payTo, memo, routing, account;
  final int cents;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = DateTime.now();
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    Widget line(String text, {String? id, double size = 15, FontWeight w = FontWeight.w700}) => Container(
          padding: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.ink.withValues(alpha: 0.5)))),
          child: tid(id, Text(text.isEmpty ? ' ' : text, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(size, w, p.text, features: tabular))),
        );
    return Tid.box(
      'transfer-summary',
      child: Container(
        decoration: BoxDecoration(color: p.dark ? p.surface2 : const Color(0xFFF3F8F4), borderRadius: BorderRadius.circular(10), border: Border.all(color: p.edge)),
        child: CustomPaint(
          painter: GuillochePainter(p.ink.withValues(alpha: 0.05)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Stack(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(holder.isEmpty ? 'Account holder' : holder, style: ts(14, FontWeight.w800, p.text)),
                      Text(from, style: ts(12.5, FontWeight.w500, p.text2)),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('Date', style: ts(11, FontWeight.w600, p.text2)),
                    Text('${months[now.month - 1]} ${now.day}, ${now.year}', style: ts(13, FontWeight.w700, p.text)),
                  ]),
                ]),
                const SizedBox(height: 12),
                Text('Pay to the order of', style: ts(11, FontWeight.w600, p.text2)),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: line(payTo, id: 'summary-to')),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: p.surface, border: Border.all(color: p.edge), borderRadius: BorderRadius.circular(4)),
                    child: Tid('summary-amount', child: Text(usd(cents), style: ts(15, FontWeight.w800, p.text, features: tabular))),
                  ),
                ]),
                const SizedBox(height: 10),
                line(amountInWords(cents), id: 'summary-words', size: 13, w: FontWeight.w600),
                const SizedBox(height: 10),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('Memo  ', style: ts(11, FontWeight.w600, p.text2)),
                  Expanded(child: line(memo, size: 13, w: FontWeight.w600)),
                  const SizedBox(width: 10),
                  const LogoMark(size: 18),
                  const SizedBox(width: 4),
                  Text('Bug Syndicate', style: ts(11.5, FontWeight.w800, p.text)),
                ]),
                const SizedBox(height: 10),
                Semantics(
                  label: 'Routing and account',
                  child: Text('⑆$routing⑆   $account⑈', style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: p.text, letterSpacing: 1.2)),
                ),
              ]),
              Positioned(
                right: 0,
                top: 52,
                child: IgnorePointer(
                  child: Transform.rotate(
                    angle: -0.12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(border: Border.all(color: p.coral, width: 2), borderRadius: BorderRadius.circular(4)),
                      child: Text('Not a real check :)', style: ts(11, FontWeight.w800, p.coral)),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
