// One-time code entry, used everywhere a challenge is confirmed: inline (sign-in, sign-up, password reset)
// or in a dialog (transfers, recipients, bills, cards, contact changes). Same copy and rules as the web app.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/client.dart';
import '../core/scope.dart';
import 'theme.dart';
import 'tid.dart';
import 'widgets.dart';

/// Six one-digit boxes (`<id>-0` … `<id>-5`). The first box also takes a whole pasted code.
class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.value, required this.onChanged, this.onComplete, this.error = false, this.enabled = true, this.testId = 'otp', this.autofocus = true, this.paced = false});
  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onComplete;
  final bool error;
  final bool enabled;
  final String testId;
  final bool autofocus;

  /// One digit at a time, at typing speed: pasted or fast input keeps only its first digit.
  final bool paced;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  static const _n = 6;
  final _ctrls = List.generate(_n, (_) => TextEditingController());
  final _nodes = List.generate(_n, (_) => FocusNode());
  int _lastKey = 0;

  /// The code as this widget last set it; ahead of [OtpInput.value] until the parent rebuilds.
  late String _v = widget.value;

  @override
  void initState() {
    super.initState();
    _sync(widget.value);
    for (var i = 0; i < _n; i++) {
      final i0 = i;
      _nodes[i].addListener(() {
        if (_nodes[i0].hasFocus) _ctrls[i0].selection = TextSelection.collapsed(offset: _ctrls[i0].text.length);
      });
      _nodes[i].onKeyEvent = (node, event) {
        if (event is! KeyDownEvent || !widget.enabled) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.backspace && _ctrls[i0].text.isEmpty && i0 > 0) {
          final v = _v;
          _set(v.length >= i0 ? v.substring(0, i0 - 1) : v);
          _focus(i0 - 1);
          return KeyEventResult.handled;
        }
        // Digit keys (hardware keyboards, adb, test tools that send key presses) are taken here, by
        // the box that has focus right now. Left to the text field, a key that arrives while focus is
        // moving to the next box would go to the box that just lost focus and be dropped.
        final ch = event.character;
        if (ch != null && ch.length == 1 && ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39) {
          _typed(i0, ch);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      };
    }
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _nodes[0].requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(OtpInput old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && widget.value != _v) {
      _v = widget.value;
      _sync(widget.value);
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    for (final f in _nodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _sync(String v) {
    for (var i = 0; i < _n; i++) {
      final t = i < v.length ? v[i] : '';
      if (_ctrls[i].text != t) _ctrls[i].value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
    }
  }

  void _focus(int i) {
    final n = _nodes[i.clamp(0, _n - 1)];
    if (!n.hasFocus) n.requestFocus();
  }

  void _set(String next) {
    final clean = next.replaceAll(RegExp(r'\D'), '');
    final v = clean.length > _n ? clean.substring(0, _n) : clean;
    _v = v;
    _sync(v);
    widget.onChanged(v);
    if (v.length == _n) widget.onComplete?.call(v);
  }

  /// A digit key was pressed in box [i]: it replaces that box's digit and focus moves on.
  void _typed(int i, String d) {
    if (widget.paced) {
      final t = DateTime.now().millisecondsSinceEpoch;
      final quick = t - _lastKey < 60;
      _lastKey = t;
      if (quick) return;
    }
    final value = _v;
    final head = value.substring(0, i < value.length ? i : value.length);
    final tail = i + 1 < value.length ? value.substring(i + 1) : '';
    _set(head + d + tail);
    _focus(head.length + 1);
  }

  /// A box's text changed. Whatever digits it now holds take its place in the code, so fast typing
  /// that lands in one box before focus moves on still fills the code left to right.
  void _changed(int i, String text) {
    final value = _v;
    var d = text.replaceAll(RegExp(r'\D'), '');
    final head = value.substring(0, i < value.length ? i : value.length);
    final tail = i + 1 < value.length ? value.substring(i + 1) : '';
    if (d.isEmpty) {
      _set(head + tail);
      return;
    }
    if (widget.paced) {
      final t = DateTime.now().millisecondsSinceEpoch;
      final quick = t - _lastKey < 60;
      _lastKey = t;
      if (quick) {
        _sync(value);
        return;
      }
      d = d.substring(0, 1);
    }
    _set(head + d + tail);
    _focus(head.length + d.length);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      label: 'One-time password, 6 digits',
      container: true,
      explicitChildNodes: true,
      child: Row(children: [
        for (var i = 0; i < _n; i++) ...[
          if (i > 0) SizedBox(width: i == 3 ? 12 : 8),
          Expanded(
            child: Tid(
              '${widget.testId}-$i',
              child: Semantics(
                label: 'Digit ${i + 1} of 6',
                child: TextField(
                  controller: _ctrls[i],
                  focusNode: _nodes[i],
                  enabled: widget.enabled,
                  onChanged: (t) => _changed(i, t),
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: _n * 3,
                  autofillHints: i == 0 ? const [AutofillHints.oneTimeCode] : null,
                  style: ts(22, FontWeight.w800, p.text, features: tabular),
                  decoration: InputDecoration(
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: widget.error ? p.error : p.edge, width: widget.error ? 1.5 : 1)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: widget.error ? p.error : p.link, width: 2)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Code entry with countdown, resend and the demo-code hint.
class OtpPanel extends StatefulWidget {
  const OtpPanel({
    super.key,
    required this.challenge,
    required this.onVerify,
    required this.onAbort,
    this.onCancel,
    this.confirmLabel = 'Verify',
    this.testId = 'otp',
    this.quick = false,
    this.paced = false,
    this.autofocus = true,
  });

  final Json challenge;

  /// Calls the confirm endpoint; throws ApiError on failure.
  final Future<void> Function(String code) onVerify;

  /// The request can't continue (too many wrong codes, expired request).
  final void Function(String message) onAbort;
  final VoidCallback? onCancel;
  final String confirmLabel;
  final String testId;

  /// Waits for the confirm button (no auto-submit) and keeps it live while the request runs.
  final bool quick;

  /// One digit at a time, at typing speed.
  final bool paced;
  final bool autofocus;

  @override
  State<OtpPanel> createState() => _OtpPanelState();
}

class _OtpPanelState extends State<OtpPanel> {
  late Json _ch = Map<String, dynamic>.from(widget.challenge);
  String _code = '';
  String? _error;
  String? _info;
  bool _busy = false;
  late int _resendAt = DateTime.now().millisecondsSinceEpoch + 30000;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _submit([String? value]) async {
    final v = value ?? _code;
    if (v.length != 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.onVerify(v);
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'OTP_LOCKED' || e.code == 'CHALLENGE_GONE') {
        widget.onAbort(e.message);
        return;
      }
      setState(() {
        _error = e.message;
        if (e.code == 'OTP_INVALID' || e.code == 'OTP_EXPIRED' || e.code == 'OTP_FORMAT') {
          _code = '';
          final left = e.data is Map ? (e.data as Map)['attemptsLeft'] : null;
          if (left is num) _ch['attemptsLeft'] = left;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _error = null;
      _info = null;
    });
    try {
      final r = await context.api.post<Json>('/otp/resend', {'challengeId': _ch['id']});
      if (!mounted) return;
      setState(() {
        _ch = r.m('challenge');
        _code = '';
        _resendAt = DateTime.now().millisecondsSinceEpoch + 30000;
        _info = 'We sent a new code to ${_ch.s('sentTo')}.';
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'CHALLENGE_GONE') {
        widget.onAbort(e.message);
      } else {
        setState(() => _error = e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresIn = ((_ch.i('expiresAt') - now) / 1000).ceil().clamp(0, 99999);
    final resendIn = ((_resendAt - now) / 1000).ceil().clamp(0, 99999);
    final mm = expiresIn ~/ 60, ss = (expiresIn % 60).toString().padLeft(2, '0');
    final t = widget.testId;
    return Tid.box(
      '$t-panel',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text.rich(TextSpan(style: ts(15, FontWeight.w500, p.text, height: 1.45), children: [
          const TextSpan(text: 'We sent a 6-digit code to '),
          WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: Tid('$t-sent-to', child: Text(_ch.s('sentTo'), style: ts(15, FontWeight.w800, p.text, features: tabular)))),
          const TextSpan(text: '.'),
        ])),
        const SizedBox(height: 10),
        Tid(
          '$t-demo-hint',
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.border)),
            child: Text('Demo codes: 123456 works, 000000 is always expired, any other code is wrong.', style: ts(13.5, FontWeight.w500, p.text2, height: 1.4)),
          ),
        ),
        const SizedBox(height: 14),
        OtpInput(
          value: _code,
          onChanged: (v) => setState(() {
            _code = v;
            _error = null;
          }),
          onComplete: (v) {
            if (!widget.quick) _submit(v);
          },
          error: _error != null,
          enabled: !_busy || widget.quick,
          testId: t,
          autofocus: widget.autofocus,
          paced: widget.paced,
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: BsAlert(_error, tone: Tone.error, testId: '$t-error')),
        if (_info != null) Padding(padding: const EdgeInsets.only(top: 12), child: BsAlert(_info, tone: Tone.info, testId: '$t-info')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Tid(
              '$t-timer',
              child: expiresIn > 0
                  ? Text('Code expires in $mm:$ss', style: ts(13.5, FontWeight.w600, p.text2, features: tabular))
                  : Text('This code has expired.', style: ts(13.5, FontWeight.w600, p.error)),
            ),
          ),
          if (_ch.i('resendsLeft') > 0)
            (resendIn > 0 && expiresIn > 0)
                ? Text('Resend code in ${resendIn}s', style: ts(13.5, FontWeight.w600, p.text2, features: tabular))
                : LinkBtn('Send a new code', onTap: _resend, testId: '$t-resend', small: true)
          else
            Text('No more resends', style: ts(13.5, FontWeight.w600, p.text2)),
        ]),
        const SizedBox(height: 16),
        Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          if (widget.onCancel != null) Btn('Cancel', onPressed: widget.onCancel, kind: BtnKind.secondary, testId: '$t-cancel'),
          Btn(widget.confirmLabel, onPressed: () => _submit(), loading: _busy && !widget.quick, testId: '$t-submit'),
        ]),
      ]),
    );
  }
}

/// Shows an [OtpPanel] in a dialog (`<id>-modal`). The dialog closes itself when the code is accepted.
Future<void> showOtpDialog(
  BuildContext context, {
  required String title,
  required Json challenge,
  required String testId,
  required String confirmLabel,
  required Future<void> Function(String code) onVerify,
  required void Function(String message) onAbort,
  VoidCallback? onCancel,
  bool quick = false,
  bool paced = false,
}) {
  var closed = false;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      void close() {
        if (closed) return;
        closed = true;
        Navigator.of(ctx).pop();
      }

      final p = ctx.pal;
      return Tid.box(
        '$testId-modal',
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
          child: Container(
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.edge), boxShadow: [BoxShadow(color: p.hardShadow, offset: const Offset(0, 3))]),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Tid('$testId-modal-title', child: Semantics(header: true, child: Text(title, style: ts(19, FontWeight.w800, p.text, height: 1.3)))),
                const SizedBox(height: 12),
                OtpPanel(
                  challenge: challenge,
                  testId: testId,
                  confirmLabel: confirmLabel,
                  quick: quick,
                  paced: paced,
                  onVerify: (code) async {
                    await onVerify(code);
                    close();
                  },
                  onAbort: (m) {
                    close();
                    onAbort(m);
                  },
                  onCancel: () {
                    close();
                    onCancel?.call();
                  },
                ),
              ]),
            ),
          ),
        ),
      );
    },
  );
}

