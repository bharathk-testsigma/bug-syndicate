"""End-to-end smoke tests for Bug Syndicate. Run against a served build:
   npx vite preview --port 4173 &  python3 e2e/smoke.py http://localhost:4173/
"""
import sys, time, re
from playwright.sync_api import sync_playwright, expect

BASE = sys.argv[1] if len(sys.argv) > 1 else 'http://localhost:4173/'
SHOTS = '/tmp/bob-shots/'
import os; os.makedirs(SHOTS, exist_ok=True)
results = []

def step(name):
    def deco(fn):
        def run(page):
            try:
                fn(page); results.append((name, True, ''))
            except Exception as e:
                results.append((name, False, str(e).split('\n')[0][:300]))
                page.screenshot(path=SHOTS + 'FAIL-' + re.sub(r'\W+', '-', name) + '.png', full_page=True)
        return run
    return deco

def tid(page, t): return page.get_by_test_id(t)

def choose(page, testid, text=None, value=None, index=None):
    """Pick from a themed select: open the trigger (<base>-input), click an option in <base>-listbox."""
    tid(page, testid).click()
    lb = tid(page, testid[:-len('-input')] + '-listbox')
    expect(lb).to_be_visible(timeout=8000)
    if value is not None:
        opt = lb.locator(f'[role="option"][data-testid$="-option-{value}"]')
    elif text is not None:
        opt = lb.get_by_role('option', name=text)
    else:
        opt = lb.locator('[role="option"]:not([aria-disabled="true"])').nth(index)
    expect(opt).to_have_count(1, timeout=8000)
    opt.click()
    expect(lb).to_have_count(0)

def pick(page, testid, text):
    tid(page, testid).click()
    lb = tid(page, testid[:-len('-input')] + '-listbox')
    opt = lb.locator('[role="option"]', has_text=text)
    expect(opt).to_have_count(1, timeout=8000)
    opt.click()
    expect(lb).to_have_count(0)

def otp(page, prefix, code='123456'):
    tid(page, f'{prefix}-0').fill(code)

def login(page, email='avery@bugsyndicate.test', pw='Test@1234'):
    page.goto(BASE + '#/login')
    tid(page, 'login-email-input').fill(email)
    tid(page, 'login-password-input').fill(pw)
    tid(page, 'login-submit').click()
    otp(page, 'login-otp')
    expect(tid(page, 'dashboard-total')).to_be_visible(timeout=8000)

@step('reset via URL and transport is service worker')
def t_reset(page):
    page.goto(BASE + '?reset=true#/playground')
    expect(tid(page, 'pg-transport')).to_contain_text('service worker', timeout=10000)
    page.screenshot(path=SHOTS + 'playground.png', full_page=True)

@step('login validation: empty fields')
def t_login_empty(page):
    page.goto(BASE + '#/login')
    tid(page, 'login-submit').click()
    expect(tid(page, 'login-email-error')).to_have_text('Enter your email address.')
    expect(tid(page, 'login-password-error')).to_have_text('Enter your password.')
    page.screenshot(path=SHOTS + 'login-errors.png', full_page=True)

@step('wrong password shows attempts left')
def t_wrong_pw(page):
    page.goto(BASE + '#/login')
    tid(page, 'login-email-input').fill('owen@bugsyndicate.test')
    tid(page, 'login-password-input').fill('Wrong@123')
    tid(page, 'login-submit').click()
    expect(tid(page, 'login-error')).to_contain_text('2 attempts left')

@step('locked user cannot sign in')
def t_locked(page):
    page.goto(BASE + '#/login')
    tid(page, 'login-email-input').fill('leo@bugsyndicate.test')
    tid(page, 'login-password-input').fill('Test@1234')
    tid(page, 'login-submit').click()
    expect(tid(page, 'login-error')).to_contain_text('locked')

