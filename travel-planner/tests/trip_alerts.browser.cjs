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
    // Renaming the affected item, without changing counts or costs, reloads the alert.
    await page.getByRole('button', {name: 'Itinerary', exact: true}).click();
    await page.getByRole('group', {name: 'Itinerary view'}).getByRole('button', {name: 'List', exact: true}).click();
    await page.locator('.travel-item').filter({hasText: 'Outdoor garden visit'}).first().getByRole('button', {name: 'Options for Outdoor garden visit', exact: true}).click();
    await page.getByRole('group', {name: 'Manage Outdoor garden visit'}).getByRole('button', {name: 'Edit item', exact: true}).click();
    await page.locator('#item-title').fill('Outdoor garden tour');
    await page.getByRole('button', {name: 'Save changes', exact: true}).click();
    await page.locator('.travel-item').filter({hasText: 'Outdoor garden tour'}).first().waitFor();
    await page.getByRole('button', {name: 'AI planner', exact: true}).click();
    await page.waitForFunction(() => /Outdoor garden tour/.test(document.querySelector('.alert-card .alert-items')?.textContent || ''));
    check(true, 'renaming the affected item refreshes the alert');
    const unconfirmed = alerts.locator('.alert-card[data-tone="unresolved"]').first();
    check(await unconfirmed.getByRole('button', {name: /Confirm details/}).count() === 1, 'an unconfirmed alert asks to confirm details instead of offering alternatives');
    // A renamed stop also loses its confirmed hours, which adds an unconfirmed alert; dismiss every alert.
    while (await alerts.locator('.alert-card').count() > 0) {
      await alerts.locator('.alert-card').first().getByRole('button', {name: /Dismiss alert/}).click();
    }
    await alerts.waitFor({state: 'hidden', timeout: 5000}).catch(() => {});
    check(await alerts.isHidden(), 'dismissing every alert hides the alert area: ' + await alerts.innerText().catch(() => ''));
    await page.reload();
    await page.getByRole('heading', {name: 'Integrated weather demo'}).waitFor();
    await page.waitForTimeout(1500);
    check(await page.getByRole('region', {name: 'Trip alerts'}).isHidden(), 'a dismissed alert stays hidden after reload');
    check(errors.length === 0, 'no page errors: ' + errors.join('; '));
    console.log('trip alerts: ' + checks + ' checks passed');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exit(1); });
