// Frame for the signed-out screens: the product shelf on sign-in, a compact brand header elsewhere.
import 'package:flutter/material.dart';

import '../../ui/logo.dart';
import '../../ui/theme.dart';
import '../../ui/tid.dart';
import '../../ui/widgets.dart';

class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.children, this.shelf = false, this.testId, this.back = false});
  final List<Widget> children;
  final bool shelf;
  final bool back;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        bottom: false,
        child: tidBox(
          testId,
          ListView(
            padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              if (shelf) const Shelf() else _Head(back: back),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped(children, 14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.back});
  final bool back;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      decoration: BoxDecoration(color: p.band, border: Border(bottom: BorderSide(color: p.ink.withValues(alpha: 0.12)))),
      child: CustomPaint(
        painter: GuillochePainter(p.ink.withValues(alpha: 0.075)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 14),
          child: Row(children: [
            if (back)
              Tid.tap('nav-back', child: IconButton(tooltip: 'Back', icon: Icon(Icons.arrow_back_rounded, color: p.ink), onPressed: () => Navigator.of(context).maybePop()))
            else
              const SizedBox(width: 8),
            const LogoMark(size: 30),
            const SizedBox(width: 8),
            const Wordmark(size: 17),
          ]),
        ),
      ),
    );
  }
}

const _packs = [
  ('checking', 'Checking', 'For everyday money.', 'Instant and ACH transfers, bill pay, a debit card.', [('Limits', '\$5,000 a transfer, \$10,000 a day.'), ('Monthly fee', 'None.')]),
  ('savings', 'Savings', 'For money that stays put.', 'Transfers to checking in seconds, monthly statements.', [('Minimum balance', 'None.'), ('Monthly fee', 'None.')]),
  ('card', 'Debit card', 'Visa or Mastercard.', 'Freeze in one tap, contactless, your own spending limits.', [('ATM cash', 'Up to \$2,000 a day.'), ('Abroad', 'Off until you turn it on.')]),
];

/// The products, shown like packaged goods with everything printed on the front.
class Shelf extends StatelessWidget {
  const Shelf({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      decoration: BoxDecoration(color: p.band, border: Border(bottom: BorderSide(color: p.ink.withValues(alpha: 0.12)))),
      child: CustomPaint(
        painter: GuillochePainter(p.ink.withValues(alpha: 0.075)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [LogoMark(size: 34), SizedBox(width: 10), Wordmark(size: 19)]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Semantics(header: true, child: Text('Checking, savings and cards.\nEvery rule stated up front.', style: ts(23, FontWeight.w800, p.text, height: 1.2, spacing: -0.3))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Text('The money is simulated. Limits, verification codes and failures behave like a real bank, so your tests do too.', style: ts(14, FontWeight.w500, p.dark ? p.text2 : const Color(0xFF3A4560), height: 1.45)),
            ),
            SizedBox(
              height: 214,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final (id, name, line, includes, terms) in _packs)
                    Padding(
                      padding: const EdgeInsets.only(right: 12, bottom: 4),
                      child: Tid.box(
                        'pack-$id',
                        child: Container(
                          width: 230,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: p.edge),
                            boxShadow: [BoxShadow(color: p.hardShadow, offset: const Offset(0, 3))],
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [const LogoMark(size: 16), const SizedBox(width: 6), Text('Bug Syndicate', style: ts(12, FontWeight.w700, p.text2))]),
                            const SizedBox(height: 6),
                            Text(name, style: ts(22, FontWeight.w800, p.text, spacing: -0.3)),
                            Text(line, style: ts(13.5, FontWeight.w600, p.text2)),
                            const SizedBox(height: 8),
                            Expanded(
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: p.edge)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  _term(context, 'Includes', includes),
                                  for (final (k, v) in terms) _term(context, k, v),
                                ]),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _term(BuildContext context, String k, String v) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: '$k  ', style: ts(11.5, FontWeight.w800, p.text)),
        TextSpan(text: v, style: ts(11.5, FontWeight.w500, p.text2)),
      ]), maxLines: 2, overflow: TextOverflow.ellipsis),
    );
  }
}

class AuthTitle extends StatelessWidget {
  const AuthTitle(this.text, {super.key, this.testId = 'auth-title'});
  final String text;
  final String testId;

  @override
  Widget build(BuildContext context) => Tid(testId, child: Semantics(header: true, child: Text(text, style: ts(28, FontWeight.w800, context.pal.text, spacing: -0.4))));
}
