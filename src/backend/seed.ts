// Deterministic seed data. Same input, same bank, every time: tests can hard-code these values.
import type { Account, Recipient, BillPayment, Biller, Card, DB, Notification, Ticket, Txn, User, UserBiller, PlaygroundConfig } from './types';

export const SEED_VERSION = 8;
/** Every seeded record is dated relative to this fixed moment: Dec 1, 2026, 10:00 a.m. Eastern. */
export const SEED_NOW = Date.UTC(2026, 11, 1, 15, 0, 0);
const DAY = 86_400_000;
export const DEMO_PASSWORD = 'Test@1234';

export const DEFAULT_CONFIG: PlaygroundConfig = {
  latencyMs: 0,
  failNextCalls: 0,
  failAllCalls: false,
  transferOutcome: 'auto',
  billOutcome: 'auto',
  idleMinutes: 10,
};

const r = (dollars: number) => Math.round(dollars * 100);

function mulberry32(seed: number) {
  return function () {
    seed |= 0; seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Fictional banks keyed by their (checksum-valid) ABA routing numbers. */
export const BANKS: Record<string, string> = {
  '112000134': 'Bug Syndicate',
  '221000423': 'Null Pointer Bank',
  '031000778': 'Heisenbug Credit Union',
  '071000880': 'Flaky Federal Bank',
  '122000409': 'Edge Case Bank',
};
export const BOB_ROUTING = '112000134';

export const BILLERS: Biller[] = [
  { id: 'volt', name: 'Volt Power Company', category: 'electricity', fieldLabel: 'Account number', fieldPattern: '^\\d{10}$', fieldHint: '10 digits, at the top of your bill.' },
  { id: 'aqua', name: 'Aqua City Water', category: 'water', fieldLabel: 'Account number', fieldPattern: '^\\d{8}$', fieldHint: '8 digits.' },
  { id: 'ping', name: 'Ping Wireless', category: 'mobile', fieldLabel: 'Mobile number', fieldPattern: '^[2-9]\\d{2}[2-9]\\d{6}$', fieldHint: '10-digit US mobile number.' },
  { id: 'byte', name: 'Byte Internet', category: 'broadband', fieldLabel: 'Account number', fieldPattern: '^BI\\d{8}$', fieldHint: 'BI followed by 8 digits, like BI12345678.' },
  { id: 'flame', name: 'FlameGas', category: 'gas', fieldLabel: 'Account number', fieldPattern: '^\\d{12}$', fieldHint: '12 digits.' },
  { id: 'skybox', name: 'SkyBox TV', category: 'dth', fieldLabel: 'Account number', fieldPattern: '^\\d{11}$', fieldHint: '11 digits, on your bill.' },
];

type Merchant = [name: string, category: string, method: string, min: number, max: number];
const SPEND: Merchant[] = [
  ['Corner Cafe', 'Food & drink', 'Debit card', 4, 18],
  ['Green Grocers', 'Groceries', 'Debit card', 22, 180],
  ['Transit card reload', 'Transport', 'Debit card', 20, 80],
  ['City Pharmacy', 'Health', 'Debit card', 8, 95],
  ['Bookworm Books', 'Shopping', 'Debit card', 12, 70],
  ['Fuel Stop', 'Transport', 'Debit card', 30, 75],
  ['Cinema Plex', 'Entertainment', 'Debit card', 14, 48],
  ['Quick Rides', 'Transport', 'Debit card', 9, 42],
  ['Home Goods Mart', 'Shopping', 'Debit card', 18, 240],
  ['Spice Route Kitchen', 'Food & drink', 'Debit card', 24, 110],
  ['ATM withdrawal', 'Cash', 'ATM', 20, 300],
];

interface Profile {
  user: Omit<User, 'failedLogins' | 'lockedUntil' | 'perTxnLimit' | 'dailyLimit' | 'prefs' | 'createdAt' | 'password'> & Partial<User>;
  accounts: { type: 'savings' | 'checking'; balance: number; number: string }[];
  txns: number;
  days: number;
  salary?: [string, number];
  seed: number;
  extras?: (ctx: Ctx) => void;
}

interface Ctx { db: DB; user: User; accounts: Account[]; rng: () => number; ref: () => string; id: (p: string) => string; }

const PROFILES: Profile[] = [
  {
    user: { id: 'u_avery', email: 'avery@bugsyndicate.test', name: 'Avery Johnson', phone: '4155550142', dob: '1991-04-12', ssn: '123-45-6789', address: '1428 Elm Street, Apt 3B, San Francisco, CA 94110' },
    accounts: [{ type: 'checking', balance: r(6850), number: '4002100004217' }, { type: 'savings', balance: r(24500), number: '4002200008830' }],
    txns: 140, days: 180, salary: ['Payroll, Acme Labs', 5850], seed: 11,
  },
  {
    user: { id: 'u_nina', email: 'nina@bugsyndicate.test', name: 'Nina Brooks', phone: '5125550188', dob: '2001-09-23', ssn: '234-56-7890', address: '77 Lakeview Drive, Austin, TX 78701' },
    accounts: [{ type: 'checking', balance: 0, number: '4002100006104' }],
    txns: 0, days: 0, seed: 22,
  },
  {
    user: { id: 'u_leo', email: 'leo@bugsyndicate.test', name: 'Leo Martinez', phone: '3055550199', dob: '1987-02-03', ssn: '345-67-8901', address: '33 Ocean Avenue, Miami, FL 33139', lockedUntil: Date.UTC(2100, 0, 1), failedLogins: 3 },
    accounts: [{ type: 'checking', balance: r(3200), number: '4002100007751' }],
    txns: 30, days: 60, salary: ['Payroll, Coastline Hotels', 3400], seed: 33,
  },
  {
    user: { id: 'u_paige', email: 'paige@bugsyndicate.test', name: 'Paige Sullivan', phone: '2125550123', dob: '1984-11-30', ssn: '456-78-9012', address: '501 West 72nd Street, Apt 12A, New York, NY 10023', dailyLimit: r(50000), perTxnLimit: r(25000) },
    accounts: [{ type: 'checking', balance: r(48200), number: '4002100009902' }, { type: 'savings', balance: r(132500), number: '4002200003318' }],
    txns: 540, days: 365, salary: ['Payroll, Northstar Capital', 14200], seed: 44,
  },
  {
    user: { id: 'u_owen', email: 'owen@bugsyndicate.test', name: 'Owen Carter', phone: '3125550177', dob: '1996-06-18', ssn: '567-89-0123', address: '18 Market Lane, Chicago, IL 60607' },
    accounts: [{ type: 'checking', balance: r(84.75), number: '4002100003366' }],
    txns: 40, days: 90, seed: 55,
  },
];

export function createSeed(): DB {
  const db: DB = {
    version: SEED_VERSION, seq: 1000, users: [], accounts: [], transactions: [], recipients: [], cards: [],
    userBillers: [], billPayments: [], notifications: [], tickets: [], challenges: [], sessions: [],
    config: { ...DEFAULT_CONFIG }, log: [],
  };
  let refSeq = 10_000_000;
  const ref = () => 'BGS' + (refSeq++);
  const idSeq: Record<string, number> = {};
  const id = (p: string) => { idSeq[p] = (idSeq[p] || 0) + 1; return `${p}_${String(idSeq[p]).padStart(3, '0')}`; };

  for (const p of PROFILES) {
    const rng = mulberry32(p.seed);
    const user: User = {
      failedLogins: 0, lockedUntil: 0, perTxnLimit: r(5000), dailyLimit: r(10000),
      prefs: { theme: 'light', emailAlerts: true, smsAlerts: true, marketing: false, loginOtp: true },
      createdAt: SEED_NOW - (p.days + 30) * DAY, password: DEMO_PASSWORD,
      ...p.user,
    } as User;
    db.users.push(user);
    const accounts: Account[] = p.accounts.map((a) => ({
      id: id('acc'), userId: user.id, type: a.type, name: a.type === 'savings' ? 'Savings' : 'Checking',
      number: a.number, routing: BOB_ROUTING, branch: 'Bug Syndicate, ' + user.address.split(',').slice(-2).join(',').trim().replace(/\s\d{5}$/, ''),
      balance: a.balance, status: 'active', openedAt: user.createdAt,
    }));
    db.accounts.push(...accounts);
    const ctx: Ctx = { db, user, accounts, rng, ref, id };
    seedRecipients(ctx);
    if (p.txns) seedTransactions(ctx, p);
    if (user.id === 'u_paige') seedAddressBook(ctx);
    seedCards(ctx);
    seedBills(ctx);
    seedNotifications(ctx);
  }
  seedTickets(db, id);
  db.transactions.sort((a, b) => b.createdAt - a.createdAt);
  return db;
}

const RECIPS: Record<string, [string, string, string, string, boolean][]> = {
  u_avery: [['Jordan Lee', 'Jordan', '601200001234', '112000134', true], ['Sam Rivera', 'Sam', '330011224455', '221000423', true], ['Maple Court Apartments', 'Landlord', '778899001122', '031000778', true]],
  u_leo: [['Rosa Martinez', 'Mom', '601200005566', '112000134', true]],
  u_paige: [['Ethan Sullivan', 'Ethan', '601200007788', '112000134', true], ['Westside Co-op Board', 'HOA', '440055667788', '071000880', true], ['Dr. Laura Chen', 'Dentist', '990011223344', '122000409', true], ['Marcus Bell', 'Marcus', '330099887766', '221000423', true]],
  u_owen: [['Diego Ramos', 'Diego', '601200009911', '112000134', true], ['Mia Thompson', 'Mia', '445566778899', '031000778', false]],
};

// Paige keeps a long address book (60 extra people), added after her history so seeded amounts don't move.
const ADDRESS_BOOK = ["Aaron Dawson", "Bianca Kim", "Caleb Reyes", "Dana Young", "Elena Fischer", "Felix Morgan", "Grace Turner", "Hector Abbott", "Iris Hughes", "Jonah Ortiz", "Kira Vance", "Liam Castillo", "Maya Jensen", "Nolan Quintero", "Olivia Xu", "Priya Ellis", "Quinn Lopez", "Rafael Shah", "Sofia Zimmer", "Tariq Garcia", "Uma Nguyen", "Victor Usman", "Wendy Brooks", "Xavier Ibarra", "Yara Patel", "Zane Walsh", "Aaron Dawson", "Bianca Kim", "Caleb Reyes", "Dana Young", "Elena Fischer", "Felix Morgan", "Grace Turner", "Hector Abbott", "Iris Hughes", "Jonah Ortiz", "Kira Vance", "Liam Castillo", "Maya Jensen", "Nolan Quintero", "Olivia Xu", "Priya Ellis", "Quinn Lopez", "Rafael Shah", "Sofia Zimmer", "Tariq Garcia", "Uma Nguyen", "Victor Usman", "Wendy Brooks", "Xavier Ibarra", "Yara Patel", "Zane Walsh", "Aaron Dawson", "Bianca Kim", "Caleb Reyes", "Dana Young", "Elena Fischer", "Felix Morgan", "Grace Turner", "Hector Abbott"];
function seedAddressBook({ db, user }: Ctx) {
  const routings = Object.keys(BANKS);
  ADDRESS_BOOK.forEach((name, i) => {
    const routing = routings[i % routings.length];
    db.recipients.push({ id: `rcp_p${String(i + 1).padStart(2, '0')}`, userId: user.id, name, nickname: name.split(' ')[0], accountNumber: String(700100000000 + i * 7919), routing, bank: BANKS[routing], verified: true, createdAt: user.createdAt + (10 + i) * DAY });
  });
}

function seedRecipients({ db, user, id }: Ctx) {
  for (const [name, nickname, acct, routing, verified] of RECIPS[user.id] || []) {
    db.recipients.push({ id: id('rcp'), userId: user.id, name, nickname, accountNumber: acct, routing, bank: BANKS[routing], verified, createdAt: user.createdAt + 5 * DAY });
  }
}

function seedTransactions(ctx: Ctx, p: Profile) {
  const { db, user, accounts, rng, ref } = ctx;
  const pick = <T,>(xs: T[]) => xs[Math.floor(rng() * xs.length)];
  const between = (min: number, max: number, category = '') => {
    if (min === max) return r(min);
    const v = min + rng() * (max - min);
    return category === 'Cash' ? r(Math.round(v / 20) * 20) : r(Math.round(v * 100) / 100);
  };
  const out: Txn[] = [];
  const recips = db.recipients.filter((b) => b.userId === user.id);
  const main = accounts[0];
  const push = (t: Omit<Txn, 'id' | 'userId' | 'remarks'> & { remarks?: string }) => out.push({ id: '', userId: user.id, remarks: '', ...t });

  // Twice-monthly pay and monthly rent anchors
  for (let m = 0; m * 30 < p.days; m++) {
    const at = SEED_NOW - (m * 30 + 0.6) * DAY;
    if (p.salary) {
      push({ accountId: main.id, direction: 'credit', amount: r(p.salary[1] / 2), counterparty: p.salary[0], category: 'Income', method: 'Direct deposit', status: 'success', createdAt: at, remarks: 'Paycheck' });
      push({ accountId: main.id, direction: 'credit', amount: r(p.salary[1] / 2), counterparty: p.salary[0], category: 'Income', method: 'Direct deposit', status: 'success', createdAt: at - 15 * DAY, remarks: 'Paycheck' });
    }
    const landlord = recips.find((b) => b.nickname === 'Landlord' || b.nickname === 'HOA');
    if (landlord) push({ accountId: main.id, direction: 'debit', amount: landlord.nickname === 'Landlord' ? r(2150) : r(640), counterparty: landlord.name, category: 'Housing', method: 'ACH', status: 'success', createdAt: at + 0.2 * DAY, recipientId: landlord.id, remarks: landlord.nickname === 'Landlord' ? 'Rent' : 'HOA dues' });
  }
  const remaining = p.txns - out.length;
  for (let i = 0; i < remaining; i++) {
    const at = SEED_NOW - Math.floor(rng() * p.days * DAY) - 3_600_000;
    const acct = accounts.length > 1 && rng() < 0.25 ? accounts[1] : main;
    const roll = rng();
    if (roll < 0.12 && recips.length) {
      const b = pick(recips);
      push({ accountId: acct.id, direction: 'debit', amount: between(20, 600), counterparty: b.name, category: 'Transfer', method: rng() < 0.7 ? 'Instant' : 'ACH', status: 'success', createdAt: at, recipientId: b.id, remarks: pick(['Dinner split', 'Trip share', 'Gift', 'Loan repayment', '']) });
    } else if (roll < 0.2) {
      const who = pick(['Jordan Lee', 'Sam Rivera', 'Chris Walker', 'Taylor Kim', 'Refund, Home Goods Mart']);
      const refund = who.startsWith('Refund');
      push({ accountId: acct.id, direction: 'credit', amount: between(15, 400), counterparty: who, category: refund ? 'Refund' : 'Transfer', method: refund ? 'Debit card' : 'Instant', status: 'success', createdAt: at });
    } else {
      const [name, category, method, min, max] = pick(SPEND);
      push({ accountId: acct.id, direction: 'debit', amount: between(min, max, category), counterparty: name, category, method, status: 'success', createdAt: at });
    }
  }
  // Profile-specific edge cases
  if (user.id === 'u_owen') {
    push({ accountId: main.id, direction: 'debit', amount: r(250), counterparty: 'Diego Ramos', category: 'Transfer', method: 'Instant', status: 'failed', createdAt: SEED_NOW - 2 * DAY, failureReason: 'Not enough balance.', remarks: 'Rent share' });
    push({ accountId: main.id, direction: 'debit', amount: r(13), counterparty: 'Mia Thompson', category: 'Transfer', method: 'Instant', status: 'failed', createdAt: SEED_NOW - 4 * DAY, failureReason: 'The bank could not complete this transfer.', recipientId: recips.find((b) => b.name === 'Mia Thompson')?.id });
    push({ accountId: main.id, direction: 'debit', amount: r(666), counterparty: 'Home Goods Mart', category: 'Shopping', method: 'Debit card', status: 'reversed', createdAt: SEED_NOW - 6 * DAY, remarks: 'Reversed by merchant' });
    push({ accountId: main.id, direction: 'credit', amount: r(666), counterparty: 'Reversal, Home Goods Mart', category: 'Refund', method: 'Debit card', status: 'success', createdAt: SEED_NOW - 6 * DAY + 3_600_000 });
  }
  if (user.id === 'u_avery') {
    push({ accountId: main.id, direction: 'debit', amount: r(118.4), counterparty: 'Volt Power Company', category: 'Bills', method: 'Bill pay', status: 'success', createdAt: SEED_NOW - 25 * DAY, remarks: 'Home electric' });
  }
  if (user.id === 'u_paige') {
    push({ accountId: main.id, direction: 'debit', amount: r(4500), counterparty: 'Marcus Bell', category: 'Transfer', method: 'ACH', status: 'pending', createdAt: SEED_NOW - 0.2 * DAY, remarks: 'Held for review' });
    push({ accountId: main.id, direction: 'debit', amount: r(777), counterparty: 'Spice Route Kitchen', category: 'Food & drink', method: 'Debit card', status: 'pending', createdAt: SEED_NOW - 0.1 * DAY });
  }
  out.sort((a, b) => a.createdAt - b.createdAt);
  // Running balances: walk backwards from today's balance per account
  // Reversed debits did leave the account (their reversal credit brought the money back), so they count; failed ones never moved money.
  const walk = (acct: typeof accounts[number]) => {
    let bal = acct.balance, low = Infinity;
    const mine = out.filter((t) => t.accountId === acct.id).sort((a, b) => b.createdAt - a.createdAt);
    for (const t of mine) {
      t.balanceAfter = bal; low = Math.min(low, bal);
      if (t.status !== 'failed') bal += t.direction === 'debit' ? t.amount : -t.amount;
    }
    return Math.min(low, bal);
  };
  for (const acct of accounts) {
    const low = walk(acct);
    // Never let the seeded history overdraw: a recent card payoff lifts every earlier balance above $25
    if (low < r(25)) {
      out.push({ id: '', userId: user.id, remarks: 'Card payment', accountId: acct.id, direction: 'debit', amount: r(25) - low + r(Math.round(rng() * 60)), counterparty: 'Visa card payment', category: 'Bills', method: 'Bill pay', status: 'success', createdAt: SEED_NOW - 0.4 * DAY });
      out.sort((a, b) => a.createdAt - b.createdAt);
      walk(acct);
    }
  }
  for (const t of out) t.id = ref();
  db.transactions.push(...out);
}

function cardNo(seed: number, prefix: string) {
  const rng = mulberry32(seed);
  let s = prefix;
  while (s.length < 15) s += Math.floor(rng() * 10);
  // Luhn check digit
  let sum = 0;
  for (let i = 0; i < 15; i++) { let d = +s[14 - i]; if (i % 2 === 0) { d *= 2; if (d > 9) d -= 9; } sum += d; }
  return s + ((10 - (sum % 10)) % 10);
}

function seedCards({ db, user, accounts, id }: Ctx) {
  const holder = user.name.toUpperCase();
  const lim = (daily: number) => ({ daily: r(daily), atm: r(500), online: true, international: false, contactless: true });
  const mk = (kind: Card['kind'], network: Card['network'], prefix: string, seed: number, expiry: string, status: Card['status'], acct = accounts[0]): Card => ({
    id: id('card'), userId: user.id, accountId: acct.id, kind, network, number: cardNo(seed, prefix), cvv: String(100 + (seed * 37) % 900), holder, expiry, status, limits: lim(kind === 'credit' ? 10000 : 3000),
  });
  const set: Record<string, Card[]> = {
    u_avery: [mk('debit', 'Visa', '4111', 101, '09/29', 'active'), mk('credit', 'Mastercard', '5412', 102, '03/30', 'active', accounts[1])],
    u_nina: [mk('debit', 'Visa', '4111', 201, '11/31', 'active')],
    u_leo: [mk('debit', 'Visa', '4111', 301, '05/28', 'active')],
    u_paige: [mk('debit', 'Visa', '4111', 401, '12/30', 'active'), mk('debit', 'Mastercard', '5412', 402, '08/26', 'expired', accounts[1])],
    u_owen: [mk('debit', 'Mastercard', '5412', 501, '02/29', 'frozen')],
  };
  db.cards.push(...(set[user.id] || []));
}

function seedBills({ db, user, accounts, id }: Ctx) {
  const regs: Record<string, [string, string, string][]> = {
    u_avery: [['volt', '1234567890', 'Home electric'], ['ping', '4155550142', 'My phone']],
    u_paige: [['volt', '2233445566', 'Apartment electric'], ['byte', 'BI55667788', 'Home internet'], ['skybox', '10293847561', 'TV']],
    u_owen: [['volt', '5566778800', 'Electric']],
  };
  for (const [billerId, consumer, nickname] of regs[user.id] || []) {
    const ub: UserBiller = { id: id('ubl'), userId: user.id, billerId, consumerNumber: consumer, nickname, createdAt: user.createdAt + 10 * DAY };
    db.userBillers.push(ub);
  }
  if (user.id === 'u_paige') {
    const [volt, byte] = db.userBillers.filter((u) => u.userId === user.id);
    const mk = (ub: UserBiller, amount: number, date: string): BillPayment => ({ id: id('pay'), userId: user.id, userBillerId: ub.id, accountId: accounts[0].id, amount: r(amount), status: 'scheduled', scheduledFor: date, attempts: 0, createdAt: SEED_NOW, updatedAt: SEED_NOW });
    db.billPayments.push(mk(volt, 142.5, '2027-01-05'), mk(byte, 79.99, '2027-01-10'));
  }
  if (user.id === 'u_avery') {
    const [volt] = db.userBillers.filter((u) => u.userId === user.id);
    db.billPayments.push({ id: id('pay'), userId: user.id, userBillerId: volt.id, accountId: accounts[0].id, amount: r(118.4), status: 'paid', attempts: 1, createdAt: SEED_NOW - 25 * DAY, updatedAt: SEED_NOW - 25 * DAY, txnId: db.transactions.find((t) => t.userId === user.id && t.counterparty === 'Volt Power Company' && t.amount === r(118.4))?.id });
  }
}

function seedNotifications({ db, user, id }: Ctx) {
  const n = (kind: Notification['kind'], title: string, body: string, daysAgo: number, read: boolean) =>
    db.notifications.push({ id: id('ntf'), userId: user.id, kind, title, body, createdAt: SEED_NOW - daysAgo * DAY, read });
  if (user.id === 'u_nina') { n('info', 'Welcome to Bug Syndicate', 'Your checking account is ready. Add money or a recipient to get started.', 0.1, false); return; }
  n('security', 'New sign-in on Chrome, Windows', 'If this wasn’t you, change your password now.', 0.3, false);
  n('transaction', 'Paycheck deposited', 'Your direct deposit has arrived in your checking account.', 0.6, false);
  n('bill', 'Electricity bill due soon', 'Your Volt Power Company bill is due in 5 days.', 2, true);
  n('info', 'Statement ready', 'Your November statement is ready to download.', 1, true);
  if (user.id === 'u_owen') {
    const card = db.cards.find((c) => c.userId === user.id);
    n('card', 'Card frozen', `Your Mastercard debit card ending ${card ? card.number.slice(-4) : ''} is frozen. Unfreeze it any time from Cards.`, 3, false);
  }
}

function seedTickets(db: DB, id: (p: string) => string) {
  const t = (userId: string, subject: string, category: string, status: Ticket['status'], daysAgo: number, msgs: [Ticket['messages'][0]['from'], string][]) => {
    const at = SEED_NOW - daysAgo * DAY;
    db.tickets.push({ id: id('tkt').replace('tkt_', 'TKT-'), userId, subject, category, status, createdAt: at, updatedAt: at + DAY,
      messages: msgs.map(([from, text], i) => ({ from, text, at: at + i * 3_600_000 })) });
  };
  t('u_avery', 'Card declined at a gas station', 'Cards', 'resolved', 20, [['user', 'My debit card was declined at Fuel Stop even though I had money in my account.'], ['agent', 'The merchant’s terminal was offline. Your card is working normally. Sorry for the trouble.']]);
  t('u_avery', 'Update my address', 'Account', 'open', 2, [['user', 'I moved recently. How do I change my mailing address?'], ['agent', 'You can change it yourself in Profile. If you need proof of address updated, reply here and we’ll help.']]);
  t('u_owen', 'Transfer failed but amount shown', 'Transfers', 'in_progress', 4, [['user', 'A transfer of $13 to Mia failed. Will I get the money back?'], ['agent', 'Failed transfers never leave your account. We’re checking the status with the other bank.']]);
}

/** Stable bill details derived from the consumer number, so the same number always gets the same bill. */
export function billFor(consumerNumber: string, now: number) {
  let h = 0;
  for (const c of consumerNumber) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  const amount = r(35 + (h % 180) + ((h >> 7) % 100) / 100);
  const due = new Date(now + (7 + (h % 14)) * DAY);
  return { amount, dueDate: due.toISOString().slice(0, 10), billNumber: 'BL' + String(h % 100_000_000).padStart(8, '0'), period: billPeriod(now) };
}
function billPeriod(now: number) {
  const d = new Date(now);
  const m = new Date(d.getFullYear(), d.getMonth() - 1, 1);
  return m.toLocaleString('en-US', { month: 'long', year: 'numeric' });
}
