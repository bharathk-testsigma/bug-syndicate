// Profile (name, address, email and mobile with a code) and Settings (password, two-step code, sign out
// everywhere, alerts, theme).
import 'package:flutter/material.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/forms.dart';
import '../ui/otp.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Json _loaded = Map<String, dynamic>.from(context.session.user ?? const {});
  late final _name = TextEditingController(text: _loaded.s('name'));
  late final _address = TextEditingController(text: _loaded.s('address'));
  final Map<String, String> _errors = {};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final errs = <String, String>{};
    if (!nameRule.hasMatch(_name.text.trim())) errs['name'] = 'Enter your full name using letters only.';
    if (_address.text.trim().length < 10) errs['address'] = 'Enter your full address (10 to 200 characters).';
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;
    setState(() => _busy = true);
    final toast = context.toast;
    final session = context.session;
    try {
      final r = await context.api.patch<Json>('/me', {'name': _name.text, 'address': _address.text});
      session.setUser(r.m('user'));
      toast.success('Profile saved');
    } catch (e) {
      final s = splitError(e);
      if (s.field != null) {
        if (mounted) setState(() => _errors[s.field!] = s.message);
      } else {
        toast.error('Couldn’t save', s.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeContact(String field, {String value = '', String? error}) async {
    final ctrl = TextEditingController(text: value);
    var err = error;
    var busy = false;
    Json? challenge;
    final api = context.api;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => BsDialog(
          title: field == 'email' ? 'Change email address' : 'Change mobile number',
          testId: 'contact-modal',
          body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('We’ll send a code to the new ${field == 'email' ? 'email address' : 'number'} to confirm it’s yours.', style: ts(14.5, FontWeight.w500, ctx.pal.text2, height: 1.45)),
            const SizedBox(height: 12),
            Field(
              label: field == 'email' ? 'New email address' : 'New mobile number',
              controller: ctrl,
              keyboard: field == 'email' ? TextInputType.emailAddress : TextInputType.phone,
              maxLength: field == 'phone' ? 10 : null,
              error: err,
              autofocus: true,
              testId: 'contact-value',
              onChanged: (_) => setD(() => err = null),
            ),
          ]),
          actions: [
            Btn('Cancel', kind: BtnKind.secondary, testId: 'contact-cancel', onPressed: () => Navigator.of(ctx).pop()),
            Btn('Send code', loading: busy, testId: 'contact-continue', onPressed: () async {
              setD(() => busy = true);
              try {
                final r = await api.post<Json>('/me/contact', {'field': field, 'value': ctrl.text});
                challenge = r.m('challenge');
                if (ctx.mounted) Navigator.of(ctx).pop();
              } catch (e) {
                if (ctx.mounted) {
                  setD(() {
                    err = splitError(e).message;
                    busy = false;
                  });
                }
              }
            }),
          ],
        ),
      ),
    );
    final ch = challenge;
    if (ch == null || !mounted) return;
    final typed = ctrl.text;
    String? reopenWith;
    var reopen = false;
    final session = context.session;
    final toast = context.toast;
    await showOtpDialog(
      context,
      title: 'Confirm the change',
      challenge: ch,
      testId: 'contact-otp',
      confirmLabel: 'Confirm change',
      paced: true,
      onVerify: (code) async {
        final r = await api.post<Json>('/me/contact/verify', {'challengeId': ch['id'], 'code': code});
        final u = r.m('user');
        session.setUser(u);
        toast.success(field == 'email' ? 'Email updated' : 'Mobile number updated', 'Now ${field == 'email' ? maskEmail(u.s('email')) : maskPhone(u.s('phone'))}.');
      },
      onAbort: (m) {
        reopen = true;
        reopenWith = m;
      },
      onCancel: () => reopen = true,
    );
    if (reopen && mounted) _changeContact(field, value: typed, error: reopenWith);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final session = context.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final u = session.user ?? const <String, dynamic>{};
        final dirty = _name.text != u.s('name') || _address.text != u.s('address');
        return BsScaffold(
          title: 'Profile',
          testId: 'profile-screen',
          body: ScreenBody(
            band: const Band(title: 'Profile', subtitle: 'Your personal details. Changes to your email or mobile number need a code.'),
            children: [
              Panel(
                title: 'Personal details',
                hard: true,
                testId: 'profile-details',
                child: Tid.box(
                  'profile-form',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
                    Field(label: 'Full name', controller: _name, caps: TextCapitalization.words, error: _errors['name'], testId: 'profile-name', onChanged: (_) => setState(() => _errors.remove('name'))),
                    Field(label: 'Address', controller: _address, maxLines: 3, minLines: 2, maxLength: 200, error: _errors['address'], hint: 'Used on your statements.', testId: 'profile-address', onChanged: (_) => setState(() => _errors.remove('address'))),
                    Kv([
                      KvRow('Date of birth', u.s('dob').isEmpty ? '—' : isoToUs(u.s('dob')), testId: 'profile-dob'),
                      KvRow('Social Security number', u.s('ssn'), testId: 'profile-ssn'),
                      KvRow('Customer since', u['createdAt'] == null ? '—' : fmtDate(u.i('createdAt'))),
                    ]),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Btn('Undo changes', kind: BtnKind.secondary, testId: 'profile-reset', onPressed: dirty
                          ? () => setState(() {
                                _name.text = u.s('name');
                                _address.text = u.s('address');
                                _errors.clear();
                              })
                          : null),
                      const SizedBox(width: 8),
                      Btn('Save changes', loading: _busy, testId: 'profile-save', onPressed: dirty ? _save : null),
                    ]),
                  ], 14)),
                ),
              ),
              Panel(
                title: 'Contact details',
                testId: 'profile-contact',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Icon(Icons.mail_outline_rounded, color: p.ink, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Email', style: ts(12.5, FontWeight.w600, p.text2)),
                        Tid('profile-email', child: Text(u.s('email'), style: ts(15, FontWeight.w800, p.text))),
                      ]),
                    ),
                    Btn('Change', small: true, kind: BtnKind.secondary, testId: 'profile-change-email', onPressed: () => _changeContact('email')),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Icon(Icons.phone_iphone_rounded, color: p.ink, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Mobile', style: ts(12.5, FontWeight.w600, p.text2)),
                        Tid('profile-phone', child: Text(formatPhone(u.s('phone')), style: ts(15, FontWeight.w800, p.text, features: tabular))),
                      ]),
                    ),
                    Btn('Change', small: true, kind: BtnKind.secondary, testId: 'profile-change-phone', onPressed: () => _changeContact('phone')),
                  ]),
                  const SizedBox(height: 12),
                  Divider(color: p.border),
                  const SizedBox(height: 8),
                  Tid('profile-limits', child: Text('Transfer limits: ${usd(session.perTxnLimit)} per transfer, ${usd(session.dailyLimit)} a day.', style: ts(13.5, FontWeight.w500, p.text2))),
                ]),
              ),
            ],
          ),
        );
      },
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  final Map<String, String> _errors = {};
  String? _busy;
  String? _themeDraft;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _pref(Map<String, Object?> patch, String label) async {
    setState(() => _busy = label);
    final toast = context.toast;
    final session = context.session;
    try {
      final r = await context.api.patch<Json>('/me/prefs', patch);
      session.setUser(r.m('user'));
      toast.success('Saved');
    } catch (e) {
      toast.error('Couldn’t save', splitError(e).message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _changePassword() async {
    final errs = <String, String>{};
    if (_current.text.isEmpty) errs['current'] = 'Enter your current password.';
    if (!passwordRule.hasMatch(_next.text)) errs['next'] = weakPasswordMessage;
    if (_confirm.text != _next.text) errs['confirm'] = 'The passwords don’t match.';
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;
    setState(() => _busy = 'pw');
    final session = context.session;
    try {
      await context.api.post<dynamic>('/me/password', {'current': _current.text, 'next': _next.text});
      await session.signOut('Password changed. Sign in with your new password.');
    } catch (e) {
      final s = splitError(e);
      if (mounted) setState(() => _errors[s.field ?? 'current'] = s.message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _signOutAll() {
    showBsDialog<void>(
      context,
      title: 'Sign out of all devices?',
      testId: 'sign-out-all-modal',
      body: (_) => const Text('You’ll need to sign in again on every device, including this one.'),
      actions: (ctx) => [
        Btn('Cancel', kind: BtnKind.secondary, testId: 'sign-out-all-cancel', onPressed: () => Navigator.of(ctx).pop()),
        Btn('Sign out all', kind: BtnKind.danger, testId: 'sign-out-all-confirm', onPressed: () async {
          final session = context.session;
          try {
            await context.api.post<dynamic>('/me/sign-out-all');
          } catch (_) {/* signs out here anyway */}
          if (ctx.mounted) Navigator.of(ctx).pop();
          await session.signOut('You’ve been signed out of all devices.');
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final prefs = session.prefsMap;
        return BsScaffold(
          title: 'Settings',
          testId: 'settings-screen',
          body: ScreenBody(
            band: const Band(title: 'Settings', subtitle: 'Security, notifications and appearance.'),
            children: [
              Panel(
                title: 'Change password',
                hard: true,
                testId: 'settings-password',
                child: Tid.box(
                  'password-form',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gapped([
                    PasswordField(label: 'Current password', controller: _current, error: _errors['current'], testId: 'settings-current-password', onChanged: (_) => setState(() => _errors.remove('current'))),
                    PasswordField(label: 'New password', controller: _next, error: _errors['next'], showStrength: true, testId: 'settings-new-password', onChanged: (_) => setState(() => _errors.remove('next'))),
                    PasswordField(label: 'Confirm new password', controller: _confirm, error: _errors['confirm'], testId: 'settings-confirm-password', onChanged: (_) => setState(() => _errors.remove('confirm'))),
                    const BsAlert('You’ll be signed out on all devices after you change your password.', tone: Tone.info),
                    Align(alignment: Alignment.centerRight, child: Btn('Change password', loading: _busy == 'pw', testId: 'settings-password-save', onPressed: _changePassword)),
                  ], 14)),
                ),
              ),
              Panel(
                title: 'Security',
                testId: 'settings-security',
                child: Column(children: [
                  SwitchRow(
                    label: 'Ask for a code when I sign in',
                    description: 'Two-step verification with a one-time code.',
                    value: prefs['loginOtp'] == true,
                    enabled: _busy != 'otp',
                    divider: false,
                    testId: 'settings-login-otp',
                    onChanged: (v) => _pref({'loginOtp': v}, 'otp'),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: context.pal.border))),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Sign out everywhere', style: ts(15, FontWeight.w700, context.pal.text)),
                          Text('Ends every session, including this one.', style: ts(13.5, FontWeight.w500, context.pal.text2)),
                        ]),
                      ),
                      Btn('Sign out all', small: true, kind: BtnKind.secondary, testId: 'settings-sign-out-all', onPressed: _signOutAll),
                    ]),
                  ),
                ]),
              ),
              Panel(
                title: 'Notifications',
                testId: 'settings-notifications',
                child: Column(children: [
                  SwitchRow(label: 'Email alerts', description: 'Transactions, statements and security alerts.', value: prefs['emailAlerts'] == true, enabled: _busy != 'email', divider: false, testId: 'settings-email-alerts', onChanged: (v) => _pref({'emailAlerts': v}, 'email')),
                  SwitchRow(label: 'SMS alerts', description: 'Texts for every debit and credit.', value: prefs['smsAlerts'] == true, enabled: _busy != 'sms', testId: 'settings-sms-alerts', onChanged: (v) => _pref({'smsAlerts': v}, 'sms')),
                  SwitchRow(label: 'Offers and news', description: 'Occasional product updates.', value: prefs['marketing'] == true, enabled: _busy != 'mkt', testId: 'settings-marketing', onChanged: (v) => _pref({'marketing': v}, 'mkt')),
                ]),
              ),
              Panel(
                title: 'Appearance',
                testId: 'settings-appearance',
                child: RadioChoices<String>(
                  label: 'Theme',
                  value: _themeDraft ?? (prefs['theme']?.toString() ?? 'light'),
                  testId: 'settings-theme',
                  options: const [Opt('light', 'Light'), Opt('dark', 'Dark'), Opt('system', 'Match my device')],
                  onChanged: (v) {
                    setState(() => _themeDraft = v);
                    _pref({'theme': v}, 'theme').whenComplete(() {
                      if (mounted) setState(() => _themeDraft = null);
                    });
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Opens Profile from anywhere.
void openProfile(BuildContext context) => push(context, const ProfileScreen(), '/profile');
