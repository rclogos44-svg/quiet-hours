// Saved browser playtest: the real web build in a phone browser (touch, no mouse, a high
// pixel ratio). Taps and drags go in as real touch events; the game reports its state as
// window.qh. Prints only problems and a one-line summary.
// Serve a build (tools/pack_web.sh OUT; cd OUT; python3 -m http.server 8765), then:
//   node tests/web_phone.js [SHOT_DIR]
const { chromium, devices } = require('playwright');
const URL = process.env.URL || 'http://localhost:8765/index.html';
const SHOTS = process.argv[2] || '';
let passes = 0, fails = 0;
function check(ok, what) { if (ok) passes++; else { fails++; console.log('FAIL  ' + what); } }
const sleep = ms => new Promise(r => setTimeout(r, ms));

(async () => {
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const ctx = await b.newContext({ viewport: { width: 844, height: 390 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true,
    userAgent: devices['Pixel 7'].userAgent });
  const pg = await ctx.newPage();
  const cdp = await ctx.newCDPSession(pg);
  const errors = [];
  pg.on('pageerror', e => errors.push('page: ' + e.message));
  pg.on('console', m => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
  const shot = async n => { if (SHOTS) await pg.screenshot({ path: `${SHOTS}/phone_${n}.png` }); };
  const qh = () => pg.evaluate(() => window.qh || null);
  async function until(f, ms, what) {
    const t = Date.now();
    while (Date.now() - t < ms) { const s = await qh(); if (s && f(s)) return s; await sleep(250); }
    check(false, what + ' (timed out)');
    return await qh();
  }
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y], i) => ({ x, y, id: i + 1 })) });
  const center = r => [r[0] + r[2] / 2, r[1] + r[3] / 2];
  async function tap(name, hold = 120) {
    const s = await qh();
    const r = s && s.buttons[name];
    if (!r) { check(false, `tap ${name}: on screen`); return; }
    const [x, y] = center(r);
    await touch('touchStart', [[x, y]]); await sleep(hold); await touch('touchEnd', []); await sleep(400);
  }
  async function dragFrom(x, y, dx, dy, holdMs) {
    await touch('touchStart', [[x, y]]);
    for (let k = 1; k <= 8; k++) { await touch('touchMove', [[x + dx * k / 8, y + dy * k / 8]]); await sleep(30); }
    await sleep(holdMs);
    await touch('touchEnd', []);
    await sleep(300);
  }

  // the loading cover speaks for this game, with the phone's controls
  await pg.goto(URL);
  await sleep(500);
  check(await pg.evaluate(() => document.body.classList.contains('touch')), 'cover: the page knows it is a touch screen');
  const cover = await pg.evaluate(() => document.getElementById('cover').innerText);
  check(!/pistol|reload|ledger|takedown|punch/i.test(cover), 'cover: no words left over from the gun game');
  check(await pg.evaluate(() => getComputedStyle(document.querySelector('.keys.touch-only')).display !== 'none'
    && getComputedStyle(document.querySelector('.keys.keys-only')).display === 'none'), 'cover: the phone controls are listed, not the keys');
  await shot('a_cover');
  await pg.waitForSelector('button.ready', { timeout: 180000 });
  const play = await pg.$('#play');
  const bb = await play.boundingBox();
  await pg.touchscreen.tap(bb.x + bb.width / 2, bb.y + bb.height / 2);
  await pg.waitForSelector('#cover.gone', { timeout: 120000 });

  // the title, sized in page points on a sharp screen
  let s = await until(s => s.buttons && s.buttons.Baseplate, 120000, 'title: the Baseplate button shows');
  const cw = await pg.evaluate(() => [document.getElementById('canvas').width, window.devicePixelRatio]);
  check(cw[0] === Math.round(844 * cw[1]), `title: the canvas draws every device pixel (${cw})`);
  check(s && Math.abs(s.screen[0] - 844) < 2 && Math.abs(s.screen[1] - 390) < 2, `title: buttons and text are laid out in page points (${s && s.screen})`);
  check(s && s.mouse_from_touch, 'title: menu buttons take taps');
  await shot('b_title');
  await tap('Baseplate');
  s = await until(s => s.playing && s.touch, 20000, 'play: a tap on Baseplate starts it with the phone controls');
  check(s && !s.mouse_from_touch, 'play: a touch is not also a mouse click');
  check(s && s.scale3d < 1.0, `play: the 3D draws a little under the screen's full pixel count (${s && s.scale3d})`);
  await sleep(1500);
  await shot('c_play');

  // a tap on open ground does nothing
  await touch('touchStart', [[844 * 0.6, 390 * 0.45]]); await sleep(100); await touch('touchEnd', []); await sleep(700);
  s = await qh();
  check(s.act === '' && !s.drawn, `ground: a tap on open ground doesn't cut (${s.act}, drawn ${s.drawn})`);

  // the stick moves, a drag looks
  const st = center(s.buttons.stick), r = s.buttons.stick[2] / 2;
  const p0 = s.pos;
  await dragFrom(st[0], st[1], 0, -r, 1200);
  s = await qh();
  const moved = Math.hypot(s.pos[0] - p0[0], s.pos[1] - p0[1]);
  check(moved > 1.5, `stick: pushing it moves the ronin (${moved.toFixed(2)} m)`);
  const y0 = s.yaw;
  await dragFrom(844 * 0.62, 390 * 0.45, -130, 0, 100);
  s = await qh();
  check(s.yaw - y0 > 0.4, `look: dragging left turns the camera (${(s.yaw - y0).toFixed(2)})`);

  // the buttons
  await tap('cut');
  s = await until(s => s.act === 'cut' || s.drawn, 3000, 'cut: Cut cuts');
  await sleep(1500);
  await tap('spawn');
  await tap('sp_swordsman');
  s = await until(s => s.guards === 1, 3000, 'spawn: Swordsman spawns one');
  await sleep(1200);
  await shot('d_fight');
  await tap('sp_clear');
  s = await until(s => s.guards === 0, 3000, 'spawn: Clear clears');
  await tap('pause');
  s = await until(s => s.paused && s.buttons.Resume, 3000, 'pause: the pause button pauses with a menu');
  check(s && s.mouse_from_touch, 'pause: menu buttons take taps');
  await shot('e_pause');
  await tap('Resume');
  s = await until(s => !s.paused && s.touch && !s.mouse_from_touch, 3000, 'pause: Resume goes back to the phone controls');

  // held upright the game follows, and asks to be turned sideways
  await pg.setViewportSize({ width: 390, height: 844 });
  s = await until(s => s.screen[1] > s.screen[0], 5000, 'portrait: the game follows the phone turning upright');
  await sleep(800);
  await shot('f_portrait');
  await pg.setViewportSize({ width: 844, height: 390 });

  check(errors.length === 0, 'no errors on the page: ' + errors.slice(0, 5).join(' | '));

  // a computer (no touch screen) still gets the keyboard and mouse game, untouched
  const dctx = await b.newContext({ viewport: { width: 1280, height: 720 } });
  const dp = await dctx.newPage();
  const derr = [];
  dp.on('pageerror', e => derr.push('page: ' + e.message));
  dp.on('console', m => { if (m.type() === 'error') derr.push('console: ' + m.text()); });
  await dp.goto(URL);
  check(!(await dp.evaluate(() => document.body.classList.contains('touch'))), 'computer: no touch screen');
  check(await dp.evaluate(() => getComputedStyle(document.querySelector('.keys.keys-only')).display !== 'none'), 'computer: the keys are listed');
  await dp.waitForSelector('button.ready', { timeout: 180000 });
  await dp.click('#play');
  await dp.waitForSelector('#cover.gone', { timeout: 120000 });
  const dq = () => dp.evaluate(() => window.qh || null);
  let d = null;
  for (let t = 0; t < 480 && !(d && d.buttons && d.buttons.Baseplate); t++) { await sleep(250); d = await dq(); }
  check(d && d.buttons && d.buttons.Baseplate, 'computer: the title shows');
  if (d && d.buttons.Baseplate) {
    const [x, y] = center(d.buttons.Baseplate);
    await dp.mouse.click(x, y);
    for (let t = 0; t < 80 && !(d && d.playing); t++) { await sleep(250); d = await dq(); }
    check(d.playing && !d.touch && d.scale3d === 1, `computer: plays with no phone controls (touch ${d.touch}, 3D ${d.scale3d})`);
    await dp.keyboard.press('1');
    await sleep(800);
    d = await dq();
    check(d.guards === 1, `computer: key 1 spawns a swordsman (${d.guards})`);
    if (SHOTS) await dp.screenshot({ path: `${SHOTS}/computer.png` });
  }
  check(derr.length === 0, 'computer: no errors on the page: ' + derr.slice(0, 5).join(' | '));
  console.log(`web_phone: ${passes} passed, ${fails} failed`);
  await b.close();
  process.exit(fails ? 1 : 0);
})();
