"""Signs in to the live server the way the app does (X-Sandbox, code step) and lists the accounts.

Usage: python3 tool/prod_api_check.py [api base]   (default https://bug-syndicate.netlify.app/api)
Runs in a sandbox of its own, so it never touches a tester's data.
"""
import json
import os
import sys
import time
import urllib.request

BASE = (sys.argv[1] if len(sys.argv) > 1 else 'https://bug-syndicate.netlify.app/api').rstrip('/')
SANDBOX = 'sb_ci_' + os.environ.get('GITHUB_RUN_ID', str(int(time.time())))


def call(method, path, body=None, token=None):
    req = urllib.request.Request(BASE + path, method=method, data=json.dumps(body).encode() if body is not None else None)
    req.add_header('Content-Type', 'application/json')
    req.add_header('X-Sandbox', SANDBOX)
    if token:
        req.add_header('Authorization', 'Bearer ' + token)
    t = time.time()
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            status, payload = r.status, json.loads(r.read() or b'null')
    except urllib.error.HTTPError as e:
        status, payload = e.code, json.loads(e.read() or b'null')
    print(f'{method} {path} -> {status} in {time.time() - t:.1f}s')
    return status, payload


ok = True
s, p = call('POST', '/auth/login', {'email': 'avery@bugsyndicate.test', 'password': 'Test@1234'})
data = (p or {}).get('data') or {}
token = data.get('token')
if not token and data.get('challenge'):
    s, p = call('POST', '/auth/login/verify', {'challengeId': data['challenge']['id'], 'code': '123456'})
    token = ((p or {}).get('data') or {}).get('token')
if not token:
    print('no token:', json.dumps(p)[:400])
    ok = False
else:
    s, p = call('GET', '/accounts', token=token)
    accounts = ((p or {}).get('data') or {}).get('accounts') or []
    print('accounts:', [(a.get('type'), a.get('last4') or a.get('number', '')[-4:]) for a in accounts])
    ok = s == 200 and len(accounts) > 0
print('PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