@step('wrong then right OTP signs in')
def t_login(page):
    page.goto(BASE + '#/login')
    tid(page, 'login-email-input').fill('avery@bugsyndicate.test')
    tid(page, 'login-password-input').fill('Test@1234')
    tid(page, 'login-submit').click()
    otp(page, 'login-otp', '111111')
    expect(tid(page, 'login-otp-error')).to_contain_text('Wrong code')
    otp(page, 'login-otp')
    expect(tid(page, 'dashboard-total')).to_have_text('$31,350.00', timeout=8000)
    page.screenshot(path=SHOTS + 'dashboard.png', full_page=True)

@step('transfer to recipient succeeds with receipt')
def t_transfer(page):
    page.goto(BASE + '#/transfer'); page.reload()
    pick(page, 'transfer-recipient-input', 'Jordan Lee')
    tid(page, 'transfer-amount-input').fill('250')
    tid(page, 'transfer-note-input').fill('Dinner')
    tid(page, 'transfer-continue').click()
    expect(tid(page, 'review-amount')).to_have_text('$250.00')
    page.screenshot(path=SHOTS + 'transfer-review.png', full_page=True)
    tid(page, 'review-confirm').click()
    otp(page, 'transfer-otp'); tid(page, 'transfer-otp-submit').click()
    expect(tid(page, 'transfer-result-title')).to_have_text('Money sent', timeout=8000)
    expect(tid(page, 'transfer-result-ref')).to_contain_text('BGS')
    page.screenshot(path=SHOTS + 'transfer-success.png', full_page=True)

@step('duplicate transfer warning')
def t_dup(page):
    page.goto(BASE + '#/transfer'); page.reload()
    pick(page, 'transfer-recipient-input', 'Jordan Lee')
    tid(page, 'transfer-amount-input').fill('250')
    tid(page, 'transfer-continue').click()
    expect(tid(page, 'duplicate-message')).to_contain_text('a moment ago')
    tid(page, 'duplicate-cancel').click()

@step('insufficient balance and limits')
def t_limits(page):
    page.goto(BASE + '#/transfer'); page.reload()
    pick(page, 'transfer-recipient-input', 'Sam Rivera')
    tid(page, 'transfer-amount-input').fill('6000')
    tid(page, 'transfer-continue').click()
    expect(tid(page, 'transfer-amount-error')).to_contain_text('one transfer is $5,000.00')
    tid(page, 'transfer-amount-input').fill('abc')
    tid(page, 'transfer-continue').click()
    expect(tid(page, 'transfer-amount-error')).to_contain_text('Enter an amount in dollars')

@step('magic amount 13 fails transfer')
def t_fail(page):
    page.goto(BASE + '#/transfer'); page.reload()
    pick(page, 'transfer-recipient-input', 'Maple Court')
    tid(page, 'transfer-amount-input').fill('13')
    tid(page, 'transfer-continue').click()
    tid(page, 'review-confirm').click()
    otp(page, 'transfer-otp'); tid(page, 'transfer-otp-submit').click()
    expect(tid(page, 'transfer-result-title')).to_have_text('Transfer failed', timeout=8000)
    page.screenshot(path=SHOTS + 'transfer-failed.png', full_page=True)

@step('own account transfer without OTP')
def t_own(page):
    page.goto(BASE + '#/transfer'); page.reload()
    tid(page, 'transfer-to-type-own').check()
    choose(page, 'transfer-to-account-input', index=0)
    tid(page, 'transfer-amount-input').fill('100')
    tid(page, 'transfer-continue').click()
    tid(page, 'review-confirm').click()
    expect(tid(page, 'transfer-result-title')).to_have_text('Money sent', timeout=8000)

