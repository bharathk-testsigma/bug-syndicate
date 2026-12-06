// Bug Syndicate design-system components in React. Markup and classes match the design system bundle,
// and every interactive element takes a testId (data-testid) following <flow>-<element>.
import React, { createContext, useCallback, useContext, useEffect, useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import {
  AlertCircle, AlertTriangle, ArrowDown, ArrowUp, CheckCircle2, ChevronDown, ChevronLeft, ChevronRight, ChevronsUpDown,
  Eye, EyeOff, Inbox, Info, Search, X,
} from 'lucide-react';
import type { LucideIcon } from 'lucide-react';
import { usd } from '../backend/money';

const ICON = { size: 20, strokeWidth: 1.75, 'aria-hidden': true } as const;
const cx = (...xs: unknown[]) => xs.filter((x) => typeof x === 'string' && x).join(' ');

/* ---------------- Button ---------------- */
type ButtonProps = React.ButtonHTMLAttributes<HTMLButtonElement> & {
  variant?: 'primary' | 'secondary' | 'ghost' | 'danger';
  size?: 'sm' | 'md' | 'lg';
  loading?: boolean;
  icon?: LucideIcon;
  block?: boolean;
  testId?: string;
};
export function Button({ variant = 'primary', size = 'md', loading, icon: Icon, block, testId, className, children, disabled, onClick, type = 'button', ...rest }: ButtonProps) {
  return (
    <button
      type={type}
      className={cx('bob-btn', `bob-btn--${variant}`, size !== 'md' && `bob-btn--${size}`, block && 'bob-btn--block', className)}
      data-testid={testId}
      disabled={disabled}
      aria-busy={loading || undefined}
      aria-disabled={loading || undefined}
      onClick={(e) => { if (loading) { e.preventDefault(); return; } onClick?.(e); }}
      {...rest}
    >
      {loading ? <span className="bob-spinner" aria-hidden="true" /> : Icon ? <Icon {...ICON} size={size === 'sm' ? 16 : 20} /> : null}
      {children}
    </button>
  );
}

export function LinkButton({ testId, className, children, ...rest }: React.ButtonHTMLAttributes<HTMLButtonElement> & { testId?: string }) {
  return <button type="button" className={cx('bob-linkbtn', className)} data-testid={testId} {...rest}>{children}</button>;
}

/* ---------------- Field scaffolding ---------------- */
interface FieldBits { label?: React.ReactNode; hint?: React.ReactNode; error?: string | null; success?: string | null; required?: boolean; testId?: string; }

function FieldShell({ id, label, hint, error, success, required, testId, children, after, className }: FieldBits & { id: string; children: React.ReactNode; after?: React.ReactNode; className?: string }) {
  return (
    <div className={cx('bob-field', success && 'bob-field--success', className)} data-testid={testId}>
      {label && (
        <label className="bob-field__label" htmlFor={id}>
          {label}{required && <span className="bob-field__req" aria-hidden="true">*</span>}
        </label>
      )}
      {children}
      {after}
      {error ? (
        <div className="bob-field__msg bob-field__msg--error" id={id + '-error'} role="alert" data-testid={testId ? testId + '-error' : undefined}>
          <AlertCircle {...ICON} size={16} /><span>{error}</span>
        </div>
      ) : success ? (
        <div className="bob-field__msg bob-field__msg--success" id={id + '-success'} data-testid={testId ? testId + '-success' : undefined}>
          <CheckCircle2 {...ICON} size={16} /><span>{success}</span>
        </div>
      ) : hint ? (
        <div className="bob-field__hint" id={id + '-hint'}>{hint}</div>
      ) : null}
    </div>
  );
}
const describedBy = (id: string, f: FieldBits) => (f.error ? id + '-error' : f.success ? id + '-success' : f.hint ? id + '-hint' : undefined);

type InputProps = Omit<React.InputHTMLAttributes<HTMLInputElement>, 'size'> & FieldBits & { icon?: LucideIcon; end?: React.ReactNode; fieldClassName?: string };
export const TextInput = React.forwardRef<HTMLInputElement, InputProps>(function TextInput({ label, hint, error, success, required, testId, icon: Icon, end, id, fieldClassName, className, ...rest }, ref) {
  const auto = useId();
  const fid = id || auto;
  return (
    <FieldShell id={fid} label={label} hint={hint} error={error} success={success} required={required} testId={testId} className={fieldClassName}>
      <div className="bob-field__control">
        {Icon && <span className="bob-field__icon"><Icon {...ICON} /></span>}
        <input
          ref={ref}
          id={fid}
          className={cx('bob-input', Icon && 'bob-input--icon-left', end && 'bob-input--icon-right', className)}
          aria-invalid={error ? true : undefined}
          aria-describedby={describedBy(fid, { hint, error, success })}
          aria-required={required || undefined}
          data-testid={testId ? testId + '-input' : undefined}
          {...rest}
        />
        {end && <div className="bob-field__end">{end}</div>}
      </div>
    </FieldShell>
  );
});

function strength(v: string) {
  let s = 0;
  if (v.length >= 8) s++;
  if (/[A-Z]/.test(v) && /[a-z]/.test(v)) s++;
  if (/\d/.test(v)) s++;
  if (/[^A-Za-z0-9]/.test(v) && v.length >= 10) s++;
  return v ? Math.max(1, s) : 0;
}
export function PasswordInput({ showStrength, testId, ...rest }: InputProps & { showStrength?: boolean }) {
  const [show, setShow] = useState(false);
  const value = String(rest.value ?? '');
  const level = strength(value);
  return (
    <div style={{ display: 'contents' }}>
      <TextInput
        {...rest}
        testId={testId}
        type={show ? 'text' : 'password'}
        autoComplete={rest.autoComplete || (showStrength ? 'new-password' : 'current-password')}
        end={
          <button type="button" className="bob-field__iconbtn" aria-label={show ? 'Hide password' : 'Show password'} aria-pressed={show} onClick={() => setShow((s) => !s)} data-testid={testId ? testId + '-toggle' : undefined}>
            {show ? <EyeOff {...ICON} /> : <Eye {...ICON} />}
          </button>
        }
      />
      {showStrength && (
        <div className="bob-strength-wrap">
          <div className="bob-strength" data-level={level} aria-hidden="true"><i /><i /><i /><i /></div>
          <div className="bob-field__hint" aria-live="polite" data-testid={testId ? testId + '-strength' : undefined}>
            {level ? `Password strength: ${['', 'Weak', 'Fair', 'Good', 'Strong'][level]}` : 'Use 8 or more characters with an uppercase letter, a lowercase letter, a number and a symbol.'}
          </div>
        </div>
      )}
    </div>
  );
}

type SelectOption = { value: string; label: string; disabled?: boolean };
type SelectProps = FieldBits & {
  options: SelectOption[];
  placeholder?: string;
  id?: string;
  name?: string;
  value?: string | number;
  disabled?: boolean;
  onChange?: (e: { target: { value: string; name?: string } }) => void;
  onBlur?: () => void;
};
/** Themed single-select (button + listbox). Keyboard: arrows, Home/End, Enter/Space, Escape, Tab, type to jump.
 *  Test ids: <testId>-input (the trigger, carries data-value), <testId>-listbox, <testId>-option-<value>. */
export function Select({ label, hint, error, success, required, testId, options, placeholder, id, name, value, disabled, onChange, onBlur }: SelectProps) {
  const auto = useId();
  const fid = id || auto;
  const listId = fid + '-listbox';
  const current = value === undefined || value === null ? '' : String(value);
  const selected = options.find((o) => o.value === current);
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(-1);
  const [pos, setPos] = useState<{ left: number; top: number; width: number; up: boolean; maxH: number } | null>(null);
  const btn = useRef<HTMLButtonElement>(null);
  const list = useRef<HTMLUListElement>(null);
  const typed = useRef({ text: '', at: 0 });

  const enabledIdx = options.map((o, i) => (o.disabled ? -1 : i)).filter((i) => i >= 0);
  const place = useCallback(() => {
    const r = btn.current?.getBoundingClientRect();
    if (!r) return;
    const below = window.innerHeight - r.bottom - 12;
    const above = r.top - 12;
    const want = Math.min(300, options.length * 44 + 16);
    const up = below < Math.min(want, 200) && above > below;
    setPos({ left: r.left, top: up ? r.top - 6 : r.bottom + 6, width: r.width, up, maxH: Math.max(140, Math.min(300, up ? above : below)) });
  }, [options.length]);

  const openList = (at?: number) => {
    if (disabled) return;
    place();
    const sel = options.findIndex((o) => o.value === current && !o.disabled);
    setActive(at ?? (sel >= 0 ? sel : enabledIdx[0] ?? -1));
    setOpen(true);
  };
  const close = (refocus = true) => { setOpen(false); if (refocus) btn.current?.focus(); };
  const choose = (i: number) => {
    const o = options[i];
    if (!o || o.disabled) return;
    if (o.value !== current) onChange?.({ target: { value: o.value, name } });
    close();
  };
  const move = (dir: 1 | -1) => {
    if (!enabledIdx.length) return;
    const k = enabledIdx.indexOf(active);
    const next = k < 0 ? (dir > 0 ? 0 : enabledIdx.length - 1) : Math.min(enabledIdx.length - 1, Math.max(0, k + dir));
    setActive(enabledIdx[next]);
  };
  const typeahead = (ch: string) => {
    const now = Date.now();
    typed.current = { text: (now - typed.current.at > 700 ? '' : typed.current.text) + ch.toLowerCase(), at: now };
    const hit = options.findIndex((o) => !o.disabled && o.label.toLowerCase().startsWith(typed.current.text));
    if (hit >= 0) { if (open) setActive(hit); else openList(hit); }
  };

  const onKeyDown = (e: React.KeyboardEvent) => {
    if (disabled) return;
    const k = e.key;
    if (!open) {
      if (k === 'ArrowDown' || k === 'ArrowUp' || k === 'Enter' || k === ' ') { e.preventDefault(); openList(); }
      else if (k.length === 1 && /\S/.test(k)) typeahead(k);
      return;
    }
    if (k === 'ArrowDown') { e.preventDefault(); move(1); }
    else if (k === 'ArrowUp') { e.preventDefault(); move(-1); }
    else if (k === 'Home') { e.preventDefault(); setActive(enabledIdx[0] ?? -1); }
    else if (k === 'End') { e.preventDefault(); setActive(enabledIdx[enabledIdx.length - 1] ?? -1); }
    else if (k === 'Enter' || k === ' ') { e.preventDefault(); choose(active); }
    else if (k === 'Escape') { e.preventDefault(); close(); }
    else if (k === 'Tab') close(false);
    else if (k.length === 1 && /\S/.test(k)) typeahead(k);
  };

  useEffect(() => {
    if (!open) return;
    const outside = (e: MouseEvent) => {
      const t = e.target as Node;
      if (btn.current?.contains(t) || list.current?.contains(t)) return;
      setOpen(false);
    };
    const reflow = () => place();
    document.addEventListener('mousedown', outside);
    window.addEventListener('resize', reflow);
    window.addEventListener('scroll', reflow, true);
    return () => { document.removeEventListener('mousedown', outside); window.removeEventListener('resize', reflow); window.removeEventListener('scroll', reflow, true); };
  }, [open, place]);

  useEffect(() => {
    if (!open || active < 0) return;
    list.current?.querySelector<HTMLElement>(`[data-index="${active}"]`)?.scrollIntoView({ block: 'nearest' });
  }, [open, active]);

  const optId = (i: number) => `${fid}-opt-${i}`;
  return (
    <FieldShell id={fid} label={label} hint={hint} error={error} success={success} required={required} testId={testId}>
      <div className="bob-field__control">
        <button
          ref={btn}
          type="button"
          id={fid}
          name={name}
          className={cx('bob-input', 'bob-select', !selected && 'bob-select--empty', open && 'is-open')}
          role="combobox"
          aria-haspopup="listbox"
          aria-expanded={open}
          aria-controls={listId}
          aria-activedescendant={open && active >= 0 ? optId(active) : undefined}
          aria-required={required || undefined}
          aria-invalid={error ? true : undefined}
          aria-describedby={describedBy(fid, { hint, error, success })}
          disabled={disabled}
          data-testid={testId ? testId + '-input' : undefined}
          data-value={current}
          onClick={() => (open ? close() : openList())}
          onKeyDown={onKeyDown}
          onBlur={() => onBlur?.()}
        >
          <span className="bob-select__value">{selected ? selected.label : placeholder ?? ''}</span>
        </button>
        <span className="bob-select-chev"><ChevronDown {...ICON} /></span>
      </div>
      {open && pos && createPortal(
        <ul
          ref={list}
          id={listId}
          role="listbox"
          aria-labelledby={fid}
          className={cx('bob-listbox', pos.up && 'bob-listbox--up')}
          style={{ left: pos.left, top: pos.top, width: pos.width, maxHeight: pos.maxH }}
          data-testid={testId ? testId + '-listbox' : undefined}
          onMouseDown={(e) => e.preventDefault()}
        >
          {options.map((o, i) => (
            <li
              key={o.value}
              id={optId(i)}
              data-index={i}
              role="option"
              aria-selected={o.value === current}
              aria-disabled={o.disabled || undefined}
              className={cx('bob-listbox__opt', i === active && 'is-active', o.value === current && 'is-selected', o.disabled && 'is-disabled')}
              data-testid={testId ? `${testId}-option-${o.value}` : undefined}
              onMouseEnter={() => !o.disabled && setActive(i)}
              onClick={() => choose(i)}
            >
              <span>{o.label}</span>
              {o.value === current && <CheckCircle2 {...ICON} size={18} />}
            </li>
          ))}
        </ul>,
        document.body,
      )}
    </FieldShell>
  );
}

export function TextArea({ label, hint, error, required, testId, id, ...rest }: React.TextareaHTMLAttributes<HTMLTextAreaElement> & FieldBits) {
  const auto = useId();
  const fid = id || auto;
  return (
    <FieldShell id={fid} label={label} hint={hint} error={error} required={required} testId={testId}>
      <textarea id={fid} className="bob-input bob-textarea" aria-invalid={error ? true : undefined} aria-describedby={describedBy(fid, { hint, error })} data-testid={testId ? testId + '-input' : undefined} {...rest} />
    </FieldShell>
  );
}

export function Checkbox({ label, description, error, testId, ...rest }: Omit<React.InputHTMLAttributes<HTMLInputElement>, 'type'> & { label: React.ReactNode; description?: string; error?: string | null; testId?: string }) {
  const id = useId();
  return (
    <div className="bob-field" style={{ maxWidth: 'none' }}>
      <label className="bob-check">
        <input type="checkbox" aria-invalid={error ? true : undefined} aria-describedby={error ? id : undefined} data-testid={testId} {...rest} />
        <span>{label}{description && <span className="bob-check__desc">{description}</span>}</span>
      </label>
      {error && <div className="bob-field__msg bob-field__msg--error" id={id} role="alert" data-testid={testId ? testId + '-error' : undefined}><AlertCircle {...ICON} size={16} /><span>{error}</span></div>}
    </div>
  );
}

export function RadioGroup<T extends string>({ label, name, options, value, onChange, error, testId, inline }: { label: string; name: string; options: { value: T; label: React.ReactNode; description?: string; disabled?: boolean }[]; value: T | ''; onChange: (v: T) => void; error?: string | null; testId?: string; inline?: boolean }) {
  return (
    <fieldset className={cx('bob-radiogroup', inline && 'bob-radiogroup--inline')} data-testid={testId}>
      <legend>{label}</legend>
      {options.map((o) => (
        <label key={o.value} className="bob-check">
          <input type="radio" name={name} value={o.value} checked={value === o.value} disabled={o.disabled} onChange={() => onChange(o.value)} data-testid={testId ? `${testId}-${o.value}` : undefined} />
          <span>{o.label}{o.description && <span className="bob-check__desc">{o.description}</span>}</span>
        </label>
      ))}
      {error && <div className="bob-field__msg bob-field__msg--error" role="alert"><AlertCircle {...ICON} size={16} /><span>{error}</span></div>}
    </fieldset>
  );
}

export function Switch({ checked, onChange, label, description, disabled, testId }: { checked: boolean; onChange: (v: boolean) => void; label: string; description?: string; disabled?: boolean; testId?: string }) {
  const id = useId();
  return (
    <div className="bob-switch-row">
      <div>
        <div className="bob-switch-row__label" id={id}>{label}</div>
        {description && <div className="bob-check__desc">{description}</div>}
      </div>
      <button type="button" role="switch" aria-checked={checked} aria-labelledby={id} disabled={disabled} className="bob-switch" onClick={() => onChange(!checked)} data-testid={testId}>
        <span className="bob-switch__thumb" />
      </button>
    </div>
  );
}

export function SearchField({ value, onChange, placeholder, label, loading, testId }: { value: string; onChange: (v: string) => void; placeholder?: string; label?: string; loading?: boolean; testId?: string }) {
  return (
    <div role="search" style={{ width: '100%' }}>
      <TextInput
        type="search"
        aria-label={label || placeholder || 'Search'}
        placeholder={placeholder}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        onKeyDown={(e) => { if (e.key === 'Escape') onChange(''); }}
        icon={Search}
        testId={testId}
        fieldClassName="bob-field--wide"
        end={loading ? <span className="bob-spinner" style={{ marginRight: 12, color: 'var(--text-2)' }} role="status" aria-label="Searching" /> : value ? (
          <button type="button" className="bob-field__iconbtn" aria-label="Clear search" onClick={() => onChange('')} data-testid={testId ? testId + '-clear' : undefined}><X {...ICON} /></button>
        ) : null}
      />
    </div>
  );
}

/* ---------------- OTP ---------------- */
export function OtpInput({ length = 6, value, onChange, onComplete, error, disabled, testId = 'otp', autoFocus, paced }: { length?: number; value: string; onChange: (v: string) => void; onComplete?: (v: string) => void; error?: boolean; disabled?: boolean; testId?: string; autoFocus?: boolean; paced?: boolean }) {
  const refs = useRef<(HTMLInputElement | null)[]>([]);
  const lastKey = useRef(0);
  useEffect(() => { if (autoFocus) refs.current[0]?.focus(); }, [autoFocus]);
  const set = (next: string) => {
    const clean = next.replace(/\D/g, '').slice(0, length);
    onChange(clean);
    if (clean.length === length) onComplete?.(clean);
  };
  return (
    <div className={cx('bob-otp', error && 'bob-otp--error')} role="group" aria-label={`One-time password, ${length} digits`}>
      {Array.from({ length }, (_, i) => (
        <input
          key={i}
          ref={(el) => { refs.current[i] = el; }}
          className="bob-otp__box"
          inputMode="numeric"
          autoComplete={i === 0 ? 'one-time-code' : 'off'}
          maxLength={i === 0 ? length * 3 : 1}
          onPaste={(e) => { const d = (paced ? e.clipboardData.getData('text').slice(0, 1) : e.clipboardData.getData('text')).replace(/\D/g, ''); if (d) { e.preventDefault(); set(d); refs.current[Math.min(d.length, length - 1)]?.focus(); } }}
          aria-label={`Digit ${i + 1} of ${length}`}
          aria-invalid={error || undefined}
          disabled={disabled}
          value={value[i] || ''}
          data-testid={`${testId}-${i}`}
          onFocus={(e) => e.target.select()}
          onChange={(e) => {
            let d = e.target.value.replace(/\D/g, '');
            if (!d) { set(value.slice(0, i) + value.slice(i + 1)); return; }
            if (paced) { // each box takes one digit at a time, at typing speed
              const t = performance.now(); const quickKey = t - lastKey.current < 60; lastKey.current = t;
              if (quickKey) return;
              d = d.slice(0, 1);
            }
            if (d.length > 1) { set((value.slice(0, i) + d).slice(0, length)); refs.current[Math.min(i + d.length, length - 1)]?.focus(); return; }
            const at = Math.min(i, value.length); // codes fill left to right, so a digit typed in a later empty box lands in the next free one
            const next = (value.slice(0, at) + d + value.slice(at + 1)).slice(0, length);
            set(next);
            refs.current[Math.min(at + 1, length - 1)]?.focus();
          }}
          onKeyDown={(e) => {
            if (e.key === 'Backspace' && !value[i] && i > 0) { refs.current[i - 1]?.focus(); set(value.slice(0, i - 1)); e.preventDefault(); }
            if (e.key === 'ArrowLeft' && i > 0) refs.current[i - 1]?.focus();
            if (e.key === 'ArrowRight' && i < length - 1) refs.current[i + 1]?.focus();
          }}
        />
      ))}
    </div>
  );
}

/* ---------------- Surfaces ---------------- */
export function Card({ title, subtitle, action, footer, children, testId, className, bodyClassName, as = 'section' }: { title?: React.ReactNode; subtitle?: React.ReactNode; action?: React.ReactNode; footer?: React.ReactNode; children?: React.ReactNode; testId?: string; className?: string; bodyClassName?: string; as?: 'section' | 'div' }) {
  const Tag = as;
  return (
    <Tag className={cx('bob-card', className)} data-testid={testId}>
      {(title || action) && (
        <header className="bob-card__head">
          <div>{title && <h2 className="bob-card__title">{title}</h2>}{subtitle && <p className="bob-card__sub">{subtitle}</p>}</div>
          {action}
        </header>
      )}
      <div className={cx('bob-card__body', bodyClassName)}>{children}</div>
      {footer && <footer className="bob-card__foot">{footer}</footer>}
    </Tag>
  );
}

function useFocusTrap(open: boolean, onClose: () => void, ref: React.RefObject<HTMLElement>) {
  useEffect(() => {
    if (!open) return;
    const prev = document.activeElement as HTMLElement | null;
    const el = ref.current;
    const focusables = () => Array.from(el?.querySelectorAll<HTMLElement>('button:not([disabled]),[href],input:not([disabled]),select:not([disabled]),textarea:not([disabled]),[tabindex]:not([tabindex="-1"])') || []);
    const t = setTimeout(() => { if (el && el.contains(document.activeElement)) return; /* someone is already typing in here */ const f = focusables(); const first = f.find((x) => !x.classList.contains('bob-close')) || f[0]; (el?.querySelector<HTMLElement>('[data-autofocus]') || first || el)?.focus(); }, 20);
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') { e.preventDefault(); onClose(); return; }
      if (e.key !== 'Tab') return;
      const f = focusables(); if (!f.length) return;
      const first = f[0], last = f[f.length - 1];
      if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
      else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
    };
    document.addEventListener('keydown', onKey);
    document.body.style.overflow = 'hidden';
    return () => { clearTimeout(t); document.removeEventListener('keydown', onKey); document.body.style.overflow = ''; prev?.focus?.(); };
  }, [open]); // eslint-disable-line react-hooks/exhaustive-deps
}

