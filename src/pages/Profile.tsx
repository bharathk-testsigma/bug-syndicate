import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Mail, Phone } from 'lucide-react';
import { api } from '../api/client';
import { useAuth } from '../app/auth';
import { fmtDate, splitError, useDocumentTitle } from '../app/hooks';
import type { PublicChallenge, PublicUser } from '../backend/types';
import { formatPhone, usd, maskEmail, maskPhone } from '../backend/money';
import { OtpModal } from '../components/Otp';
import { Alert, Button, Card, Modal, PageHeader, PasswordInput, RadioGroup, Switch, TextArea, TextInput, useToast } from '../components/ui';

export function ProfilePage() {
  useDocumentTitle('Profile');
  const { user, setUser } = useAuth();
  const toast = useToast();
  const [form, setForm] = useState({ name: user?.name || '', address: user?.address || '' });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const [contact, setContact] = useState<{ field: 'email' | 'phone'; value: string; error?: string } | null>(null);
  const [challenge, setChallenge] = useState<PublicChallenge | null>(null);
  if (!user) return null;
  const dirty = form.name !== user.name || form.address !== user.address;

  async function save(e: React.FormEvent) {
    e.preventDefault();
    const errs: Record<string, string> = {};
    if (!/^[A-Za-z][A-Za-z .'-]{1,59}$/.test(form.name.trim())) errs.name = 'Enter your full name using letters only.';
    if (form.address.trim().length < 10) errs.address = 'Enter your full address (10 to 200 characters).';
    setErrors(errs);
    if (Object.keys(errs).length) return;
    setBusy(true);
    try { const r = await api<{ user: PublicUser }>('PATCH', '/me', form); setUser(r.user); toast({ tone: 'success', title: 'Profile saved' }); }
    catch (err) { const s = splitError(err); if (s.field) setErrors({ [s.field]: s.message }); else toast({ tone: 'error', title: 'Couldn’t save', message: s.message }); }
    finally { setBusy(false); }
  }
  async function startContact() {
    if (!contact) return;
    setBusy(true);
    try { const r = await api<{ challenge: PublicChallenge }>('POST', '/me/contact', { field: contact.field, value: contact.value }); setChallenge(r.challenge); }
    catch (err) { setContact({ ...contact, error: splitError(err).message }); }
    finally { setBusy(false); }
  }

  return (
    <>
      <PageHeader title="Profile" subtitle="Your personal details. Changes to your email or mobile number need a code." />
      <div className="grid-12">
        <Card className="span-7" title="Personal details" testId="profile-details">
          <form className="stack" onSubmit={save} noValidate data-testid="profile-form">
            <TextInput label="Full name" value={form.name} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, name: v })))(e.target.value)} error={errors.name} testId="profile-name" required />
            <TextArea label="Address" value={form.address} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, address: v })))(e.target.value)} error={errors.address} rows={3} maxLength={200} testId="profile-address" hint="Used on your statements." />
            <dl className="kv">
              <dt>Date of birth</dt><dd data-testid="profile-dob">{fmtDate(Date.parse(user.dob))}</dd>
              <dt>Social Security number</dt><dd className="bob-num" data-testid="profile-ssn">{user.ssn}</dd>
              <dt>Customer since</dt><dd>{fmtDate(user.createdAt)}</dd>
            </dl>
            <div className="row" style={{ justifyContent: 'flex-end' }}>
              <Button variant="secondary" disabled={!dirty} onClick={() => { setForm({ name: user.name, address: user.address }); setErrors({}); }} testId="profile-reset">Undo changes</Button>
              <Button type="submit" loading={busy && !contact} disabled={!dirty} testId="profile-save">Save changes</Button>
            </div>
          </form>
        </Card>
        <Card className="span-5" title="Contact details" testId="profile-contact">
          <div className="stack">
            <div className="row-between"><div className="row"><Mail size={20} strokeWidth={1.75} aria-hidden /><div><div className="small text-2">Email</div><strong data-testid="profile-email">{user.email}</strong></div></div>
              <Button size="sm" variant="secondary" onClick={() => setContact({ field: 'email', value: '' })} testId="profile-change-email">Change</Button></div>
            <div className="row-between"><div className="row"><Phone size={20} strokeWidth={1.75} aria-hidden /><div><div className="small text-2">Mobile</div><strong className="bob-num" data-testid="profile-phone">{formatPhone(user.phone)}</strong></div></div>
              <Button size="sm" variant="secondary" onClick={() => setContact({ field: 'phone', value: '' })} testId="profile-change-phone">Change</Button></div>
            <hr style={{ border: 0, borderTop: '1px solid var(--border)', width: '100%' }} />
            <div className="small text-2">Transfer limits: {usd(user.perTxnLimit)} per transfer, {usd(user.dailyLimit)} a day.</div>
          </div>
        </Card>
      </div>
      <Modal open={!!contact && !challenge} title={contact?.field === 'email' ? 'Change email address' : 'Change mobile number'} onClose={() => setContact(null)} testId="contact-modal"
        footer={<><Button variant="secondary" onClick={() => setContact(null)} testId="contact-cancel">Cancel</Button><Button loading={busy} onClick={startContact} testId="contact-continue">Send code</Button></>}>
        {contact && <div className="stack" style={{ color: 'var(--text)' }}>
          <p className="text-2">We&rsquo;ll send a code to the new {contact.field === 'email' ? 'email address' : 'number'} to confirm it&rsquo;s yours.</p>
          <TextInput label={contact.field === 'email' ? 'New email address' : 'New mobile number'} type={contact.field === 'email' ? 'email' : 'tel'} inputMode={contact.field === 'phone' ? 'numeric' : undefined}
            maxLength={contact.field === 'phone' ? 10 : undefined} value={contact.value} onChange={(e) => setContact({ ...contact, value: e.target.value, error: undefined })} error={contact.error} testId="contact-value" data-autofocus />
        </div>}
      </Modal>
      {challenge && contact && (
        <OtpModal open title="Confirm the change" challenge={challenge} testId="contact-otp" confirmLabel="Confirm change" paced
          onVerify={async (code) => {
            const r = await api<{ user: PublicUser }>('POST', '/me/contact/verify', { challengeId: challenge.id, code });
            setUser(r.user); toast({ tone: 'success', title: contact.field === 'email' ? 'Email updated' : 'Mobile number updated', message: `Now ${contact.field === 'email' ? maskEmail(r.user.email) : maskPhone(r.user.phone)}.` });
            setChallenge(null); setContact(null);
          }}
          onAbort={(m) => { setChallenge(null); setContact({ ...contact, error: m }); }}
          onCancel={() => setChallenge(null)} />
      )}
    </>
  );
}

