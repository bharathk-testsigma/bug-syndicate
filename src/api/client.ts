// API client. Talks to the simulated backend through real HTTP calls (service worker) when it can,
// or calls the same backend code in the page when service workers aren't available (dev server, some private modes).
import { steadyStatus } from './statusCache';
import { handle } from '../backend/server';

export class ApiError extends Error {
  constructor(public code: string, message: string, public status: number, public field?: string, public data?: any) { super(message); }
}

const TOKEN_KEY = 'bob.token';
let memToken: string | null = null;
export function getToken(): string | null {
  try { return localStorage.getItem(TOKEN_KEY); } catch { return memToken; }
}
export function setToken(t: string | null) {
  memToken = t;
  try { if (t) localStorage.setItem(TOKEN_KEY, t); else localStorage.removeItem(TOKEN_KEY); } catch { /* storage blocked */ }
}

type Mode = 'sw' | 'page' | 'remote';
let mode: Mode = 'page';
let ready: Promise<Mode> | null = null;

export function transportMode() { return mode; }

// Remote mode talks to the real server backend (Netlify Function + Postgres). Each browser
// gets its own isolated sandbox over there, named by a persistent id sent with every call.
const SANDBOX_KEY = 'bob.sandbox';
const TRANSPORT_KEY = 'bob.transport';
let memSandbox: string | null = null;
export function sandboxId(): string {
  try {
    let id = localStorage.getItem(SANDBOX_KEY);
    if (!id) { id = 'sb_' + Math.random().toString(36).slice(2, 10) + Date.now().toString(36); localStorage.setItem(SANDBOX_KEY, id); }
    return id;
  } catch {
    if (!memSandbox) memSandbox = 'sb_' + Math.random().toString(36).slice(2, 10) + Date.now().toString(36);
    return memSandbox;
  }
}

function wantedTransport(): string | null {
  const forced = new URLSearchParams(location.search).get('transport');
  if (forced) {
    try { if (forced === 'remote') localStorage.setItem(TRANSPORT_KEY, 'remote'); else localStorage.removeItem(TRANSPORT_KEY); } catch { /* storage blocked */ }
    return forced;
  }
  try { if (localStorage.getItem(TRANSPORT_KEY) === 'remote') return 'remote'; } catch { /* storage blocked */ }
  if (import.meta.env.VITE_API_REMOTE === '1') return 'remote';
  return null;
}

/** Registers the service worker once and waits until it controls the page (max ~4s), else falls back to in-page. */
export function initTransport(): Promise<Mode> {
  if (ready) return ready;
  ready = (async () => {
    const forced = wantedTransport();
    if (forced === 'remote') {
      // The real backend: make sure no stale service worker intercepts /api/* first.
      if ('serviceWorker' in navigator) {
        try { for (const reg of await navigator.serviceWorker.getRegistrations()) await reg.unregister(); } catch { /* fine */ }
      }
      return (mode = 'remote');
    }
    if (forced === 'page' || import.meta.env.DEV || !('serviceWorker' in navigator) || !window.isSecureContext) return (mode = 'page');
    try {
      const reg = await navigator.serviceWorker.register('./sw.js', { scope: './' });
      if (!navigator.serviceWorker.controller) {
        await new Promise<void>((resolve, reject) => {
          const t = setTimeout(() => reject(new Error('timeout')), 4000);
          navigator.serviceWorker.addEventListener('controllerchange', () => { clearTimeout(t); resolve(); }, { once: true });
          if (reg.active && !navigator.serviceWorker.controller) reg.active.postMessage('claim');
        });
      }
      return (mode = 'sw');
    } catch {
      return (mode = 'page');
    }
  })();
  return ready;
}

function qs(query?: Record<string, string | number | undefined | null>) {
  const p = new URLSearchParams();
  for (const [k, v] of Object.entries(query || {})) if (v !== undefined && v !== null && v !== '') p.set(k, String(v));
  const s = p.toString();
  return s ? '?' + s : '';
}

export async function api<T = any>(method: string, path: string, body?: unknown, query?: Record<string, any>): Promise<T> {
  await initTransport();
  const token = getToken();
  let status: number, payload: any;
  if (mode === 'sw' || mode === 'remote') {
    let res: Response;
    try {
      res = await fetch('api' + path + qs(query), {
        method,
        headers: {
          'Content-Type': 'application/json',
          ...(token ? { Authorization: 'Bearer ' + token } : {}),
          ...(mode === 'remote' ? { 'X-Sandbox': sandboxId() } : {}),
        },
        body: body === undefined ? undefined : JSON.stringify(body),
        cache: 'no-store',
      });
    } catch {
      throw new ApiError('NETWORK', 'We couldn’t reach the bank. Check your connection and try again.', 0);
    }
    if (res.headers.get('X-Simulated') === 'network') {
      throw new ApiError('NETWORK', 'We couldn’t reach the bank. Check your connection and try again.', 0);
    }
    status = res.status;
    try { payload = await res.json(); } catch { payload = null; }
  } else {
    const q: Record<string, string> = {};
    for (const [k, v] of Object.entries(query || {})) if (v !== undefined && v !== null && v !== '') q[k] = String(v);
    const res = await handle({ method, path, query: q, body: body === undefined ? undefined : JSON.parse(JSON.stringify(body)), token });
    if (res.networkError) throw new ApiError('NETWORK', 'We couldn’t reach the bank. Check your connection and try again.', 0);
    status = res.status; payload = res.body;
  }
  if (status >= 400 || !payload || payload.error) {
    const e = payload?.error || { code: 'SERVER_ERROR', message: 'Something went wrong on our side. Please try again.' };
    if (status === 401 && path !== '/auth/login') window.dispatchEvent(new CustomEvent('bob:unauthorized', { detail: e }));
    throw new ApiError(e.code, e.message, status, e.field, e.data);
  }
  return steadyStatus(payload.data) as T;
}
