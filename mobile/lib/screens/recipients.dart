// Recipients: saved people and accounts, search, add (with routing lookup and a code), verify, nickname, remove.
import 'package:flutter/material.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/forms.dart';
import '../ui/otp.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';

class RecipientsScreen extends StatefulWidget {
  const RecipientsScreen({super.key, this.add = false});
  final bool add;
  @override
  State<RecipientsScreen> createState() => _RecipientsScreenState();
}

class _RecipientsScreenState extends State<RecipientsScreen> {
  List<Json>? _list;
  int? _total;
  String? _error;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      if (widget.add) _openAdd();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/recipients');
      if (!mounted) return;
      setState(() {
        _list = r.l('recipients');
        _total = r['total'] == null ? null : r.i('total');
      });
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  Future<void> _openAdd() async {
    final r = await showBsSheet<Json>(context, title: 'Add a recipient', testId: 'recipient-form-drawer', builder: (ctx) => const _AddRecipientForm());
    if (r == null || !mounted) return;
    _load();
    _verify(r.m('challenge'), r.m('recipient').s('name'));
  }

  void _verify(Json challenge, String name) {
    final api = context.api;
    final toast = context.toast;
    showOtpDialog(
      context,
      title: 'Verify $name',
      challenge: challenge,
      testId: 'recipient-otp',
      confirmLabel: 'Verify recipient',
      onVerify: (code) async {
        await api.post<dynamic>('/recipients/verify', {'challengeId': challenge['id'], 'code': code});
        toast.success('$name is verified', 'You can now send up to \$5,000.00 per transfer.');
        _load();
      },
      onAbort: (m) {
        toast.error('Verification canceled', m);
        _load();
      },
      onCancel: () {
        toast.info('Saved as unverified', 'You can send up to \$1,000.00 until you verify.');
        _load();
      },
    );
  }

  Future<void> _startVerify(Json b) async {
    try {
      final r = await context.api.post<Json>('/recipients/${b.s('id')}/verify');
      if (mounted) _verify(r.m('challenge'), b.s('name'));
    } catch (e) {
      if (mounted) context.toast.error('Couldn’t start verification', splitError(e).message);
    }
  }

