// Pages that run inside another window: the biller directory (shown in an iframe)
// and Bug Syndicate ID sign-in (opened as a popup from the sign-in page).
import { useEffect, useMemo, useState } from 'react';
import { useLocation } from 'react-router-dom';
import { Search } from 'lucide-react';
import { api, setToken } from '../api/client';
import { splitError, useLoad } from '../app/hooks';
import type { Biller, PublicChallenge, PublicUser } from '../backend/types';
import { LogoMark, Wordmark } from '../components/Logo';
import { OtpPanel } from '../components/Otp';
import { Alert, Button, TextInput } from '../components/ui';

export const ID_MESSAGE = 'bug-syndicate-id';
export const BILLER_MESSAGE = 'bug-syndicate-biller';

/** Biller directory, served from its own page and embedded in the Add biller drawer. */
export function BillerDirectoryPage() {
  const loc = useLocation();
  const category = new URLSearchParams(loc.search).get('category') || '';
  const catalog = useLoad(() => api<{ billers: Biller[] }>('GET', '/billers/catalog'));
  const [q, setQ] = useState('');
  const [picked, setPicked] = useState('');
  useEffect(() => { document.documentElement.classList.add('embedded'); return () => document.documentElement.classList.remove('embedded'); }, []);
  const rows = useMemo(() => (catalog.data?.billers || [])
    .filter((b) => !category || b.category === category)
    .filter((b) => b.name.toLowerCase().includes(q.trim().toLowerCase())), [catalog.data, category, q]);
  const choose = (b: Biller) => { setPicked(b.id); window.parent.postMessage({ type: BILLER_MESSAGE, billerId: b.id, name: b.name }, location.origin); };
  return (
    <div className="bdir" data-testid="biller-directory">
      <TextInput label="Search billers" icon={Search} value={q} onChange={(e) => setQ(e.target.value)} placeholder="Company name" testId="biller-search" autoComplete="off" />
      {catalog.loading && !catalog.data ? <p className="small text-2">Loading billers…</p>
        : rows.length === 0 ? <p className="small text-2" data-testid="biller-search-empty">No billers match “{q}”.</p>
        : <ul className="bdir__list" role="listbox" aria-label="Billers">
            {rows.map((b) => (
              <li key={b.id} role="option" aria-selected={picked === b.id}>
                <button type="button" className={'bdir__opt' + (picked === b.id ? ' is-picked' : '')} onClick={() => choose(b)} data-testid={`biller-option-${b.id}`}>{b.name}</button>
              </li>
            ))}
          </ul>}
    </div>
  );
}

/** Bug Syndicate ID: sign in inside a popup, then hand the session back to the window that opened it. */
export function IdSignInPage() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [challenge, setChallenge] = useState<PublicChallenge | null>(null);
  useEffect(() => { document.title = 'Bug Syndicate ID'; }, []);

  function finish(token: string, user: PublicUser) {
    if (window.opener && !window.opener.closed) {
      window.opener.postMessage({ type: ID_MESSAGE, token, user }, location.origin);
      window.close();
    } else {
      setToken(token);
      location.hash = '#/';
      location.reload();
    }
  }
  async function submit(e: React.FormEvent) {
    e.preventDefault(); setBusy(true); setError(null);
    try {
      const r = await api<{ otpRequired: boolean; challenge?: PublicChallenge; token?: string; user?: PublicUser }>('POST', '/auth/login', { email, password });
      if (r.otpRequired && r.challenge) setChallenge(r.challenge);
      else if (r.token && r.user) finish(r.token, r.user);
    } catch (err) { setError(splitError(err).message); } finally { setBusy(false); }
  }
  return (
    <div className="idp" data-testid="id-page">
      <div className="idp__box">
        <div className="row" style={{ gap: 10, marginBottom: 20 }}><LogoMark size={28} variant="light" /><Wordmark size={16} variant="light" /><span className="text-2">ID</span></div>
        {!challenge ? (
          <form className="stack" onSubmit={submit} noValidate data-testid="id-form">
            <h1 className="idp__title">Sign in with your Bug Syndicate ID</h1>
            {error && <Alert tone="error" testId="id-error">{error}</Alert>}
            <TextInput label="Email" type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} testId="id-email" required />
            <TextInput label="Password" type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} testId="id-password" required />
            <Button type="submit" loading={busy} testId="id-submit">Continue</Button>
          </form>
        ) : (
          <OtpPanel challenge={challenge} testId="id-otp" confirmLabel="Sign in"
            onVerify={async (code) => { const r = await api<{ token: string; user: PublicUser }>('POST', '/auth/login/verify', { challengeId: challenge.id, code }); finish(r.token, r.user); }}
            onAbort={(m) => { setChallenge(null); setError(m); }} onCancel={() => setChallenge(null)} />
        )}
      </div>
    </div>
  );
}
