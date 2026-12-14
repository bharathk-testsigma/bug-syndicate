// Design-system pieces shared by every screen: buttons, alerts, sticker badges, panels, the check-paper band,
// money figures, empty and loading states, key-value lists, tabs, pagination, toasts, dialogs and sheets.
import 'dart:async';

import 'package:flutter/material.dart';

import '../core/format.dart';
import 'logo.dart';
import 'theme.dart';
import 'tid.dart';

/* ------------------------------------------------------------------ buttons */

enum BtnKind { primary, secondary, ghost, danger }

class Btn extends StatelessWidget {
  const Btn(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = BtnKind.primary,
    this.icon,
    this.loading = false,
    this.expand = false,
    this.small = false,
    this.testId,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final BtnKind kind;
  final IconData? icon;

  /// Shows a spinner and ignores taps.
  final bool loading;
  final bool expand;
  final bool small;
  final String? testId;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final enabled = onPressed != null && !loading;
    Color bg, fg;
    BorderSide side = BorderSide.none;
    switch (kind) {
      case BtnKind.primary:
        bg = p.primary;
        fg = p.onPrimary;
      case BtnKind.secondary:
        bg = p.surface;
        fg = p.ink;
        side = BorderSide(color: p.ink, width: 1.5);
      case BtnKind.ghost:
        bg = Colors.transparent;
        fg = p.ink;
      case BtnKind.danger:
        bg = p.danger;
        fg = Colors.white;
    }
    if (!enabled && !loading) {
      bg = kind == BtnKind.ghost ? Colors.transparent : p.surface2;
      fg = p.disabled;
      if (kind == BtnKind.secondary) side = BorderSide(color: p.border, width: 1.5);
    }
    final h = small ? 36.0 : 48.0;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
          )
        else if (icon != null)
          Padding(padding: const EdgeInsets.only(right: 6), child: Icon(icon, size: small ? 16 : 18, color: fg)),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(small ? 13.5 : 15, FontWeight.w700, fg))),
      ],
    );
    final btn = TextButton(
      onPressed: enabled ? onPressed : (loading ? () {} : null),
      style: TextButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: bg,
        disabledForegroundColor: fg,
        minimumSize: Size(small ? 0 : 64, h),
        padding: EdgeInsets.symmetric(horizontal: small ? 14 : 20),
        shape: StadiumBorder(side: side),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: content,
    );
    final sized = expand ? SizedBox(width: double.infinity, child: btn) : btn;
    final labelled = semanticsLabel == null ? sized : Semantics(label: semanticsLabel, excludeSemantics: true, button: true, enabled: enabled, onTap: enabled ? onPressed : null, child: sized);
    return tidTap(testId, AbsorbPointer(absorbing: loading, child: labelled));
  }
}

/// Underlined text link that behaves like a button.
class LinkBtn extends StatelessWidget {
  const LinkBtn(this.label, {super.key, required this.onTap, this.testId, this.small = false});
  final String label;
  final VoidCallback onTap;
  final String? testId;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return tidTap(
      testId,
      Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Text(label, style: ts(small ? 13.5 : 15, FontWeight.w700, p.link, deco: TextDecoration.underline)),
          ),
        ),
      ),
    );
  }
}

class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, {super.key, required this.tooltip, required this.onPressed, this.testId, this.color, this.size = 22});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final String? testId;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => tidTap(
        testId,
        IconButton(onPressed: onPressed, tooltip: tooltip, icon: Icon(icon, size: size, color: color ?? context.pal.ink)),
      );
}

/* ------------------------------------------------------------------ alerts & badges */

enum Tone { info, success, warning, error }

class AlertAction {
  const AlertAction(this.label, this.onTap, {this.testId});
  final String label;
  final VoidCallback onTap;
  final String? testId;
}

