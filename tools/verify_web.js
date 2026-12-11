// 웹 빌드를 로컬 서버로 띄워 Chromium 에서 실행, 오류 확인 후 스크린샷을 남긴다.
// 실행: node tools/verify_web.js [screenshot.png]
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..', 'build', 'web');
const types = { '.html': 'text/html', '.js': 'application/javascript', '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream', '.png': 'image/png', '.svg': 'image/svg+xml', '.txt': 'text/plain' };
const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(req.url.split('?')[0]) === '/' ? 'index.html' : decodeURIComponent(req.url.split('?')[0]));
  if (!p.startsWith(root) || !fs.existsSync(p)) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'Content-Type': types[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
});

(async () => {
  await new Promise(r => server.listen(8765, r));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  page.on('pageerror', e => errors.push(String(e)));
  await page.goto('http://localhost:8765/');
  await page.waitForTimeout(6000);
  // 입력 확인용: 마우스를 화면 곳곳으로 움직인다 (HOVER_X,HOVER_Y 로 최종 위치 지정 가능)
  for (const [x, y] of [[300, 300], [900, 400]]) { await page.mouse.move(x, y, { steps: 5 }); await page.waitForTimeout(200); }
  await page.mouse.move(+(process.env.HOVER_X || 640), +(process.env.HOVER_Y || 360), { steps: 5 });
  await page.waitForTimeout(500);
  const shot = process.argv[2] || 'web_check.png';
  await page.screenshot({ path: shot });
  await browser.close(); server.close();
  console.log('screenshot:', shot);
  if (errors.length) { console.log('ERRORS:\n' + errors.join('\n')); process.exit(1); }
  console.log('no console errors');
})();
