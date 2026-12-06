import { useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { Bell, CreditCard, Info, LifeBuoy, MessageSquarePlus, Receipt, ShieldCheck, Zap } from 'lucide-react';
import { api } from '../api/client';
import { useAuth } from '../app/auth';
import { fmtDateTime, relDay, splitError, useDocumentTitle, useLoad } from '../app/hooks';
import type { Notification, Ticket } from '../backend/types';
import { Alert, Button, Card, Column, EmptyState, PageHeader, Select, Skeleton, StatusBadge, Table, Tabs, TextArea, TextInput, useToast } from '../components/ui';
import { LoadError } from './shared';

const KIND_ICON = { transaction: Receipt, security: ShieldCheck, card: CreditCard, bill: Zap, support: LifeBuoy, info: Info };

export function NotificationsPage() {
  useDocumentTitle('Notifications');
  const { refresh } = useAuth();
  const [tab, setTab] = useState('all');
  const { data, error, loading, reload, setData } = useLoad(() => api<{ notifications: Notification[]; unread: number }>('GET', '/notifications'));
  const items = (data?.notifications || []).filter((n) => tab === 'all' || !n.read);

  async function markRead(n: Notification) {
    if (n.read || !data) return;
    setData({ notifications: data.notifications.map((x) => (x.id === n.id ? { ...x, read: true } : x)), unread: data.unread - 1 });
    await api('POST', `/notifications/${n.id}/read`).catch(() => {}); refresh();
  }
  async function markAll() {
    await api('POST', '/notifications/read-all'); await reload(true); refresh();
  }
  return (
    <>
      <PageHeader title="Notifications" actions={<Button variant="secondary" disabled={!data?.unread} onClick={markAll} testId="notifications-read-all">Mark all as read</Button>} />
      <div className="stack">
        <Tabs label="Filter notifications" active={tab} onChange={setTab} testId="notifications-tabs" tabs={[{ id: 'all', label: 'All', count: data?.notifications.length }, { id: 'unread', label: 'Unread', count: data?.unread }]} />
        {error && <LoadError message={error.message} onRetry={reload} testId="notifications-error" />}
        <div className="list-card" data-testid="notifications-list">
          {loading && !data ? <div style={{ padding: 16 }}><Skeleton variant="row" count={4} /></div>
            : items.length === 0 ? <EmptyState icon={Bell} title={tab === 'unread' ? 'You’re all caught up' : 'No notifications'} message={tab === 'unread' ? 'You have no unread notifications.' : 'We’ll let you know about transactions, bills and security here.'} testId="notifications-empty" />
            : items.map((n) => {
              const Icon = KIND_ICON[n.kind];
              return (
                <div key={n.id} className="notif" data-unread={!n.read} data-testid={`notification-${n.id}`}>
                  <div className="notif__icon"><Icon size={18} strokeWidth={1.75} aria-hidden /></div>
                  <div className="grow">
                    <div className="row-between"><strong>{n.title}</strong><span className="small text-2">{relDay(n.createdAt)}</span></div>
                    <p className="text-2" style={{ marginTop: 2 }}>{n.body}</p>
                    {!n.read && <button type="button" className="bob-linkbtn small" style={{ marginTop: 6 }} onClick={() => markRead(n)} data-testid={`notification-${n.id}-read`}>Mark as read</button>}
                  </div>
                </div>
              );
            })}
        </div>
      </div>
    </>
  );
}

export function SupportPage() {
  useDocumentTitle('Help');
  const navigate = useNavigate();
  const toast = useToast();
  const { data, error, loading, reload } = useLoad(() => api<{ tickets: Ticket[] }>('GET', '/tickets'));
  const [creating, setCreating] = useState(false);
  const [form, setForm] = useState({ subject: '', category: '', message: '', reference: '' });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);

  async function create(e: React.FormEvent) {
    e.preventDefault();
    const errs: Record<string, string> = {};
    if (form.subject.trim().length < 5) errs.subject = 'Write a subject between 5 and 100 characters.';
    if (!form.category) errs.category = 'Choose a topic.';
    if (form.message.trim().length < 10) errs.message = 'Describe the problem in 10 to 2,000 characters.';
    setErrors(errs);
    if (Object.keys(errs).length) return;
    setBusy(true);
    try {
      const r = await api<{ ticket: Ticket }>('POST', '/tickets', form);
      toast({ tone: 'success', title: 'Request sent', message: `Your reference is ${r.ticket.id}.` });
      navigate(`/support/${r.ticket.id}`);
    } catch (err) { const s = splitError(err); setErrors({ [s.field || 'message']: s.message }); }
    finally { setBusy(false); }
  }

  const cols: Column<Ticket>[] = [
    { key: 'id', label: 'Reference', render: (t) => <span className="bob-num">{t.id}</span> },
    { key: 'subject', label: 'Subject', render: (t) => <div><strong>{t.subject}</strong><div className="small text-2">{t.category}</div></div> },
    { key: 'status', label: 'Status', render: (t) => <StatusBadge status={t.status} testId={`ticket-${t.id}-status`} /> },
    { key: 'updated', label: 'Last update', render: (t) => relDay(t.updatedAt) },
  ];

  return (
    <>
      <PageHeader title="Help" subtitle="Ask us anything. We reply within 1 working day." actions={!creating && <Button icon={MessageSquarePlus} onClick={() => setCreating(true)} testId="ticket-new">New request</Button>} />
      <div className="stack-lg">
        {creating && (
          <Card title="New support request" testId="ticket-form-card">
            <form className="stack" onSubmit={create} noValidate data-testid="ticket-form">
              <div className="form-grid">
                <TextInput label="Subject" value={form.subject} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, subject: v })))(e.target.value)} error={errors.subject} maxLength={100} testId="ticket-subject" required />
                <Select label="Topic" placeholder="Choose a topic" value={form.category} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, category: v })))(e.target.value)} error={errors.category} testId="ticket-category"
                  options={['Account', 'Transfers', 'Cards', 'Bills', 'Other'].map((c) => ({ value: c, label: c }))} />
                {form.category === 'Transfers' && <TextInput label="Transfer reference" value={form.reference} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, reference: v.toUpperCase() })))(e.target.value)} error={errors.reference} hint="Starts with BGS. You’ll find it on your transfer receipt." maxLength={20} testId="ticket-reference" required />}
                <div className="full"><TextArea label="What happened?" value={form.message} onChange={(e) => ((v) => setForm((prev) => ({ ...prev, message: v })))(e.target.value)} error={errors.message} maxLength={2000} hint={`${form.message.length}/2,000 characters. Don’t include your password or OTP.`} testId="ticket-message" required /></div>
              </div>
              <div className="row" style={{ justifyContent: 'flex-end' }}>
                <Button variant="secondary" onClick={() => { setCreating(false); setErrors({}); }} testId="ticket-cancel">Cancel</Button>
                <Button type="submit" loading={busy} testId="ticket-submit">Send request</Button>
              </div>
            </form>
          </Card>
        )}
        {error && <LoadError message={error.message} onRetry={reload} testId="tickets-error" />}
        <Table caption="Support requests" columns={cols} rows={data?.tickets || []} rowKey={(t) => t.id} loading={loading && !data} testId="tickets-table"
          onRowClick={(t) => navigate(`/support/${t.id}`)} rowLabel={(t) => `${t.id}: ${t.subject}, ${t.status}. Open`}
          empty={<EmptyState icon={LifeBuoy} title="No support requests" message="If something isn’t working, send us a request." testId="tickets-empty" />} />
      </div>
    </>
  );
}