  void _remove(Json b) {
    var busy = false;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => BsDialog(
          title: 'Remove ${b.s('name')}?',
          testId: 'recipient-delete-modal',
          body: const Text('You won’t be able to send money to this account until you add it again. Past transactions stay in your history.'),
          actions: [
            Btn('Keep', kind: BtnKind.secondary, testId: 'recipient-delete-cancel', onPressed: () => Navigator.of(ctx).pop()),
            Btn('Remove', kind: BtnKind.danger, loading: busy, testId: 'recipient-delete-confirm', onPressed: () async {
              setD(() => busy = true);
              try {
                await context.api.delete<dynamic>('/recipients/${b.s('id')}');
                if (!mounted) return;
                context.toast.success('${b.s('name')} removed');
                if (ctx.mounted) Navigator.of(ctx).pop();
                _load();
              } catch (e) {
                if (!mounted) return;
                context.toast.error('Couldn’t remove recipient', splitError(e).message);
                if (ctx.mounted) setD(() => busy = false);
              }
            }),
          ],
        ),
      ),
    );
  }

  void _editNick(Json b) {
    final ctrl = TextEditingController(text: b.s('nickname'));
    var busy = false;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => BsDialog(
          title: 'Edit nickname',
          testId: 'recipient-edit-modal',
          body: Field(label: 'Nickname', controller: ctrl, maxLength: 20, hint: 'Up to 20 characters.', testId: 'recipient-edit-nickname', autofocus: true),
          actions: [
            Btn('Cancel', kind: BtnKind.secondary, testId: 'recipient-edit-cancel', onPressed: () => Navigator.of(ctx).pop()),
            Btn('Save', loading: busy, testId: 'recipient-edit-save', onPressed: () async {
              setD(() => busy = true);
              try {
                await context.api.patch<dynamic>('/recipients/${b.s('id')}', {'nickname': ctrl.text});
                if (!mounted) return;
                context.toast.success('Nickname saved');
                if (ctx.mounted) Navigator.of(ctx).pop();
                _load();
              } catch (e) {
                if (!mounted) return;
                context.toast.error('Couldn’t save', splitError(e).message);
                if (ctx.mounted) setD(() => busy = false);
              }
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final q = _q.text.trim().toLowerCase();
    final rows = (_list ?? const <Json>[])
        .where((b) => q.isEmpty || [b.s('name'), b.s('nickname'), b.s('bank'), b.s('accountNumber')].any((v) => v.toLowerCase().contains(q)))
        .toList();
    return BsScaffold(
      title: 'Recipients',
      testId: 'recipients-screen',
      body: ScreenBody(
        onRefresh: _load,
        band: Band(
          title: 'Recipients',
          subtitle: _total == null ? 'People and accounts you can send money to.' : null,
          actions: [Btn('Add recipient', small: true, icon: Icons.person_add_alt_rounded, testId: 'recipient-add', onPressed: _openAdd)],
          child: _total == null
              ? null
              : Text.rich(TextSpan(style: ts(14.5, FontWeight.w500, p.dark ? p.text2 : const Color(0xFF3A4560), height: 1.4), children: [
                  WidgetSpan(child: Tid('recipients-count', child: Text('$_total saved ${_total == 1 ? 'recipient' : 'recipients'}', style: ts(14.5, FontWeight.w700, p.text)))),
                  const TextSpan(text: '. People and accounts you can send money to.'),
                ])),
        ),
        children: [
          if (_error != null) LoadError(_error!, onRetry: _load, testId: 'recipients-error'),
          if (_list == null && _error == null) const Loading(),
          if ((_list?.length ?? 0) > 0) SearchBox(controller: _q, onChanged: (_) => setState(() {}), placeholder: 'Search by name, nickname or bank', testId: 'recipient-search'),
          if (_list != null)
            Tid.box(
              'recipients-table',
              child: rows.isEmpty
                  ? (q.isNotEmpty
                      ? EmptyState(
                          icon: Icons.people_outline_rounded,
                          title: 'No recipients match “${_q.text}”',
                          message: 'Check the spelling or clear the search.',
                          testId: 'recipients-no-results',
                          actions: [Btn('Clear search', kind: BtnKind.secondary, testId: 'recipient-clear-search', onPressed: () => setState(_q.clear))],
                        )
                      : EmptyState(
                          icon: Icons.people_outline_rounded,
                          title: 'No recipients yet',
                          message: 'Add someone to start sending money.',
                          testId: 'recipients-empty',
                          actions: [Btn('Add recipient', testId: 'recipient-add-empty', onPressed: _openAdd)],
                        ))
                  : Column(children: gapped([for (final b in rows) _RecipientCard(b, onSend: () => openTransfer(context, TransferArgs(recipientId: b.s('id'))), onVerify: () => _startVerify(b), onEdit: () => _editNick(b), onRemove: () => _remove(b))], 10)),
            ),
        ],
      ),
    );
  }
}

class _RecipientCard extends StatelessWidget {
  const _RecipientCard(this.b, {required this.onSend, required this.onVerify, required this.onEdit, required this.onRemove});
  final Json b;
  final VoidCallback onSend, onVerify, onEdit, onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final id = b.s('id');
    final verified = b['verified'] == true;
    return Panel(
      testId: 'recipient-$id',
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.s('name'), style: ts(16, FontWeight.w800, p.text)),
              if (b.s('nickname').isNotEmpty) Text(b.s('nickname'), style: ts(13.5, FontWeight.w600, p.text2)),
              const SizedBox(height: 4),
              Text(b.s('bank'), style: ts(14, FontWeight.w600, p.text)),
              Text('${maskAccount(b.s('accountNumber'))}, routing ${b.s('routing')}', style: ts(13, FontWeight.w500, p.text2, features: tabular)),
              Text('Added ${fmtDate(b.i('createdAt'))}', style: ts(12.5, FontWeight.w500, p.text2)),
            ]),
          ),
          Padding(padding: const EdgeInsets.only(right: 8), child: StatusBadge(verified ? 'verified' : 'unverified', testId: 'recipient-$id-status')),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Btn('Send', small: true, icon: Icons.send_rounded, testId: 'recipient-$id-send', onPressed: onSend),
          if (!verified) ...[const SizedBox(width: 6), Btn('Verify', small: true, kind: BtnKind.secondary, icon: Icons.verified_user_outlined, testId: 'recipient-$id-verify', onPressed: onVerify)],
          const Spacer(),
          IconBtn(Icons.edit_outlined, tooltip: 'Edit nickname for ${b.s('name')}', testId: 'recipient-$id-edit', onPressed: onEdit, size: 20),
          IconBtn(Icons.delete_outline_rounded, tooltip: 'Remove ${b.s('name')}', testId: 'recipient-$id-delete', onPressed: onRemove, size: 20),
        ]),
      ]),
    );
  }
}

class _AddRecipientForm extends StatefulWidget {
  const _AddRecipientForm();
  @override
  State<_AddRecipientForm> createState() => _AddRecipientFormState();
}

