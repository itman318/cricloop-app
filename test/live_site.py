# Pictures of the real website, as a phone and as a computer. Look 2.
import os, re
from playwright.sync_api import sync_playwright
B = 'https://cricloop.hushavia.com'; os.makedirs('web', exist_ok=True); log = open('web/result.txt', 'w')
with sync_playwright() as p:
    b = p.chromium.launch()
    for name, kw in {'m': dict(viewport={'width': 390, 'height': 844}, device_scale_factor=2, is_mobile=True, has_touch=True), 'd': dict(viewport={'width': 1366, 'height': 860}), 'k': dict(viewport={'width': 390, 'height': 844}, device_scale_factor=2, is_mobile=True, color_scheme='dark')}.items():
        c = b.new_context(**kw); g = c.new_page(); g.on('console', lambda m: m.type == 'error' and log.write(f'{name} console {m.text}\n')); g.on('pageerror', lambda e: log.write(f'{name} error {e}\n'))
        def go(path, pic, full=False):
            r = g.goto(B + path, wait_until='networkidle'); g.wait_for_timeout(500); g.screenshot(path=f'web/{name}-{pic}.png', full_page=full)
            w = g.evaluate('[document.documentElement.scrollWidth, innerWidth]'); log.write(f'{name} {path} {r.status} width {w}\n')
        go('/', '01-home'); go('/', '01-home-full', True)
        if name == 'k': continue
        go('/live?show=results', '02-results'); one = g.eval_on_selector_all('a[href*="/match/"]', 'x => x.map(a => a.getAttribute("href"))')
        go(one[0], '03-match', name == 'm'); go(one[0].split('?')[0] + '/scorecard', '04-scorecard', name == 'm')
        go('/series', '05-series'); s = [h for h in g.eval_on_selector_all('a[href*="/series/"]', 'x => x.map(a => a.getAttribute("href"))') if 'big-bash' in h][0]
        go(s, '06-one-series'); go('/live?show=next', '07-next'); go('/search?q=perth', '08-search')
        t = g.eval_on_selector_all('a[href*="/team/"]', 'x => x.map(a => a.getAttribute("href"))'); go(t[0], '09-team')
        go('/live?show=next', '07-next'); u = g.eval_on_selector_all('a[href*="/match/"]', 'x => x.map(a => a.getAttribute("href"))'); go(u[0], '14-next-match', name == 'm'); go(one[0].split('?')[0] + '/squads', '15-squads', name == 'm'); go(t[0], '09-team', name == 'm')
        q = g.eval_on_selector_all('a[href*="/player/"]', 'x => x.map(a => a.getAttribute("href"))'); q and go(q[0], '10-player'); go('/login', '11-login'); go('/score', '12-score'); go('/news', '13-news')
    b.close()
