import json, urllib.request
B = 'https://cricloop.hushavia.com/'
q = lambda p: json.load(urllib.request.urlopen(urllib.request.Request(B + p, headers={'User-Agent': 'CricLoop test'}), timeout=15))
import time; print(time.strftime('%H:%M:%S', time.gmtime()))
h = q('json/home')
for k in ('matches', 'next'):
    for m in h.get(k, []): print(k, m.get('code'), m.get('st'), m.get('start'), [(t.get('s'), t.get('sc') or t.get('score')) for t in m.get('t', [])], m.get('note'))