export function TicketPage() {
  const { id = '' } = useParams();
  const toast = useToast();
  const { data, error, loading, reload, setData } = useLoad(() => api<{ ticket: Ticket }>('GET', `/tickets/${id}`), [id]);
  const [reply, setReply] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const t = data?.ticket;
  useDocumentTitle(t ? `${t.id} ${t.subject}` : 'Support request');

  async function send(e: React.FormEvent) {
    e.preventDefault();
    if (reply.trim().length < 2) { setErr('Write a reply between 2 and 2,000 characters.'); return; }
    setBusy(true);
    try { const r = await api<{ ticket: Ticket }>('POST', `/tickets/${id}/messages`, { text: reply }); setData(r); setReply(''); setErr(null); }
    catch (e2) { setErr(splitError(e2).message); }
    finally { setBusy(false); }
  }
  async function resolve() {
    try { const r = await api<{ ticket: Ticket }>('POST', `/tickets/${id}/resolve`); setData(r); toast({ tone: 'success', title: 'Request closed' }); }
    catch (e2) { toast({ tone: 'error', title: 'Couldn’t close', message: splitError(e2).message }); }
  }

  if (error) return <><PageHeader title="Support request" crumbs={[{ label: 'Help', to: '/support' }, { label: id }]} /><LoadError message={error.message} onRetry={reload} testId="ticket-error" /></>;
  if (loading || !t) return <Skeleton variant="rect" height="300px" />;
  return (
    <>
      <PageHeader title={t.subject} subtitle={<>{t.category}, opened {fmtDateTime(t.createdAt)}. Reference {t.id}</>} crumbs={[{ label: 'Help', to: '/support' }, { label: t.id }]}
        actions={<><StatusBadge status={t.status} testId="ticket-status" />{t.status !== 'resolved' && <Button variant="secondary" onClick={resolve} testId="ticket-resolve">Mark as resolved</Button>}</>} />
      <Card testId="ticket-thread">
        <div className="stack" role="log" aria-label="Conversation">
          {t.messages.map((m, i) => (
            <div key={i} className={'ticket-msg' + (m.from === 'user' ? ' ticket-msg--user' : '')} data-testid={`ticket-message-${i}`}>
              <div className="small text-2" style={{ marginBottom: 4 }}>{m.from === 'user' ? 'You' : 'Bug Syndicate support'}, {relDay(m.at)}</div>
              <div style={{ whiteSpace: 'pre-wrap' }}>{m.text}</div>
            </div>
          ))}
        </div>
        <form className="stack" onSubmit={send} noValidate style={{ marginTop: 20 }} data-testid="ticket-reply-form">
          {t.status === 'resolved' && <Alert tone="info">This request is resolved. Replying will reopen it.</Alert>}
          <TextArea label="Your reply" value={reply} onChange={(e) => { setReply(e.target.value); setErr(null); }} error={err} rows={3} maxLength={2000} testId="ticket-reply" />
          <div className="row" style={{ justifyContent: 'space-between' }}><Link to="/support">Back to all requests</Link><Button type="submit" loading={busy} testId="ticket-reply-send">Send reply</Button></div>
        </form>
      </Card>
    </>
  );
}
