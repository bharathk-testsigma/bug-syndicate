# Bug Syndicate

**Every transaction has a test.** Bug Syndicate is a fully working, fully simulated digital bank built to evaluate web-app testing platforms and AI testing agents (Testsigma, Momentic, KaneAI and others). Every flow is real, every rule is enforced, and every failure is reachable on purpose. No real money and no real bank are involved.

## What's inside

| Module | What you can test |
| --- | --- |
| Sign in | Validation, wrong password with attempts left, lockout after 3 tries, OTP (two-step), session expiry |
| Registration | 4-step wizard: identity, contact, password strength, OTP; age, SSN, US phone and duplicate-email checks |
| Forgot password | Email, OTP, new password, password-reuse rule |
| Dashboard | Totals, account tiles, recent activity, upcoming payments, loading skeletons, empty states |
| Accounts | Balances, masked/revealed account number, copy actions, recent transactions |
| Send money | Transfers to recipients (Instant or ACH) and between own accounts, review, OTP, success, failure, pending, duplicate warning, limits |
| Recipients | Add, routing number lookup, account mismatch, not-found account, OTP verification, unverified cap, edit, delete |
| Transactions | Search, filters, date range, sort, pagination, page size, detail drawer, CSV export |
| Cards | Freeze/unfreeze, limits sliders and toggles, reveal number with OTP, report lost and replace, expired/blocked states |
| Bill payments | Add biller, fetch bill, biller outage, pay with OTP, failure and retry (3 tries), schedule, cancel |
| Statements | Monthly list, view, download as real PDF or CSV |
| Profile & settings | Edit details, change email/phone with OTP, change password (signs out everywhere), alerts, dark mode |
| Notifications & support | Unread count, mark read, support tickets with replies and status |
| Testing playground | `#/playground`: switch users, reset data, set balances and limits, force outcomes, add latency, fail calls, expire sessions, live API log |

**Android and iOS:** the same bank as a native app, on the same server with the same test customers and test ids. See [`mobile/README.md`](mobile/README.md).

## Test users

Password for everyone: `Test@1234`. OTP: `123456`.

| Email | Profile |
| --- | --- |
| `avery@bugsyndicate.test` | Avery Johnson, everyday customer: checking and savings, paychecks and rent, 3 verified recipients, Visa debit and Mastercard credit |
| `nina@bugsyndicate.test` | Brand new: zero balance, no history, every empty state |
| `paige@bugsyndicate.test` | Power user: 540+ transactions, scheduled bills, an expired card, $25,000 / $50,000 limits |
| `owen@bugsyndicate.test` | Low balance ($84.75), failed and reversed transactions, frozen card, unverified recipient |
| `leo@bugsyndicate.test` | Locked account |

## Magic values (stable forever)

| Input | Result |
| --- | --- |
| OTP `123456` | Always correct |
| OTP `000000` | Always expired |
| Any other OTP | Wrong; 3 wrong codes cancel the request |
| Amount `13` | Transfer or bill payment fails after OTP |
| Amount `777` | Transfer is pending, completes after 60 seconds |
| Amount `666` | Transfer succeeds, then reverses after 60 seconds |
| Same payee and amount within 2 minutes | Duplicate-transfer warning |
| Recipient account `00000000` | "We couldn't find this account" |
| Biller number ending `00` | Biller not responding |
| Biller number ending `11` | No bill due |
| Search `zzz` | No results |
| 3 wrong passwords | Locked for 15 minutes |

Limits: $5,000 per transfer, $10,000 per day, $1,000 to an unverified recipient. Routing numbers are 9-digit ABA numbers with a valid checksum; Bug Syndicate is `112000134`. Sessions expire after 10 idle minutes (configurable in the playground).

## Test-friendly by design

- Every interactive element has a stable `data-testid` (`<flow>-<element>`, e.g. `login-submit`, `transfer-amount-input`, `otp-0`). No selectors depend on CSS classes or structure.
- Real semantics: native buttons, inputs, selects and labels; `role="alert"` on errors, `role="status"` on confirmations; dialogs trap focus.
- Error and success copy is fixed and can be asserted word for word.
- Deterministic seed data: the same refs, names and amounts every time.
- Reset in one step: open `/?reset=true` (or `#/playground?reset=1`), or use the playground button.

## Two backends, same rules

The app ships with two interchangeable backends running the exact same business rules (`src/backend/server.ts`):

1. **In-browser (default).** Zero cost, zero hosting, fully deterministic — see "How it works" below.
2. **Real server.** A Netlify Function (`netlify/functions/api.mts`) serving `/api/*` from Postgres (Neon). Turn it on per browser with `?transport=remote` (persists until `?transport=sw` or `?transport=page`). Every visitor still gets an **isolated sandbox**: the client sends a per-browser `X-Sandbox` id, each sandbox is one row in Postgres, and a per-sandbox advisory lock serializes writes so parallel requests never lose updates. Playground reset re-seeds only your sandbox; sandboxes idle 14+ days are cleaned up.

To deploy the real backend: create a free [Neon](https://neon.tech) project and set its connection string as the `DATABASE_URL` environment variable in the Netlify site. Without `DATABASE_URL`, remote mode returns errors — the default in-browser mode is unaffected.

To develop or test against it locally:

```bash
DATABASE_URL=postgres://... npm run serve:api    # real backend on http://localhost:8788/api
npm run dev                                      # dev server proxies /api to it; open ?transport=remote
npm run test:backend:remote                      # the same 61 contract checks, over HTTP
npm run test:redteam:remote                      # red-team regressions, over HTTP
```

## How it works (no server, no cost)

The "backend" is a simulated banking API that runs in the browser:

- A **service worker** serves it at `./api/*`, so every action is a real HTTP request with real status codes, visible in DevTools > Network. Simulated network failures are real failed requests.
- Data lives in the browser's **IndexedDB**. Each tester or agent gets an isolated bank; nothing is shared and nothing can leak.
- Where service workers aren't available (dev server, some private windows) the same backend runs in-page automatically.

```
src/backend/   seed.ts (test data) · server.ts (every business rule) · storage.ts (IndexedDB)
src/sw.ts      service worker that serves the backend at ./api/*
src/api/       client that calls the API
src/components design-system components (React) · src/pages one file per module
scripts/       backend-test.ts: 59 business-rule checks
e2e/           smoke.py: 21 end-to-end browser flows (Playwright)
```

## Run locally

```bash
npm install
npm run dev            # http://localhost:5173 (in-page backend)
npm run build && npm run preview   # production build with the service worker
npm run test:backend   # business-rule tests
```

## Deploy (free)

Static hosting is all it needs.

- **Netlify:** "Add new site" > "Import from Git" > pick this repo. `netlify.toml` sets the build (`npm run build`, publish `dist`).
- **Vercel:** "New project" > import this repo. `vercel.json` sets the build.

Tip for Netlify's free plan: production deploys cost credits, branch and preview deploys don't. Work on `develop` and merge to `main` when you want to go live.

## Design system

Brand: the Dollar Beetle logo (gold, logo-only), navy and blue interface colours, Plus Jakarta Sans. Tokens are in `src/styles/tokens.css`, generated from the Bug Syndicate design system.
