// Films the JacRoam demo as JPEG frame sequences, one folder per scene.
const {browserWorkspace} = require('/home/claude/jacroam/travel-planner/tests/browser_workspace.cjs');
const {chromium} = require('playwright');
const fs = require('fs');
const path = require('path');

const ROOT = '/tmp/vid4/frames';
const FPS = 30;
let dir = '', n = 0, last = '';
let cur = {x: 900, y: 560};

function scene(name) {
  dir = path.join(ROOT, name);
  fs.rmSync(dir, {recursive: true, force: true});
  fs.mkdirSync(dir, {recursive: true});
  n = 0; last = '';
}

const OVERLAY = `
#demo-cursor{position:fixed;left:0;top:0;width:26px;height:26px;z-index:2147483647;pointer-events:none;transform:translate(-3px,-2px);filter:drop-shadow(0 2px 3px rgba(0,0,0,.35))}
#demo-ripple{position:fixed;width:16px;height:16px;border-radius:50%;border:3px solid rgba(37,99,235,.9);z-index:2147483646;pointer-events:none;opacity:0;transform:translate(-50%,-50%)}
#demo-cap{position:fixed;left:50%;bottom:22px;transform:translateX(-50%);z-index:2147483645;pointer-events:none;
  background:rgba(15,23,42,.9);color:#fff;border-radius:14px;padding:12px 26px 13px;max-width:860px;width:max-content;text-align:center;
  box-shadow:0 10px 30px rgba(15,23,42,.28);font-family:Inter,"Helvetica Neue",Arial,"Noto Sans CJK SC",sans-serif;opacity:0}
#demo-cap .en{font-size:19px;font-weight:600;line-height:1.35;letter-spacing:-.005em}
#demo-cap .zh{font-size:17px;font-weight:400;line-height:1.45;color:#cbd5e1;margin-top:3px;font-family:"Noto Sans CJK SC","Noto Sans CJK SC",sans-serif}
html,*{scroll-behavior:auto!important}
`;

async function install(page) {
  await page.evaluate((css) => {
    if (document.getElementById('demo-cap')) return;
    const s = document.createElement('style'); s.textContent = css; document.head.appendChild(s);
    const c = document.createElement('div'); c.id = 'demo-cursor';
    c.innerHTML = '<svg viewBox="0 0 24 24" width="26" height="26"><path d="M3 2 L3 19 L7.6 14.8 L10.6 21.5 L13.4 20.3 L10.5 13.7 L16.8 13.7 Z" fill="#fff" stroke="#0f172a" stroke-width="1.6" stroke-linejoin="round"/></svg>';
    document.body.appendChild(c);
    const r = document.createElement('div'); r.id = 'demo-ripple'; document.body.appendChild(r);
    const cap = document.createElement('div'); cap.id = 'demo-cap';
    cap.innerHTML = '<div class="en"></div><div class="zh"></div>'; document.body.appendChild(cap);
  }, OVERLAY);
  await setCursor(page, cur.x, cur.y);
}

async function setCursor(page, x, y) {
  await page.evaluate(([x, y]) => { const c = document.getElementById('demo-cursor'); if (c) { c.style.left = x + 'px'; c.style.top = y + 'px'; } }, [x, y]);
}

async function snap(page) {
  const f = path.join(dir, String(++n).padStart(5, '0') + '.jpg');
  await page.screenshot({path: f, type: 'jpeg', quality: 92});
  last = f;
}

async function hold(page, sec) {
  await snap(page);
  const frames = Math.round(sec * FPS) - 1;
  for (let i = 0; i < frames; i++) {
    const f = path.join(dir, String(++n).padStart(5, '0') + '.jpg');
    fs.linkSync(last, f);
  }
}

const ease = (t) => t < .5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;

let capState = {en: '', zh: ''};
async function caption(page, en, zh) {
  const steps = 7;
  if (capState.en) {
    for (let i = steps - 1; i >= 0; i--) { await page.evaluate((o) => { document.getElementById('demo-cap').style.opacity = o; }, i / steps); await snap(page); }
  }
  capState = {en, zh};
  await page.evaluate(([en, zh]) => { const c = document.getElementById('demo-cap'); c.querySelector('.en').textContent = en; c.querySelector('.zh').textContent = zh; }, [en, zh]);
  if (!en) return;
  for (let i = 1; i <= steps; i++) { await page.evaluate((o) => { document.getElementById('demo-cap').style.opacity = o; }, i / steps); await snap(page); }
}

