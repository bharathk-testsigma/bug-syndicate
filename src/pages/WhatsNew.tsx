// What's new: release notes for testers. Standalone page, works signed in or out.
import { Link } from 'react-router-dom';
import { ArrowLeft, ExternalLink } from 'lucide-react';
import { useAuth } from '../app/auth';
import { useDocumentTitle } from '../app/hooks';
import { LogoMark, Wordmark } from '../components/Logo';
import { RELEASES, SECTION_TITLES, releaseSlug, releaseUrl } from '../content/releases';

const fmtDate = (iso: string) =>
  new Date(iso + 'T12:00:00').toLocaleDateString('en-US', { month: 'long', day: 'numeric', year: 'numeric' });

export function WhatsNewPage() {
  useDocumentTitle('What’s new');
  const { user } = useAuth();
  const back = user ? { to: '/', label: 'Back to Bug Syndicate' } : { to: '/login', label: 'Back to sign in' };

  return (
    <div className="wn" data-testid="whats-new-page">
      <header className="wn__bar">
        <Link to={back.to} className="wn__brand" aria-label="Bug Syndicate"><LogoMark size={28} variant="light" /><Wordmark size={16} variant="light" /></Link>
        <Link to={back.to} className="wn__back" data-testid="whats-new-back"><ArrowLeft size={16} aria-hidden="true" />{back.label}</Link>
      </header>

      <section className="wn__head">
        <div className="wn__inner">
          <h1 tabIndex={-1}>What’s new</h1>
          <p>Changes to Bug Syndicate, written for testers: what changed, and what to re-run.</p>
        </div>
      </section>

      <main className="wn__inner wn__list">
        {RELEASES.map((r, i) => {
          const slug = releaseSlug(r.version);
          return (
            <article key={r.version} className="wn-rel" aria-labelledby={`wn-${slug}-title`} data-testid={`whats-new-release-${slug}`}>
              <div className="wn-rel__meta">
                <span className="wn-rel__version" data-testid={`whats-new-version-${slug}`}>v{r.version}</span>
                <time dateTime={r.date}>{fmtDate(r.date)}</time>
                {i === 0 && <span className="bob-badge tone-success">Latest</span>}
              </div>
              <div className="wn-rel__body">
                <h2 id={`wn-${slug}-title`}>{r.title}</h2>
                <p className="wn-rel__summary">{r.summary}</p>
                {r.sections.map((s) => (
                  <section key={s.kind} className={`wn-sec wn-sec--${s.kind}`} data-testid={`whats-new-${slug}-${s.kind}`}>
                    <h3>{SECTION_TITLES[s.kind]}</h3>
                    <ul>{s.items.map((t, k) => <li key={k}>{t}</li>)}</ul>
                  </section>
                ))}
                <a className="wn-rel__gh" href={releaseUrl(r.version)} target="_blank" rel="noreferrer" data-testid={`whats-new-github-${slug}`}>
                  View v{r.version} on GitHub<ExternalLink size={14} aria-hidden="true" />
                </a>
              </div>
            </article>
          );
        })}
      </main>
    </div>
  );
}
