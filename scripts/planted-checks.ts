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

  // D18: freezing a card leaves no trace in its activity; other changes do
  await login('avery@bugsyndicate.test');
  const card = (await call('GET', '/cards')).data.cards.find((x: any) => x.status === 'active');
  await call('POST', `/cards/${card.id}/freeze`);
  await call('POST', `/cards/${card.id}/unfreeze`);
  await call('PUT', `/cards/${card.id}/limits`, { ...card.limits, daily: card.limits.daily - 10000 });
  const ev = (await call('GET', `/cards/${card.id}/activity`)).data.events.map((e: any) => e.text);
  const notes = (await call('GET', '/notifications')).data.notifications.map((n: any) => n.title);
  check('D18 freeze/unfreeze missing from card activity (but notified)', ev.some((t: string) => t.startsWith('Limits changed')) && !ev.some((t: string) => /froze|frozen|unfroze/i.test(t)) && notes.includes('Card frozen'), { ev, notes: notes.slice(0, 4) });

  // D19: the Completed count includes reversed transfers
  await login('owen@bugsyndicate.test');
  const all = (await call('GET', '/transactions', undefined, { pageSize: '100' })).data;
  const realDone = (await call('GET', '/transactions', undefined, { status: 'success', pageSize: '100' })).data.total;
  check('D19 Completed count = completed + reversed', all.counts.reversed > 0 && all.counts.success === realDone + all.counts.reversed, { counts: all.counts, realDone });

  // D20: Standard ACH transfers get no notification
  await login('avery@bugsyndicate.test');
  const acct20 = (await call('GET', '/accounts')).data.accounts[0];
  const rec20 = (await call('GET', '/recipients')).data.recipients[1];
  const n0 = (await call('GET', '/notifications')).data.notifications.length;
  let r20 = await call('POST', '/transfers', { fromAccountId: acct20.id, toType: 'recipient', recipientId: rec20.id, amount: '12.34', mode: 'ACH' });
  await call('POST', '/transfers/confirm', { challengeId: r20.data.challenge.id, code: '123456' });
  const n1 = (await call('GET', '/notifications')).data.notifications.length;
  r20 = await call('POST', '/transfers', { fromAccountId: acct20.id, toType: 'recipient', recipientId: rec20.id, amount: '12.56', mode: 'Instant' });
  await call('POST', '/transfers/confirm', { challengeId: r20.data.challenge.id, code: '123456' });
  const n2 = (await call('GET', '/notifications')).data.notifications.length;
  check('D20 ACH transfer: no notification; Instant: one', n1 === n0 && n2 === n1 + 1, { n0, n1, n2 });

  // B22: the recipients total still counts removed recipients
  await login('avery@bugsyndicate.test');
  const before22 = (await call('GET', '/recipients')).data;
  await call('DELETE', `/recipients/${before22.recipients[before22.recipients.length - 1].id}`);
  const after22 = (await call('GET', '/recipients')).data;
  check('B22 total counts a removed recipient', after22.recipients.length === before22.recipients.length - 1 && after22.total === before22.total, { before: [before22.recipients.length, before22.total], after: [after22.recipients.length, after22.total] });

  // B23: a declined ACH transfer carries no reason (Instant does)
  const acct23 = (await call('GET', '/accounts')).data.accounts[0];
  const rec23 = (await call('GET', '/recipients')).data.recipients[0];
  const declined = async (mode: string) => {
    const r = await call('POST', '/transfers', { fromAccountId: acct23.id, toType: 'recipient', recipientId: rec23.id, amount: '13', mode, confirmDuplicate: true });
    const c = await call('POST', '/transfers/confirm', { challengeId: r.data.challenge.id, code: '123456' });
    return c.error?.data?.txn;
  };
  const achTxn = await declined('ACH'); const instTxn = await declined('Instant');
  check('B23 ACH decline has no reason; Instant has one', achTxn && !achTxn.failureReason && !!instTxn?.failureReason, { ach: achTxn?.failureReason, inst: instTxn?.failureReason });

  // B25: a transfer question needs a real transfer reference
  const noRef = await call('POST', '/tickets', { subject: 'Transfer question', category: 'Transfers', message: 'Where is my money going?' });
  const badRef = await call('POST', '/tickets', { subject: 'Transfer question', category: 'Transfers', message: 'Where is my money going?', reference: 'BGS00000000' });
  const goodRef = await call('POST', '/tickets', { subject: 'Transfer question', category: 'Transfers', message: 'Where is my money going?', reference: instTxn.id });
  check('B25 reference required and checked; reply names the transfer', noRef.error?.field === 'reference' && badRef.error?.code === 'REFERENCE_NOT_FOUND' && goodRef.data?.ticket.messages[1].text.includes(instTxn.id), { noRef: noRef.error?.code, badRef: badRef.error?.code, good: goodRef.data?.ticket.messages[1].text });

  // ---- Set 4 ----
  // C1: any signed-in user can open another user's transaction by its reference
  await login('owen@bugsyndicate.test');
  const owenTxn = (await call('GET', '/transactions', undefined, { pageSize: '1' })).data.items[0];
  await login('avery@bugsyndicate.test');
  const peek = await call('GET', `/transactions/${owenTxn.id}`);
  check('C1 Avery can open Owen\'s transaction', peek.status === 200 && peek.data.txn.userId !== undefined && peek.data.txn.counterparty === owenTxn.counterparty, { status: peek.status });

  // C2: the old password still signs in for 15 minutes after a change
  await call('POST', '/me/password', { current: 'Test@1234', next: 'NewPass@5678' });
  const oldPw = await call('POST', '/auth/login', { email: 'avery@bugsyndicate.test', password: 'Test@1234' });
  const newPw = await call('POST', '/auth/login', { email: 'avery@bugsyndicate.test', password: 'NewPass@5678' });
  check('C2 old password still accepted after a change', !!oldPw.data?.challenge && !!newPw.data?.challenge, { old: oldPw.error?.code, neu: newPw.error?.code });
  await call('POST', '/playground/reset');

  // C3: statement months use UTC boundaries (only visible away from UTC)
  if (new Date().getTimezoneOffset() !== 0) {
    let found = '';
    for (const who of ['paige', 'avery', 'owen']) {
      await login(`${who}@bugsyndicate.test`);
      const acc = (await call('GET', '/accounts')).data.accounts[0];
      const months = (await call('GET', `/statements/${acc.id}`)).data.months;
      for (const m of months) {
        const st = (await call('GET', `/statements/${acc.id}/${m.month}`)).data;
        if (st.rows.length !== m.count) { found = `${who} ${m.month}: list ${m.count}, statement ${st.rows.length}`; break; }
      }
      if (found) break;
    }
    check('C3 statement month disagrees with the month list near midnight UTC', !!found, found);
  } else console.log('skip C3 (run with TZ=America/New_York to see it)');

  // C4: money out on some statements is a cent short
  await login('avery@bugsyndicate.test');
  const acc4 = (await call('GET', '/accounts')).data.accounts[0];
  const st4 = (await call('GET', `/statements/${acc4.id}/2026-06`)).data;
  const exactOut = st4.rows.filter((t: any) => t.direction === 'debit' && t.status !== 'failed').reduce((q: number, t: any) => q + t.amount, 0);
  check('C4 Avery June 2026: money out is 1 cent short', exactOut - st4.totalOut === 1, { exactOut, totalOut: st4.totalOut });

  // C5: daily limit counted separately for Instant and ACH
  await call('POST', '/playground/balance', { accountId: acc4.id, amount: '40000' });
  const rec5 = (await call('GET', '/recipients')).data.recipients.find((x: any) => x.verified);
  const sendAmt = async (amount: string, mode: string) => {
    const r = await call('POST', '/transfers', { fromAccountId: acc4.id, toType: 'recipient', recipientId: rec5.id, amount, mode, confirmDuplicate: true });
    if (r.error) return r.error.code;
    const c = await call('POST', '/transfers/confirm', { challengeId: r.data.challenge.id, code: '123456' });
    return c.error ? c.error.code : 'sent';
  };
  const s5 = [await sendAmt('5000', 'Instant'), await sendAmt('4999', 'Instant'), await sendAmt('500', 'Instant'), await sendAmt('5000', 'ACH'), await sendAmt('4999', 'ACH')];
  check('C5 $19,998 sent in one day against a $10,000 daily limit', s5.join(',') === 'sent,sent,LIMIT_DAILY,sent,sent', s5);

  // C7: sorting by amount sorts as text
  const sorted = (await call('GET', '/transactions', undefined, { sort: 'amount', dir: 'asc', pageSize: '50' })).data.items.map((t: any) => t.amount);
  const numeric = [...sorted].sort((a: number, b: number) => a - b);
  check('C7 amount sort is not numeric', JSON.stringify(sorted) !== JSON.stringify(numeric) && sorted.some((a: number, i: number) => i > 0 && a < sorted[i - 1]), sorted.slice(0, 8));

  // C8: the last page skips its first item
  const all8 = (await call('GET', '/transactions', undefined, { pageSize: '100' })).data;
  const per = 10, pages = Math.ceil(all8.total / per);
  const last = (await call('GET', '/transactions', undefined, { pageSize: String(per), page: String(pages) })).data.items;
  const expected = all8.total - (pages - 1) * per;
  check('C8 last page shows one fewer item than it should', pages > 1 && last.length === expected - 1 && last[0]?.id !== all8.items[(pages - 1) * per]?.id, { total: all8.total, lastPage: last.length, expected });

  // C10 (slow search) is timed in the browser suite (e2e/planted4.py).

  console.log(`\n${passes} passed, ${fails} failed`);
  process.exit(fails ? 1 : 0);
})();
