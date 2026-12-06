"""Browser checks that the planted behaviours are still present (a PASS means it reproduces).
   npx vite preview --port 4173 &  python3 e2e/planted.py http://localhost:4173/
   Takes about two minutes (one check waits for a payment to settle).
"""
import sys, re, time
from playwright.sync_api import sync_playwright, expect

BASE = sys.argv[1] if len(sys.argv) > 1 else 'http://localhost:4173/'
results = []

def step(name):
    def deco(fn):
        def run(page):
            try:
                fn(page); results.append((name, True, ''))
            except Exception as e:
                results.append((name, False, str(e).split('\n')[0][:300]))
        return run
    return deco

def tid(page, t): return page.get_by_test_id(t)

def pick(page, testid, text):
    tid(page, testid).click()
    lb = tid(page, testid[:-len('-input')] + '-listbox')
    lb.locator('[role="option"]', has_text=text).first.click()

def login(page, email):
    page.goto(BASE + '#/login')
    tid(page, 'login-email-input').fill(email)
    tid(page, 'login-password-input').fill('Test@1234')
    tid(page, 'login-submit').click()
    tid(page, 'login-otp-0').fill('123456')
    expect(tid(page, 'dashboard-total')).to_be_visible(timeout=8000)

def money(s): return float(re.sub(r'[^0-9.\-]', '', s))

def checking_balance(page):
    page.goto(BASE + '#/accounts')
    el = page.locator('[data-testid^="account-"][data-testid$="-balance"]').first
    expect(el).to_be_visible(timeout=8000)
    return money(el.inner_text())

def send_to(page, who, amount, note=''):
    page.goto(BASE + '#/transfer'); page.reload()
    pick(page, 'transfer-recipient-input', who)
    tid(page, 'transfer-amount-input').fill(amount)
    if note: tid(page, 'transfer-note-input').fill(note)
    tid(page, 'transfer-continue').click()
    tid(page, 'review-confirm').click()
    tid(page, 'transfer-otp-0').fill('123456')

@step('P1 double-clicking Send between your accounts sends twice')
def p1(page):
    page.goto(BASE + '#/transfer'); page.reload()
    tid(page, 'transfer-to-type-own').check()
    tid(page, 'transfer-to-account-input').click()
    tid(page, 'transfer-to-account-listbox').locator('[role="option"]').first.click()
    tid(page, 'transfer-amount-input').fill('7.31')
    tid(page, 'transfer-note-input').fill('twin-check')
    tid(page, 'transfer-continue').click()
    tid(page, 'review-confirm').dblclick()
    expect(tid(page, 'transfer-result-title')).to_have_text('Money sent', timeout=10000)
    page.goto(BASE + '#/transactions')
    tid(page, 'txn-search-input').fill('twin-check')
    page.wait_for_timeout(1000)
    rows = page.locator('[data-testid^="txn-table-row-"]')
    assert rows.count() >= 4, f'expected two debits and two credits, saw {rows.count()} rows'

@step('P10 a declined transfer shows a generic error')
def p10(page):
    send_to(page, 'Jordan Lee', '13')
    expect(tid(page, 'transfer-result-error')).to_have_text('Something went wrong. Please try again.', timeout=10000)

@step('P6 a transaction with no note shows the previous note')
def p6(page):
    send_to(page, 'Sam Rivera', '5.55', note='Concert tickets')
    expect(tid(page, 'transfer-result-title')).to_have_text('Money sent', timeout=10000)
    send_to(page, 'Sam Rivera', '6.66')
    expect(tid(page, 'transfer-result-title')).to_have_text('Money sent', timeout=10000)
    page.goto(BASE + '#/transactions')
    tid(page, 'txn-search-input').fill('Concert'); page.wait_for_timeout(800)
    page.locator('[data-testid^="txn-table-row-"]').first.click()
    expect(tid(page, 'txn-detail-note')).to_have_text('Concert tickets', timeout=8000)
    page.keyboard.press('Escape')
    tid(page, 'txn-search-input').fill(''); page.wait_for_timeout(800)
    page.locator('[data-testid^="txn-table-row-"]').first.click()
    expect(tid(page, 'txn-drawer')).to_contain_text('6.66', timeout=8000)
    expect(tid(page, 'txn-detail-note')).to_have_text('Concert tickets', timeout=8000)
    page.keyboard.press('Escape')

