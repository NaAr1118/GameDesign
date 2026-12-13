// 웹 빌드를 로컬 서버로 띄워 Chromium 에서 실행하고, 콘솔 오류 확인 + 스크린샷/상태 검사/연출 프레임을 남긴다.
// 실행:
//   node tools/verify_web.js <out_dir> [steps.json]
// steps 가 없으면 로드 후 화면 하나만 찍는다 (out_dir/initial.png).
//
// steps.json: 순서대로 실행할 입력 시나리오. 한 단계에 여러 키를 함께 쓸 수 있다.
//   위치 지정 (click / rclick / move 의 값):
//     [x, y]                 1280x720 기준 화면 픽셀
//     {"tile": [열, 행]}      타일 중심 (offset 좌표, 게임에 물어봄 — 카메라 확대 중에도 정확)
//     {"unit": "돌격수"}        캐릭터 위치
//     {"button": "이동"}      보이는 버튼 (글자가 같은 버튼 우선, 없으면 글자를 포함하는 버튼)
//   입력:  {"click": 위치} {"rclick": 위치} {"move": 위치} {"drag": [x1,y1,x2,y2]} {"key": "Escape"}
//   대기:  {"wait": ms} (기본 600)   {"waitIdle": true} 명령 실행·배너가 끝나 입력 가능(IDLE)하거나 게임 종료(GAME_OVER)까지
//   준비:  {"arrange": {"유적 파수기": [0, 0], "바위 갑각수": null}}  캐릭터 배치 변경(null = 맵에서 뺌). 대기 상태에서만, 단계 맨 앞에 실행
//   기록:  {"shot": "이름"} 스크린샷   {"state": "이름"} 게임 상태(JSON)를 출력
//   검사:  {"expect": {"돌격수": [3, 3], "유적 파수기": null, "turn": 2, "outcome": "VICTORY"}}
//          캐릭터 위치(null = 제거됨)·turn·phase·state·orders·outcome(NONE/VICTORY/DEFEAT/DRAW)·hp({이름: HP} 전체)
//          ·structures([[열, 행, 체력]] (행, 열) 순)·hazard(암초 융기 사건). 다르면 실패
//   연출:  {"clip": "이름", "ms": 2000, "fps": 10, "crop": [x, y, w, h]}
//          이 단계의 입력 직전부터 ms 동안을 녹화해 out_dir/<이름>.png 한 장(프레임 격자, 시간 표시)으로 저장.
//          스크린샷 한 장이 수백 ms 걸려 짧은 애니메이션은 shot 으로 놓치므로 clip 을 쓴다. (wait 기본값 = ms)
//          clip 이 하나라도 있으면 자동으로 녹화한다 (ffmpeg 필요). VERIFY_VIDEO=1 이면 clip 없이도 녹화만 남김.
// 주소 검색 문자열: VERIFY_QUERY='?seed=1' 이면 난수 고정 (피해 분배·충돌 비켜나기 재현)
// 예: [{"click":{"unit":"척탄수"}}, {"click":{"button":"이동"}}, {"click":{"tile":[1,5]}},
//      {"click":{"button":"명령 실행"}, "clip":"t1", "ms":2500}, {"waitIdle":true}, {"expect":{"사수":[1,4]}}]
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const http = require('http');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..', 'build', 'web');
const outDir = process.argv[2] || '.';
// 객체 키 순서와 무관한 비교용 문자열
const stable = v => JSON.stringify(v, (k, x) => (x && typeof x === 'object' && !Array.isArray(x))
  ? Object.fromEntries(Object.keys(x).sort().map(key => [key, x[key]])) : x);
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

const READY_TIMEOUT = 30000;
const IDLE_TIMEOUT = 30000;

