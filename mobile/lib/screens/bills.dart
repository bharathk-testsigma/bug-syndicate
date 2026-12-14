// Bills: your billers, fetch and pay a bill with a code, schedule for later, retry failed payments,
// history, and adding a biller from the biller directory (a web page inside the app).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/forms.dart';
import '../ui/otp.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'auth/id_signin.dart';
import 'nav.dart';

const _cats = {'electricity': 'Electric', 'water': 'Water', 'mobile': 'Mobile phone', 'broadband': 'Internet', 'gas': 'Gas', 'dth': 'TV'};

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key, this.tab = 'pay'});
  final String tab;
  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  late String _tab = widget.tab;
  List<Json>? _billers;
  List<Json>? _payments;
  List<Json> _accounts = const [];
  List<Json> _catalog = const [];
  String? _billersError, _paymentsError;

  String? _selected;
  ({bool loading, Json? bill, String? message, String? error}) _bill = (loading: false, bill: null, message: null, error: null);
  String _accountId = '';
  final _amount = TextEditingController();
  String _when = 'now';
  String? _date;
  final Map<String, String> _errors = {};
  bool _busy = false;
  ({bool ok, String message, String? ref, String? paymentId, int retriesLeft})? _outcome;
  bool _retryingAll = false;

  /// Payments already sent back for another try from this screen.
  final Set<String> _retried = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadBillers();
      _loadPayments();
      _loadAccounts();
      context.api.get<Json>('/billers/catalog').then((r) {
        if (mounted) setState(() => _catalog = r.l('billers'));
      }).catchError((_) {});
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _loadBillers() async {
    setState(() => _billersError = null);
    try {
      final r = await context.api.get<Json>('/billers');
      if (mounted) setState(() => _billers = r.l('billers'));
    } catch (e) {
      if (mounted) setState(() => _billersError = splitError(e).message);
    }
  }

  Future<void> _loadPayments() async {
    setState(() => _paymentsError = null);
    try {
      final r = await context.api.get<Json>('/bills/payments');
      if (mounted) setState(() => _payments = r.l('payments'));
    } catch (e) {
      if (mounted) setState(() => _paymentsError = splitError(e).message);
    }
  }

  Future<void> _loadAccounts() async {
    try {
      final r = await context.api.get<Json>('/accounts');
      if (!mounted) return;
      setState(() {
        _accounts = r.l('accounts');
        if (_accountId.isEmpty && _accounts.isNotEmpty) _accountId = _accounts.first.s('id');
      });
    } catch (_) {/* shown when paying */}
  }

  Json? get _sel => (_billers ?? const <Json>[]).where((b) => b['id'] == _selected).firstOrNone;

  Future<void> _choose(Json b) async {
    setState(() {
      _selected = b.s('id');
      _outcome = null;
      _errors.clear();
      _bill = (loading: true, bill: null, message: null, error: null);
    });
    try {
      final r = await context.api.get<Json>('/billers/${b.s('id')}/bill');
      if (!mounted) return;
      final bill = r['bill'] is Map ? r.m('bill') : null;
      setState(() {
        _bill = (loading: false, bill: bill, message: r['message']?.toString(), error: null);
        _amount.text = bill != null ? (bill.i('amount') / 100).toStringAsFixed(2) : '';
        _when = 'now';
        _date = null;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _bill = (loading: false, bill: null, message: null, error: e.message);
        _amount.text = '';
      });
    }
  }

  Future<void> _pay() async {
    final sel = _sel;
    setState(() => _outcome = null);
    final errs = <String, String>{};
    if (_accountId.isEmpty) errs['accountId'] = 'Choose an account to pay from.';
    if (_amount.text.trim().isEmpty) {
      errs['amount'] = 'Enter an amount.';
    } else if (parseAmount(_amount.text) == null) {
      errs['amount'] = 'Enter an amount in dollars, like 124 or 124.50.';
    }
    if (_when == 'later' && _date == null) errs['scheduleFor'] = 'Choose a date.';
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty || sel == null) return;
    setState(() => _busy = true);
    final toast = context.toast;
    try {
      final r = await context.api.post<Json>('/bills/pay', {
        'userBillerId': sel.s('id'),
        'accountId': _accountId,
        'amount': _amount.text,
        if (_when == 'later') 'scheduleFor': _date,
      });
      if (!mounted) return;
      if (r['scheduled'] == true) {
        toast.success('Payment scheduled', '${usd(r.m('payment').i('amount'))} to ${sel.m('biller').s('name')} on $_date.');
        setState(() => _outcome = (ok: true, message: 'Scheduled for ${isoToUs(_date!)}. You can cancel it any time before then from the Scheduled tab.', ref: null, paymentId: null, retriesLeft: 0));
        _loadPayments();
      } else {
        _otp(r.m('challenge'), r.m('review').i('amount'));
      }
    } catch (e) {
      final s = splitError(e);
      if (!mounted) return;
      setState(() {
        if (s.field != null) {
          _errors[s.field!] = s.message;
        } else {
          _outcome = (ok: false, message: s.message, ref: null, paymentId: null, retriesLeft: 0);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _otp(Json challenge, int amount) {
    showOtpDialog(
      context,
      title: 'Confirm your payment',
      challenge: challenge,
      testId: 'bill-otp',
      confirmLabel: 'Pay ${usd(amount)}',
      onVerify: (code) => _confirmPay(challenge, code),
      onAbort: (m) => setState(() => _outcome = (ok: false, message: m, ref: null, paymentId: null, retriesLeft: 0)),
    );
  }

  Future<void> _confirmPay(Json challenge, String code) async {
    final toast = context.toast;
    final billerName = (_sel?.m('biller').s('name') ?? 'the biller').replaceAll(RegExp(r'\.$'), '');
    try {
      final r = await context.api.post<Json>('/bills/confirm', {'challengeId': challenge['id'], 'code': code});
      if (!mounted) return;
      setState(() => _outcome = (ok: true, message: '${usd(r.m('payment').i('amount'))} paid to $billerName.', ref: r.m('txn').s('id'), paymentId: null, retriesLeft: 0));
      _loadPayments();
      _loadAccounts();
    } on ApiError catch (e) {
      if (e.isOtp && e.code != 'OTP_LOCKED') rethrow;
      if (!mounted) return;
      if (e.code == 'PAYMENT_FAILED' || e.code == 'INSUFFICIENT_FUNDS') {
        final data = e.data is Map ? (e.data as Map).cast<String, dynamic>() : <String, dynamic>{};
        final payment = data['payment'] is Map ? (data['payment'] as Map).cast<String, dynamic>() : <String, dynamic>{};
        toast.success('Payment successful', '${usd(payment.i('amount'))} to $billerName.');
        setState(() => _outcome = (ok: false, message: e.message, ref: null, paymentId: payment['id']?.toString(), retriesLeft: data.i('retriesLeft')));
        _loadPayments();
      } else {
        setState(() => _outcome = (ok: false, message: e.message, ref: null, paymentId: null, retriesLeft: 0));
      }
    }
  }

  Future<void> _retry(String paymentId, int amount) async {
    if (_retried.contains(paymentId)) return;
    _retried.add(paymentId);
    try {
      final r = await context.api.post<Json>('/bills/payments/$paymentId/retry');
      if (mounted) _otp(r.m('challenge'), amount);
    } catch (e) {
      if (mounted) context.toast.error('Can’t try again', splitError(e).message);
    }
  }

  Future<void> _retryAllFailed() async {
    setState(() => _retryingAll = true);
    final toast = context.toast;
    try {
      final r = await context.api.post<Json>('/bills/payments/retry-failed');
      final failed = r.i('failed');
      toast.show(failed > 0 ? Tone.warning : Tone.success, failed > 0 ? 'Some payments failed again' : 'Failed payments retried', '${r.i('paid')} paid, $failed failed.');
      _loadPayments();
      _loadAccounts();
    } catch (e) {
      toast.error('Couldn’t retry', splitError(e).message);
    } finally {
      if (mounted) setState(() => _retryingAll = false);
    }
  }

  Future<void> _addBiller() async {
    final r = await showBsSheet<Json>(context, title: 'Add a biller', testId: 'biller-form-drawer', builder: (_) => _AddBillerForm(catalog: _catalog));
    if (r == null || !mounted) return;
    context.toast.success('Biller added', '${r.s('nickname')} is ready to pay.');
    setState(() => _tab = 'pay');
    await _loadBillers();
    if (mounted) _choose(r);
  }

  void _removeBiller(Json b) {
    showBsDialog<void>(
      context,
      title: 'Remove ${b.s('nickname')}?',
      testId: 'biller-remove-modal',
      body: (_) => const Text('Any scheduled payments to this biller will be canceled. Past payments stay in your history.'),
      actions: (ctx) => [
        Btn('Keep', kind: BtnKind.secondary, testId: 'biller-remove-cancel', onPressed: () => Navigator.of(ctx).pop()),
        Btn('Remove', kind: BtnKind.danger, testId: 'biller-remove-confirm', onPressed: () async {
          final toast = context.toast;
          try {
            await context.api.delete<dynamic>('/billers/${b.s('id')}');
            toast.success('Biller removed');
            if (ctx.mounted) Navigator.of(ctx).pop();
            if (!mounted) return;
            if (_selected == b.s('id')) setState(() => _selected = null);
            _loadBillers();
            _loadPayments();
          } catch (e) {
            toast.error('Couldn’t remove biller', splitError(e).message);
          }
        }),
      ],
    );
  }

  void _cancelPayment(Json pmt) {
    showBsDialog<void>(
      context,
      title: 'Cancel this scheduled payment?',
      testId: 'payment-cancel-modal',
      body: (_) => Text('${usd(pmt.i('amount'))} to ${pmt.s('nickname')} won’t be paid on ${pmt.s('scheduledFor')}.'),
      actions: (ctx) => [
        Btn('Keep it', kind: BtnKind.secondary, testId: 'payment-cancel-keep', onPressed: () => Navigator.of(ctx).pop()),
        Btn('Cancel payment', kind: BtnKind.danger, testId: 'payment-cancel-confirm', onPressed: () async {
          final toast = context.toast;
          try {
            await context.api.post<dynamic>('/bills/payments/${pmt.s('id')}/cancel');
            toast.success('Scheduled payment canceled');
            if (ctx.mounted) Navigator.of(ctx).pop();
            if (mounted) _loadPayments();
          } catch (e) {
            toast.error('Couldn’t cancel', splitError(e).message);
          }
        }),
      ],
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day + 1);
    final last = DateTime(now.year, now.month, now.day + 90);
    final cur = DateTime.tryParse(_date ?? '');
    final d = await showDatePicker(context: context, initialDate: cur ?? first, firstDate: first, lastDate: last, helpText: 'Pay on');
    if (d != null) {
      setState(() {
        _date = isoOf(d);
        _errors.remove('scheduleFor');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final payments = _payments ?? const <Json>[];
    final scheduled = payments.where((x) => x['status'] == 'scheduled').toList();
    final history = payments.where((x) => x['status'] != 'scheduled').toList();
    return BsScaffold(
      title: 'Bills',
      testId: 'bills-screen',
      body: ScreenBody(
        onRefresh: () async {
          await Future.wait([_loadBillers(), _loadPayments(), _loadAccounts()]);
        },
        band: Band(
          title: 'Bills',
          subtitle: 'Pay utilities, phone, internet and more.',
          actions: [Btn('Add biller', small: true, icon: Icons.add_rounded, testId: 'biller-add', onPressed: _addBiller)],
        ),
        children: [
          PillTabs(
            testId: 'bills-tabs',
            active: _tab,
            onChange: (t) => setState(() => _tab = t),
            tabs: [const TabSpec('pay', 'Pay a bill'), TabSpec('scheduled', 'Scheduled', count: scheduled.length), TabSpec('history', 'History', count: history.length)],
          ),
          if (_tab == 'pay') ..._payTab(context),
          if (_tab == 'history' && history.any((x) => x['status'] == 'failed' && x.i('attempts') < 3))
            Align(
              alignment: Alignment.centerRight,
              child: Btn('Retry failed payments', kind: BtnKind.secondary, icon: Icons.refresh_rounded, loading: _retryingAll, testId: 'history-retry-failed', onPressed: _retryAllFailed),
            ),
          if (_tab != 'pay')
            if (_paymentsError != null)
              LoadError(_paymentsError!, onRetry: _loadPayments, testId: 'payments-error')
            else if (_payments == null)
              const Loading()
            else
              _paymentList(context, _tab == 'scheduled' ? scheduled : history),
        ],
      ),
    );
  }

  List<Widget> _payTab(BuildContext context) {
    final p = context.pal;
    if (_billersError != null) return [LoadError(_billersError!, onRetry: _loadBillers, testId: 'billers-error')];
    final mine = _billers;
    final sel = _sel;
    return [
      Panel(
        padding: EdgeInsets.zero,
        testId: 'my-billers',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHead('Your billers'),
          if (mine == null)
            const Loading(height: 100)
          else if (mine.isEmpty)
            EmptyState(icon: Icons.bolt_rounded, title: 'No billers yet', message: 'Add a biller to pay your bills here.', testId: 'billers-empty', actions: [Btn('Add biller', testId: 'biller-add-empty', onPressed: _addBiller)])
          else
            for (final b in mine)
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border)), color: _selected == b['id'] ? p.sun.withValues(alpha: p.dark ? 0.15 : 0.3) : null),
                child: Row(children: [
                  Expanded(
                    child: Tid.tap(
                      'biller-${b.s('id')}',
                      child: Semantics(
                        selected: _selected == b['id'],
                        button: true,
                        child: InkWell(
                          onTap: () => _choose(b),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                            child: Row(children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle, border: Border.all(color: p.border)),
                                child: Icon(Icons.bolt_rounded, size: 18, color: p.ink),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(b.s('nickname'), style: ts(15, FontWeight.w800, p.text)),
                                  Text('${b.m('biller').s('name')} · ${b.s('consumerNumber')}', style: ts(12.5, FontWeight.w500, p.text2, features: tabular)),
                                ]),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconBtn(Icons.delete_outline_rounded, tooltip: 'Remove ${b.s('nickname')}', testId: 'biller-${b.s('id')}-remove', size: 20, onPressed: () => _removeBiller(b)),
                ]),
              ),
        ]),
      ),
      if (sel == null)
        const Panel(testId: 'bill-placeholder', child: EmptyState(icon: Icons.bolt_rounded, title: 'Choose a biller', message: 'Pick one of your billers to see the latest bill and pay it.'))
      else
        Panel(
          title: sel.s('nickname'),
          subtitle: '${sel.m('biller').s('name')}, ${sel.m('biller').s('fieldLabel')} ${sel.s('consumerNumber')}',
          hard: true,
          testId: 'bill-panel',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
            if (_bill.loading)
              Tid(
                'bill-loading',
                child: Row(children: [
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.ink)),
                  const SizedBox(width: 10),
                  Text('Fetching your latest bill…', style: ts(14.5, FontWeight.w500, p.text2)),
                ]),
              ),
            if (!_bill.loading && _bill.error != null)
              BsAlert(_bill.error, tone: Tone.warning, title: 'Couldn’t fetch your bill', testId: 'bill-fetch-error', actions: [AlertAction('Try again', () => _choose(sel), testId: 'bill-fetch-retry')]),
            if (!_bill.loading && _bill.message != null) BsAlert('${_bill.message} You can still pay an amount of your choice.', tone: Tone.info, testId: 'bill-none-due'),
            if (!_bill.loading && _bill.bill != null)
              Tid.box(
                'bill-details',
                child: Row(children: [
                  _stat(context, 'Amount due', usd(_bill.bill!.i('amount')), 'bill-amount'),
                  const SizedBox(width: 8),
                  _stat(context, 'Due date', isoToUs(_bill.bill!.s('dueDate')), 'bill-due'),
                  const SizedBox(width: 8),
                  _stat(context, 'Bill for', _bill.bill!.s('period'), 'bill-period'),
                ]),
              ),
            if (_outcome != null)
              _outcome!.ok
                  ? BsAlert(null, tone: Tone.success, title: 'Done', testId: 'bill-success', child: Text.rich(TextSpan(style: ts(14.5, FontWeight.w500, p.text, height: 1.4), children: [
                      TextSpan(text: _outcome!.message),
                      if (_outcome!.ref != null) ...[
                        const TextSpan(text: ' Reference '),
                        WidgetSpan(child: Tid('bill-success-ref', child: Text(_outcome!.ref!, style: ts(14.5, FontWeight.w800, p.text, features: tabular)))),
                        const TextSpan(text: '.'),
                      ],
                    ])))
                  : BsAlert(
                      _outcome!.message,
                      tone: Tone.error,
                      title: 'Payment failed',
                      testId: 'bill-failed',
                      actions: _outcome!.paymentId != null && _outcome!.retriesLeft > 0
                          ? [AlertAction('Try again', () => _retry(_outcome!.paymentId!, parseAmount(_amount.text) ?? 0), testId: 'bill-retry')]
                          : const [],
                    ),
            if (!_bill.loading)
              Tid.box(
                'bill-form',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
                  SelectField<String>(
                    label: 'Pay from',
                    value: _accountId.isEmpty ? null : _accountId,
                    options: [for (final a in _accounts) Opt(a.s('id'), '${a.s('name')} ${maskAccount(a.s('number'))}, ${usd(a.i('balance'))}')],
                    onChanged: (v) => setState(() => _accountId = v),
                    error: _errors['accountId'],
                    testId: 'bill-account',
                  ),
                  Field(
                    label: 'Amount (\$)',
                    controller: _amount,
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    error: _errors['amount'],
                    hint: _bill.bill != null ? 'Prefilled from your bill. You can change it.' : 'Enter the amount to pay.',
                    testId: 'bill-amount-input',
                    onChanged: (_) => setState(_errors.clear),
                  ),
                  RadioChoices<String>(
                    label: 'When',
                    value: _when,
                    testId: 'bill-when',
                    options: const [Opt('now', 'Pay now'), Opt('later', 'Schedule for later')],
                    onChanged: (v) => setState(() => _when = v),
                  ),
                  if (_when == 'later')
                    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      DateBox(label: 'Pay on', value: _date, placeholder: 'Choose a date', testId: 'bill-date', onTap: _pickDate, onClear: () => setState(() => _date = null)),
                      FieldMessage(error: _errors['scheduleFor'], hint: 'Between tomorrow and 90 days from now.', testId: 'bill-date'),
                    ]),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Btn(
                      _when == 'later' ? 'Schedule payment' : 'Pay ${parseAmount(_amount.text) != null ? usd(parseAmount(_amount.text)!) : ''}'.trim(),
                      icon: _when == 'later' ? Icons.event_rounded : Icons.check_circle_outline_rounded,
                      loading: _busy,
                      testId: 'bill-pay',
                      onPressed: _pay,
                    ),
                  ),
                ], 14)),
              ),
          ], 12)),
        ),
    ];
  }

  Widget _stat(BuildContext context, String label, String value, String id) {
    final p = context.pal;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: ts(12, FontWeight.w600, p.text2)),
          Tid(id, child: Text(value, style: ts(14.5, FontWeight.w800, p.text, features: tabular))),
        ]),
      ),
    );
  }

  Widget _paymentList(BuildContext context, List<Json> rows) {
    final p = context.pal;
    final sched = _tab == 'scheduled';
    if (rows.isEmpty) {
      return Tid.box(
        sched ? 'scheduled-table' : 'history-table',
        child: EmptyState(
          icon: Icons.event_rounded,
          title: sched ? 'No scheduled payments' : 'No bill payments yet',
          message: sched ? 'Schedule a bill to pay it automatically on a date you choose.' : 'Bills you pay will show up here.',
          testId: sched ? 'scheduled-empty' : 'history-empty',
        ),
      );
    }
    return Tid.box(
      sched ? 'scheduled-table' : 'history-table',
      child: Column(children: gapped([
        for (final x in rows)
          Panel(
            testId: 'payment-${x.s('id')}',
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.s('nickname'), style: ts(15, FontWeight.w800, p.text)),
                    Text(x.s('billerName'), style: ts(13, FontWeight.w500, p.text2)),
                    Text(
                      x['scheduledFor'] != null && x['status'] == 'scheduled' ? 'Pay on ${isoToUs(x.s('scheduledFor'))}' : 'Updated ${fmtDateTime(x.i('updatedAt'))}',
                      style: ts(12.5, FontWeight.w500, p.text2),
                    ),
                  ]),
                ),
                Text(usd(x.i('amount')), style: ts(15.5, FontWeight.w800, p.text, features: tabular)),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                StatusBadge(x.s('status'), testId: 'payment-${x.s('id')}-status'),
                const SizedBox(width: 8),
                if (x.s('failureReason').isNotEmpty && x['status'] == 'failed')
                  Expanded(child: Text(x.s('failureReason'), style: ts(12.5, FontWeight.w600, p.error)))
                else
                  const Spacer(),
                if (x['status'] == 'scheduled')
                  Btn('Cancel', small: true, kind: BtnKind.secondary, testId: 'payment-${x.s('id')}-cancel', onPressed: () => _cancelPayment(x))
                else if (x['status'] == 'failed' && x.i('attempts') < 3)
                  Btn('Try again', small: true, icon: Icons.refresh_rounded, testId: 'payment-${x.s('id')}-retry', onPressed: () => _retry(x.s('id'), x.i('amount')))
                else if (x['status'] == 'failed')
                  Text('No retries left', style: ts(12.5, FontWeight.w600, p.text2))
                else
                  Text(x.s('txnId'), style: ts(12.5, FontWeight.w600, p.text2, features: tabular)),
              ]),
            ]),
          ),
      ], 10)),
    );
  }
}

