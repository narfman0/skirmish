// The web build in real browsers, driven by Playwright (installed under the cache dir by
// tools/reach_web_check.sh). The page is opened with ?driver=1, so the game publishes what
// is on screen (game/ui/web_bridge.gd); every pick, order and placement is real browser
// input at those spots: mouse clicks and keys, or touch taps and a touch drag.
//   node tools/reach_web_check.cjs <base url> <out dir> <part> [engine] [game server]
// parts: desktop (mouse and keys, save, reload, continue), touch (a phone-sized page by
// touch), online (two browsers host and join on the game server and play a match).
// Prints CHECK PASS or CHECK FAIL lines and exits non-zero on any failure.
'use strict';
const path = require('path');
const fs = require('fs');
const pw = require(path.join(process.env.PW_DIR, 'node_modules', 'playwright'));

const [base, out, part, engineName = 'chromium', gameServer = '127.0.0.1:47051'] = process.argv.slice(2);
const fails = [];
const notes = [];
fs.mkdirSync(out, { recursive: true });

function fail(msg) { fails.push(msg); console.log('FAIL ' + msg); }
function note(msg) { notes.push(msg); console.log('  ' + msg); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function state(page) {
  const s = await page.evaluate(() => window.skirmishState || '{}');
  try { return JSON.parse(s); } catch (e) { return {}; }
}

async function waitFor(page, what, pred, ms = 120000) {
  const t0 = Date.now();
  while (Date.now() - t0 < ms) {
    const s = await state(page);
    if (pred(s)) return s;
    await sleep(200);
  }
  fail(`timed out waiting for ${what}`);
  return await state(page);
}

// Canvas pixels to page (CSS) pixels.
async function toPage(page, x, y) {
  const m = await page.evaluate(() => {
    const c = document.querySelector('canvas');
    const r = c.getBoundingClientRect();
    return { l: r.left, t: r.top, sx: r.width / c.width, sy: r.height / c.height };
  });
  return [m.l + x * m.sx, m.t + y * m.sy];
}

async function press(page, touch, x, y) {
  const [px, py] = await toPage(page, x, y);
  if (touch) await page.touchscreen.tap(px, py);
  else await page.mouse.click(px, py);
  await sleep(250);
}

async function button(page, touch, key, ms = 30000) {
  const s = await waitFor(page, `button ${key}`, (s) => s.buttons && s.buttons[key], ms);
  const b = s.buttons && s.buttons[key];
  if (!b) return false;
  await press(page, touch, b[0] + b[2] / 2, b[1] + b[3] / 2);
  return true;
}

// A picture of the page; a slow one (a big page on software GL) is noted, not failed.
async function shot(page, opts) {
  try { await page.screenshot({ ...opts, timeout: 120000 }); } catch (e) { note(`no picture ${path.basename(opts.path)}: ${String(e).split('\n')[0]}`); }
}

async function cmd(page, c) {
  await page.evaluate((c) => { window.skirmishCmds = window.skirmishCmds || []; window.skirmishCmds.push(c); }, c);
  await sleep(150);
}

async function open(browser, opts) {
  const ctx = await browser.newContext(opts);
  const page = await ctx.newPage();
  page.on('console', (m) => { if (/SCRIPT ERROR|ERROR:/.test(m.text())) fail(`console: ${m.text().slice(0, 300)}`); });
  page.on('pageerror', (e) => fail(`page error: ${e.message}`));
  return [ctx, page];
}

// Deployment by input: the unit's button, then the spot on the table.
async function deploy(page, touch, tag) {
  let steps = 0;
  for (let guard = 0; guard < 120; guard++) {
    const s = await waitFor(page, 'our placement or the battle', (s) => s.play && (s.play.ended || s.play.phase === 'battle' || (s.play.my_turn && s.play.deploying && s.play.suggest)), 180000);
    if (!s.play || s.play.ended || s.play.phase === 'battle') return steps;
    const c = s.play.suggest;
    if (c.type === 'deploy' && s.play.deploy_sel !== c.unit) {
      const u = s.play.units.find((u) => u.id === c.unit);
      if (!(await button(page, touch, 'text:' + u.name, 5000))) return steps;
    }
    if (c.type === 'deploy' || c.type === 'place_objective') {
      // Close in: the computer's spots can sit right on a limit (9" from an objective), where
      // a click a pixel off is refused.
      await cmd(page, { do: 'look', x: c.at[0], y: c.at[1], z: c.z || 0, dist: 12 });
      await cmd(page, { do: 'point', x: c.at[0], y: c.at[1], z: c.z || 0 });
      await sleep(400);
      const s2 = await state(page);
      await press(page, touch, s2.play.point_screen[0], s2.play.point_screen[1]);
    } else {
      const pre = { set_aside: 'text:Hold back', skip: null, choose_zone: 'text:Deploy on the other edge' }[c.type];
      const keys = Object.keys(s.buttons);
      const key = c.type === 'skip' ? keys.find((k) => /^text:(Skip|Finish|Keep)/.test(k)) : keys.find((k) => k.startsWith(pre));
      if (!key) { fail(`${tag}: no button for ${c.type}`); return steps; }
      await button(page, touch, key);
    }
    steps++;
    const after = await waitFor(page, 'the placement to be taken', (x) => x.play && (x.play.errors.length > s.play.errors.length || !x.play.my_turn || JSON.stringify(x.play.suggest) !== JSON.stringify(c)), 30000);
    if (after.play && after.play.errors.length > s.play.errors.length) fail(`${tag}: placement refused: ${after.play.errors.slice(-1)}`);
  }
  return steps;
}

async function ourTurn(page) {
  return waitFor(page, 'our turn', (s) => s.play && (s.play.ended || (s.play.my_turn && !s.play.deploying)), 300000);
}

async function desktop(browser) {
  const [ctx, page] = await open(browser, { viewport: { width: 1280, height: 720 } });
  await page.goto(base + '/index.html?driver=1');
  let s = await waitFor(page, 'the menu', (s) => s.screen === 'MenuScreen', 180000);
  note(`menu: canvas ${s.canvas}, window ${s.window}, touch ${s.touch}`);
  await button(page, false, 'Btn_setup');
  await waitFor(page, 'the setup screen', (s) => s.screen === 'SetupScreen');
  await button(page, false, 'StartBtn');
  s = await waitFor(page, 'the battle', (s) => s.screen === 'PlayScreen' && s.play);
  await cmd(page, { do: 'speed', i: 2 });
  const placed = await deploy(page, false, 'desktop');
  note(`deployed by mouse: ${placed} placements`);
  // Keys: Tab picks a fighter, 1 picks the bar's first order, Escape steps back.
  s = await ourTurn(page);
  await page.keyboard.press('Tab');
  s = await waitFor(page, 'Tab to pick a fighter', (s) => s.play.sel !== 0, 5000);
  const first = s.play.sel;
  const firstOrder = s.play.orders[0];
  await page.keyboard.press('1');
  s = await waitFor(page, `1 to pick ${firstOrder}`, (s) => s.play.mode === firstOrder, 5000);
  await page.keyboard.press('Escape');
  s = await waitFor(page, 'Escape to step back', (s) => s.play.mode === '', 5000);
  note(`keys: Tab picked fighter ${first}, 1 chose ${firstOrder}, Escape stepped back`);
  // The mouse: click one of our units, click the table in front of it, click Go.
  s = await ourTurn(page);
  if (!s.play.ended) {
    const me = s.play.units.find((u) => u.side === s.play.active && u.ready && !u.removed && (s.play.sel === 0 || u.id === s.play.sel));
    await cmd(page, { do: 'look', x: me.pos[0], y: me.pos[1], z: me.z, dist: 22 });
    await sleep(400);
    s = await state(page);
    const u = s.play.units.find((x) => x.id === me.id);
    if (s.play.sel !== me.id) await press(page, false, u.screen[0], u.screen[1]);
    s = await waitFor(page, 'a click to pick the fighter', (s) => s.play.sel === me.id, 5000);
    // A spot a few inches away (some may be blocked or under a panel: try round it).
    const fwd = s.play.active === 0 ? 3 : -3;
    for (const [dx, dy] of [[0, fwd], [3, 0], [-3, 0], [0, -fwd]]) {
      await cmd(page, { do: 'point', x: me.pos[0] + dx, y: me.pos[1] + dy, z: 0 });
      await sleep(300);
      s = await state(page);
      await press(page, false, s.play.point_screen[0], s.play.point_screen[1]);
      await sleep(1200);
      s = await state(page);
      if (s.play.dest) break;
      if (s.play.sel !== me.id) {
        const u2 = s.play.units.find((x) => x.id === me.id);
        await press(page, false, u2.screen[0], u2.screen[1]);
      }
    }
    s = await waitFor(page, 'a click on the table to set the destination', (s) => s.play.dest, 5000);
    note(`mouse: picked ${me.name}, destination set (${s.play.mode})`);
    const at = JSON.stringify(me.pos);
    await button(page, false, 'Btn_go');
    await waitFor(page, 'Go to give the order', (s) => { const x = s.play.units.find((v) => v.id === me.id); return JSON.stringify(x.pos) !== at || x.activated; }, 10000);
  }
  // L hides the log, F speeds the playback.
  s = await state(page);
  const logBefore = s.play.log_visible;
  await page.keyboard.press('l');
  s = await waitFor(page, 'L to toggle the log', (x) => x.play.log_visible !== logBefore, 5000);
  await page.keyboard.press('l');
  // Save, reload the page, continue.
  s = await ourTurn(page);
  await shot(page, { path: path.join(out, `${engineName}_desktop_battle.png`) });
  await button(page, false, 'Tool_save');
  s = await waitFor(page, 'the battle saved', (s) => s.saved, 10000);
  const before = JSON.stringify(s.play.units.map((u) => [u.id, u.pos, u.removed, u.activated]));
  const round = s.play.round;
  // The browser writes user:// to its storage (IndexedDB) after the file is closed, on its
  // own time: a reload straight after Save can come before it. Give it a few seconds.
  await sleep(5000);
  await page.reload();
  s = await waitFor(page, 'the menu after a reload', (s) => s.screen === 'MenuScreen', 180000);
  if (!s.buttons.Btn_resume) fail('after a reload the menu offers no saved battle');
  else {
    await button(page, false, 'Btn_resume');
    s = await waitFor(page, 'the saved battle', (s) => s.screen === 'PlayScreen' && s.play, 60000);
    const after = JSON.stringify(s.play.units.map((u) => [u.id, u.pos, u.removed, u.activated]));
    if (after !== before || s.play.round !== round) fail(`the battle after a reload differs (round ${s.play.round} vs ${round})`);
    else note(`saved, reloaded the page, continued: round ${round}, ${s.play.units.length} units where they were`);
    // And it plays on to the end.
    await cmd(page, { do: 'instant', on: true });
    await cmd(page, { do: 'auto', on: true });
    s = await waitFor(page, 'the continued battle to end', (s) => s.play && s.play.ended, 600000);
    if (s.play.errors.length) fail(`commands refused: ${s.play.errors}`);
    note(`continued battle over, score ${s.play.score}`);
  }
  await shot(page, { path: path.join(out, `${engineName}_desktop_end.png`) });
  await ctx.close();
}

async function touch(browser) {
  const isMobile = engineName === 'chromium';
  const [ctx, page] = await open(browser, { viewport: { width: 915, height: 412 }, deviceScaleFactor: 2.625, isMobile, hasTouch: true });
  await page.goto(base + '/index.html?driver=1');
  let s = await waitFor(page, 'the menu', (s) => s.screen === 'MenuScreen', 180000);
  note(`phone page: canvas ${s.canvas}, window ${s.window}, touch ${s.touch}, compact ${s.compact}`);
  if (!s.touch) fail('the page did not take touch mode');
  await shot(page, { path: path.join(out, `${engineName}_touch_menu.png`) });
  await button(page, true, 'Btn_setup');
  await waitFor(page, 'the setup screen', (s) => s.screen === 'SetupScreen');
  await button(page, true, 'StartBtn');
  s = await waitFor(page, 'the battle', (s) => s.screen === 'PlayScreen' && s.play);
  await cmd(page, { do: 'speed', i: 2 });
  const placed = await deploy(page, true, 'touch');
  note(`deployed by taps: ${placed} placements`);
  s = await ourTurn(page);
  // A one-finger drag pans the table.
  if (engineName === 'chromium') {
    const cdp = await ctx.newCDPSession(page);
    const cam0 = s.play.cam;
    const [x0, y0] = await toPage(page, s.window[0] * 0.55, s.window[1] * 0.5);
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: x0, y: y0 }] });
    for (let i = 1; i <= 10; i++) {
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x0 - 12 * i, y: y0 + 6 * i }] });
      await sleep(30);
    }
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await sleep(500);
    s = await state(page);
    const moved = Math.hypot(s.play.cam[0] - cam0[0], s.play.cam[1] - cam0[1]);
    if (moved < 0.5) fail(`a touch drag did not pan (moved ${moved.toFixed(2)}")`);
    else note(`touch drag panned the table ${moved.toFixed(1)}"`);
    // Two fingers spreading zoom in.
    const d0 = s.play.cam[2];
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: x0 - 30, y: y0, id: 0 }, { x: x0 + 30, y: y0, id: 1 }] });
    for (let i = 1; i <= 10; i++) {
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x0 - 30 - 10 * i, y: y0, id: 0 }, { x: x0 + 30 + 10 * i, y: y0, id: 1 }] });
      await sleep(30);
    }
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await sleep(500);
    s = await state(page);
    if (s.play.cam[2] > d0 * 0.8) fail(`a two-finger spread did not zoom (${d0.toFixed(1)} -> ${s.play.cam[2].toFixed(1)})`);
    else note(`two-finger spread zoomed ${d0.toFixed(1)} -> ${s.play.cam[2].toFixed(1)}`);
  }
  // An order by taps: the fighter on the table, End (it needs nothing, so it is given at once).
  s = await ourTurn(page);
  if (!s.play.ended) {
    const me = s.play.units.find((u) => u.side === s.play.active && u.ready && !u.removed && (s.play.sel === 0 || u.id === s.play.sel));
    await cmd(page, { do: 'look', x: me.pos[0], y: me.pos[1], z: me.z, dist: 22 });
    await sleep(400);
    s = await state(page);
    const u = s.play.units.find((x) => x.id === me.id);
    if (s.play.sel !== me.id) await press(page, true, u.screen[0], u.screen[1]);
    s = await waitFor(page, 'a tap to pick the fighter', (s) => s.play.sel === me.id, 5000);
    await shot(page, { path: path.join(out, `${engineName}_touch_selected.png`) });
    await button(page, true, 'Btn_end');
    s = await waitFor(page, 'a tap on End', (s) => s.play.units.find((x) => x.id === me.id).activated, 10000);
    note(`taps: picked ${me.name}, End (taps taken by the screen: ${s.play.taps})`);
  }
  await ctx.close();
}

