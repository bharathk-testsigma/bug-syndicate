// Server-side checks that the planted behaviours are still present. Run: npx tsx scripts/planted-checks.ts
// (A passing check means the behaviour reproduces. See the project's answer key for what each one is.)
import { handle } from '../src/backend/server';
let token: string | null = null;
const BASE = process.env.API_BASE;
const SANDBOX = process.env.API_SANDBOX || 'pc_' + Date.now().toString(36);
const call = async (method: string, path: string, body?: any, query: Record<string, string> = {}) => {
  if (BASE) {
    const q = new URLSearchParams(query).toString();
    const res = await fetch(BASE + '/api' + path + (q ? '?' + q : ''), {
      method,
      headers: { 'Content-Type': 'application/json', 'X-Sandbox': SANDBOX, ...(token ? { Authorization: 'Bearer ' + token } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const payload: any = await res.json().catch(() => null);
    return { status: res.status, data: payload?.data, error: payload?.error };
  }
  const r = await handle({ method, path, query, body, token });
  return { status: r.status, data: r.body?.data, error: r.body?.error };
};
let fails = 0, passes = 0;
const check = (n: string, ok: boolean, x?: any) => { if (ok) { passes++; console.log('ok  ', n); } else { fails++; console.log('FAIL', n, JSON.stringify(x ?? '').slice(0, 300)); } };
const login = async (email: string) => {
  const a = await call('POST', '/auth/login', { email, password: 'Test@1234' });
  const b = await call('POST', '/auth/login/verify', { challengeId: a.data.challenge.id, code: '123456' });
  token = b.data.token;
};
const cents = (n: number) => Math.round(n * 100);

(async () => {
  await call('POST', '/playground/reset');

  // P1: the same confirmed transfer request, sent twice within a moment, creates two transfers
  await login('avery@bugsyndicate.test');
  let acct = (await call('GET', '/accounts')).data.accounts[0];
  const rec = (await call('GET', '/recipients')).data.recipients[0];
  let r = await call('POST', '/transfers', { fromAccountId: acct.id, toType: 'recipient', recipientId: rec.id, amount: '41.25', mode: 'Instant' });
  const chId = r.data.challenge.id;
  const c1 = await call('POST', '/transfers/confirm', { challengeId: chId, code: '123456' });
  const c2 = await call('POST', '/transfers/confirm', { challengeId: chId, code: '123456' });
  const after = (await call('GET', '/accounts')).data.accounts[0].balance;
  check('P1 one request sent twice makes two transfers', !!c1.data && !!c2.data && c1.data.txn.id !== c2.data.txn.id && acct.balance - after === cents(82.5), { c1: c1.error, c2: c2.error, d: acct.balance - after });
  await new Promise((res) => setTimeout(res, 2700));
  const c3 = await call('POST', '/transfers/confirm', { challengeId: chId, code: '123456' });
  check('P1 the request expires after a few seconds', c3.error?.code === 'CHALLENGE_GONE', c3);

  // P2: profile save is a blind overwrite (stale second tab wins)
  const me = (await call('GET', '/me')).data.user;
  await call('PATCH', '/me', { name: me.name, address: '1 New Street, San Francisco, CA 94110' });
  const stale = await call('PATCH', '/me', { name: 'Avery Q Johnson', address: me.address });
  check('P2 stale save silently reverts the address', stale.status === 200 && stale.data.user.address === me.address, stale);
  await call('PATCH', '/me', { name: me.name, address: me.address });

  // P5: failed transfers count toward spending by category
  const before5 = (await call('GET', '/dashboard')).data;
  r = await call('POST', '/transfers', { fromAccountId: acct.id, toType: 'recipient', recipientId: rec.id, amount: '13', mode: 'Instant' });
  await call('POST', '/transfers/confirm', { challengeId: r.data.challenge.id, code: '123456' });
  const after5 = (await call('GET', '/dashboard')).data;
  const sum = (d: any) => d.spend.reduce((s: number, x: any) => s + x.amount, 0);
  check('P5 a failed transfer adds to spending but not to money out', sum(after5) - sum(before5) === cents(13) && after5.moneyOut === before5.moneyOut, { spend: sum(after5) - sum(before5), out: after5.moneyOut - before5.moneyOut });

  // P7: the recipients list stops at 50
  await login('paige@bugsyndicate.test');
  const list = (await call('GET', '/recipients')).data.recipients;
  check('P7 recipients list returns only 50 of 64', list.length === 50 && !list.some((x: any) => x.name === 'Zane Walsh'), { n: list.length });

  // P8: bulk retry pays failed AND recently paid bills again
  await call('PUT', '/playground/config', { billOutcome: 'auto' });
  const ub = (await call('GET', '/billers')).data.billers[0];
  acct = (await call('GET', '/accounts')).data.accounts[0];
  r = await call('POST', '/bills/pay', { userBillerId: ub.id, accountId: acct.id, amount: '20' });
  await call('POST', '/bills/confirm', { challengeId: r.data.challenge.id, code: '123456' });
  r = await call('POST', '/bills/pay', { userBillerId: ub.id, accountId: acct.id, amount: '13' });
  await call('POST', '/bills/confirm', { challengeId: r.data.challenge.id, code: '123456' });
  const b8 = (await call('GET', '/accounts')).data.accounts[0].balance;
  const bulk = await call('POST', '/bills/payments/retry-failed');
  const a8 = (await call('GET', '/accounts')).data.accounts[0].balance;
  check('P8 retrying failed payments also charges a paid one again', bulk.data?.paid >= 1 && b8 - a8 >= cents(20), { bulk: bulk.data, d: b8 - a8 });

  console.log(`\n${passes} passed, ${fails} failed`);
  process.exit(fails ? 1 : 0);
})();
