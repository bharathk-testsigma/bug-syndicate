import { useEffect, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../app/auth';
import { splitError, useDocumentTitle } from '../app/hooks';
import { PHONE_RULE, validSsn } from '../backend/money';
import type { PublicChallenge, PublicUser } from '../backend/types';
import { LogoMark, Wordmark } from '../components/Logo';
import { OtpPanel } from '../components/Otp';
import { Alert, Button, Checkbox, PasswordInput, TextInput } from '../components/ui';
import { ID_MESSAGE } from './Embedded';

const TEST_USERS = [
  { id: 'avery', email: 'avery@bugsyndicate.test', name: 'Avery', role: 'Everyday' },
  { id: 'nina', email: 'nina@bugsyndicate.test', name: 'Nina', role: 'New' },
  { id: 'paige', email: 'paige@bugsyndicate.test', name: 'Paige', role: 'Power' },
  { id: 'owen', email: 'owen@bugsyndicate.test', name: 'Owen', role: 'Low cash' },
  { id: 'leo', email: 'leo@bugsyndicate.test', name: 'Leo', role: 'Locked' },
];

const PACKS = [
  { id: 'checking', name: 'Checking', line: 'For everyday money.', includes: 'Instant and ACH transfers, bill pay, a debit card.', terms: [['Limits', '$5,000 a transfer, $10,000 a day.'], ['Monthly fee', 'None.']] },
  { id: 'savings', name: 'Savings', line: 'For money that stays put.', includes: 'Transfers to checking in seconds, monthly statements.', terms: [['Minimum balance', 'None.'], ['Monthly fee', 'None.']] },
  { id: 'card', name: 'Debit card', line: 'Visa or Mastercard.', includes: 'Freeze in one tap, contactless, your own spending limits.', terms: [['ATM cash', 'Up to $2,000 a day.'], ['Abroad', 'Off until you turn it on.']] },
]

/** The products, shown like packaged goods with everything printed on the front. */
function Shelf() {
  return (
    <section className="shelf" aria-labelledby="shelf-h">
      <Link to="/login" className="shelf__logo" aria-label="Bug Syndicate"><LogoMark size={36} /><span>Bug Syndicate</span></Link>
      <div className="shelf__intro">
        <h2 id="shelf-h">Checking, savings and cards.<br />Every rule stated up front.</h2>
        <p>The money is simulated. Limits, verification codes and failures behave like a real bank, so your tests do too.</p>
      </div>
      <ul className="packs">
        {PACKS.map((p) => (
          <li key={p.id} className={`pack pack--${p.id}`} data-testid={`pack-${p.id}`}>
            <span className="pack__brand"><LogoMark size={18} />Bug Syndicate</span>
            <h3 className="pack__name">{p.name}</h3>
            <p className="pack__line">{p.line}</p>
            <dl className="pack__label">
              <div><dt>Includes</dt><dd>{p.includes}</dd></div>
              {p.terms.map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{v}</dd></div>)}
            </dl>
          </li>
        ))}
      </ul>
    </section>
  );
}

function AuthFrame({ children, onPick }: { children: React.ReactNode; onPick?: (email: string) => void }) {
  return (
    <div className="auth auth--shelf">
      <Shelf />
      <main className="auth__panel" id="main">
        <div className="auth__box">
          <div className="row topbar__brand" style={{ display: 'flex' }}><LogoMark size={32} variant="light" /><strong>Bug Syndicate</strong></div>
          {children}
          {onPick && (
            <section className="picker" aria-labelledby="picker-h" data-testid="login-demo-users">
              <h2 id="picker-h">Or sign in as a test customer</h2>
              <div className="picker__row">
                {TEST_USERS.map((u) => (
                  <button key={u.id} type="button" className="picker__btn" onClick={() => onPick(u.email)} data-testid={`login-use-${u.id}`} aria-label={`Use ${u.name}, ${u.role.toLowerCase()}, ${u.email}`}>
                    <strong>{u.name}</strong><span>{u.role}</span>
                  </button>
                ))}
              </div>
              <p className="small text-2">Password <b className="bob-num">Test@1234</b>, verification code <b className="bob-num">123456</b>. Need failures on purpose? Use the <Link to="/playground" data-testid="login-playground-link">testing playground</Link>. See <Link to="/whats-new" data-testid="login-whats-new-link">what’s new</Link>.</p>
            </section>
          )}
        </div>
      </main>
    </div>
  );
}

