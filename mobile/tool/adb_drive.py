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
    return list(root.iter('node'))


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
    type_into('login-otp-0', '123456')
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
        tap(rid_re=r'-recipient$')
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
        deep_link('bugsyndicate://app/transactions?open=BGS20001001')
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


if __name__ == '__main__':
    flows = sys.argv[2:] or ['smoke']
    if 'smoke' in flows or 'all' in flows:
        flow_smoke()
    with open(os.path.join(OUT, 'ids.json'), 'w') as f:
        json.dump(STEPS, f, indent=1)
    fails = sum(1 for line in open(os.path.join(OUT, 'drive.log')) if line.startswith('FAIL'))
    log(f'done, {fails} failed steps')
