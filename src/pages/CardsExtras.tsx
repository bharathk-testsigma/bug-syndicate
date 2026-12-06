// Cards: activity for the selected card, and cards from other banks.
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { CreditCard, Plus } from 'lucide-react';
import { api } from '../api/client';
import { splitError, useLoad } from '../app/hooks';
import { Button, Card, EmptyState, Modal, Skeleton, TextInput, useToast } from '../components/ui';

type CardEvent = { id: string; at: number; text: string };
type ExternalCard = { id: string; network: string; last4: string; expiry: string; holder: string; nickname: string };

const when = (ms: number) => new Date(ms).toLocaleString('en-US', { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });

export function CardActivity({ cardId, version }: { cardId: string; version: unknown }) {
  const act = useLoad(() => api<{ events: CardEvent[] }>('GET', `/cards/${cardId}/activity`), [cardId]);
  useEffect(() => { act.reload(true); }, [version]); // eslint-disable-line react-hooks/exhaustive-deps
  const events = act.data?.events || [];
  return (
    <Card title="Card activity" subtitle="Changes made to this card." testId="card-activity">
      {act.loading && !act.data ? <Skeleton lines={3} />
        : events.length === 0 ? <p className="text-2" data-testid="card-activity-empty">No changes yet.</p>
        : <ul className="card-activity" data-testid="card-activity-list">
            {events.map((e) => <li key={e.id} data-testid="card-activity-item"><span>{e.text}</span><time className="small text-2" dateTime={new Date(e.at).toISOString()}>{when(e.at)}</time></li>)}
          </ul>}
    </Card>
  );
}

/** Card number with live formatting. The field is rebuilt after each group of four so the spacing stays right;
 *  input arriving while it is being rebuilt (the first 40 ms) is not kept. */
const rebuiltAt = { t: 0 };
function CardNumberField({ value, onChange, error }: { value: string; onChange: (v: string) => void; error?: string }) {
  const group = Math.floor(value.length / 4);
  const ref = useRef<HTMLInputElement>(null);
  const first = useRef(true);
  useLayoutEffect(() => {
    if (first.current) { first.current = false; return; }
    rebuiltAt.t = performance.now();
    const el = ref.current; if (el) { el.focus(); el.setSelectionRange(el.value.length, el.value.length); }
  }, [group]);
  const shown = value.replace(/(\d{4})(?=\d)/g, '$1 ');
  return (
    <TextInput key={group} ref={ref} label="Card number" inputMode="numeric" autoComplete="cc-number" value={shown} maxLength={19}
      onChange={(e) => {
        const digits = e.target.value.replace(/\D/g, '').slice(0, 16);
        if (digits.length > value.length && digits.length - value.length < 4 && performance.now() - rebuiltAt.t < 40) return;
        onChange(digits);
      }} error={error} testId="ext-number" required />
  );
}

export function ExternalCards() {
  const toast = useToast();
  const list = useLoad(() => api<{ cards: ExternalCard[] }>('GET', '/cards/external'));
  const [open, setOpen] = useState(false);
  const [form, setForm] = useState({ holder: '', number: '', expiry: '', nickname: '' });
  const [errs, setErrs] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const cards = list.data?.cards || [];

  async function submit(e: React.FormEvent) {
    e.preventDefault(); setBusy(true); setErrs({});
    try {
      const r = await api<{ card: ExternalCard }>('POST', '/cards/external', form);
      toast({ tone: 'success', title: 'Card added', message: `${r.card.network} ending ${r.card.last4}.` });
      setOpen(false); setForm({ holder: '', number: '', expiry: '', nickname: '' }); list.reload(true);
    } catch (err) {
      const s = splitError(err);
      setErrs(s.field ? { [s.field]: s.message } : { form: s.message });
    } finally { setBusy(false); }
  }
  const expiry = (v: string) => { const d = v.replace(/\D/g, '').slice(0, 4); return d.length > 2 ? d.slice(0, 2) + '/' + d.slice(2) : d; };

  return (
    <Card title="Cards from other banks" subtitle="Add a debit or credit card you hold elsewhere." testId="ext-cards"
      action={<Button size="sm" variant="secondary" icon={Plus} onClick={() => { setOpen(true); setErrs({}); }} testId="ext-add">Add a card</Button>}>
      {list.loading && !list.data ? <Skeleton lines={2} />
        : cards.length === 0 ? <EmptyState icon={CreditCard} title="No other cards yet" message="Cards you add show up here." testId="ext-empty" />
        : <ul className="card-activity" data-testid="ext-list">
            {cards.map((c) => <li key={c.id} data-testid={`ext-card-${c.last4}`}><span><strong>{c.nickname || c.network}</strong> ending <span className="bob-num">{c.last4}</span></span><span className="small text-2">{c.holder}, expires {c.expiry}</span></li>)}
          </ul>}
      <Modal open={open} title="Add a card" onClose={() => setOpen(false)} testId="ext-modal"
        footer={<><Button variant="secondary" onClick={() => setOpen(false)} testId="ext-cancel">Cancel</Button><Button type="submit" form="ext-form" loading={busy} testId="ext-submit">Add card</Button></>}>
        <form id="ext-form" className="stack" onSubmit={submit} noValidate data-testid="ext-form">
          {errs.form && <p className="error-text" role="alert">{errs.form}</p>}
          <TextInput label="Name on card" autoComplete="cc-name" value={form.holder} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, holder: v })))(e.target.value)} error={errs.holder} testId="ext-holder" required />
          <CardNumberField value={form.number} onChange={(v) => setForm((f) => ({ ...f, number: v }))} error={errs.number} />
          <TextInput label="Expiry (MM/YY)" inputMode="numeric" autoComplete="cc-exp" value={form.expiry} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, expiry: expiry(v) })))(e.target.value)} error={errs.expiry} testId="ext-expiry" required />
          <TextInput label="Nickname (optional)" value={form.nickname} maxLength={30} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, nickname: v })))(e.target.value)} testId="ext-nickname" />
        </form>
      </Modal>
    </Card>
  );
}