async function moveTo(page, locator, frames = 20) {
  await locator.waitFor({state: 'visible'});
  const b = await locator.boundingBox();
  const tx = b.x + Math.min(b.width / 2, 120), ty = b.y + b.height / 2;
  const sx = cur.x, sy = cur.y;
  for (let i = 1; i <= frames; i++) {
    const t = ease(i / frames);
    await setCursor(page, sx + (tx - sx) * t, sy + (ty - sy) * t);
    await snap(page);
  }
  cur = {x: tx, y: ty};
}

async function clickFx(page, locator) {
  for (let i = 0; i <= 7; i++) {
    await page.evaluate(([x, y, i]) => {
      const r = document.getElementById('demo-ripple');
      const s = 16 + i * 7; r.style.left = x + 'px'; r.style.top = y + 'px';
      r.style.width = s + 'px'; r.style.height = s + 'px'; r.style.opacity = String(1 - i / 7);
    }, [cur.x, cur.y, i]);
    await snap(page);
  }
  await page.evaluate(() => { document.getElementById('demo-ripple').style.opacity = 0; });
  await locator.click();
}

// Smoothly scroll so the element's top sits `top` CSS px from the viewport top.
async function scrollTo(page, locator, top = 90, frames = 26) {
  await locator.waitFor();
  const plan = await locator.evaluate((el, top) => {
    let s = el.parentElement;
    while (s && s !== document.body) {
      const st = getComputedStyle(s);
      if (/(auto|scroll)/.test(st.overflowY) && s.scrollHeight > s.clientHeight + 2) break;
      s = s.parentElement;
    }
    if (!s || s === document.body) s = document.scrollingElement;
    window.__demoScroller = s;
    const from = s.scrollTop;
    const want = from + el.getBoundingClientRect().top - top;
    const max = s.scrollHeight - s.clientHeight;
    return {from, to: Math.max(0, Math.min(max, want))};
  }, top);
  if (Math.abs(plan.to - plan.from) < 2) return;
  for (let i = 1; i <= frames; i++) {
    const y = plan.from + (plan.to - plan.from) * ease(i / frames);
    await page.evaluate((y) => { window.__demoScroller.scrollTop = y; }, y);
    await snap(page);
  }
}

const APP = 'http://127.0.0.1:8379';
const only = process.argv.slice(2);
const want = (name) => !only.length || only.includes(name);

async function fresh(browser, guide = false) {
  const page = await browser.newPage({viewport: {width: 1280, height: 720}, deviceScaleFactor: 1.5});
  await browserWorkspace(page, undefined, {firstRunGuide: guide});
  page.setDefaultTimeout(45000);
  return page;
}
async function typeIn(page, locator, text) {
  await moveTo(page, locator, 14);
  await locator.click();
  for (let i = 1; i <= text.length; i += 2) { await locator.fill(text.slice(0, i)); await snap(page); }
  await locator.fill(text); await snap(page);
}

