"""Browser checks for the second set of planted scenarios (a PASS means it behaves as planted).
   python3 e2e/planted2.py http://localhost:4173/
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

def login(p, email='avery@bugsyndicate.test'):
    p.goto(BASE + '#/login')
    tid(p, 'login-email-input').fill(email)
    tid(p, 'login-password-input').fill('Test@1234')
    tid(p, 'login-submit').click()
    tid(p, 'login-otp-0').fill('123456')
    expect(tid(p, 'dashboard-total')).to_be_visible(timeout=10000)

def logout(p):
    tid(p, 'user-menu').click(); tid(p, 'menu-logout').click()
    expect(tid(p, 'login-email-input')).to_be_visible(timeout=8000)

@step('R13 Home rebuilds just after sign-in (early element goes stale), not on later visits')
def r13(p):
    logout(p)
    tid(p, 'login-email-input').fill('avery@bugsyndicate.test'); tid(p, 'login-password-input').fill('Test@1234')
    tid(p, 'login-submit').click(); tid(p, 'login-otp-0').fill('123456')
    h = tid(p, 'dashboard-total').element_handle(timeout=10000)
    p.wait_for_timeout(1200)
    assert h.evaluate('e => e.isConnected') is False, 'element still attached after sign-in'
    h2 = tid(p, 'dashboard-total').element_handle(timeout=8000)
    p.wait_for_timeout(1200)
    assert h2.evaluate('e => e.isConnected') is True, 'Home rebuilt again'

@step('D15 the previous user’s email is filled in after signing out')
def d15(p):
    logout(p)
    expect(tid(p, 'login-email-input')).to_have_value('avery@bugsyndicate.test')
    login(p)

@step('R5 Sign in with Bug Syndicate ID works through a popup window')
def r5(p):
    logout(p)
    with p.expect_popup() as info:
        tid(p, 'login-id').click()
    pop = info.value
    pop.get_by_test_id('id-email-input').fill('avery@bugsyndicate.test')
    pop.get_by_test_id('id-password-input').fill('Test@1234')
    pop.get_by_test_id('id-submit').click()
    pop.get_by_test_id('id-otp-0').fill('123456')
    pop.wait_for_event('close', timeout=10000)
    expect(tid(p, 'dashboard-total')).to_be_visible(timeout=10000)

@step('R6 Send money field ids change on every load; test ids stay')
def r6(p):
    ids = []
    for _ in range(2):
        p.goto(BASE + '#/transfer'); p.reload()
        el = tid(p, 'transfer-amount-input'); expect(el).to_be_visible(timeout=8000)
        ids.append(el.get_attribute('id'))
    assert ids[0] != ids[1], ids

@step('R7 a narrow last session reopens in the phone layout at full width, until a resize')
def r7(p):
    narrow = p.context.new_page(); narrow.set_viewport_size({'width': 390, 'height': 844})
    narrow.goto(BASE + '#/'); narrow.wait_for_timeout(2000); narrow.close()
    wide = p.context.new_page(); wide.set_viewport_size({'width': 1440, 'height': 900})
    wide.goto(BASE + '#/'); expect(wide.get_by_test_id('dashboard-total')).to_be_visible(timeout=8000)
    try:
        assert wide.evaluate("document.documentElement.classList.contains('compact')"), 'no compact class'
        expect(wide.locator('.bottom-nav')).to_be_visible()
        wide.set_viewport_size({'width': 1400, 'height': 900}); wide.wait_for_timeout(300)
        assert not wide.evaluate("document.documentElement.classList.contains('compact')"), 'compact after resize'
        expect(wide.locator('.bottom-nav')).to_be_hidden()
    finally:
        wide.wait_for_timeout(1700); wide.close()

@step('R11 card number: fill works, fast typing loses digits, normal typing works')
def r11(p):
    p.goto(BASE + '#/cards')
    def attempt(how, number, last4):
        tid(p, 'ext-add').click(); expect(tid(p, 'ext-modal')).to_be_visible()
        tid(p, 'ext-holder-input').fill('Avery Johnson')
        f = tid(p, 'ext-number-input'); f.fill(''); p.wait_for_timeout(100); f = tid(p, 'ext-number-input')
        if how == 'fill': f.fill(number)
        else: f.click(); p.keyboard.type(number, delay=0 if how == 'fast' else 140)
        p.wait_for_timeout(200)
        tid(p, 'ext-expiry-input').fill('1230')
        tid(p, 'ext-submit').click()
        try: expect(tid(p, f'ext-card-{last4}')).to_have_count(1, timeout=4000); ok = True
        except AssertionError: ok = False
        if tid(p, 'ext-modal').count(): tid(p, 'ext-cancel').click()
        return ok
    assert attempt('fill', '4242424242424242', '4242'), 'fill failed'
    assert not attempt('fast', '5555555555554444', '4444'), 'fast typing succeeded'
    assert attempt('slow', '4000056655665556', '5556'), 'normal typing failed'

@step('R12 change-phone code: filling it at once drops digits; typing at normal speed works')
def r12(p):
    p.goto(BASE + '#/profile')
    tid(p, 'profile-change-phone').click()
    tid(p, 'contact-value-input').fill('4155550199')
    tid(p, 'contact-modal').get_by_role('button', name=re.compile('Send code|Continue', re.I)).click()
    expect(tid(p, 'contact-otp-0')).to_be_visible(timeout=8000)
    tid(p, 'contact-otp-0').fill('123456'); p.wait_for_timeout(300)
    got = ''.join(tid(p, f'contact-otp-{i}').input_value() for i in range(6))
    assert got != '123456', f'fill entered {got}'
    for i in range(6): tid(p, f'contact-otp-{i}').fill('')
    tid(p, 'contact-otp-0').click(); p.keyboard.type('123456', delay=120)
    expect(tid(p, 'profile-phone')).to_contain_text('0199', timeout=8000)

@step('R14 biller search lives in an iframe')
def r14(p):
    p.goto(BASE + '#/bills'); tid(p, 'biller-add').click()
    tid(p, 'biller-category-input').click(); tid(p, 'biller-category-listbox').locator('[role=option]', has_text='Water').click()
    assert tid(p, 'biller-search-input').count() == 0, 'search box is in the main page'
    fr = p.frame_locator('[data-testid="biller-frame"]')
    fr.get_by_test_id('biller-search-input').fill('a')
    fr.locator('[data-testid^="biller-option-"]').first.click()
    expect(tid(p, 'biller-company-selected')).to_be_visible(timeout=5000)
    tid(p, 'biller-form-cancel').click()

@step('D16 Try again on a failed bill works once, then does nothing')
def d16(p):
    p.goto(BASE + '#/bills'); p.locator('[data-testid^="biller-ubl"]').first.click()
    expect(tid(p, 'bill-amount')).to_be_visible(timeout=8000)
    tid(p, 'bill-amount-input-input').fill('13'); tid(p, 'bill-pay').click(); tid(p, 'bill-otp-0').fill('123456')
    expect(tid(p, 'bill-failed')).to_be_visible(timeout=8000)
    p.get_by_role('tab', name='History').click(); p.wait_for_timeout(500)
    btn = p.get_by_role('button', name=re.compile('Try again')).first
    btn.click(); expect(tid(p, 'bill-otp-modal')).to_be_visible(timeout=5000)
    tid(p, 'bill-otp-modal').get_by_role('button', name=re.compile('Cancel', re.I)).first.click()
    p.wait_for_timeout(400); btn.click(); p.wait_for_timeout(1200)
    assert tid(p, 'bill-otp-modal').count() == 0, 'second try opened the code dialog'

@step('D19 the Completed filter label includes reversed transfers')
def d19(p):
    p.goto(BASE + '#/playground'); tid(p, 'pg-login-u_owen').click(); expect(tid(p, 'dashboard-total')).to_be_visible(timeout=10000)
    p.goto(BASE + '#/transactions'); p.wait_for_timeout(900)
    tid(p, 'txn-filter-status-input').click()
    lb = tid(p, 'txn-filter-status-listbox')
    done = int(re.search(r'\((\d+)\)', lb.get_by_role('option', name=re.compile('^Completed')).inner_text()).group(1))
    rev = int(re.search(r'\((\d+)\)', lb.get_by_role('option', name=re.compile('^Reversed')).inner_text()).group(1))
    lb.get_by_role('option', name=re.compile('^Completed')).click(); p.wait_for_timeout(900)
    shown = int(re.search(r'(\d+) transactions?', p.locator('main').inner_text()).group(1)) if re.search(r'(\d+) transactions?', p.locator('main').inner_text()) else None
    assert rev > 0 and (shown is None or done == shown + rev), f'label {done}, reversed {rev}, listed {shown}'

@step('D17 statement PDF leaves out refunds that the CSV lists')
def d17(p):
    p.goto(BASE + '#/statements'); p.wait_for_timeout(900)
    for i in range(3):
        with p.expect_download() as d2: p.locator('[data-testid$="-csv"]').nth(i).click()
        csv = open(d2.value.path()).read()
        if 'Reversal' not in csv: continue
        with p.expect_download() as d: p.locator('[data-testid$="-pdf"]').nth(i).click()
        pdf = open(d.value.path(), 'rb').read().decode('latin-1')
        assert 'Reversal' not in pdf, 'PDF lists the reversal'
        return
    raise AssertionError('no month with a reversal in the CSV')

with sync_playwright() as pw:
    br = pw.chromium.launch(executable_path='/usr/bin/google-chrome')
    ctx = br.new_context(viewport={'width': 1440, 'height': 900}, accept_downloads=True)
    page = ctx.new_page()
    page.goto(BASE + '?reset=true#/login'); page.wait_for_timeout(1500)
    login(page)
    for t in (r13, d15, r5, r6, r7, r11, r12, r14, d16, d19, d17):
        t(page)
    br.close()

for name, ok, err in results:
    print(('PASS ' if ok else 'FAIL ') + name + ('' if ok else '  -> ' + err))
print(f"\n{sum(1 for r in results if r[1])}/{len(results)} passed")
sys.exit(0 if all(r[1] for r in results) else 1)