/* ---------------------------------------------------------------- Login */
/** After a sign-in, Home finishes setting up the session; the sign-in page also keeps the last email handy. */
export function freshSignIn(email: string) {
  try { sessionStorage.setItem('bs_fresh', '1'); localStorage.setItem('bs_last_email', email); } catch { /* storage blocked */ }
}
export const lastEmail = () => { try { return localStorage.getItem('bs_last_email') || ''; } catch { return ''; } };

export function LoginPage() {
  useDocumentTitle('Sign in');
  const { signIn, notice, setNotice } = useAuth();
  const navigate = useNavigate();
  const loc = useLocation() as { state?: { from?: string; message?: string; email?: string } };
  const [email, setEmail] = useState(loc.state?.email || lastEmail());
  const [password, setPassword] = useState(loc.state?.email ? 'Test@1234' : '');
  const pickUser = (e: string) => { setEmail(e); setPassword('Test@1234'); setErrors({}); setFormError(null); };
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [formError, setFormError] = useState<{ code?: string; message: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [challenge, setChallenge] = useState<PublicChallenge | null>(null);
  const [msg] = useState(loc.state?.message || notice);
  useEffect(() => () => setNotice(null), [setNotice]);
  useEffect(() => {
    const onMsg = (e: MessageEvent) => {
      if (e.origin !== location.origin || e.data?.type !== ID_MESSAGE) return;
      signIn(e.data.token, e.data.user); freshSignIn(e.data.user.email);
      navigate(loc.state?.from || '/', { replace: true });
    };
    window.addEventListener('message', onMsg);
    return () => window.removeEventListener('message', onMsg);
  }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const openId = () => {
    const w = window.open(location.pathname + location.search + '#/id', 'bug-syndicate-id', 'popup,width=480,height=700');
    if (!w) setFormError({ message: 'Your browser blocked the sign-in window. Allow pop-ups for this site and try again.' });
  };

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    const errs: Record<string, string> = {};
    if (!email.trim()) errs.email = 'Enter your email address.';
    if (!password) errs.password = 'Enter your password.';
    setErrors(errs); setFormError(null);
    if (Object.keys(errs).length) return;
    setBusy(true);
    try {
      const r = await api<{ otpRequired: boolean; challenge?: PublicChallenge; token?: string; user?: PublicUser }>('POST', '/auth/login', { email, password });
      if (r.otpRequired && r.challenge) setChallenge(r.challenge);
      else if (r.token && r.user) { signIn(r.token, r.user); freshSignIn(email); navigate(loc.state?.from || '/', { replace: true }); }
    } catch (err) {
      const s = splitError(err);
      if (s.field) setErrors({ [s.field]: s.message }); else setFormError(s);
    } finally { setBusy(false); }
  }

  if (challenge) {
    return (
      <AuthFrame>
        <h1 className="auth__title">Verify it&rsquo;s you</h1>
        <OtpPanel
          challenge={challenge}
          testId="login-otp"
          confirmLabel="Verify and sign in"
          onVerify={async (code) => {
            const r = await api<{ token: string; user: PublicUser }>('POST', '/auth/login/verify', { challengeId: challenge.id, code });
            signIn(r.token, r.user); freshSignIn(email);
            navigate(loc.state?.from || '/', { replace: true });
          }}
          onAbort={(m) => { setChallenge(null); setFormError({ message: m }); }}
          onCancel={() => setChallenge(null)}
        />
      </AuthFrame>
    );
  }

  return (
    <AuthFrame onPick={pickUser}>
      <div>
        <h1 className="auth__title">Sign in</h1>
        <p className="text-2" style={{ marginTop: 4 }}>New here? <Link to="/register" data-testid="login-register-link">Open an account</Link></p>
      </div>
      {msg && <Alert tone="info" testId="login-notice">{msg}</Alert>}
      {formError && <Alert tone="error" title={formError.code === 'ACCOUNT_LOCKED' ? 'Account locked' : undefined} testId="login-error">{formError.message}</Alert>}
      <form className="stack" onSubmit={submit} noValidate data-testid="login-form">
        <TextInput label="Email address" type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} error={errors.email} testId="login-email" required />
        <PasswordInput label="Password" value={password} onChange={(e) => setPassword(e.target.value)} error={errors.password} testId="login-password" required />
        <div className="row-between">
          <span />
          <Link to="/forgot-password" data-testid="login-forgot-link">Forgot password?</Link>
        </div>
        <Button type="submit" size="lg" block loading={busy} testId="login-submit">Sign in</Button>
        <div className="or-rule" aria-hidden="true"><span>or</span></div>
        <Button type="button" variant="secondary" size="lg" block onClick={openId} testId="login-id">Sign in with Bug Syndicate ID</Button>
      </form>
    </AuthFrame>
  );
}