@step('transactions search empty, filter, sort, paginate, details')
def t_txns(page):
    page.goto(BASE + '#/transactions')
    expect(tid(page, 'txn-pager-summary')).to_contain_text('Showing 1', timeout=8000)
    tid(page, 'txn-search-input').fill('zzz')
    expect(tid(page, 'txn-no-results')).to_be_visible(timeout=8000)
    tid(page, 'txn-empty-clear').click()
    choose(page, 'txn-filter-status-input', value='failed')
    expect(page.locator('[data-testid^="txn-row-"][data-testid$="-status"]').first).to_have_attribute('data-status', 'failed', timeout=8000)
    tid(page, 'txn-clear-filters').click()
    tid(page, 'txn-pager-next').click()
    expect(tid(page, 'txn-pager-summary')).to_contain_text('Showing 11')
    tid(page, 'txn-table-sort-amount').click()
    page.locator('[data-testid^="txn-table-row-"]').first.click()
    expect(tid(page, 'txn-drawer')).to_be_visible()
    expect(tid(page, 'txn-detail-ref')).to_contain_text('BGS')
    page.screenshot(path=SHOTS + 'transactions.png', full_page=True)
    page.keyboard.press('Escape')
    expect(tid(page, 'txn-drawer')).to_be_hidden()

@step('add recipient: invalid account, then add and verify')
def t_ben(page):
    page.goto(BASE + '#/recipients')
    tid(page, 'recipient-add').click()
    tid(page, 'recipient-name-input').fill('Test Person')
    tid(page, 'recipient-account-input').fill('00000000')
    tid(page, 'recipient-confirm-account-input').fill('00000000')
    tid(page, 'recipient-routing-input').fill('112000134')
    tid(page, 'recipient-form-submit').click()
    expect(tid(page, 'recipient-account-error')).to_contain_text('couldn’t find this account')
    tid(page, 'recipient-account-input').fill('123456789012')
    tid(page, 'recipient-confirm-account-input').fill('123456789012')
    tid(page, 'recipient-form-submit').click()
    otp(page, 'recipient-otp')
    expect(page.get_by_text('Test Person is verified')).to_be_visible(timeout=8000)
    page.screenshot(path=SHOTS + 'recipients.png', full_page=True)

@step('cards: freeze, unfreeze, limits validation')
def t_cards(page):
    page.goto(BASE + '#/cards')
    tid(page, 'card-freeze').click()
    tid(page, 'freeze-confirm').click()
    expect(tid(page, 'card-status')).to_have_attribute('data-status', 'frozen', timeout=8000)
    tid(page, 'card-unfreeze').click()
    expect(tid(page, 'card-status')).to_have_attribute('data-status', 'active', timeout=8000)
    tid(page, 'card-toggle-international').click()
    tid(page, 'card-limits-save').click()
    expect(page.get_by_test_id('toast-success').filter(has_text='Limits saved')).to_be_visible(timeout=8000)
    page.screenshot(path=SHOTS + 'cards.png', full_page=True)

@step('bills: fetch, pay with failure and retry, then pay')
def t_bills(page):
    page.goto(BASE + '#/bills')
    page.locator('[data-testid^="biller-ubl"]').first.click()
    expect(tid(page, 'bill-amount')).to_be_visible(timeout=8000)
    tid(page, 'bill-amount-input-input').fill('13')
    tid(page, 'bill-pay').click()
    otp(page, 'bill-otp')
    expect(tid(page, 'bill-failed')).to_contain_text('failed', timeout=8000)
    tid(page, 'bill-amount-input-input').fill('120')
    tid(page, 'bill-pay').click()
    otp(page, 'bill-otp')
    expect(tid(page, 'bill-success')).to_contain_text('paid', timeout=8000)
    page.screenshot(path=SHOTS + 'bills.png', full_page=True)

@step('statements: view and download PDF')
def t_statements(page):
    page.goto(BASE + '#/statements')
    first = page.locator('[data-testid$="-pdf"]').nth(1)
    with page.expect_download(timeout=10000) as d:
        first.click()
    assert d.value.suggested_filename.endswith('.pdf'), d.value.suggested_filename
    page.locator('[data-testid$="-view"]').nth(1).click()
    expect(tid(page, 'statement-modal')).to_be_visible(timeout=8000)
    page.screenshot(path=SHOTS + 'statements.png', full_page=True)
    page.keyboard.press('Escape')