export function Modal({ open, title, onClose, children, footer, destructive, testId, wide }: { open: boolean; title: string; onClose: () => void; children?: React.ReactNode; footer?: React.ReactNode; destructive?: boolean; testId?: string; wide?: boolean }) {
  const ref = useRef<HTMLDivElement>(null);
  const titleId = useId();
  useFocusTrap(open, onClose, ref);
  if (!open) return null;
  return createPortal(
    <div className="bob-scrim bob-root" onMouseDown={(e) => { if (e.target === e.currentTarget && !destructive) onClose(); }}>
      <div ref={ref} className="bob-modal" style={wide ? { maxWidth: 640 } : undefined} role={destructive ? 'alertdialog' : 'dialog'} aria-modal="true" aria-labelledby={titleId} tabIndex={-1} data-testid={testId}>
        <div className="bob-modal__head">
          <h2 className="bob-modal__title" id={titleId}>{title}</h2>
          <button type="button" className="bob-close" aria-label="Close" onClick={onClose} data-testid={testId ? testId + '-close' : undefined}><X {...ICON} /></button>
        </div>
        <div className="bob-modal__body">{children}</div>
        {footer && <div className="bob-modal__foot">{footer}</div>}
      </div>
    </div>,
    document.body,
  );
}

export function Drawer({ open, title, onClose, children, footer, testId }: { open: boolean; title: string; onClose: () => void; children?: React.ReactNode; footer?: React.ReactNode; testId?: string }) {
  const ref = useRef<HTMLElement>(null);
  const titleId = useId();
  useFocusTrap(open, onClose, ref);
  if (!open) return null;
  return createPortal(
    <div className="bob-drawer-scrim bob-root" onMouseDown={(e) => { if (e.target === e.currentTarget) onClose(); }}>
      <aside ref={ref} className="bob-drawer" role="dialog" aria-modal="true" aria-labelledby={titleId} tabIndex={-1} data-testid={testId}>
        <div className="bob-drawer__head">
          <h2 className="bob-drawer__title" id={titleId}>{title}</h2>
          <button type="button" className="bob-close" aria-label="Close" onClick={onClose} data-testid={testId ? testId + '-close' : undefined}><X {...ICON} /></button>
        </div>
        <div className="bob-drawer__body">{children}</div>
        {footer && <div className="bob-drawer__foot">{footer}</div>}
      </aside>
    </div>,
    document.body,
  );
}

