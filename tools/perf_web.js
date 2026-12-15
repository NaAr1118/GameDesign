// 웹 빌드 프레임 시간 측정. 브라우저의 requestAnimationFrame 간격을 구간별로 기록한다.
// 실행: node tools/perf_web.js [?perf 같은 주소 뒤 문자열] [--save]
//   기존 구간은 ?env=off&eel=off 로, 장어 헤엄은 ?seed=1&env=off&crab=off (I-017) 로, 게걸음은 ?seed=1&env=off&eel=off&crab=8,6,3 (I-017 2부) 로, 마지막 두 구간(위험 구역 대기·암초 융기)은 ?seed=1&reefrise=3,3,3 로 다시 로드해 측정 (I-014).
//   tools/perf_baseline.json(기준값)이 있으면 구간별로 기준 대비 평균·최대·그리기 호출을 함께 보여 준다.
//   --save: 이번 결과를 새 기준값으로 저장 (성능에 영향 있는 작업을 커밋할 때 함께 저장 → 다음 세션은 1번만 측정).
// 주의: 헤드리스 Chromium 은 소프트웨어 렌더링(SwiftShader)이라 절대값은 실제 PC 보다 느리다.
//       같은 환경에서 '수정 전후 비교'와 '튀는 프레임(hitch)' 확인 용도.
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..', 'build', 'web');
const types = { '.html': 'text/html', '.js': 'application/javascript', '.wasm': 'application/wasm' };
const args = process.argv.slice(2);
const save = args.includes('--save');
const query = args.find(a => !a.startsWith('--')) || '';
const baselineFile = path.join(__dirname, 'perf_baseline.json');
const baseline = fs.existsSync(baselineFile) ? JSON.parse(fs.readFileSync(baselineFile, 'utf8')) : null;
const server = http.createServer((req, res) => {
  const rel = decodeURIComponent(req.url.split('?')[0]);
  const p = path.join(root, rel === '/' ? 'index.html' : rel);
  if (!p.startsWith(root) || !fs.existsSync(p)) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'Content-Type': types[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
});

// 게임에 위치를 물어 클릭 (verify_web.js 와 같은 질의 창구). 대상: {unit}, {tile}, {button} 또는 [x, y]
const ask = (p, kind, arg) => p.evaluate(([k, a]) => {
  if (!window.godotQuery) return null;
  window.godotResult = 'null';
  window.godotQuery(k, JSON.stringify(a ?? null));
  return JSON.parse(window.godotResult);
}, [kind, arg]);
const click = async (p, target) => {
  const [kind] = Object.keys(target);
  const xy = await ask(p, kind, target[kind]);
  if (!xy) throw new Error('위치를 찾지 못함: ' + JSON.stringify(target));
  await p.mouse.click(xy[0], xy[1]);
};
// offset (열, 행) 헥사 거리
const hexDist = (a, b) => {
  const ax = a[0] - (a[1] - (a[1] & 1)) / 2, bx = b[0] - (b[1] - (b[1] & 1)) / 2;
  const dq = ax - bx, dr = a[1] - b[1];
  return (Math.abs(dq) + Math.abs(dr) + Math.abs(dq + dr)) / 2;
};
// I-004: 척탄수 소이탄(1~2) 로 다른 캐릭터가 있는 칸을 노림 (없으면 척탄수 옆 빈 칸 → 빗나감)
const pickFireballTarget = async p => {
  const st = await ask(p, 'state');
  const me = st.units['척탄수'];
  const other = Object.entries(st.units).find(([n, t]) => n !== '척탄수' && hexDist(me, t) >= 1 && hexDist(me, t) <= 2);
  return other ? other[1] : [me[0] + 1, me[1]];
};

// 구간: [이름, 동작(page) ] — 각 구간 동안의 프레임 간격 통계
const PHASES = [
  ['대기', async p => p.waitForTimeout(3000)],
  ['마우스 이동(호버)', async p => { for (let i = 0; i < 60; i++) { await p.mouse.move(260 + (i * 13) % 760, 140 + (i * 37) % 460); await p.waitForTimeout(50); } }],
  ['선택(확대+패널)', async p => { await click(p, { unit: '돌격수' }); await p.waitForTimeout(1500); }],
  ['선택 유지(링 깜빡임)', async p => p.waitForTimeout(3000)],
  ['도약 버튼(축소+하이라이트)', async p => { await click(p, { button: '도약' }); await p.waitForTimeout(1500); }],
  ['대상 지정 유지(하이라이트 맥동)', async p => { await p.mouse.move(700, 500); await p.waitForTimeout(3000); }],
  ['명령 접수(화살표)', async p => { await click(p, { tile: [3, 3] }); await p.waitForTimeout(1500); }],
  ['두 번째 선택(같은 캐릭터)', async p => { await click(p, { unit: '돌격수' }); await p.waitForTimeout(1500); }],
  ['선택 해제(ESC)', async p => { await p.keyboard.press('Escape'); await p.waitForTimeout(1500); }],
  ['다른 캐릭터 선택(사수)', async p => { await click(p, { unit: '사수' }); await p.waitForTimeout(1500); }],
  ['명령 실행 + 페이즈 진행(다이얼)', async p => { await p.keyboard.press('Escape'); await p.waitForTimeout(500); await click(p, { button: '명령 실행' }); await p.waitForTimeout(2000); }],
  // I-001: 척탄수 → 사수 칸 이동 명령 (`!` 마커) 후 실행 → 겹침·번쩍임·'충돌!'·밀림 연출
  ['충돌 명령(! 마커)', async p => { await click(p, { unit: '척탄수' }); await p.waitForTimeout(700); await click(p, { button: '이동' });
    await p.waitForTimeout(700); await click(p, { unit: '사수' }); await p.waitForTimeout(1000); }],
  ['충돌 실행(연출+다이얼)', async p => { await click(p, { button: '명령 실행' }); await p.waitForTimeout(3000); }],
  // I-004: 소이탄 대상 지정(빨간 하이라이트) → 명령(빨간 선) → 실행(피해 숫자·HP 바)
  ['공격 대상 지정(빨간 하이라이트)', async p => { await click(p, { unit: '척탄수' }); await p.waitForTimeout(700);
    await click(p, { button: '소이탄' }); await p.waitForTimeout(1500); }],
  ['공격 명령(빨간 선)', async p => { await click(p, { tile: await pickFireballTarget(p) }); await p.waitForTimeout(1000); }],
  ['공격 실행(충전 1/3)', async p => { await click(p, { button: '명령 실행' }); await p.waitForTimeout(2500); }],
  // I-010: 소이탄은 3페이즈 충전 → 2번 더 실행하면 피해 숫자. 이어서 페이즈 9 → 다음 턴 (배너 + 태엽 감기)
  ['충전 진행 → 피해 숫자', async p => { for (let i = 0; i < 2; i++) { await click(p, { button: '명령 실행' }); await p.waitForTimeout(1800); } }],
  ['페이즈 진행(다이얼 ×2)', async p => { for (let i = 0; i < 2; i++) { await click(p, { button: '명령 실행' }); await p.waitForTimeout(1500); } }],
  ['턴 변경(배너+태엽 감기)', async p => { await click(p, { button: '명령 실행' }); await p.waitForTimeout(1500);
    await click(p, { button: '명령 실행' }); await p.waitForTimeout(2500); }],
  // I-011: 관측수 광역 탐지 (범위 초록 번쩍임) → 실행 (번쩍임 + `탐지` 글자 + 눈 아이콘)
  ['광역 탐지 명령(범위 번쩍임)', async p => { await click(p, { unit: '관측수' }); await p.waitForTimeout(700);
    await click(p, { button: '광역 탐지' }); await p.waitForTimeout(1200); }],
  ['탐지 실행(번쩍임+글자)', async p => { await click(p, { button: '명령 실행' }); await p.waitForTimeout(2000); }],
];

(async () => {
  await new Promise(r => server.listen(8766, r));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  await page.addInitScript(() => {
    window.__frames = [];
    let last = performance.now();
    const tick = t => { window.__frames.push(t - last); last = t; requestAnimationFrame(tick); };
    requestAnimationFrame(tick);
  });
  // 기존 구간은 환경 특성(무작위 암초 융기)을 끄고 측정 — 기준값과 비교 가능하게 (I-014)
  const load = async q => {
    await page.goto('http://localhost:8766/' + q);
    await page.waitForFunction(() => window.godotReady === true, null, { timeout: 30000 }).catch(() => {});
    await page.waitForTimeout(1500);  // 시작 직후 안정화
  };
  // 거대 생명체(I-017)도 빼서 기준값과 비교, 처리 순서(I-019)는 고정해 측정 안정화
  const fixed = '&seed=1&env=off&eel=off&crab=off&order=' + encodeURIComponent('돌격수,사수,척탄수,관측수');
  await load(query ? query + fixed : '?' + fixed.slice(1));
  const rows = [];
  const measure = async (name, act) => {
    await page.evaluate(() => { window.__frames = []; });
    await act(page);
    const f = await page.evaluate(() => window.__frames.slice(1));
    const g = await page.evaluate(() => window.godotPerf || {});
    f.sort((a, b) => a - b);
    const avg = f.reduce((a, b) => a + b, 0) / f.length;
    rows.push({ 구간: name, 프레임수: f.length, 평균ms: avg.toFixed(1), p95ms: f[Math.floor(f.length * 0.95)].toFixed(1),
      최대ms: f[f.length - 1].toFixed(1), '50ms초과': f.filter(x => x > 50).length,
      '스크립트ms': (g.proc ?? 0).toFixed(2), '그리기호출': g.draws, '도형': g.prims });
  };
  for (const [name, act] of PHASES) await measure(name, act);
  // I-014: 고정 사건(3,3 잠복 3)으로 다시 로드 → 시작 환경 배너 → 3페이즈 진행 → 4번째 페이즈의 융기 연출
  await load('?seed=1&crab=off&reefrise=3,3,3' + (query ? '&' + query.replace(/^\?/, '') : ''));
  await measure('위험 구역 대기', async p => p.waitForTimeout(2000));
  for (let i = 0; i < 3; i++) { await click(page, { button: '명령 실행' }); await page.waitForTimeout(1800); }
  await measure('암초 융기', async p => { await click(p, { button: '명령 실행' }); await p.waitForTimeout(2500); });
  // I-017: 기본 맵(심해 장어 포함)으로 다시 로드 → 명령 실행 1회 동안 장어가 헤엄침
  await load('?seed=1&env=off&crab=off' + (query ? '&' + query.replace(/^\?/, '') : ''));
  await measure('장어 헤엄', async p => { await click(p, { button: '명령 실행' }); await p.waitForTimeout(2000); });
  // I-017 2부: 거대 게 (아군과 멀리 → 게걸음 계획) — 충전 2페이즈를 넘기고 3번째 페이즈의 착지만 측정
  await load('?seed=1&env=off&eel=off&crab=8,6,3' + (query ? '&' + query.replace(/^\?/, '') : ''));
  for (let k = 0; k < 2; k++) { await click(page, { button: '명령 실행' }); await page.waitForTimeout(2500); }
  await measure('게걸음', async p => { await click(p, { button: '명령 실행' }); await p.waitForTimeout(2500); });
  if (baseline) {
    console.log(`기준값: ${baseline.build} (${baseline.date}) — 괄호 안이 기준`);
    const base = Object.fromEntries(baseline.rows.map(r => [r.구간, r]));
    console.table(rows.map(r => {
      const b = base[r.구간];
      if (!b) return { 구간: r.구간 + ' (새 구간)', 평균ms: r.평균ms, 최대ms: r.최대ms, '50ms초과': r['50ms초과'], 그리기호출: r.그리기호출 };
      return { 구간: r.구간, 평균ms: `${r.평균ms} (${b.평균ms})`, 최대ms: `${r.최대ms} (${b.최대ms})`,
        '50ms초과': `${r['50ms초과']} (${b['50ms초과']})`, 그리기호출: `${r.그리기호출} (${b.그리기호출})` };
    }));
  } else {
    console.table(rows);
  }
  if (save) {
    const info = fs.existsSync(path.join(root, 'build_info.txt')) ? fs.readFileSync(path.join(root, 'build_info.txt'), 'utf8').trim() : '';
    fs.writeFileSync(baselineFile, JSON.stringify({ build: info.split(' · ')[0], date: new Date().toISOString().slice(0, 10), rows }, null, 1) + '\n');
    console.log('기준값 저장: ' + baselineFile);
  }
  await browser.close(); server.close();
})();
