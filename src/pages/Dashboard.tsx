import { useEffect, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../app/auth';
import { useDocumentTitle, useLoad } from '../app/hooks';
import type { Account, PublicCard, Txn } from '../backend/types';
import { usd, maskAccount } from '../backend/money';
import { BalanceLine, Figure, SpendList } from '../components/Visuals';
import { Alert, Button, Skeleton, StatusBadge } from '../components/ui';
import { TxnRow } from './shared';

type Dash = {
  accounts: (Account & { monthIn: number; monthOut: number })[]; recent: Txn[]; upcoming: any[]; cards: PublicCard[]; total: number;
  trend: { date: string; balance: number }[]; spend: { category: string; amount: number }[]; moneyIn: number; moneyOut: number;
};

const dayKey = (ms: number) => { const d = new Date(ms); return `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`; };
function dayLabel(ms: number) {
  const now = new Date();
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  if (ms >= start) return 'Today';
  if (ms >= start - 86400000) return 'Yesterday';
  return new Date(ms).toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' });
}
function byDay(txns: Txn[]) {
  const groups: { key: string; label: string; net: number; items: Txn[] }[] = [];
  for (const t of txns) {
    const k = dayKey(t.createdAt);
    let g = groups[groups.length - 1];
    if (!g || g.key !== k) { g = { key: k, label: dayLabel(t.createdAt), net: 0, items: [] }; groups.push(g); }
    g.items.push(t);
    if (t.status === 'success' || t.status === 'pending') g.net += t.direction === 'credit' ? t.amount : -t.amount;
  }
  return groups;
}

// Home figures are kept for a couple of minutes so the page opens instantly.
const HOME_TTL = 120_000;
async function cachedDashboard(userId: string): Promise<Dash> {
  const key = 'bs_home_' + userId;
  try {
    const hit = JSON.parse(sessionStorage.getItem(key) || 'null');
    if (hit && Date.now() - hit.at < HOME_TTL) return hit.data as Dash;
  } catch { /* storage blocked */ }
  const data = await api<Dash>('GET', '/dashboard');
  try { sessionStorage.setItem(key, JSON.stringify({ at: Date.now(), data })); } catch { /* storage blocked */ }
  return data;
}

export function DashboardPage() {
  const [gen, setGen] = useState(0);
  useEffect(() => {
    let fresh = false;
    try { fresh = sessionStorage.getItem('bs_fresh') === '1'; sessionStorage.removeItem('bs_fresh'); } catch { /* storage blocked */ }
    if (!fresh) return;
    const t = setTimeout(() => setGen((g) => g + 1), 700); // session settings arrive just after sign-in
    return () => clearTimeout(t);
  }, []);
  useDocumentTitle('Home');
  const { user } = useAuth();
  const navigate = useNavigate();
  const loc = useLocation() as { state?: { welcome?: boolean } };
  const { data, error, loading, reload } = useLoad(() => cachedDashboard(user?.id || ''));
  const first = user?.name.split(' ')[0];
  const n = data?.accounts.length || 0;

  return (
    <div className="home" key={gen}>
      {loc.state?.welcome && <Alert tone="success" title="Your account is open" testId="welcome-alert">Welcome to Bug Syndicate, {first}. Your checking account and debit card are ready.</Alert>}
      {error && <Alert tone="error" title="We couldn’t load your accounts" actions={[{ label: 'Try again', onClick: () => reload(), testId: 'dashboard-retry' }]} testId="dashboard-error">{error.message}</Alert>}

      <section className="home-head" aria-labelledby="total-label" data-testid="dashboard-hero">
        <div>
          <h1 id="total-label" className="home-head__label">Total balance</h1>
          {!data ? (loading ? <Skeleton variant="rect" height="72px" /> : <p className="home-head__na" data-testid="dashboard-total-unavailable">Balance unavailable</p>)
            : <Figure cents={data.total} size="xl" testId="dashboard-total" />}
          {data && <p className="home-head__flows" data-testid="dashboard-flows">
            Last 30 days, {n} account{n === 1 ? '' : 's'} <span className="credit bob-num">+{usd(data.moneyIn)} in</span> <span className="bob-num">{'−'}{usd(data.moneyOut)} out</span>
          </p>}
        </div>
        <nav className="home-actions" aria-label="Quick actions">
          <Link to="/transfer" className="act act--primary" data-testid="quick-send">Send money</Link>
          <Link to="/bills" className="act" data-testid="quick-pay-bill">Pay a bill</Link>
          <Link to="/recipients?add=1" className="act" data-testid="quick-add-recipient">Add a recipient</Link>
          <Link to="/cards" className="act" data-testid="quick-cards">Cards</Link>
        </nav>
      </section>

      {(data || loading) && <>
      {data && data.trend.length > 1 && <BalanceLine points={data.trend} />}

      <section className="sheet" aria-labelledby="accounts-h">
        <header className="sheet__head"><h2 id="accounts-h">Accounts</h2><Link to="/accounts" data-testid="dashboard-all-accounts">View all</Link></header>
        {loading && !data ? <div className="sheet__pad"><Skeleton variant="row" count={2} /></div> : (
          <table className="stmt">
            <thead><tr><th scope="col">Account</th><th scope="col" className="num">In this month</th><th scope="col" className="num">Out this month</th><th scope="col" className="num">Balance</th></tr></thead>
            <tbody>
              {data?.accounts.map((a) => (
                <tr key={a.id} className="is-clickable" onClick={() => navigate(`/accounts/${a.id}`)}>
                  <th scope="row">
                    <Link to={`/accounts/${a.id}`} data-testid={`account-tile-${a.type}`} onClick={(e) => e.stopPropagation()}>{a.name}</Link>
                    <span className="stmt__sub bob-num">{maskAccount(a.number)}</span>
                    {a.status !== 'active' && <> <StatusBadge status={a.status} /></>}
                  </th>
                  <td className="num credit bob-num">{a.monthIn ? '+' + usd(a.monthIn) : <span className="text-2">{'\u2014'}</span>}</td>
                  <td className="num bob-num">{a.monthOut ? '\u2212' + usd(a.monthOut) : <span className="text-2">{'\u2014'}</span>}</td>
                  <td className="num"><Figure cents={a.balance} size="md" testId={`account-balance-${a.type}`} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </section>

      <div className="sheet sheet--split">
        <section className="ledger" aria-labelledby="recent-h" data-testid="recent-transactions">
          <header className="sheet__head"><h2 id="recent-h">Recent transactions</h2><Link to="/transactions" data-testid="dashboard-all-transactions">See all</Link></header>
          {loading && !data ? <div className="sheet__pad"><Skeleton variant="row" count={4} /></div>
            : data && data.recent.length === 0 ? (
              <div className="quiet-empty" data-testid="recent-empty">
                <h3>No transactions yet</h3>
                <p className="text-2">Money you send and receive will show up here, grouped by day.</p>
                <Button onClick={() => navigate('/transfer')} testId="empty-send-money">Send money</Button>
              </div>
            ) : byDay(data?.recent || []).map((g) => (
              <div key={g.key} className="ledger__day">
                <div className="ledger__date"><span>{g.label}</span><span className="bob-num">{g.net >= 0 ? '+' : '−'}{usd(Math.abs(g.net))}</span></div>
                {g.items.map((t) => <TxnRow key={t.id} t={t} timeOnly onClick={() => navigate(`/transactions?open=${t.id}`)} />)}
              </div>
            ))}
        </section>

        <aside className="side">
          <section aria-labelledby="spend-h" data-testid="dashboard-spending">
            <header className="side__head"><h2 id="spend-h">Where it went</h2><span className="bob-num" data-testid="spend-total">{usd((data?.spend || []).reduce((s, x) => s + x.amount, 0))}</span></header>
            <p className="small text-2">Spending in the last 30 days, by category.</p>
            {loading && !data ? <Skeleton variant="text" lines={4} />
              : data && data.spend.length === 0 ? <p className="text-2" data-testid="spend-empty">Nothing spent in the last 30 days.</p>
              : <SpendList rows={data?.spend || []} total={(data?.spend || []).reduce((s, x) => s + x.amount, 0)} />}
          </section>
          <section aria-labelledby="upcoming-h" data-testid="upcoming-payments">
            <header className="side__head"><h2 id="upcoming-h">Coming up</h2><Link to="/bills?tab=scheduled" data-testid="dashboard-scheduled">Manage</Link></header>
            {data && data.upcoming.length === 0 ? <p className="text-2" data-testid="upcoming-empty">No scheduled payments.</p> : (
              <ul className="plain">
                {data?.upcoming.map((p) => (
                  <li key={p.id} data-testid={`upcoming-${p.id}`}>
                    <div><strong>{p.nickname}</strong><div className="small text-2">{p.billerName}, {new Date(p.scheduledFor + 'T00:00:00').toLocaleDateString('en-US', { month: 'short', day: 'numeric' })}</div></div>
                    <span className="bob-num">{usd(p.amount)}</span>
                  </li>
                ))}
              </ul>
            )}
          </section>
          <section aria-labelledby="cards-h" data-testid="dashboard-cards">
            <header className="side__head"><h2 id="cards-h">Cards</h2><Link to="/cards" data-testid="dashboard-manage-cards">Manage</Link></header>
            <ul className="plain">
              {(data?.cards || []).map((c) => (
                <li key={c.id}>
                  <div><strong>{c.network} {c.kind}</strong><div className="small text-2 bob-num">{'\u2022\u2022\u2022\u2022'} {c.last4}, expires {c.expiry}</div></div>
                  <StatusBadge status={c.status} testId={`dashboard-card-${c.last4}-status`} />
                </li>
              ))}
            </ul>
          </section>
        </aside>
      </div>
      </>}
      <p className="fineprint">Bug Syndicate is a simulated bank for testing. No real money moves. Need a clean slate? <Link to="/playground" data-testid="dashboard-playground-link">Reset everything in the playground</Link>. <Link to="/whats-new" data-testid="dashboard-whats-new-link">What’s new</Link>.</p>
    </div>
  );
}
