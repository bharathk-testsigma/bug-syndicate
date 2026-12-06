// OTP step used everywhere a challenge is confirmed: inline (sign-in, registration) or in a modal.
import { useEffect, useState } from 'react';
import { api, ApiError } from '../api/client';
import type { PublicChallenge } from '../backend/types';
import { Alert, Button, LinkButton, Modal, OtpInput } from './ui';

function useCountdown(until: number) {
  const [now, setNow] = useState(Date.now());
  useEffect(() => { const t = setInterval(() => setNow(Date.now()), 1000); return () => clearInterval(t); }, []);
  return Math.max(0, Math.ceil((until - now) / 1000));
}

interface OtpProps {
  challenge: PublicChallenge;
  /** Called with the code; should call the confirm endpoint and throw ApiError on failure. */
  onVerify: (code: string) => Promise<void>;
  /** Called when the challenge can't continue (too many wrong codes, expired request). */
  onAbort: (message: string) => void;
  onCancel?: () => void;
  confirmLabel?: string;
  testId?: string;
  autoFocus?: boolean;
  /** Wait for the confirm button (no auto-submit) and keep it live while the request runs. */
  quick?: boolean;
  /** One digit at a time, at typing speed. */
  paced?: boolean;
}

export function OtpPanel({ challenge: initial, onVerify, onAbort, onCancel, confirmLabel = 'Verify', testId = 'otp', autoFocus = true, quick = false, paced = false }: OtpProps) {
  const [challenge, setChallenge] = useState(initial);
  const [code, setCode] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [info, setInfo] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [resendAt, setResendAt] = useState(Date.now() + 30_000);
  const expiresIn = useCountdown(challenge.expiresAt);
  const resendIn = useCountdown(resendAt);

  async function submit(value = code) {
    if (value.length !== 6) { setError('Enter the 6-digit code.'); return; }
    setBusy(true); setError(null); setInfo(null);
    try {
      await onVerify(value);
    } catch (e) {
      const err = e instanceof ApiError ? e : new ApiError('UNKNOWN', 'Something went wrong. Please try again.', 0);
      if (err.code === 'OTP_LOCKED' || err.code === 'CHALLENGE_GONE') { onAbort(err.message); return; }
      if (err.code === 'OTP_INVALID' || err.code === 'OTP_EXPIRED' || err.code === 'OTP_FORMAT') {
        setError(err.message); setCode('');
        if (err.data?.attemptsLeft !== undefined) setChallenge((c) => ({ ...c, attemptsLeft: err.data.attemptsLeft }));
      } else if (err.code === 'NETWORK' || err.code === 'SERVER_ERROR' || err.status === 0 || err.status >= 500 || err.code === 'UNKNOWN') {
        setError(err.message);
      } else {
        throw err;
      }
    } finally {
      setBusy(false);
    }
  }

  async function resend() {
    setError(null); setInfo(null);
    try {
      const r = await api<{ challenge: PublicChallenge }>('POST', '/otp/resend', { challengeId: challenge.id });
      setChallenge(r.challenge); setCode(''); setResendAt(Date.now() + 30_000);
      setInfo(`We sent a new code to ${r.challenge.sentTo}.`);
    } catch (e) {
      const err = e as ApiError;
      if (err.code === 'CHALLENGE_GONE') onAbort(err.message); else setError(err.message);
    }
  }

  const mm = Math.floor(expiresIn / 60), ss = String(expiresIn % 60).padStart(2, '0');
  return (
    <form className="stack" onSubmit={(e) => { e.preventDefault(); submit(); }} data-testid={testId + '-panel'} noValidate>
      <p>We sent a 6-digit code to <strong data-testid={testId + '-sent-to'}>{challenge.sentTo}</strong>.</p>
      <div className="demo-creds" data-testid={testId + '-demo-hint'}>
        Demo codes: <code>123456</code> works, <code>000000</code> is always expired, any other code is wrong.
      </div>
      <OtpInput value={code} onChange={(v) => { setCode(v); setError(null); }} onComplete={(v) => { if (!quick) submit(v); }} error={!!error} disabled={busy} testId={testId} autoFocus={autoFocus} paced={paced} />
      {error && <Alert tone="error" testId={testId + '-error'}>{error}</Alert>}
      {info && <Alert tone="info" testId={testId + '-info'}>{info}</Alert>}
      <div className="row-between small text-2">
        <span data-testid={testId + '-timer'} aria-live="off">{expiresIn > 0 ? <>Code expires in <span className="bob-num">{mm}:{ss}</span></> : 'This code has expired.'}</span>
        {challenge.resendsLeft > 0 ? (
          resendIn > 0 && expiresIn > 0 ? <span>Resend code in <span className="bob-num">{resendIn}s</span></span> : <LinkButton onClick={resend} testId={testId + '-resend'}>Send a new code</LinkButton>
        ) : <span>No more resends</span>}
      </div>
      <div className="row" style={{ justifyContent: 'flex-end' }}>
        {onCancel && <Button variant="secondary" onClick={onCancel} testId={testId + '-cancel'}>Cancel</Button>}
        <Button type="submit" loading={busy && !quick} testId={testId + '-submit'}>{confirmLabel}</Button>
      </div>
    </form>
  );
}

export function OtpModal({ open, title = 'Enter the code we sent you', ...props }: OtpProps & { open: boolean; title?: string }) {
  if (!open) return null;
  return (
    <Modal open={open} title={title} onClose={props.onCancel || (() => {})} testId={(props.testId || 'otp') + '-modal'}>
      <OtpPanel {...props} />
    </Modal>
  );
}