export function Tooltip({ text, children }: { text: string; children: React.ReactElement }) {
  const id = useId();
  return (
    <span className="bob-tip-anchor">
      {React.cloneElement(children, { 'aria-describedby': id })}
      <span className="bob-tip" role="tooltip" id={id}>{text}</span>
    </span>
  );
}

/* ---------------- Feedback ---------------- */
const TONE_ICON = { info: Info, success: CheckCircle2, warning: AlertTriangle, error: AlertCircle };
export function Alert({ tone = 'info', title, children, actions, onDismiss, testId }: { tone?: 'info' | 'success' | 'warning' | 'error'; title?: React.ReactNode; children?: React.ReactNode; actions?: { label: string; onClick: () => void; testId?: string }[]; onDismiss?: () => void; testId?: string }) {
  const Icon = TONE_ICON[tone];
  return (
    <div className={`bob-alert tone-${tone}`} role={tone === 'error' ? 'alert' : 'status'} data-testid={testId}>
      <Icon {...ICON} />
      <div className="bob-alert__body">
        {title && <strong className="bob-alert__title">{title}</strong>}
        {children && <span>{children}</span>}
        {actions && actions.length > 0 && (
          <div className="bob-alert__actions">{actions.map((a) => <button key={a.label} type="button" onClick={a.onClick} data-testid={a.testId}>{a.label}</button>)}</div>
        )}
      </div>
      {onDismiss && <button type="button" className="bob-close" aria-label="Dismiss" onClick={onDismiss} data-testid={testId ? testId + '-dismiss' : undefined}><X {...ICON} /></button>}
    </div>
  );
}

