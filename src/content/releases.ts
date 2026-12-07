// Release notes: the single source for the in-app "What's new" page (#/whats-new)
// and for GitHub Releases (scripts/release-notes.ts prints the Markdown).
// Newest first. Written for testers: what changed, and what to re-run.

export type ReleaseSection = { kind: 'new' | 'changed' | 'fixed' | 'retest'; items: string[] };
export type Release = {
  version: string;
  date: string; // YYYY-MM-DD
  title: string;
  summary: string;
  sections: ReleaseSection[];
};

export const SECTION_TITLES: Record<ReleaseSection['kind'], string> = {
  new: 'New',
  changed: 'Changed',
  fixed: 'Fixed',
  retest: 'Before you re-run your tests',
};

export const REPO = 'https://github.com/bharathk-testsigma/bug-syndicate';
export const releaseUrl = (version: string) => `${REPO}/releases/tag/v${version}`;
export const releaseSlug = (version: string) => version.replace(/\./g, '-');

export const RELEASES: Release[] = [
  {
    version: '1.3.0',
    date: '2026-12-07',
    title: 'Transaction links, recipient count and steadier forms',
    summary: 'Open a transaction from a link, see how many recipients you have, and forms that keep up with fast typing.',
    sections: [
      { kind: 'new', items: [
        'Transactions: open a transaction directly with a link like #/transactions?open=<reference>.',
        'Recipients page shows how many recipients are saved.',
        'Help: questions in the Transfers category ask for the transfer reference, and the reply looks it up.',
      ] },
      { kind: 'changed', items: [
        'Home reuses its figures for two minutes, so it opens instantly when you come back to it.',
      ] },
      { kind: 'fixed', items: [
        'Forms keep every field when you fill them quickly. Before, a fast fill could clear a field you had already typed in.',
        'Dialogs no longer move focus away from a field you are already typing in.',
        'Card number field when adding a card from another bank: steadier focus.',
      ] },
      { kind: 'retest', items: [
        'No test-data reset this time: your existing sessions and data carry over.',
        'Help requests in the Transfers category now need a transfer reference.',
      ] },
    ],
  },
  {
    version: '1.2.0',
    date: '2026-12-06',
    title: 'What’s new page, more card tools and a biller directory',
    summary: 'Release notes inside the app, new card features, a new way to sign in and a searchable biller directory.',
    sections: [
      { kind: 'new', items: [
        'What’s new page at #/whats-new, linked from the sign-in page, the Home footnote and the testing playground.',
        'Sign in with Bug Syndicate ID: a separate sign-in window, as an alternative to the form.',
        'Cards: add cards you hold at other banks, and see recent activity for each Bug Syndicate card.',
        'Add biller: search a directory of billers instead of picking from a list.',
        'Bills history: retry all failed payments at once.',
        'Transactions: the status filter shows how many transactions have each status.',
        'Paige now has a long address book (64 recipients).',
      ] },
      { kind: 'changed', items: [
        'Sending money: after you type the code, press Confirm and send (or Enter). The transfer then takes a moment to process.',
        'The sign-in form remembers the last email used on this device.',
        'The app opens in the layout you last used on this device.',
      ] },
      { kind: 'fixed', items: [
        'Dropdown lists open above side panels and dialogs. Before, the Category dropdown in Add biller couldn’t be used.',
      ] },
      { kind: 'retest', items: [
        'Test data was reset once for everyone: sign in again and expect seeded balances.',
        'Transfer code step: click “Confirm and send” after typing the code.',
        'Add biller: choose the biller from the directory; the old Biller dropdown is gone.',
        'Status filter labels now read “Completed (n)”, “Pending (n)” and so on; option values are unchanged.',
      ] },
    ],
  },
  {
    version: '1.1.0',
    date: '2026-12-04',
    title: 'Check-window theme and opening deposit',
    summary: 'A new look on every screen, and new accounts now start with money in them.',
    sections: [
      { kind: 'new', items: [
        'New accounts open with a $1,000 opening deposit, recorded as an Income transaction, so the balance, history and chart agree from the first screen.',
        'Playground “Set a balance” now records the difference as a Deposit or a Balance adjustment transaction.',
      ] },
      { kind: 'changed', items: [
        'Check-window theme: page headers sit on light-green security-print bands, the total balance is on a frosted card, and panels are solid with thin ink edges and smaller corners. Dark mode matches.',
        'The top bar shows your initials only. Your full name is in the user menu and is the button’s accessible name.',
      ] },
      { kind: 'fixed', items: [
        'The top menu no longer gets cut off or scrolls on wide screens or with long names.',
        'Statement summary is a 2 × 2 grid, and $0.00 totals no longer show a + or −.',
      ] },
      { kind: 'retest', items: [
        'Every screen looks different: take new visual baselines.',
        'Sign-up: a new user’s balance is $1,000.00, not $0.00, and their first transaction is “Opening deposit”.',
        'The first name is no longer shown in the top bar. Check the user menu or its accessible name instead.',
      ] },
    ],
  },
  {
    version: '1.0.0',
    date: '2026-12-04',
    title: 'First production release',
    summary: 'Bug Syndicate goes live: a simulated US bank built to be tested, with every everyday banking flow, planted failure values and a testing playground.',
    sections: [
      { kind: 'new', items: [
        'Banking flows: sign in with a verification code, register, reset a password, accounts, Send money (Instant or ACH), recipients with routing numbers, transactions, cards, bill pay, statements, notifications, support, profile and settings.',
        'Five test customers at @bugsyndicate.test (avery, nina, paige, owen, leo), password Test@1234, code 123456. Each is set up for a different scenario.',
        'Planted values: $13 fails, $777 stays pending, $666 reverses, account 00000000 isn’t found, code 000000 is expired, bill numbers ending 00 or 11, and three wrong passwords lock the account.',
        'Testing playground at #/playground: force failures, add delays, set balances and limits, and reset all data.',
        'Real server backend (Netlify Function and Postgres): add ?transport=remote. Each browser gets its own data. The in-browser simulator stays the default.',
      ] },
      { kind: 'changed', items: [
        'Renamed from Bank of Bugs, with US conventions throughout: dollars, routing numbers, SSN, Instant and ACH transfers.',
        'Dropdowns match the app’s design instead of the browser’s.',
      ] },
      { kind: 'fixed', items: [
        'From three red-team reviews: a bill can’t be paid twice, password reset links can’t be guessed, the duplicate-transfer check runs again at confirm, money totals always reconcile, network errors show a message instead of a blank screen, and the phone layout no longer breaks.',
      ] },
      { kind: 'retest', items: [
        'Dropdowns are no longer native selects, so “select option” commands won’t work. Click the dropdown (<name>-input), then the option (<name>-option-<value>).',
        'The phone menu uses drawer-nav-* test ids, so every id is unique on every screen size.',
      ] },
    ],
  },
];

export function releaseMarkdown(r: Release): string {
  const lines = [r.summary, ''];
  for (const s of r.sections) {
    lines.push(`### ${SECTION_TITLES[s.kind]}`, '');
    for (const i of s.items) lines.push(`- ${i.replace(/</g, '\\<')}`); // GitHub would drop <name> as an HTML tag
    lines.push('');
  }
  lines.push('Also in the app: https://bug-syndicate.netlify.app/#/whats-new');
  return lines.join('\n');
}
