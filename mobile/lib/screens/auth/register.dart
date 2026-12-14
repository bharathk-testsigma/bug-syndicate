// Open an account: about you, how to reach you, a password, then a code sent to the mobile number.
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

const _titles = ['About you', 'How to reach you', 'Secure your account', 'Verify your mobile number'];
const _stepFields = [
  ['name', 'dob', 'ssn'],
  ['email', 'phone'],
  ['password', 'confirmPassword', 'acceptTerms'],
];

/// Accepts "YYYY-MM-DD", "MM/DD/YYYY" or "MM-DD-YYYY"; returns ISO or null.
String? parseDob(String text) {
  final t = text.trim();
  var m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(t);
  if (m != null) return t;
  m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(t);
  if (m != null) return '${m.group(3)}-${m.group(1)!.padLeft(2, '0')}-${m.group(2)!.padLeft(2, '0')}';
  return null;
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  int _step = 0;
  final _name = TextEditingController();
  final _dob = TextEditingController();
  final _ssn = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _terms = false;
  final Map<String, String> _errors = {};
  String? _formError;
  bool _busy = false;
  Json? _challenge;

  @override
  void dispose() {
    for (final c in [_name, _dob, _ssn, _email, _phone, _pw, _pw2]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _validate(int step) {
    final e = <String, String>{};
    if (step == 0) {
      if (!nameRule.hasMatch(_name.text.trim())) e['name'] = 'Enter your full legal name.';
      final iso = parseDob(_dob.text);
      if (_dob.text.trim().isEmpty) {
        e['dob'] = 'Enter your date of birth.';
      } else if (iso == null || DateTime.tryParse(iso) == null) {
        e['dob'] = 'Enter a real date of birth.';
      } else if (DateTime.now().difference(DateTime.parse(iso)).inDays / 365.25 < 18) {
        e['dob'] = 'You must be 18 or older to open an account.';
      }
      if (!validSsn(_ssn.text)) e['ssn'] = 'Enter a valid Social Security number, like 123-45-6789.';
    }
    if (step == 1) {
      if (!emailRule.hasMatch(_email.text.trim())) e['email'] = 'Enter a valid email address, like name@example.com.';
      if (!phoneRule.hasMatch(_phone.text.replaceAll(RegExp(r'\D'), ''))) e['phone'] = 'Enter a 10-digit US mobile number, like (415) 555-0142.';
    }
    if (step == 2) {
      if (!passwordRule.hasMatch(_pw.text)) e['password'] = weakPasswordMessage;
      if (_pw2.text != _pw.text) e['confirmPassword'] = 'The passwords don’t match.';
      if (!_terms) e['acceptTerms'] = 'You need to agree to the terms before you continue.';
    }
    return e;
  }

  Map<String, Object?> get _body => {
        'name': _name.text,
        'dob': parseDob(_dob.text) ?? _dob.text,
        'ssn': _ssn.text,
        'email': _email.text,
        'phone': _phone.text,
        'password': _pw.text,
        'confirmPassword': _pw2.text,
        'acceptTerms': _terms,
      };

  Future<void> _next() async {
    setState(() => _formError = null);
    final errs = _validate(_step);
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;
    final api = context.api;
    if (_step == 1) {
      setState(() => _busy = true);
      try {
        final r = await api.post<Json>('/auth/check-email', {'email': _email.text});
        if (!mounted) return;
        if (r['available'] != true) {
          setState(() => _errors['email'] = 'An account with this email already exists. Sign in instead.');
          return;
        }
      } catch (e) {
        if (mounted) setState(() => _formError = splitError(e).message);
        return;
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    if (_step < 2) {
      setState(() => _step++);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await api.post<Json>('/auth/register', _body);
      if (!mounted) return;
      setState(() {
        _challenge = r.m('challenge');
        _step = 3;
      });
    } catch (e) {
      final s = splitError(e);
      if (!mounted) return;
      setState(() {
        if (s.field != null) {
          final back = _stepFields.indexWhere((fs) => fs.contains(s.field));
          if (back >= 0) _step = back;
          _errors
            ..clear()
            ..[s.field!] = s.message;
        } else {
          _formError = s.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(parseDob(_dob.text) ?? '') ?? DateTime(now.year - 30, 1, 1);
    final d = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(now.year - 120), lastDate: now, helpText: 'Date of birth');
    if (d != null) setState(() => _dob.text = '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}/${d.year}');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    void clear(String k) => setState(() => _errors.remove(k));
    return AuthFrame(back: true, testId: 'register-screen', children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
          label: 'Step ${_step + 1} of 4',
          child: ExcludeSemantics(
            child: Row(children: [
              for (var i = 0; i < 4; i++)
                Expanded(child: Container(height: 6, margin: EdgeInsets.only(right: i < 3 ? 6 : 0), decoration: BoxDecoration(color: i <= _step ? p.ink : p.border, borderRadius: BorderRadius.circular(3)))),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Tid('register-step', child: Eyebrow('Step ${_step + 1} of 4')),
        const SizedBox(height: 4),
        AuthTitle(_titles[_step]),
      ]),
      if (_formError != null) BsAlert(_formError, tone: Tone.error, testId: 'register-error'),
      if (_step < 3)
        Tid.box(
          'register-step-${_step + 1}',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
            if (_step == 0) ...[
              Field(label: 'Full name', controller: _name, error: _errors['name'], testId: 'register-name', caps: TextCapitalization.words, autofill: const [AutofillHints.name], onChanged: (_) => clear('name')),
              Field(
                label: 'Date of birth',
                controller: _dob,
                placeholder: 'MM/DD/YYYY',
                keyboard: TextInputType.datetime,
                error: _errors['dob'],
                hint: 'You must be 18 or older.',
                testId: 'register-dob',
                onChanged: (_) => clear('dob'),
                suffix: IconBtn(Icons.calendar_month_rounded, tooltip: 'Choose a date', testId: 'register-dob-picker', onPressed: _pickDob, size: 20),
              ),
              Field(
                label: 'Social Security number',
                controller: _ssn,
                keyboard: TextInputType.phone,
                maxLength: 11,
                error: _errors['ssn'],
                hint: '9 digits, like 123-45-6789. Use a test number: this bank is simulated.',
                testId: 'register-ssn',
                onChanged: (_) => clear('ssn'),
              ),
            ],
            if (_step == 1) ...[
              Field(label: 'Email address', controller: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], error: _errors['email'], testId: 'register-email', onChanged: (_) => clear('email')),
              Field(
                label: 'Mobile number',
                controller: _phone,
                keyboard: TextInputType.phone,
                maxLength: 14,
                autofill: const [AutofillHints.telephoneNumberNational],
                error: _errors['phone'],
                hint: 'We’ll send a code to this number.',
                testId: 'register-phone',
                onChanged: (_) => clear('phone'),
              ),
            ],
            if (_step == 2) ...[
              PasswordField(label: 'Create a password', controller: _pw, error: _errors['password'], showStrength: true, testId: 'register-password', autofill: const [AutofillHints.newPassword], onChanged: (_) => clear('password')),
              PasswordField(label: 'Confirm password', controller: _pw2, error: _errors['confirmPassword'], testId: 'register-confirm-password', autofill: const [AutofillHints.newPassword], onChanged: (_) => clear('confirmPassword')),
              CheckRow(
                label: 'I agree to the terms and conditions and the privacy policy.',
                value: _terms,
                error: _errors['acceptTerms'],
                testId: 'register-terms',
                onChanged: (v) => setState(() {
                  _terms = v;
                  _errors.remove('acceptTerms');
                }),
              ),
            ],
            Row(children: [
              if (_step > 0)
                Btn('Back', kind: BtnKind.secondary, testId: 'register-back', onPressed: () => setState(() {
                      _step--;
                      _errors.clear();
                    }))
              else
                LinkBtn('I already have an account', testId: 'register-login-link', onTap: () => Navigator.of(context).maybePop()),
              const Spacer(),
              Btn(_step == 2 ? 'Create account' : 'Continue', loading: _busy, testId: 'register-continue', onPressed: _next),
            ]),
          ], 14)),
        )
      else if (_challenge != null)
        OtpPanel(
          challenge: _challenge!,
          testId: 'register-otp',
          confirmLabel: 'Verify and open account',
          onVerify: (code) async {
            final r = await context.api.post<Json>('/auth/register/verify', {'challengeId': _challenge!['id'], 'code': code});
            if (!mounted) return;
            context.session.welcome = true;
            context.session.signIn(r.s('token'), r.m('user'));
          },
          onAbort: (m) => setState(() {
            _challenge = null;
            _step = 2;
            _formError = m;
          }),
          onCancel: () => setState(() {
            _challenge = null;
            _step = 2;
          }),
        ),
    ]);
  }
}