const STATUS: Record<string, [string, string]> = {
  success: ['Success', 'success'], completed: ['Completed', 'success'], failed: ['Failed', 'error'], pending: ['Pending', 'pending'],
  processing: ['Processing', 'info'], reversed: ['Reversed', 'neutral'], scheduled: ['Scheduled', 'info'], paid: ['Paid', 'success'],
  canceled: ['Canceled', 'neutral'], active: ['Active', 'success'], frozen: ['Frozen', 'info'], blocked: ['Blocked', 'error'],
  expired: ['Expired', 'neutral'], verified: ['Verified', 'success'], unverified: ['Unverified', 'warning'], open: ['Open', 'info'],
  in_progress: ['In progress', 'pending'], resolved: ['Resolved', 'success'], locked: ['Locked', 'error'],
};
export function StatusBadge({ status, testId }: { status: string; testId?: string }) {
  const [label, tone] = STATUS[status] || [status, 'neutral'];
  return <span className={`bob-badge tone-${tone}`} data-status={status} data-testid={testId}><span className="bob-badge__dot" aria-hidden="true" />{label}</span>;
}

export function Skeleton({ variant = 'text', count = 3, lines = 3, height = '120px', label = 'Loading', testId }: { variant?: 'text' | 'row' | 'rect'; count?: number; lines?: number; height?: string; label?: string; testId?: string }) {
  return (
    <div role="status" aria-live="polite" data-testid={testId}>
      <span className="bob-sr">{label}</span>
      <div aria-hidden="true">
        {variant === 'row' && Array.from({ length: count }, (_, i) => (
          <div key={i} className="bob-skel-row">
            <span className="bob-skel bob-skel--circle" style={{ width: 40, height: 40 }} />
            <div className="bob-skel-stack"><span className="bob-skel bob-skel--text" style={{ width: '45%' }} /><span className="bob-skel bob-skel--text" style={{ width: '28%' }} /></div>
            <span className="bob-skel bob-skel--text" style={{ width: 72 }} />
          </div>
        ))}
        {variant === 'text' && Array.from({ length: lines }, (_, i) => <span key={i} className="bob-skel bob-skel--text" style={{ width: i === lines - 1 ? '60%' : '100%' }} />)}
        {variant === 'rect' && <span className="bob-skel" style={{ height }} />}
      </div>
    </div>
  );
}

