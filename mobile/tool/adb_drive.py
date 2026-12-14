#!/usr/bin/env python3
"""Drives the installed app on an Android emulator the way Appium-based tools do: it reads the
accessibility tree (uiautomator dump), finds elements by resource-id (the app's test ids), taps
them and types into them. Saves a screenshot and the element list for every step.

Usage: adb_drive.py <results-dir> [flow ...]   (flows: smoke, all)
"""
import json
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

OUT = sys.argv[1] if len(sys.argv) > 1 else 'drive-results'
PKG = 'com.bugsyndicate.app'
os.makedirs(OUT, exist_ok=True)
LOG = open(os.path.join(OUT, 'drive.log'), 'a')
STEPS = []


def log(*a):
    line = ' '.join(str(x) for x in a)
    print(line, flush=True)
    LOG.write(line + '\n')
    LOG.flush()


def adb(*args, check=False, timeout=60):
    r = subprocess.run(['adb', *args], capture_output=True, timeout=timeout)
    if check and r.returncode != 0:
        raise RuntimeError(f'adb {args}: {r.stderr.decode(errors="replace")}')
    return r.stdout


def dump():
    for _ in range(3):
        adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml')
        raw = adb('shell', 'cat', '/sdcard/ui.xml').decode('utf-8', errors='replace')
        if '<hierarchy' in raw:
            try:
                return ET.fromstring(raw[raw.index('<?xml') if '<?xml' in raw else raw.index('<hierarchy'):])
            except ET.ParseError:
                pass
        time.sleep(0.5)
    return ET.fromstring('<hierarchy/>')


def nodes(root=None):
    root = root if root is not None else dump()
    found = list(root.iter('node'))
    # The emulator sometimes shows "<app> isn't responding" for the launcher or a system app.
    # It isn't ours and it covers the screen: choose Wait and look again.
    for n in found:
        if n.get('resource-id') == 'android:id/aerr_wait':
            x, y = center(n)
            adb('shell', 'input', 'tap', str(x), str(y))
            log('[system] dismissed an "isn\'t responding" dialog')
            time.sleep(1)
            return list(dump().iter('node'))
    return found


def bounds(n):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds', ''))
    if not m:
        return None
    x1, y1, x2, y2 = map(int, m.groups())
    return x1, y1, x2, y2