class _AddBillerForm extends StatefulWidget {
  const _AddBillerForm({required this.catalog});
  final List<Json> catalog;
  @override
  State<_AddBillerForm> createState() => _AddBillerFormState();
}

class _AddBillerFormState extends State<_AddBillerForm> {
  String _category = '';
  String _billerId = '';
  final _consumer = TextEditingController();
  final _nick = TextEditingController();
  final Map<String, String> _errs = {};
  bool _busy = false;

  @override
  void dispose() {
    _consumer.dispose();
    _nick.dispose();
    super.dispose();
  }

  Json? get _def => widget.catalog.where((b) => b['id'] == _billerId).firstOrNone;

  Future<void> _submit() async {
    final errs = <String, String>{};
    if (_billerId.isEmpty) errs['billerId'] = 'Choose a biller.';
    final def = _def;
    if (def != null && !RegExp(def.s('fieldPattern')).hasMatch(_consumer.text.trim().toUpperCase())) {
      errs['consumerNumber'] = 'Enter a valid ${def.s('fieldLabel').toLowerCase()}. ${def.s('fieldHint')}';
    }
    setState(() {
      _errs
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await context.api.post<Json>('/billers', {'category': _category, 'billerId': _billerId, 'consumerNumber': _consumer.text, 'nickname': _nick.text});
      if (mounted) Navigator.of(context).pop(r.m('biller'));
    } catch (e) {
      final s = splitError(e);
      if (mounted) setState(() => _errs[s.field ?? 'consumerNumber'] = s.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final def = _def;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Tid.box(
        'biller-form',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
          Text.rich(TextSpan(style: ts(14.5, FontWeight.w500, p.text2, height: 1.45), children: [
            const TextSpan(text: 'Demo: a number ending in '),
            TextSpan(text: '00', style: ts(14.5, FontWeight.w800, p.text)),
            const TextSpan(text: ' makes the biller fail to respond; ending in '),
            TextSpan(text: '11', style: ts(14.5, FontWeight.w800, p.text)),
            const TextSpan(text: ' means no bill is due.'),
          ])),
          SelectField<String>(
            label: 'Category',
            placeholder: 'Choose a category',
            value: _category.isEmpty ? null : _category,
            options: [for (final e in _cats.entries) Opt(e.key, e.value)],
            onChanged: (v) => setState(() {
              _category = v;
              _billerId = '';
            }),
            testId: 'biller-category',
          ),
          if (_category.isNotEmpty)
            Tid.box(
              'biller-company',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Biller', style: ts(14, FontWeight.w700, p.text)),
                const SizedBox(height: 6),
                Container(
                  height: 280,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: p.edge)),
                  clipBehavior: Clip.antiAlias,
                  child: BillerDirectory(
                    key: ValueKey(_category),
                    category: _category,
                    catalog: widget.catalog,
                    onPick: (id) => setState(() {
                      _billerId = id;
                      _errs.remove('billerId');
                    }),
                  ),
                ),
                const SizedBox(height: 6),
                def != null
                    ? Tid('biller-company-selected', child: Text.rich(TextSpan(style: ts(14, FontWeight.w500, p.text), children: [const TextSpan(text: 'Selected: '), TextSpan(text: def.s('name'), style: ts(14, FontWeight.w800, p.text))])))
                    : Text('Search and choose your biller above.', style: ts(13.5, FontWeight.w500, p.text2)),
                if (_errs['billerId'] != null) FieldMessage(error: _errs['billerId'], testId: 'biller-company'),
              ]),
            ),
          if (def != null)
            Field(
              label: def.s('fieldLabel'),
              controller: _consumer,
              caps: TextCapitalization.characters,
              error: _errs['consumerNumber'],
              hint: def.s('fieldHint'),
              testId: 'biller-consumer',
              onChanged: (v) {
                final up = v.toUpperCase();
                if (up != v) _consumer.value = TextEditingValue(text: up, selection: TextSelection.collapsed(offset: up.length));
              },
            ),
          if (def != null) Field(label: 'Nickname (optional)', controller: _nick, maxLength: 30, error: _errs['nickname'], hint: 'For example, Home electric.', testId: 'biller-nickname'),
          Row(children: [
            Btn('Cancel', kind: BtnKind.secondary, testId: 'biller-form-cancel', onPressed: () => Navigator.of(context).pop()),
            const SizedBox(width: 8),
            Expanded(child: Btn('Add biller', expand: true, loading: _busy, testId: 'biller-form-submit', onPressed: _submit)),
          ]),
        ], 14)),
      ),
    );
  }
}