export function EmptyState({ icon: Icon = Inbox, title, message, actions, testId }: { icon?: LucideIcon; title: string; message?: React.ReactNode; actions?: React.ReactNode; testId?: string }) {
  return (
    <div className="bob-empty" data-testid={testId}>
      <div className="bob-empty__icon"><Icon {...ICON} size={26} /></div>
      <h3 className="bob-empty__title">{title}</h3>
      {message && <p className="bob-empty__msg">{message}</p>}
      {actions && <div className="bob-empty__actions">{actions}</div>}
    </div>
  );
}

export function Spinner({ label = 'Loading' }: { label?: string }) {
  return <span className="bob-spinner" role="status" aria-label={label} />;
}

/* ---------------- Data ---------------- */
export function Money({ paise, signed, direction, className, testId }: { paise: number; signed?: boolean; direction?: 'credit' | 'debit'; className?: string; testId?: string }) {
  const sign = signed && direction ? (direction === 'credit' ? '+' : '−') : '';
  return <span className={cx('bob-num', signed && direction === 'credit' && 'text-success', className)} data-testid={testId}>{sign}{usd(paise)}</span>;
}

export interface Column<R> { key: string; label: string; numeric?: boolean; sortable?: boolean; render?: (row: R) => React.ReactNode; className?: string; }
export function Table<R>({ columns, rows, rowKey, sort, onSort, loading, loadingRows = 5, empty, testId, onRowClick, caption, rowLabel }: {
  columns: Column<R>[]; rows: R[]; rowKey: (r: R) => string; sort?: { key: string; dir: 'asc' | 'desc' }; onSort?: (key: string, dir: 'asc' | 'desc') => void;
  loading?: boolean; loadingRows?: number; empty?: React.ReactNode; testId?: string; onRowClick?: (r: R) => void; caption?: string; rowLabel?: (r: R) => string;
}) {
  return (
    <div className="bob-table-wrap" data-testid={testId}>
      <table className="bob-table" aria-busy={loading || undefined}>
        {caption && <caption className="bob-sr">{caption}</caption>}
        <thead>
          <tr>
            {columns.map((c) => {
              const dir = sort?.key === c.key ? sort.dir : null;
              return (
                <th key={c.key} scope="col" className={cx(c.numeric && 'is-num', c.className)} aria-sort={c.sortable ? (dir === 'asc' ? 'ascending' : dir === 'desc' ? 'descending' : 'none') : undefined}>
                  {c.sortable ? (
                    <button type="button" className="bob-table__sort" onClick={() => onSort?.(c.key, dir === 'desc' ? 'asc' : 'desc')} data-testid={testId ? `${testId}-sort-${c.key}` : undefined}>
                      {c.label}{dir === 'asc' ? <ArrowUp {...ICON} size={14} /> : dir === 'desc' ? <ArrowDown {...ICON} size={14} /> : <ChevronsUpDown {...ICON} size={14} />}
                    </button>
                  ) : c.label}
                </th>
              );
            })}
          </tr>
        </thead>
        <tbody>
          {loading ? Array.from({ length: loadingRows }, (_, i) => (
            <tr key={i}>{columns.map((c) => <td key={c.key}><span className="bob-skel bob-skel--text" style={{ width: '70%' }} /></td>)}</tr>
          )) : rows.length === 0 ? (
            <tr><td colSpan={columns.length} style={{ padding: 0 }}>{empty}</td></tr>
          ) : rows.map((r) => (
            <tr
              key={rowKey(r)}
              data-testid={testId ? `${testId}-row-${rowKey(r)}` : undefined}
              className={onRowClick ? 'is-clickable' : undefined}
              onClick={onRowClick ? () => onRowClick(r) : undefined}
              onKeyDown={onRowClick ? (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); onRowClick(r); } } : undefined}
              tabIndex={onRowClick ? 0 : undefined}
              aria-label={onRowClick && rowLabel ? rowLabel(r) : undefined}
            >
              {columns.map((c) => <td key={c.key} className={cx(c.numeric && 'is-num', c.className)}>{c.render ? c.render(r) : String((r as any)[c.key] ?? '')}</td>)}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export function Pagination({ page, pageSize, total, onChange, testId }: { page: number; pageSize: number; total: number; onChange: (p: number) => void; testId?: string }) {
  const pages = Math.max(1, Math.ceil(total / pageSize));
  const from = total ? (page - 1) * pageSize + 1 : 0, to = Math.min(page * pageSize, total);
  const nums: number[] = [];
  for (let n = 1; n <= pages; n++) if (n === 1 || n === pages || Math.abs(n - page) <= 1) nums.push(n);
  const fmt = (n: number) => n.toLocaleString('en-US');
  let last = 0;
  return (
    <nav className="bob-pager" aria-label="Pagination" data-testid={testId}>
      <div className="bob-num" aria-live="polite" data-testid={testId ? testId + '-summary' : undefined}>Showing {fmt(from)}&ndash;{fmt(to)} of {fmt(total)}</div>
      <div className="bob-pager__pages">
        <button type="button" className="bob-pager__btn" disabled={page <= 1} onClick={() => onChange(page - 1)} aria-label="Previous page" data-testid={testId ? testId + '-prev' : undefined}><ChevronLeft {...ICON} size={16} />Prev</button>
        {nums.map((n) => {
          const gap = n - last > 1; last = n;
          return (
            <React.Fragment key={n}>
              {gap && <span className="bob-pager__gap" aria-hidden="true">&hellip;</span>}
              <button type="button" className="bob-pager__btn" aria-current={n === page ? 'page' : undefined} aria-label={`Page ${n}`} onClick={() => n !== page && onChange(n)} data-testid={testId ? `${testId}-page-${n}` : undefined}>{n}</button>
            </React.Fragment>
          );
        })}
        <button type="button" className="bob-pager__btn" disabled={page >= pages} onClick={() => onChange(page + 1)} aria-label="Next page" data-testid={testId ? testId + '-next' : undefined}>Next<ChevronRight {...ICON} size={16} /></button>
      </div>
    </nav>
  );
}

export function Tabs({ tabs, active, onChange, testId, label }: { tabs: { id: string; label: string; count?: number; disabled?: boolean }[]; active: string; onChange: (id: string) => void; testId?: string; label?: string }) {
  const refs = useRef<(HTMLButtonElement | null)[]>([]);
  return (
    <div className="bob-tabs" role="tablist" aria-label={label} data-testid={testId}>
      {tabs.map((t, i) => (
        <button
          key={t.id}
          ref={(el) => { refs.current[i] = el; }}
          type="button"
          role="tab"
          className="bob-tab"
          aria-selected={t.id === active}
          tabIndex={t.id === active ? 0 : -1}
          disabled={t.disabled}
          data-testid={testId ? `${testId}-${t.id}` : undefined}
          onClick={() => onChange(t.id)}
          onKeyDown={(e) => {
            const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0;
            if (!d) return;
            e.preventDefault();
            let j = i;
            do { j = (j + d + tabs.length) % tabs.length; } while (tabs[j].disabled && j !== i);
            refs.current[j]?.focus(); onChange(tabs[j].id);
          }}
        >
          {t.label}{t.count !== undefined && <span className="bob-tab__count">{t.count.toLocaleString('en-US')}</span>}
        </button>
      ))}
    </div>
  );
}

/* ---------------- Toasts ---------------- */
interface ToastItem { id: number; tone: 'info' | 'success' | 'warning' | 'error'; title: string; message?: string; }
const ToastCtx = createContext<(t: Omit<ToastItem, 'id'>) => void>(() => {});
export const useToast = () => useContext(ToastCtx);
export function ToastProvider({ children }: { children: React.ReactNode }) {
  const [items, setItems] = useState<ToastItem[]>([]);
  const seq = useRef(0);
  const dismiss = useCallback((id: number) => setItems((xs) => xs.filter((x) => x.id !== id)), []);
  const push = useCallback((t: Omit<ToastItem, 'id'>) => {
    const id = ++seq.current;
    setItems((xs) => [...xs.slice(-3), { ...t, id }]);
    if (t.tone !== 'error') setTimeout(() => dismiss(id), 5000);
  }, [dismiss]);
  return (
    <ToastCtx.Provider value={push}>
      {children}
      <div className="bob-toast-region bob-root" aria-live="polite" data-testid="toast-region">
        {items.map((t) => {
          const Icon = TONE_ICON[t.tone];
          return (
            <div key={t.id} className={`bob-toast tone-${t.tone}`} role={t.tone === 'error' ? 'alert' : 'status'} data-testid={`toast-${t.tone}`}>
              <Icon {...ICON} />
              <div className="bob-toast__body"><strong className="bob-toast__title">{t.title}</strong>{t.message && <span className="bob-toast__msg">{t.message}</span>}</div>
              <button type="button" className="bob-close" aria-label="Dismiss notification" onClick={() => dismiss(t.id)} data-testid="toast-dismiss"><X {...ICON} /></button>
            </div>
          );
        })}
      </div>
    </ToastCtx.Provider>
  );
}

/* ---------------- Page header ---------------- */
export function PageHeader({ title, subtitle, actions, crumbs }: { title: string; subtitle?: React.ReactNode; actions?: React.ReactNode; crumbs?: { label: string; to?: string }[] }) {
  return (
    <header className="page-head">
      <div>
        {crumbs && (
          <nav aria-label="Breadcrumb" className="crumbs">
            <ol>{crumbs.map((c, i) => <li key={i}>{c.to ? <a href={'#' + c.to}>{c.label}</a> : <span aria-current="page">{c.label}</span>}</li>)}</ol>
          </nav>
        )}
        <h1 className="page-title">{title}</h1>
        {subtitle && <p className="page-sub">{subtitle}</p>}
      </div>
      {actions && <div className="page-actions">{actions}</div>}
    </header>
  );
}
