// Sign in: email and password, then a code when two-step verification is on. Also the test-customer
// picker and the "Sign in with Bug Syndicate ID" window.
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
      return AuthFrame(testId: 'login-screen', children: [
        const AuthTitle('Verify it’s you'),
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
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const AuthTitle('Sign in'),
        const SizedBox(height: 4),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('New here? ', style: ts(15, FontWeight.w500, p.text2)),
          LinkBtn('Open an account', testId: 'login-register-link', onTap: () => push(context, const RegisterScreen(), '/register')),
        ]),
      ]),
      ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.notice == null ? const SizedBox.shrink() : BsAlert(session.notice, tone: Tone.info, testId: 'login-notice'),
      ),
      if (_formError != null) BsAlert(_formError!.message, tone: Tone.error, title: _formError!.code == 'ACCOUNT_LOCKED' ? 'Account locked' : null, testId: 'login-error'),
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
            const SizedBox(height: 14),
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
            const SizedBox(height: 6),
            Btn('Sign in', expand: true, loading: _busy, testId: 'login-submit', onPressed: _submit),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: ExcludeSemantics(
                child: Row(children: [
                  Expanded(child: Divider(color: p.border)),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('or', style: ts(13, FontWeight.w600, p.text2))),
                  Expanded(child: Divider(color: p.border)),
                ]),
              ),
            ),
            Btn('Sign in with Bug Syndicate ID', expand: true, kind: BtnKind.secondary, testId: 'login-id', onPressed: () async {
              final r = await push<Json>(context, const IdSignInScreen(), '/id');
              if (r != null && mounted) context.session.signIn(r.s('token'), r.m('user'));
            }),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Tid.box(
        'login-demo-users',
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.edge)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(header: true, child: Text('Or sign in as a test customer', style: ts(16, FontWeight.w800, p.text))),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (id, email, name, role) in _testUsers)
                Tid.tap(
                  'login-use-$id',
                  child: Semantics(
                    label: 'Use $name, ${role.toLowerCase()}, $email',
                    button: true,
                    excludeSemantics: true,
                    onTap: () => _pick(email),
                    child: InkWell(
                      onTap: () => _pick(email),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 96,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.edge)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(name, style: ts(14.5, FontWeight.w800, p.text)),
                          Text(role, style: ts(12.5, FontWeight.w600, p.text2)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            Text.rich(TextSpan(style: ts(13.5, FontWeight.w500, p.text2, height: 1.5), children: [
              const TextSpan(text: 'Password '),
              TextSpan(text: 'Test@1234', style: ts(13.5, FontWeight.w800, p.text)),
              const TextSpan(text: ', verification code '),
              TextSpan(text: '123456', style: ts(13.5, FontWeight.w800, p.text)),
              const TextSpan(text: '. Need failures on purpose? Use the testing playground.'),
            ])),
            const SizedBox(height: 4),
            Wrap(spacing: 16, children: [
              LinkBtn('Testing playground', small: true, testId: 'login-playground-link', onTap: () => push(context, const PlaygroundScreen(), '/playground')),
              LinkBtn('What’s new', small: true, testId: 'login-whats-new-link', onTap: () => push(context, const WhatsNewScreen(), '/whats-new')),
            ]),
          ]),
        ),
      ),
    ]);
  }
}
