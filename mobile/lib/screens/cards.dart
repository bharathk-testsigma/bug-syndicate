// Cards: freeze and unfreeze, show details with a code, report and replace, spending limits and controls,
// card activity, and cards held at other banks.
import 'dart:async';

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

class CardsTab extends StatefulWidget {
  const CardsTab({super.key});
  @override
  State<CardsTab> createState() => _CardsTabState();
}

class _CardsTabState extends State<CardsTab> {
  List<Json>? _cards;
  String? _error;
  String? _selId;
  Json? _limits;
  String? _limitErr;
  String? _busy;
  bool _freezeOpen = false;
  ({String id, String number, String cvv})? _revealed;
  Timer? _revealTimer;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/cards');
      if (!mounted) return;
      setState(() {
        _cards = r.l('cards');
        _syncLimits();
      });
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  Json? get _card {
    final cards = _cards ?? const <Json>[];
    if (cards.isEmpty) return null;
    return cards.where((c) => c['id'] == _selId).firstOrNone ?? cards.where((c) => c['status'] == 'active').firstOrNone ?? cards.first;
  }

  void _syncLimits() {
    final c = _card;
    _selId = c?.s('id');
    _limits = c == null ? null : Map<String, dynamic>.from(c.m('limits'));
    _limitErr = null;
  }

  void _replace(Json c) {
    _cards = [for (final x in _cards ?? const <Json>[]) x['id'] == c['id'] ? c : x];
    _version++;
  }

