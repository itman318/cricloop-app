# Follows a live match of the real website and keeps what changes, to replay it in a test.
import json, os, re, time, urllib.request
B = 'https://cricloop.hushavia.com/'
def get(p):
    q = urllib.request.Request(B + p, headers={'User-Agent': 'CricLoop test', 'Cache-Control': 'no-cache'})
    return json.load(urllib.request.urlopen(q, timeout=15))
h = None
for p in ('data/home.app.json', 'json/home'):
    try: h = get(p); print('from', p); break
    except Exception as e: print(p, e)
def walk(x):
    if isinstance(x, dict):
        if x.get('st') in ('live', 'break') and x.get('code'): yield x['code']
        for v in x.values(): yield from walk(v)
    elif isinstance(x, list):
        for v in x: yield from walk(v)
codes = list(dict.fromkeys(walk(h)))
print(codes)
code = codes[0]
last, out, end = None, [], time.time() + 420
while time.time() < end:
    try: m = get(f'data/{code}.app.json')['match']
    except Exception as e: print(e); time.sleep(4); continue
    k = json.dumps(m, sort_keys=True)
    if k != last:
        last = k
        i = m['inn'][-1] if m.get('inn') else {}
        print(time.strftime('%H:%M:%S'), m.get('st'), len(m.get('inn', [])), i.get('r'), i.get('w'), i.get('o'), i.get('balls'), 'falls', len(i.get('fow', [])), 'balls', (i.get('comm') or [None])[-1], m.get('code'), m.get('id'), flush=True)
        out.append({'code': m.get('code'), 'id': m.get('id'), 'st': m.get('st'), 't': m.get('t'), 'inn': [{**x, 'comm': x.get('comm', [])[-14:]} for x in m.get('inn', [])]})
    time.sleep(4)
os.makedirs('out', exist_ok=True)
json.dump(out, open('out/real.json', 'w'))