/* ---------------------------------------------------------------- Register */
type Reg = { name: string; dob: string; ssn: string; email: string; phone: string; password: string; confirmPassword: string; acceptTerms: boolean };
const STEP_FIELDS: (keyof Reg)[][] = [['name', 'dob', 'ssn'], ['email', 'phone'], ['password', 'confirmPassword', 'acceptTerms']];

function validateStep(step: number, f: Reg): Record<string, string> {
  const e: Record<string, string> = {};
  if (step === 0) {
    if (!/^[A-Za-z][A-Za-z .'-]{1,59}$/.test(f.name.trim())) e.name = 'Enter your full legal name.';
    if (!f.dob) e.dob = 'Enter your date of birth.';
    else if ((Date.now() - Date.parse(f.dob)) / (365.25 * 86400000) < 18) e.dob = 'You must be 18 or older to open an account.';
    if (!validSsn(f.ssn)) e.ssn = 'Enter a valid Social Security number, like 123-45-6789.';
  }
  if (step === 1) {
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(f.email.trim())) e.email = 'Enter a valid email address, like name@example.com.';
    if (!PHONE_RULE.test(f.phone.replace(/\D/g, ''))) e.phone = 'Enter a 10-digit US mobile number, like (415) 555-0142.';
  }
  if (step === 2) {
    if (!/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$/.test(f.password)) e.password = 'Use at least 8 characters with an uppercase letter, a lowercase letter, a number and a symbol.';
    if (f.confirmPassword !== f.password) e.confirmPassword = 'The passwords don’t match.';
    if (!f.acceptTerms) e.acceptTerms = 'You need to agree to the terms before you continue.';
  }
  return e;
}

export function RegisterPage() {
  useDocumentTitle('Open an account');
  const { signIn } = useAuth();
  const navigate = useNavigate();
  const [step, setStep] = useState(0);
  const [f, setF] = useState<Reg>({ name: '', dob: '', ssn: '', email: '', phone: '', password: '', confirmPassword: '', acceptTerms: false });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [formError, setFormError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [challenge, setChallenge] = useState<PublicChallenge | null>(null);
  const set = (k: keyof Reg) => (e: React.ChangeEvent<HTMLInputElement>) => setF({ ...f, [k]: k === 'acceptTerms' ? e.target.checked : e.target.value });
  const titles = ['About you', 'How to reach you', 'Secure your account', 'Verify your mobile number'];

  async function next(e: React.FormEvent) {
    e.preventDefault();
    setFormError(null);
    const errs = validateStep(step, f);
    setErrors(errs);
    if (Object.keys(errs).length) return;
    if (step === 1) {
      setBusy(true);
      try {
        const r = await api<{ available: boolean }>('POST', '/auth/check-email', { email: f.email });
        if (!r.available) { setErrors({ email: 'An account with this email already exists. Sign in instead.' }); return; }
      } catch (err) { setFormError(splitError(err).message); return; } finally { setBusy(false); }
    }
    if (step < 2) { setStep(step + 1); return; }
    setBusy(true);
    try {
      const r = await api<{ challenge: PublicChallenge }>('POST', '/auth/register', f);
      setChallenge(r.challenge); setStep(3);
    } catch (err) {
      const s = splitError(err);
      if (s.field) {
        const back = STEP_FIELDS.findIndex((fs) => fs.includes(s.field as keyof Reg));
        if (back >= 0) setStep(back);
        setErrors({ [s.field]: s.message });
      } else setFormError(s.message);
    } finally { setBusy(false); }
  }

  return (
    <AuthFrame>
      <div className="stack" style={{ gap: 12 }}>
        <ol className="stepper" aria-label={`Step ${step + 1} of 4`}>{[0, 1, 2, 3].map((i) => <li key={i} data-done={i <= step} />)}</ol>
        <p className="label" data-testid="register-step">Step {step + 1} of 4</p>
        <h1 className="auth__title">{titles[step]}</h1>
      </div>
      {formError && <Alert tone="error" testId="register-error">{formError}</Alert>}
      {step < 3 ? (
        <form className="stack" onSubmit={next} noValidate data-testid={`register-step-${step + 1}`}>
          {step === 0 && <>
            <TextInput label="Full name" autoComplete="name" value={f.name} onChange={set('name')} error={errors.name} testId="register-name" required />
            <TextInput label="Date of birth" type="date" value={f.dob} onChange={set('dob')} error={errors.dob} hint="You must be 18 or older." testId="register-dob" required max={new Date().toISOString().slice(0, 10)} />
            <TextInput label="Social Security number" inputMode="numeric" autoComplete="off" value={f.ssn} onChange={(e) => setF({ ...f, ssn: e.target.value })} error={errors.ssn} hint="9 digits, like 123-45-6789. Use a test number: this bank is simulated." maxLength={11} testId="register-ssn" required />
          </>}
          {step === 1 && <>
            <TextInput label="Email address" type="email" autoComplete="email" value={f.email} onChange={set('email')} error={errors.email} testId="register-email" required />
            <TextInput label="Mobile number" type="tel" inputMode="numeric" autoComplete="tel-national" value={f.phone} onChange={set('phone')} error={errors.phone} hint="We&rsquo;ll send a code to this number." maxLength={14} testId="register-phone" required />
          </>}
          {step === 2 && <>
            <PasswordInput label="Create a password" value={f.password} onChange={set('password')} error={errors.password} showStrength testId="register-password" required />
            <PasswordInput label="Confirm password" value={f.confirmPassword} onChange={set('confirmPassword')} error={errors.confirmPassword} autoComplete="new-password" testId="register-confirm-password" required />
            <Checkbox label="I agree to the terms and conditions and the privacy policy." checked={f.acceptTerms} onChange={set('acceptTerms')} error={errors.acceptTerms} testId="register-terms" />
          </>}
          <div className="row" style={{ justifyContent: 'space-between' }}>
            {step > 0 ? <Button variant="secondary" onClick={() => { setStep(step - 1); setErrors({}); }} testId="register-back">Back</Button> : <Link to="/login" data-testid="register-login-link">I already have an account</Link>}
            <Button type="submit" loading={busy} testId="register-continue">{step === 2 ? 'Create account' : 'Continue'}</Button>
          </div>
        </form>
      ) : challenge && (
        <OtpPanel
          challenge={challenge}
          testId="register-otp"
          confirmLabel="Verify and open account"
          onVerify={async (code) => {
            const r = await api<{ token: string; user: PublicUser }>('POST', '/auth/register/verify', { challengeId: challenge.id, code });
            signIn(r.token, r.user);
            navigate('/', { replace: true, state: { welcome: true } });
          }}
          onAbort={(m) => { setChallenge(null); setStep(2); setFormError(m); }}
          onCancel={() => { setChallenge(null); setStep(2); }}
        />
      )}
    </AuthFrame>
  );
}

/* ---------------------------------------------------------------- Forgot password */
export function ForgotPasswordPage() {
  useDocumentTitle('Reset your password');
  const navigate = useNavigate();
  const [stage, setStage] = useState<'email' | 'otp' | 'password'>('email');
  const [email, setEmail] = useState('');
  const [pw, setPw] = useState('');
  const [pw2, setPw2] = useState('');
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [formError, setFormError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [challenge, setChallenge] = useState<PublicChallenge | null>(null);
  const [resetToken, setResetToken] = useState('');

  async function sendCode(e: React.FormEvent) {
    e.preventDefault(); setFormError(null);
    if (!email.trim()) { setErrors({ email: 'Enter your email address.' }); return; }
    setBusy(true);
    try {
      const r = await api<{ challenge: PublicChallenge }>('POST', '/auth/forgot', { email });
      setChallenge(r.challenge); setStage('otp'); setErrors({});
    } catch (err) { const s = splitError(err); if (s.field) setErrors({ [s.field]: s.message }); else setFormError(s.message); }
    finally { setBusy(false); }
  }
  async function save(e: React.FormEvent) {
    e.preventDefault(); setFormError(null);
    const errs: Record<string, string> = {};
    if (!/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$/.test(pw)) errs.password = 'Use at least 8 characters with an uppercase letter, a lowercase letter, a number and a symbol.';
    if (pw2 !== pw) errs.confirm = 'The passwords don’t match.';
    setErrors(errs);
    if (Object.keys(errs).length) return;
    setBusy(true);
    try {
      await api('POST', '/auth/reset', { resetToken, password: pw });
      navigate('/login', { replace: true, state: { message: 'Your password has been reset. Sign in with your new password.' } });
    } catch (err) {
      const s = splitError(err);
      if (s.code === 'CHALLENGE_GONE') { setStage('email'); setFormError(s.message); }
      else if (s.field) setErrors({ [s.field]: s.message }); else setFormError(s.message);
    } finally { setBusy(false); }
  }

  return (
    <AuthFrame>
      <div>
        <h1 className="auth__title">{stage === 'password' ? 'Choose a new password' : 'Reset your password'}</h1>
        {stage === 'email' && <p className="text-2" style={{ marginTop: 4 }}>Enter the email you use for Bug Syndicate. We&rsquo;ll send a code to your registered mobile number.</p>}
      </div>
      {formError && <Alert tone="error" testId="forgot-error">{formError}</Alert>}
      {stage === 'email' && (
        <form className="stack" onSubmit={sendCode} noValidate data-testid="forgot-form">
          <TextInput label="Email address" type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} error={errors.email} testId="forgot-email" required />
          <Button type="submit" size="lg" block loading={busy} testId="forgot-submit">Send code</Button>
          <Link to="/login" data-testid="forgot-back">Back to sign in</Link>
        </form>
      )}
      {stage === 'otp' && challenge && (
        <OtpPanel
          challenge={challenge}
          testId="forgot-otp"
          confirmLabel="Verify code"
          onVerify={async (code) => {
            const r = await api<{ resetToken: string }>('POST', '/auth/forgot/verify', { challengeId: challenge.id, code });
            setResetToken(r.resetToken); setStage('password');
          }}
          onAbort={(m) => { setStage('email'); setFormError(m); }}
          onCancel={() => setStage('email')}
        />
      )}
      {stage === 'password' && (
        <form className="stack" onSubmit={save} noValidate data-testid="reset-form">
          <PasswordInput label="New password" value={pw} onChange={(e) => setPw(e.target.value)} error={errors.password} showStrength testId="reset-password" required />
          <PasswordInput label="Confirm new password" value={pw2} onChange={(e) => setPw2(e.target.value)} error={errors.confirm} autoComplete="new-password" testId="reset-confirm-password" required />
          <Button type="submit" size="lg" block loading={busy} testId="reset-submit">Save new password</Button>
        </form>
      )}
    </AuthFrame>
  );
}