(async () => {
  const browser = await chromium.launch({channel: 'chrome'});

  if (want('02-landing')) {
    const page = await fresh(browser, true);
    scene('02-landing');
    await page.goto(APP);
    await page.getByRole('region', {name: 'Try a flight delay'}).waitFor();
    await page.waitForTimeout(1200);
    await install(page);
    await hold(page, 0.5);
    await caption(page, 'JacRoam keeps your trip working when plans change.', 'JacRoam：计划生变时，让你的旅程继续走下去。');
    await hold(page, 3.0);
    await caption(page, 'Plan a trip, get alerts before things go wrong, and replan in seconds when they do.', '规划行程、提前收到风险提醒，出状况时几秒内重新安排。');
    await hold(page, 3.4);
    await page.close();
  }

  if (want('03-setup')) {
    const page = await fresh(browser);
    scene('03-setup');
    await page.goto(APP);
    await page.getByRole('button', {name: /Plan a new trip/}).waitFor();
    await page.waitForTimeout(800);
    await install(page);
    const plan = page.getByRole('button', {name: /Plan a new trip/});
    await caption(page, 'Start a trip with just a destination and dates.', '新建行程，只要填目的地和日期。');
    await moveTo(page, plan);
    await clickFx(page, plan);
    await page.getByRole('heading', {name: 'Where are you headed?'}).waitFor();
    await page.waitForTimeout(400);
    await install(page);
    await typeIn(page, page.getByLabel('Trip name', {exact: true}), 'Lisbon long weekend');
    await typeIn(page, page.getByLabel('Destination', {exact: true}), 'Lisbon, Portugal');
    await page.getByLabel('Departure date').fill('2027-03-12');
    await page.getByLabel('Return date').fill('2027-03-15');
    await hold(page, 0.6);
    const review = page.getByRole('button', {name: /Review trip brief/});
    await moveTo(page, review);
    await clickFx(page, review);
    const confirm = page.getByRole('button', {name: 'Confirm and create trip'});
    await confirm.waitFor();
    await page.waitForTimeout(300);
    await install(page);
    await hold(page, 0.5);
    await moveTo(page, confirm);
    await clickFx(page, confirm);
    const setup = page.getByRole('region', {name: 'How do you like to travel?'});
    await setup.getByRole('button', {name: 'Save preferences'}).waitFor();
    await page.waitForTimeout(500);
    await install(page);
    await scrollTo(page, page.locator('#trip-setup-title'), 70, 24);
    await caption(page, 'A few optional questions, so the assistant plans the trip your way.', '几个可选的小问题，让助手按你的习惯来规划。');
    await hold(page, 1.6);
    for (const [kind, name] of [['button', /Relax/], ['button', 'Couple'], ['label', 'Need step-free access'], ['button', 'Mid-range']]) {
      const target = kind === 'button' ? setup.getByRole('button', {name, exact: typeof name === 'string'}) : setup.getByLabel(name);
      await moveTo(page, target, 16);
      await clickFx(page, target);
      await snap(page); await snap(page);
    }
    await hold(page, 0.8);
    const save = setup.getByRole('button', {name: 'Save preferences'});
    await moveTo(page, save, 16);
    await clickFx(page, save);
    await page.getByText('Travel preferences saved.').waitFor();
    await page.waitForTimeout(300);
    await page.evaluate(() => window.scrollTo(0, 0));
    await caption(page, 'Saved with the trip. Every AI draft uses your pace and needs.', '答案随行程保存，之后每份 AI 草案都会照你的节奏和需求来安排。');
    await hold(page, 3.4);
    await page.close();
  }

  if (want('04-itinerary')) {
    const page = await fresh(browser);
    scene('04-itinerary');
    await page.goto(APP);
    await page.getByRole('button', {name: /Explore a sample trip map/}).click();
    await page.getByLabel('Map itinerary').waitFor();
    await page.waitForTimeout(1500);
    await install(page);
    await scrollTo(page, page.getByLabel('Map itinerary'), 20, 1);
    await snap(page);
    await caption(page, 'Every stop is numbered and color-coded by type, on the map and in the list.', '每个行程点都有编号并按类型配色，地图和列表保持一致。');
    await hold(page, 3.6);
    const list = page.getByRole('group', {name: 'Itinerary view'}).getByRole('button', {name: 'List', exact: true});
    await scrollTo(page, list, 120, 14);
    await moveTo(page, list);
    await clickFx(page, list);
    await page.locator('.travel-item').first().waitFor();
    await page.waitForTimeout(600);
    await install(page);
    await scrollTo(page, page.locator('.travel-item').nth(1), 120, 22);
    await hold(page, 1.2);
    const options = page.getByRole('button', {name: 'Options for Outdoor garden visit', exact: true});
    await moveTo(page, options);
    await clickFx(page, options);
    await page.getByRole('group', {name: 'Manage Outdoor garden visit'}).waitFor();
    await page.waitForTimeout(300);
    await caption(page, 'Cards stay clean: delays, backups, edits and payments live in one menu.', '卡片保持简洁：延误、备案、编辑和付款都收进同一个菜单。');
    await hold(page, 3.8);
    await page.keyboard.press('Escape');
    await page.close();
  }

  if (want('05-alerts')) {
    const page = await fresh(browser);
    scene('05-alerts');
    await page.goto(APP);
    await page.getByRole('button', {name: /Try backup plans for rain/}).click();
    await page.getByRole('button', {name: /Find alternative plans/}).waitFor();
    // Start from the trip overview, where the alerts are.
    await page.getByRole('button', {name: 'AI planner', exact: true}).click();
    const alert = page.locator('.alert-card').first();
    await alert.waitFor();
    await page.waitForTimeout(800);
    await install(page);
    await scrollTo(page, alert, 90, 1);
    await snap(page);
    await caption(page, 'Alerts on the trip page show what is at risk, and when.', '行程页上的提醒会告诉你哪个安排有风险、在什么时候。');
    await hold(page, 3.6);
    const why = alert.getByRole('button', {name: /Why/});
    if (await why.count()) { await moveTo(page, why); await clickFx(page, why); await page.waitForTimeout(300); await hold(page, 2.4); }
    const see = alert.getByRole('button', {name: /See alternatives/});
    await moveTo(page, see);
    await clickFx(page, see);
    await page.getByRole('button', {name: /Find alternative plans/}).waitFor();
    await page.waitForTimeout(800);
    await install(page);
    const alt = page.getByRole('button', {name: /Find alternative plans/});
    await scrollTo(page, alt, 360, 22);
    await moveTo(page, alt);
    await clickFx(page, alt);
    for (let i = 0; i < 6; i++) await snap(page);
    await page.getByText('Review the changes before accepting a plan.').waitFor();
    await page.waitForTimeout(700);
    await scrollTo(page, page.getByText('Review the changes before accepting a plan.'), 70, 30);
    await caption(page, 'One tap opens indoor alternatives, each with its cost change checked.', '一键打开室内替代方案，每个都算好费用变化。');
    await hold(page, 4.0);
    await page.close();
  }

  if (want('06-delay')) {
    const page = await fresh(browser, true);
    scene('06-delay');
    await page.goto(APP);
    await page.getByRole('region', {name: 'Try a flight delay'}).waitFor();
    await page.getByRole('button', {name: 'Start the demo'}).click();
    await page.getByRole('heading', {name: 'Replan after a flight delay'}).waitFor();
    await page.waitForTimeout(900);
    await install(page);
    await caption(page, 'When something happens on the road, like a flight landing 3 hours late…', '旅途中出状况时，比如航班晚到三小时……');
    await hold(page, 1.6);
    await scrollTo(page, page.getByText('Prepare for a late arrival').first(), 70);
    const find = page.getByRole('button', {name: /Find backup plans/}).first();
    await moveTo(page, find);
    await clickFx(page, find);
    await page.getByRole('button', {name: /Continue to disruption/}).and(page.locator(':enabled')).waitFor();
    const cont = page.getByRole('button', {name: /Continue to disruption/});
    await scrollTo(page, cont, 380, 18);
    await moveTo(page, cont);
    await clickFx(page, cont);
    await page.getByRole('button', {name: /Generate replan options/}).waitFor();
    await page.waitForTimeout(600);
    await scrollTo(page, page.getByText('Report a disruption').first(), 110);
    const gen = page.getByRole('button', {name: /Generate replan options/});
    await moveTo(page, gen);
    await clickFx(page, gen);
    for (let i = 0; i < 6; i++) await snap(page);
    await page.getByRole('heading', {name: 'Compare revised plans'}).waitFor();
    await page.waitForTimeout(700);
    await scrollTo(page, page.getByRole('heading', {name: 'Compare revised plans'}), 70, 30);
    await caption(page, '…revised plans arrive in seconds. Linked items move with the delay.', '……几秒内就有重排方案，受影响的租车、酒店和晚餐会一起调整。');
    await hold(page, 3.8);
    const accept = page.getByRole('button', {name: 'Accept revised plan'}).first();
    await scrollTo(page, accept, 420, 22);
    await caption(page, 'Nothing changes until you accept, and nothing is booked or paid for you.', '在你按下接受之前行程不会改动，系统也不会替你预订或付款。');
    await moveTo(page, accept);
    await hold(page, 0.6);
    await clickFx(page, accept);
    await page.getByRole('heading', {name: 'Your itinerary is updated'}).waitFor();
    await page.waitForTimeout(800);
    await scrollTo(page, page.getByText('REVISED PLAN SAVED').first(), 110, 22);
    await hold(page, 3.4);
    await caption(page, '', '');
    await hold(page, 0.3);
    await page.close();
  }

  await browser.close();
  console.log('done');
})().catch(e => { console.error(e); process.exit(1); });
