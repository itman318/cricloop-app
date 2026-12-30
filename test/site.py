# Stands in for the CricLoop site while the app is tried on an emulator.
import os, re
from http.server import BaseHTTPRequestHandler, HTTPServer
D = os.path.join(os.path.dirname(__file__), 'data')
N = {'json/home': 'home', 'json/series': 'series', 'json/series/2': 'series-2', 'json/news': 'news', 'json/news/1': 'story', 'json/team/1': 'team', 'json/player/1': 'player', 'json/page/about': 'page'}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        open('site.log', 'a').write(self.path + ' | ' + self.headers.get('User-Agent', '') + '\n')
        p, _, q = self.path.strip('/').partition('?')
        n = N.get(p) or ('matches-' + re.search(r'show=(\w+)', q)[1] if p == 'json/matches' else 'live' if p.startswith('data/') else None)
        if n: t, b = 'application/json', open(f'{D}/{n}.json', 'rb').read()
        else: t, b = 'text/html', b'<!doctype html><meta name="viewport" content="width=device-width"><title>Score a match | CricLoop</title><h1>Scoring page</h1><p><a href="/m/abcdef">Open the match</a></p>'
        self.send_response(200); self.send_header('Content-Type', t); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
HTTPServer(('0.0.0.0', 8088), H).serve_forever()