(async () => {
  fs.mkdirSync(outDir, { recursive: true });
  await new Promise(r => server.listen(8765, r));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const record = process.env.VERIFY_VIDEO || steps.some(s => s.clip);
  const video = record ? { dir: path.join(outDir, 'video'), size: { width: 1280, height: 720 } } : undefined;
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, recordVideo: video });
  const t0 = Date.now();  // 녹화 시작 기준 (clip 시간 계산용)
  const errors = [];
  const clips = [];
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  page.on('pageerror', e => errors.push(String(e)));
  await page.goto('http://localhost:8765/' + (process.env.VERIFY_QUERY || ''));  // 예: VERIFY_QUERY='?seed=1'
  const tLoad = Date.now();
  try {
    await page.waitForFunction(() => window.godotReady === true, null, { timeout: READY_TIMEOUT });
  } catch (e) {
    errors.push('게임이 준비되지 않음 (window.godotReady 없음, ' + READY_TIMEOUT / 1000 + '초)');
  }
  console.log(`ready in ${Date.now() - tLoad}ms`);

  const query = async (kind, arg) => page.evaluate(([k, a]) => {
    if (!window.godotQuery) return null;
    window.godotResult = 'null';
    window.godotQuery(k, JSON.stringify(a ?? null));
    return JSON.parse(window.godotResult);
  }, [kind, arg]);
  const where = async target => {
    if (Array.isArray(target)) return target;
    const [kind] = Object.keys(target);
    const p = await query(kind, target[kind]);
    if (!p) throw new Error('위치를 찾지 못함: ' + JSON.stringify(target));
    return p;
  };
  const shots = [];
  const shot = async name => { const f = path.join(outDir, name + '.png'); await page.screenshot({ path: f }); shots.push(f); };
  if (!steps.length) await shot('initial');

  for (const [i, s] of steps.entries()) {
    try {
      if (s.arrange && !(await query('arrange', s.arrange))) throw new Error('arrange 실패');
      if (s.clip) clips.push({ name: s.clip, start: Date.now() - t0, ms: s.ms ?? 2000, fps: s.fps ?? 10, crop: s.crop });
      if (s.move) { const [x, y] = await where(s.move); await page.mouse.move(x, y, { steps: 4 }); }
      if (s.click) { const [x, y] = await where(s.click); await page.mouse.move(x, y, { steps: 4 }); await page.mouse.click(x, y); }
      if (s.drag) { const [x1, y1, x2, y2] = s.drag; await page.mouse.move(x1, y1, { steps: 4 }); await page.mouse.down();
        await page.mouse.move(x2, y2, { steps: 12 }); await page.mouse.up(); }
      if (s.rclick) { const [x, y] = await where(s.rclick); await page.mouse.click(x, y, { button: 'right' }); }
      if (s.key) await page.keyboard.press(s.key);
      if (s.waitIdle) {
        await page.waitForTimeout(100);
        const until = Date.now() + IDLE_TIMEOUT;
        while (!['IDLE', 'GAME_OVER'].includes((await query('state'))?.state)) {
          if (Date.now() > until) throw new Error('입력 가능 상태(IDLE)로 돌아오지 않음');
          await page.waitForTimeout(100);
        }
      } else {
        await page.waitForTimeout(s.wait ?? (s.clip ? (s.ms ?? 2000) : 600));
      }
      if (s.shot) await shot(s.shot);
      if (s.state) console.log(`state ${s.state}: ${JSON.stringify(await query('state'))}`);
      if (s.expect) {
        const st = await query('state');
        for (const [k, v] of Object.entries(s.expect)) {
          const got = ['turn', 'phase', 'state', 'orders', 'outcome', 'hp', 'structures', 'hazard'].includes(k) ? st?.[k] : (st?.units?.[k] ?? null);
          if (stable(got) !== stable(v))
            errors.push(`단계 ${i + 1} expect ${k}: ${JSON.stringify(got)} != ${JSON.stringify(v)}`);
        }
      }
    } catch (e) {
      errors.push(`단계 ${i + 1} ${JSON.stringify(s)}: ${e.message}`);
      break;
    }
  }
  await page.close();
  if (video) {
    const webm = await page.video().path();
    console.log('video: ' + webm);
    for (const c of clips) {
      const n = Math.max(1, Math.round(c.ms / 1000 * c.fps));
      const cols = Math.min(n, 6);
      const rows = Math.ceil(n / cols);
      const crop = c.crop ? `crop=${c.crop[2]}:${c.crop[3]}:${c.crop[0]}:${c.crop[1]},` : '';  // ffmpeg 순서 w:h:x:y
      const scale = c.crop ? '' : 'scale=480:-1,';
      const out = path.join(outDir, c.name + '.png');
      try {
        execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-ss', String(c.start / 1000), '-t', String(c.ms / 1000), '-i', webm,
          '-vf', `fps=${c.fps},${crop}${scale}drawtext=text='%{pts\\:hms}':x=4:y=4:fontsize=16:fontcolor=yellow,tile=${cols}x${rows}`,
          '-frames:v', '1', out]);
        shots.push(out);
      } catch (e) {
        errors.push(`clip ${c.name}: ffmpeg 실패 (${e.message})`);
      }
    }
  }
  await browser.close(); server.close();
  console.log('screenshots:\n  ' + shots.join('\n  '));
  if (errors.length) { console.log('ERRORS:\n' + errors.join('\n')); process.exit(1); }
  console.log('no console errors');
})();
