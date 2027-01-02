const { chromium } = require('playwright-core');
(async () => {
  const b = await chromium.launch({ channel: 'chrome' }), B = 'https://cricloop.hushavia.com', p = await b.newPage({ viewport: { width: 412, height: 860 } }), bad = [], fs = require('fs'); fs.mkdirSync('pics');
  p.on('pageerror', e => bad.push(p.url() + ' ' + e.message)); p.on('response', r => { if (r.status() >= 400) bad.push(r.status() + ' ' + r.url()); });
  const go = async (n, u) => { await p.goto(u.startsWith('http') ? u : B + u); await p.waitForTimeout(900); const o = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth); if (o > 0) bad.push('too wide by ' + o + ' ' + u); await p.screenshot({ path: `pics/${n}.png` }); };
  await go('home', '/'); const l = await p.$$eval('a[href*="/match/"]', a => a.map(x => x.href)); await go('match', l[0]); await go('comments', l[0].split('?')[0].replace(/\/$/, '') + '/comments');
  await go('results', '/live?show=results'); const r = await p.$$eval('a[href*="/match/"]', a => a.map(x => x.href)); await go('done', r[0]); await go('leaders', '/leaders'); await go('login', '/login'); await go('admin', '/admin');
  fs.writeFileSync('pics/bad.txt', bad.join('\n') || 'nothing wrong'); await b.close();
})().catch(e => { require('fs').writeFileSync('pics/bad.txt', 'stopped ' + e.stack); });