class BsAlert extends StatelessWidget {
  const BsAlert(this.message, {super.key, this.tone = Tone.info, this.title, this.actions = const [], this.onDismiss, this.testId, this.child});
  final String? message;
  final Tone tone;
  final String? title;
  final List<AlertAction> actions;
  final VoidCallback? onDismiss;
  final String? testId;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (Color fg, Color bg, IconData icon) = switch (tone) {
      Tone.info => (p.info, p.infoBg, Icons.info_outline_rounded),
      Tone.success => (p.success, p.successBg, Icons.check_circle_outline_rounded),
      Tone.warning => (p.warning, p.warningBg, Icons.warning_amber_rounded),
      Tone.error => (p.error, p.errorBg, Icons.error_outline_rounded),
    };
    final body = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: fg.withValues(alpha: 0.45))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 20, color: fg)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null) Text(title!, style: ts(15, FontWeight.w800, p.text)),
            if (message != null) Padding(padding: EdgeInsets.only(top: title != null ? 2 : 0), child: Text(message!, style: ts(14.5, FontWeight.w500, p.text, height: 1.4))),
            if (child != null) child!,
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final a in actions) Btn(a.label, onPressed: a.onTap, kind: BtnKind.secondary, small: true, testId: a.testId),
                ]),
              ),
          ]),
        ),
        if (onDismiss != null) IconBtn(Icons.close_rounded, tooltip: 'Dismiss', onPressed: onDismiss, testId: testId == null ? null : '$testId-dismiss', size: 18),
      ]),
    );
    return tidBox(testId, Semantics(liveRegion: true, child: body));
  }
}

const _statusMap = <String, (String, String)>{
  'success': ('Success', 'success'),
  'completed': ('Completed', 'success'),
  'failed': ('Failed', 'error'),
  'pending': ('Pending', 'pending'),
  'processing': ('Processing', 'info'),
  'reversed': ('Reversed', 'neutral'),
  'scheduled': ('Scheduled', 'info'),
  'paid': ('Paid', 'success'),
  'canceled': ('Canceled', 'neutral'),
  'active': ('Active', 'success'),
  'frozen': ('Frozen', 'info'),
  'blocked': ('Blocked', 'error'),
  'expired': ('Expired', 'neutral'),
  'verified': ('Verified', 'success'),
  'unverified': ('Unverified', 'warning'),
  'open': ('Open', 'info'),
  'in_progress': ('In progress', 'pending'),
  'resolved': ('Resolved', 'success'),
  'locked': ('Locked', 'error'),
};

String statusLabel(String s) => _statusMap[s]?.$1 ?? s;

/// Sticker tag for a status: mint for done, coral for failed, sun for waiting, sky for informational.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key, this.testId});
  final String status;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (label, tone) = _statusMap[status] ?? (status, 'neutral');
    final bg = switch (tone) {
      'success' => p.mint,
      'error' => p.coral,
      'warning' => p.sun,
      'pending' => p.sun,
      'info' => p.sky,
      _ => p.dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
    };
    final fg = tone == 'neutral' && p.dark ? p.text : const Color(0xFF0E1B33);
    return tid(
      testId,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: p.dark ? Colors.black : p.ink, width: 1)),
        child: Text(label, style: ts(12.5, FontWeight.w700, fg, height: 1.35)),
      ),
    );
  }
}

/* ------------------------------------------------------------------ surfaces */

/// White panel with an ink edge. [hard] adds the short straight drop used on primary panels.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.title, this.subtitle, this.action, this.footer, this.padding = const EdgeInsets.all(16), this.hard = false, this.testId});
  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? action;
  final Widget? footer;
  final EdgeInsets padding;
  final bool hard;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final box = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.edge, width: 1),
        boxShadow: hard ? [BoxShadow(color: p.hardShadow, offset: const Offset(0, 3), blurRadius: 0)] : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(header: true, child: Text(title!, style: ts(17, FontWeight.w800, p.text, height: 1.3))),
                  if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: ts(13.5, FontWeight.w500, p.text2, height: 1.35))),
                ]),
              ),
              if (action != null) action!,
            ]),
          ),
        Padding(padding: padding, child: child),
        if (footer != null)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
            child: footer,
          ),
      ]),
    );
    return tidBox(testId, box);
  }
}

/// The check-paper green band with security linework that heads every page.
class Band extends StatelessWidget {
  const Band({super.key, required this.title, this.subtitle, this.actions = const [], this.child, this.testId});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? child;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: p.band, border: Border(bottom: BorderSide(color: p.ink.withValues(alpha: 0.12)))),
      child: CustomPaint(
        painter: GuillochePainter(p.ink.withValues(alpha: p.dark ? 0.06 : 0.075)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tid('page-title', child: Semantics(header: true, child: Text(title, style: ts(28, FontWeight.w800, p.text, height: 1.15, spacing: -0.4)))),
            if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 6), child: Tid('page-subtitle', child: Text(subtitle!, style: ts(14.5, FontWeight.w500, p.dark ? p.text2 : const Color(0xFF3A4560), height: 1.4)))),
            if (child != null) Padding(padding: const EdgeInsets.only(top: 12), child: child!),
            if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
          ]),
        ),
      ),
    );
  }
}

