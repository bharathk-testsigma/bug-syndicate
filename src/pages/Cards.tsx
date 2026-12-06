import { useEffect, useState } from 'react';
import { Eye, Lock, ShieldAlert, Unlock } from 'lucide-react';
import { api } from '../api/client';
import { splitError, useDocumentTitle, useLoad } from '../app/hooks';
import type { CardLimits, PublicCard, PublicChallenge } from '../backend/types';
import { usd } from '../backend/money';
import { LogoMark } from '../components/Logo';
import { OtpModal } from '../components/Otp';
import { Alert, Button, Card, EmptyState, Modal, PageHeader, RadioGroup, Skeleton, StatusBadge, Switch, useToast } from '../components/ui';
import { LoadError } from './shared';
import { CardActivity, ExternalCards } from './CardsExtras';

function CardVisual({ c, revealed }: { c: PublicCard; revealed?: { number: string; cvv: string } | null }) {
  const num = revealed ? revealed.number.replace(/(\d{4})(?=\d)/g, '$1 ') : `•••• •••• •••• ${c.last4}`;
  return (
    <div className={'pcard' + (c.kind === 'credit' ? ' pcard--credit' : '') + (c.status !== 'active' ? ' pcard--off' : '')}>
      <div className="row-between">
        <div className="row" style={{ gap: 8 }}><LogoMark size={28} /><span style={{ fontWeight: 600, fontSize: 14 }}>Bug Syndicate</span></div>
        {c.status !== 'active' ? <StatusBadge status={c.status} /> : <span style={{ fontSize: 13, color: '#CBD5E1', textTransform: 'capitalize' }}>{c.kind}</span>}
      </div>
      <div className="pcard__chip" aria-hidden="true" />
      <div className="pcard__num" data-testid={`card-${c.last4}-number`}>{num}</div>
      <div className="pcard__meta">
        <div>Cardholder<strong>{c.holder}</strong></div>
        <div>Valid thru<strong className="bob-num">{c.expiry}</strong></div>
        {revealed && <div>CVV<strong className="bob-num" data-testid={`card-${c.last4}-cvv`}>{revealed.cvv}</strong></div>}
        <div className="pcard__net">{c.network}</div>
      </div>
    </div>
  );
}

const dollars = (c: number) => Math.round(c / 100);