  Future<void> _act(String kind) async {
    final card = _card;
    if (card == null) return;
    setState(() => _busy = kind);
    final toast = context.toast;
    try {
      final r = await context.api.post<Json>('/cards/${card.s('id')}/$kind');
      if (!mounted) return;
      setState(() {
        _replace(r.m('card'));
        _freezeOpen = false;
        _syncLimits();
      });
      toast.success(kind == 'freeze' ? 'Card frozen' : 'Card unfrozen', kind == 'freeze' ? 'New payments will be declined until you unfreeze it.' : 'Your card works again.');
    } catch (e) {
      toast.error('Something went wrong', splitError(e).message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _saveLimits() async {
    final card = _card;
    if (card == null || _limits == null) return;
    setState(() {
      _busy = 'limits';
      _limitErr = null;
    });
    try {
      final r = await context.api.put<Json>('/cards/${card.s('id')}/limits', _limits);
      if (!mounted) return;
      setState(() => _replace(r.m('card')));
      context.toast.success('Limits saved');
    } catch (e) {
      if (mounted) setState(() => _limitErr = splitError(e).message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _startReveal() async {
    final card = _card;
    if (card == null) return;
    final api = context.api;
    final toast = context.toast;
    try {
      final r = await api.post<Json>('/cards/${card.s('id')}/reveal');
      if (!mounted) return;
      final ch = r.m('challenge');
      await showOtpDialog(
        context,
        title: 'Show card details',
        challenge: ch,
        testId: 'card-reveal-otp',
        confirmLabel: 'Show details',
        onVerify: (code) async {
          final d = await api.post<Json>('/cards/reveal/verify', {'challengeId': ch['id'], 'code': code});
          if (!mounted) return;
          setState(() {
            _revealed = (id: card.s('id'), number: d.s('number'), cvv: d.s('cvv'));
            _version++;
          });
          _revealTimer?.cancel();
          _revealTimer = Timer(const Duration(seconds: 30), () {
            if (mounted) setState(() => _revealed = null);
          });
          toast.info('Card details shown for 30 seconds');
        },
        onAbort: (m) => toast.error('Canceled', m),
      );
    } catch (e) {
      toast.error('Couldn’t show card details', splitError(e).message);
    }
  }

  Future<void> _report() async {
    final card = _card;
    if (card == null) return;
    String reason = '';
    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => BsDialog(
          title: 'What happened to your card?',
          testId: 'report-modal',
          body: RadioChoices<String>(
            label: 'Reason',
            value: reason.isEmpty ? null : reason,
            inline: false,
            testId: 'report-reason',
            options: const [Opt('lost', 'I lost it'), Opt('stolen', 'It was stolen'), Opt('damaged', 'It’s damaged')],
            onChanged: (v) => setD(() => reason = v),
          ),
          actions: [
            Btn('Cancel', kind: BtnKind.secondary, testId: 'report-cancel', onPressed: () => Navigator.of(ctx).pop(false)),
            Btn('Continue', testId: 'report-next', onPressed: reason.isEmpty ? null : () => Navigator.of(ctx).pop(true)),
          ],
        ),
      ),
    );
    if (step1 != true || !mounted) return;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => BsDialog(
          title: 'Block this card for good?',
          testId: 'report-confirm-modal',
          body: Text('The card ending ${card.s('last4')} will be blocked permanently. This can’t be undone. We’ll issue a new card with a new number.'),
          actions: [
            Btn('Back', kind: BtnKind.secondary, testId: 'report-back', onPressed: () {
              Navigator.of(ctx).pop();
              _report();
            }),
            Btn('Block and replace', kind: BtnKind.danger, loading: busy, testId: 'report-confirm', onPressed: () async {
              setD(() => busy = true);
              final toast = context.toast;
              try {
                final r = await context.api.post<Json>('/cards/${card.s('id')}/report', {'reason': reason});
                if (!mounted) return;
                setState(() {
                  final blocked = r.m('blocked'), fresh = r.m('replacement');
                  _cards = [for (final x in _cards ?? const <Json>[]) x['id'] == blocked['id'] ? blocked : x, fresh];
                  _selId = fresh.s('id');
                  _version++;
                  _limits = Map<String, dynamic>.from(fresh.m('limits'));
                });
                toast.success('Card blocked and replaced', 'Your new card ending ${r.m('replacement').s('last4')} is ready to use online.');
                if (ctx.mounted) Navigator.of(ctx).pop();
              } catch (e) {
                toast.error('Couldn’t block the card', splitError(e).message);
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
    final card = _card;
    if (_error != null) {
      return ScreenBody(testId: 'cards-screen', band: const Band(title: 'Cards'), children: [LoadError(_error!, onRetry: _load, testId: 'cards-error')]);
    }
    if (_cards == null) return ScreenBody(testId: 'cards-screen', band: const Band(title: 'Cards'), children: const [Loading()]);
    if (card == null) {
      return ScreenBody(testId: 'cards-screen', band: const Band(title: 'Cards'), children: const [EmptyState(title: 'No cards', message: 'You don’t have any cards yet.', testId: 'cards-empty')]);
    }
    return Stack(children: [
      _page(context, card),
      if (_freezeOpen) _freezeDialog(context, card),
    ]);
  }

  Widget _page(BuildContext context, Json card) {
    final p = context.pal;
    final status = card.s('status');
    final locked = status == 'expired' || status == 'blocked';
    final max = card.s('kind') == 'credit' ? 20000 : 10000;
    final lim = _limits;
    return ScreenBody(
      testId: 'cards-screen',
      onRefresh: _load,
      band: const Band(title: 'Cards', subtitle: 'Freeze, set limits and manage your debit and credit cards.'),
      children: [
        Tid.box(
          'cards-list',
          child: SizedBox(
            height: 206,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final c in _cards!)
                Padding(
                  padding: const EdgeInsets.only(right: 12, bottom: 6),
                  child: Tid.tap(
                    'card-${c.s('last4')}',
                    child: Semantics(
                      selected: c['id'] == card['id'],
                      button: true,
                      label: '${c.s('network')} ${c.s('kind')} card ending ${c.s('last4')}, ${c.s('status')}',
                      onTap: () => setState(() {
                        _selId = c.s('id');
                        _syncLimits();
                      }),
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _selId = c.s('id');
                          _syncLimits();
                        }),
                        child: _CardVisual(c, selected: c['id'] == card['id'], revealed: _revealed?.id == c['id'] ? _revealed : null),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        Panel(
          title: '${card.s('network')} ${card.s('kind')} card',
          subtitle: '•••• ${card.s('last4')}, expires ${card.s('expiry')}',
          action: StatusBadge(status, testId: 'card-status'),
          hard: true,
          testId: 'card-actions',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
            if (status == 'expired') const BsAlert('It can’t be used or changed. Use your other card instead.', tone: Tone.info, title: 'This card has expired', testId: 'card-expired-alert'),
            if (status == 'blocked') BsAlert('It was reported ${card['replacedBy'] != null ? 'and replaced' : ''}. Use your replacement card.', tone: Tone.error, title: 'This card is blocked', testId: 'card-blocked-alert'),
            if (status == 'frozen') const BsAlert('Payments and withdrawals are declined until you unfreeze it.', tone: Tone.info, title: 'This card is frozen', testId: 'card-frozen-alert'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (status == 'frozen')
                Btn('Unfreeze card', icon: Icons.lock_open_rounded, loading: _busy == 'unfreeze', testId: 'card-unfreeze', onPressed: () => _act('unfreeze'))
              else
                Btn('Freeze card', kind: BtnKind.secondary, icon: Icons.lock_outline_rounded, testId: 'card-freeze', onPressed: locked ? null : () => setState(() => _freezeOpen = true)),
              Btn('Show card details', kind: BtnKind.secondary, icon: Icons.visibility_outlined, testId: 'card-reveal', onPressed: locked ? null : _startReveal),
            ]),
            Divider(color: p.border),
            Text('Lost or stolen?', style: ts(16, FontWeight.w800, p.text)),
            Text('We’ll block this card for good and send you a new one.', style: ts(13.5, FontWeight.w500, p.text2)),
            Align(alignment: Alignment.centerLeft, child: Btn('Report and replace', kind: BtnKind.danger, icon: Icons.gpp_maybe_outlined, testId: 'card-report', onPressed: locked ? null : _report)),
          ], 10)),
        ),
        if (lim != null)
          Panel(
            title: 'Spending limits and controls',
            testId: 'card-limits',
            footer: Align(alignment: Alignment.centerRight, child: Btn('Save changes', loading: _busy == 'limits', testId: 'card-limits-save', onPressed: locked ? null : _saveLimits)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_limitErr != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: BsAlert(_limitErr, tone: Tone.error, testId: 'card-limits-error')),
              _LimitSlider(
                label: 'Daily spending limit',
                cents: lim.i('daily'),
                maxDollars: max,
                stepDollars: 100,
                enabled: !locked,
                testId: 'card-limit-daily',
                onChanged: (c) => setState(() => _limits = {...lim, 'daily': c}),
              ),
              const SizedBox(height: 8),
              _LimitSlider(
                label: 'ATM withdrawal limit',
                cents: lim.i('atm'),
                maxDollars: 2000,
                stepDollars: 20,
                enabled: !locked,
                testId: 'card-limit-atm',
                onChanged: (c) => setState(() => _limits = {...lim, 'atm': c}),
              ),
              const SizedBox(height: 6),
              SwitchRow(label: 'Online payments', description: 'Shopping on websites and apps.', value: lim['online'] == true, enabled: !locked, testId: 'card-toggle-online', onChanged: (v) => setState(() => _limits = {...lim, 'online': v})),
              SwitchRow(label: 'International use', description: 'Payments and withdrawals outside the US.', value: lim['international'] == true, enabled: !locked, testId: 'card-toggle-international', onChanged: (v) => setState(() => _limits = {...lim, 'international': v})),
              SwitchRow(label: 'Contactless payments', description: 'Tap to pay at checkout.', value: lim['contactless'] == true, enabled: !locked, testId: 'card-toggle-contactless', onChanged: (v) => setState(() => _limits = {...lim, 'contactless': v})),
            ]),
          ),
        _CardActivity(key: ValueKey('activity-${card.s('id')}-$_version'), cardId: card.s('id')),
        const _ExternalCards(),
      ],
    );
  }

  /// Freeze confirmation. Drawn over the page rather than as a separate window.
  Widget _freezeDialog(BuildContext context, Json card) {
    final p = context.pal;
    return Positioned.fill(
      child: Stack(children: [
        Positioned.fill(child: GestureDetector(onTap: () => setState(() => _freezeOpen = false), child: Container(color: Colors.black.withValues(alpha: 0.48)))),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Tid.box(
              'freeze-modal',
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.edge), boxShadow: [BoxShadow(color: p.hardShadow, offset: const Offset(0, 3))]),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Tid('freeze-modal-title', child: Text('Freeze this card?', style: ts(19, FontWeight.w800, p.text))),
                    const SizedBox(height: 10),
                    Text('The card ending ${card.s('last4')} will stop working for new payments and withdrawals until you unfreeze it. You can unfreeze it any time.',
                        style: ts(15, FontWeight.w500, p.text, height: 1.45)),
                    const SizedBox(height: 18),
                    Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
                      Btn('Keep card active', kind: BtnKind.secondary, testId: 'freeze-cancel', onPressed: () => setState(() => _freezeOpen = false)),
                      Semantics(
                        identifier: 'freeze-confirm',
                        container: true,
                        child: ExcludeSemantics(
                          child: GestureDetector(
                            onTap: _busy == 'freeze' ? null : () => _act('freeze'),
                            child: Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: p.danger, borderRadius: BorderRadius.circular(999)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                if (_busy == 'freeze') const Padding(padding: EdgeInsets.only(right: 8), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
                                Text('Freeze card', style: ts(15, FontWeight.w700, Colors.white)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _CardVisual extends StatelessWidget {
  const _CardVisual(this.c, {required this.selected, this.revealed});
  final Json c;
  final bool selected;
  final ({String id, String number, String cvv})? revealed;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final credit = c.s('kind') == 'credit';
    final off = c.s('status') != 'active';
    final num = revealed != null ? revealed!.number.replaceAllMapped(RegExp(r'(\d{4})(?=\d)'), (m) => '${m[1]} ') : '•••• •••• •••• ${c.s('last4')}';
    const fg = Colors.white;
    return Opacity(
      opacity: off ? 0.72 : 1,
      child: Container(
        width: 300,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: credit ? const [Color(0xFF1E293B), Color(0xFF0E1B33)] : const [Color(0xFF14213D), Color(0xFF243B63)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? p.sun : (p.dark ? Colors.black : p.ink), width: selected ? 3 : 1.5),
          boxShadow: [BoxShadow(color: p.hardShadow, offset: const Offset(0, 3))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const LogoMark(size: 26, variant: LogoVariant.gold),
            const SizedBox(width: 8),
            Text('Bug Syndicate', style: ts(13.5, FontWeight.w700, fg)),
            const Spacer(),
            off ? StatusBadge(c.s('status')) : Text(capitalize(c.s('kind')), style: ts(13, FontWeight.w600, const Color(0xFFCBD5E1))),
          ]),
          const SizedBox(height: 14),
          Container(width: 38, height: 28, decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), gradient: const LinearGradient(colors: [Color(0xFFE9C46A), Color(0xFFB8860B)]))),
          const Spacer(),
          Tid('card-${c.s('last4')}-number', child: Text(num, style: ts(19, FontWeight.w700, fg, spacing: 1.2, features: tabular))),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Cardholder', style: ts(10.5, FontWeight.w600, const Color(0xFFAAB6CC))),
                Text(c.s('holder'), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, FontWeight.w700, fg)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Valid thru', style: ts(10.5, FontWeight.w600, const Color(0xFFAAB6CC))),
              Text(c.s('expiry'), style: ts(13, FontWeight.w700, fg, features: tabular)),
            ]),
            if (revealed != null) ...[
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('CVV', style: ts(10.5, FontWeight.w600, const Color(0xFFAAB6CC))),
                Tid('card-${c.s('last4')}-cvv', child: Text(revealed!.cvv, style: ts(13, FontWeight.w700, fg, features: tabular))),
              ]),
            ],
            const SizedBox(width: 12),
            Text(c.s('network'), style: ts(15, FontWeight.w800, fg)),
          ]),
        ]),
      ),
    );
  }
}

class _LimitSlider extends StatelessWidget {
  const _LimitSlider({required this.label, required this.cents, required this.maxDollars, required this.stepDollars, required this.enabled, required this.testId, required this.onChanged});
  final String label;
  final int cents;
  final int maxDollars, stepDollars;
  final bool enabled;
  final String testId;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dollars = (cents / 100).round().clamp(0, maxDollars);
    void set(int d) => onChanged(d.clamp(0, maxDollars) * 100);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(label, style: ts(14.5, FontWeight.w700, p.text))),
        Tid('$testId-value', child: Text(usd(cents), style: ts(15, FontWeight.w800, p.text, features: tabular))),
      ]),
      Row(children: [
        IconBtn(Icons.remove_rounded, tooltip: 'Lower $label', testId: '$testId-dec', size: 20, onPressed: enabled && dollars > 0 ? () => set(((dollars - 1) ~/ stepDollars) * stepDollars) : null),
        Expanded(
          child: Tid(
            testId,
            child: Slider(
              value: dollars.toDouble(),
              min: 0,
              max: maxDollars.toDouble(),
              divisions: maxDollars ~/ stepDollars,
              label: usd(cents),
              semanticFormatterCallback: (v) => usd((v.round()) * 100),
              onChanged: enabled ? (v) => set((v / stepDollars).round() * stepDollars) : null,
            ),
          ),
        ),
        IconBtn(Icons.add_rounded, tooltip: 'Raise $label', testId: '$testId-inc', size: 20, onPressed: enabled && dollars < maxDollars ? () => set((dollars ~/ stepDollars + 1) * stepDollars) : null),
      ]),
      Row(children: [
        Text('\$0', style: ts(12, FontWeight.w600, p.text2)),
        const Spacer(),
        Text(usd(maxDollars * 100), style: ts(12, FontWeight.w600, p.text2)),
      ]),
    ]);
  }
}