class _AddRecipientFormState extends State<_AddRecipientForm> {
  final _name = TextEditingController();
  final _acct = TextEditingController();
  final _confirm = TextEditingController();
  final _routing = TextEditingController();
  final _nick = TextEditingController();
  final _routingFocus = FocusNode();
  final Map<String, String> _errors = {};
  String? _formError;
  String? _bank;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _routingFocus.addListener(() {
      if (!_routingFocus.hasFocus) _lookup();
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _acct, _confirm, _routing, _nick]) {
      c.dispose();
    }
    _routingFocus.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    setState(() => _bank = null);
    final r = _routing.text;
    if (!validRouting(r)) {
      if (r.isNotEmpty) setState(() => _errors['routing'] = 'Enter a valid 9-digit routing number, like 112000134.');
      return;
    }
    try {
      final res = await context.api.get<Json>('/routing/$r');
      if (mounted) setState(() => _bank = res.s('bank'));
    } catch (_) {/* shown on submit */}
  }

  Future<void> _submit() async {
    setState(() => _formError = null);
    final errs = <String, String>{};
    if (_name.text.trim().isEmpty) errs['name'] = 'Enter the account holder’s name.';
    if (!RegExp(r'^\d{8,18}$').hasMatch(_acct.text.replaceAll(RegExp(r'\s'), ''))) errs['accountNumber'] = 'Enter a valid account number. It has 8 to 18 digits.';
    if (_confirm.text.replaceAll(RegExp(r'\s'), '') != _acct.text.replaceAll(RegExp(r'\s'), '')) errs['confirmAccountNumber'] = 'The account numbers don’t match.';
    if (!validRouting(_routing.text)) errs['routing'] = 'Enter a valid 9-digit routing number, like 112000134.';
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await context.api.post<Json>('/recipients', {
        'name': _name.text,
        'accountNumber': _acct.text,
        'confirmAccountNumber': _confirm.text,
        'routing': _routing.text,
        'nickname': _nick.text,
      });
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      final s = splitError(e);
      if (!mounted) return;
      setState(() {
        if (s.field != null && const ['name', 'accountNumber', 'confirmAccountNumber', 'routing', 'nickname'].contains(s.field)) {
          _errors[s.field!] = s.message;
        } else {
          _formError = s.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    void clear(String k) => setState(() => _errors.remove(k));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Tid.box(
        'recipient-form',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
          Text.rich(TextSpan(style: ts(14.5, FontWeight.w500, p.text2, height: 1.45), children: [
            const TextSpan(text: 'We’ll check the account and send you a code to confirm. Demo: account '),
            TextSpan(text: '00000000', style: ts(14.5, FontWeight.w800, p.text)),
            const TextSpan(text: ' is always “not found”.'),
          ])),
          if (_formError != null) BsAlert(_formError, tone: Tone.error, testId: 'recipient-form-error'),
          Field(label: 'Account holder’s name', controller: _name, caps: TextCapitalization.words, error: _errors['name'], testId: 'recipient-name', onChanged: (_) => clear('name')),
          Field(label: 'Account number', controller: _acct, keyboard: TextInputType.number, error: _errors['accountNumber'], testId: 'recipient-account', onChanged: (_) => clear('accountNumber')),
          Field(
            label: 'Confirm account number',
            controller: _confirm,
            keyboard: TextInputType.number,
            error: _errors['confirmAccountNumber'],
            hint: 'Type it again. Pasting is turned off to avoid mistakes.',
            testId: 'recipient-confirm-account',
            enableInteractiveSelection: false,
            contextMenuBuilder: (context, state) => const SizedBox.shrink(),
            onChanged: (_) => clear('confirmAccountNumber'),
          ),
          Field(
            label: 'Routing number',
            controller: _routing,
            focusNode: _routingFocus,
            keyboard: TextInputType.number,
            maxLength: 9,
            formatters: [digitsOnly],
            error: _errors['routing'],
            success: _bank,
            hint: '9 digits, on the bottom left of a check. Bug Syndicate is 112000134.',
            testId: 'recipient-routing',
            onChanged: (v) {
              clear('routing');
              if (v.length == 9) _lookup();
            },
          ),
          Field(label: 'Nickname (optional)', controller: _nick, maxLength: 20, error: _errors['nickname'], testId: 'recipient-nickname', onChanged: (_) => clear('nickname')),
          Row(children: [
            Btn('Cancel', kind: BtnKind.secondary, testId: 'recipient-form-cancel', onPressed: () => Navigator.of(context).pop()),
            const SizedBox(width: 8),
            Expanded(child: Btn('Add and verify', expand: true, loading: _busy, testId: 'recipient-form-submit', onPressed: _submit)),
          ]),
        ], 14)),
      ),
    );
  }
}
