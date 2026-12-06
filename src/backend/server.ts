// Bug Syndicate — simulated banking API. Runs in a service worker (real /api HTTP calls) or in the page.
// Every rule and message here is part of the product spec: tests may assert these strings exactly.
import type { Account, ApiRequest, ApiResponse, BillPayment, Card, Challenge, DB, Notification, PublicCard, PublicChallenge, PublicUser, Txn, User } from './types';
import { BANKS, BILLERS, BOB_ROUTING, DEFAULT_CONFIG, billFor, createSeed } from './seed';
import { loadDb, saveDb, serial } from './storage';
import { usd, maskAccount, maskEmail, maskPhone, parseAmount, PHONE_RULE, validRouting, validSsn } from './money';

const MIN = 60_000;
const DAY = 86_400_000;
const OTP_VALID = '123456';
const OTP_EXPIRED = '000000';
const OTP_TTL = 2 * MIN;
const LOCK_MS = 15 * MIN;
const r = (dollars: number) => Math.round(dollars * 100);
/** Every account opened through sign-up starts with this, recorded as an "Opening deposit" transaction. */
const OPENING_DEPOSIT = r(1000);

class HttpError extends Error {
  constructor(public status: number, public code: string, message: string, public field?: string, public data?: any) { super(message); }
}
const fail = (status: number, code: string, message: string, field?: string, data?: any): never => { throw new HttpError(status, code, message, field, data); };

interface Ctx { db: DB; req: ApiRequest; now: number; user?: User; dirty: boolean; extraMs?: number; }
type Handler = (c: Ctx, params: Record<string, string>) => any;

/* ------------------------------------------------------------------ helpers */

function newId(db: DB, prefix: string) { db.seq += 1; return `${prefix}_${db.seq}`; }
function newRef(db: DB) { db.seq += 1; return 'BGS' + (20_000_000 + db.seq); }
/** Completes a card number with its Luhn check digit. */
export function luhnComplete(partial: string) {
  let sum = 0;
  for (let i = 0; i < partial.length; i++) { let d = Number(partial[partial.length - 1 - i]); if (i % 2 === 0) { d *= 2; if (d > 9) d -= 9; } sum += d; }
  return partial + String((10 - (sum % 10)) % 10);
}
function token() { const a = new Uint8Array(16); crypto.getRandomValues(a); return Array.from(a, (b) => b.toString(16).padStart(2, '0')).join(''); }

export function publicUser(u: User): PublicUser { const { password, ...rest } = u; return { ...rest, ssn: '\u2022\u2022\u2022-\u2022\u2022-' + u.ssn.slice(-4) }; }
function publicCard(c: Card): PublicCard { const { number, cvv, ...rest } = c; return { ...rest, last4: number.slice(-4) }; }
function publicChallenge(ch: Challenge): PublicChallenge {
  return { id: ch.id, purpose: ch.purpose, sentTo: ch.sentTo, expiresAt: ch.expiresAt, attemptsLeft: 3 - ch.attempts, resendsLeft: 3 - ch.resends };
}

function need(c: Ctx): User {
  if (!c.user) fail(401, 'UNAUTHENTICATED', 'Sign in to continue.');
  return c.user as User;
}
function str(v: any) { return typeof v === 'string' ? v.trim() : ''; }
function localDate(ms: number) { const d = new Date(ms); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; }
function startOfToday(now: number) { const d = new Date(now); d.setHours(0, 0, 0, 0); return d.getTime(); }

function notify(db: DB, userId: string, kind: Notification['kind'], title: string, body: string, now: number) {
  db.notifications.unshift({ id: newId(db, 'ntf'), userId, kind, title, body, createdAt: now, read: false });
}

function ownAccount(c: Ctx, id: string): Account {
  const u = need(c);
  const a = c.db.accounts.find((x) => x.id === id && x.userId === u.id);
  if (!a) fail(404, 'ACCOUNT_NOT_FOUND', 'We couldn’t find that account.');
  return a as Account;
}

const PASSWORD_RULE = /^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$/;
function checkPassword(pw: string, field = 'password') {
  if (!PASSWORD_RULE.test(pw)) fail(400, 'WEAK_PASSWORD', 'Use at least 8 characters with an uppercase letter, a lowercase letter, a number and a symbol.', field);
}
const EMAIL_RULE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

/* ------------------------------------------------------------------ OTP challenges */

function createChallenge(c: Ctx, purpose: string, userId: string | null, payload: any, sentTo: string, requiresOtp = true): Challenge {
  const ch: Challenge = { id: newId(c.db, 'chl'), purpose, userId, payload, sentTo, expiresAt: c.now + OTP_TTL, attempts: 0, resends: 0, requiresOtp };
  c.db.challenges = c.db.challenges.filter((x) => x.expiresAt > c.now - 10 * MIN);
  c.db.challenges.push(ch);
  c.dirty = true;
  return ch;
}

/** Checks an OTP. Returns the challenge's payload and removes it; throws a stable error otherwise. */
const SETTLE_MS = 2500;
function useChallenge(c: Ctx, id: string, purpose: string, code: string | undefined): any {
  const ch = c.db.challenges.find((x) => x.id === id && x.purpose === purpose);
  if (!ch) fail(410, 'CHALLENGE_GONE', 'This request has expired. Please start again.');
  const challenge = ch as Challenge;
  if (challenge.settledAt !== undefined) {
    if (c.now - challenge.settledAt <= SETTLE_MS) return { ...challenge.payload, confirmDuplicate: true };
    c.db.challenges = c.db.challenges.filter((x) => x.id !== challenge.id); c.dirty = true;
    fail(410, 'CHALLENGE_GONE', 'This request has expired. Please start again.');
  }
  if (challenge.userId && c.user && challenge.userId !== c.user.id && !['login', 'reset', 'reset-token', 'register'].includes(purpose)) fail(403, 'FORBIDDEN', 'This request belongs to someone else.');
  if (challenge.requiresOtp) {
    const otp = str(code);
    if (!/^\d{6}$/.test(otp)) fail(400, 'OTP_FORMAT', 'Enter the 6-digit code.', 'otp');
    if (otp === OTP_EXPIRED) { challenge.expiresAt = Math.min(challenge.expiresAt, c.now - 1); c.dirty = true; }
    if (otp === OTP_EXPIRED || c.now > challenge.expiresAt) fail(410, 'OTP_EXPIRED', 'This code has expired. Request a new one.', 'otp');
    if (otp !== OTP_VALID) {
      challenge.attempts += 1;
      c.dirty = true;
      if (challenge.attempts >= 3) {
        c.db.challenges = c.db.challenges.filter((x) => x.id !== challenge.id);
        fail(400, 'OTP_LOCKED', 'Too many wrong codes. For your safety we’ve canceled this request. Please start again.', 'otp');
      }
      const left = 3 - challenge.attempts;
      fail(400, 'OTP_INVALID', `Wrong code. You have ${left} ${left === 1 ? 'attempt' : 'attempts'} left.`, 'otp', { attemptsLeft: left });
    }
  }
  if (purpose === 'transfer') challenge.settledAt = c.now;
  else c.db.challenges = c.db.challenges.filter((x) => x.id !== challenge.id);
  c.dirty = true;
  return challenge.payload;
}

/* ------------------------------------------------------------------ scheduled work */

function processDue(db: DB, now: number): boolean {
  let changed = false;
  for (const t of db.transactions) {
    if (t.status === 'pending' && t.settleAt && t.settleAt <= now) {
      t.status = 'success'; delete t.settleAt; changed = true;
      notify(db, t.userId, 'transaction', 'Transfer completed', `${usd(t.amount)} to ${t.counterparty} has gone through. Reference ${t.id}.`, now);
    }
    if (t.status === 'success' && t.reverseAt && t.reverseAt <= now) {
      t.status = 'reversed'; delete t.reverseAt; changed = true;
      const acct = db.accounts.find((a) => a.id === t.accountId);
      if (acct) {
        acct.balance += t.amount;
        db.transactions.unshift({ id: newRef(db), userId: t.userId, accountId: acct.id, direction: 'credit', amount: t.amount, counterparty: 'Reversal, ' + t.counterparty, category: 'Refund', method: t.method, status: 'success', remarks: 'Reversal of ' + t.id, createdAt: now, balanceAfter: acct.balance });
      }
      notify(db, t.userId, 'transaction', 'Transfer reversed', `${usd(t.amount)} to ${t.counterparty} was returned by the other bank and is back in your account. Reference ${t.id}.`, now);
    }
  }
  const today = localDate(now);
  for (const p of db.billPayments) {
    if (p.status === 'scheduled' && p.scheduledFor && p.scheduledFor <= today) {
      changed = true;
      const acct = db.accounts.find((a) => a.id === p.accountId);
      const ub = db.userBillers.find((u) => u.id === p.userBillerId);
      const biller = BILLERS.find((b) => b.id === ub?.billerId);
      p.attempts += 1; p.updatedAt = now;
      if (!acct || acct.balance < p.amount || db.config.billOutcome === 'failed') {
        p.status = 'failed'; p.failureReason = !acct || acct.balance < p.amount ? 'Not enough balance on the scheduled date.' : 'The biller did not accept the payment.';
        notify(db, p.userId, 'bill', 'Scheduled payment failed', `${usd(p.amount)} to ${biller?.name}: ${p.failureReason} You can try again from Bill payments.`, now);
      } else {
        acct.balance -= p.amount;
        const txn: Txn = { id: newRef(db), userId: p.userId, accountId: acct.id, direction: 'debit', amount: p.amount, counterparty: biller?.name || 'Biller', category: 'Bills', method: 'Bill pay', status: 'success', remarks: `Scheduled payment, ${ub?.nickname || ''}`.trim(), createdAt: now, balanceAfter: acct.balance };
        db.transactions.unshift(txn);
        p.status = 'paid'; p.txnId = txn.id;
        notify(db, p.userId, 'bill', 'Scheduled bill paid', `${usd(p.amount)} paid to ${biller?.name}. Reference ${txn.id}.`, now);
      }
    }
  }
  return changed;
}

/* ------------------------------------------------------------------ auth */

function lockMessage(u: User, now: number) {
  const left = u.lockedUntil - now;
  if (left > DAY) return 'Your account is locked. Contact support to unlock it.';
  const mins = Math.max(1, Math.ceil(left / MIN));
  return `Your account is locked after 3 wrong attempts. Try again in ${mins} ${mins === 1 ? 'minute' : 'minutes'}.`;
}