class _CardActivity extends StatefulWidget {
  const _CardActivity({super.key, required this.cardId});
  final String cardId;
  @override
  State<_CardActivity> createState() => _CardActivityState();
}

class _CardActivityState extends State<_CardActivity> {
  List<Json>? _events;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final r = await context.api.get<Json>('/cards/${widget.cardId}/activity');
        if (mounted) setState(() => _events = r.l('events'));
      } catch (_) {
        if (mounted) setState(() => _events = const []);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Panel(
      title: 'Card activity',
      subtitle: 'Changes made to this card.',
      testId: 'card-activity',
      child: _events == null
          ? const Loading(height: 60)
          : _events!.isEmpty
              ? Tid('card-activity-empty', child: Text('No changes yet.', style: ts(14.5, FontWeight.w500, p.text2)))
              : Tid.box(
                  'card-activity-list',
                  child: Column(children: [
                    for (final e in _events!)
                      Tid.box(
                        'card-activity-item',
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(child: Text(e.s('text'), style: ts(14, FontWeight.w600, p.text))),
                            const SizedBox(width: 8),
                            Text(fmtShortDateTime(e.i('at')), style: ts(12.5, FontWeight.w500, p.text2)),
                          ]),
                        ),
                      ),
                  ]),
                ),
    );
  }
}