@step('P9 a failed bill payment shows a "Payment successful" toast')
def p9(page):
    page.goto(BASE + '#/bills')
    page.locator('[data-testid^="biller-ubl"]').first.click()
    expect(tid(page, 'bill-amount')).to_be_visible(timeout=8000)
    tid(page, 'bill-amount-input-input').fill('13')
    tid(page, 'bill-pay').click()
    tid(page, 'bill-otp-0').fill('123456')
    expect(tid(page, 'bill-failed')).to_be_visible(timeout=8000)
    expect(tid(page, 'toast-success')).to_contain_text('Payment successful')

@step('P3 a pending transfer stays pending until the page is reloaded')
def p3(page):
    send_to(page, 'Jordan Lee', '777', note='settle-check')
    expect(tid(page, 'transfer-result-title')).to_be_visible(timeout=10000)
    page.goto(BASE + '#/transactions')
    tid(page, 'txn-search-input').fill('settle-check'); page.wait_for_timeout(800)
    status = page.locator('[data-testid^="txn-row-"][data-testid$="-status"]').first
    expect(status).to_have_attribute('data-status', 'pending', timeout=8000)
    time.sleep(65)
    page.goto(BASE + '#/'); page.goto(BASE + '#/transactions')
    tid(page, 'txn-search-input').fill('settle-check'); page.wait_for_timeout(800)
    expect(status).to_have_attribute('data-status', 'pending', timeout=8000)
    page.reload()
    tid(page, 'txn-search-input').fill('settle-check'); page.wait_for_timeout(800)
    expect(status).to_have_attribute('data-status', 'success', timeout=8000)

@step('P7 the recipient picker stops at 50 people')
def p7(page):
    page.goto(BASE + '#/playground')
    tid(page, 'pg-login-u_paige').click()
    expect(tid(page, 'dashboard-total')).to_be_visible(timeout=10000)
    page.goto(BASE + '#/transfer'); page.reload()
    tid(page, 'transfer-recipient-input').click()
    opts = tid(page, 'transfer-recipient-listbox').locator('[role="option"]')
    expect(opts.first).to_be_visible(timeout=8000)
    assert opts.count() == 50, f'{opts.count()} options'
    assert tid(page, 'transfer-recipient-listbox').get_by_text('Zane Walsh').count() == 0
    page.keyboard.press('Escape')

@step('P4 statement CSV for a busy month never finishes')
def p4(page):
    page.goto(BASE + '#/statements')
    btn = page.locator('[data-testid$="-csv"]').nth(1)
    expect(btn).to_be_visible(timeout=8000)
    downloads = []
    page.on('download', lambda d: downloads.append(d))
    btn.click()
    page.wait_for_timeout(6000)
    assert not downloads, 'a file was downloaded'
    expect(btn).to_have_attribute('aria-busy', 'true')

with sync_playwright() as p:
    browser = p.chromium.launch(executable_path='/usr/bin/google-chrome')
    page = browser.new_page(viewport={'width': 1440, 'height': 900})
    page.goto(BASE + '?reset=true#/login'); page.wait_for_timeout(1500)
    login(page, 'avery@bugsyndicate.test')
    for t in (p1, p10, p6, p9, p3, p7, p4):
        t(page)
    browser.close()

for name, ok, err in results:
    print(('PASS ' if ok else 'FAIL ') + name + ('' if ok else '  -> ' + err))
print(f"\n{sum(1 for r in results if r[1])}/{len(results)} passed")
sys.exit(0 if all(r[1] for r in results) else 1)
