import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import { api, initTransport, setToken } from './api/client';
import './styles/tokens.css';
import './styles/components.css';
import './styles/app.css';
import './styles/check-window.css';
import './styles/compact.css';
// Open in the layout the last session used (like a browser restoring its window); a resize settles it.
try {
  const LAST = 'bs_last_width';
  const last = Number(localStorage.getItem(LAST));
  if (last && last <= 900 && window.innerWidth > 900) {
    document.documentElement.classList.add('compact');
    const settle = () => { document.documentElement.classList.remove('compact'); window.removeEventListener('resize', settle); };
    window.addEventListener('resize', settle);
  }
  let t = 0;
  const save = () => { try { localStorage.setItem(LAST, String(window.innerWidth)); } catch { /* storage blocked */ } };
  window.addEventListener('resize', () => { clearTimeout(t); t = window.setTimeout(save, 400); });
  window.addEventListener('pagehide', save);
  setTimeout(save, 1500);
} catch { /* storage blocked */ }

async function boot() {
  await initTransport();
  // ?reset=true (or #/...?reset=1) restores the seed before the app starts: handy for test scripts.
  const hashQuery = new URLSearchParams(location.hash.split('?')[1] || '');
  const search = new URLSearchParams(location.search);
  if (search.get('reset') === 'true' || search.get('reset') === '1' || hashQuery.get('reset') === '1' || hashQuery.get('reset') === 'true') {
    await api('POST', '/playground/reset');
    setToken(null);
    search.delete('reset'); hashQuery.delete('reset');
    const s = search.toString(), h = location.hash.split('?')[0], hq = hashQuery.toString();
    history.replaceState(null, '', location.pathname + (s ? '?' + s : '') + h + (hq ? '?' + hq : ''));
  }
  ReactDOM.createRoot(document.getElementById('root')!).render(<React.StrictMode><App /></React.StrictMode>);
}
boot();