/// Money set like a printed check: dollars large, cents small and raised. Screen readers and automation
/// get the plain amount ("$6,850.00").
class Figure extends StatelessWidget {
  const Figure(this.cents, {super.key, this.size = 40, this.sign, this.testId, this.color});
  final int cents;
  final double size;
  final String? sign;
  final String? testId;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = usd(cents.abs());
    final dot = s.lastIndexOf('.');
    final whole = s.substring(0, dot), frac = s.substring(dot + 1);
    final prefix = sign ?? (cents < 0 ? '−' : '');
    final c = color ?? p.text;
    final plain = '$prefix$s';
    return tid(
      testId,
      Semantics(
        label: plain,
        excludeSemantics: true,
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '$prefix$whole', style: ts(size, FontWeight.w800, c, height: 1.1, spacing: -size * 0.03, features: tabular)),
            WidgetSpan(
              alignment: PlaceholderAlignment.top,
              child: Padding(padding: EdgeInsets.only(left: size * 0.05, top: size * 0.06), child: Text(frac, style: ts(size * 0.46, FontWeight.w700, c, height: 1, features: tabular))),
            ),
          ]),
          maxLines: 1,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.message, this.icon = Icons.inbox_outlined, this.actions = const [], this.testId});
  final String title;
  final String? message;
  final IconData icon;
  final List<Widget> actions;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return tidBox(
      testId,
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle, border: Border.all(color: p.border)),
            child: Icon(icon, color: p.text2, size: 26),
          ),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: ts(17, FontWeight.w800, p.text)),
          if (message != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(message!, textAlign: TextAlign.center, style: ts(14.5, FontWeight.w500, p.text2, height: 1.4))),
          if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: actions)),
        ]),
      ),
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key, this.label = 'Loading', this.height = 160, this.testId});
  final String label;
  final double height;
  final String? testId;

  @override
  Widget build(BuildContext context) => tid(
        testId,
        Semantics(
          label: label,
          liveRegion: true,
          child: SizedBox(height: height, child: Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: context.pal.ink)))),
        ),
      );
}

/// Error panel with a "Try again" button.
class LoadError extends StatelessWidget {
  const LoadError(this.message, {super.key, required this.onRetry, this.testId});
  final String message;
  final VoidCallback onRetry;
  final String? testId;

  @override
  Widget build(BuildContext context) => BsAlert(message,
      tone: Tone.error, title: 'We couldn’t load this', testId: testId, actions: [AlertAction('Try again', onRetry, testId: testId == null ? null : '$testId-retry')]);
}

/// Label/value rows.
class Kv extends StatelessWidget {
  const Kv(this.rows, {super.key});
  final List<KvRow> rows;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(children: [
      for (var i = 0; i < rows.length; i++)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.border))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 128, child: Text(rows[i].label, style: ts(14, FontWeight.w600, p.text2, height: 1.4))),
            Expanded(child: rows[i].child ?? tid(rows[i].testId, Text(rows[i].value ?? '—', style: ts(14.5, FontWeight.w600, p.text, height: 1.4, features: tabular)))),
            if (rows[i].trailing != null) rows[i].trailing!,
          ]),
        ),
    ]);
  }
}

class KvRow {
  const KvRow(this.label, this.value, {this.testId, this.child, this.trailing});
  final String label;
  final String? value;
  final String? testId;
  final Widget? child;
  final Widget? trailing;
}

/// Small uppercase label.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: ts(11.5, FontWeight.w700, context.pal.text2, spacing: 0.6));
}

class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.action, this.padding = const EdgeInsets.fromLTRB(16, 14, 8, 6)});
  final String title;
  final Widget? action;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(title, style: ts(17, FontWeight.w800, context.pal.text)))),
          if (action != null) action!,
        ]),
      );
}

/* ------------------------------------------------------------------ tabs & pagination */

class TabSpec {
  const TabSpec(this.id, this.label, {this.count});
  final String id;
  final String label;
  final int? count;
}