class _ExternalCards extends StatefulWidget {
  const _ExternalCards();
  @override
  State<_ExternalCards> createState() => _ExternalCardsState();
}

class _ExternalCardsState extends State<_ExternalCards> {
  List<Json>? _cards;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final r = await context.api.get<Json>('/cards/external');
      if (mounted) setState(() => _cards = r.l('cards'));
    } catch (_) {
      if (mounted) setState(() => _cards = const []);
    }
  }

  Future<void> _add() async {
    final r = await showDialog<Json>(context: context, builder: (_) => const _AddExternalCard());
    if (r != null && mounted) {
      context.toast.success('Card added', '${r.s('network')} ending ${r.s('last4')}.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cards = _cards;
    return Panel(
      title: 'Cards from other banks',
      subtitle: 'Add a debit or credit card you hold elsewhere.',
      action: Btn('Add a card', small: true, kind: BtnKind.secondary, icon: Icons.add_rounded, testId: 'ext-add', onPressed: _add),
      testId: 'ext-cards',
      child: cards == null
          ? const Loading(height: 60)
          : cards.isEmpty
              ? const EmptyState(icon: Icons.credit_card_rounded, title: 'No other cards yet', message: 'Cards you add show up here.', testId: 'ext-empty')
              : Tid.box(
                  'ext-list',
                  child: Column(children: [
                    for (final c in cards)
                      Tid.box(
                        'ext-card-${c.s('last4')}',
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
                          child: Row(children: [
                            Expanded(
                              child: Text.rich(TextSpan(style: ts(14.5, FontWeight.w600, p.text), children: [
                                TextSpan(text: c.s('nickname').isNotEmpty ? c.s('nickname') : c.s('network'), style: ts(14.5, FontWeight.w800, p.text)),
                                TextSpan(text: ' ending ${c.s('last4')}'),
                              ])),
                            ),
                            Text('${c.s('holder')}, expires ${c.s('expiry')}', style: ts(12.5, FontWeight.w500, p.text2)),
                          ]),
                        ),
                      ),
                  ]),
                ),
    );
  }
}

