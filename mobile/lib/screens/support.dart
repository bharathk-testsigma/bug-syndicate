// Help: support requests (a transfer question needs the transfer reference), replies, resolve and reopen.
import 'package:flutter/material.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/forms.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});
  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  List<Json>? _tickets;
  String? _error;
  bool _creating = false;
  final _subject = TextEditingController();
  final _message = TextEditingController();
  final _reference = TextEditingController();
  String _category = '';
  final Map<String, String> _errors = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/tickets');
      if (mounted) setState(() => _tickets = r.l('tickets'));
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  Future<void> _create() async {
    final errs = <String, String>{};
    if (_subject.text.trim().length < 5) errs['subject'] = 'Write a subject between 5 and 100 characters.';
    if (_category.isEmpty) errs['category'] = 'Choose a topic.';
    if (_message.text.trim().length < 10) errs['message'] = 'Describe the problem in 10 to 2,000 characters.';
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;
    setState(() => _busy = true);
    final toast = context.toast;
    try {
      final r = await context.api.post<Json>('/tickets', {'subject': _subject.text, 'category': _category, 'message': _message.text, 'reference': _reference.text});
      final t = r.m('ticket');
      toast.success('Request sent', 'Your reference is ${t.s('id')}.');
      if (!mounted) return;
      setState(() {
        _creating = false;
        _subject.clear();
        _message.clear();
        _reference.clear();
        _category = '';
      });
      await push(context, TicketScreen(id: t.s('id')), '/support/${t.s('id')}');
      if (mounted) _load();
    } catch (e) {
      final s = splitError(e);
      if (mounted) setState(() => _errors[s.field ?? 'message'] = s.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final tickets = _tickets;
    return BsScaffold(
      title: 'Help',
      testId: 'support-screen',
      body: ScreenBody(
        onRefresh: _load,
        band: Band(
          title: 'Help',
          subtitle: 'Ask us anything. We reply within 1 working day.',
          actions: [if (!_creating) Btn('New request', small: true, icon: Icons.add_comment_outlined, testId: 'ticket-new', onPressed: () => setState(() => _creating = true))],
        ),
        children: [
          if (_creating)
            Panel(
              title: 'New support request',
              hard: true,
              testId: 'ticket-form-card',
              child: Tid.box(
                'ticket-form',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
                  Field(label: 'Subject', controller: _subject, maxLength: 100, error: _errors['subject'], testId: 'ticket-subject', onChanged: (_) => setState(() => _errors.remove('subject'))),
                  SelectField<String>(
                    label: 'Topic',
                    placeholder: 'Choose a topic',
                    value: _category.isEmpty ? null : _category,
                    options: [for (final c in const ['Account', 'Transfers', 'Cards', 'Bills', 'Other']) Opt(c, c)],
                    onChanged: (v) => setState(() {
                      _category = v;
                      _errors.remove('category');
                    }),
                    error: _errors['category'],
                    testId: 'ticket-category',
                  ),
                  if (_category == 'Transfers')
                    Field(
                      label: 'Transfer reference',
                      controller: _reference,
                      maxLength: 20,
                      caps: TextCapitalization.characters,
                      error: _errors['reference'],
                      hint: 'Starts with BGS. You’ll find it on your transfer receipt.',
                      testId: 'ticket-reference',
                      onChanged: (v) {
                        final up = v.toUpperCase();
                        if (up != v) _reference.value = TextEditingValue(text: up, selection: TextSelection.collapsed(offset: up.length));
                        setState(() => _errors.remove('reference'));
                      },
                    ),
                  Field(
                    label: 'What happened?',
                    controller: _message,
                    maxLines: 5,
                    minLines: 3,
                    maxLength: 2000,
                    error: _errors['message'],
                    hint: '${grouped(_message.text.length)}/2,000 characters. Don’t include your password or OTP.',
                    testId: 'ticket-message',
                    onChanged: (_) => setState(() => _errors.remove('message')),
                  ),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Btn('Cancel', kind: BtnKind.secondary, testId: 'ticket-cancel', onPressed: () => setState(() {
                          _creating = false;
                          _errors.clear();
                        })),
                    const SizedBox(width: 8),
                    Btn('Send request', loading: _busy, testId: 'ticket-submit', onPressed: _create),
                  ]),
                ], 14)),
              ),
            ),
          if (_error != null) LoadError(_error!, onRetry: _load, testId: 'tickets-error'),
          Tid.box(
            'tickets-table',
            child: tickets == null
                ? (_error == null ? const Loading() : const SizedBox.shrink())
                : tickets.isEmpty
                    ? const Panel(child: EmptyState(icon: Icons.support_agent_rounded, title: 'No support requests', message: 'If something isn’t working, send us a request.', testId: 'tickets-empty'))
                    : Column(children: gapped([
                        for (final t in tickets)
                          Tid.tap(
                            'ticket-${t.s('id')}',
                            child: Semantics(
                              button: true,
                              label: '${t.s('id')}: ${t.s('subject')}, ${t.s('status')}. Open',
                              child: InkWell(
                                onTap: () async {
                                  await push(context, TicketScreen(id: t.s('id')), '/support/${t.s('id')}');
                                  if (mounted) _load();
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Panel(
                                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                                  child: Row(children: [
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(t.s('id'), style: ts(12.5, FontWeight.w700, p.text2, features: tabular)),
                                        Text(t.s('subject'), style: ts(15, FontWeight.w800, p.text)),
                                        Text('${t.s('category')} · ${relDay(t.i('updatedAt'))}', style: ts(12.5, FontWeight.w500, p.text2)),
                                      ]),
                                    ),
                                    StatusBadge(t.s('status'), testId: 'ticket-${t.s('id')}-status'),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                      ], 10)),
          ),
        ],
      ),
    );
  }
}

