import { useEffect, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { Download, SearchX } from 'lucide-react';
import { api } from '../api/client';
import { fmtDateTime, useDocumentTitle, useLoad } from '../app/hooks';
import type { Account, Txn } from '../backend/types';
import { usd, maskAccount } from '../backend/money';
import { Button, Column, EmptyState, PageHeader, Pagination, SearchField, Select, StatusBadge, Table, TextInput, useToast } from '../components/ui';
import { downloadFile, LoadError, TxnDrawer } from './shared';

type Page = { items: Txn[]; total: number; page: number; pageSize: number; categories: string[] ; counts?: Record<'success' | 'pending' | 'failed' | 'reversed', number> };
const KEYS = ['q', 'accountId', 'direction', 'status', 'category', 'from', 'to', 'sort', 'dir', 'page', 'pageSize'] as const;

export function TransactionsPage() {
  useDocumentTitle('Transactions');
  const toast = useToast();
  const [params, setParams] = useSearchParams();
  const get = (k: string, d = '') => params.get(k) ?? d;
  const [q, setQ] = useState(get('q'));
  const [openId, setOpenId] = useState<string | null>(params.get('open'));
  const accts = useLoad(() => api<{ accounts: Account[] }>('GET', '/accounts'));
  const query = Object.fromEntries(KEYS.map((k) => [k, params.get(k) || undefined]));
  const { data, error, loading, reload } = useLoad(() => api<Page>('GET', '/transactions', undefined, { pageSize: 10, ...query }), [params.toString()]);
  const counts = data?.counts;

  // Debounce the search box into the URL.
  useEffect(() => {
    const t = setTimeout(() => { if ((params.get('q') || '') !== q) update({ q, page: '' }); }, 300);
    return () => clearTimeout(t);
  }, [q]); // eslint-disable-line react-hooks/exhaustive-deps

  function update(patch: Record<string, string>) {
    const next = new URLSearchParams(params);
    for (const [k, v] of Object.entries(patch)) { if (v) next.set(k, v); else next.delete(k); }
    next.delete('open');
    setParams(next, { replace: true });
  }
  const sort = { key: get('sort', 'date'), dir: (get('dir', 'desc') as 'asc' | 'desc') };
  const filtered = KEYS.some((k) => !['sort', 'dir', 'page', 'pageSize'].includes(k) && params.get(k));
  const [exporting, setExporting] = useState(false);

  async function exportCsv() {
    setExporting(true);
    try {
      const r = await api<{ items: Txn[] }>('GET', '/transactions/export', undefined, query);
      const esc = (v: string) => `"${String(v).replace(/"/g, '""')}"`;
      const localTs = (ms: number) => { const d = new Date(ms); const p = (n: number) => String(n).padStart(2, '0'); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`; };
      const lines = ['Reference,Date (local),Description,Category,Method,Direction,Amount (USD),Status,Note', ...r.items.map((t) => [t.id, localTs(t.createdAt), esc(t.counterparty), esc(t.category), t.method, t.direction, (t.amount / 100).toFixed(2), t.status, esc(t.remarks || '')].join(','))];
      downloadFile(`bug-syndicate-transactions-${new Date().toISOString().slice(0, 10)}.csv`, lines.join('\n'));
      toast({ tone: 'success', title: 'Export ready', message: `${r.items.length.toLocaleString('en-US')} transactions downloaded as CSV.` });
    } catch (e: any) { toast({ tone: 'error', title: 'Export failed', message: e.message }); }
    finally { setExporting(false); }
  }

  const cols: Column<Txn>[] = [
    { key: 'date', label: 'Date', sortable: true, render: (t) => <span style={{ whiteSpace: 'nowrap' }}>{fmtDateTime(t.createdAt)}</span> },
    { key: 'desc', label: 'Description', render: (t) => <div><strong>{t.counterparty}</strong><div className="small text-2">{t.category}, {t.method}, <span className="bob-num">{t.id}</span></div></div> },
    { key: 'status', label: 'Status', render: (t) => t.status === 'success' ? <span className="small text-2" data-testid={`txn-row-${t.id}-status`} data-status="success">Completed</span> : <StatusBadge status={t.status} testId={`txn-row-${t.id}-status`} /> },
    { key: 'amount', label: 'Amount', numeric: true, sortable: true, render: (t) => <span className={t.direction === 'credit' ? 'bob-table__credit' : 'bob-table__debit'} style={{ textDecoration: t.status === 'failed' || t.status === 'reversed' ? 'line-through' : undefined }} data-testid={`txn-row-${t.id}-amount`}>{t.direction === 'credit' ? '+' : '−'}{usd(t.amount)}</span> },
  ];

  return (
    <>
      <PageHeader title="Transactions" subtitle="Search, filter and export your history." actions={<Button variant="secondary" icon={Download} loading={exporting} onClick={exportCsv} testId="txn-export">Export CSV</Button>} />
      <div className="stack">
        <div className="filters" data-testid="txn-filters">
          <SearchField value={q} onChange={setQ} placeholder="Search by name, reference or note" testId="txn-search" />
          <Select label="Account" value={get('accountId')} onChange={(e) => update({ accountId: e.target.value, page: '' })} testId="txn-filter-account"
            options={[{ value: '', label: 'All accounts' }, ...(accts.data?.accounts || []).map((a) => ({ value: a.id, label: `${a.name} ${maskAccount(a.number)}` }))]} />
          <Select label="Type" value={get('direction')} onChange={(e) => update({ direction: e.target.value, page: '' })} testId="txn-filter-type"
            options={[{ value: '', label: 'All types' }, { value: 'credit', label: 'Money in' }, { value: 'debit', label: 'Money out' }]} />
          <Select label="Status" value={get('status')} onChange={(e) => update({ status: e.target.value, page: '' })} testId="txn-filter-status"
            options={[{ value: '', label: 'Any status' }, ...(['success', 'pending', 'failed', 'reversed'] as const).map((v) => ({ value: v, label: `${{ success: 'Completed', pending: 'Pending', failed: 'Failed', reversed: 'Reversed' }[v]}${counts ? ` (${counts[v]})` : ''}` }))]} />
          <Select label="Category" value={get('category')} onChange={(e) => update({ category: e.target.value, page: '' })} testId="txn-filter-category"
            options={[{ value: '', label: 'All categories' }, ...(data?.categories || []).map((c) => ({ value: c, label: c }))]} />
        </div>
        <div className="row" style={{ alignItems: 'flex-end' }}>
          <div style={{ width: 200 }}><TextInput label="From date" type="date" value={get('from')} max={get('to') || undefined} onChange={(e) => update({ from: e.target.value, page: '' })} testId="txn-filter-from" /></div>
          <div style={{ width: 200 }}><TextInput label="To date" type="date" value={get('to')} min={get('from') || undefined} onChange={(e) => update({ to: e.target.value, page: '' })} testId="txn-filter-to" /></div>
          <div style={{ width: 160 }}><Select label="Rows per page" value={get('pageSize', '10')} onChange={(e) => update({ pageSize: e.target.value, page: '' })} testId="txn-page-size" options={[{ value: '10', label: '10' }, { value: '25', label: '25' }, { value: '50', label: '50' }]} /></div>
          {filtered && <Button variant="ghost" onClick={() => { setQ(''); setParams(new URLSearchParams(), { replace: true }); }} testId="txn-clear-filters">Clear filters</Button>}
        </div>
        {error && <LoadError message={error.message} onRetry={reload} testId="txn-error" />}
        <Table caption="Transactions" columns={cols} rows={data?.items || []} rowKey={(t) => t.id} loading={loading} loadingRows={Number(get('pageSize', '10'))} testId="txn-table"
          sort={sort} onSort={(key, dir) => update({ sort: key, dir, page: '' })}
          onRowClick={(t) => setOpenId(t.id)} rowLabel={(t) => `${t.counterparty}, ${usd(t.amount)}, ${t.status}. Open details`}
          empty={error ? <span /> : filtered
            ? <EmptyState icon={SearchX} title={get('q') ? `No transactions match “${get('q')}”` : 'No transactions match these filters'} message="Check the spelling or clear the filters." actions={<Button variant="secondary" onClick={() => { setQ(''); setParams(new URLSearchParams(), { replace: true }); }} testId="txn-empty-clear">Clear filters</Button>} testId="txn-no-results" />
            : <EmptyState title="No transactions yet" message="Money you send and receive will show up here." testId="txn-empty" />} />
        {data && data.total > 0 && <Pagination page={data.page} pageSize={data.pageSize} total={data.total} onChange={(p) => { update({ page: String(p) }); window.scrollTo(0, 0); }} testId="txn-pager" />}
      </div>
      <TxnDrawer id={openId} onClose={() => { setOpenId(null); if (params.get('open')) { params.delete('open'); setParams(params, { replace: true }); } }} />
    </>
  );
}