export function SettingsPage() {
  useDocumentTitle('Settings');
  const { user, setUser, signOut } = useAuth();
  const toast = useToast();
  const navigate = useNavigate();
  const [pw, setPw] = useState({ current: '', next: '', confirm: '' });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState<string | null>(null);
  const [signOutAll, setSignOutAll] = useState(false);
  const [themeDraft, setThemeDraft] = useState<string | null>(null);
  if (!user) return null;

  async function pref(patch: Partial<PublicUser['prefs']>, label: string) {
    setBusy(label);
    try { const r = await api<{ user: PublicUser }>('PATCH', '/me/prefs', patch); setUser(r.user); toast({ tone: 'success', title: 'Saved' }); }
    catch (e) { toast({ tone: 'error', title: 'Couldn’t save', message: splitError(e).message }); }
    finally { setBusy(null); }
  }
  async function changePw(e: React.FormEvent) {
    e.preventDefault();
    const errs: Record<string, string> = {};
    if (!pw.current) errs.current = 'Enter your current password.';
    if (!/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$/.test(pw.next)) errs.next = 'Use at least 8 characters with an uppercase letter, a lowercase letter, a number and a symbol.';
    if (pw.confirm !== pw.next) errs.confirm = 'The passwords don’t match.';
    setErrors(errs);
    if (Object.keys(errs).length) return;
    setBusy('pw');
    try {
      await api('POST', '/me/password', { current: pw.current, next: pw.next });
      await signOut('Password changed. Sign in with your new password.');
      navigate('/login');
    } catch (err) { const s = splitError(err); setErrors({ [s.field || 'current']: s.message }); }
    finally { setBusy(null); }
  }

  return (
    <>
      <PageHeader title="Settings" subtitle="Security, notifications and appearance." />
      <div className="grid-12">
        <Card className="span-6" title="Change password" testId="settings-password">
          <form className="stack" onSubmit={changePw} noValidate data-testid="password-form">
            <PasswordInput label="Current password" value={pw.current} onChange={(e) => ((v) => setPw((prev) => ({ ...prev, current: v })))(e.target.value)} error={errors.current} testId="settings-current-password" required />
            <PasswordInput label="New password" value={pw.next} onChange={(e) => ((v) => setPw((prev) => ({ ...prev, next: v })))(e.target.value)} error={errors.next} showStrength testId="settings-new-password" required />
            <PasswordInput label="Confirm new password" value={pw.confirm} onChange={(e) => ((v) => setPw((prev) => ({ ...prev, confirm: v })))(e.target.value)} error={errors.confirm} autoComplete="new-password" testId="settings-confirm-password" required />
            <Alert tone="info">You&rsquo;ll be signed out on all devices after you change your password.</Alert>
            <div className="row" style={{ justifyContent: 'flex-end' }}><Button type="submit" loading={busy === 'pw'} testId="settings-password-save">Change password</Button></div>
          </form>
        </Card>
        <div className="span-6 stack-lg">
          <Card title="Security" testId="settings-security">
            <Switch label="Ask for a code when I sign in" description="Two-step verification with a one-time code." checked={user.prefs.loginOtp} disabled={busy === 'otp'} onChange={(v) => pref({ loginOtp: v }, 'otp')} testId="settings-login-otp" />
            <div className="bob-switch-row"><div><div className="bob-switch-row__label">Sign out everywhere</div><div className="bob-check__desc">Ends every session, including this one.</div></div>
              <Button size="sm" variant="secondary" onClick={() => setSignOutAll(true)} testId="settings-sign-out-all">Sign out all</Button></div>
          </Card>
          <Card title="Notifications" testId="settings-notifications">
            <Switch label="Email alerts" description="Transactions, statements and security alerts." checked={user.prefs.emailAlerts} disabled={busy === 'email'} onChange={(v) => pref({ emailAlerts: v }, 'email')} testId="settings-email-alerts" />
            <Switch label="SMS alerts" description="Texts for every debit and credit." checked={user.prefs.smsAlerts} disabled={busy === 'sms'} onChange={(v) => pref({ smsAlerts: v }, 'sms')} testId="settings-sms-alerts" />
            <Switch label="Offers and news" description="Occasional product updates." checked={user.prefs.marketing} disabled={busy === 'mkt'} onChange={(v) => pref({ marketing: v }, 'mkt')} testId="settings-marketing" />
          </Card>
          <Card title="Appearance" testId="settings-appearance">
            <RadioGroup label="Theme" name="theme" inline value={themeDraft ?? user.prefs.theme} onChange={(v) => { setThemeDraft(v); pref({ theme: v as any }, 'theme').finally(() => setThemeDraft(null)); }} testId="settings-theme"
              options={[{ value: 'light', label: 'Light' }, { value: 'dark', label: 'Dark' }, { value: 'system', label: 'Match my device' }]} />
          </Card>
        </div>
      </div>
      <Modal open={signOutAll} destructive title="Sign out of all devices?" onClose={() => setSignOutAll(false)} testId="sign-out-all-modal"
        footer={<><Button variant="secondary" onClick={() => setSignOutAll(false)} testId="sign-out-all-cancel">Cancel</Button><Button variant="danger" onClick={async () => { await api('POST', '/me/sign-out-all').catch(() => {}); await signOut('You’ve been signed out of all devices.'); navigate('/login'); }} testId="sign-out-all-confirm">Sign out all</Button></>}>
        You&rsquo;ll need to sign in again on every device, including this one.
      </Modal>
    </>
  );
}
