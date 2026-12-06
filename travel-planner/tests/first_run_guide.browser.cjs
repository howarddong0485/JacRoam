/** First-run guide (#81): shown once to a new visitor, never blocks the app, can be dismissed and reopened. No model calls. */
const {browserWorkspace} = require('./browser_workspace.cjs');
const assert = require('node:assert/strict');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const appUrl = process.env.TRAVEL_APP_URL || 'http://localhost:8000';
const apiUrl = process.env.TRAVEL_API_URL || 'http://localhost:8001/api/server';

(async () => {
  const browser = await chromium.launch({channel: process.env.TRAVEL_BROWSER_CHANNEL});
  const page = await browser.newPage({viewport: {width: 1440, height: 1000}});
  const workspace_key = await browserWorkspace(page, undefined, {firstRunGuide: true});
  page.setDefaultTimeout(15000);
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  let checks = 0;
  const passed = message => { checks += 1; console.log('PASS: ' + message); };
  async function api(name, data = {}) {
    const response = await page.request.post(apiUrl + '/function/' + name, {data: {...data, workspace_key}});
    const payload = await response.json();
    assert(response.ok() && payload.ok, JSON.stringify(payload));
    return payload.data.result;
  }
  const guide = page.getByRole('region', {name: 'Try a flight delay'});
  const quickTour = page.getByRole('button', {name: 'Quick tour', exact: true});
  try {
    await page.goto(appUrl);
    await guide.waitFor();
    for (const step of ['Open the sample trip.', 'Find backups.', 'Simulate the delay.', 'Compare plans and accept one.']) {
      await guide.getByText(step, {exact: true}).waitFor();
    }
    assert.equal(await quickTour.getAttribute('aria-expanded'), 'true');
    passed('a first-time visitor sees the four-step flight-delay guide');

    // The guide sits in the page: the rest of the app works while it is open.
    await page.getByRole('button', {name: /Plan a new trip/}).click();
    await page.getByRole('heading', {name: 'Where are you headed?'}).waitFor();
    assert(await guide.isVisible());
    await page.getByRole('button', {name: 'Cancel', exact: true}).click();
    await page.setViewportSize({width: 390, height: 844});
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
    await page.setViewportSize({width: 1440, height: 1000});
    passed('the guide never blocks other actions and fits a phone screen');

    await guide.getByRole('button', {name: 'Not now'}).click();
    await guide.waitFor({state: 'detached'});
    assert.equal(await page.evaluate(() => localStorage.getItem('jacroam.first-run-guide.v1')), 'dismissed');
    await page.reload();
    await page.getByRole('button', {name: /Plan a new trip/}).waitFor();
    await page.waitForTimeout(500);
    assert.equal(await guide.count(), 0);
    assert.equal(await quickTour.getAttribute('aria-expanded'), 'false');
    passed('dismissing is remembered in this browser after a reload');

    await quickTour.click();
    await guide.waitFor();
    await page.waitForFunction(() => document.activeElement && document.activeElement.id === 'first-run-guide-title');
    await guide.getByRole('button', {name: 'Close the quick tour'}).click();
    await guide.waitFor({state: 'detached'});
    passed('Quick tour reopens the guide with focus on it, and the close button hides it');

    await quickTour.click();
    await guide.getByRole('button', {name: 'Start the demo'}).click();
    await page.getByRole('heading', {name: 'Replan after a flight delay'}).waitFor();
    assert.equal(await guide.count(), 0);
    const tabs = page.getByRole('navigation', {name: 'Travel sections'});
    assert.deepEqual(await tabs.getByRole('button').allInnerTexts(),
      ['AI planner', 'Route', 'Itinerary', 'Backup plans', 'Bookings', 'Packing list', 'Budget']);
    assert.equal(await tabs.locator('.tabs-divider').count(), 1);
    assert.equal(await tabs.locator('button[data-group=secondary]').count(), 3);
    passed('Start the demo opens the guided flight-delay demo, and secondary tabs are set apart');

    // A visitor who already has trips is not shown the guide automatically.
    const returning = await browser.newPage();
    await browserWorkspace(returning, workspace_key, {firstRunGuide: true});
    await returning.addInitScript(() => localStorage.removeItem('jacroam.first-run-guide.v1'));
    await returning.goto(appUrl);
    await returning.locator('.trip-card').first().waitFor();
    await returning.waitForTimeout(500);
    assert.equal(await returning.getByRole('region', {name: 'Try a flight delay'}).count(), 0);
    await returning.close();
    passed('a visitor who already has trips is not interrupted');

    assert.deepEqual(errors, []);
    console.log(checks + ' browser checks passed');
  } finally {
    for (const trip of await api('list_trips').catch(() => [])) await api('delete_trip', {trip_id: trip.id}).catch(() => {});
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
