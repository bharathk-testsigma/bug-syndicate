// Testing playground: switch users, reset data, force outcomes, add latency, fail calls, expire sessions,
// set balances and limits, read the API log. Plus mobile extras: which server and sandbox this app uses,
// and the files it has saved. Reachable signed in or out (bugsyndicate://app/playground, ?reset=1 resets).
import 'dart:async';
import 'dart:io';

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
import 'whats_new.dart';

const _outcomes = [
  Opt('auto', 'Automatic (magic amounts)'),
  Opt('success', 'Always succeed'),
  Opt('failed', 'Always fail'),
  Opt('pending', 'Always pending (settles in 60s)'),
  Opt('reversed', 'Succeed, then reverse in 60s'),
];
const _roles = {'u_avery': 'Everyday customer', 'u_nina': 'Brand new, empty', 'u_leo': 'Locked account', 'u_paige': '500+ transactions', 'u_owen': 'Low balance, failures'};
const _magic = [
  ('OTP 123456', 'Always correct'),
  ('OTP 000000', 'Always expired'),
  ('Any other OTP', 'Wrong; 3 strikes cancels'),
  ('Amount \$13', 'Transfer or bill fails after OTP'),
  ('Amount \$777', 'Transfer pending, completes in 60s'),
  ('Amount \$666', 'Transfer succeeds, reverses in 60s'),
  ('Same payee + amount < 2 min', 'Duplicate warning'),
  ('Account 00000000', 'Recipient not found'),
  ('Biller number ends 00', 'Biller not responding'),
  ('Biller number ends 11', 'No bill due'),
  ('Search “zzz”', 'No results'),
  ('3 wrong passwords', 'Locked for 15 minutes'),
];

class PlaygroundScreen extends StatefulWidget {
  const PlaygroundScreen({super.key, this.resetOnOpen = false});
  final bool resetOnOpen;
  @override
  State<PlaygroundScreen> createState() => _PlaygroundScreenState();
}

