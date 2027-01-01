# Stands in for the CricLoop site while the app is tried on an emulator.
import datetime, json, os, re, time
from http.server import BaseHTTPRequestHandler, HTTPServer
D = os.path.join(os.path.dirname(__file__), 'data')
N = {'json/home': 'home', 'json/series': 'series', 'json/series/2': 'series-2', 'json/news': 'news', 'json/news/1': 'story', 'json/team/1': 'team', 'json/player/1': 'player', 'json/page/about': 'page', 'json/config': 'config', 'json/leaders': 'leaders', 'json/rankings/men-t20i-team': 'rankings', 'api/pick': 'voted', 'api/seen': 'voted'}
import base64
PIC = base64.b64encode(open(os.path.join(os.path.dirname(__file__), '..', 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png'), 'rb').read())
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        open('site.log', 'a').write(self.path + ' | ' + self.headers.get('User-Agent', '') + '\n')
        p, _, q = self.path.strip('/').partition('?')
        n = N.get(p) or ('pick' if p.startswith('json/pick/') else 'versus' if p.startswith('json/versus/') else None) or ('matches-' + re.search(r'show=(\w+)', q)[1] if p == 'json/matches' else 'live' if p.startswith('data/') else None)
        if p == 'json/following': # a match that starts in 12 minutes: the reminder is due in 2
            m = json.load(open(f'{D}/next.json'))['match']; m['start'] = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(minutes=12)).strftime('%Y-%m-%dT%H:%M:%SZ')
            t, b = 'application/json', json.dumps({'ok': True, 'matches': [m]}).encode()
        elif p == 'json/home': # three live matches, so that the cards can be swiped
            h = json.load(open(f'{D}/home.json')); m = next(x for x in h['matches'] if x['st'] == 'live')
            h['matches'] = [m, dict(m, code='second', id=901, note='Need 41 from 30 balls'), dict(m, code='third', id=902, note='Need 42 from 30 balls')] + [x for x in h['matches'] if x['st'] != 'live']
            t, b = 'application/json', json.dumps(h, separators=(',', ':')).encode() # the app knows the site by its first letters
        elif p.startswith('data/') and os.path.exists('wicket'): # one ball later, and out
            j = json.load(open(f'{D}/live.json')); i = j['match']['inn'][-1]; i['balls'] += 1; i['w'] += 1
            i['comm'].append([16, 3, 'W', 'w', 'Toby Wells to Bilal Butt', 'Out.']); i['fow'].append({'s': '160/3', 'n': 'Bilal Butt', 'o': '16.3'})
            t, b = 'application/json', json.dumps(j, separators=(',', ':')).encode()
        elif n: t, b = 'application/json', open(f'{D}/{n}.json', 'rb').read()
        else: t, b = 'text/html', b'<!doctype html><meta name="viewport" content="width=device-width"><title>Score a match | CricLoop</title><h1>Scoring page</h1><p><a href="/m/abcdef">Open the match</a></p><p><button style="font-size:22px;padding:14px" onclick="AppShare.postMessage(JSON.stringify({text:\'Lions won\',url:\'https://x.test/m/abcdef\',image:\'' + PIC + b'\'}))">Send picture</button></p><p><input type="file" accept="image/*" aria-label="Choose logo" onchange="document.title=this.files[0].name;document.body.append(\' Chosen \'+this.files[0].size)" style="font-size:22px;padding:14px"></p>'
        if os.path.exists('grow') and t == 'application/json': # a run every ten seconds
            b = b.replace(b'160/2', b'%d/2' % (160 + int((time.time() - os.path.getmtime('grow')) // 10)))
        self.send_response(200); self.send_header('Content-Type', t); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_POST(self):
        self.rfile.read(int(self.headers.get('Content-Length', 0))); self.do_GET()
HTTPServer(('0.0.0.0', 8088), H).serve_forever()