def center(n):
    b = bounds(n)
    return ((b[0] + b[2]) // 2, (b[1] + b[3]) // 2) if b else None


def find(rid=None, rid_re=None, text=None, desc=None, timeout=12.0, visible=True):
    """Waits for an element by resource-id (exact or regex), text or content-desc."""
    end = time.time() + timeout
    while True:
        for n in nodes():
            r = n.get('resource-id', '')
            if rid and r != rid:
                continue
            if rid_re and not re.search(rid_re, r):
                continue
            if text and text not in n.get('text', ''):
                continue
            if desc and desc not in n.get('content-desc', ''):
                continue
            b = bounds(n)
            if visible and (not b or b[2] - b[0] <= 0 or b[3] - b[1] <= 0):
                continue
            return n
        if time.time() > end:
            return None
        time.sleep(0.6)


def tap(rid=None, **kw):
    timeout = kw.pop('timeout', 6.0)
    n = find(rid, timeout=timeout, **kw)
    if n is None:
        n = scroll_to(rid, **kw)  # below the fold: scroll down to it
    if n is None:
        n = scroll_to(rid, direction='down', **kw)  # or back up
    if n is None:
        raise RuntimeError(f'not found: {rid or kw}')
    x, y = center(n)
    adb('shell', 'input', 'tap', str(x), str(y))
    time.sleep(0.8)
    return n


def type_into(rid, text, **kw):
    tap(rid, **kw)
    time.sleep(0.4)
    # adb input text sends key presses; escape spaces and shell specials.
    safe = text.replace(' ', '%s').replace('@', '\\@').replace('&', '\\&').replace('$', '\\$')
    adb('shell', 'input', 'text', safe)
    time.sleep(0.6)


def type_code(rid, code):
    """Types a code one digit at a time, at a person's pace. (adb sends key events, and a key that
    arrives while focus is moving to the next box can be lost; Appium's sendKeys sets the text instead.)"""
    tap(rid)
    time.sleep(0.4)
    for d in code:
        adb('shell', 'input', 'text', d)
        time.sleep(0.25)
    time.sleep(0.4)


def text_of(n):
    """All the text and labels in an element and everything inside it."""
    if n is None:
        return ''
    return ' '.join(x.get('text') or x.get('content-desc') or '' for x in n.iter('node')).strip()


def clear_field(rid, **kw):
    tap(rid, **kw)
    adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END')
    for _ in range(4):
        adb('shell', 'input', 'keyevent', *(['KEYCODE_DEL'] * 15))


def back():
    adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
    time.sleep(1.0)


def hide_keyboard():
    out = adb('shell', 'dumpsys', 'input_method').decode(errors='replace')
    if 'mInputShown=true' in out:
        back()


def swipe_up(times=1):
    for _ in range(times):
        adb('shell', 'input', 'swipe', '540', '1700', '540', '800', '400')
        time.sleep(0.8)


def swipe_down(times=1):
    for _ in range(times):
        adb('shell', 'input', 'swipe', '540', '800', '540', '1700', '400')
        time.sleep(0.8)


def scroll_to(rid=None, rid_re=None, max_swipes=8, direction='up', **kw):
    kw.pop('timeout', None)
    for _ in range(max_swipes):
        n = find(rid, rid_re=rid_re, timeout=1.2, **kw)
        if n is not None:
            b = bounds(n)
            if b and 150 < b[1] and b[3] < 2200:
                return n
        (swipe_up if direction == 'up' else swipe_down)()
    return find(rid, rid_re=rid_re, timeout=2, **kw)


def shot(name):
    time.sleep(0.8)
    png = adb('exec-out', 'screencap', '-p', timeout=30)
    with open(os.path.join(OUT, f'{name}.png'), 'wb') as f:
        f.write(png)
    ids = sorted({n.get('resource-id') for n in nodes() if n.get('resource-id') and not n.get('resource-id').startswith('android:')})
    STEPS.append({'step': name, 'ids': ids})
    log(f'[shot] {name}: {len(ids)} ids')


def step(name, fn):
    t = time.time()
    try:
        fn()
        log(f'PASS {name} ({time.time() - t:.1f}s)')
        return True
    except Exception as e:  # keep going: one broken step shouldn't hide the rest
        log(f'FAIL {name}: {e}')
        try:
            shot(f'fail-{name}')
        except Exception:
            pass
        return False


def launch(clear=True):
    if clear:
        adb('shell', 'pm', 'clear', PKG)
    adb('shell', 'monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
    time.sleep(6)


def deep_link(url):
    adb('shell', 'am', 'start', '-W', '-a', 'android.intent.action.VIEW', '-d', url, PKG)
    time.sleep(3)


def sign_in(user='avery'):
    tap(f'login-use-{user}')
    hide_keyboard()
    tap('login-submit')
    box = find('login-otp-0', timeout=20)
    if box is None:
        raise RuntimeError('no code step after sign-in')
    type_code('login-otp-0', '123456')
    if find('mnav-dashboard', timeout=25) is None:
        raise RuntimeError('Home did not open')
    time.sleep(2.5)


def flow_smoke():
    results = {}
    def start():
        launch()
        if find('login-submit', timeout=30) is None:
            raise RuntimeError('no sign-in screen')
    results['launch'] = step('launch', start)
    shot('01-sign-in')
    results['sign-in'] = step('sign-in-avery', lambda: sign_in('avery'))
    shot('02-home')
    step('home-scroll', lambda: swipe_up(2))
    shot('03-home-lower')
    step('accounts-tab', lambda: tap('mnav-accounts'))
    shot('04-accounts')

    def send_money():
        tap('mnav-transfer')
        tap(rid_re=RECIPIENT_SELECT)
        tap(rid_re=r'^transfer-recipient-option-')
        type_into(None, '25', rid_re=r'-amount$')
        hide_keyboard()
        n = scroll_to('transfer-continue')
        if n is None:
            raise RuntimeError('no Continue')
        tap('transfer-continue')
        if find('review-confirm', timeout=15) is None:
            raise RuntimeError('no review step')
        shot('06-review')
        tap('review-confirm')
        if find('transfer-otp-0', timeout=15) is None:
            raise RuntimeError('no transfer code dialog')
        type_into('transfer-otp-0', '123456')
        hide_keyboard()
        tap('transfer-otp-submit')
        if find('transfer-result-title', timeout=20) is None:
            raise RuntimeError('no result')

    step('send-tab', lambda: tap('mnav-transfer'))
    shot('05-send-money')
    step('send-money-25', send_money)
    shot('07-transfer-result')
    step('cards-tab', lambda: tap('mnav-cards'))
    shot('08-cards')

    for i, (nav, name) in enumerate([
        ('transactions', 'transactions'), ('recipients', 'recipients'), ('bills', 'bills'), ('statements', 'statements'),
        ('notifications', 'notifications'), ('support', 'help'), ('profile', 'profile'), ('settings', 'settings'),
        ('playground', 'playground'), ('whats-new', 'whats-new'),
    ]):
        def go(nav=nav):
            tap('mnav-more')
            if find('mobile-menu', timeout=8) is None:
                raise RuntimeError('no More menu')
            n = scroll_to(f'drawer-nav-{nav}', max_swipes=3)
            if n is None:
                raise RuntimeError(f'no drawer-nav-{nav}')
            tap(f'drawer-nav-{nav}')
            time.sleep(2.5)
        if i == 0:
            step('more-menu', lambda: tap('mnav-more'))
            shot('09-more-menu')
            back()
        step(f'open-{name}', go)
        shot(f'{10 + i:02d}-{name}')
        back()

    def txn_deep_link():
        deep_link('bugsyndicate://app/transactions?open=BGS10000140')
        time.sleep(3)
    step('deep-link-transaction', txn_deep_link)
    shot('20-deep-link-transaction')

    def sign_out():
        back()
        back()
        tap('user-menu')
        tap('menu-logout')
        if find('login-notice', timeout=10) is None:
            raise RuntimeError('no sign-out notice')
    step('sign-out', sign_out)
    shot('21-signed-out')
    return results


def label(n):
    return (n.get('text') or n.get('content-desc') or '') if n is not None else ''


CHECKS = []


def check(name, ok, detail=''):
    CHECKS.append({'check': name, 'planted_behaviour_seen': bool(ok), 'detail': detail})
    log(f'CHECK {name}: {"as planted" if ok else "NOT as planted"} {detail}')


# The recipient select's id is salted ("<salt>-recipient"); the "A saved recipient" radio
# (transfer-to-type-recipient) also ends in -recipient, so match the salted one only.
RECIPIENT_SELECT = r'^(?!transfer-)[^-]+-recipient$'


def otp(prefix, submit=True):
    if find(f'{prefix}-0', timeout=15) is None:
        raise RuntimeError(f'no {prefix} code boxes')
    # Key presses in one burst: the boxes must keep every digit while focus moves along.
    type_into(f'{prefix}-0', '123456')
    hide_keyboard()
    if submit and find(f'{prefix}-0', timeout=2) is not None and find(f'{prefix}-submit', timeout=2) is not None:
        tap(f'{prefix}-submit')


def go_home():
    for _ in range(4):
        if find('mnav-dashboard', timeout=2) is not None:
            break
        back()
    tap('mnav-dashboard')


def send(amount, own=False, mode=None, note=None, double=False):
    go_home()
    tap('mnav-transfer')
    time.sleep(1.5)
    if own:
        tap('transfer-to-type-own')
        tap(rid_re=r'-to-account$')
        tap(rid_re=r'^transfer-to-account-option-')
    else:
        tap(rid_re=RECIPIENT_SELECT)
        tap(rid_re=r'^transfer-recipient-option-')
    type_into(None, amount, rid_re=r'-amount$')
    hide_keyboard()
    if note:
        type_into(None, note, rid_re=r'-note$')
        hide_keyboard()
    if mode == 'ACH':
        tap('transfer-mode-ACH')
    tap('transfer-continue')
    n = find('review-confirm', timeout=15)
    if n is None:
        raise RuntimeError('no review step')
    if double:
        x, y = center(n)
        subprocess.run(['adb', 'shell', f'input tap {x} {y}; input tap {x} {y}'])
    else:
        tap('review-confirm')
    if not own:
        otp('transfer-otp')
    if find('transfer-result-title', timeout=25) is None:
        raise RuntimeError('no transfer result')


def flow_planted():
    launch()
    find('login-submit', timeout=30)
    step('planted-sign-in', lambda: sign_in('avery'))

    def p10():
        send('13')
        title = label(find('transfer-result-title', timeout=5))
        err = text_of(find('transfer-result-error', timeout=5))
        shot('p10-declined-transfer')
        check('10 declined transfer shows a generic error', title == 'Transfer failed' and 'Something went wrong' in err, f'title={title!r} error={err!r}')
    step('p10', p10)

    def r6():
        go_home()
        tap('mnav-transfer')
        a = find(rid_re=r'-amount$', timeout=10)
        go_home()
        tap('mnav-transfer')
        b = find(rid_re=r'-amount$', timeout=10)
        ida, idb = (a.get('resource-id') if a is not None else ''), (b.get('resource-id') if b is not None else '')
        check('R6 Send money field ids change on every open', ida and idb and ida != idb and ida != 'transfer-amount', f'{ida} then {idb}')
    step('r6', r6)

    def p1():
        send('7.31', own=True, double=True)
        go_home()
        tap('mnav-more')
        tap('drawer-nav-transactions')
        time.sleep(3)
        def seen():
            return {n.get('resource-id') for n in nodes() if re.match(r'^txn-row-BGS\d+$', n.get('resource-id', '')) and '$7.31' in text_of(n)}
        rows = seen()
        swipe_up()
        rows |= seen()
        shot('p1-double-tap-transactions')
        check('1 double tap on Send creates two transfers', len(rows) >= 3, f'{len(rows)} rows of $7.31 (one debit and one credit per transfer)')
    step('p1', p1)

    def p9_16():
        go_home()
        tap('mnav-more')
        tap('drawer-nav-bills')
        time.sleep(2)
        tap(rid_re=r'^biller-ubl_[^-]+$')
        time.sleep(2)
        clear_field('bill-amount-input')
        type_into('bill-amount-input', '13')
        hide_keyboard()
        tap('bill-pay')
        otp('bill-otp', submit=False)
        # Toasts last 5 seconds (as on the web), so look for it first.
        ok_toast = find('toast-success', timeout=4)
        shot('p9-failed-bill-success-toast')
        failed = find('bill-failed', timeout=10)
        check('9 a failed bill also shows "Payment successful"', failed is not None and ok_toast is not None, '')
        tap('bill-retry')
        first = find('bill-otp-modal', timeout=8)
        if first is not None:
            tap('bill-otp-cancel')
        time.sleep(1)
        tap('bill-retry')
        second = find('bill-otp-modal', timeout=5)
        shot('p16-try-again-twice')
        check('16 "Try again" works once, then does nothing', first is not None and second is None, f'first={first is not None} second={second is not None}')
    step('p9-p16', p9_16)

    def p34():
        go_home()
        tap('mnav-cards')
        time.sleep(2)
        tap('card-freeze')
        n = find('freeze-confirm', timeout=8)
        shot('p34-freeze-dialog')
        ok = n is not None and n.get('clickable') == 'false' and not label(n) and n.get('focusable') == 'false'
        check('34 "Freeze card" is hidden from screen readers', ok, f'clickable={n.get("clickable") if n is not None else None} label={label(n)!r}')
        tap('freeze-cancel')
    step('p34', p34)

    def p11():
        go_home()
        tap('mnav-cards')
        time.sleep(2)
        tap('ext-add')
        type_into('ext-holder', 'Avery Johnson')
        type_into('ext-number', '4242424242424242')
        n = find('ext-number', timeout=5)
        digits = re.sub(r'\D', '', label(n))
        shot('p11-card-number-typing')
        check('11 card number drops fast key-by-key input', len(digits) < 16, f'kept {len(digits)} of 16 digits')
        hide_keyboard()
        tap('ext-cancel')
    step('p11', p11)

    def p14():
        go_home()
        tap('mnav-more')
        tap('drawer-nav-bills')
        tap('biller-add')
        tap('biller-category')
        tap('biller-category-option-electricity')
        time.sleep(4)
        web = [n for n in nodes() if n.get('class') == 'android.webkit.WebView']
        shot('p14-biller-directory-webview')
        check('14 biller search is inside a web view', len(web) > 0, f'{len(web)} WebView nodes')
        back()
    step('p14', p14)

    def p15():
        go_home()
        tap('user-menu')
        tap('menu-logout')
        n = find('login-email', timeout=10)
        shot('p15-email-after-sign-out')
        check('15 previous user\'s email is filled in after signing out', label(n) == 'avery@bugsyndicate.test', f'email field={label(n)!r}')
    step('p15', p15)

    def p4():
        clear_field('login-email')
        type_into('login-email', 'paige@bugsyndicate.test')
        type_into('login-password', 'Test@1234')
        hide_keyboard()
        tap('login-submit')
        otp('login-otp', submit=False)
        find('mnav-dashboard', timeout=25)
        time.sleep(2)
        tap('mnav-more')
        tap('drawer-nav-statements')
        time.sleep(3)
        months = [n for n in nodes() if re.match(r'^statement-\d{4}-\d{2}-count$', n.get('resource-id', ''))]
        big = None
        for n in months:
            m = re.search(r'([\d,]+)', label(n))
            if m and int(m.group(1).replace(',', '')) > 30:
                big = n.get('resource-id')[len('statement-'):-len('-count')]
                break
        if big is None:
            raise RuntimeError('no month with more than 30 transactions')
        tap(f'statement-{big}-pdf')
        time.sleep(12)
        done = find('toast-success', timeout=2)
        shot('p4-statement-export-stuck')
        check('4 statement export never finishes for a month with more than 30 transactions', done is None, f'month {big}')
    step('p4', p4)


if __name__ == '__main__':
    flows = sys.argv[2:] or ['smoke']
    if 'smoke' in flows or 'all' in flows:
        flow_smoke()
    if 'planted' in flows or 'all' in flows:
        flow_planted()
    with open(os.path.join(OUT, 'ids.json'), 'w') as f:
        json.dump(STEPS, f, indent=1)
    with open(os.path.join(OUT, 'planted.json'), 'w') as f:
        json.dump(CHECKS, f, indent=1)
    fails = sum(1 for line in open(os.path.join(OUT, 'drive.log')) if line.startswith('FAIL'))
    log(f'done, {fails} failed steps')