class _AddExternalCard extends StatefulWidget {
  const _AddExternalCard();
  @override
  State<_AddExternalCard> createState() => _AddExternalCardState();
}

class _AddExternalCardState extends State<_AddExternalCard> {
  final _holder = TextEditingController();
  final _expiry = TextEditingController();
  final _nick = TextEditingController();
  final Map<String, String> _errs = {};
  bool _busy = false;
  String _number = '';

  @override
  void dispose() {
    _holder.dispose();
    _expiry.dispose();
    _nick.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _errs.clear();
    });
    try {
      final r = await context.api.post<Json>('/cards/external', {'holder': _holder.text, 'number': _number, 'expiry': _expiry.text, 'nickname': _nick.text});
      if (mounted) Navigator.of(context).pop(r.m('card'));
    } catch (e) {
      final s = splitError(e);
      if (mounted) setState(() => _errs[s.field ?? 'form'] = s.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _expiryChanged(String v) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    final cut = d.length > 4 ? d.substring(0, 4) : d;
    final f = cut.length > 2 ? '${cut.substring(0, 2)}/${cut.substring(2)}' : cut;
    if (f != v) _expiry.value = TextEditingValue(text: f, selection: TextSelection.collapsed(offset: f.length));
  }

  @override
  Widget build(BuildContext context) {
    return BsDialog(
      title: 'Add a card',
      testId: 'ext-modal',
      body: Tid.box(
        'ext-form',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
          if (_errs['form'] != null) BsAlert(_errs['form'], tone: Tone.error, testId: 'ext-form-error'),
          Field(label: 'Name on card', controller: _holder, caps: TextCapitalization.words, error: _errs['holder'], testId: 'ext-holder'),
          CardNumberField(value: _number, error: _errs['number'], onChanged: (v) => setState(() => _number = v)),
          Field(label: 'Expiry (MM/YY)', controller: _expiry, keyboard: TextInputType.number, error: _errs['expiry'], testId: 'ext-expiry', onChanged: _expiryChanged),
          Field(label: 'Nickname (optional)', controller: _nick, maxLength: 30, testId: 'ext-nickname'),
        ], 12)),
      ),
      actions: [
        Btn('Cancel', kind: BtnKind.secondary, testId: 'ext-cancel', onPressed: () => Navigator.of(context).pop()),
        Btn('Add card', loading: _busy, testId: 'ext-submit', onPressed: _submit),
      ],
    );
  }
}