/// The biller directory: a web page shown inside the app. Search and choose happen in the page.
class BillerDirectory extends StatefulWidget {
  const BillerDirectory({super.key, required this.category, required this.catalog, required this.onPick});
  final String category;
  final List<Json> catalog;
  final ValueChanged<String> onPick;
  @override
  State<BillerDirectory> createState() => _BillerDirectoryState();
}

class _BillerDirectoryState extends State<BillerDirectory> {
  late final WebViewController _web;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel('BugSyndicateBillers', onMessageReceived: (m) {
        try {
          final msg = jsonDecode(m.message) as Map;
          if (msg['ready'] == true) {
            _init();
          } else if (msg['billerId'] != null) {
            widget.onPick(msg['billerId'].toString());
          }
        } catch (_) {/* ignore */}
      })
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) => _init()))
      ..loadFlutterAsset('assets/web/billers.html');
    enableWebDebugging(_web);
  }

  Future<void> _init() async {
    if (_sent) return;
    _sent = true;
    final list = widget.catalog.map((b) => {'id': b['id'], 'name': b['name'], 'category': b['category']}).toList();
    try {
      await _web.runJavaScript('window.bsBillers && window.bsBillers.init(${jsonEncode(list)}, ${jsonEncode(widget.category)})');
    } catch (_) {
      _sent = false;
    }
  }

  @override
  Widget build(BuildContext context) => Tid.box('biller-frame', child: WebViewWidget(controller: _web));
}

/// Opens Bills from anywhere.
void openBills(BuildContext context, {String tab = 'pay'}) => push(context, BillsScreen(tab: tab), '/bills');