export function CardsPage() {
  useDocumentTitle('Cards');
  const toast = useToast();
  const { data, error, loading, reload, setData } = useLoad(() => api<{ cards: PublicCard[] }>('GET', '/cards'));
  const [selId, setSelId] = useState<string | null>(null);
  const cards = data?.cards || [];
  const card = cards.find((c) => c.id === selId) || cards.find((c) => c.status === 'active') || cards[0];
  const [limits, setLimits] = useState<CardLimits | null>(null);
  const [limitErr, setLimitErr] = useState<string | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [freezeOpen, setFreezeOpen] = useState(false);
  const [reportStep, setReportStep] = useState<0 | 1 | 2>(0);
  const [reason, setReason] = useState<'lost' | 'stolen' | 'damaged' | ''>('');
  const [reveal, setReveal] = useState<PublicChallenge | null>(null);
  const [revealed, setRevealed] = useState<{ id: string; number: string; cvv: string } | null>(null);

  useEffect(() => { if (card && selId !== card.id) setSelId(card.id); }, [card?.id]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (card) { setLimits(card.limits); setLimitErr(null); } }, [card?.id, card?.status]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (!revealed) return; const t = setTimeout(() => setRevealed(null), 30_000); return () => clearTimeout(t); }, [revealed]);

  const replace = (c: PublicCard) => setData({ cards: cards.map((x) => (x.id === c.id ? c : x)) });
  async function act(kind: 'freeze' | 'unfreeze') {
    if (!card) return;
    setBusy(kind);
    try {
      const r = await api<{ card: PublicCard }>('POST', `/cards/${card.id}/${kind}`);
      replace(r.card); setFreezeOpen(false);
      toast({ tone: 'success', title: kind === 'freeze' ? 'Card frozen' : 'Card unfrozen', message: kind === 'freeze' ? 'New payments will be declined until you unfreeze it.' : 'Your card works again.' });
    } catch (e) { toast({ tone: 'error', title: 'Something went wrong', message: splitError(e).message }); }
    finally { setBusy(null); }
  }
  async function saveLimits() {
    if (!card || !limits) return;
    setBusy('limits'); setLimitErr(null);
    try {
      const r = await api<{ card: PublicCard }>('PUT', `/cards/${card.id}/limits`, limits);
      replace(r.card); toast({ tone: 'success', title: 'Limits saved' });
    } catch (e) { setLimitErr(splitError(e).message); }
    finally { setBusy(null); }
  }
  async function report() {
    if (!card || !reason) return;
    setBusy('report');
    try {
      const r = await api<{ blocked: PublicCard; replacement: PublicCard }>('POST', `/cards/${card.id}/report`, { reason });
      setData({ cards: [...cards.map((x) => (x.id === r.blocked.id ? r.blocked : x)), r.replacement] });
      setSelId(r.replacement.id); setReportStep(0); setReason('');
      toast({ tone: 'success', title: 'Card blocked and replaced', message: `Your new card ending ${r.replacement.last4} is ready to use online.` });
    } catch (e) { toast({ tone: 'error', title: 'Couldn’t block the card', message: splitError(e).message }); }
    finally { setBusy(null); }
  }
  async function startReveal() {
    if (!card) return;
    try { const r = await api<{ challenge: PublicChallenge }>('POST', `/cards/${card.id}/reveal`); setReveal(r.challenge); }
    catch (e) { toast({ tone: 'error', title: 'Couldn’t show card details', message: splitError(e).message }); }
  }

  if (error) return <><PageHeader title="Cards" /><LoadError message={error.message} onRetry={reload} testId="cards-error" /></>;
  if (loading && !data) return <><PageHeader title="Cards" /><Skeleton variant="rect" height="240px" /></>;
  if (!card) return <><PageHeader title="Cards" /><EmptyState title="No cards" message="You don’t have any cards yet." testId="cards-empty" /></>;

  const locked = card.status === 'expired' || card.status === 'blocked';
  const max = card.kind === 'credit' ? 20000 : 10000;
  return (
    <>
      <PageHeader title="Cards" subtitle="Freeze, set limits and manage your debit and credit cards." />
      <div className="card-list" role="list" aria-label="Your cards" data-testid="cards-list" style={{ marginBottom: 24 }}>
        {cards.map((c) => (
          <div role="listitem" key={c.id}>
            <button type="button" className="card-pick" aria-current={c.id === card.id} aria-label={`${c.network} ${c.kind} card ending ${c.last4}, ${c.status}`} onClick={() => setSelId(c.id)} data-testid={`card-${c.last4}`}>
              <CardVisual c={c} revealed={revealed?.id === c.id ? revealed : null} />
            </button>
          </div>
        ))}
      </div>

      <div className="grid-12">
        <Card className="span-5" title={`${card.network} ${card.kind} card`} subtitle={`\u2022\u2022\u2022\u2022 ${card.last4}, expires ${card.expiry}`} action={<StatusBadge status={card.status} testId="card-status" />} testId="card-actions">
          <div className="stack">
            {card.status === 'expired' && <Alert tone="info" title="This card has expired" testId="card-expired-alert">It can&rsquo;t be used or changed. Use your other card instead.</Alert>}
            {card.status === 'blocked' && <Alert tone="error" title="This card is blocked" testId="card-blocked-alert">It was reported {card.replacedBy ? 'and replaced' : ''}. Use your replacement card.</Alert>}
            {card.status === 'frozen' && <Alert tone="info" title="This card is frozen" testId="card-frozen-alert">Payments and withdrawals are declined until you unfreeze it.</Alert>}
            <div className="row">
              {card.status === 'frozen'
                ? <Button icon={Unlock} loading={busy === 'unfreeze'} onClick={() => act('unfreeze')} testId="card-unfreeze">Unfreeze card</Button>
                : <Button variant="secondary" icon={Lock} disabled={locked} onClick={() => setFreezeOpen(true)} testId="card-freeze">Freeze card</Button>}
              <Button variant="secondary" icon={Eye} disabled={locked} onClick={startReveal} testId="card-reveal">Show card details</Button>
            </div>
            <hr style={{ border: 0, borderTop: '1px solid var(--border)', width: '100%', margin: '4px 0' }} />
            <div>
              <h3 style={{ font: '600 16px/24px var(--font-sans)' }}>Lost or stolen?</h3>
              <p className="small text-2" style={{ margin: '4px 0 12px' }}>We&rsquo;ll block this card for good and send you a new one.</p>
              <Button variant="danger" icon={ShieldAlert} disabled={locked} onClick={() => setReportStep(1)} testId="card-report">Report and replace</Button>
            </div>
          </div>
        </Card>

        <Card className="span-7" title="Spending limits and controls" testId="card-limits"
          footer={<Button loading={busy === 'limits'} disabled={locked} onClick={saveLimits} testId="card-limits-save">Save changes</Button>}>
          {limits && (
            <div className="stack" aria-disabled={locked}>
              {limitErr && <Alert tone="error" testId="card-limits-error">{limitErr}</Alert>}
              <div>
                <div className="row-between"><label htmlFor="lim-daily" className="bob-field__label">Daily spending limit</label><span className="bob-num" style={{ fontWeight: 600 }} data-testid="card-limit-daily-value">{usd(limits.daily)}</span></div>
                <input id="lim-daily" className="range" type="range" min={0} max={max} step={100} value={dollars(limits.daily)} disabled={locked}
                  onChange={(e) => ((v) => setLimits((prev) => ({ ...prev!, daily: Number(v) * 100 })))(e.target.value)} aria-valuetext={usd(limits.daily)} data-testid="card-limit-daily" />
                <div className="row-between small text-2"><span>$0</span><span>{usd(max * 100)}</span></div>
              </div>
              <div>
                <div className="row-between"><label htmlFor="lim-atm" className="bob-field__label">ATM withdrawal limit</label><span className="bob-num" style={{ fontWeight: 600 }} data-testid="card-limit-atm-value">{usd(limits.atm)}</span></div>
                <input id="lim-atm" className="range" type="range" min={0} max={2000} step={20} value={dollars(limits.atm)} disabled={locked}
                  onChange={(e) => ((v) => setLimits((prev) => ({ ...prev!, atm: Number(v) * 100 })))(e.target.value)} aria-valuetext={usd(limits.atm)} data-testid="card-limit-atm" />
                <div className="row-between small text-2"><span>$0</span><span>$2,000.00</span></div>
              </div>
              <div>
                <Switch label="Online payments" description="Shopping on websites and apps." checked={limits.online} disabled={locked} onChange={(v) => setLimits((prev) => ({ ...prev!, online: v }))} testId="card-toggle-online" />
                <Switch label="International use" description="Payments and withdrawals outside the US." checked={limits.international} disabled={locked} onChange={(v) => setLimits((prev) => ({ ...prev!, international: v }))} testId="card-toggle-international" />
                <Switch label="Contactless payments" description="Tap to pay at checkout." checked={limits.contactless} disabled={locked} onChange={(v) => setLimits((prev) => ({ ...prev!, contactless: v }))} testId="card-toggle-contactless" />
              </div>
            </div>
          )}
        </Card>
      </div>

      <div className="grid-12" style={{ marginTop: 24 }}>
        <div className="span-5"><CardActivity cardId={card.id} version={data} /></div>
        <div className="span-7"><ExternalCards /></div>
      </div>

      <Modal open={freezeOpen} destructive title="Freeze this card?" onClose={() => setFreezeOpen(false)} testId="freeze-modal"
        footer={<><Button variant="secondary" onClick={() => setFreezeOpen(false)} testId="freeze-cancel">Keep card active</Button><Button variant="danger" loading={busy === 'freeze'} onClick={() => act('freeze')} tabIndex={-1} testId="freeze-confirm">Freeze card</Button></>}>
        The card ending {card.last4} will stop working for new payments and withdrawals until you unfreeze it. You can unfreeze it any time.
      </Modal>

      <Modal open={reportStep === 1} title="What happened to your card?" onClose={() => setReportStep(0)} testId="report-modal"
        footer={<><Button variant="secondary" onClick={() => setReportStep(0)} testId="report-cancel">Cancel</Button><Button disabled={!reason} onClick={() => setReportStep(2)} testId="report-next">Continue</Button></>}>
        <RadioGroup label="Reason" name="reason" value={reason} onChange={setReason} testId="report-reason"
          options={[{ value: 'lost', label: 'I lost it' }, { value: 'stolen', label: 'It was stolen' }, { value: 'damaged', label: 'It’s damaged' }]} />
      </Modal>
      <Modal open={reportStep === 2} destructive title="Block this card for good?" onClose={() => setReportStep(0)} testId="report-confirm-modal"
        footer={<><Button variant="secondary" onClick={() => setReportStep(1)} testId="report-back">Back</Button><Button variant="danger" loading={busy === 'report'} onClick={report} testId="report-confirm">Block and replace</Button></>}>
        The card ending {card.last4} will be blocked permanently. This can&rsquo;t be undone. We&rsquo;ll issue a new card with a new number.
      </Modal>

      {reveal && (
        <OtpModal open title="Show card details" challenge={reveal} testId="card-reveal-otp" confirmLabel="Show details"
          onVerify={async (code) => {
            const r = await api<{ number: string; cvv: string }>('POST', '/cards/reveal/verify', { challengeId: reveal.id, code });
            setRevealed({ id: card.id, ...r }); setReveal(null);
            toast({ tone: 'info', title: 'Card details shown for 30 seconds' });
          }}
          onAbort={(m) => { setReveal(null); toast({ tone: 'error', title: 'Canceled', message: m }); }}
          onCancel={() => setReveal(null)} />
      )}
    </>
  );
}
