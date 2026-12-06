"""Browser checks for the third set of planted scenarios (a PASS means it behaves as planted).
   python3 e2e/planted3.py http://localhost:4173/
"""
import sys, re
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

def tid(p, t): return p.get_by_test_id(t)
def money(s): return float(re.sub(r'[^0-9.\-]', '', s))

def login(p, email='avery@bugsyndicate.test'):
    p.goto(BASE + '#/login')
    tid(p, 'login-email-input').fill(email)
    tid(p, 'login-password-input').fill('Test@1234')
    tid(p, 'login-submit').click()
    tid(p, 'login-otp-0').fill('123456')
    expect(tid(p, 'dashboard-total')).to_be_visible(timeout=10000)

def send(p, who, amount, mode=None, note=''):
    p.goto(BASE + '#/transfer'); p.reload()
    tid(p, 'transfer-recipient-input').click()
    tid(p, 'transfer-recipient-listbox').locator('[role=option]', has_text=who).first.click()
    tid(p, 'transfer-amount-input').fill(amount)
    if note: tid(p, 'transfer-note-input').fill(note)
    if mode == 'ACH': p.get_by_label(re.compile('Standard ACH')).check()
    tid(p, 'transfer-continue').click(); tid(p, 'review-confirm').click()
    tid(p, 'transfer-otp-0').fill('123456'); tid(p, 'transfer-otp-submit').click()
    expect(tid(p, 'transfer-result-title')).to_be_visible(timeout=10000)

@step('B21 Home keeps showing the old balance after a transfer, even after a reload')
def b21(p):
    p.goto(BASE + '#/'); before = money(tid(p, 'dashboard-total').inner_text())
    send(p, 'Jordan Lee', '25')
    p.goto(BASE + '#/'); p.reload(); expect(tid(p, 'dashboard-total')).to_be_visible(timeout=8000)
    home = money(tid(p, 'dashboard-total').inner_text())
    p.evaluate("Object.keys(sessionStorage).filter(k => k.startsWith('bs_home_')).forEach(k => sessionStorage.removeItem(k))")
    p.reload(); expect(tid(p, 'dashboard-total')).to_be_visible(timeout=8000)
    fresh = money(tid(p, 'dashboard-total').inner_text())
    assert home == before and fresh == before - 25, f'before {before}, home after transfer {home}, fresh {fresh}'

@step('B22 the recipients count still includes a removed recipient')
def b22(p):
    p.goto(BASE + '#/recipients'); expect(tid(p, 'recipients-count')).to_be_visible(timeout=8000)
    count0 = int(re.search(r'\d+', tid(p, 'recipients-count').inner_text()).group())
    rows0 = p.locator('[data-testid$="-delete"][data-testid^="recipient-"]').count()
    p.locator('[data-testid$="-delete"][data-testid^="recipient-"]').last.click(); tid(p, 'recipient-delete-confirm').click()
    expect(p.locator('[data-testid$="-delete"][data-testid^="recipient-"]')).to_have_count(rows0 - 1, timeout=8000)
    count1 = int(re.search(r'\d+', tid(p, 'recipients-count').inner_text()).group())
    assert count1 == count0 and rows0 == count0, f'count {count0}->{count1}, rows {rows0}->{rows0 - 1}'

@step('B23 a declined ACH transfer shows no reason anywhere')
def b23(p):
    send(p, 'Jordan Lee', '13', mode='ACH', note='ach-decline')
    shown = tid(p, 'transfer-result-error').inner_text()
    p.goto(BASE + '#/transactions'); tid(p, 'txn-search-input').fill('ach-decline'); p.wait_for_timeout(800)
    p.locator('[data-testid^="txn-table-row-"]').first.click(); p.wait_for_timeout(600)
    details = tid(p, 'txn-drawer').inner_text(); p.keyboard.press('Escape')
    p.goto(BASE + '#/notifications'); p.wait_for_timeout(600)
    notif = p.locator('main').inner_text()
    assert 'could not complete' not in (shown + details) and 'Something went wrong' in shown, (shown, details[:200])
    assert 'could not complete' not in notif.split('Transfer failed')[1][:200] if 'Transfer failed' in notif else True

@step('B25 a transfer question needs the reference from the receipt')
def b25(p):
    send(p, 'Jordan Lee', '9.99')
    ref = tid(p, 'transfer-result-ref').inner_text().strip()
    p.goto(BASE + '#/support'); tid(p, 'ticket-new').click()
    tid(p, 'ticket-subject-input').fill('Question about a transfer')
    tid(p, 'ticket-category-input').click(); tid(p, 'ticket-category-listbox').get_by_role('option', name='Transfers').click()
    tid(p, 'ticket-message-input').fill('Has my transfer arrived yet?')
    tid(p, 'ticket-submit').click()
    expect(tid(p, 'ticket-reference')).to_contain_text('Enter the transfer reference', timeout=5000)
    tid(p, 'ticket-reference-input').fill(ref); tid(p, 'ticket-submit').click()
    expect(tid(p, 'ticket-thread')).to_contain_text(ref, timeout=8000)

with sync_playwright() as pw:
    br = pw.chromium.launch(executable_path='/usr/bin/google-chrome')
    page = br.new_context(viewport={'width': 1440, 'height': 900}).new_page()
    page.goto(BASE + '?reset=true#/login'); page.wait_for_timeout(1500)
    login(page)
    for t in (b21, b22, b23, b25):
        t(page)
    br.close()

for name, ok, err in results:
    print(('PASS ' if ok else 'FAIL ') + name + ('' if ok else '  -> ' + err))
print(f"\n{sum(1 for r in results if r[1])}/{len(results)} passed")
sys.exit(0 if all(r[1] for r in results) else 1)