class _PlaygroundScreenState extends State<PlaygroundScreen> {
  Json? _data;
  String? _error;
  String? _busy;
  Timer? _poll;
  String _balAccount = '';
  final _balAmount = TextEditingController();
  String _limUser = 'u_avery';
  final _limPer = TextEditingController(text: '5000');
  final _limDaily = TextEditingController(text: '10000');
  late final _server = TextEditingController(text: context.api.base);
  List<File> _files = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.resetOnOpen) await _reset(confirmed: true);
      _load();
      _loadFiles();
    });
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _balAmount.dispose();
    _limPer.dispose();
    _limDaily.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final r = await context.api.get<Json>('/playground/state');
      if (mounted) {
        setState(() {
          _data = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && !quiet) setState(() => _error = splitError(e).message);
    }
  }

  Future<void> _loadFiles() async {
    try {
      final f = await listDownloads();
      if (mounted) setState(() => _files = f);
    } catch (_) {/* no files folder yet */}
  }

  Future<void> _run(String label, Future<void> Function() fn, [String? ok]) async {
    setState(() => _busy = label);
    final toast = context.toast;
    try {
      await fn();
      if (ok != null) toast.success(ok);
      await _load(quiet: true);
    } catch (e) {
      toast.error('Didn’t work', splitError(e).message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _config(Map<String, Object?> patch) => _run('cfg', () async {
        final r = await context.api.put<Json>('/playground/config', patch);
        if (mounted && _data != null) setState(() => _data!['config'] = r.m('config'));
      }, 'Saved');

  Future<void> _loginAs(String userId) => _run('login-$userId', () async {
        final r = await context.api.post<Json>('/playground/login-as', {'userId': userId});
        if (mounted) context.session.signIn(r.s('token'), r.m('user'));
      });

  Future<void> _reset({bool confirmed = false}) async {
    if (!confirmed) {
      final ok = await showBsDialog<bool>(
        context,
        title: 'Reset all data?',
        testId: 'pg-reset-modal',
        body: (_) => const Text('Every balance, transaction, recipient and setting goes back to the original seed data. Users registered in this app are removed and everyone is signed out.'),
        actions: (ctx) => [
          Btn('Cancel', kind: BtnKind.secondary, testId: 'pg-reset-cancel', onPressed: () => Navigator.of(ctx).pop(false)),
          Btn('Reset everything', kind: BtnKind.danger, testId: 'pg-reset-confirm', onPressed: () => Navigator.of(ctx).pop(true)),
        ],
      );
      if (ok != true || !mounted) return;
    }
    final session = context.session;
    await _run('reset', () async {
      await context.api.post<dynamic>('/playground/reset');
      if (session.signedIn) {
        session.dropSession();
      } else {
        context.api.token = null;
      }
    }, 'All data reset to the seed');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final session = context.session;
    final cfg = _data?['config'] is Map ? _data!.m('config') : null;
    final users = _data?.l('users') ?? const <Json>[];
    final accounts = _data?.l('accounts') ?? const <Json>[];
    final log = _data?.l('log') ?? const <Json>[];
    String userName(String id) => users.where((u) => u['id'] == id).firstOrNone?.s('name') ?? '';
    final host = Uri.tryParse(context.api.base)?.host ?? context.api.base;
    return BsScaffold(
      title: 'Testing playground',
      testId: 'playground',
      body: ScreenBody(
        onRefresh: _load,
        band: Band(
          title: 'Testing playground',
          actions: [
            Btn('What’s new', small: true, kind: BtnKind.secondary, testId: 'pg-whats-new', onPressed: () => push(context, const WhatsNewScreen(), '/whats-new')),
            Btn('Back to the bank', small: true, kind: BtnKind.secondary, testId: 'pg-back', onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst)),
          ],
          child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Tid('pg-transport', child: _chip(context, 'API: remote server, $host')),
            if (session.signedIn) Tid('pg-current-user', child: Text('Signed in as ${session.email}', style: ts(13.5, FontWeight.w600, p.text2))),
          ]),
        ),
        children: [
          BsAlert('Changes here affect the simulated bank for this app only (sandbox ${context.api.sandbox}). Reset at any time to restore the original seed data.', tone: Tone.info, title: 'For testers only', testId: 'pg-info'),
          if (_error != null) LoadError(_error!, onRetry: _load, testId: 'pg-error'),
          Panel(
            title: 'Test users',
            subtitle: 'Password Test@1234 for everyone. Sign in skips the OTP step.',
            hard: true,
            testId: 'pg-users',
            child: _data == null
                ? const Loading(height: 100)
                : Column(children: [
                    for (final u in users)
                      Tid.box(
                        'pg-user-${u.s('id')}',
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(u.s('name'), style: ts(15, FontWeight.w800, p.text)),
                                  Text(u.s('email'), style: ts(13, FontWeight.w500, p.text2)),
                                  Text(_roles[u.s('id')] ?? 'Registered in this app', style: ts(12.5, FontWeight.w600, p.text2)),
                                ]),
                              ),
                              StatusBadge(u['locked'] == true ? 'locked' : 'active'),
                            ]),
                            const SizedBox(height: 8),
                            Row(children: [
                              Btn('Sign in', small: true, icon: Icons.login_rounded, loading: _busy == 'login-${u.s('id')}', testId: 'pg-login-${u.s('id')}', onPressed: () => _loginAs(u.s('id'))),
                              const SizedBox(width: 8),
                              Btn(u['locked'] == true ? 'Unlock' : 'Lock', small: true, kind: BtnKind.secondary, testId: 'pg-lock-${u.s('id')}', onPressed: () {
                                final locked = u['locked'] == true;
                                _run('lock', () => context.api.post<dynamic>('/playground/lock', {'userId': u['id'], 'locked': !locked}), locked ? 'Unlocked' : 'Locked for 15 minutes');
                              }),
                            ]),
                          ]),
                        ),
                      ),
                  ]),
          ),
          Panel(
            title: 'Data',
            testId: 'pg-data',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
              Text('Restore every user, balance and transaction to the original seed. Signs everyone out.', style: ts(14, FontWeight.w500, p.text2)),
              Align(alignment: Alignment.centerLeft, child: Btn('Reset all data', kind: BtnKind.danger, icon: Icons.restart_alt_rounded, loading: _busy == 'reset', testId: 'pg-reset', onPressed: _reset)),
              Text('Tip: open bugsyndicate://app/playground?reset=1 to reset from a test script.', style: ts(12.5, FontWeight.w500, p.text2)),
            ], 10)),
          ),
          Panel(
            title: 'Scenarios',
            subtitle: 'One tap sets several switches at once.',
            testId: 'pg-scenarios',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (id, label) in const [('healthy', 'Everything healthy'), ('everything-failing', 'Everything failing'), ('slow-network', 'Slow network (3s)'), ('all-pending', 'All transfers pending')])
                Btn(label, small: true, kind: BtnKind.secondary, testId: 'pg-scenario-$id', onPressed: () => _run('scn', () => context.api.post<dynamic>('/playground/scenario', {'name': id}), 'Scenario: $label')),
            ]),
          ),
          if (cfg != null) ...[
            Panel(
              title: 'Outcomes',
              testId: 'pg-outcomes',
              child: Column(children: gapped([
                SelectField<String>(label: 'Transfers', value: cfg.s('transferOutcome'), options: _outcomes, onChanged: (v) => _config({'transferOutcome': v}), testId: 'pg-transfer-outcome'),
                SelectField<String>(
                  label: 'Bill payments',
                  value: cfg.s('billOutcome'),
                  options: _outcomes.where((o) => o.value == 'auto' || o.value == 'success' || o.value == 'failed').toList(),
                  onChanged: (v) => _config({'billOutcome': v}),
                  testId: 'pg-bill-outcome',
                ),
              ], 12)),
            ),
            Panel(
              title: 'Network',
              testId: 'pg-network',
              child: Column(children: gapped([
                SelectField<String>(
                  label: 'Extra delay on every call',
                  value: '${cfg.i('latencyMs')}',
                  options: [for (final v in const [0, 500, 1500, 3000, 8000]) Opt('$v', v == 0 ? 'None' : '${v / 1000} s')],
                  onChanged: (v) => _config({'latencyMs': int.parse(v)}),
                  testId: 'pg-latency',
                ),
                SelectField<String>(
                  label: 'Fail the next calls',
                  value: '${cfg.i('failNextCalls')}',
                  options: [for (final v in const [0, 1, 2, 3, 5]) Opt('$v', v == 0 ? 'None' : 'Next $v')],
                  onChanged: (v) => _config({'failNextCalls': int.parse(v)}),
                  testId: 'pg-fail-next',
                ),
                SwitchRow(label: 'Fail every call', description: 'Simulates being offline.', value: cfg['failAllCalls'] == true, divider: false, testId: 'pg-fail-all', onChanged: (v) => _config({'failAllCalls': v})),
              ], 12)),
            ),
            Panel(
              title: 'Session',
              testId: 'pg-session',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
                SelectField<String>(
                  label: 'Sign out after inactivity',
                  value: '${cfg.i('idleMinutes', 10)}',
                  options: [for (final v in const [1, 2, 5, 10, 30, 60]) Opt('$v', '$v minute${v > 1 ? 's' : ''}')],
                  onChanged: (v) => _config({'idleMinutes': int.parse(v)}),
                  testId: 'pg-idle',
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Btn('Expire all sessions now', kind: BtnKind.secondary, testId: 'pg-expire-session', onPressed: () {
                    _run('exp', () => context.api.post<dynamic>('/playground/expire-session'), 'All sessions expired. The next action in the bank will ask to sign in again.');
                  }),
                ),
              ], 12)),
            ),
          ],
          Panel(
            title: 'Set a balance',
            subtitle: 'Records the difference as a Deposit or Adjustment, so history and totals still add up.',
            testId: 'pg-balance',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
              SelectField<String>(
                label: 'Account',
                placeholder: 'Choose an account',
                value: _balAccount.isEmpty ? null : _balAccount,
                options: [for (final a in accounts) Opt(a.s('id'), '${userName(a.s('userId'))}, ${a.s('name')} ${a.s('number')}, ${usd(a.i('balance'))}')],
                onChanged: (v) => setState(() => _balAccount = v),
                testId: 'pg-balance-account',
              ),
              Field(label: 'New balance (\$)', controller: _balAmount, keyboard: const TextInputType.numberWithOptions(decimal: true), testId: 'pg-balance-amount', onChanged: (_) => setState(() {})),
              Align(
                alignment: Alignment.centerLeft,
                child: Btn('Set balance', loading: _busy == 'bal', testId: 'pg-balance-save', onPressed: _balAccount.isEmpty || _balAmount.text.isEmpty
                    ? null
                    : () => _run('bal', () => context.api.post<dynamic>('/playground/balance', {'accountId': _balAccount, 'amount': _balAmount.text}), 'Balance updated')),
              ),
            ], 12)),
          ),
          Panel(
            title: 'Transfer limits',
            testId: 'pg-limits',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
              SelectField<String>(
                label: 'User',
                value: _limUser,
                options: [for (final u in users) Opt(u.s('id'), '${u.s('name')}: ${usd(u.i('perTxnLimit'))} per transfer, ${usd(u.i('dailyLimit'))} a day')],
                onChanged: (v) {
                  final u = users.where((x) => x['id'] == v).firstOrNone;
                  setState(() {
                    _limUser = v;
                    _limPer.text = '${(u?.i('perTxnLimit') ?? 0) ~/ 100}';
                    _limDaily.text = '${(u?.i('dailyLimit') ?? 0) ~/ 100}';
                  });
                },
                testId: 'pg-limits-user',
              ),
              Row(children: [
                Expanded(child: Field(label: 'Per transfer (\$)', controller: _limPer, keyboard: TextInputType.number, testId: 'pg-limits-per')),
                const SizedBox(width: 10),
                Expanded(child: Field(label: 'Per day (\$)', controller: _limDaily, keyboard: TextInputType.number, testId: 'pg-limits-daily')),
              ]),
              Align(
                alignment: Alignment.centerLeft,
                child: Btn('Save limits', loading: _busy == 'lim', testId: 'pg-limits-save', onPressed: () {
                  _run('lim', () async {
                    await context.api.post<dynamic>('/playground/limits', {'userId': _limUser, 'perTxnLimit': _limPer.text, 'dailyLimit': _limDaily.text});
                    if (mounted) await context.session.refresh();
                  }, 'Limits updated');
                }),
              ),
            ], 12)),
          ),
          Panel(
            title: 'API log',
            subtitle: 'The last 100 calls to this sandbox on the server.',
            testId: 'pg-log',
            action: Row(mainAxisSize: MainAxisSize.min, children: [
              IconBtn(Icons.refresh_rounded, tooltip: 'Refresh', testId: 'pg-log-refresh', onPressed: _load),
              IconBtn(Icons.delete_sweep_outlined, tooltip: 'Clear', testId: 'pg-log-clear', onPressed: () => _run('log', () => context.api.delete<dynamic>('/playground/log'))),
            ]),
            child: Tid.box(
              'pg-log-table',
              child: log.isEmpty
                  ? Text('No calls yet.', style: ts(14, FontWeight.w500, p.text2))
                  : Column(children: [
                      for (final l in log.take(100))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(children: [
                            SizedBox(width: 74, child: Text(fmtTime(l.i('at')), style: ts(12, FontWeight.w600, p.text2, features: tabular))),
                            Expanded(
                              child: Text('${l.s('method')} ${l.s('path')}${l.s('code').isNotEmpty ? ' (${l.s('code')})' : ''}', style: ts(12.5, FontWeight.w600, p.text)),
                            ),
                            Text(l.i('status') == 0 ? 'NET' : '${l.i('status')}',
                                style: ts(12.5, FontWeight.w800, l.i('status') == 0 || l.i('status') >= 400 ? p.error : p.success, features: tabular)),
                          ]),
                        ),
                    ]),
            ),
          ),
          Panel(
            title: 'Magic values',
            subtitle: 'Stable forever. Safe to hard-code in tests.',
            testId: 'pg-magic',
            child: Column(children: [
              for (final (k, v) in _magic)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: _chip(context, k)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(v, style: ts(13.5, FontWeight.w600, p.text))),
                  ]),
                ),
            ]),
          ),
          Panel(
            title: 'Server and sandbox',
            subtitle: 'Which Bug Syndicate server this app talks to. Each install has its own sandbox of test data.',
            testId: 'pg-server',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
              Kv([
                KvRow('Server', context.api.base, testId: 'pg-server-current'),
                KvRow('Sandbox', context.api.sandbox, testId: 'pg-sandbox'),
              ]),
              Field(label: 'Server URL', controller: _server, keyboard: TextInputType.url, hint: 'Ends in /api. Default: $defaultApiBase', testId: 'pg-server-url'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Btn('Use this server', small: true, testId: 'pg-server-save', onPressed: () async {
                  final session = context.session;
                  await context.api.setBase(_server.text);
                  session.dropSession('Server changed. Sign in again.');
                  if (mounted) {
                    context.toast.success('Server changed', context.api.base);
                    setState(() {});
                    _load();
                  }
                }),
                Btn('Use the default', small: true, kind: BtnKind.secondary, testId: 'pg-server-default', onPressed: () async {
                  final session = context.session;
                  await context.api.resetBase();
                  session.dropSession('Server changed. Sign in again.');
                  if (mounted) {
                    _server.text = context.api.base;
                    setState(() {});
                    _load();
                  }
                }),
                Btn('Start a new sandbox', small: true, kind: BtnKind.secondary, testId: 'pg-new-sandbox', onPressed: () async {
                  final session = context.session;
                  await context.api.newSandbox();
                  session.dropSession('New sandbox. Sign in again.');
                  if (mounted) {
                    context.toast.success('New sandbox', context.api.sandbox);
                    setState(() {});
                    _load();
                  }
                }),
              ]),
            ], 12)),
          ),
          Panel(
            title: 'Files saved on this device',
            subtitle: 'Receipts, statements and exports, in the app’s Downloads folder.',
            testId: 'pg-files',
            action: IconBtn(Icons.refresh_rounded, tooltip: 'Refresh files', testId: 'pg-files-refresh', onPressed: _loadFiles),
            child: _files.isEmpty
                ? Text('No files yet.', style: ts(14, FontWeight.w500, p.text2))
                : Column(children: [
                    for (final f in _files)
                      Tid.box(
                        'pg-file-${f.uri.pathSegments.last}',
                        child: Row(children: [
                          Expanded(child: Text(f.uri.pathSegments.last, style: ts(13.5, FontWeight.w600, p.text))),
                          Text('${(f.lengthSync() / 1024).toStringAsFixed(1)} KB', style: ts(12.5, FontWeight.w500, p.text2)),
                          IconBtn(Icons.ios_share_rounded, tooltip: 'Share ${f.uri.pathSegments.last}', size: 18, onPressed: () => shareFile(f)),
                        ]),
                      ),
                  ]),
          ),
          Text('Device calls this session: ${context.api.callLog.length}', style: ts(12.5, FontWeight.w500, p.text2)),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String text) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.edge)),
      child: Text(text, style: ts(12.5, FontWeight.w700, p.text)),
    );
  }
}
