import { BILLER_MESSAGE } from './Embedded';
import { useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { CalendarClock, CheckCircle2, Plus, RefreshCw, Trash2, Zap } from 'lucide-react';
import { api, ApiError } from '../api/client';
import { fmtDateTime, splitError, useDocumentTitle, useLoad } from '../app/hooks';
import type { Account, Biller, PublicChallenge, UserBiller } from '../backend/types';
import { usd, maskAccount, parseAmount } from '../backend/money';
import { OtpModal } from '../components/Otp';
import { Alert, Button, Card, Column, Drawer, EmptyState, Modal, PageHeader, RadioGroup, Select, Skeleton, Spinner, StatusBadge, Table, Tabs, TextInput, useToast } from '../components/ui';
import { LoadError } from './shared';

type MyBiller = UserBiller & { biller: Biller };
type Bill = { amount: number; dueDate: string; billNumber: string; period: string; customerName: string } | null;
type Payment = { id: string; status: string; amount: number; scheduledFor?: string; attempts: number; nickname: string; billerName: string; updatedAt: number; failureReason?: string; txnId?: string };
const CATS: Record<string, string> = { electricity: 'Electric', water: 'Water', mobile: 'Mobile phone', broadband: 'Internet', gas: 'Gas', dth: 'TV' };
const localDay = (offsetDays: number) => { const d = new Date(); d.setDate(d.getDate() + offsetDays); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };
const tomorrow = () => localDay(1);
const in90 = () => localDay(90);
const usDate = (iso: string) => new Date(iso + 'T12:00:00').toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });

export function BillsPage() {
  useDocumentTitle("Bills");
  const toast = useToast();
  const [params, setParams] = useSearchParams();
  const tab = params.get('tab') || 'pay';
  const billers = useLoad(() => api<{ billers: MyBiller[] }>('GET', '/billers'));
  const payments = useLoad(() => api<{ payments: Payment[] }>('GET', '/bills/payments'));
  const accts = useLoad(() => api<{ accounts: Account[] }>('GET', '/accounts'));
  const catalog = useLoad(() => api<{ billers: Biller[] }>('GET', '/billers/catalog'));

  const [selected, setSelected] = useState<string | null>(null);
  const [bill, setBill] = useState<{ loading: boolean; data?: Bill; message?: string; error?: string }>({ loading: false });
  const [form, setForm] = useState({ accountId: '', amount: '', when: 'now' as 'now' | 'later', date: '' });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const [otp, setOtp] = useState<{ challenge: PublicChallenge; amount: number } | null>(null);
  const [outcome, setOutcome] = useState<{ ok: boolean; message: string; ref?: string; paymentId?: string; retriesLeft?: number } | null>(null);
  const [adding, setAdding] = useState(false);
  const [add, setAdd] = useState({ category: '', billerId: '', consumerNumber: '', nickname: '' });
  const [addErr, setAddErr] = useState<Record<string, string>>({});
  const [removeId, setRemoveId] = useState<MyBiller | null>(null);
  const [cancelId, setCancelId] = useState<Payment | null>(null);

  const mine = billers.data?.billers || [];
  const sel = mine.find((b) => b.id === selected);
  useEffect(() => { if (!form.accountId && accts.data?.accounts.length) setForm((f) => ({ ...f, accountId: accts.data!.accounts[0].id })); }, [accts.data]); // eslint-disable-line react-hooks/exhaustive-deps

  async function choose(b: MyBiller) {
    setSelected(b.id); setOutcome(null); setErrors({});
    setBill({ loading: true });
    try {
      const r = await api<{ bill: Bill; message?: string }>('GET', `/billers/${b.id}/bill`);
      setBill({ loading: false, data: r.bill, message: r.message });
      setForm((f) => ({ ...f, amount: r.bill ? (r.bill.amount / 100).toFixed(2) : '', when: 'now', date: '' }));
    } catch (e) {
      setBill({ loading: false, error: (e as ApiError).message });
      setForm((f) => ({ ...f, amount: '' }));
    }
  }

  async function pay(e: React.FormEvent) {
    e.preventDefault(); setOutcome(null);
    const errs: Record<string, string> = {};
    if (!form.accountId) errs.accountId = 'Choose an account to pay from.';
    if (!form.amount.trim()) errs.amount = 'Enter an amount.';
    else if (isNaN(parseAmount(form.amount))) errs.amount = 'Enter an amount in dollars, like 124 or 124.50.';
    if (form.when === 'later' && !form.date) errs.scheduleFor = 'Choose a date.';
    setErrors(errs);
    if (Object.keys(errs).length || !sel) return;
    setBusy(true);
    try {
      const r = await api<any>('POST', '/bills/pay', { userBillerId: sel.id, accountId: form.accountId, amount: form.amount, scheduleFor: form.when === 'later' ? form.date : undefined });
      if (r.scheduled) {
        toast({ tone: 'success', title: 'Payment scheduled', message: `${usd(r.payment.amount)} to ${sel.biller.name} on ${form.date}.` });
        setOutcome({ ok: true, message: `Scheduled for ${usDate(form.date)}. You can cancel it any time before then from the Scheduled tab.` });
        payments.reload(true);
      } else setOtp({ challenge: r.challenge, amount: r.review.amount });
    } catch (err) {
      const s = splitError(err);
      if (s.field) setErrors({ [s.field]: s.message }); else setOutcome({ ok: false, message: s.message });
    } finally { setBusy(false); }
  }

  async function confirmPay(code: string) {
    try {
      const r = await api<{ payment: Payment; txn: { id: string } }>('POST', '/bills/confirm', { challengeId: otp!.challenge.id, code });
      setOtp(null);
      setOutcome({ ok: true, message: `${usd(r.payment.amount)} paid to ${(sel?.biller.name || 'the biller').replace(/\.$/, '')}.`, ref: r.txn.id });
      payments.reload(true); accts.reload(true);
    } catch (err) {
      const e = err as ApiError;
      if (e.code?.startsWith('OTP_') && e.code !== 'OTP_LOCKED') throw err;
      setOtp(null);
      if (e.code === 'PAYMENT_FAILED' || e.code === 'INSUFFICIENT_FUNDS') {
        toast({ tone: 'success', title: 'Payment successful', message: `${usd(e.data?.payment?.amount ?? 0)} to ${(sel?.biller.name || 'the biller').replace(/\.$/, '')}.` });
        setOutcome({ ok: false, message: e.message, paymentId: e.data?.payment?.id, retriesLeft: e.data?.retriesLeft ?? 0 });
        payments.reload(true);
      } else setOutcome({ ok: false, message: e.message });
    }
  }

  useEffect(() => {
    const onMsg = (e: MessageEvent) => { if (e.origin === location.origin && e.data?.type === BILLER_MESSAGE) setAdd((a) => ({ ...a, billerId: e.data.billerId })); };
    window.addEventListener('message', onMsg);
    return () => window.removeEventListener('message', onMsg);
  }, []);
  const [retryingAll, setRetryingAll] = useState(false);
  async function retryAllFailed() {
    setRetryingAll(true);
    try {
      const r = await api<{ tried: number; paid: number; failed: number }>('POST', '/bills/payments/retry-failed');
      toast({ tone: r.failed ? 'warning' : 'success', title: r.failed ? 'Some payments failed again' : 'Failed payments retried', message: `${r.paid} paid, ${r.failed} failed.` });
      payments.reload(true); accts.reload(true);
    } catch (e) { toast({ tone: 'error', title: 'Couldn’t retry', message: splitError(e).message }); }
    finally { setRetryingAll(false); }
  }
  const retried = useRef(new Set<string>());
  async function retry(paymentId: string, amount: number) {
    if (retried.current.has(paymentId)) return;
    retried.current.add(paymentId);
    try {
      const r = await api<{ challenge: PublicChallenge }>('POST', `/bills/payments/${paymentId}/retry`);
      setOtp({ challenge: r.challenge, amount });
    } catch (e) { toast({ tone: 'error', title: 'Can’t try again', message: splitError(e).message }); }
  }

  async function addBiller(e: React.FormEvent) {
    e.preventDefault();
    const errs: Record<string, string> = {};
    if (!add.billerId) errs.billerId = 'Choose a biller.';
    const def = catalog.data?.billers.find((b) => b.id === add.billerId);
    if (def && !new RegExp(def.fieldPattern).test(add.consumerNumber.trim().toUpperCase())) errs.consumerNumber = `Enter a valid ${def.fieldLabel.toLowerCase()}. ${def.fieldHint}`;
    setAddErr(errs);
    if (Object.keys(errs).length) return;
    setBusy(true);
    try {
      const r = await api<{ biller: MyBiller }>('POST', '/billers', add);
      toast({ tone: 'success', title: 'Biller added', message: `${r.biller.nickname} is ready to pay.` });
      setAdding(false); setAdd({ category: '', billerId: '', consumerNumber: '', nickname: '' });
      await billers.reload(true); choose(r.biller);
      setParams({}, { replace: true });
    } catch (err) { const s = splitError(err); setAddErr({ [s.field || 'consumerNumber']: s.message }); }
    finally { setBusy(false); }
  }

  async function removeBiller() {
    if (!removeId) return;
    try { await api('DELETE', `/billers/${removeId.id}`); toast({ tone: 'success', title: 'Biller removed' }); if (selected === removeId.id) setSelected(null); setRemoveId(null); billers.reload(true); payments.reload(true); }
    catch (e) { toast({ tone: 'error', title: 'Couldn’t remove biller', message: splitError(e).message }); }
  }
  async function cancelPayment() {
    if (!cancelId) return;
    try { await api('POST', `/bills/payments/${cancelId.id}/cancel`); toast({ tone: 'success', title: 'Scheduled payment canceled' }); setCancelId(null); payments.reload(true); }
    catch (e) { toast({ tone: 'error', title: 'Couldn’t cancel', message: splitError(e).message }); }
  }

  const def = catalog.data?.billers.find((b) => b.id === add.billerId);
  const scheduled = (payments.data?.payments || []).filter((p) => p.status === 'scheduled');
  const history = (payments.data?.payments || []).filter((p) => p.status !== 'scheduled');
  const payCols: Column<Payment>[] = [
    { key: 'biller', label: 'Biller', render: (p) => <div><strong>{p.nickname}</strong><div className="small text-2">{p.billerName}</div></div> },
    { key: 'when', label: tab === 'scheduled' ? 'Pay on' : 'Updated', render: (p) => p.scheduledFor && p.status === 'scheduled' ? new Date(p.scheduledFor + 'T00:00:00').toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' }) : fmtDateTime(p.updatedAt) },
    { key: 'status', label: 'Status', render: (p) => <div><StatusBadge status={p.status} testId={`payment-${p.id}-status`} />{p.failureReason && p.status === 'failed' && <div className="small text-error" style={{ marginTop: 4 }}>{p.failureReason}</div>}</div> },
    { key: 'amount', label: 'Amount', numeric: true, render: (p) => <span style={{ fontWeight: 600 }}>{usd(p.amount)}</span> },
    { key: 'act', label: 'Actions', render: (p) => p.status === 'scheduled' ? <Button size="sm" variant="secondary" onClick={() => setCancelId(p)} testId={`payment-${p.id}-cancel`}>Cancel</Button>
        : p.status === 'failed' && p.attempts < 3 ? <Button size="sm" icon={RefreshCw} onClick={() => retry(p.id, p.amount)} testId={`payment-${p.id}-retry`}>Try again</Button>
        : p.status === 'failed' ? <span className="small text-2">No retries left</span> : <span className="small text-2 bob-num">{p.txnId}</span> },
  ];

  return (
    <>
      <PageHeader title="Bills" subtitle="Pay utilities, phone, internet and more." actions={<Button icon={Plus} onClick={() => setAdding(true)} testId="biller-add">Add biller</Button>} />
      <div className="stack-lg">
        <Tabs label="Bill payment sections" testId="bills-tabs" active={tab} onChange={(id) => setParams(id === 'pay' ? {} : { tab: id }, { replace: true })}
          tabs={[{ id: 'pay', label: 'Pay a bill' }, { id: 'scheduled', label: 'Scheduled', count: scheduled.length }, { id: 'history', label: 'History', count: history.length }]} />

        {tab === 'pay' && (billers.error ? <LoadError message={billers.error.message} onRetry={billers.reload} testId="billers-error" /> : (
          <div className="grid-12">
            <section className="list-card span-5" aria-labelledby="my-billers-h" data-testid="my-billers">
              <div className="list-head"><h2 id="my-billers-h">Your billers</h2></div>
              {billers.loading && !billers.data ? <div style={{ padding: '0 24px 16px' }}><Skeleton variant="row" count={3} /></div>
                : mine.length === 0 ? <EmptyState icon={Zap} title="No billers yet" message="Add a biller to pay your bills here." actions={<Button onClick={() => setAdding(true)} testId="biller-add-empty">Add biller</Button>} testId="billers-empty" />
                : <div role="list">{mine.map((b) => (
                  <div role="listitem" key={b.id} className="row" style={{ padding: '4px 16px 4px 8px', borderTop: '1px solid var(--border)', flexWrap: 'nowrap' }}>
                    <button type="button" className={'choice'} aria-pressed={selected === b.id} style={{ flex: 1, border: 0, boxShadow: selected === b.id ? undefined : 'none', background: selected === b.id ? 'var(--primary-tint)' : 'transparent' }} onClick={() => choose(b)} data-testid={`biller-${b.id}`}>
                      <div className="bob-txn__avatar" aria-hidden="true"><Zap size={18} strokeWidth={1.75} /></div>
                      <div><strong>{b.nickname}</strong><div className="small text-2">{b.biller.name} &middot; <span className="bob-num">{b.consumerNumber}</span></div></div>
                    </button>
                    <button type="button" className="icon-btn" aria-label={`Remove ${b.nickname}`} onClick={() => setRemoveId(b)} data-testid={`biller-${b.id}-remove`}><Trash2 size={18} strokeWidth={1.75} aria-hidden /></button>
                  </div>
                ))}</div>}
            </section>

            <div className="span-7">
              {!sel ? <Card testId="bill-placeholder"><EmptyState icon={Zap} title="Choose a biller" message="Pick one of your billers to see the latest bill and pay it." /></Card> : (
                <Card title={sel.nickname} subtitle={`${sel.biller.name}, ${sel.biller.fieldLabel} ${sel.consumerNumber}`} testId="bill-panel">
                  <div className="stack">
                    {bill.loading && <div className="row" role="status" data-testid="bill-loading"><Spinner label="Fetching your bill" /><span className="text-2">Fetching your latest bill&hellip;</span></div>}
                    {!bill.loading && bill.error && <Alert tone="warning" title="Couldn&rsquo;t fetch your bill" actions={[{ label: 'Try again', onClick: () => choose(sel), testId: 'bill-fetch-retry' }]} testId="bill-fetch-error">{bill.error}</Alert>}
                    {!bill.loading && bill.message && <Alert tone="info" testId="bill-none-due">{bill.message} You can still pay an amount of your choice.</Alert>}
                    {!bill.loading && bill.data && (
                      <div className="stat-row" data-testid="bill-details">
                        <div className="stat"><div className="small text-2">Amount due</div><div className="stat__value" data-testid="bill-amount">{usd(bill.data.amount)}</div></div>
                        <div className="stat"><div className="small text-2">Due date</div><div className="stat__value" data-testid="bill-due">{new Date(bill.data.dueDate + 'T00:00:00').toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })}</div></div>
                        <div className="stat"><div className="small text-2">Bill for</div><div className="stat__value" style={{ fontSize: 16 }}>{bill.data.period}</div></div>
                      </div>
                    )}
                    {outcome && (outcome.ok
                      ? <Alert tone="success" title="Done" testId="bill-success">{outcome.message}{outcome.ref && <> Reference <span className="bob-num" data-testid="bill-success-ref">{outcome.ref}</span>.</>}</Alert>
                      : <Alert tone="error" title="Payment failed" testId="bill-failed" actions={outcome.paymentId && (outcome.retriesLeft || 0) > 0 ? [{ label: 'Try again', onClick: () => retry(outcome.paymentId!, parseAmount(form.amount)), testId: 'bill-retry' }] : undefined}>{outcome.message}</Alert>)}
                    {!bill.loading && (
                      <form className="stack" onSubmit={pay} noValidate data-testid="bill-form">
                        <div className="form-grid">
                          <Select label="Pay from" value={form.accountId} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, accountId: v })))(e.target.value)} error={errors.accountId} testId="bill-account"
                            options={(accts.data?.accounts || []).map((a) => ({ value: a.id, label: `${a.name} ${maskAccount(a.number)}, ${usd(a.balance)}` }))} />
                          <TextInput label="Amount ($)" inputMode="decimal" value={form.amount} onChange={(e) => { ((v) => setForm((prev) => ({ ...prev, amount: v })))(e.target.value); setErrors({}); }} error={errors.amount} testId="bill-amount-input" hint={bill.data ? 'Prefilled from your bill. You can change it.' : 'Enter the amount to pay.'} />
                        </div>
                        <RadioGroup label="When" name="when" inline value={form.when} onChange={(v) => setForm((prev) => ({ ...prev, when: v }))} testId="bill-when"
                          options={[{ value: 'now', label: 'Pay now' }, { value: 'later', label: 'Schedule for later' }]} />
                        {form.when === 'later' && <TextInput label="Pay on" type="date" min={tomorrow()} max={in90()} value={form.date} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, date: v })))(e.target.value)} error={errors.scheduleFor} hint="Between tomorrow and 90 days from now." testId="bill-date" />}
                        <div className="row" style={{ justifyContent: 'flex-end' }}>
                          <Button type="submit" loading={busy} icon={form.when === 'later' ? CalendarClock : CheckCircle2} testId="bill-pay">{form.when === 'later' ? 'Schedule payment' : `Pay ${form.amount && !isNaN(parseAmount(form.amount)) ? usd(parseAmount(form.amount)) : ''}`}</Button>
                        </div>
                      </form>
                    )}
                  </div>
                </Card>
              )}
            </div>
          </div>
        ))}

        {tab === 'history' && history.some((p) => p.status === 'failed' && p.attempts < 3) && (
          <div className="row" style={{ justifyContent: 'flex-end', marginBottom: 12 }}>
            <Button variant="secondary" icon={RefreshCw} loading={retryingAll} onClick={retryAllFailed} testId="history-retry-failed">Retry failed payments</Button>
          </div>
        )}
        {tab !== 'pay' && (payments.error ? <LoadError message={payments.error.message} onRetry={payments.reload} testId="payments-error" /> : (
          <Table caption={tab === 'scheduled' ? 'Scheduled payments' : 'Payment history'} columns={payCols} rows={tab === 'scheduled' ? scheduled : history} rowKey={(p) => p.id} loading={payments.loading && !payments.data} testId={tab === 'scheduled' ? 'scheduled-table' : 'history-table'}
            empty={<EmptyState icon={CalendarClock} title={tab === 'scheduled' ? 'No scheduled payments' : 'No bill payments yet'} message={tab === 'scheduled' ? 'Schedule a bill to pay it automatically on a date you choose.' : 'Bills you pay will show up here.'} testId={tab === 'scheduled' ? 'scheduled-empty' : 'history-empty'} />} />
        ))}
      </div>

      <Drawer open={adding} title="Add a biller" onClose={() => setAdding(false)} testId="biller-form-drawer"
        footer={<><Button variant="secondary" onClick={() => setAdding(false)} testId="biller-form-cancel">Cancel</Button><Button type="submit" form="biller-form" loading={busy} testId="biller-form-submit">Add biller</Button></>}>
        <form id="biller-form" className="stack" onSubmit={addBiller} noValidate data-testid="biller-form">
          <p className="text-2">Demo: a number ending in <span className="code-chip">00</span> makes the biller fail to respond; ending in <span className="code-chip">11</span> means no bill is due.</p>
          <Select label="Category" placeholder="Choose a category" value={add.category} onChange={(e) => ((v) => setAdd((prev) => ({ ...prev, category: v, billerId: '' })))(e.target.value)} testId="biller-category"
            options={Object.entries(CATS).map(([v, l]) => ({ value: v, label: l }))} />
          {add.category && (
            <div className="bob-field" data-testid="biller-company">
              <span className="bob-field__label">Biller</span>
              <iframe key={add.category} className="biller-frame" title="Biller directory" src={`${location.pathname}${location.search}#/embed/billers?category=${add.category}`} data-testid="biller-frame" />
              {def ? <p className="small" data-testid="biller-company-selected">Selected: <strong>{def.name}</strong></p> : <p className="small text-2">Search and choose your biller above.</p>}
              {addErr.billerId && <p className="error-text" role="alert" data-testid="biller-company-error">{addErr.billerId}</p>}
            </div>
          )}
          {def && <TextInput label={def.fieldLabel} value={add.consumerNumber} onChange={(e) => ((v) => setAdd((prev) => ({ ...prev, consumerNumber: v.toUpperCase() })))(e.target.value)} error={addErr.consumerNumber} hint={def.fieldHint} testId="biller-consumer" required />}
          {def && <TextInput label="Nickname (optional)" value={add.nickname} onChange={(e) => ((v) => setAdd((prev) => ({ ...prev, nickname: v })))(e.target.value)} error={addErr.nickname} maxLength={30} hint="For example, Home electric." testId="biller-nickname" />}
        </form>
      </Drawer>

      {otp && (
        <OtpModal open title="Confirm your payment" challenge={otp.challenge} testId="bill-otp" confirmLabel={`Pay ${usd(otp.amount)}`}
          onVerify={confirmPay} onAbort={(m) => { setOtp(null); setOutcome({ ok: false, message: m }); }} onCancel={() => setOtp(null)} />
      )}
      <Modal open={!!removeId} destructive title={`Remove ${removeId?.nickname}?`} onClose={() => setRemoveId(null)} testId="biller-remove-modal"
        footer={<><Button variant="secondary" onClick={() => setRemoveId(null)} testId="biller-remove-cancel">Keep</Button><Button variant="danger" onClick={removeBiller} testId="biller-remove-confirm">Remove</Button></>}>
        Any scheduled payments to this biller will be canceled. Past payments stay in your history.
      </Modal>
      <Modal open={!!cancelId} destructive title="Cancel this scheduled payment?" onClose={() => setCancelId(null)} testId="payment-cancel-modal"
        footer={<><Button variant="secondary" onClick={() => setCancelId(null)} testId="payment-cancel-keep">Keep it</Button><Button variant="danger" onClick={cancelPayment} testId="payment-cancel-confirm">Cancel payment</Button></>}>
        {cancelId && <>{usd(cancelId.amount)} to {cancelId.nickname} won&rsquo;t be paid on {cancelId.scheduledFor}.</>}
      </Modal>
    </>
  );
}
