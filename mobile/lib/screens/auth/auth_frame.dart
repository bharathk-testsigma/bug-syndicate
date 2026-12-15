// Frame for the signed-out screens: the logo on the page for sign-in, a compact brand header elsewhere.
import 'package:flutter/material.dart';

import '../../ui/logo.dart';
import '../../ui/theme.dart';
import '../../ui/tid.dart';
import '../../ui/widgets.dart';

class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.children, this.intro = false, this.testId, this.back = false});
  final List<Widget> children;
  /// Sign-in: the logo sits on the page with no header band, and the screen lays out its own spacing.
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
              if (intro) const _Brand() else _Head(back: back),
              Padding(
                padding: intro ? const EdgeInsets.fromLTRB(24, 36, 24, 0) : const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: intro ? children : gapped(children, 14)),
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

/// Sign-in brand: the logo on the page itself, no band, so the form is the first thing that reads.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.fromLTRB(24, 28, 24, 0),
        child: Row(children: [LogoMark(size: 36), SizedBox(width: 10), Wordmark(size: 19)]),
      );
}

class AuthTitle extends StatelessWidget {
  const AuthTitle(this.text, {super.key, this.testId = 'auth-title'});
  final String text;
  final String testId;

  @override
  Widget build(BuildContext context) => Tid(testId, child: Semantics(header: true, child: Text(text, style: ts(28, FontWeight.w800, context.pal.text, spacing: -0.4))));
}