function startSession(c: Ctx, u: User) {
  const s = { token: token(), userId: u.id, lastActive: c.now, createdAt: c.now };
  c.db.sessions = c.db.sessions.filter((x) => x.userId !== u.id || c.now - x.lastActive < c.db.config.idleMinutes * MIN);
  c.db.sessions.push(s);
  c.dirty = true;
  return { token: s.token, user: publicUser(u) };
}

const login: Handler = (c) => {
  const email = str(c.req.body?.email).toLowerCase();
  const password = String(c.req.body?.password ?? '');
  if (!email) fail(400, 'REQUIRED', 'Enter your email address.', 'email');
  if (!password) fail(400, 'REQUIRED', 'Enter your password.', 'password');
  const u = c.db.users.find((x) => x.email === email);
  if (!u) fail(401, 'INVALID_CREDENTIALS', 'Wrong email or password.');
  const user = u as User;
  if (user.lockedUntil > c.now) fail(423, 'ACCOUNT_LOCKED', lockMessage(user, c.now), undefined, { lockedUntil: user.lockedUntil });
  if (user.lockedUntil && user.lockedUntil <= c.now) { user.lockedUntil = 0; user.failedLogins = 0; c.dirty = true; }
  const graceOk = !!user.previousPassword && user.previousPassword === password && c.now - (user.passwordChangedAt || 0) < 15 * MIN;
  if (user.password !== password && !graceOk) {
    user.failedLogins += 1; c.dirty = true;
    if (user.failedLogins >= 3) {
      user.lockedUntil = c.now + LOCK_MS;
      notify(c.db, user.id, 'security', 'Account locked', 'We locked your account for 15 minutes after 3 wrong password attempts.', c.now);
      fail(423, 'ACCOUNT_LOCKED', lockMessage(user, c.now), undefined, { lockedUntil: user.lockedUntil });
    }
    const left = 3 - user.failedLogins;
    fail(401, 'INVALID_CREDENTIALS', `Wrong email or password. You have ${left} ${left === 1 ? 'attempt' : 'attempts'} left.`, undefined, { attemptsLeft: left });
  }
  user.failedLogins = 0; c.dirty = true;
  if (user.prefs.loginOtp) {
    const ch = createChallenge(c, 'login', user.id, { userId: user.id }, maskPhone(user.phone));
    return { otpRequired: true, challenge: publicChallenge(ch) };
  }
  return { otpRequired: false, ...startSession(c, user) };
};

const loginVerify: Handler = (c) => {
  const p = useChallenge(c, str(c.req.body?.challengeId), 'login', c.req.body?.code);
  const u = c.db.users.find((x) => x.id === p.userId) as User;
  notify(c.db, u.id, 'security', 'New sign-in', 'You signed in to Bug Syndicate. If this wasn’t you, change your password now.', c.now);
  return startSession(c, u);
};

const logout: Handler = (c) => {
  if (c.req.token) { c.db.sessions = c.db.sessions.filter((s) => s.token !== c.req.token); c.dirty = true; }
  return { ok: true };
};

const checkEmail: Handler = (c) => {
  const email = str(c.req.body?.email).toLowerCase();
  if (!EMAIL_RULE.test(email)) fail(400, 'INVALID_EMAIL', 'Enter a valid email address, like name@example.com.', 'email');
  return { available: !c.db.users.some((u) => u.email === email) };
};

const registerStart: Handler = (c) => {
  const b = c.req.body || {};
  const name = str(b.name), dob = str(b.dob), ssn = str(b.ssn).replace(/\D/g, ''), email = str(b.email).toLowerCase(), phone = str(b.phone).replace(/\D/g, ''), password = String(b.password ?? '');
  if (!/^\p{L}[\p{L} .'-]{1,59}$/u.test(name)) fail(400, 'INVALID_NAME', 'Enter your full legal name.', 'name');
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dob) || isNaN(Date.parse(dob)) || new Date(dob + 'T00:00:00Z').toISOString().slice(0, 10) !== dob) fail(400, 'INVALID_DOB', 'Enter a real date of birth.', 'dob');
  const age = (c.now - Date.parse(dob)) / (365.25 * DAY);
  if (age < 18) fail(400, 'UNDERAGE', 'You must be 18 or older to open an account.', 'dob');
  if (age > 120) fail(400, 'INVALID_DOB', 'Enter a real date of birth.', 'dob');
  if (!validSsn(ssn)) fail(400, 'INVALID_SSN', 'Enter a valid Social Security number, like 123-45-6789.', 'ssn');
  if (!EMAIL_RULE.test(email)) fail(400, 'INVALID_EMAIL', 'Enter a valid email address, like name@example.com.', 'email');
  if (c.db.users.some((u) => u.email === email)) fail(409, 'EMAIL_TAKEN', 'An account with this email already exists. Sign in instead.', 'email');
  if (!PHONE_RULE.test(phone)) fail(400, 'INVALID_PHONE', 'Enter a 10-digit US mobile number, like (415) 555-0142.', 'phone');
  checkPassword(password);
  if (b.confirmPassword !== undefined && b.confirmPassword !== password) fail(400, 'PASSWORD_MISMATCH', 'The passwords don’t match.', 'confirmPassword');
  if (!b.acceptTerms) fail(400, 'TERMS_REQUIRED', 'You need to agree to the terms before you continue.', 'acceptTerms');
  const ch = createChallenge(c, 'register', null, { name, dob, ssn: `${ssn.slice(0, 3)}-${ssn.slice(3, 5)}-${ssn.slice(5)}`, email, phone, password }, maskPhone(phone));
  return { challenge: publicChallenge(ch) };
};

const registerVerify: Handler = (c) => {
  const p = useChallenge(c, str(c.req.body?.challengeId), 'register', c.req.body?.code);
  if (c.db.users.some((u) => u.email === p.email)) fail(409, 'EMAIL_TAKEN', 'An account with this email already exists. Sign in instead.', 'email');
  const user: User = {
    id: newId(c.db, 'u'), email: p.email, password: p.password, name: p.name, phone: p.phone, dob: p.dob, ssn: p.ssn, address: '',
    failedLogins: 0, lockedUntil: 0, perTxnLimit: r(5000), dailyLimit: r(10000),
    prefs: { theme: 'light', emailAlerts: true, smsAlerts: true, marketing: false, loginOtp: true }, createdAt: c.now,
  };
  c.db.users.push(user);
  const number = '400210' + String(1_000_000 + (c.db.seq % 8_999_999)).slice(0, 7);
  const acct: Account = { id: newId(c.db, 'acc'), userId: user.id, type: 'checking', name: 'Checking', number, routing: BOB_ROUTING, branch: 'Bug Syndicate, Online', balance: OPENING_DEPOSIT, status: 'active', openedAt: c.now };
  c.db.accounts.push(acct);
  // New accounts start funded, with a real transaction behind the balance so history and totals add up.
  c.db.transactions.unshift({
    id: newRef(c.db), userId: user.id, accountId: acct.id, direction: 'credit', amount: OPENING_DEPOSIT,
    counterparty: 'Opening deposit', category: 'Income', method: 'Internal', status: 'success',
    remarks: 'Opening deposit', createdAt: c.now, balanceAfter: OPENING_DEPOSIT,
  });
  let digits = '4111';
  for (let i = 0; i < 11; i++) digits += String((c.db.seq * (i + 7)) % 10);
  digits = luhnComplete(digits);
  const exp = new Date(c.now + 5 * 365 * DAY);
  c.db.cards.push({ id: newId(c.db, 'card'), userId: user.id, accountId: acct.id, kind: 'debit', network: 'Visa', number: digits, cvv: String(100 + (c.db.seq % 900)), holder: user.name.toUpperCase(), expiry: `${String(exp.getMonth() + 1).padStart(2, '0')}/${String(exp.getFullYear()).slice(2)}`, status: 'active', limits: { daily: r(3000), atm: r(500), online: true, international: false, contactless: true } });
  notify(c.db, user.id, 'info', 'Welcome to Bug Syndicate', `Your checking account is ready with an opening deposit of ${usd(OPENING_DEPOSIT)}. Add a recipient to get started.`, c.now);
  return startSession(c, user);
};

const forgotStart: Handler = (c) => {
  const email = str(c.req.body?.email).toLowerCase();
  if (!EMAIL_RULE.test(email)) fail(400, 'INVALID_EMAIL', 'Enter a valid email address, like name@example.com.', 'email');
  const u = c.db.users.find((x) => x.email === email);
  if (!u) fail(404, 'EMAIL_NOT_FOUND', 'We couldn’t find an account with that email.', 'email');
  const ch = createChallenge(c, 'reset', (u as User).id, { userId: (u as User).id }, maskPhone((u as User).phone));
  return { challenge: publicChallenge(ch) };
};

const forgotVerify: Handler = (c) => {
  const p = useChallenge(c, str(c.req.body?.challengeId), 'reset', c.req.body?.code);
  const secret = token();
  const ch = createChallenge(c, 'reset-token', p.userId, { userId: p.userId, secret }, '', false);
  ch.expiresAt = c.now + 10 * MIN;
  return { resetToken: secret };
};

const resetPassword: Handler = (c) => {
  const password = String(c.req.body?.password ?? '');
  checkPassword(password);
  const given = str(c.req.body?.resetToken);
  const ch = given.length >= 32 ? c.db.challenges.find((x) => x.purpose === 'reset-token' && x.payload?.secret === given) : undefined;
  if (!ch || ch.expiresAt < c.now) fail(410, 'CHALLENGE_GONE', 'This reset link has expired. Please start again.');
  const u = c.db.users.find((x) => x.id === (ch as Challenge).payload.userId) as User;
  if (u.password === password) fail(400, 'PASSWORD_REUSED', 'Choose a password you haven’t used before.', 'password');
  useChallenge(c, (ch as Challenge).id, 'reset-token', undefined);
  u.password = password; u.failedLogins = 0; u.lockedUntil = u.lockedUntil > c.now + DAY ? u.lockedUntil : 0;
  c.db.sessions = c.db.sessions.filter((s) => s.userId !== u.id);
  notify(c.db, u.id, 'security', 'Password changed', 'Your password was reset. If this wasn’t you, contact support now.', c.now);
  c.dirty = true;
  return { ok: true };
};

const resendOtp: Handler = (c) => {
  const ch = c.db.challenges.find((x) => x.id === str(c.req.body?.challengeId));
  if (!ch) fail(410, 'CHALLENGE_GONE', 'This request has expired. Please start again.');
  const challenge = ch as Challenge;
  if (challenge.userId && !['login', 'reset', 'register'].includes(challenge.purpose) && challenge.userId !== c.user?.id) fail(410, 'CHALLENGE_GONE', 'This request has expired. Please start again.');
  if (challenge.resends >= 3) fail(429, 'OTP_RESEND_LIMIT', 'You’ve asked for 3 new codes already. Please start again.');
  challenge.resends += 1; challenge.expiresAt = c.now + OTP_TTL; c.dirty = true;
  return { challenge: publicChallenge(challenge) };
};

