/** Trip overview alert cards for the rain sample: visible, explained, actionable and dismissible. No AI calls. */
const {browserWorkspace} = require('./browser_workspace.cjs');
const assert = require('node:assert/strict');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const app = process.env.TRAVEL_APP_URL || 'http://127.0.0.1:8000';

(async () => {
  const browser = await chromium.launch({channel: process.env.TRAVEL_BROWSER_CHANNEL || 'chrome'});
  const page = await browser.newPage({viewport: {width: 1440, height: 1000}});
  await browserWorkspace(page);
  page.setDefaultTimeout(30000);
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  let checks = 0;
  const check = (condition, message) => { assert.ok(condition, message); checks += 1; };
  try {
    await page.goto(app);
    await page.getByRole('button', {name: /Try backup plans for rain/}).click();
    const alerts = page.getByRole('region', {name: 'Trip alerts'});
    const card = alerts.locator('.alert-card').first();
    await card.waitFor();
    check(/rain/.test(await card.locator('h3').innerText()), 'the rain risk is the first alert');
    check(/11:00/.test(await card.locator('.alert-when').innerText()) && /Outdoor garden visit/.test(await card.locator('.alert-items').innerText()),
      'the alert says when and which item');
    await card.getByRole('button', {name: 'Why?'}).click();
    check(await card.locator('.risk-facts dt').filter({hasText: 'Likelihood'}).count() === 1, 'Why? shows the evidence facts');
    await page.getByRole('button', {name: 'Itinerary', exact: true}).click();
    await page.getByRole('button', {name: 'AI planner', exact: true}).click();
    await card.getByRole('button', {name: /See alternatives/}).click();
    await page.getByRole('heading', {name: 'Backup plans', exact: true}).waitFor();
    check(await page.getByRole('button', {name: /Check my trip/}).getAttribute('aria-pressed') === 'true', 'See alternatives opens Check my trip');
    await page.getByRole('button', {name: 'AI planner', exact: true}).click();
    await card.getByRole('button', {name: /Dismiss alert/}).click();
    check(await alerts.isHidden(), 'dismissing the only alert hides the alert area');
    await page.reload();
    await page.getByRole('heading', {name: 'Integrated weather demo'}).waitFor();
    await page.waitForTimeout(1500);
    check(await page.getByRole('region', {name: 'Trip alerts'}).isHidden(), 'a dismissed alert stays hidden after reload');
    check(errors.length === 0, 'no page errors: ' + errors.join('; '));
    console.log('trip alerts: ' + checks + ' checks passed');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exit(1); });
