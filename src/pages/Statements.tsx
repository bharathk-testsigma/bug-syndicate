import { useEffect, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { Download, FileSpreadsheet, FileText } from 'lucide-react';
import { api } from '../api/client';
import { fmtDate, useDocumentTitle, useLoad } from '../app/hooks';
import { textPdf } from '../app/pdf';
import type { Account, Txn } from '../backend/types';
import { usd, maskAccount } from '../backend/money';
import { Alert, Button, Column, EmptyState, Modal, PageHeader, Select, StatusBadge, Table, useToast } from '../components/ui';
import { downloadFile, LoadError } from './shared';

type Month = { month: string; count: number; partial: boolean };
type Statement = { account: { name: string; number: string; routing: string; branch: string }; holder: string; address: string; month: string; opening: number; closing: number; totalIn: number; totalOut: number; rows: Txn[]; generatedAt: number };
const monthLabel = (m: string) => new Date(m + '-01T00:00:00').toLocaleDateString('en-US', { month: 'long', year: 'numeric' });
const plain = (p: number) => (p / 100).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

function toPdf(s: Statement) {
  const listed = s.rows.filter((t) => t.category !== 'Refund');
  const pad = (v: string, n: number) => (v.length > n ? v.slice(0, n - 1) + '.' : v).padEnd(n);
  const lines = [
    'BUG SYNDICATE - ACCOUNT STATEMENT', 'Simulated bank for testing. Not a real statement.', '',
    `Account holder : ${s.holder}`, `Address        : ${s.address || '-'}`, `Account        : ${s.account.name} ${s.account.number}`,
    `Routing number : ${s.account.routing}`, `Branch         : ${s.account.branch}`, `Period         : ${monthLabel(s.month)}`, '',
    `Opening balance: USD ${plain(s.opening)}`, `Money in       : USD ${plain(s.totalIn)}`, `Money out      : USD ${plain(s.totalOut)}`, `Closing balance: USD ${plain(s.closing)}`, '',
    '**' + pad('Date', 12) + pad('Description', 32) + pad('Reference', 13) + pad('Status', 10) + 'Amount (USD)'.padStart(15),
    '-'.repeat(84),
    ...(listed.length ? listed.map((t) => pad(new Date(t.createdAt).toLocaleDateString('en-US', { month: '2-digit', day: '2-digit', year: 'numeric' }), 12) + pad(t.counterparty, 32) + pad(t.id, 13) + pad(t.status, 10) + ((t.direction === 'credit' ? '+' : '-') + plain(t.amount)).padStart(15)) : ['No transactions in this period.']),
    '-'.repeat(84), '', `Generated ${new Date(s.generatedAt).toLocaleString('en-US')}`,
  ];
  return textPdf(lines, { title: `Statement ${s.month} ${maskAccount(s.account.number)}` });
}
function toCsv(s: Statement) {
  const localTs = (ms: number) => { const d = new Date(ms); const p = (n: number) => String(n).padStart(2, '0'); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`; };
  const esc = (v: string) => `"${String(v).replace(/"/g, '""')}"`;
  return ['Date (local),Description,Reference,Category,Status,Direction,Amount (USD)', ...s.rows.map((t) => [localTs(t.createdAt), esc(t.counterparty), t.id, esc(t.category), t.status, t.direction, (t.amount / 100).toFixed(2)].join(',')),
    '', `Opening balance,,,,,,${(s.opening / 100).toFixed(2)}`, `Closing balance,,,,,,${(s.closing / 100).toFixed(2)}`].join('\n');
}