@step('support ticket and notifications')
def t_support(page):
    page.goto(BASE + '#/support')
    tid(page, 'ticket-new').click()
    tid(page, 'ticket-submit').click()
    expect(tid(page, 'ticket-subject-error')).to_be_visible()
    tid(page, 'ticket-subject-input').fill('Card not working')
    choose(page, 'ticket-category-input', value='Cards')
    tid(page, 'ticket-message-input').fill('My card was declined at a shop today.')
    tid(page, 'ticket-submit').click()
    expect(tid(page, 'ticket-message-1')).to_contain_text('received your request', timeout=8000)
    page.goto(BASE + '#/notifications')
    tid(page, 'notifications-read-all').click()
    expect(tid(page, 'notifications-unread')).to_be_hidden(timeout=8000)

@step('network failure shows error and recovers')
def t_network(page):
    page.goto(BASE + '#/playground')
    choose(page, 'pg-fail-next-input', value='1')
    time.sleep(0.5)
    page.goto(BASE + '#/accounts')
    expect(tid(page, 'accounts-error')).to_contain_text('couldn’t reach the bank', timeout=8000)
    page.screenshot(path=SHOTS + 'network-error.png', full_page=True)
    tid(page, 'accounts-error-retry').click()
    expect(tid(page, 'accounts-list')).to_be_visible(timeout=8000)

@step('session expiry redirects to login with message')
def t_session(page):
    page.goto(BASE + '#/playground')
    tid(page, 'pg-expire-session').click()
    time.sleep(0.5)
    page.goto(BASE + '#/accounts')
    expect(tid(page, 'login-notice')).to_contain_text('expired', timeout=8000)

@step('register a new user end to end')
def t_register(page):
    page.goto(BASE + '#/register')
    tid(page, 'register-continue').click()
    expect(tid(page, 'register-name-error')).to_be_visible()
    tid(page, 'register-name-input').fill('Riya Test')
    tid(page, 'register-dob-input').fill('1995-05-05')
    tid(page, 'register-ssn-input').fill('123-45-6789')
    tid(page, 'register-continue').click()
    tid(page, 'register-email-input').fill('avery@bugsyndicate.test')
    tid(page, 'register-phone-input').fill('4155550100')
    tid(page, 'register-continue').click()
    expect(tid(page, 'register-email-error')).to_contain_text('already exists')
    tid(page, 'register-email-input').fill('riya@example.test')
    tid(page, 'register-continue').click()
    tid(page, 'register-password-input').fill('Strong@Pass1')
    tid(page, 'register-confirm-password-input').fill('Strong@Pass1')
    tid(page, 'register-terms').check()
    tid(page, 'register-continue').click()
    otp(page, 'register-otp')
    expect(tid(page, 'welcome-alert')).to_be_visible(timeout=8000)
    expect(tid(page, 'dashboard-total')).to_have_text('$1,000.00', timeout=8000)
    expect(tid(page, 'recent-transactions')).to_contain_text('Opening deposit')
    page.screenshot(path=SHOTS + 'register-welcome.png', full_page=True)

@step('desktop header fits at every width: no clipped or scrolling menu')
def t_header_fits(page):
    page.goto(BASE + '#/statements')
    expect(tid(page, 'nav-statements')).to_be_visible(timeout=8000)
    for w in [920, 1024, 1190, 1280, 1440, 1600, 1920]:
        page.set_viewport_size({'width': w, 'height': 800})
        page.wait_for_timeout(150)
        r = page.evaluate("""() => { const nav = document.querySelector('.bar__nav'); const um = document.querySelector('[data-testid=user-menu]').getBoundingClientRect();
          return { scrolls: nav.scrollWidth > nav.clientWidth + 0.5, userOff: um.right > innerWidth }; }""")
        assert not r['scrolls'] and not r['userOff'], f'header overflows at {w}px: {r}'
    page.set_viewport_size({'width': 1440, 'height': 900})

