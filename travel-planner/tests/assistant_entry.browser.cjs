/** One assistant entry point: docked beside every tab, with the quick requests in the panel. Synthetic map sample; no AI calls. */
const {browserWorkspace} = require('./browser_workspace.cjs');
const assert = require('node:assert/strict');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const app = process.env.TRAVEL_APP_URL || 'http://127.0.0.1:8000';

(async () => {
  const browser = await chromium.launch({channel: process.env.TRAVEL_BROWSER_CHANNEL || 'chrome'});
  const page = await browser.newPage({viewport: {width: 1440, height: 1000}});
  const workspace_key = await browserWorkspace(page);
  const api = process.env.TRAVEL_API_URL || 'http://127.0.0.1:8001/api/server';
  page.setDefaultTimeout(30000);
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  let checks = 0;
  const check = (condition, message) => { assert.ok(condition, message); checks += 1; };
  try {
    await page.goto(app);
    await page.getByRole('button', {name: /Explore a sample trip map/}).click();
    await page.getByLabel('Map itinerary').waitFor();
    const panel = page.getByRole('complementary', {name: 'Travel assistant'});
    check(await panel.isVisible(), 'the assistant stays docked beside the map');
    check(await page.getByRole('button', {name: /Travel assistant/}).count() === 0, 'there is no separate assistant toggle');
    check(await page.getByRole('button', {name: /Open AI planner/}).count() === 0 && await page.getByRole('navigation', {name: 'Planning workflow'}).count() === 0,
      'the sidebar link and the workflow cards are gone');
    const quick = panel.getByRole('group', {name: 'Quick requests'});
    check((await quick.getByRole('button').allInnerTexts()).join('|') === 'Plan my trip|Find alternatives|Something changed|Edit trip details', 'the quick requests live in the panel');
    await quick.getByRole('button', {name: 'Something changed'}).click();
    check(await page.locator('#ai-mode').inputValue() === 'replan' && await page.locator('#ai-message').inputValue() === 'My plans changed: ', 'a quick request fills the composer');
    check(await quick.count() === 0, 'quick requests hide while there is text to send');
    await page.getByRole('button', {name: 'AI planner', exact: true}).click();
    check(await page.locator('.ai-quick-actions').count() === 0 && /assistant panel/.test(await page.locator('.ai-panel-pointer').innerText()), 'the AI planner points to the panel');
    const other = await page.request.post(api + '/function/save_trip', {data: {workspace_key, title: 'Switch check', destination: 'Boston',
      start_date: '2027-05-01', end_date: '2027-05-02', currency: 'USD', budget: '', notes: '', trip_id: ''}});
    check(other.ok(), 'a second trip is created');
    await page.reload();
    for (const name of ['Switch check', 'Boston weekend map sample']) {
      await page.locator('aside.sidebar .trip-card').filter({hasText: name}).first().click();
      await page.locator('aside.sidebar .trip-card[data-active=true]').filter({hasText: name}).waitFor();
    }
    check(errors.length === 0, 'switching trips works without page errors: ' + errors.join('; '));
    await page.setViewportSize({width: 820, height: 900});
    const jump = page.getByRole('button', {name: '✦ Assistant'});
    check(await jump.isVisible(), 'a narrow screen has one button to reach the assistant');
    await jump.click();
    check(await page.evaluate(() => document.activeElement && document.activeElement.id === 'ai-message'), 'the button focuses the message box');
    check(errors.length === 0, 'no page errors: ' + errors.join('; '));
    console.log('assistant entry: ' + checks + ' checks passed');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exit(1); });