export function StatementsPage() {
  useDocumentTitle('Statements');
  const toast = useToast();
  const [params, setParams] = useSearchParams();
  const accts = useLoad(() => api<{ accounts: Account[] }>('GET', '/accounts'));
  const accountId = params.get('account') || accts.data?.accounts[0]?.id || '';
  const months = useLoad(() => accountId ? api<{ months: Month[] }>('GET', `/statements/${accountId}`) : Promise.resolve({ months: [] }), [accountId]);
  const [busy, setBusy] = useState<string | null>(null);
  const [view, setView] = useState<Statement | null>(null);
  useEffect(() => { setView(null); }, [accountId]);

  async function get(m: string) { return api<Statement>('GET', `/statements/${accountId}/${m}`); }
  async function download(m: Month, fmt: 'pdf' | 'csv') {
    setBusy(m.month + fmt);
    try {
      await new Promise((r) => setTimeout(r, 900)); // statements take a moment to generate
      if (m.count > 30) await new Promise(() => {}); // large months are generated in the background
      const s = await get(m.month);
      const name = `bug-syndicate-statement-${m.month}.${fmt}`;
      if (fmt === 'pdf') downloadFile(name, toPdf(s)); else downloadFile(name, toCsv(s));
      toast({ tone: 'success', title: 'Statement downloaded', message: `${monthLabel(m.month)} as ${fmt.toUpperCase()}.` });
    } catch (e: any) { toast({ tone: 'error', title: 'Download failed', message: e.message }); }
    finally { setBusy(null); }
  }
  async function open(m: Month) {
    setBusy(m.month + 'view');
    try { setView(await get(m.month)); } catch (e: any) { toast({ tone: 'error', title: 'Couldn’t open statement', message: e.message }); }
    finally { setBusy(null); }
  }

  const cols: Column<Month>[] = [
    { key: 'month', label: 'Month', render: (m) => <div><strong>{monthLabel(m.month)}</strong>{m.partial && <div className="small text-2">Month to date</div>}</div> },
    { key: 'count', label: 'Transactions', numeric: true, render: (m) => m.count.toLocaleString('en-US') },
    { key: 'act', label: 'Download', render: (m) => (
      <div className="row" style={{ gap: 6, flexWrap: 'nowrap' }}>
        <Button size="sm" variant="ghost" onClick={() => open(m)} loading={busy === m.month + 'view'} testId={`statement-${m.month}-view`}>View</Button>
        <Button size="sm" variant="secondary" icon={FileText} loading={busy === m.month + 'pdf'} onClick={() => download(m, 'pdf')} testId={`statement-${m.month}-pdf`}>PDF</Button>
        <Button size="sm" variant="secondary" icon={FileSpreadsheet} loading={busy === m.month + 'csv'} onClick={() => download(m, 'csv')} testId={`statement-${m.month}-csv`}>CSV</Button>
      </div>
    ) },
  ];

  return (
    <>
      <PageHeader title="Statements" subtitle="Monthly statements for each account, as PDF or CSV." />
      <div className="stack">
        {accts.error && <LoadError message={accts.error.message} onRetry={accts.reload} testId="statements-error" />}
        <div style={{ maxWidth: 420 }}>
          <Select label="Account" value={accountId} onChange={(e) => setParams({ account: e.target.value }, { replace: true })} testId="statement-account"
            options={(accts.data?.accounts || []).map((a) => ({ value: a.id, label: `${a.name} ${maskAccount(a.number)}` }))} />
        </div>
        {months.error && <LoadError message={months.error.message} onRetry={months.reload} testId="months-error" />}
        <Table caption="Statements" columns={cols} rows={months.data?.months || []} rowKey={(m) => m.month} loading={months.loading} testId="statements-table"
          empty={<EmptyState icon={FileText} title="No statements yet" message="Your first statement will be ready at the end of the month." testId="statements-empty" />} />
      </div>
      <Modal open={!!view} wide title={view ? `${monthLabel(view.month)} statement` : ''} onClose={() => setView(null)} testId="statement-modal"
        footer={view && <Button icon={Download} onClick={() => downloadFile(`bug-syndicate-statement-${view.month}.pdf`, toPdf(view))} testId="statement-modal-pdf">Download PDF</Button>}>
        {view && (
          <div className="stack" style={{ color: 'var(--text)' }}>
            <div className="stat-row">
              <div className="stat"><div className="small text-2">Opening</div><div className="stat__value" data-testid="statement-opening">{usd(view.opening)}</div></div>
              <div className="stat"><div className="small text-2">Money in</div><div className={view.totalIn ? 'stat__value text-success' : 'stat__value'}>{view.totalIn ? '+' : ''}{usd(view.totalIn)}</div></div>
              <div className="stat"><div className="small text-2">Money out</div><div className="stat__value">{view.totalOut ? '−' : ''}{usd(view.totalOut)}</div></div>
              <div className="stat"><div className="small text-2">Closing</div><div className="stat__value" data-testid="statement-closing">{usd(view.closing)}</div></div>
            </div>
            {view.rows.length === 0 ? <Alert tone="info" testId="statement-no-txns">No transactions in this month.</Alert> : (
              <div style={{ maxHeight: 320, overflow: 'auto' }}>
                <table className="bob-table" data-testid="statement-rows">
                  <thead><tr><th>Date</th><th>Description</th><th>Status</th><th className="is-num">Amount</th></tr></thead>
                  <tbody>{view.rows.map((t) => <tr key={t.id}><td>{fmtDate(t.createdAt)}</td><td>{t.counterparty}</td><td><StatusBadge status={t.status} /></td><td className="is-num"><span className={t.direction === 'credit' ? 'bob-table__credit' : 'bob-table__debit'}>{t.direction === 'credit' ? '+' : '−'}{usd(t.amount)}</span></td></tr>)}</tbody>
                </table>
              </div>
            )}
          </div>
        )}
      </Modal>
    </>
  );
}
