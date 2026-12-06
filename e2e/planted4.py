"""Browser checks for the fourth set of planted scenarios (a PASS means it behaves as planted).
   python3 e2e/planted4.py http://localhost:4173/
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

def tid(p, t): return p.get_by_test_id(t)
def money(s): return float(re.sub(r'[^0-9.\-]', '', s))

def login(p, email='avery@bugsyndicate.test', pw='Test@1234'):
    p.goto(BASE + '#/login')
    tid(p, 'login-email-input').fill(email)
    tid(p, 'login-password-input').fill(pw)
    tid(p, 'login-submit').click()
    tid(p, 'login-otp-0').fill('123456')
    expect(tid(p, 'dashboard-total')).to_be_visible(timeout=10000)

def as_user(p, uid):
    p.goto(BASE + '#/playground'); tid(p, f'pg-login-{uid}').click()
    expect(tid(p, 'dashboard-total')).to_be_visible(timeout=10000)

@step('C1 a link with another customer’s transaction reference opens it')
def c1(p):
    as_user(p, 'u_owen')
    p.goto(BASE + '#/transactions'); first = p.locator('[data-testid^="txn-table-row-"]').first
    expect(first).to_be_visible(timeout=8000)
    ref = first.get_attribute('data-testid').replace('txn-table-row-', '')
    who = first.inner_text().split('\n')[0]
    as_user(p, 'u_avery')
    p.goto(BASE + f'#/transactions?open={ref}')
    expect(tid(p, 'txn-drawer')).to_contain_text(who.split(',')[0][:12], timeout=8000)

@step('C6 pasting 1e3 into the amount becomes $1,000')
def c6(p):
    p.goto(BASE + '#/transfer'); p.reload()
    f = tid(p, 'transfer-amount-input'); f.click()
    p.evaluate("""() => { const e = document.activeElement; const dt = new DataTransfer(); dt.setData('text', '1e3'); e.dispatchEvent(new ClipboardEvent('paste', { clipboardData: dt, bubbles: true, cancelable: true })); }""")
    expect(f).to_have_value('1000')

@step('C7 sorting by amount puts $100 before $20')
def c7(p):
    p.goto(BASE + '#/transactions?sort=amount&dir=asc&pageSize=50'); p.wait_for_timeout(1200)
    amounts = [money(re.search(r'\$[\d,]+\.\d\d', r.inner_text()).group()) for r in p.locator('[data-testid^="txn-table-row-"]').all()]
    assert any(b < a for a, b in zip(amounts, amounts[1:])), amounts[:10]

@step('C8 the last page shows one fewer row than its range says')
def c8(p):
    p.goto(BASE + '#/transactions'); p.wait_for_timeout(1000)
    total = int(re.search(r'of ([\d,]+)', tid(p, 'txn-pager-summary').inner_text()).group(1).replace(',', ''))
    pages = -(-total // 10)
    p.goto(BASE + f'#/transactions?page={pages}'); p.wait_for_timeout(1000)
    a, b = [int(x.replace(',', '')) for x in re.search(r'Showing ([\d,]+)\D+([\d,]+) of', tid(p, 'txn-pager-summary').inner_text()).groups()]
    rows = p.locator('[data-testid^="txn-table-row-"]').count()
    assert rows == (b - a + 1) - 1, f'range {a}-{b}, rows {rows}'

@step('C9 the Freeze card dialog: Tab leaves the dialog and never reaches Freeze')
def c9(p):
    p.goto(BASE + '#/cards'); tid(p, 'card-freeze').click(); expect(tid(p, 'freeze-modal')).to_be_visible()
    p.wait_for_timeout(200)
    reached, escaped = False, False
    for _ in range(6):
        p.keyboard.press('Tab')
        info = p.evaluate("() => ({ id: document.activeElement?.getAttribute('data-testid'), inside: !!document.activeElement?.closest('[data-testid=freeze-modal]') })")
        if info['id'] == 'freeze-confirm': reached = True
        if not info['inside']: escaped = True
    p.keyboard.press('Escape')
    assert not reached and escaped, f'reached {reached}, escaped {escaped}'

@step('C4 a statement whose totals don’t add up by a cent')
def c4(p):
    p.goto(BASE + '#/statements'); tid(p, 'statement-2026-06-view').click()
    expect(tid(p, 'statement-closing')).to_be_visible(timeout=8000)
    vals = [money(x.inner_text()) for x in tid(p, 'statement-modal').locator('.stat__value').all()]
    opening, inn, out, closing = vals[:4]
    assert round(opening + inn - out - closing, 2) == 0.01, vals
    p.keyboard.press('Escape')

@step('C2 the old password still signs in after changing it')
def c2(p):
    p.goto(BASE + '#/settings')
    tid(p, 'settings-current-password-input').fill('Test@1234')
    tid(p, 'settings-new-password-input').fill('NewPass@5678')
    tid(p, 'settings-confirm-password-input').fill('NewPass@5678')
    tid(p, 'settings-password-save').click()
    expect(tid(p, 'login-email-input')).to_be_visible(timeout=8000)
    login(p, pw='Test@1234')

@step('C10 searching Paige’s history takes over 5 seconds; Avery’s is quick')
def c10(p):
    def timed(uid):
        as_user(p, uid); p.goto(BASE + '#/transactions'); p.wait_for_timeout(800)
        t0 = time.time(); tid(p, 'txn-search-input').fill('a')
        p.wait_for_function("() => !document.querySelector('[aria-busy=true]')", timeout=15000)
        p.wait_for_timeout(300)
        expect(p.locator('[data-testid^="txn-table-row-"]').first).to_be_visible(timeout=15000)
        return time.time() - t0
    slow, fast = timed('u_paige'), timed('u_avery')
    assert slow > 5 and fast < 3, f'paige {slow:.1f}s, avery {fast:.1f}s'

with sync_playwright() as pw:
    br = pw.chromium.launch(executable_path='/usr/bin/google-chrome')
    page = br.new_context(viewport={'width': 1440, 'height': 900}).new_page()
    page.goto(BASE + '?reset=true#/login'); page.wait_for_timeout(1500)
    login(page)
    for t in (c1, c6, c7, c8, c9, c4, c2, c10):
        t(page)
    br.close()

for name, ok, err in results:
    print(('PASS ' if ok else 'FAIL ') + name + ('' if ok else '  -> ' + err))
print(f"\n{sum(1 for r in results if r[1])}/{len(results)} passed")
sys.exit(0 if all(r[1] for r in results) else 1)
