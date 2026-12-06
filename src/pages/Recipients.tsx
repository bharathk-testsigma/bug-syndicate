import { useEffect, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { Pencil, Send, ShieldCheck, Trash2, UserPlus, Users } from 'lucide-react';
import { api } from '../api/client';
import { fmtDate, splitError, useDocumentTitle, useLoad } from '../app/hooks';
import type { Recipient, PublicChallenge } from '../backend/types';
import { maskAccount, validRouting } from '../backend/money';
import { OtpModal } from '../components/Otp';
import { Alert, Button, Column, Drawer, EmptyState, Modal, PageHeader, SearchField, StatusBadge, Table, TextInput, useToast } from '../components/ui';
import { LoadError } from './shared';

const blank = { name: '', accountNumber: '', confirmAccountNumber: '', routing: '', nickname: '' };

export function RecipientsPage() {
  useDocumentTitle('Recipients');
  const toast = useToast();
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  const { data, error, loading, reload } = useLoad(() => api<{ recipients: Recipient[]; total?: number }>('GET', '/recipients'));
  const [q, setQ] = useState('');
  const [adding, setAdding] = useState(params.get('add') === '1');
  const [form, setForm] = useState(blank);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [formError, setFormError] = useState<string | null>(null);
  const [bank, setBank] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [verify, setVerify] = useState<{ challenge: PublicChallenge; name: string } | null>(null);
  const [del, setDel] = useState<Recipient | null>(null);
  const [edit, setEdit] = useState<Recipient | null>(null);
  const [nick, setNick] = useState('');

  useEffect(() => { if (params.get('add') === '1') { setAdding(true); params.delete('add'); setParams(params, { replace: true }); } }, [params, setParams]);

  const rows = (data?.recipients || []).filter((b) => !q || [b.name, b.nickname, b.bank, b.accountNumber].some((v) => v.toLowerCase().includes(q.toLowerCase())));
  const set = (k: keyof typeof blank) => (e: React.ChangeEvent<HTMLInputElement>) => { ((v) => setForm((prev) => ({ ...prev, [k]: k === 'routing' ? v.replace(/\D/g, '') : v })))(e.target.value); setErrors((x) => ({ ...x, [k]: '' })); };

  async function lookupRouting() {
    setBank(null);
    if (!validRouting(form.routing)) { if (form.routing) setErrors((x) => ({ ...x, routing: 'Enter a valid 9-digit routing number, like 112000134.' })); return; }
    try { const r = await api<{ bank: string }>('GET', `/routing/${form.routing}`); setBank(r.bank); } catch { /* shown on submit */ }
  }

  async function add(e: React.FormEvent) {
    e.preventDefault(); setFormError(null);
    const errs: Record<string, string> = {};
    if (!form.name.trim()) errs.name = 'Enter the account holder’s name.';
    if (!/^\d{8,18}$/.test(form.accountNumber.replace(/\s/g, ''))) errs.accountNumber = 'Enter a valid account number. It has 8 to 18 digits.';
    if (form.confirmAccountNumber.replace(/\s/g, '') !== form.accountNumber.replace(/\s/g, '')) errs.confirmAccountNumber = 'The account numbers don’t match.';
    if (!validRouting(form.routing)) errs.routing = 'Enter a valid 9-digit routing number, like 112000134.';
    setErrors(errs);
    if (Object.keys(errs).length) return;
    setBusy(true);
    try {
      const r = await api<{ recipient: Recipient; challenge: PublicChallenge }>('POST', '/recipients', form);
      setAdding(false); setForm(blank); setBank(null);
      setVerify({ challenge: r.challenge, name: r.recipient.name });
      reload(true);
    } catch (err) {
      const s = splitError(err);
      if (s.field && s.field in blank) setErrors({ [s.field]: s.message }); else setFormError(s.message);
    } finally { setBusy(false); }
  }

  async function startVerify(b: Recipient) {
    try { const r = await api<{ challenge: PublicChallenge }>('POST', `/recipients/${b.id}/verify`); setVerify({ challenge: r.challenge, name: b.name }); }
    catch (e) { toast({ tone: 'error', title: 'Couldn’t start verification', message: splitError(e).message }); }
  }
  async function remove() {
    if (!del) return;
    setBusy(true);
    try { await api('DELETE', `/recipients/${del.id}`); toast({ tone: 'success', title: `${del.name} removed` }); setDel(null); reload(true); }
    catch (e) { toast({ tone: 'error', title: 'Couldn’t remove recipient', message: splitError(e).message }); }
    finally { setBusy(false); }
  }
  async function saveNick() {
    if (!edit) return;
    setBusy(true);
    try { await api('PATCH', `/recipients/${edit.id}`, { nickname: nick }); toast({ tone: 'success', title: 'Nickname saved' }); setEdit(null); reload(true); }
    catch (e) { toast({ tone: 'error', title: 'Couldn’t save', message: splitError(e).message }); }
    finally { setBusy(false); }
  }

  const cols: Column<Recipient>[] = [
    { key: 'name', label: 'Name', render: (b) => <div><strong>{b.name}</strong>{b.nickname && <div className="small text-2">{b.nickname}</div>}</div> },
    { key: 'bank', label: 'Bank', render: (b) => <div>{b.bank}<div className="small text-2 bob-num">{maskAccount(b.accountNumber)}, routing {b.routing}</div></div> },
    { key: 'status', label: 'Status', render: (b) => <StatusBadge status={b.verified ? 'verified' : 'unverified'} testId={`recipient-${b.id}-status`} /> },
    { key: 'added', label: 'Added', render: (b) => fmtDate(b.createdAt) },
    {
      key: 'actions', label: 'Actions', render: (b) => (
        <div className="row" style={{ gap: 4, flexWrap: 'nowrap' }}>
          <Button size="sm" icon={Send} onClick={() => navigate(`/transfer?to=${b.id}`)} testId={`recipient-${b.id}-send`}>Send</Button>
          {!b.verified && <Button size="sm" variant="secondary" icon={ShieldCheck} onClick={() => startVerify(b)} testId={`recipient-${b.id}-verify`}>Verify</Button>}
          <button type="button" className="icon-btn" aria-label={`Edit nickname for ${b.name}`} onClick={() => { setEdit(b); setNick(b.nickname); }} data-testid={`recipient-${b.id}-edit`}><Pencil size={18} strokeWidth={1.75} aria-hidden /></button>
          <button type="button" className="icon-btn" aria-label={`Remove ${b.name}`} onClick={() => setDel(b)} data-testid={`recipient-${b.id}-delete`}><Trash2 size={18} strokeWidth={1.75} aria-hidden /></button>
        </div>
      ),
    },
  ];

  return (
    <>
      <PageHeader title="Recipients" subtitle={data?.total !== undefined ? <><span data-testid="recipients-count">{data.total} saved {data.total === 1 ? 'recipient' : 'recipients'}</span>. People and accounts you can send money to.</> : 'People and accounts you can send money to.'} actions={<Button icon={UserPlus} onClick={() => setAdding(true)} testId="recipient-add">Add recipient</Button>} />
      {error && <LoadError message={error.message} onRetry={reload} testId="recipients-error" />}
      <div className="stack">
        {(data?.recipients.length || 0) > 0 && <SearchField value={q} onChange={setQ} placeholder="Search by name, nickname or bank" testId="recipient-search" />}
        <Table caption="Recipients" columns={cols} rows={rows} rowKey={(b) => b.id} loading={loading && !data} testId="recipients-table"
          empty={q
            ? <EmptyState icon={Users} title={`No recipients match “${q}”`} message="Check the spelling or clear the search." actions={<Button variant="secondary" onClick={() => setQ('')} testId="recipient-clear-search">Clear search</Button>} testId="recipients-no-results" />
            : <EmptyState icon={Users} title="No recipients yet" message="Add someone to start sending money." actions={<Button onClick={() => setAdding(true)} testId="recipient-add-empty">Add recipient</Button>} testId="recipients-empty" />} />
      </div>

      <Drawer open={adding} title="Add a recipient" onClose={() => { setAdding(false); setErrors({}); setFormError(null); }} testId="recipient-form-drawer"
        footer={<><Button variant="secondary" onClick={() => setAdding(false)} testId="recipient-form-cancel">Cancel</Button><Button type="submit" form="ben-form" loading={busy} testId="recipient-form-submit">Add and verify</Button></>}>
        <form id="ben-form" className="stack" onSubmit={add} noValidate data-testid="recipient-form">
          <p className="text-2">We&rsquo;ll check the account and send you a code to confirm. Demo: account <span className="code-chip">00000000</span> is always &ldquo;not found&rdquo;.</p>
          {formError && <Alert tone="error" testId="recipient-form-error">{formError}</Alert>}
          <TextInput label="Account holder&rsquo;s name" value={form.name} onChange={set('name')} error={errors.name} testId="recipient-name" required />
          <TextInput label="Account number" inputMode="numeric" value={form.accountNumber} onChange={set('accountNumber')} error={errors.accountNumber} testId="recipient-account" required autoComplete="off" />
          <TextInput label="Confirm account number" inputMode="numeric" value={form.confirmAccountNumber} onChange={set('confirmAccountNumber')} error={errors.confirmAccountNumber} testId="recipient-confirm-account" required autoComplete="off" onPaste={(e) => e.preventDefault()} hint="Type it again. Pasting is turned off to avoid mistakes." />
          <TextInput label="Routing number" inputMode="numeric" value={form.routing} onChange={set('routing')} onBlur={lookupRouting} error={errors.routing} success={bank} maxLength={9} hint="9 digits, on the bottom left of a check. Bug Syndicate is 112000134." testId="recipient-routing" required />
          <TextInput label="Nickname (optional)" value={form.nickname} onChange={set('nickname')} error={errors.nickname} maxLength={20} testId="recipient-nickname" />
        </form>
      </Drawer>

      {verify && (
        <OtpModal open title={`Verify ${verify.name}`} challenge={verify.challenge} testId="recipient-otp" confirmLabel="Verify recipient"
          onVerify={async (code) => {
            await api('POST', '/recipients/verify', { challengeId: verify.challenge.id, code });
            toast({ tone: 'success', title: `${verify.name} is verified`, message: 'You can now send up to $5,000.00 per transfer.' });
            setVerify(null); reload(true);
          }}
          onAbort={(m) => { setVerify(null); toast({ tone: 'error', title: 'Verification canceled', message: m }); reload(true); }}
          onCancel={() => { setVerify(null); toast({ tone: 'info', title: 'Saved as unverified', message: 'You can send up to $1,000.00 until you verify.' }); reload(true); }} />
      )}

      <Modal open={!!del} destructive title={`Remove ${del?.name}?`} onClose={() => setDel(null)} testId="recipient-delete-modal"
        footer={<><Button variant="secondary" onClick={() => setDel(null)} testId="recipient-delete-cancel">Keep</Button><Button variant="danger" loading={busy} onClick={remove} testId="recipient-delete-confirm">Remove</Button></>}>
        You won&rsquo;t be able to send money to this account until you add it again. Past transactions stay in your history.
      </Modal>

      <Modal open={!!edit} title="Edit nickname" onClose={() => setEdit(null)} testId="recipient-edit-modal"
        footer={<><Button variant="secondary" onClick={() => setEdit(null)} testId="recipient-edit-cancel">Cancel</Button><Button loading={busy} onClick={saveNick} testId="recipient-edit-save">Save</Button></>}>
        <TextInput label="Nickname" value={nick} onChange={(e) => setNick(e.target.value)} maxLength={20} hint="Up to 20 characters." testId="recipient-edit-nickname" data-autofocus />
      </Modal>
    </>
  );
}
