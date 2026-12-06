// Testing playground: a separate control surface for scenarios. Never linked from the bank's own navigation.
import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { FlaskConical, LogIn, RefreshCw, RotateCcw } from 'lucide-react';
import { api, setToken, transportMode } from '../api/client';
import { useAuth } from '../app/auth';
import { fmtTime, splitError, useDocumentTitle, useLoad } from '../app/hooks';
import type { LogEntry, PlaygroundConfig, PublicUser } from '../backend/types';
import { usd } from '../backend/money';
import { Alert, Button, Card, Modal, Select, StatusBadge, Switch, TextInput, useToast } from '../components/ui';

type State = { config: PlaygroundConfig; users: { id: string; email: string; name: string; locked: boolean; perTxnLimit: number; dailyLimit: number }[]; accounts: { id: string; userId: string; name: string; number: string; balance: number }[]; sessions: { userId: string; lastActive: number }[]; log: LogEntry[] };
const OUTCOMES = [{ value: 'auto', label: 'Automatic (magic amounts)' }, { value: 'success', label: 'Always succeed' }, { value: 'failed', label: 'Always fail' }, { value: 'pending', label: 'Always pending (settles in 60s)' }, { value: 'reversed', label: 'Succeed, then reverse in 60s' }];
const ROLES: Record<string, string> = { u_avery: 'Everyday customer', u_nina: 'Brand new, empty', u_leo: 'Locked account', u_paige: '500+ transactions', u_owen: 'Low balance, failures' };

