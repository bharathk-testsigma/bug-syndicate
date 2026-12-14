// Reset a forgotten password: email, a code to the registered mobile, then a new password.
import 'package:flutter/material.dart';

import '../../api/client.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../ui/forms.dart';
import '../../ui/otp.dart';
import '../../ui/theme.dart';
import '../../ui/tid.dart';
import '../../ui/widgets.dart';
import 'auth_frame.dart';

class ForgotScreen extends StatefulWidget {
  const ForgotScreen({super.key});
  @override
  State<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends State<ForgotScreen> {
  String _stage = 'email';
  final _email = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  final Map<String, String> _errors = {};
  String? _formError;
  bool _busy = false;
  Json? _challenge;
  String _resetToken = '';

  @override
  void dispose() {
    _email.dispose();
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    setState(() => _formError = null);
    if (_email.text.trim().isEmpty) {
      setState(() => _errors['email'] = 'Enter your email address.');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await context.api.post<Json>('/auth/forgot', {'email': _email.text});
      if (!mounted) return;
      setState(() {
        _challenge = r.m('challenge');
        _stage = 'otp';
        _errors.clear();
      });
    } catch (e) {
      final s = splitError(e);
      if (!mounted) return;
      setState(() {
        if (s.field != null) {
          _errors[s.field!] = s.message;
        } else {
          _formError = s.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _formError = null);
    final errs = <String, String>{};
    if (!passwordRule.hasMatch(_pw.text)) errs['password'] = weakPasswordMessage;
    if (_pw2.text != _pw.text) errs['confirm'] = 'The passwords don’t match.';
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      await context.api.post<dynamic>('/auth/reset', {'resetToken': _resetToken, 'password': _pw.text});
      if (!mounted) return;
      context.session.setNotice('Your password has been reset. Sign in with your new password.');
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      final s = splitError(e);
      if (!mounted) return;
      setState(() {
        if (s.code == 'CHALLENGE_GONE') {
          _stage = 'email';
          _formError = s.message;
        } else if (s.field != null) {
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
    return AuthFrame(back: true, testId: 'forgot-screen', children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AuthTitle(_stage == 'password' ? 'Choose a new password' : 'Reset your password'),
        if (_stage == 'email')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Enter the email you use for Bug Syndicate. We’ll send a code to your registered mobile number.', style: ts(15, FontWeight.w500, p.text2, height: 1.45)),
          ),
      ]),
      if (_formError != null) BsAlert(_formError, tone: Tone.error, testId: 'forgot-error'),
      if (_stage == 'email')
        Tid.box(
          'forgot-form',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
            Field(label: 'Email address', controller: _email, keyboard: TextInputType.emailAddress, error: _errors['email'], testId: 'forgot-email', onSubmitted: (_) => _sendCode(), onChanged: (_) => setState(() => _errors.remove('email'))),
            Btn('Send code', expand: true, loading: _busy, testId: 'forgot-submit', onPressed: _sendCode),
            Align(alignment: Alignment.centerLeft, child: LinkBtn('Back to sign in', testId: 'forgot-back', onTap: () => Navigator.of(context).maybePop())),
          ], 14)),
        ),
      if (_stage == 'otp' && _challenge != null)
        OtpPanel(
          challenge: _challenge!,
          testId: 'forgot-otp',
          confirmLabel: 'Verify code',
          onVerify: (code) async {
            final r = await context.api.post<Json>('/auth/forgot/verify', {'challengeId': _challenge!['id'], 'code': code});
            if (!mounted) return;
            setState(() {
              _resetToken = r.s('resetToken');
              _stage = 'password';
            });
          },
          onAbort: (m) => setState(() {
            _stage = 'email';
            _formError = m;
          }),
          onCancel: () => setState(() => _stage = 'email'),
        ),
      if (_stage == 'password')
        Tid.box(
          'reset-form',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
            PasswordField(label: 'New password', controller: _pw, error: _errors['password'], showStrength: true, testId: 'reset-password', onChanged: (_) => setState(() => _errors.remove('password'))),
            PasswordField(label: 'Confirm new password', controller: _pw2, error: _errors['confirm'], testId: 'reset-confirm-password', onChanged: (_) => setState(() => _errors.remove('confirm'))),
            Btn('Save new password', expand: true, loading: _busy, testId: 'reset-submit', onPressed: _save),
          ], 14)),
        ),
    ]);
  }
}
