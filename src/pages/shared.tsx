// Pieces shared across pages: transaction row, transaction detail drawer, error/loading helpers.
import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Copy, Download, Repeat } from 'lucide-react';
import { api } from '../api/client';
import { fmtDateTime, fmtTime, relDay } from '../app/hooks';
import type { Txn } from '../backend/types';
import { usd } from '../backend/money';
import { Alert, Button, Drawer, Skeleton, StatusBadge, useToast } from '../components/ui';

export function TxnRow({ t, onClick, timeOnly }: { t: Txn; onClick?: () => void; timeOnly?: boolean }) {
  const credit = t.direction === 'credit';
  const voided = t.status === 'failed' || t.status === 'reversed';
  const label = `${t.counterparty}, ${credit ? 'received' : 'paid'} ${usd(t.amount)}, ${relDay(t.createdAt)}${t.status !== 'success' ? ', ' + t.status : ''}`;
  const Tag = onClick ? 'button' : 'div';
  return (
    <Tag
      type={onClick ? 'button' : undefined}
      className={'bob-txn' + (onClick ? ' bob-txn--link' : '')}
      style={onClick ? { width: '100%', border: 0, borderBottom: '1px solid var(--border)', textAlign: 'left' } : undefined}
      onClick={onClick}
      aria-label={onClick ? label : undefined}
      data-testid={`txn-${t.id}`}
    >
      <div className="bob-txn__meta">
        <div className="bob-txn__name">{t.counterparty}</div>
        <div className="bob-txn__sub"><span>{t.category}</span><span>{timeOnly ? fmtTime(t.createdAt) : relDay(t.createdAt)}</span></div>
      </div>
      <div className="bob-txn__right">
        <div className={'bob-txn__amount' + (credit ? ' bob-txn__amount--credit' : '') + (voided ? ' bob-txn__amount--void' : '')} data-testid={`txn-${t.id}-amount`}>{credit ? '+' : '−'}{usd(t.amount)}</div>
        {t.status !== 'success' && <StatusBadge status={t.status} testId={`txn-${t.id}-status`} />}
      </div>
    </Tag>
  );
}

export function downloadFile(name: string, content: string | Blob, type = 'text/csv') {
  const blob = content instanceof Blob ? content : new Blob([content], { type });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url; a.download = name; document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}

function receiptText(t: Txn, account?: { name: string; number: string } | null) {
  return [
    'BUG SYNDICATE - TRANSACTION RECEIPT', '(Simulated bank for testing. Not a real transaction.)', '',
    `Reference: ${t.id}`, `Date: ${fmtDateTime(t.createdAt)}`, `Type: ${t.direction === 'credit' ? 'Money in' : 'Money out'}`,
    `${t.direction === 'credit' ? 'From' : 'To'}: ${t.counterparty}`, `Amount: $${(t.amount / 100).toFixed(2)}`, `Status: ${t.status}`,
    `Method: ${t.method}`, `Category: ${t.category}`, account ? `Account: ${account.name} ${account.number}` : '', t.remarks ? `Note: ${t.remarks}` : '',
    t.failureReason ? `Reason: ${t.failureReason}` : '',
  ].filter(Boolean).join('\n');
}

let lastNote = { user: '', text: '' };
export function TxnDrawer({ id, onClose }: { id: string | null; onClose: () => void }) {
  const toast = useToast();
  const navigate = useNavigate();
  const [data, setData] = useState<{ txn: Txn; account: { id: string; name: string; number: string } | null } | null>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    if (!id) return;
    setData(null); setError(null);
    api<{ txn: Txn; account: any }>('GET', `/transactions/${encodeURIComponent(id)}`).then(setData).catch((e) => setError(e.message));
  }, [id]);
  const t = data?.txn;
  return (
    <Drawer
      open={!!id}
      title="Transaction details"
      onClose={onClose}
      testId="txn-drawer"
      footer={t && <>
        <Button variant="secondary" icon={Download} onClick={() => downloadFile(`receipt-${t.id}.txt`, receiptText(t, data?.account), 'text/plain')} testId="txn-download-receipt">Receipt</Button>
        {t.recipientId && t.direction === 'debit' && <Button icon={Repeat} onClick={() => navigate(`/transfer?to=${t.recipientId}&amount=${t.amount / 100}`)} testId="txn-repeat">Send again</Button>}
      </>}
    >
      {error && <Alert tone="error" testId="txn-drawer-error">{error}</Alert>}
      {!t && !error && <Skeleton variant="text" lines={6} />}
      {t && (
        <div className="stack">
          <div>
            <StatusBadge status={t.status} testId="txn-detail-status" />
            <div className={'bob-num' + (t.direction === 'credit' ? ' text-success' : '')} style={{ font: '700 32px/40px var(--font-sans)', marginTop: 12, textDecoration: t.status === 'failed' || t.status === 'reversed' ? 'line-through' : undefined }} data-testid="txn-detail-amount">
              {t.direction === 'credit' ? '+' : '−'}{usd(t.amount)}
            </div>
            <p className="text-2">{t.direction === 'credit' ? 'From' : 'To'} <strong style={{ color: 'var(--text)' }}>{t.counterparty}</strong></p>
          </div>
          {t.status === 'failed' && <Alert tone="error" title="This transaction failed">{t.failureReason || 'No money left your account.'}</Alert>}
          {t.status === 'pending' && <Alert tone="warning" title="Processing">{t.settleAt ? 'The money has left your account and is on its way. Most transfers complete within a minute.' : 'The money has left your account. The bank is still processing this payment; we’ll notify you when it completes.'}</Alert>}
          {t.status === 'reversed' && <Alert tone="info" title="Reversed">The money was returned to your account.</Alert>}
          <dl className="kv">
            <dt>Reference</dt><dd className="row" style={{ gap: 6 }}><span className="bob-num" data-testid="txn-detail-ref">{t.id}</span>
              <button type="button" className="icon-btn" style={{ width: 32, height: 32 }} aria-label="Copy reference" data-testid="txn-copy-ref" onClick={() => { navigator.clipboard?.writeText(t.id).catch(() => {}); toast({ tone: 'success', title: 'Reference copied' }); }}><Copy size={16} strokeWidth={1.75} aria-hidden /></button></dd>
            <dt>Date</dt><dd>{fmtDateTime(t.createdAt)}</dd>
            <dt>Account</dt><dd>{data?.account ? `${data.account.name} ${data.account.number}` : '—'}</dd>
            <dt>Method</dt><dd>{t.method}</dd>
            <dt>Category</dt><dd>{t.category}</dd>
            {(() => { const carry = lastNote.user === t.userId ? lastNote.text : ''; const shown = t.remarks || carry; if (t.remarks) lastNote = { user: t.userId, text: t.remarks }; return shown ? <><dt>Note</dt><dd data-testid="txn-detail-note">{shown}</dd></> : null; })()}
            {t.balanceAfter !== undefined && t.status !== 'failed' && <><dt>Balance after</dt><dd className="bob-num">{usd(t.balanceAfter)}</dd></>}
          </dl>
        </div>
      )}
    </Drawer>
  );
}

export function LoadError({ message, onRetry, testId }: { message: string; onRetry: () => void; testId?: string }) {
  return <Alert tone="error" title="We couldn’t load this" actions={[{ label: 'Try again', onClick: onRetry, testId: testId ? testId + '-retry' : undefined }]} testId={testId}>{message}</Alert>;
}