class PillTabs extends StatelessWidget {
  const PillTabs({super.key, required this.tabs, required this.active, required this.onChange, this.testId});
  final List<TabSpec> tabs;
  final String active;
  final ValueChanged<String> onChange;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return tidBox(
      testId,
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final t in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: tidTap(
                testId == null ? null : '$testId-${t.id}',
                Semantics(
                  selected: t.id == active,
                  button: true,
                  child: InkWell(
                    onTap: () => onChange(t.id),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: t.id == active ? p.sun : p.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: t.id == active ? (p.dark ? Colors.black : p.ink) : p.edge),
                      ),
                      child: Text(t.count == null ? t.label : '${t.label} ${grouped(t.count!)}',
                          style: ts(14, FontWeight.w700, t.id == active ? const Color(0xFF0E1B33) : p.text)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class Pager extends StatelessWidget {
  const Pager({super.key, required this.page, required this.pageSize, required this.total, required this.onChange, this.testId});
  final int page, pageSize, total;
  final ValueChanged<int> onChange;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pages = total == 0 ? 1 : (total / pageSize).ceil();
    final from = total == 0 ? 0 : (page - 1) * pageSize + 1;
    final to = (page * pageSize) < total ? page * pageSize : total;
    final nums = <int>[for (var n = 1; n <= pages; n++) if (n == 1 || n == pages || (n - page).abs() <= 1) n];
    final items = <Widget>[];
    var last = 0;
    for (final n in nums) {
      if (n - last > 1) items.add(Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Text('…', style: ts(14, FontWeight.w600, p.text2))));
      last = n;
      items.add(tidTap(
        testId == null ? null : '$testId-page-$n',
        Semantics(
          label: 'Page $n',
          selected: n == page,
          button: true,
          excludeSemantics: true,
          onTap: () {
            if (n != page) onChange(n);
          },
          child: InkWell(
            onTap: () {
              if (n != page) onChange(n);
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: n == page ? p.ink : null, borderRadius: BorderRadius.circular(8)),
              child: Text('$n', style: ts(14, FontWeight.w700, n == page ? (p.dark ? p.paper : Colors.white) : p.text)),
            ),
          ),
        ),
      ));
    }
    return tidBox(
      testId,
      Column(children: [
        tid(testId == null ? null : '$testId-summary',
            Semantics(liveRegion: true, child: Text('Showing ${grouped(from)}–${grouped(to)} of ${grouped(total)}', style: ts(14, FontWeight.w600, p.text2, features: tabular)))),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconBtn(Icons.chevron_left_rounded, tooltip: 'Previous page', onPressed: page > 1 ? () => onChange(page - 1) : null, testId: testId == null ? null : '$testId-prev'),
          Flexible(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: items))),
          IconBtn(Icons.chevron_right_rounded, tooltip: 'Next page', onPressed: page < pages ? () => onChange(page + 1) : null, testId: testId == null ? null : '$testId-next'),
        ]),
      ]),
    );
  }
}

/* ------------------------------------------------------------------ toasts */

class ToastItem {
  ToastItem(this.id, this.tone, this.title, this.message);
  final int id;
  final Tone tone;
  final String title;
  final String? message;
}

class Toaster extends ChangeNotifier {
  final List<ToastItem> items = [];
  int _seq = 0;

  void show(Tone tone, String title, [String? message]) {
    final t = ToastItem(++_seq, tone, title, message);
    items.add(t);
    if (items.length > 4) items.removeAt(0);
    notifyListeners();
    if (tone != Tone.error) Timer(const Duration(seconds: 5), () => dismiss(t.id));
  }

  void success(String title, [String? message]) => show(Tone.success, title, message);
  void error(String title, [String? message]) => show(Tone.error, title, message);
  void info(String title, [String? message]) => show(Tone.info, title, message);
  void warning(String title, [String? message]) => show(Tone.warning, title, message);

  void dismiss(int id) {
    items.removeWhere((x) => x.id == id);
    notifyListeners();
  }

  void clear() {
    items.clear();
    notifyListeners();
  }
}

