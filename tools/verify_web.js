// 웹 빌드를 로컬 서버로 띄워 Chromium 에서 실행하고, 콘솔 오류 확인 + 스크린샷을 남긴다.
// 실행:
//   node tools/verify_web.js <out_dir> [steps.json]
// steps.json: 순서대로 실행할 입력 시나리오 (좌표는 1280x720 기준 화면 픽셀)
//   [{"move":[x,y]}, {"click":[x,y]}, {"rclick":[x,y]}, {"drag":[x1,y1,x2,y2]}, {"key":"Escape"}, {"wait":500}, {"shot":"name"}]
// steps 가 없으면 로드 후 화면 하나만 찍는다 (out_dir/initial.png).
// 빠른 연출 확인: 환경변수 VERIFY_VIDEO=1 이면 out_dir/video/ 에 전체 화면 녹화(webm)를 남긴다.
//   (스크린샷 한 장이 수백 ms 걸려 짧은 애니메이션은 놓치므로, 영상에서 프레임을 뽑아 확인:
//    ffmpeg -i <webm> -vf fps=10 out_dir/frames/%03d.png)
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..', 'build', 'web');
const outDir = process.argv[2] || '.';
const steps = process.argv[3] ? JSON.parse(fs.readFileSync(process.argv[3], 'utf8')) : [];
const types = { '.html': 'text/html', '.js': 'application/javascript', '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream', '.png': 'image/png', '.svg': 'image/svg+xml', '.txt': 'text/plain' };
const server = http.createServer((req, res) => {
  const rel = decodeURIComponent(req.url.split('?')[0]);
  const p = path.join(root, rel === '/' ? 'index.html' : rel);
  if (!p.startsWith(root) || !fs.existsSync(p)) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'Content-Type': types[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
});

(async () => {
  fs.mkdirSync(outDir, { recursive: true });
  await new Promise(r => server.listen(8765, r));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const video = process.env.VERIFY_VIDEO ? { dir: path.join(outDir, 'video'), size: { width: 1280, height: 720 } } : undefined;
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, recordVideo: video });
  const errors = [];
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  page.on('pageerror', e => errors.push(String(e)));
  await page.goto('http://localhost:8765/');
  await page.waitForTimeout(6000);
  const shots = [];
  const shot = async name => { const f = path.join(outDir, name + '.png'); await page.screenshot({ path: f }); shots.push(f); };
  if (!steps.length) await shot('initial');
  for (const s of steps) {
    if (s.move) await page.mouse.move(s.move[0], s.move[1], { steps: 4 });
    if (s.click) { await page.mouse.move(s.click[0], s.click[1], { steps: 4 }); await page.mouse.click(s.click[0], s.click[1]); }
    if (s.drag) { const [x1, y1, x2, y2] = s.drag; await page.mouse.move(x1, y1, { steps: 4 }); await page.mouse.down();
      await page.mouse.move(x2, y2, { steps: 12 }); await page.mouse.up(); }
    if (s.rclick) await page.mouse.click(s.rclick[0], s.rclick[1], { button: 'right' });
    if (s.key) await page.keyboard.press(s.key);
    await page.waitForTimeout(s.wait ?? 600);
    if (s.shot) await shot(s.shot);
  }
  await page.close();
  if (video) console.log('video: ' + await page.video().path());
  await browser.close(); server.close();
  console.log('screenshots:\n  ' + shots.join('\n  '));
  if (errors.length) { console.log('ERRORS:\n' + errors.join('\n')); process.exit(1); }
  console.log('no console errors');
})();