async function online(browser, other) {
  const [ctxA, a] = await open(browser, { viewport: { width: 1280, height: 720 } });
  const [ctxB, b] = await open(other, { viewport: { width: 1280, height: 720 } });
  for (const [p, who] of [[a, 'host'], [b, 'guest']]) {
    await p.goto(base + '/index.html?driver=1');
    await waitFor(p, `${who}'s menu`, (s) => s.screen === 'MenuScreen', 180000);
    await button(p, false, 'Btn_online');
    await waitFor(p, `${who}'s online screen`, (s) => s.screen === 'OnlineScreen');
    // Type the server's address in its field.
    await button(p, false, 'edit:Address');
    await p.keyboard.press('Control+A');
    await p.keyboard.type(gameServer);
  }
  await button(a, false, 'Btn_host');
  await waitFor(a, 'the host setup', (s) => s.screen === 'OnlineScreen' && s.buttons.StartBtn);
  await button(a, false, 'StartBtn');
  let sa = await waitFor(a, 'a game code', (s) => s.online && s.online.code, 30000);
  const code = sa.online.code;
  note(`hosted from ${engineName}: game ${code}`);
  await button(b, false, 'edit:Code');
  await b.keyboard.type(code.toLowerCase());
  await button(b, false, 'Btn_join');
  sa = await waitFor(a, 'the host at the table', (s) => s.screen === 'PlayScreen' && s.play, 60000);
  let sb = await waitFor(b, 'the guest at the table', (s) => s.screen === 'PlayScreen' && s.play, 60000);
  note(`both at the table: sides ${sa.play.side} and ${sb.play.side}`);
  await shot(a, { path: path.join(out, `online_host_${engineName}.png`) });
  for (const p of [a, b]) {
    await cmd(p, { do: 'speed', i: 2 });
    await cmd(p, { do: 'auto', on: true });
  }
  sa = await waitFor(a, 'the host to see the end', (s) => s.play && s.play.ended, 1200000);
  sb = await waitFor(b, 'the guest to see the end', (s) => s.play && s.play.ended, 120000);
  await shot(a, { path: path.join(out, `online_host_end.png`) });
  await shot(b, { path: path.join(out, `online_guest_end.png`) });
  if (JSON.stringify(sa.play.score) !== JSON.stringify(sb.play.score)) fail(`the two browsers end on different scores ${sa.play.score} / ${sb.play.score}`);
  for (const [s, who] of [[sa, 'host'], [sb, 'guest']]) {
    if (s.play.errors.length) fail(`${who}: commands refused: ${s.play.errors}`);
    fs.writeFileSync(path.join(out, who === 'host' ? 'host.json' : 'join.json'), JSON.stringify({ role: who, side: s.play.side, state: { score_text: s.play.score }, seed: s.play.seed, events: null }));
  }
  note(`online match over in two browsers: score ${sa.play.score}, seed told ${sa.play.seed}`);
  await ctxA.close();
  await ctxB.close();
}

(async () => {
  // Firefox gives a headless page no WebGL2 on a machine without a GPU, so it runs headed
  // (tools/reach_web_check.sh puts it on an Xvfb display), drawing with Mesa's llvmpipe.
  const opts = engineName === 'chromium' ? { headless: true, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] } : { headless: false };
  const browser = await pw[engineName].launch(opts);
  note(`${engineName} ${browser.version()}`);
  try {
    if (part === 'desktop') await desktop(browser);
    else if (part === 'touch') await touch(browser);
    else if (part === 'online') {
      const otherName = engineName === 'chromium' ? 'firefox' : 'chromium';
      const other = await pw[otherName].launch(otherName === 'chromium' ? { headless: true, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] } : { headless: false });
      note(`and ${otherName} ${other.version()} for the guest`);
      await online(browser, other);
      await other.close();
    }
  } catch (e) {
    fail(`${part}: ${e.stack || e}`);
  }
  await browser.close();
  console.log(fails.length ? `CHECK FAIL ${part} ${engineName} (${fails.length})` : `CHECK PASS ${part} ${engineName}`);
  process.exit(fails.length ? 1 : 0);
})();