/// Card number with live formatting. The field is rebuilt after each group of four so the spacing stays right;
/// input arriving while it is being rebuilt (the first 40 ms) is not kept.
class CardNumberField extends StatefulWidget {
  const CardNumberField({super.key, required this.value, required this.onChanged, this.error});
  final String value;
  final ValueChanged<String> onChanged;
  final String? error;
  @override
  State<CardNumberField> createState() => _CardNumberFieldState();
}

class _CardNumberFieldState extends State<CardNumberField> {
  static int _rebuiltAt = 0;
  late final _ctrl = TextEditingController(text: _fmt(widget.value));
  final _focus = FocusNode();
  int _group = 0;

  static String _fmt(String d) => d.replaceAllMapped(RegExp(r'(\d{4})(?=\d)'), (m) => '${m[1]} ');

  @override
  void initState() {
    super.initState();
    _group = widget.value.length ~/ 4;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String text) {
    final value = widget.value;
    var digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 16) digits = digits.substring(0, 16);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (digits.length > value.length && digits.length - value.length < 4 && now - _rebuiltAt < 40) {
      _ctrl.value = TextEditingValue(text: _fmt(value), selection: TextSelection.collapsed(offset: _fmt(value).length));
      return;
    }
    final shown = _fmt(digits);
    if (shown != text) _ctrl.value = TextEditingValue(text: shown, selection: TextSelection.collapsed(offset: shown.length));
    widget.onChanged(digits);
    final g = digits.length ~/ 4;
    if (g != _group) {
      setState(() => _group = g);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _rebuiltAt = DateTime.now().millisecondsSinceEpoch;
        if (mounted) {
          _focus.requestFocus();
          _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: ValueKey('ext-number-$_group'),
      child: Field(
        label: 'Card number',
        controller: _ctrl,
        focusNode: _focus,
        keyboard: TextInputType.number,
        maxLength: 19,
        autofill: const [AutofillHints.creditCardNumber],
        error: widget.error,
        testId: 'ext-number',
        onChanged: _changed,
      ),
    );
  }
}