export function PlaygroundPage() {
  useDocumentTitle('Testing playground');
  const toast = useToast();
  const navigate = useNavigate();
  const { signIn, refresh, user } = useAuth();
  const { data, reload, setData } = useLoad(() => api<State>('GET', '/playground/state'));
  const [bal, setBal] = useState({ accountId: '', amount: '' });
  const [lim, setLim] = useState({ userId: 'u_avery', perTxnLimit: '5000', dailyLimit: '10000' });
  const [resetOpen, setResetOpen] = useState(false);
  const [busy, setBusy] = useState<string | null>(null);

  useEffect(() => {
    document.body.classList.add('pg-dark');
    return () => { document.body.classList.remove('pg-dark'); };
  }, []);
  useEffect(() => { const t = setInterval(() => reload(true), 4000); return () => clearInterval(t); }, [reload]);

  async function run(label: string, fn: () => Promise<unknown>, ok?: string) {
    setBusy(label);
    try { await fn(); if (ok) toast({ tone: 'success', title: ok }); await reload(true); }
    catch (e) { toast({ tone: 'error', title: 'Didn’t work', message: splitError(e).message }); }
    finally { setBusy(null); }
  }
  const setConfig = (patch: Partial<PlaygroundConfig>) => run('cfg', async () => { const r = await api<{ config: PlaygroundConfig }>('PUT', '/playground/config', patch); if (data) setData({ ...data, config: r.config }); }, 'Saved');
  const loginAs = (userId: string) => run('login-' + userId, async () => {
    const r = await api<{ token: string; user: PublicUser }>('POST', '/playground/login-as', { userId });
    setToken(r.token); signIn(r.token, r.user); navigate('/');
  });

  const cfg = data?.config;
  return (
    <div style={{ minHeight: '100vh', background: 'var(--bg)' }} data-testid="playground">
      <header className="pg-head" style={{ borderColor: 'var(--border)' }}>
        <div className="row"><FlaskConical size={22} strokeWidth={1.75} aria-hidden /><h1 style={{ font: '700 22px/30px var(--font-sans)' }}>Testing playground</h1>
          <span className="bob-badge tone-info" data-testid="pg-transport">API: {transportMode() === 'remote' ? 'remote server (Postgres)' : transportMode() === 'sw' ? 'service worker (real HTTP)' : 'in-page'}</span></div>
        <div className="row">
          {user && <span className="small text-2" data-testid="pg-current-user">Signed in as {user.email}</span>}
          <Link to="/whats-new" className="bob-btn bob-btn--secondary" data-testid="pg-whats-new">What’s new</Link>
          <Link to={user ? '/' : '/login'} className="bob-btn bob-btn--secondary" data-testid="pg-back">Back to the bank</Link>
        </div>
      </header>
      <main id="main" className="content stack-lg" style={{ maxWidth: 1280 }}>
        <Alert tone="info" title="For testers only">Changes here affect the simulated bank in this browser only. Reset at any time to restore the original seed data.</Alert>

        <div className="grid-12">
          <Card className="span-7" title="Test users" subtitle="Password Test@1234 for everyone. Sign in skips the OTP step." testId="pg-users">
            <table className="bob-table">
              <thead><tr><th>User</th><th>Profile</th><th>Status</th><th /></tr></thead>
              <tbody>
                {data?.users.map((u) => (
                  <tr key={u.id} data-testid={`pg-user-${u.id}`}>
                    <td><strong>{u.name}</strong><div className="small text-2">{u.email}</div></td>
                    <td className="small">{ROLES[u.id] || 'Registered in this browser'}</td>
                    <td><StatusBadge status={u.locked ? 'locked' : 'active'} /></td>
                    <td><div className="row" style={{ gap: 6, flexWrap: 'nowrap' }}>
                      <Button size="sm" icon={LogIn} loading={busy === 'login-' + u.id} onClick={() => loginAs(u.id)} testId={`pg-login-${u.id}`}>Sign in</Button>
                      <Button size="sm" variant="secondary" onClick={() => run('lock', () => api('POST', '/playground/lock', { userId: u.id, locked: !u.locked }), u.locked ? 'Unlocked' : 'Locked for 15 minutes')} testId={`pg-lock-${u.id}`}>{u.locked ? 'Unlock' : 'Lock'}</Button>
                    </div></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </Card>
          <div className="span-5 stack-lg">
            <Card title="Data" testId="pg-data">
              <div className="stack">
                <p className="text-2">Restore every user, balance and transaction to the original seed. Signs everyone out.</p>
                <Button variant="danger" icon={RotateCcw} onClick={() => setResetOpen(true)} testId="pg-reset">Reset all data</Button>
                <p className="small text-2">Tip: open <span className="code-chip">#/playground?reset=1</span> to reset from a test script.</p>
              </div>
            </Card>
            <Card title="Scenarios" subtitle="One click sets several switches at once." testId="pg-scenarios">
              <div className="row">
                {[['healthy', 'Everything healthy'], ['everything-failing', 'Everything failing'], ['slow-network', 'Slow network (3s)'], ['all-pending', 'All transfers pending']].map(([id, label]) => (
                  <Button key={id} size="sm" variant="secondary" onClick={() => run('scn', () => api('POST', '/playground/scenario', { name: id }), `Scenario: ${label}`)} testId={`pg-scenario-${id}`}>{label}</Button>
                ))}
              </div>
            </Card>
          </div>
        </div>

        {cfg && (
          <div className="grid-12">
            <Card className="span-4" title="Outcomes" testId="pg-outcomes">
              <div className="stack">
                <Select label="Transfers" value={cfg.transferOutcome} onChange={(e) => setConfig({ transferOutcome: e.target.value as any })} options={OUTCOMES} testId="pg-transfer-outcome" />
                <Select label="Bill payments" value={cfg.billOutcome} onChange={(e) => setConfig({ billOutcome: e.target.value as any })} options={OUTCOMES.filter((o) => o.value === 'auto' || o.value === 'success' || o.value === 'failed')} testId="pg-bill-outcome" />
              </div>
            </Card>
            <Card className="span-4" title="Network" testId="pg-network">
              <div className="stack">
                <Select label="Extra delay on every call" value={String(cfg.latencyMs)} onChange={(e) => setConfig({ latencyMs: Number(e.target.value) })} testId="pg-latency"
                  options={[0, 500, 1500, 3000, 8000].map((v) => ({ value: String(v), label: v ? `${v / 1000} s` : 'None' }))} />
                <div className="row" style={{ alignItems: 'flex-end' }}>
                  <div className="grow"><Select label="Fail the next calls" value={String(cfg.failNextCalls)} onChange={(e) => setConfig({ failNextCalls: Number(e.target.value) })} testId="pg-fail-next"
                    options={[0, 1, 2, 3, 5].map((v) => ({ value: String(v), label: v ? `Next ${v}` : 'None' }))} /></div>
                </div>
                <Switch label="Fail every call" description="Simulates being offline." checked={cfg.failAllCalls} onChange={(v) => setConfig({ failAllCalls: v })} testId="pg-fail-all" />
              </div>
            </Card>
            <Card className="span-4" title="Session" testId="pg-session">
              <div className="stack">
                <Select label="Sign out after inactivity" value={String(cfg.idleMinutes)} onChange={(e) => setConfig({ idleMinutes: Number(e.target.value) })} testId="pg-idle"
                  options={[1, 2, 5, 10, 30, 60].map((v) => ({ value: String(v), label: `${v} minute${v > 1 ? 's' : ''}` }))} />
                <Button variant="secondary" onClick={() => run('exp', () => api('POST', '/playground/expire-session'), 'All sessions expired. The next action in the bank will ask to sign in again.')} testId="pg-expire-session">Expire all sessions now</Button>
              </div>
            </Card>
          </div>
        )}

        <div className="grid-12">
          <Card className="span-6" title="Set a balance" subtitle="Records the difference as a Deposit or Adjustment, so history and totals still add up." testId="pg-balance">
            <form className="stack" onSubmit={(e) => { e.preventDefault(); run('bal', () => api('POST', '/playground/balance', bal), 'Balance updated'); }}>
              <Select label="Account" placeholder="Choose an account" value={bal.accountId} onChange={(e) => setBal({ ...bal, accountId: e.target.value })} testId="pg-balance-account"
                options={(data?.accounts || []).map((a) => ({ value: a.id, label: `${data?.users.find((u) => u.id === a.userId)?.name}, ${a.name} ${a.number}, ${usd(a.balance)}` }))} />
              <TextInput label="New balance ($)" inputMode="decimal" value={bal.amount} onChange={(e) => setBal({ ...bal, amount: e.target.value })} testId="pg-balance-amount" />
              <div><Button type="submit" disabled={!bal.accountId || !bal.amount} loading={busy === 'bal'} testId="pg-balance-save">Set balance</Button></div>
            </form>
          </Card>
          <Card className="span-6" title="Transfer limits" testId="pg-limits">
            <form className="stack" onSubmit={(e) => { e.preventDefault(); run('lim', () => api('POST', '/playground/limits', lim), 'Limits updated'); }}>
              <Select label="User" value={lim.userId} onChange={(e) => { const u = data?.users.find((x) => x.id === e.target.value); setLim({ userId: e.target.value, perTxnLimit: String((u?.perTxnLimit || 0) / 100), dailyLimit: String((u?.dailyLimit || 0) / 100) }); }} testId="pg-limits-user"
                options={(data?.users || []).map((u) => ({ value: u.id, label: `${u.name}: ${usd(u.perTxnLimit)} per transfer, ${usd(u.dailyLimit)} a day` }))} />
              <div className="form-grid">
                <TextInput label="Per transfer ($)" inputMode="decimal" value={lim.perTxnLimit} onChange={(e) => setLim({ ...lim, perTxnLimit: e.target.value })} testId="pg-limits-per" />
                <TextInput label="Per day ($)" inputMode="decimal" value={lim.dailyLimit} onChange={(e) => setLim({ ...lim, dailyLimit: e.target.value })} testId="pg-limits-daily" />
              </div>
              <div><Button type="submit" loading={busy === 'lim'} testId="pg-limits-save">Save limits</Button></div>
            </form>
          </Card>
        </div>

        <div className="grid-12">
          <Card className="span-7" title="API log" subtitle="The last 100 calls to the simulated backend." action={<div className="row"><Button size="sm" variant="ghost" icon={RefreshCw} onClick={() => reload(true)} testId="pg-log-refresh">Refresh</Button><Button size="sm" variant="secondary" onClick={() => run('log', () => api('DELETE', '/playground/log'))} testId="pg-log-clear">Clear</Button></div>} testId="pg-log">
            <div style={{ maxHeight: 360, overflow: 'auto' }}>
              <table className="bob-table" data-testid="pg-log-table">
                <thead><tr><th>Time</th><th>Call</th><th className="is-num">Status</th></tr></thead>
                <tbody>
                  {(data?.log || []).length === 0 && <tr><td colSpan={3} className="text-2">No calls yet.</td></tr>}
                  {(data?.log || []).map((l, i) => (
                    <tr key={i}><td className="bob-num small">{fmtTime(l.at)}</td><td><span className="code-chip">{l.method}</span> {l.path}{l.code && <span className="small text-2"> ({l.code})</span>}</td>
                      <td className="is-num"><span className={l.status === 0 || l.status >= 400 ? 'text-error' : 'text-success'} style={{ fontWeight: 600 }}>{l.status || 'NET'}</span></td></tr>
                  ))}
                </tbody>
              </table>
            </div>
          </Card>
          <Card className="span-5" title="Magic values" subtitle="Stable forever. Safe to hard-code in tests." testId="pg-magic">
            <table className="bob-table">
              <tbody>
                {[['OTP 123456', 'Always correct'], ['OTP 000000', 'Always expired'], ['Any other OTP', 'Wrong; 3 strikes cancels'], ['Amount $13', 'Transfer or bill fails after OTP'], ['Amount $777', 'Transfer pending, completes in 60s'], ['Amount $666', 'Transfer succeeds, reverses in 60s'],
                  ['Same payee + amount < 2 min', 'Duplicate warning'], ['Account 00000000', 'Recipient not found'], ['Biller number ends 00', 'Biller not responding'], ['Biller number ends 11', 'No bill due'], ['Search “zzz”', 'No results'], ['3 wrong passwords', 'Locked for 15 minutes']].map(([k, v]) => (
                  <tr key={k}><td><span className="code-chip">{k}</span></td><td>{v}</td></tr>
                ))}
              </tbody>
            </table>
          </Card>
        </div>
      </main>
      <Modal open={resetOpen} destructive title="Reset all data?" onClose={() => setResetOpen(false)} testId="pg-reset-modal"
        footer={<><Button variant="secondary" onClick={() => setResetOpen(false)} testId="pg-reset-cancel">Cancel</Button><Button variant="danger" loading={busy === 'reset'} onClick={() => run('reset', async () => { await api('POST', '/playground/reset'); setToken(null); await refresh(); setResetOpen(false); }, 'All data reset to the seed')} testId="pg-reset-confirm">Reset everything</Button></>}>
        Every balance, transaction, recipient and setting goes back to the original seed data. Users registered in this browser are removed and everyone is signed out.
      </Modal>
    </div>
  );
}