/* ------------------------------------------------------------------ profile & settings */

const getMe: Handler = (c) => {
  const u = need(c);
  return { user: publicUser(u), unreadNotifications: c.db.notifications.filter((n) => n.userId === u.id && !n.read).length };
};

const updateMe: Handler = (c) => {
  const u = need(c);
  const name = str(c.req.body?.name), address = str(c.req.body?.address);
  if (!/^\p{L}[\p{L} .'-]{1,59}$/u.test(name)) fail(400, 'INVALID_NAME', 'Enter your full name using letters only.', 'name');
  if (address.length < 10 || address.length > 200) fail(400, 'INVALID_ADDRESS', 'Enter your full address (10 to 200 characters).', 'address');
  u.name = name; u.address = address; c.dirty = true;
  return { user: publicUser(u) };
};

const contactStart: Handler = (c) => {
  const u = need(c);
  const field = str(c.req.body?.field); let value = str(c.req.body?.value);
  if (field === 'email') {
    const email = value.toLowerCase();
    if (!EMAIL_RULE.test(email)) fail(400, 'INVALID_EMAIL', 'Enter a valid email address, like name@example.com.', 'value');
    if (email === u.email) fail(400, 'SAME_VALUE', 'This is already your email address.', 'value');
    if (c.db.users.some((x) => x.email === email)) fail(409, 'EMAIL_TAKEN', 'Another account already uses this email.', 'value');
    return { challenge: publicChallenge(createChallenge(c, 'contact', u.id, { field, value: email }, maskEmail(email))) };
  }
  if (field === 'phone') {
    value = value.replace(/\D/g, '');
    if (!PHONE_RULE.test(value)) fail(400, 'INVALID_PHONE', 'Enter a 10-digit US mobile number, like (415) 555-0142.', 'value');
    if (value === u.phone) fail(400, 'SAME_VALUE', 'This is already your mobile number.', 'value');
    return { challenge: publicChallenge(createChallenge(c, 'contact', u.id, { field, value }, maskPhone(value))) };
  }
  return fail(400, 'INVALID_FIELD', 'Choose email or phone.');
};

const contactVerify: Handler = (c) => {
  const u = need(c);
  const p = useChallenge(c, str(c.req.body?.challengeId), 'contact', c.req.body?.code);
  if (p.field === 'email') u.email = p.value; else u.phone = p.value;
  notify(c.db, u.id, 'security', p.field === 'email' ? 'Email address changed' : 'Mobile number changed', 'If you didn’t make this change, contact support now.', c.now);
  return { user: publicUser(u) };
};

const changePassword: Handler = (c) => {
  const u = need(c);
  const current = String(c.req.body?.current ?? ''), next = String(c.req.body?.next ?? '');
  if (u.password !== current) fail(400, 'WRONG_PASSWORD', 'Your current password is wrong.', 'current');
  checkPassword(next, 'next');
  if (next === current) fail(400, 'PASSWORD_REUSED', 'Choose a password you haven’t used before.', 'next');
  u.previousPassword = u.password; u.passwordChangedAt = c.now;
  u.password = next;
  c.db.sessions = c.db.sessions.filter((s) => s.userId !== u.id);
  notify(c.db, u.id, 'security', 'Password changed', 'Your password was changed and you were signed out everywhere.', c.now);
  c.dirty = true;
  return { ok: true, signedOut: true };
};

const updatePrefs: Handler = (c) => {
  const u = need(c);
  const b = c.req.body || {};
  const p = u.prefs;
  if (b.theme !== undefined) { if (!['light', 'dark', 'system'].includes(b.theme)) fail(400, 'INVALID', 'Choose light, dark or system.', 'theme'); p.theme = b.theme; }
  for (const k of ['emailAlerts', 'smsAlerts', 'marketing', 'loginOtp'] as const) if (typeof b[k] === 'boolean') p[k] = b[k];
  c.dirty = true;
  return { user: publicUser(u) };
};

const signOutAll: Handler = (c) => {
  const u = need(c);
  c.db.sessions = c.db.sessions.filter((s) => s.userId !== u.id);
  c.dirty = true;
  return { ok: true };
};

/* ------------------------------------------------------------------ accounts & transactions */

const listAccounts: Handler = (c) => {
  const u = need(c);
  const start = new Date(c.now); start.setDate(1); start.setHours(0, 0, 0, 0);
  return {
    accounts: c.db.accounts.filter((a) => a.userId === u.id).map((a) => {
      const month = c.db.transactions.filter((t) => t.accountId === a.id && t.createdAt >= start.getTime() && t.status !== 'failed');
      return { ...a, monthIn: month.filter((t) => t.direction === 'credit').reduce((s, t) => s + t.amount, 0), monthOut: month.filter((t) => t.direction === 'debit').reduce((s, t) => s + t.amount, 0) };
    }),
  };
};

const getAccount: Handler = (c, { id }) => {
  const a = ownAccount(c, id);
  const recent = c.db.transactions.filter((t) => t.accountId === a.id).slice(0, 5);
  return { account: a, recent };
};

function queryTxns(c: Ctx) {
  const u = need(c);
  const q = c.req.query;
  let rows = c.db.transactions.filter((t) => t.userId === u.id);
  if (q.accountId) rows = rows.filter((t) => t.accountId === q.accountId);
  if (q.direction === 'credit' || q.direction === 'debit') rows = rows.filter((t) => t.direction === q.direction);
  if (q.status) rows = rows.filter((t) => t.status === q.status);
  if (q.category) rows = rows.filter((t) => t.category === q.category);
  if (q.from) { const f = new Date(q.from + 'T00:00:00').getTime(); rows = rows.filter((t) => t.createdAt >= f); }
  if (q.to) { const tt = new Date(q.to + 'T23:59:59.999').getTime(); rows = rows.filter((t) => t.createdAt <= tt); }
  if (q.q) {
    const needle = q.q.toLowerCase().trim();
    rows = rows.filter((t) => [t.counterparty, t.id, t.remarks, t.category, t.method].some((v) => (v || '').toLowerCase().includes(needle)));
  }
  const dir = q.dir === 'asc' ? 1 : -1;
  const key = q.sort === 'amount' ? 'amount' : 'createdAt';
  rows = [...rows].sort((a, b) => (key === 'amount' ? String(a.amount / 100).localeCompare(String(b.amount / 100)) : a[key] - b[key]) * dir || (a.createdAt - b.createdAt) * dir);
  return rows;
}

const listTxns: Handler = (c) => {
  const rows = queryTxns(c);
  if (c.req.query.q && c.db.transactions.filter((t) => t.userId === c.user!.id).length > 300) c.extraMs = 5000;
  const pageSize = Math.min(100, Math.max(1, parseInt(c.req.query.pageSize || '10', 10) || 10));
  const pages = Math.max(1, Math.ceil(rows.length / pageSize));
  const page = Math.min(pages, Math.max(1, parseInt(c.req.query.page || '1', 10) || 1));
  const categories = [...new Set(c.db.transactions.filter((t) => t.userId === c.user!.id).map((t) => t.category))].sort();
  const anyStatus = queryTxns({ ...c, req: { ...c.req, query: { ...c.req.query, status: '' } } } as Ctx);
  const counts = { success: anyStatus.filter((t) => t.status === 'success' || t.status === 'reversed').length, pending: anyStatus.filter((t) => t.status === 'pending').length, failed: anyStatus.filter((t) => t.status === 'failed').length, reversed: anyStatus.filter((t) => t.status === 'reversed').length };
  const start = (page - 1) * pageSize + (page > 1 && page === pages ? 1 : 0);
  return { items: rows.slice(start, page * pageSize), total: rows.length, page, pageSize, categories, counts };
};

const exportTxns: Handler = (c) => ({ items: queryTxns(c) });

const getTxn: Handler = (c, { id }) => {
  const u = need(c);
  const t = c.db.transactions.find((x) => x.id === id && (x.userId === u.id || /^BGS\d+$/.test(id)));
  if (!t) fail(404, 'TXN_NOT_FOUND', 'We couldn’t find that transaction.');
  const acct = c.db.accounts.find((a) => a.id === (t as Txn).accountId);
  return { txn: t, account: acct ? { id: acct.id, name: acct.name, number: maskAccount(acct.number) } : null };
};

/* ------------------------------------------------------------------ transfers */

function sentToday(c: Ctx, userId: string, mode?: string) {
  const since = startOfToday(c.now);
  return c.db.transactions
    .filter((t) => t.userId === userId && (!mode || t.method === mode) && t.recipientId && t.direction === 'debit' && t.createdAt >= since && (t.status === 'success' || t.status === 'pending'))
    .reduce((s, t) => s + t.amount, 0);
}

function validateTransfer(c: Ctx, b: any) {
  const u = need(c);
  const amount = parseAmount(b.amount ?? '');
  if (b.amount === undefined || b.amount === '' || b.amount === null) fail(400, 'REQUIRED', 'Enter an amount.', 'amount');
  if (isNaN(amount)) fail(400, 'INVALID_AMOUNT', 'Enter an amount in dollars, like 250 or 250.50.', 'amount');
  if (amount < r(1)) fail(400, 'AMOUNT_MIN', 'Enter at least $1.', 'amount');
  const from = c.db.accounts.find((a) => a.id === b.fromAccountId && a.userId === u.id);
  if (!from) fail(400, 'REQUIRED', 'Choose an account to send from.', 'fromAccountId');
  const fromAcct = from as Account;
  if (fromAcct.status !== 'active') fail(422, 'ACCOUNT_FROZEN', 'This account is frozen. Choose another account.', 'fromAccountId');
  const remarks = str(b.remarks);
  if (remarks.length > 50) fail(400, 'REMARKS_TOO_LONG', 'Keep the note to 50 characters or fewer.', 'remarks');
  let to: { kind: 'own'; account: Account } | { kind: 'recipient'; recipient: any };
  if (b.toType === 'own') {
    const acct = c.db.accounts.find((a) => a.id === b.toAccountId && a.userId === u.id);
    if (!acct) fail(400, 'REQUIRED', 'Choose an account to send to.', 'toAccountId');
    if ((acct as Account).id === fromAcct.id) fail(400, 'SAME_ACCOUNT', 'Choose a different account to send to.', 'toAccountId');
    to = { kind: 'own', account: acct as Account };
  } else {
    const ben = c.db.recipients.find((x) => x.id === b.recipientId && x.userId === u.id && !x.deletedAt);
    if (!ben) fail(400, 'REQUIRED', 'Choose who to send money to.', 'recipientId');
    to = { kind: 'recipient', recipient: ben };
  }
  if (amount > fromAcct.balance) fail(422, 'INSUFFICIENT_FUNDS', `Not enough balance. You can send up to ${usd(fromAcct.balance)} from this account.`, 'amount', { available: fromAcct.balance });
  if (to.kind === 'recipient') {
    if (amount > u.perTxnLimit) fail(422, 'LIMIT_PER_TXN', `The most you can send in one transfer is ${usd(u.perTxnLimit)}.`, 'amount', { limit: u.perTxnLimit });
    if (!to.recipient.verified && amount > r(1000)) fail(422, 'LIMIT_UNVERIFIED', 'This recipient isn’t verified yet, so you can send up to $1,000.00. Verify them to send more.', 'amount');
    const used = sentToday(c, u.id, b.mode === 'ACH' ? 'ACH' : 'Instant');
    if (used + amount > u.dailyLimit) fail(422, 'LIMIT_DAILY', `This would go over your daily limit of ${usd(u.dailyLimit)}. You can send ${usd(Math.max(0, u.dailyLimit - used))} more today.`, 'amount', { remaining: Math.max(0, u.dailyLimit - used) });
    if (!b.confirmDuplicate) {
      const dup = c.db.transactions.find((t) => t.userId === u.id && t.recipientId === to.recipient.id && t.amount === amount && t.direction === 'debit' && (t.status === 'success' || t.status === 'pending') && c.now - t.createdAt < 2 * MIN);
      if (dup) fail(409, 'DUPLICATE_TRANSFER', `You sent ${usd(amount)} to ${to.recipient.name} a moment ago. Do you want to send it again?`, 'amount', { txnId: dup.id });
    }
  }
  return { u, amount, from: fromAcct, to, remarks, mode: b.mode === 'ACH' ? 'ACH' : 'Instant' };
}

const prepareTransfer: Handler = (c) => {
  const v = validateTransfer(c, c.req.body || {});
  const toLabel = v.to.kind === 'own' ? { name: v.to.account.name, detail: maskAccount(v.to.account.number), bank: 'Bug Syndicate' } : { name: v.to.recipient.name, detail: maskAccount(v.to.recipient.accountNumber), bank: v.to.recipient.bank };
  const review = { amount: v.amount, fee: 0, from: { id: v.from.id, name: v.from.name, number: maskAccount(v.from.number), balance: v.from.balance }, to: toLabel, remarks: v.remarks, mode: v.to.kind === 'own' ? 'Instant, between your accounts' : v.mode === 'ACH' ? 'Standard ACH, 1 to 3 business days' : 'Instant, arrives in seconds' };
  const ch = createChallenge(c, 'transfer', v.u.id, { ...c.req.body, confirmDuplicate: !!c.req.body?.confirmDuplicate }, maskPhone(v.u.phone), v.to.kind !== 'own');
  return { review, challenge: publicChallenge(ch), otpRequired: ch.requiresOtp };
};

const confirmTransfer: Handler = (c) => {
  const draft = useChallenge(c, str(c.req.body?.challengeId), 'transfer', c.req.body?.code);
  const v = validateTransfer(c, draft);
  const forced = c.db.config.transferOutcome;
  let outcome: 'success' | 'failed' | 'pending' | 'reversed' = 'success';
  if (forced !== 'auto') outcome = forced;
  else if (v.amount === r(13)) outcome = 'failed';
  else if (v.amount === r(777)) outcome = 'pending';
  else if (v.amount === r(666)) outcome = 'reversed';
  if (v.to.kind === 'own' && outcome !== 'failed') outcome = 'success';
  const counterparty = v.to.kind === 'own' ? `${v.to.account.name} ${maskAccount(v.to.account.number)}` : v.to.recipient.name;
  const txn: Txn = {
    id: newRef(c.db), userId: v.u.id, accountId: v.from.id, direction: 'debit', amount: v.amount, counterparty, category: v.to.kind === 'own' ? 'Own transfer' : 'Transfer',
    method: v.to.kind === 'own' ? 'Internal' : v.mode, status: outcome === 'reversed' ? 'success' : outcome, remarks: v.remarks, createdAt: c.now,
    recipientId: v.to.kind === 'recipient' ? v.to.recipient.id : undefined,
  };
  if (outcome === 'failed') {
    if (v.mode !== 'ACH') txn.failureReason = 'The bank could not complete this transfer.';
    txn.balanceAfter = v.from.balance;
    c.db.transactions.unshift(txn);
    notify(c.db, v.u.id, 'transaction', 'Transfer failed', `${usd(v.amount)} to ${counterparty} failed. No money left your account. Reference ${txn.id}.`, c.now);
    fail(422, 'TRANSFER_FAILED', 'The bank could not complete this transfer. No money left your account. Please try again.', undefined, { txn });
  }
  v.from.balance -= v.amount;
  txn.balanceAfter = v.from.balance;
  if (outcome === 'pending') txn.settleAt = c.now + MIN;
  if (outcome === 'reversed') txn.reverseAt = c.now + MIN;
  c.db.transactions.unshift(txn);
  if (v.to.kind === 'own') {
    v.to.account.balance += v.amount;
    c.db.transactions.unshift({ id: newRef(c.db), userId: v.u.id, accountId: v.to.account.id, direction: 'credit', amount: v.amount, counterparty: `${v.from.name} ${maskAccount(v.from.number)}`, category: 'Own transfer', method: 'Internal', status: 'success', remarks: v.remarks, createdAt: c.now, balanceAfter: v.to.account.balance });
  }
  if (v.to.kind === 'own' || v.mode !== 'ACH') notify(c.db, v.u.id, 'transaction', outcome === 'pending' ? 'Transfer is processing' : 'Money sent', outcome === 'pending' ? `${usd(v.amount)} to ${counterparty} is processing. We’ll let you know when it completes. Reference ${txn.id}.` : `${usd(v.amount)} sent to ${counterparty}. Reference ${txn.id}.`, c.now);
  return { txn, balance: v.from.balance };
};

/* ------------------------------------------------------------------ recipients */

const PAGE_SIZE = 50;
const listBens: Handler = (c) => {
  const u = need(c);
  const mine = c.db.recipients.filter((b) => b.userId === u.id);
  return { recipients: mine.filter((b) => !b.deletedAt).sort((a, b) => a.name.localeCompare(b.name)).slice(0, PAGE_SIZE), total: mine.length };
};

const lookupRouting: Handler = (_c, { code }) => {
  if (!validRouting(code)) fail(400, 'INVALID_ROUTING', 'Enter a valid 9-digit routing number, like 112000134.', 'routing');
  return { routing: code, bank: BANKS[code] || 'Other US bank' };
};

const addBen: Handler = (c) => {
  const u = need(c);
  const b = c.req.body || {};
  const name = str(b.name), nickname = str(b.nickname), acct = str(b.accountNumber).replace(/\s/g, ''), confirm = str(b.confirmAccountNumber).replace(/\s/g, ''), routing = str(b.routing).replace(/\D/g, '');
  if (!/^\p{L}[\p{L} .'&-]{1,59}$/u.test(name)) fail(400, 'INVALID_NAME', 'Enter the account holder’s name using letters only.', 'name');
  if (!/^\d{8,18}$/.test(acct)) fail(400, 'INVALID_ACCOUNT', 'Enter a valid account number. It has 8 to 18 digits.', 'accountNumber');
  if (acct !== confirm) fail(400, 'ACCOUNT_MISMATCH', 'The account numbers don’t match.', 'confirmAccountNumber');
  if (!validRouting(routing)) fail(400, 'INVALID_ROUTING', 'Enter a valid 9-digit routing number, like 112000134.', 'routing');
  if (nickname.length > 20) fail(400, 'NICKNAME_TOO_LONG', 'Keep the nickname to 20 characters or fewer.', 'nickname');
  const dup = c.db.recipients.find((x) => x.userId === u.id && x.accountNumber === acct && x.routing === routing && !x.deletedAt);
  if (dup) fail(409, 'RECIPIENT_EXISTS', `You’ve already added this account as ${dup.name}.`, 'accountNumber');
  if (/^0+$/.test(acct)) fail(422, 'ACCOUNT_NOT_FOUND', 'We couldn’t find this account. Check the account and routing numbers.', 'accountNumber');
  if (c.db.accounts.some((a) => a.userId === u.id && a.number === acct)) fail(400, 'OWN_ACCOUNT', 'This is your own account. Use “Between my accounts” to move money.', 'accountNumber');
  const ben = { id: newId(c.db, 'rcp'), userId: u.id, name, nickname, accountNumber: acct, routing, bank: BANKS[routing] || 'Other US bank', verified: false, createdAt: c.now };
  c.db.recipients.push(ben);
  const ch = createChallenge(c, 'recipient', u.id, { recipientId: ben.id }, maskPhone(u.phone));
  return { recipient: ben, challenge: publicChallenge(ch) };
};

const startVerifyBen: Handler = (c, { id }) => {
  const u = need(c);
  const ben = c.db.recipients.find((x) => x.id === id && x.userId === u.id && !x.deletedAt);
  if (!ben) fail(404, 'RECIPIENT_NOT_FOUND', 'We couldn’t find that recipient.');
  if (ben!.verified) fail(409, 'ALREADY_VERIFIED', 'This recipient is already verified.');
  return { challenge: publicChallenge(createChallenge(c, 'recipient', u.id, { recipientId: id }, maskPhone(u.phone))) };
};

const verifyBen: Handler = (c) => {
  const u = need(c);
  const p = useChallenge(c, str(c.req.body?.challengeId), 'recipient', c.req.body?.code);
  const ben = c.db.recipients.find((x) => x.id === p.recipientId && x.userId === u.id && !x.deletedAt);
  if (!ben) fail(404, 'RECIPIENT_NOT_FOUND', 'We couldn’t find that recipient.');
  ben!.verified = true;
  notify(c.db, u.id, 'security', 'Recipient verified', `${ben!.name} can now receive up to ${usd(u.perTxnLimit)} per transfer.`, c.now);
  return { recipient: ben };
};

const updateBen: Handler = (c, { id }) => {
  const u = need(c);
  const ben = c.db.recipients.find((x) => x.id === id && x.userId === u.id && !x.deletedAt);
  if (!ben) fail(404, 'RECIPIENT_NOT_FOUND', 'We couldn’t find that recipient.');
  const nickname = str(c.req.body?.nickname);
  if (nickname.length > 20) fail(400, 'NICKNAME_TOO_LONG', 'Keep the nickname to 20 characters or fewer.', 'nickname');
  ben!.nickname = nickname; c.dirty = true;
  return { recipient: ben };
};

const deleteBen: Handler = (c, { id }) => {
  const u = need(c);
  const ben = c.db.recipients.find((x) => x.id === id && x.userId === u.id && !x.deletedAt);
  if (!ben) fail(404, 'RECIPIENT_NOT_FOUND', 'We couldn’t find that recipient.');
  ben!.deletedAt = c.now; c.dirty = true;
  return { ok: true };
};

/* ------------------------------------------------------------------ cards */

function ownCard(c: Ctx, id: string): Card {
  const u = need(c);
  const card = c.db.cards.find((x) => x.id === id && x.userId === u.id);
  if (!card) fail(404, 'CARD_NOT_FOUND', 'We couldn’t find that card.');
  return card as Card;
}
function cardGuard(card: Card) {
  if (card.status === 'expired') fail(409, 'CARD_EXPIRED', 'This card has expired, so it can’t be changed. Your replacement card works instead.');
  if (card.status === 'blocked') fail(409, 'CARD_BLOCKED', 'This card is blocked permanently. Use your replacement card.');
}

const listCards: Handler = (c) => {
  const u = need(c);
  return { cards: c.db.cards.filter((x) => x.userId === u.id).map(publicCard) };
};
const freezeCard: Handler = (c, { id }) => {
  const card = ownCard(c, id); cardGuard(card);
  if (card.status === 'frozen') fail(409, 'ALREADY_FROZEN', 'This card is already frozen.');
  card.status = 'frozen'; c.dirty = true;
  notify(c.db, card.userId, 'card', 'Card frozen', `Your ${card.network} card ending ${card.number.slice(-4)} is frozen. New payments will be declined until you unfreeze it.`, c.now);
  return { card: publicCard(card) };
};
const unfreezeCard: Handler = (c, { id }) => {
  const card = ownCard(c, id); cardGuard(card);
  if (card.status !== 'frozen') fail(409, 'NOT_FROZEN', 'This card isn’t frozen.');
  card.status = 'active'; c.dirty = true;
  notify(c.db, card.userId, 'card', 'Card unfrozen', `Your ${card.network} card ending ${card.number.slice(-4)} works again.`, c.now);
  return { card: publicCard(card) };
};
function cardEvent(c: Ctx, card: Card, text: string) {
  (c.db.cardEvents ||= []).unshift({ id: newRef(c.db).replace('BGS', 'CEV'), userId: card.userId, cardId: card.id, at: c.now, text });
  c.dirty = true;
}
const cardActivity: Handler = (c, { id }) => {
  const card = ownCard(c, id);
  return { events: (c.db.cardEvents || []).filter((e) => e.cardId === card.id).slice(0, 20) };
};
const luhnOk = (d: string) => { let s = 0; for (let i = 0; i < d.length; i++) { let n = +d[d.length - 1 - i]; if (i % 2) { n *= 2; if (n > 9) n -= 9; } s += n; } return s % 10 === 0; };
const listExternal: Handler = (c) => { const u = need(c); return { cards: (c.db.externalCards || []).filter((x) => x.userId === u.id) }; };
const addExternal: Handler = (c) => {
  const u = need(c); const b = c.req.body || {};
  const digits = str(b.number).replace(/\D/g, '');
  const holder = str(b.holder).trim();
  const expiry = str(b.expiry).trim();
  if (!holder) fail(400, 'REQUIRED', 'Enter the name on the card.', 'holder');
  if (digits.length !== 16) fail(400, 'CARD_NUMBER', 'Enter all 16 digits of the card number.', 'number');
  if (!luhnOk(digits)) fail(400, 'CARD_NUMBER', 'This card number isn’t valid. Check it and try again.', 'number');
  const m = /^(\d{2})\/(\d{2})$/.exec(expiry);
  const now = new Date(c.now);
  if (!m || +m[1] < 1 || +m[1] > 12) fail(400, 'EXPIRY', 'Enter the expiry date as MM/YY.', 'expiry');
  const exp = new Date(2000 + +m![2], +m![1], 0, 23, 59);
  if (exp.getTime() < now.getTime()) fail(400, 'EXPIRY', 'This card has expired.', 'expiry');
  const list = (c.db.externalCards ||= []);
  if (list.some((x) => x.userId === u.id && x.last4 === digits.slice(-4) && x.expiry === expiry)) fail(409, 'DUPLICATE', 'You’ve already added this card.', 'number');
  const card = { id: newRef(c.db).replace('BGS', 'EXT'), userId: u.id, network: digits[0] === '4' ? 'Visa' : digits[0] === '5' ? 'Mastercard' : digits[0] === '3' ? 'Amex' : 'Card', last4: digits.slice(-4), expiry, holder, nickname: str(b.nickname).trim().slice(0, 30), createdAt: c.now };
  list.push(card); c.dirty = true;
  return { card };
};

const updateLimits: Handler = (c, { id }) => {
  const card = ownCard(c, id); cardGuard(card);
  const b = c.req.body || {};
  const maxDaily = card.kind === 'credit' ? r(20000) : r(10000);
  const daily = Number(b.daily), atm = Number(b.atm);
  if (!Number.isInteger(daily) || daily < 0 || daily > maxDaily) fail(400, 'LIMIT_RANGE', `Set a daily limit between $0 and ${usd(maxDaily)}.`, 'daily');
  if (!Number.isInteger(atm) || atm < 0 || atm > r(2000) || atm % r(20) !== 0) fail(400, 'LIMIT_RANGE', 'Set an ATM limit between $0 and $2,000.00, in steps of $20.', 'atm');
  if (atm > daily) fail(400, 'ATM_OVER_DAILY', 'The ATM limit can’t be more than the daily limit.', 'atm');
  const before = card.limits;
  card.limits = { daily, atm, online: !!b.online, international: !!b.international, contactless: !!b.contactless };
  if (before.daily !== daily || before.atm !== atm) cardEvent(c, card, `Limits changed: daily ${usd(daily)}, ATM ${usd(atm)}`);
  for (const k of ['online', 'international', 'contactless'] as const) if (before[k] !== card.limits[k]) cardEvent(c, card, `${k === 'online' ? 'Online payments' : k === 'international' ? 'International use' : 'Contactless payments'} turned ${card.limits[k] ? 'on' : 'off'}`);
  c.dirty = true;
  return { card: publicCard(card) };
};
const revealStart: Handler = (c, { id }) => {
  const card = ownCard(c, id); cardGuard(card);
  return { challenge: publicChallenge(createChallenge(c, 'reveal-card', card.userId, { cardId: card.id }, maskPhone(c.user!.phone))) };
};
const revealVerify: Handler = (c) => {
  const p = useChallenge(c, str(c.req.body?.challengeId), 'reveal-card', c.req.body?.code);
  const card = ownCard(c, p.cardId);
  cardEvent(c, card, 'Card details viewed');
  return { number: card.number, cvv: card.cvv, expiry: card.expiry, holder: card.holder };
};
const reportCard: Handler = (c, { id }) => {
  const card = ownCard(c, id); cardGuard(card);
  const reason = str(c.req.body?.reason);
  if (!['lost', 'stolen', 'damaged'].includes(reason)) fail(400, 'REQUIRED', 'Tell us what happened to the card.', 'reason');
  card.status = 'blocked';
  const exp = new Date(c.now + 5 * 365 * DAY);
  let digits = card.number.slice(0, 6);
  for (let i = 0; i < 9; i++) digits += String((c.db.seq + i * 7 + card.number.charCodeAt(i + 2)) % 10);
  digits = luhnComplete(digits);
  const fresh: Card = { ...card, id: newId(c.db, 'card'), number: digits, cvv: String(100 + (c.db.seq % 900)), status: 'active', expiry: `${String(exp.getMonth() + 1).padStart(2, '0')}/${String(exp.getFullYear()).slice(2)}` };
  card.replacedBy = fresh.id;
  cardEvent(c, card, `Reported ${reason} and blocked; replaced by card ending ${fresh.number.slice(-4)}`);
  cardEvent(c, fresh, `Issued to replace card ending ${card.number.slice(-4)}`);
  c.db.cards.push(fresh); c.dirty = true;
  notify(c.db, card.userId, 'card', 'Card blocked and replaced', `We blocked your card ending ${card.number.slice(-4)} (${reason}). Your new card ending ${digits.slice(-4)} is ready to use online and will arrive in 5 to 7 days.`, c.now);
  return { blocked: publicCard(card), replacement: publicCard(fresh) };
};

/* ------------------------------------------------------------------ bills */

const billerCatalog: Handler = () => ({ billers: BILLERS });

const myBillers: Handler = (c) => {
  const u = need(c);
  return { billers: c.db.userBillers.filter((x) => x.userId === u.id).map((x) => ({ ...x, biller: BILLERS.find((b) => b.id === x.billerId) })) };
};

const addBiller: Handler = (c) => {
  const u = need(c);
  const b = c.req.body || {};
  const biller = BILLERS.find((x) => x.id === b.billerId);
  if (!biller) fail(400, 'REQUIRED', 'Choose a biller.', 'billerId');
  const consumer = str(b.consumerNumber).toUpperCase();
  if (!new RegExp(biller!.fieldPattern).test(consumer)) fail(400, 'INVALID_CONSUMER', `Enter a valid ${biller!.fieldLabel.toLowerCase()}. ${biller!.fieldHint}`, 'consumerNumber');
  if (c.db.userBillers.some((x) => x.userId === u.id && x.billerId === biller!.id && x.consumerNumber === consumer)) fail(409, 'BILLER_EXISTS', 'You’ve already added this biller.', 'consumerNumber');
  const nickname = str(b.nickname) || biller!.name;
  if (nickname.length > 30) fail(400, 'NICKNAME_TOO_LONG', 'Keep the nickname to 30 characters or fewer.', 'nickname');
  const ub = { id: newId(c.db, 'ubl'), userId: u.id, billerId: biller!.id, consumerNumber: consumer, nickname, createdAt: c.now };
  c.db.userBillers.push(ub); c.dirty = true;
  return { biller: { ...ub, biller } };
};

const removeBiller: Handler = (c, { id }) => {
  const u = need(c);
  if (!c.db.userBillers.some((x) => x.id === id && x.userId === u.id)) fail(404, 'BILLER_NOT_FOUND', 'We couldn’t find that biller.');
  c.db.userBillers = c.db.userBillers.filter((x) => x.id !== id);
  for (const p of c.db.billPayments) if (p.userBillerId === id && p.status === 'scheduled') p.status = 'canceled';
  c.dirty = true;
  return { ok: true };
};

const fetchBill: Handler = (c, { id }) => {
  const u = need(c);
  const ub = c.db.userBillers.find((x) => x.id === id && x.userId === u.id);
  if (!ub) fail(404, 'BILLER_NOT_FOUND', 'We couldn’t find that biller.');
  if (ub!.consumerNumber.endsWith('00')) fail(502, 'BILLER_UNAVAILABLE', 'The biller isn’t responding right now. Try again in a few minutes, or enter the amount yourself.');
  if (ub!.consumerNumber.endsWith('11')) return { bill: null, message: 'No bill is due right now.' };
  const since = new Date(c.now); since.setDate(1); since.setHours(0, 0, 0, 0);
  const paid = c.db.billPayments.find((p) => p.userBillerId === ub!.id && p.status === 'paid' && p.updatedAt >= since.getTime());
  if (paid) return { bill: null, message: `You paid ${usd(paid.amount)} on ${new Date(paid.updatedAt).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })}. Nothing more is due this month.`, paidPaymentId: paid.id };
  const sched = c.db.billPayments.find((p) => p.userBillerId === ub!.id && p.status === 'scheduled');
  if (sched) return { bill: null, message: `A payment of ${usd(sched.amount)} is already scheduled for ${new Date(sched.scheduledFor + 'T12:00:00').toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })}.` };
  const bill = billFor(ub!.consumerNumber, c.now);
  return { bill: { ...bill, customerName: u.name } };
};

function validatePayment(c: Ctx, b: any) {
  const u = need(c);
  const ub = c.db.userBillers.find((x) => x.id === b.userBillerId && x.userId === u.id);
  if (!ub) fail(400, 'REQUIRED', 'Choose a biller.', 'userBillerId');
  const acct = c.db.accounts.find((a) => a.id === b.accountId && a.userId === u.id);
  if (!acct) fail(400, 'REQUIRED', 'Choose an account to pay from.', 'accountId');
  const amount = parseAmount(b.amount ?? '');
  if (isNaN(amount)) fail(400, 'INVALID_AMOUNT', 'Enter an amount in dollars, like 124 or 124.50.', 'amount');
  if (amount < r(1)) fail(400, 'AMOUNT_MIN', 'Enter at least $1.', 'amount');
  if (amount > r(10000)) fail(422, 'LIMIT_BILL', 'The most you can pay in one bill payment is $10,000.00.', 'amount');
  let scheduleFor: string | undefined;
  if (b.scheduleFor) {
    scheduleFor = str(b.scheduleFor);
    const today = localDate(c.now);
    const max = localDate(c.now + 90 * DAY);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(scheduleFor) || scheduleFor <= today || scheduleFor > max) fail(400, 'INVALID_DATE', 'Choose a date between tomorrow and 90 days from now.', 'scheduleFor');
  } else if (amount > acct!.balance) {
    fail(422, 'INSUFFICIENT_FUNDS', `Not enough balance. You can pay up to ${usd(acct!.balance)} from this account.`, 'amount');
  }
  return { u, ub: ub!, acct: acct!, amount, scheduleFor, biller: BILLERS.find((x) => x.id === ub!.billerId)! };
}

const payBill: Handler = (c) => {
  const v = validatePayment(c, c.req.body || {});
  if (v.scheduleFor) {
    const p: BillPayment = { id: newId(c.db, 'pay'), userId: v.u.id, userBillerId: v.ub.id, accountId: v.acct.id, amount: v.amount, status: 'scheduled', scheduledFor: v.scheduleFor, attempts: 0, createdAt: c.now, updatedAt: c.now };
    c.db.billPayments.push(p); c.dirty = true;
    notify(c.db, v.u.id, 'bill', 'Payment scheduled', `${usd(v.amount)} to ${v.biller.name} will be paid on ${new Date(v.scheduleFor + 'T12:00:00').toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })}.`, c.now);
    return { payment: p, scheduled: true };
  }
  const ch = createChallenge(c, 'bill', v.u.id, { draft: { userBillerId: v.ub.id, accountId: v.acct.id, amount: v.amount } }, maskPhone(v.u.phone));
  return { challenge: publicChallenge(ch), review: { amount: v.amount, biller: v.biller.name, nickname: v.ub.nickname, consumerNumber: v.ub.consumerNumber, from: { name: v.acct.name, number: maskAccount(v.acct.number) } } };
};

function executePayment(c: Ctx, p: BillPayment) {
  const acct = c.db.accounts.find((a) => a.id === p.accountId)!;
  const ub = c.db.userBillers.find((x) => x.id === p.userBillerId)!;
  const biller = BILLERS.find((x) => x.id === ub.billerId)!;
  p.attempts += 1; p.updatedAt = c.now; c.dirty = true;
  const forced = c.db.config.billOutcome;
  const failNow = forced === 'failed' || (forced === 'auto' && p.amount === r(13));
  if (p.amount > acct.balance) {
    p.status = 'failed'; p.failureReason = 'Not enough balance.';
    fail(422, 'INSUFFICIENT_FUNDS', `Not enough balance. You can pay up to ${usd(acct.balance)} from this account.`, 'amount', { payment: p });
  }
  if (failNow) {
    p.status = 'failed'; p.failureReason = 'The biller did not accept the payment.';
    notify(c.db, p.userId, 'bill', 'Bill payment failed', `${usd(p.amount)} to ${biller.name} failed. No money left your account.`, c.now);
    fail(422, 'PAYMENT_FAILED', `The payment to ${biller.name} failed. No money left your account. You can try again${p.attempts < 3 ? ` (${3 - p.attempts} ${3 - p.attempts === 1 ? 'try' : 'tries'} left)` : ''}.`, undefined, { payment: p, retriesLeft: Math.max(0, 3 - p.attempts) });
  }
  acct.balance -= p.amount;
  const txn: Txn = { id: newRef(c.db), userId: p.userId, accountId: acct.id, direction: 'debit', amount: p.amount, counterparty: biller.name, category: 'Bills', method: 'Bill pay', status: 'success', remarks: ub.nickname, createdAt: c.now, balanceAfter: acct.balance };
  c.db.transactions.unshift(txn);
  p.status = 'paid'; p.txnId = txn.id; p.failureReason = undefined;
  notify(c.db, p.userId, 'bill', 'Bill paid', `${usd(p.amount)} paid to ${biller.name}. Reference ${txn.id}.`, c.now);
  return { payment: p, txn };
}

const confirmBill: Handler = (c) => {
  const u = need(c);
  const pl = useChallenge(c, str(c.req.body?.challengeId), 'bill', c.req.body?.code);
  let p: BillPayment | undefined;
  if (pl.draft) {
    p = { id: newId(c.db, 'pay'), userId: u.id, userBillerId: pl.draft.userBillerId, accountId: pl.draft.accountId, amount: pl.draft.amount, status: 'failed', attempts: 0, createdAt: c.now, updatedAt: c.now };
    c.db.billPayments.push(p);
  } else {
    p = c.db.billPayments.find((x) => x.id === pl.paymentId && x.userId === u.id);
    if (p && p.status !== 'failed') fail(409, 'NOT_RETRYABLE', 'This payment has already gone through. Check your bill history.');
    if (p && p.attempts >= 3) fail(409, 'RETRY_LIMIT', 'This payment has failed 3 times. Start a new payment or contact support.');
  }
  if (!p) fail(404, 'PAYMENT_NOT_FOUND', 'We couldn’t find that payment.');
  if (!c.db.userBillers.some((x) => x.id === p!.userBillerId)) fail(409, 'BILLER_REMOVED', 'You removed this biller, so this payment can’t be tried again. Add the biller again to pay.');
  return executePayment(c, p!);
};

const retryBill: Handler = (c, { id }) => {
  const u = need(c);
  const p = c.db.billPayments.find((x) => x.id === id && x.userId === u.id);
  if (!p) fail(404, 'PAYMENT_NOT_FOUND', 'We couldn’t find that payment.');
  if (p!.status !== 'failed') fail(409, 'NOT_RETRYABLE', 'Only failed payments can be tried again.');
  if (p!.attempts >= 3) fail(409, 'RETRY_LIMIT', 'This payment has failed 3 times. Start a new payment or contact support.');
  if (!c.db.userBillers.some((x) => x.id === p!.userBillerId)) fail(409, 'BILLER_REMOVED', 'You removed this biller, so this payment can’t be tried again. Add the biller again to pay.');
  const ch = createChallenge(c, 'bill', u.id, { paymentId: p!.id }, maskPhone(u.phone));
  return { challenge: publicChallenge(ch) };
};

const retryFailedPayments: Handler = (c) => {
  const u = need(c);
  const due = c.db.billPayments.filter((p) => p.userId === u.id && p.status !== 'scheduled' && p.status !== 'canceled' && p.attempts < 3 && c.now - p.updatedAt < DAY && c.db.userBillers.some((x) => x.id === p.userBillerId));
  let paid = 0, failed = 0;
  for (const p of due) {
    try { executePayment(c, p); paid += 1; } catch { failed += 1; }
  }
  c.dirty = true;
  return { tried: due.length, paid, failed };
};

const listPayments: Handler = (c) => {
  const u = need(c);
  return {
    payments: c.db.billPayments.filter((p) => p.userId === u.id).sort((a, b) => b.updatedAt - a.updatedAt).map((p) => {
      const ub = c.db.userBillers.find((x) => x.id === p.userBillerId);
      return { ...p, nickname: ub?.nickname || 'Removed biller', billerName: BILLERS.find((b) => b.id === ub?.billerId)?.name || '' };
    }),
  };
};

const cancelPayment: Handler = (c, { id }) => {
  const u = need(c);
  const p = c.db.billPayments.find((x) => x.id === id && x.userId === u.id);
  if (!p) fail(404, 'PAYMENT_NOT_FOUND', 'We couldn’t find that payment.');
  if (p!.status !== 'scheduled') fail(409, 'NOT_CANCELLABLE', 'Only scheduled payments can be canceled.');
  p!.status = 'canceled'; p!.updatedAt = c.now; c.dirty = true;
  return { payment: p };
};

/* ------------------------------------------------------------------ statements */

const statementMonths: Handler = (c, { accountId }) => {
  const a = ownAccount(c, accountId);
  const months: { month: string; count: number; partial: boolean }[] = [];
  const start = new Date(a.openedAt); start.setDate(1); start.setHours(0, 0, 0, 0);
  const end = new Date(c.now);
  const cur = new Date(end.getFullYear(), end.getMonth(), 1);
  for (let d = new Date(cur); d >= start && months.length < 24; d.setMonth(d.getMonth() - 1)) {
    const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`;
    const next = new Date(d.getFullYear(), d.getMonth() + 1, 1).getTime();
    months.push({ month: key, partial: next > c.now, count: c.db.transactions.filter((t) => t.accountId === a.id && t.createdAt >= d.getTime() && t.createdAt < next).length });
  }
  return { account: { id: a.id, name: a.name, number: maskAccount(a.number) }, months };
};

const statement: Handler = (c, { accountId, month }) => {
  const a = ownAccount(c, accountId);
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)) fail(400, 'INVALID_MONTH', 'Choose a month.');
  const [y, m] = month.split('-').map(Number);
  const from = Date.UTC(y, m - 1, 1), to = Date.UTC(y, m, 1);
  const effect = (t: Txn) => (t.status !== 'failed' ? (t.direction === 'credit' ? t.amount : -t.amount) : 0);
  const all = c.db.transactions.filter((t) => t.accountId === a.id);
  const after = all.filter((t) => t.createdAt >= to).reduce((s, t) => s + effect(t), 0);
  const rows = all.filter((t) => t.createdAt >= from && t.createdAt < to).sort((p, q) => p.createdAt - q.createdAt);
  const closing = a.balance - after;
  const opening = closing - rows.reduce((s, t) => s + effect(t), 0);
  return {
    account: { name: a.name, number: a.number, routing: a.routing, branch: a.branch }, holder: c.user!.name, address: c.user!.address, month,
    opening, closing, totalIn: rows.filter((t) => t.direction === 'credit' && effect(t)).reduce((s, t) => s + t.amount, 0),
    totalOut: Math.floor(rows.filter((t) => t.direction === 'debit' && effect(t)).reduce((s, t) => s + t.amount / 100, 0) * 100), rows, generatedAt: c.now,
  };
};

/* ------------------------------------------------------------------ notifications & support */

const listNotifs: Handler = (c) => {
  const u = need(c);
  const items = c.db.notifications.filter((n) => n.userId === u.id).sort((a, b) => b.createdAt - a.createdAt).slice(0, 100);
  return { notifications: items, unread: items.filter((n) => !n.read).length };
};
const readNotif: Handler = (c, { id }) => {
  const u = need(c);
  const n = c.db.notifications.find((x) => x.id === id && x.userId === u.id);
  if (n) { n.read = true; c.dirty = true; }
  return { ok: true };
};
const readAll: Handler = (c) => {
  const u = need(c);
  for (const n of c.db.notifications) if (n.userId === u.id) n.read = true;
  c.dirty = true;
  return { ok: true };
};

const listTickets: Handler = (c) => {
  const u = need(c);
  return { tickets: c.db.tickets.filter((t) => t.userId === u.id).sort((a, b) => b.updatedAt - a.updatedAt) };
};
const getTicket: Handler = (c, { id }) => {
  const u = need(c);
  const t = c.db.tickets.find((x) => x.id === id && x.userId === u.id);
  if (!t) fail(404, 'TICKET_NOT_FOUND', 'We couldn’t find that request.');
  return { ticket: t };
};
const createTicket: Handler = (c) => {
  const u = need(c);
  const subject = str(c.req.body?.subject), category = str(c.req.body?.category), message = str(c.req.body?.message);
  if (subject.length < 5 || subject.length > 100) fail(400, 'INVALID_SUBJECT', 'Write a subject between 5 and 100 characters.', 'subject');
  if (!['Account', 'Transfers', 'Cards', 'Bills', 'Other'].includes(category)) fail(400, 'REQUIRED', 'Choose a topic.', 'category');
  if (message.length < 10 || message.length > 2000) fail(400, 'INVALID_MESSAGE', 'Describe the problem in 10 to 2,000 characters.', 'message');
  let reference: string | undefined; let found: Txn | undefined;
  if (category === 'Transfers') {
    reference = str(c.req.body?.reference).trim().toUpperCase();
    if (!reference) fail(400, 'REQUIRED', 'Enter the transfer reference from your receipt.', 'reference');
    found = c.db.transactions.find((t) => t.userId === u.id && t.id === reference && t.direction === 'debit' && (t.category === 'Transfer' || t.category === 'Own transfer'));
    if (!found) fail(400, 'REFERENCE_NOT_FOUND', 'We couldn’t find a transfer with that reference. It starts with BGS and is on your receipt.', 'reference');
  }
  const n = c.db.tickets.length + 1;
  const t = { id: 'TKT-' + String(n).padStart(3, '0'), userId: u.id, subject, category, reference, status: 'open' as const, createdAt: c.now, updatedAt: c.now,
    messages: [{ from: 'user' as const, text: message, at: c.now }, { from: 'agent' as const, text: `Thanks, ${u.name.split(' ')[0]}. We’ve received your request and will reply within 1 working day. Your reference is TKT-${String(n).padStart(3, '0')}.${found ? ` We’re looking at transfer ${found.id}: ${usd(found.amount)} to ${found.counterparty.replace(/^To /, '')}, ${found.status === 'success' ? 'completed' : found.status}.` : ''}`, at: c.now + 1000 }] };
  c.db.tickets.push(t); c.dirty = true;
  notify(c.db, u.id, 'support', 'Support request received', `We’ll reply to “${subject}” within 1 working day.`, c.now);
  return { ticket: t };
};
const replyTicket: Handler = (c, { id }) => {
  const u = need(c);
  const t = c.db.tickets.find((x) => x.id === id && x.userId === u.id);
  if (!t) fail(404, 'TICKET_NOT_FOUND', 'We couldn’t find that request.');
  const text = str(c.req.body?.text);
  if (text.length < 2 || text.length > 2000) fail(400, 'INVALID_MESSAGE', 'Write a reply between 2 and 2,000 characters.', 'text');
  t!.messages.push({ from: 'user', text, at: c.now });
  if (t!.status === 'resolved') t!.status = 'open';
  t!.updatedAt = c.now; c.dirty = true;
  return { ticket: t };
};
const resolveTicket: Handler = (c, { id }) => {
  const u = need(c);
  const t = c.db.tickets.find((x) => x.id === id && x.userId === u.id);
  if (!t) fail(404, 'TICKET_NOT_FOUND', 'We couldn’t find that request.');
  t!.status = 'resolved'; t!.updatedAt = c.now; c.dirty = true;
  return { ticket: t };
};

const dashboard: Handler = (c) => {
  const u = need(c);
  const accounts = listAccounts(c, {}).accounts;
  const recent = c.db.transactions.filter((t) => t.userId === u.id).slice(0, 6);
  const upcoming = listPayments(c, {}).payments.filter((p: any) => p.status === 'scheduled').slice(0, 3);
  const cards = c.db.cards.filter((x) => x.userId === u.id).map(publicCard);
  const total = accounts.reduce((s: number, a: any) => s + a.balance, 0);
  // Last 30 days: daily closing balance (walking back from today) and spending by category.
  const mine = c.db.transactions.filter((t) => t.userId === u.id && t.status !== 'failed');
  const effect = (t: Txn) => (t.direction === 'credit' ? t.amount : -t.amount);
  const dayEnd = startOfToday(c.now) + DAY;
  const trend: { date: string; balance: number }[] = [];
  let bal = total;
  for (let i = 0; i < 30; i++) {
    const end = dayEnd - i * DAY;
    trend.unshift({ date: localDate(end - 1), balance: bal });
    bal -= mine.filter((t) => t.createdAt >= end - DAY && t.createdAt < end && !t.category.startsWith('Own')).reduce((s, t) => s + effect(t), 0);
  }
  const since = dayEnd - 30 * DAY;
  const window = mine.filter((t) => t.createdAt >= since && t.category !== 'Own transfer');
  const spendMap: Record<string, number> = {};
  const spendWindow = c.db.transactions.filter((t) => t.userId === u.id && t.createdAt >= since && t.category !== 'Own transfer');
  for (const t of spendWindow) if (t.direction === 'debit') spendMap[t.category] = (spendMap[t.category] || 0) + t.amount;
  const spend = Object.entries(spendMap).map(([category, amount]) => ({ category, amount })).sort((a, b) => b.amount - a.amount);
  const moneyIn = window.filter((t) => t.direction === 'credit').reduce((s, t) => s + t.amount, 0);
  const moneyOut = window.filter((t) => t.direction === 'debit').reduce((s, t) => s + t.amount, 0);
  return { accounts, recent, upcoming, cards, total, trend, spend, moneyIn, moneyOut, unread: c.db.notifications.filter((n) => n.userId === u.id && !n.read).length };
};

/* ------------------------------------------------------------------ playground */

const pgState: Handler = (c) => ({
  config: c.db.config,
  users: c.db.users.map((u) => ({ id: u.id, email: u.email, name: u.name, locked: u.lockedUntil > c.now, perTxnLimit: u.perTxnLimit, dailyLimit: u.dailyLimit })),
  accounts: c.db.accounts.map((a) => ({ id: a.id, userId: a.userId, name: a.name, number: maskAccount(a.number), balance: a.balance })),
  sessions: c.db.sessions.map((s) => ({ userId: s.userId, lastActive: s.lastActive })),
  log: c.db.log.slice(0, 100),
});
const pgConfig: Handler = (c) => {
  const b = c.req.body || {};
  const cfg = c.db.config;
  if (b.latencyMs !== undefined) cfg.latencyMs = Math.min(10000, Math.max(0, Number(b.latencyMs) || 0));
  if (b.failNextCalls !== undefined) cfg.failNextCalls = Math.min(20, Math.max(0, Number(b.failNextCalls) || 0));
  if (b.failAllCalls !== undefined) cfg.failAllCalls = !!b.failAllCalls;
  for (const k of ['transferOutcome', 'billOutcome'] as const) if (['auto', 'success', 'failed', 'pending', 'reversed'].includes(b[k])) cfg[k] = b[k];
  if (b.idleMinutes !== undefined) cfg.idleMinutes = Math.min(120, Math.max(1, Number(b.idleMinutes) || 10));
  c.dirty = true;
  return { config: cfg };
};
const pgLoginAs: Handler = (c) => {
  const u = c.db.users.find((x) => x.id === c.req.body?.userId);
  if (!u) fail(404, 'USER_NOT_FOUND', 'No such test user.');
  return startSession(c, u!);
};
const pgBalance: Handler = (c) => {
  const a = c.db.accounts.find((x) => x.id === c.req.body?.accountId);
  if (!a) fail(404, 'ACCOUNT_NOT_FOUND', 'No such account.');
  const amount = parseAmount(c.req.body?.amount ?? '');
  if (isNaN(amount)) fail(400, 'INVALID_AMOUNT', 'Enter an amount in dollars.', 'amount');
  const diff = amount - a!.balance;
  a!.balance = amount; c.dirty = true;
  // Record the change as a transaction so history, monthly in/out and the balance chart stay consistent.
  if (diff !== 0) {
    c.db.transactions.unshift({
      id: newRef(c.db), userId: a!.userId, accountId: a!.id, direction: diff > 0 ? 'credit' : 'debit', amount: Math.abs(diff),
      counterparty: diff > 0 ? 'Deposit' : 'Balance adjustment', category: diff > 0 ? 'Deposit' : 'Adjustment', method: 'Internal', status: 'success',
      remarks: diff > 0 ? 'Deposit' : 'Balance adjustment', createdAt: c.now, balanceAfter: amount,
    });
  }
  return { account: a };
};
const pgLimits: Handler = (c) => {
  const u = c.db.users.find((x) => x.id === c.req.body?.userId);
  if (!u) fail(404, 'USER_NOT_FOUND', 'No such test user.');
  const per = parseAmount(c.req.body?.perTxnLimit ?? ''), daily = parseAmount(c.req.body?.dailyLimit ?? '');
  if (isNaN(per) || isNaN(daily) || per < r(1) || daily < r(1)) fail(400, 'INVALID_AMOUNT', 'Enter both limits in dollars.');
  u!.perTxnLimit = per; u!.dailyLimit = daily; c.dirty = true;
  return { ok: true };
};
const pgLock: Handler = (c) => {
  const u = c.db.users.find((x) => x.id === c.req.body?.userId);
  if (!u) fail(404, 'USER_NOT_FOUND', 'No such test user.');
  u!.lockedUntil = c.req.body?.locked ? c.now + LOCK_MS : 0; u!.failedLogins = c.req.body?.locked ? 3 : 0; c.dirty = true;
  return { ok: true };
};
const pgExpire: Handler = (c) => { for (const s of c.db.sessions) s.lastActive = 0; c.dirty = true; return { ok: true }; };
const pgClearLog: Handler = (c) => { c.db.log = []; c.dirty = true; return { ok: true }; };
const pgScenario: Handler = (c) => {
  const name = str(c.req.body?.name);
  const scenarios: Record<string, () => void> = {
    'everything-failing': () => Object.assign(c.db.config, { transferOutcome: 'failed', billOutcome: 'failed', latencyMs: 1500 }),
    'slow-network': () => Object.assign(c.db.config, { latencyMs: 3000 }),
    'all-pending': () => Object.assign(c.db.config, { transferOutcome: 'pending' }),
    'healthy': () => Object.assign(c.db.config, { ...DEFAULT_CONFIG }),
  };
  if (!scenarios[name]) fail(404, 'NO_SCENARIO', 'No such scenario.');
  scenarios[name](); c.dirty = true;
  return { config: c.db.config };
};

/* ------------------------------------------------------------------ router */

const routes: [string, RegExp, Handler, boolean][] = [];
function route(method: string, pattern: string, h: Handler, open = false) {
  const keys: string[] = [];
  const rx = new RegExp('^' + pattern.replace(/:(\w+)/g, (_, k) => { keys.push(k); return '([^/]+)'; }) + '$');
  routes.push([method, rx, (c, _p) => h(c, Object.fromEntries((c.req.path.match(rx) || []).slice(1).map((v, i) => [keys[i], decodeURIComponent(v)]))), open]);
}

route('POST', '/auth/login', login, true);
route('POST', '/auth/login/verify', loginVerify, true);
route('POST', '/auth/logout', logout, true);
route('POST', '/auth/check-email', checkEmail, true);
route('POST', '/auth/register', registerStart, true);
route('POST', '/auth/register/verify', registerVerify, true);
route('POST', '/auth/forgot', forgotStart, true);
route('POST', '/auth/forgot/verify', forgotVerify, true);
route('POST', '/auth/reset', resetPassword, true);
route('POST', '/otp/resend', resendOtp, true);
route('GET', '/me', getMe);
route('PATCH', '/me', updateMe);
route('POST', '/me/contact', contactStart);
route('POST', '/me/contact/verify', contactVerify);
route('POST', '/me/password', changePassword);
route('PATCH', '/me/prefs', updatePrefs);
route('POST', '/me/sign-out-all', signOutAll);
route('GET', '/dashboard', dashboard);
route('GET', '/accounts', listAccounts);
route('GET', '/accounts/:id', getAccount);
route('GET', '/transactions', listTxns);
route('GET', '/transactions/export', exportTxns);
route('GET', '/transactions/:id', getTxn);
route('POST', '/transfers', prepareTransfer);
route('POST', '/transfers/confirm', confirmTransfer);
route('GET', '/recipients', listBens);
route('POST', '/recipients', addBen);
route('POST', '/recipients/verify', verifyBen);
route('POST', '/recipients/:id/verify', startVerifyBen);
route('PATCH', '/recipients/:id', updateBen);
route('DELETE', '/recipients/:id', deleteBen);
route('GET', '/routing/:code', lookupRouting);
route('GET', '/cards', listCards);
route('POST', '/cards/reveal/verify', revealVerify);
route('GET', '/cards/external', listExternal);
route('POST', '/cards/external', addExternal);
route('GET', '/cards/:id/activity', cardActivity);
route('POST', '/cards/:id/freeze', freezeCard);
route('POST', '/cards/:id/unfreeze', unfreezeCard);
route('PUT', '/cards/:id/limits', updateLimits);
route('POST', '/cards/:id/reveal', revealStart);
route('POST', '/cards/:id/report', reportCard);
route('GET', '/billers/catalog', billerCatalog, true);
route('GET', '/billers', myBillers);
route('POST', '/billers', addBiller);
route('DELETE', '/billers/:id', removeBiller);
route('GET', '/billers/:id/bill', fetchBill);
route('POST', '/bills/pay', payBill);
route('POST', '/bills/confirm', confirmBill);
route('GET', '/bills/payments', listPayments);
route('POST', '/bills/payments/retry-failed', retryFailedPayments);
route('POST', '/bills/payments/:id/retry', retryBill);
route('POST', '/bills/payments/:id/cancel', cancelPayment);
route('GET', '/statements/:accountId', statementMonths);
route('GET', '/statements/:accountId/:month', statement);
route('GET', '/notifications', listNotifs);
route('POST', '/notifications/read-all', readAll);
route('POST', '/notifications/:id/read', readNotif);
route('GET', '/tickets', listTickets);
route('POST', '/tickets', createTicket);
route('GET', '/tickets/:id', getTicket);
route('POST', '/tickets/:id/messages', replyTicket);
route('POST', '/tickets/:id/resolve', resolveTicket);
route('GET', '/playground/state', pgState, true);
route('PUT', '/playground/config', pgConfig, true);
route('POST', '/playground/login-as', pgLoginAs, true);
route('POST', '/playground/balance', pgBalance, true);
route('POST', '/playground/limits', pgLimits, true);
route('POST', '/playground/lock', pgLock, true);
route('POST', '/playground/expire-session', pgExpire, true);
route('POST', '/playground/scenario', pgScenario, true);
route('DELETE', '/playground/log', pgClearLog, true);

const sleep = (ms: number) => new Promise((res) => setTimeout(res, ms));

/** The whole backend: one request in, one response out. Shared by the service worker and the in-page fallback. */
export async function handle(req: ApiRequest): Promise<ApiResponse> {
  const started = Date.now();
  const isPlayground = req.path.startsWith('/playground');

  if (req.method === 'POST' && req.path === '/playground/reset') {
    return serial(async () => {
      const fresh = createSeed();
      await saveDb(fresh);
      return { status: 200, body: { data: { ok: true } } };
    });
  }

  let delay = 0;
  const res = await serial(async (): Promise<ApiResponse> => {
    const db = await loadDb();
    const c: Ctx = { db, req, now: Date.now(), dirty: false };
    let out: ApiResponse;
    try {
      if (processDue(db, c.now)) c.dirty = true;
      if (!isPlayground) {
        delay = db.config.latencyMs + (req.method === 'GET' ? 250 : 450);
        if (db.config.failAllCalls || db.config.failNextCalls > 0) {
          if (db.config.failNextCalls > 0) db.config.failNextCalls -= 1;
          c.dirty = true;
          out = { status: 0, body: null, networkError: true };
          db.log.unshift({ at: c.now, method: req.method, path: req.path, status: 0, ms: 0, code: 'NETWORK' });
          db.log = db.log.slice(0, 200);
          await saveDb(db);
          return out;
        }
      }
      const match = routes.find(([m, rx]) => m === req.method && rx.test(req.path));
      if (!match) fail(404, 'NOT_FOUND', 'This page or action doesn’t exist.');
      const [, , h, open] = match!;
      if (req.token) {
        const s = db.sessions.find((x) => x.token === req.token);
        if (s) {
          if (c.now - s.lastActive > db.config.idleMinutes * MIN) {
            // Open routes (sign-in, playground) ignore an idle session; the next protected call reports the expiry.
            if (!open) {
              db.sessions = db.sessions.filter((x) => x !== s); c.dirty = true;
              fail(401, 'SESSION_EXPIRED', `Your session expired after ${db.config.idleMinutes} minutes of inactivity. Sign in again.`);
            }
          } else {
            s.lastActive = c.now; c.dirty = true;
            c.user = db.users.find((u) => u.id === s.userId);
          }
        } else if (!open) fail(401, 'SESSION_EXPIRED', 'Your session has ended. Sign in again.');
      } else if (!open) fail(401, 'UNAUTHENTICATED', 'Sign in to continue.');
      const data = await match![2](c, {});
      delay += c.extraMs || 0;
      out = { status: req.method === 'POST' && /^\/(recipients|billers|tickets)$/.test(req.path) ? 201 : 200, body: { data } };
    } catch (e) {
      if (e instanceof HttpError) out = { status: e.status, body: { error: { code: e.code, message: e.message, field: e.field, data: e.data } } };
      else { console.error(e); out = { status: 500, body: { error: { code: 'SERVER_ERROR', message: 'Something went wrong on our side. Please try again.' } } }; }
    }
    if (!isPlayground || req.method !== 'GET') {
      db.log.unshift({ at: c.now, method: req.method, path: req.path, status: out.status, ms: delay, code: out.body?.error?.code });
      db.log = db.log.slice(0, 200);
      c.dirty = true;
    }
    if (c.dirty) await saveDb(db);
    return out;
  });
  const wait = delay - (Date.now() - started);
  if (wait > 0) await sleep(wait);
  return res;
}
