# Follows a live match on the real website and writes down how the score moves.
import json, os, sys, time, urllib.request
B = 'https://cricloop.hushavia.com'; end = float(sys.argv[2]); start = float(sys.argv[1]); os.makedirs('watch', exist_ok=True); log = open('watch/log.txt', 'w', buffering=1)
get = lambda p: json.load(urllib.request.urlopen(urllib.request.Request(B + p, headers={'Accept': 'application/json', 'User-Agent': 'CricLoopApp/1 watch'}), timeout=20))
while time.time() < start: time.sleep(5)
last = ''; n = 0; seen = set()
while time.time() < end:
    try:
        h = get('/json/matches?show=live'); L = h.get('matches') or []
        if not L and last != 'none': last = 'none'; log.write(time.strftime('%H:%M:%S') + ' nothing is live\n')
        for x in L:
            m = get('/json/match/' + x['code'])['match']; i = m['inn'][-1] if m['inn'] else None
            line = json.dumps([m['st'], m['note'], m.get('toss'), i and [i['r'], i['w'], i['o'], 'bat+ex', sum(b['r'] for b in i['bat']) + i['ex'], 'balls', len(i['comm']), 'overs', len(i['ov'])], m.get('live'), (m.get('chance') or {}).get('p'), i and i['comm'][-1:], i and i['comm'][:1]], ensure_ascii=False)
            if line != last: last = line; n += 1; log.write(time.strftime('%H:%M:%S') + ' ' + line + '\n'); json.dump(m, open(f'watch/{n:03d}.json', 'w')) if n % 15 == 1 else None
    except Exception as e: log.write(time.strftime('%H:%M:%S') + f' {e!r}\n')
    time.sleep(12)
try: log.write('news ' + json.dumps([[x['title'], x['at']] for x in get('/json/news')['news']]) + '\n')
except Exception as e: log.write(f'{e!r}\n')
