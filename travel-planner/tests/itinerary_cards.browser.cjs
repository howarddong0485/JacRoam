/** Itinerary cards keep two primary controls, and the map numbers stops by trip order. Synthetic map sample; no AI calls. */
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
  page.on('dialog', dialog => dialog.dismiss());
  let checks = 0;
  const check = (condition, message) => { assert.ok(condition, message); checks += 1; };
  try {
    await page.goto(app);
    await page.getByRole('button', {name: /Explore a sample trip map/}).click();
    const stops = page.getByLabel('Map itinerary').locator('.map-stop-card');
    await stops.first().waitFor();
    const numbers = await page.getByLabel('Map itinerary').locator('.map-stop-number').allInnerTexts();
    check(numbers.join(',') === '1,2,3,4', 'stops are numbered in trip order: ' + numbers.join(','));
    check(/garden/i.test(await stops.nth(1).innerText()), 'the second stop is the garden visit');
    const pins = page.locator('.map-place-pin');
    await page.getByRole('button', {name: 'Explore Boston'}).click();
    await pins.first().waitFor();
    check(await pins.count() >= 3, 'sample stops with coordinates appear as pins without a lookup');
    check((await page.locator('.map-place-pin .map-pin-number').allInnerTexts()).every(text => ['2', '3', '4'].includes(text)), 'pins carry the same numbers');

    await page.getByRole('group', {name: 'Itinerary view'}).getByRole('button', {name: 'List', exact: true}).click();
    const card = page.locator('.travel-item').filter({hasText: 'Original dinner'}).first();
    await card.waitFor();
    check(await card.getByRole('button', {name: 'Edit', exact: true}).count() === 0 && await card.getByRole('button', {name: 'Delete Original dinner'}).count() === 0,
      'Edit and Delete are not shown on the card');
    check(await card.getByRole('button', {name: 'Mark paid'}).count() === 0, 'Mark paid is not shown on the card');
    await card.getByRole('button', {name: 'Options for Original dinner'}).click();
    const manage = page.getByRole('group', {name: 'Manage Original dinner'});
    check(await manage.getByRole('button', {name: 'Mark paid'}).count() === 1 && await manage.getByRole('button', {name: 'Delete Original dinner'}).count() === 1,
      'Mark paid and Delete are in the Actions menu');
    await manage.getByRole('button', {name: 'Edit item'}).click();
    check(await page.locator('#item-title').inputValue() === 'Original dinner', 'Edit item opens the editor for that item');
    check(await card.getByRole('button', {name: 'Place details for Original dinner'}).count() === 1, 'place details stays available as an icon button');
    check(errors.length === 0, 'no page errors: ' + errors.join('; '));
    console.log('itinerary cards: ' + checks + ' checks passed');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exit(1); });
