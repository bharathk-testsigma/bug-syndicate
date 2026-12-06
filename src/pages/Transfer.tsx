import { useEffect, useMemo, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { AlertCircle, CheckCircle2, Clock, Download, UserPlus } from 'lucide-react';
import { api, ApiError } from '../api/client';
import { useAuth } from '../app/auth';
import { fmtDateTime, splitError, useDocumentTitle, useLoad } from '../app/hooks';
import type { Account, Recipient, PublicChallenge, Txn } from '../backend/types';
import { usd, maskAccount, parseAmount } from '../backend/money';
import { OtpModal } from '../components/Otp';
import { Alert, Button, Card, EmptyState, Modal, PageHeader, RadioGroup, Select, Skeleton, TextInput } from '../components/ui';
import { amountInWords } from '../components/Visuals';
import { LogoMark } from '../components/Logo';
import { downloadFile } from './shared';

type Review = { amount: number; fee: number; from: { name: string; number: string; balance: number }; to: { name: string; detail: string; bank: string }; remarks: string; mode: string };
type Stage = 'details' | 'review' | 'result';

const LOAD_SALT = Math.random().toString(36).slice(2, 8);
export function TransferPage() {
  useDocumentTitle('Send money');
  const { refresh, user } = useAuth();
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const accts = useLoad(() => api<{ accounts: Account[] }>('GET', '/accounts'));
  const bens = useLoad(() => api<{ recipients: Recipient[] }>('GET', '/recipients'));

  const [stage, setStage] = useState<Stage>('details');
  const [toType, setToType] = useState<'recipient' | 'own'>(params.get('type') === 'own' ? 'own' : 'recipient');
  const [form, setForm] = useState({ fromAccountId: params.get('from') || '', recipientId: params.get('to') || '', toAccountId: '', amount: params.get('amount') || '', remarks: '', mode: 'Instant' });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [formError, setFormError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [dup, setDup] = useState<string | null>(null);
  const [review, setReview] = useState<Review | null>(null);
  const [challenge, setChallenge] = useState<PublicChallenge | null>(null);
  const [otpRequired, setOtpRequired] = useState(true);
  const [otpOpen, setOtpOpen] = useState(false);
  const [result, setResult] = useState<{ txn: Txn; error?: string } | null>(null);

  const accounts = accts.data?.accounts || [];
  const recipients = bens.data?.recipients || [];
  useEffect(() => {
    if (!form.fromAccountId && accounts.length) setForm((f) => ({ ...f, fromAccountId: accounts[0].id }));
  }, [accounts.length]); // eslint-disable-line react-hooks/exhaustive-deps
  const from = accounts.find((a) => a.id === form.fromAccountId);
  const ben = recipients.find((b) => b.id === form.recipientId);
  const rawCents = parseAmount(form.amount || '0');
  const amountCents = isNaN(rawCents) || rawCents > 100_000_000_00 ? NaN : rawCents;
  const ownTargets = useMemo(() => accounts.filter((a) => a.id !== form.fromAccountId), [accounts, form.fromAccountId]);
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => { ((v) => setForm((prev) => ({ ...prev, [k]: v })))(e.target.value); setErrors((x) => ({ ...x, [k]: '' })); };

  function clientCheck() {
    const e: Record<string, string> = {};
    if (!form.fromAccountId) e.fromAccountId = 'Choose an account to send from.';
    if (toType === 'recipient' && !form.recipientId) e.recipientId = 'Choose who to send money to.';
    if (toType === 'own' && !form.toAccountId) e.toAccountId = 'Choose an account to send to.';
    if (!form.amount.trim()) e.amount = 'Enter an amount.';
    else if (isNaN(parseAmount(form.amount))) e.amount = 'Enter an amount in dollars, like 250 or 250.50.';
    if (form.remarks.length > 50) e.remarks = 'Keep the note to 50 characters or fewer.';
    return e;
  }

  async function prepare(confirmDuplicate = false) {
    setFormError(null);
    const e = clientCheck();
    setErrors(e);
    if (Object.values(e).some(Boolean)) return;
    setBusy(true);
    try {
      const body = { fromAccountId: form.fromAccountId, toType, recipientId: form.recipientId, toAccountId: form.toAccountId, amount: form.amount, remarks: form.remarks, mode: form.mode, confirmDuplicate };
      const r = await api<{ review: Review; challenge: PublicChallenge; otpRequired: boolean }>('POST', '/transfers', body);
      setReview(r.review); setChallenge(r.challenge); setOtpRequired(r.otpRequired); setStage('review'); setDup(null);
      window.scrollTo(0, 0);
    } catch (err) {
      const s = splitError(err);
      if (s.code === 'DUPLICATE_TRANSFER') setDup(s.message);
      else if (s.field && s.field in form) setErrors({ [s.field]: s.message });
      else setFormError(s.message);
    } finally { setBusy(false); }
  }

  async function confirm(code?: string) {
    await new Promise((r) => setTimeout(r, 1200)); // the bank takes a moment to accept a transfer
    try {
      const r = await api<{ txn: Txn; balance: number }>('POST', '/transfers/confirm', { challengeId: challenge!.id, code });
      setOtpOpen(false); setResult({ txn: r.txn }); setStage('result'); refresh();
    } catch (err) {
      const e = err as ApiError;
      if (e.code?.startsWith('OTP_') && e.code !== 'OTP_LOCKED') throw err;
      setOtpOpen(false);
      if (e.code === 'TRANSFER_FAILED') { setResult({ txn: e.data.txn, error: 'Something went wrong. Please try again.' }); setStage('result'); refresh(); return; }
      if (e.code === 'OTP_LOCKED' || e.code === 'CHALLENGE_GONE') { setStage('details'); setFormError(e.message); return; }
      setStage('details');
      if (e.field && e.field in form) setErrors({ [e.field]: e.message }); else setFormError(e.message);
    }
  }
  const [confirming, setConfirming] = useState(false);
  async function onConfirmClick() {
    if (otpRequired) { setOtpOpen(true); return; }
    setConfirming(true);
    try { await confirm(undefined); } finally { setConfirming(false); }
  }

  function reset(keep = false) {
    setStage('details'); setReview(null); setChallenge(null); setResult(null);
    if (!keep) setForm((f) => ({ ...f, amount: '', remarks: '' }));
    accts.reload(true);
  }

  if (accts.loading && !accts.data) return <><PageHeader title="Send money" /><Skeleton variant="rect" height="360px" /></>;
  if (accts.error) return <><PageHeader title="Send money" /><Alert tone="error" actions={[{ label: 'Try again', onClick: () => accts.reload() }]}>{accts.error.message}</Alert></>;

  /* ---------- result ---------- */
  if (stage === 'result' && result) {
    const t = result.txn;
    const tone = result.error ? 'failed' : t.status === 'pending' ? 'pending' : 'success';
    const Icon = tone === 'failed' ? AlertCircle : tone === 'pending' ? Clock : CheckCircle2;
    const heading = tone === 'failed' ? 'Transfer failed' : tone === 'pending' ? 'Transfer is processing' : 'Money sent';
    return (
      <>
        <PageHeader title="Send money" />
        <Card testId="transfer-result" className="transfer-result">
          <div className="stack" style={{ alignItems: 'center', textAlign: 'center' }}>
            <div className={`receipt-ok is-${tone}`}><Icon size={32} strokeWidth={1.75} aria-hidden /></div>
            <h2 style={{ font: '700 24px/32px var(--font-sans)' }} data-testid="transfer-result-title" role="status">{heading}</h2>
            <div className="bob-num" style={{ font: '700 36px/44px var(--font-sans)', textDecoration: tone === 'failed' ? 'line-through' : undefined }} data-testid="transfer-result-amount">{usd(t.amount)}</div>
            <p className="text-2">to <strong style={{ color: 'var(--text)' }}>{t.counterparty}</strong></p>
            {result.error && <Alert tone="error" testId="transfer-result-error">{result.error}</Alert>}
            {tone === 'pending' && <Alert tone="warning" testId="transfer-result-pending">The money has left your account and should arrive within a minute. We&rsquo;ll notify you when it completes.</Alert>}
            <dl className="kv" style={{ textAlign: 'left' }}>
              <dt>Reference</dt><dd className="bob-num" data-testid="transfer-result-ref">{t.id}</dd>
              <dt>Date</dt><dd>{fmtDateTime(t.createdAt)}</dd>
              <dt>Method</dt><dd>{t.method}</dd>
              {t.remarks && <><dt>Note</dt><dd>{t.remarks}</dd></>}
            </dl>
            <div className="row" style={{ justifyContent: 'center' }}>
              {tone !== 'failed' && <Button variant="secondary" icon={Download} testId="transfer-download-receipt" onClick={() => downloadFile(`receipt-${t.id}.txt`, `BUG SYNDICATE - TRANSFER RECEIPT\n(Simulated bank. Not a real transaction.)\n\nReference: ${t.id}\nDate: ${fmtDateTime(t.createdAt)}\nTo: ${t.counterparty}\nAmount: $${(t.amount / 100).toFixed(2)}\nStatus: ${t.status}\nMethod: ${t.method}\n`, 'text/plain')}>Download receipt</Button>}
              {tone === 'failed' ? <Button onClick={() => reset(true)} testId="transfer-try-again">Try again</Button> : <Button variant="secondary" onClick={() => reset()} testId="transfer-send-another">Send another</Button>}
              <Button variant={tone === 'failed' ? 'secondary' : 'primary'} onClick={() => navigate('/')} testId="transfer-done">Go to dashboard</Button>
            </div>
          </div>
        </Card>
      </>
    );
  }

  /* ---------- review ---------- */
  if (stage === 'review' && review) {
    return (
      <>
        <PageHeader title="Review transfer" subtitle="Check the details before you send. You can’t cancel a transfer once it’s sent." />
        <Card testId="transfer-review">
          <div className="review">
            <div className="review__amount"><div className="label">You&rsquo;re sending</div><div className="bob-num" data-testid="review-amount">{usd(review.amount)}</div></div>
            <dl className="kv">
              <dt>To</dt><dd data-testid="review-to"><strong>{review.to.name}</strong><div className="small text-2">{review.to.bank} {review.to.detail}</div></dd>
              <dt>From</dt><dd data-testid="review-from">{review.from.name} {review.from.number}<div className="small text-2">Balance after: <span className="bob-num">{usd(review.from.balance - review.amount)}</span></div></dd>
              <dt>Transfer type</dt><dd data-testid="review-mode">{review.mode}</dd>
              <dt>Fee</dt><dd className="bob-num" data-testid="review-fee">{usd(review.fee)}</dd>
              {review.remarks && <><dt>Note</dt><dd data-testid="review-note">{review.remarks}</dd></>}
            </dl>
          </div>
          <div className="row" style={{ justifyContent: 'flex-end', marginTop: 20 }}>
            <Button variant="secondary" onClick={() => setStage('details')} testId="review-edit">Edit</Button>
            <Button size="lg" aria-busy={confirming || undefined} onClick={onConfirmClick} testId="review-confirm">Send {usd(review.amount)}</Button>
          </div>
        </Card>
        {challenge && (
          <OtpModal
            open={otpOpen}
            title="Confirm with the code we sent you"
            challenge={challenge}
            testId="transfer-otp"
            quick
            confirmLabel={`Confirm and send ${usd(review.amount)}`}
            onVerify={(code) => confirm(code)}
            onAbort={(m) => { setOtpOpen(false); setStage('details'); setFormError(m); }}
            onCancel={() => setOtpOpen(false)}
          />
        )}
      </>
    );
  }

  /* ---------- details ---------- */
  return (
    <>
      <PageHeader title="Send money" subtitle="Transfer to a saved recipient or between your own accounts." />
      {formError && <div style={{ marginBottom: 16 }}><Alert tone="error" testId="transfer-error" onDismiss={() => setFormError(null)}>{formError}</Alert></div>}
      <div className="transfer-grid">
      <Card testId="transfer-form-card">
        <form className={`stack-lg tf-${LOAD_SALT}`} id={`tf-${LOAD_SALT}`} onSubmit={(e) => { e.preventDefault(); prepare(); }} noValidate data-testid="transfer-form">
          <Select label="From" value={form.fromAccountId} onChange={set('fromAccountId')} error={errors.fromAccountId} id={`f${LOAD_SALT}-from`} name={`f${LOAD_SALT}_from`} testId="transfer-from" required
            options={accounts.map((a) => ({ value: a.id, label: `${a.name} ${maskAccount(a.number)}, ${usd(a.balance)}` }))}
            hint={from ? `Available balance: ${usd(from.balance)}` : undefined} />

          <RadioGroup label="To" name="toType" inline value={toType} onChange={(v) => { setToType(v); setErrors({}); }} testId="transfer-to-type"
            options={[{ value: 'recipient', label: 'A saved recipient' }, { value: 'own', label: 'Between my accounts', disabled: accounts.length < 2 }]} />

          {toType === 'recipient' ? (
            bens.loading && !bens.data ? <Skeleton variant="text" lines={1} /> : recipients.length === 0 ? (
              <EmptyState icon={UserPlus} title="No recipients yet" message="Add someone before you send them money." actions={<Button onClick={() => navigate('/recipients?add=1')} testId="transfer-add-recipient-empty">Add a recipient</Button>} testId="transfer-no-recipients" />
            ) : (
              <div className="stack" style={{ gap: 8 }}>
                <Select label="Recipient" placeholder="Choose a recipient" value={form.recipientId} onChange={set('recipientId')} error={errors.recipientId} id={`f${LOAD_SALT}-recipient`} name={`f${LOAD_SALT}_recipient`} testId="transfer-recipient" required
                  options={recipients.map((b) => ({ value: b.id, label: `${b.name}${b.nickname ? ` (${b.nickname})` : ''}, ${b.bank} ${maskAccount(b.accountNumber)}${b.verified ? '' : ', unverified'}` }))} />
                {ben && !ben.verified && <Alert tone="warning" testId="transfer-unverified-warning">{ben.name} isn&rsquo;t verified yet, so you can send up to $1,000.00. <Link to="/recipients">Verify them</Link> to send more.</Alert>}
                <Link to="/recipients?add=1" data-testid="transfer-add-recipient">Add a recipient</Link>
              </div>
            )
          ) : (
            <Select label="To account" placeholder="Choose an account" value={form.toAccountId} onChange={set('toAccountId')} error={errors.toAccountId} id={`f${LOAD_SALT}-to-account`} name={`f${LOAD_SALT}_to-account`} testId="transfer-to-account" required
              options={ownTargets.map((a) => ({ value: a.id, label: `${a.name} ${maskAccount(a.number)}, ${usd(a.balance)}` }))} />
          )}

          <div className="form-grid">
            <TextInput label="Amount ($)" inputMode="decimal" placeholder="0.00" value={form.amount} onChange={set('amount')} onPaste={(e) => { const raw = e.clipboardData.getData('text').trim(); const n = Number(raw); if (raw && Number.isFinite(n) && n > 0) { e.preventDefault(); setForm((f) => ({ ...f, amount: String(n) })); setErrors((x) => ({ ...x, amount: '' })); } }} error={errors.amount} id={`f${LOAD_SALT}-amount`} name={`f${LOAD_SALT}_amount`} testId="transfer-amount" required
              hint={toType === 'recipient' ? `Up to ${usd(user?.perTxnLimit ?? 500000)} per transfer and ${usd(user?.dailyLimit ?? 1000000)} a day.` : 'Moves instantly between your accounts.'} />
            <TextInput label="Note (optional)" value={form.remarks} onChange={set('remarks')} error={errors.remarks} maxLength={60} id={`f${LOAD_SALT}-note`} name={`f${LOAD_SALT}_note`} testId="transfer-note" hint={`${form.remarks.length}/50 characters`} />
          </div>

          {toType === 'recipient' && (
            <RadioGroup label="Transfer type" name="mode" inline value={form.mode as 'Instant' | 'ACH'} onChange={(v) => setForm((prev) => ({ ...prev, mode: v }))} testId="transfer-mode"
              options={[{ value: 'Instant', label: 'Instant', description: 'Arrives in seconds, any day' }, { value: 'ACH', label: 'Standard ACH', description: '1 to 3 business days' }]} />
          )}

          <div className="row" style={{ justifyContent: 'flex-end' }}>
            <Button variant="secondary" onClick={() => navigate(-1)} testId="transfer-cancel">Cancel</Button>
            <Button type="submit" size="lg" loading={busy} testId="transfer-continue">Continue</Button>
          </div>
        </form>
      </Card>
      <aside className="check-col" aria-label="Transfer preview" data-testid="transfer-summary">
        <div className="check" aria-hidden={false}>
          <span className="stamp" aria-hidden="true">Not a real check :)</span>
          <div className="check__top">
            <div className="check__from"><strong>{user?.name || 'Account holder'}</strong><span>{from ? `${from.name} ${maskAccount(from.number)}` : 'Choose an account'}</span></div>
            <div className="check__date"><span>Date</span><strong>{new Date().toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })}</strong></div>
          </div>
          <div className="check__pay">
            <span className="check__lbl">Pay to the order of</span>
            <strong className="check__line" data-testid="summary-to">{toType === 'own' ? (ownTargets.find((a) => a.id === form.toAccountId)?.name || '\u00a0') : (ben?.name || '\u00a0')}</strong>
            <span className="check__box bob-num" data-testid="summary-amount">{usd(isNaN(amountCents) ? 0 : amountCents)}</span>
          </div>
          <div className="check__words"><span className="check__line" data-testid="summary-words">{amountInWords(isNaN(amountCents) ? 0 : amountCents)}</span></div>
          <div className="check__memo"><span className="check__lbl">Memo</span><span className="check__line">{form.remarks || '\u00a0'}</span><span className="check__bank"><LogoMark size={22} />Bug Syndicate</span></div>
          <div className="check__micr bob-num" aria-label="Routing and account">
            <span>{toType === 'recipient' && ben ? ben.routing : '112000134'}</span>
            <span>{toType === 'recipient' && ben ? maskAccount(ben.accountNumber) : (ownTargets.find((a) => a.id === form.toAccountId) ? maskAccount(ownTargets.find((a) => a.id === form.toAccountId)!.number) : '\u2014')}</span>
          </div>
        </div>
        <dl className="check-facts">
          <div><dt>Arrives</dt><dd>{toType === 'own' || form.mode === 'Instant' ? 'In seconds' : '1 to 3 business days'}</dd></div>
          <div><dt>Fee</dt><dd className="bob-num">$0.00</dd></div>
          <div><dt>Balance after</dt><dd className={'bob-num' + (from && !isNaN(amountCents) && amountCents > from.balance ? ' text-error' : '')} data-testid="summary-balance-after">{from ? usd(from.balance - (isNaN(amountCents) ? 0 : amountCents)) : '\u2014'}</dd></div>
        </dl>
        <p className="small text-2">{toType === 'recipient' ? `Limits: ${usd(user?.perTxnLimit ?? 500000)} per transfer and ${usd(user?.dailyLimit ?? 1000000)} a day.` : 'Moves instantly between your own accounts.'}</p>
      </aside>
      </div>
      <Modal open={!!dup} title="Send this again?" onClose={() => setDup(null)} testId="duplicate-modal"
        footer={<><Button variant="secondary" onClick={() => setDup(null)} testId="duplicate-cancel">Don&rsquo;t send</Button><Button onClick={() => prepare(true)} loading={busy} testId="duplicate-confirm">Yes, send again</Button></>}>
        <p data-testid="duplicate-message">{dup}</p>
      </Modal>
    </>
  );
}