/// Toasts float above every screen and dialog, at the top.
class ToastHost extends StatelessWidget {
  const ToastHost({super.key, required this.toaster, required this.child});
  final Toaster toaster;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      child,
      Positioned(
        left: 12,
        right: 12,
        top: MediaQuery.paddingOf(context).top + 8,
        child: ListenableBuilder(
          listenable: toaster,
          builder: (context, _) => Tid.box(
            'toast-region',
            child: Column(mainAxisSize: MainAxisSize.min, children: [for (final t in toaster.items) _ToastCard(t, () => toaster.dismiss(t.id))]),
          ),
        ),
      ),
    ]);
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard(this.t, this.onDismiss);
  final ToastItem t;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (Color accent, IconData icon, String tone) = switch (t.tone) {
      Tone.success => (p.success, Icons.check_circle_rounded, 'success'),
      Tone.error => (p.error, Icons.error_rounded, 'error'),
      Tone.warning => (p.warning, Icons.warning_rounded, 'warning'),
      Tone.info => (p.info, Icons.info_rounded, 'info'),
    };
    return Padding(
      key: ValueKey(t.id),
      padding: const EdgeInsets.only(bottom: 8),
      child: Tid.box(
        'toast-$tone',
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: p.surface,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: p.edge)),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: [BoxShadow(color: p.hardShadow, offset: const Offset(0, 3))],
              ),
              child: Material(
                color: p.surface,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icon, color: accent, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title, style: ts(15, FontWeight.w800, p.text)),
                        if (t.message != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(t.message!, style: ts(14, FontWeight.w500, p.text2, height: 1.35))),
                      ]),
                    ),
                    // Toasts sit above the navigator, where there is no overlay for a tooltip.
                    Tid.tap(
                      'toast-dismiss',
                      child: Semantics(
                        label: 'Dismiss notification',
                        button: true,
                        excludeSemantics: true,
                        onTap: onDismiss,
                        child: InkResponse(
                          onTap: onDismiss,
                          radius: 20,
                          child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 18, color: p.ink)),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ dialogs & sheets */

/// A modal dialog. Content and actions carry their own test ids; the dialog itself is [testId].
Future<T?> showBsDialog<T>(
  BuildContext context, {
  required String title,
  required String testId,
  required Widget Function(BuildContext ctx) body,
  required List<Widget> Function(BuildContext ctx) actions,
  bool dismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    builder: (ctx) => BsDialog(title: title, testId: testId, body: body(ctx), actions: actions(ctx)),
  );
}

class BsDialog extends StatelessWidget {
  const BsDialog({super.key, required this.title, required this.testId, required this.body, required this.actions});
  final String title;
  final String testId;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Tid.box(
      testId,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.edge),
            boxShadow: [BoxShadow(color: p.hardShadow, offset: const Offset(0, 3))],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Tid('$testId-title', child: Semantics(header: true, child: Text(title, style: ts(19, FontWeight.w800, p.text, height: 1.3)))),
              const SizedBox(height: 10),
              DefaultTextStyle(style: ts(15, FontWeight.w500, p.text, height: 1.45), child: body),
              const SizedBox(height: 18),
              Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A bottom sheet with a title and a close button, used where the web app opens a side drawer.
Future<T?> showBsSheet<T>(BuildContext context, {required String title, required String testId, required Widget Function(BuildContext ctx) builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => BsSheet(title: title, testId: testId, child: builder(ctx)),
  );
}

class BsSheet extends StatelessWidget {
  const BsSheet({super.key, required this.title, required this.testId, required this.child});
  final String title;
  final String testId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Tid.box(
      testId,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
            child: Row(children: [
              Expanded(child: Tid('$testId-title', child: Semantics(header: true, child: Text(title, style: ts(20, FontWeight.w800, p.text))))),
              IconBtn(Icons.close_rounded, tooltip: 'Close', onPressed: () => Navigator.of(context).maybePop(), testId: '$testId-close'),
            ]),
          ),
          Flexible(child: child),
        ]),
      ),
    );
  }
}

/// Pads and scrolls a screen's content under its band.
class ScreenBody extends StatelessWidget {
  const ScreenBody({super.key, required this.children, this.band, this.onRefresh, this.controller, this.testId});
  final Widget? band;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (band != null) band!,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _gap(children, 16)),
        ),
      ],
    );
    final body = onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, color: context.pal.ink, child: list);
    return tidBox(testId, body);
  }
}

List<Widget> _gap(List<Widget> xs, double h) {
  final out = <Widget>[];
  for (var i = 0; i < xs.length; i++) {
    if (i > 0) out.add(SizedBox(height: h));
    out.add(xs[i]);
  }
  return out;
}

List<Widget> gapped(List<Widget> xs, [double h = 12]) => _gap(xs, h);
