// Frame for the signed-out screens: a compact brand header, with a one-line description on sign-in.
import 'package:flutter/material.dart';

import '../../ui/logo.dart';
import '../../ui/theme.dart';
import '../../ui/tid.dart';
import '../../ui/widgets.dart';

class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.children, this.intro = false, this.testId, this.back = false});
  final List<Widget> children;
  /// Sign-in: the brand header also carries a one-line description.
  final bool intro;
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
              if (intro) const _Intro() else _Head(back: back),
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

/// Sign-in header: the brand and one line on what this bank is, so the form starts near the top.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      decoration: BoxDecoration(color: p.band, border: Border(bottom: BorderSide(color: p.ink.withValues(alpha: 0.12)))),
      child: CustomPaint(
        painter: GuillochePainter(p.ink.withValues(alpha: 0.075)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [LogoMark(size: 30), SizedBox(width: 8), Wordmark(size: 17)]),
            const SizedBox(height: 8),
            Tid(
              'login-intro',
              child: Text(
                'The money is simulated. Limits, verification codes and failures behave like a real bank, so your tests do too.',
                style: ts(13.5, FontWeight.w500, p.dark ? p.text2 : const Color(0xFF3A4560), height: 1.4),
              ),
            ),
          ]),
        ),
      ),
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