@step('what\u2019s new: reachable signed out, lists releases, back to sign in')
def t_whats_new(page):
    page.goto(BASE + '#/login')
    tid(page, 'login-whats-new-link').click()
    expect(tid(page, 'whats-new-page')).to_be_visible(timeout=8000)
    expect(tid(page, 'whats-new-release-1-0-0')).to_be_visible()
    expect(tid(page, 'whats-new-1-1-0-retest')).to_contain_text('Opening deposit')
    expect(tid(page, 'whats-new-github-1-1-0')).to_have_attribute('href', 'https://github.com/bharathk-testsigma/bug-syndicate/releases/tag/v1.1.0')
    tid(page, 'whats-new-back').click()
    expect(tid(page, 'login-email-input')).to_be_visible(timeout=8000)

@step('dropdowns open above drawers (add biller category)')
def t_drawer_dropdown(page):
    page.goto(BASE + '#/bills'); tid(page, 'biller-add').click()
    tid(page, 'biller-category-input').click()
    tid(page, 'biller-category-listbox').get_by_role('option', name='Water').click(timeout=5000)
    expect(tid(page, 'biller-category-input')).to_have_attribute('data-value', 'water')
    expect(tid(page, 'biller-frame')).to_be_visible()
    tid(page, 'biller-form-cancel').click()

@step('mobile layout: bottom nav and menu')
def t_mobile(page):
    page.set_viewport_size({'width': 390, 'height': 844})
    page.goto(BASE + '#/')
    expect(tid(page, 'mnav-more')).to_be_visible(timeout=8000)
    page.screenshot(path=SHOTS + 'mobile-dashboard.png', full_page=True)
    tid(page, 'mnav-more').click()
    expect(tid(page, 'mobile-menu')).to_be_visible()
    tid(page, 'drawer-nav-statements').click()
    expect(page.get_by_role('heading', name='Statements', exact=True)).to_be_visible()
    page.set_viewport_size({'width': 1366, 'height': 900})

@step('dark theme')
def t_dark(page):
    page.goto(BASE + '#/settings')
    tid(page, 'settings-theme-dark').click()
    expect(page.locator('html')).to_have_attribute('data-theme', 'dark', timeout=8000)
    page.goto(BASE + '#/')
    expect(tid(page, 'dashboard-total')).to_be_visible(timeout=8000)
    page.screenshot(path=SHOTS + 'dashboard-dark.png', full_page=True)
    page.goto(BASE + '#/settings')
    tid(page, 'settings-theme-light').click()
    expect(page.locator('html')).to_have_attribute('data-theme', 'light', timeout=8000)

with sync_playwright() as p:
    browser = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    ctx = browser.new_context(viewport={'width': 1366, 'height': 900}, accept_downloads=True)
    page = ctx.new_page()
    errors = []
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.on('console', lambda m: errors.append(m.text) if m.type == 'error' else None)
    t_reset(page); t_login_empty(page); t_wrong_pw(page); t_locked(page); t_login(page)
    t_transfer(page); t_dup(page); t_limits(page); t_fail(page); t_own(page)
    t_txns(page); t_ben(page); t_cards(page); t_bills(page); t_drawer_dropdown(page); t_statements(page); t_support(page)
    t_network(page); t_session(page)
    login(page, 'nina@bugsyndicate.test')
    page.goto(BASE + '#/'); page.screenshot(path=SHOTS + 'nisha-empty.png', full_page=True)
    page.goto(BASE + '#/playground'); tid(page, 'pg-reset').click(); tid(page, 'pg-reset-confirm').click(); time.sleep(1)
    t_whats_new(page); t_register(page); t_header_fits(page); t_mobile(page); t_dark(page)
    browser.close()

ok = sum(1 for r in results if r[1])
for name, passed, err in results:
    print(('PASS ' if passed else 'FAIL ') + name + (('  -> ' + err) if err else ''))
print(f'\n{ok}/{len(results)} passed')
real = [e for e in errors if 'Failed to load resource' not in e and 'net::ERR' not in e]
if real: print('Console errors:', *real[:10], sep='\n  ')
sys.exit(0 if ok == len(results) else 1)
