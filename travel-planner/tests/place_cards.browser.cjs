/** Places in an assistant reply become cards that prefill the itinerary form or a backup request; nothing is saved. No AI calls.
 * First run `jac run tests/seed_place_cards.jac` with the browser-test server's TRAVEL_DB_PATH. */
const {browserWorkspace} = require('./browser_workspace.cjs');
const assert = require('node:assert/strict');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const app = process.env.TRAVEL_APP_URL || 'http://127.0.0.1:8379';

(async () => {
  const browser = await chromium.launch({channel: process.env.TRAVEL_BROWSER_CHANNEL || 'chrome'});
  const page = await browser.newPage({viewport: {width: 1440, height: 1000}});
  await browserWorkspace(page, '1baff734-c2ee-44b6-a731-580ac85eb2de');
  page.setDefaultTimeout(20000);
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  let checks = 0;
  const check = (condition, message) => { assert.ok(condition, message); checks += 1; };
  try {
    await page.goto(app);
    await page.locator('.trip-card').filter({hasText: 'Place cards browser regression'}).first().click();
    await page.getByRole('button', {name: 'AI planner', exact: true}).click();
    const cards = page.getByLabel('Suggested places').locator('.chat-place');
    await cards.first().waitFor();
    check(await cards.count() === 2, 'two places become cards and the Tip label does not');
    const science = cards.filter({hasText: 'Museum of Science'});
    check(/Opens 9:00 a\.m\./.test(await science.innerText()) && /\$33 per adult/.test(await science.innerText()), 'hours and price come from the reply');
    check(await science.getByRole('link', {name: 'Source ↗'}).getAttribute('href') === 'https://www.mos.org/visit/hours', 'the cited source is linked');
    const before = await page.evaluate(() => document.querySelectorAll('.travel-item').length);
    await page.getByRole('button', {name: 'Add Union Oyster House restaurant to the itinerary'}).click();
    check(await page.locator('#item-title').inputValue() === 'Union Oyster House restaurant', 'the item form is prefilled with the place name');
    check(await page.locator('#category').inputValue() === 'food' && await page.locator('#item-date').inputValue() === '2031-04-01', 'a restaurant is filed as food on the first trip day');
    check(await page.locator('#location').inputValue() === '41 Union Street', 'the address is prefilled');
    check(await page.locator('.travel-item').count() === before, 'nothing is saved until the traveler adds it');
    await page.getByRole('button', {name: 'AI planner', exact: true}).click();
    await page.getByRole('button', {name: 'Use Museum of Science as a backup'}).click();
    check(/^Use Museum of Science \(1 Science Park\) as a backup for /.test(await page.locator('#ai-message').inputValue()), 'the backup request is drafted in the composer');
    check(await page.locator('#ai-mode').inputValue() === 'backup', 'the composer switches to Prepare alternatives');
    check(errors.length === 0, 'no page errors: ' + errors.join('; '));
    console.log('place cards: ' + checks + ' checks passed');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exit(1); });
