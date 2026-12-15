// Sign in: email and password, then a code when two-step verification is on. Also the test-customer
// chips and the "Sign in with Bug Syndicate ID" window.
import 'package:flutter/material.dart';

import '../../api/client.dart';
import '../../core/scope.dart';
import '../../ui/forms.dart';
import '../../ui/otp.dart';
import '../../ui/theme.dart';
import '../../ui/tid.dart';
import '../../ui/widgets.dart';
import '../nav.dart';
import '../playground.dart';
import '../whats_new.dart';
import 'auth_frame.dart';
import 'forgot.dart';
import 'id_signin.dart';
import 'register.dart';

const _testUsers = [
  ('avery', 'avery@bugsyndicate.test', 'Avery', 'Everyday'),
  ('nina', 'nina@bugsyndicate.test', 'Nina', 'New'),
  ('paige', 'paige@bugsyndicate.test', 'Paige', 'Power'),
  ('owen', 'owen@bugsyndicate.test', 'Owen', 'Low cash'),
  ('leo', 'leo@bugsyndicate.test', 'Leo', 'Locked'),
];

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _email = TextEditingController(text: context.session.lastEmail);
  final _password = TextEditingController();
  final Map<String, String> _errors = {};
  ({String? code, String message})? _formError;
  bool _busy = false;
  Json? _challenge;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _pick(String email) {
    setState(() {
      _email.text = email;
      _password.text = 'Test@1234';
      _errors.clear();
      _formError = null;
    });
  }

  Future<void> _submit() async {
    final errs = <String, String>{};
    if (_email.text.trim().isEmpty) errs['email'] = 'Enter your email address.';
    if (_password.text.isEmpty) errs['password'] = 'Enter your password.';
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
      _formError = null;
    });
    if (errs.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await context.api.post<Json>('/auth/login', {'email': _email.text, 'password': _password.text});
      if (!mounted) return;
      if (r.b('otpRequired') && r['challenge'] != null) {
        setState(() => _challenge = r.m('challenge'));
      } else if (r['token'] != null) {
        context.session.signIn(r.s('token'), r.m('user'));
      }
    } catch (e) {
      final s = splitError(e);
      if (!mounted) return;
      setState(() {
        if (s.field != null) {
          _errors[s.field!] = s.message;
        } else {
          _formError = (code: s.code, message: s.message);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final session = context.session;
    if (_challenge != null) {
      final ch = _challenge!;
      return AuthFrame(intro: true, testId: 'login-screen', children: [
        const AuthTitle('Verify it’s you'),
        const SizedBox(height: 16),
        OtpPanel(
          challenge: ch,
          testId: 'login-otp',
          confirmLabel: 'Verify and sign in',
          onVerify: (code) async {
            final r = await context.api.post<Json>('/auth/login/verify', {'challengeId': ch['id'], 'code': code});
            if (!mounted) return;
            context.session.signIn(r.s('token'), r.m('user'));
          },
          onAbort: (m) => setState(() {
            _challenge = null;
            _formError = (code: null, message: m);
          }),
          onCancel: () => setState(() => _challenge = null),
        ),
      ]);
    }

    return AuthFrame(intro: true, testId: 'login-screen', children: [
      const AuthTitle('Sign in'),
      const SizedBox(height: 24),
      ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.notice == null
            ? const SizedBox.shrink()
            : Padding(padding: const EdgeInsets.only(bottom: 16), child: BsAlert(session.notice, tone: Tone.info, testId: 'login-notice')),
      ),
      if (_formError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: BsAlert(_formError!.message, tone: Tone.error, title: _formError!.code == 'ACCOUNT_LOCKED' ? 'Account locked' : null, testId: 'login-error'),
        ),
      Tid.box(
        'login-form',
        child: AutofillGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Field(
              label: 'Email address',
              controller: _email,
              keyboard: TextInputType.emailAddress,
              autofill: const [AutofillHints.username, AutofillHints.email],
              action: TextInputAction.next,
              error: _errors['email'],
              testId: 'login-email',
              onChanged: (_) => setState(() => _errors.remove('email')),
            ),
            const SizedBox(height: 16),
            PasswordField(
              label: 'Password',
              controller: _password,
              error: _errors['password'],
              testId: 'login-password',
              autofill: const [AutofillHints.password],
              action: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) => setState(() => _errors.remove('password')),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: LinkBtn('Forgot password?', testId: 'login-forgot-link', onTap: () => push(context, const ForgotScreen(), '/forgot-password')),
            ),
            const SizedBox(height: 12),
            Btn('Sign in', expand: true, loading: _busy, testId: 'login-submit', onPressed: _submit),
            const SizedBox(height: 12),
            Btn('Sign in with Bug Syndicate ID', expand: true, kind: BtnKind.secondary, testId: 'login-id', onPressed: () async {
              final r = await push<Json>(context, const IdSignInScreen(), '/id');
              if (r != null && mounted) context.session.signIn(r.s('token'), r.m('user'));
            }),
          ]),
        ),
      ),
      const SizedBox(height: 20),
      Center(
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('New here? ', style: ts(15, FontWeight.w500, p.text2)),
          LinkBtn('Open an account', testId: 'login-register-link', onTap: () => push(context, const RegisterScreen(), '/register')),
        ]),
      ),
      const SizedBox(height: 32),
      _TestCustomers(onPick: _pick),
      const SizedBox(height: 16),
      Center(
        child: Wrap(spacing: 20, alignment: WrapAlignment.center, children: [
          LinkBtn('Testing playground', small: true, testId: 'login-playground-link', onTap: () => push(context, const PlaygroundScreen(), '/playground')),
          LinkBtn('What’s new', small: true, testId: 'login-whats-new-link', onTap: () => push(context, const WhatsNewScreen(), '/whats-new')),
        ]),
      ),
    ]);
  }
}

/// Test customers: a quiet panel under the form. Each chip fills in that customer's email and password.
class _TestCustomers extends StatelessWidget {
  const _TestCustomers({required this.onPick});
  final void Function(String email) onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Tid.box(
      'login-demo-users',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text('Test customers', style: ts(15, FontWeight.w800, p.text))),
          const SizedBox(height: 2),
          Text.rich(TextSpan(style: ts(13, FontWeight.w500, p.text2, height: 1.45), children: [
            const TextSpan(text: 'Password '),
            TextSpan(text: 'Test@1234', style: ts(13, FontWeight.w800, p.text)),
            const TextSpan(text: ' · code '),
            TextSpan(text: '123456', style: ts(13, FontWeight.w800, p.text)),
          ])),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (id, email, name, role) in _testUsers)
              Tid.tap(
                'login-use-$id',
                child: Semantics(
                  label: 'Use $name, ${role.toLowerCase()}, $email',
                  button: true,
                  excludeSemantics: true,
                  onTap: () => onPick(email),
                  child: Material(
                    color: p.surface,
                    shape: StadiumBorder(side: BorderSide(color: p.edge)),
                    child: InkWell(
                      onTap: () => onPick(email),
                      customBorder: const StadiumBorder(),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: p.band,
                            child: Text(name[0], style: ts(13, FontWeight.w800, p.ink)),
                          ),
                          const SizedBox(width: 8),
                          Text(name, style: ts(14, FontWeight.w700, p.text)),
                          const SizedBox(width: 6),
                          Text(role, style: ts(13, FontWeight.w500, p.text2)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}