class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.id});
  final String id;
  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  Json? _t;
  String? _error;
  final _reply = TextEditingController();
  String? _replyErr;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/tickets/${widget.id}');
      if (mounted) setState(() => _t = r.m('ticket'));
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  Future<void> _send() async {
    if (_reply.text.trim().length < 2) {
      setState(() => _replyErr = 'Write a reply between 2 and 2,000 characters.');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await context.api.post<Json>('/tickets/${widget.id}/messages', {'text': _reply.text});
      if (!mounted) return;
      setState(() {
        _t = r.m('ticket');
        _reply.clear();
        _replyErr = null;
      });
    } catch (e) {
      if (mounted) setState(() => _replyErr = splitError(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolve() async {
    final toast = context.toast;
    try {
      final r = await context.api.post<Json>('/tickets/${widget.id}/resolve');
      if (mounted) setState(() => _t = r.m('ticket'));
      toast.success('Request closed');
    } catch (e) {
      toast.error('Couldn’t close', splitError(e).message);
    }
  }


  Widget _message(BuildContext context, int i, Json m) {
    final p = context.pal;
    return Tid.box(
      'ticket-message-$i',
      child: Align(
        alignment: m['from'] == 'user' ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: m['from'] == 'user' ? p.sun.withValues(alpha: p.dark ? 0.15 : 0.35) : p.surface2,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${m['from'] == 'user' ? 'You' : 'Bug Syndicate support'}, ${relDay(m.i('at'))}', style: ts(12, FontWeight.w600, p.text2)),
            const SizedBox(height: 4),
            Text(m.s('text'), style: ts(14.5, FontWeight.w500, p.text, height: 1.4)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = _t;
    return BsScaffold(
      title: t?.s('subject') ?? 'Support request',
      testId: 'ticket-screen',
      body: ScreenBody(
        onRefresh: _load,
        band: Band(
          title: t?.s('subject') ?? 'Support request',
          subtitle: t == null ? null : '${t.s('category')}, opened ${fmtDateTime(t.i('createdAt'))}. Reference ${t.s('id')}',
          actions: t == null
              ? const []
              : [
                  StatusBadge(t.s('status'), testId: 'ticket-status'),
                  if (t.s('status') != 'resolved') Btn('Mark as resolved', small: true, kind: BtnKind.secondary, testId: 'ticket-resolve', onPressed: _resolve),
                ],
        ),
        children: [
          if (_error != null) LoadError(_error!, onRetry: _load, testId: 'ticket-error'),
          if (t == null && _error == null) const Loading(),
          if (t != null)
            Panel(
              testId: 'ticket-thread',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i < t.l('messages').length; i++)
                  _message(context, i, t.l('messages')[i]),
                const SizedBox(height: 8),
                Tid.box(
                  'ticket-reply-form',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
                    if (t.s('status') == 'resolved') const BsAlert('This request is resolved. Replying will reopen it.', tone: Tone.info),
                    Field(label: 'Your reply', controller: _reply, maxLines: 4, minLines: 2, maxLength: 2000, error: _replyErr, testId: 'ticket-reply', onChanged: (_) => setState(() => _replyErr = null)),
                    Row(children: [
                      LinkBtn('Back to all requests', small: true, testId: 'ticket-back', onTap: () => Navigator.of(context).maybePop()),
                      const Spacer(),
                      Btn('Send reply', loading: _busy, testId: 'ticket-reply-send', onPressed: _send),
                    ]),
                  ], 12)),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}
