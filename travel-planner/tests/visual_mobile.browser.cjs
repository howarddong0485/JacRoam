/** Readable type, category accents, place-photo thumbnails and the phone layout (#100). Synthetic map sample; no AI calls. */
const {browserWorkspace} = require('./browser_workspace.cjs');
const assert = require('node:assert/strict');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const app = process.env.TRAVEL_APP_URL || 'http://127.0.0.1:8000';
const apiUrl = process.env.TRAVEL_API_URL || 'http://127.0.0.1:8001/api/server';
// A 1x1 PNG served for the test photo, so no network is needed.
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');

(async () => {
  const browser = await chromium.launch({channel: process.env.TRAVEL_BROWSER_CHANNEL || 'chrome'});
  const page = await browser.newPage({viewport: {width: 1440, height: 1000}});
  const workspace_key = await browserWorkspace(page);
  page.setDefaultTimeout(30000);
  await page.route('https://photos.jacroam.test/**', route => route.fulfill({status: 200, contentType: 'image/png', body: PNG}));
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  let checks = 0;
  const check = (condition, message) => { assert.ok(condition, message); checks += 1; console.log('PASS: ' + message); };
  async function api(name, data = {}) {
    const response = await page.request.post(apiUrl + '/function/' + name, {data: {...data, workspace_key}});
    const payload = await response.json();
    assert(response.ok() && payload.ok, JSON.stringify(payload));
    return payload.data.result;
  }
  // Smallest rendered text size among visible elements that hold their own text.
  const smallestText = () => page.evaluate(() => {
    let smallest = 99, where = '';
    for (const element of document.querySelectorAll('body *')) {
      const own = [...element.childNodes].some(node => node.nodeType === 3 && node.textContent.trim());
      if (!own || !element.getClientRects().length) continue;
      const style = getComputedStyle(element);
      if (style.visibility === 'hidden') continue;
      const size = parseFloat(style.fontSize);
      if (size < smallest) { smallest = size; where = element.className || element.tagName; }
    }
    return {smallest, where};
  });
  try {
    await page.goto(app);
    await page.getByRole('button', {name: /Explore a sample trip map/}).click();
    await page.getByLabel('Map itinerary').waitFor();
    const trip = (await api('list_trips'))[0];
    const items = await api('list_items', {trip_id: trip.id});
    const garden = items.find(item => item.title === 'Outdoor garden visit');
    const details = await api('get_place_details', {trip_id: trip.id, item_id: garden.id});
    await api('save_place_details', {trip_id: trip.id, item_id: garden.id, location: details.location, expected_revision: details.revision,
      payload: {latitude: details.latitude, longitude: details.longitude, photo_url: 'https://photos.jacroam.test/garden.png', photo_source: 'Test photo'}});
    await page.getByRole('button', {name: /Refresh/}).click();

    let text = await smallestText();
    check(text.smallest >= 11, 'no text on the map view is smaller than 11px (smallest ' + text.smallest + 'px in ' + text.where + ')');
    const stop = page.locator('.map-stop-card').filter({hasText: 'Outdoor garden visit'});
    await stop.locator('.map-stop-thumb img').waitFor();
    check(await stop.getAttribute('data-category') === 'activity', 'map stops carry their category');
    check(await stop.locator('small').first().evaluate(node => parseFloat(getComputedStyle(node).fontSize) >= 13), 'map stop details are at least 13px');

    await page.getByRole('button', {name: 'Itinerary', exact: true}).click();
    await page.getByRole('group', {name: 'Itinerary view'}).getByRole('button', {name: 'List', exact: true}).click();
    const card = page.locator('#itinerary-stop-' + garden.id);
    await card.locator('.item-thumb img').waitFor();
    check(await card.locator('.item-thumb img').evaluate(img => img.complete && img.naturalWidth === 1), 'a saved place photo shows as a thumbnail on its card');
    text = await smallestText();
    check(text.smallest >= 11, 'no text on the itinerary list is smaller than 11px (smallest ' + text.smallest + 'px in ' + text.where + ')');
    const body = await card.evaluate(element => [...element.querySelectorAll('.item-schedule, .item-location, .item-notes, .reference')]
      .map(node => parseFloat(getComputedStyle(node).fontSize)));
    check(body.length && body.every(size => size >= 13), 'card body text is at least 13px');
    const colors = await page.evaluate(() => {
      const accent = element => element && getComputedStyle(element).borderLeftColor;
      return {list: accent(document.querySelector('.travel-item[data-category="food"]')), activity: accent(document.querySelector('.travel-item[data-category="activity"]')),
        map: accent(document.querySelector('.map-stop-card[data-category="food"]'))};
    });
    check(colors.list && colors.list !== colors.activity, 'categories get different accent colors');
    check(!colors.map || colors.map === colors.list, 'the list and the map share the category colors');
    const avatar = page.getByRole('img', {name: 'Personal travel workspace'});
    check(await avatar.isVisible() && (await avatar.innerText()).trim() === '' && await avatar.locator('svg').count() === 1,
      'the workspace avatar is a person icon, not someone\'s initials');
    check(await page.locator('.trips-toggle').isHidden() && await page.locator('.tabs').evaluate(nav => getComputedStyle(nav).position !== 'fixed'),
      'the desktop layout keeps its sidebar and top tabs');
    const stacked = await page.evaluate(() => {
      const top = selector => document.querySelector(selector).getBoundingClientRect();
      const plan = top('.new-trip'), tour = top('.sidebar-body .demo-trip'), list = top('.trip-list');
      return tour.top >= plan.bottom && Math.abs(plan.width - list.width) < 2;
    });
    check(stacked, 'desktop sidebar controls stay stacked one per row at full width');

    // Phone width.
    await page.setViewportSize({width: 390, height: 844});
    const sidebar = page.locator('aside.sidebar');
    check((await sidebar.boundingBox()).height < 80, 'the sidebar collapses to a compact top bar');
    const trips = page.getByRole('button', {name: 'Trips', exact: true});
    check(await page.locator('.trip-list').isHidden(), 'the trip list is tucked away');
    await trips.click();
    const firstTrip = page.locator('.trip-list .trip-card').first();
    const tripBox = await firstTrip.boundingBox();
    const onTop = await page.evaluate(([x, y]) => !!document.elementFromPoint(x, y).closest('.trip-card'), [tripBox.x + tripBox.width / 2, tripBox.y + tripBox.height / 2]);
    check(await trips.getAttribute('aria-expanded') === 'true' && onTop
      && await page.getByRole('button', {name: /Walk through a flight delay/}).isVisible(), 'Trips opens the trip list and samples on top of the page');
    await page.keyboard.press('Escape');
    check(await page.locator('.trip-list').isHidden() && await page.evaluate(() => document.activeElement.id === 'trips-toggle'), 'Escape closes it and returns focus');
    await trips.click();
    await page.locator('.trip-list .trip-card').first().click();
    check(await page.locator('.trip-list').isHidden(), 'choosing a trip closes the list');

    const nav = page.getByRole('navigation', {name: 'Travel sections'});
    await page.mouse.wheel(0, 2500);
    await page.waitForTimeout(300);
    const box = await nav.boundingBox();
    check(Math.abs(box.y + box.height - 844) <= 1 && await nav.getByRole('button', {name: 'Itinerary', exact: true}).isVisible(), 'trip sections sit in a bottom bar that stays visible while scrolling');
    const padding = await page.locator('main.workspace').evaluate(main => parseFloat(getComputedStyle(main).paddingBottom));
    check(padding >= box.height, 'the page leaves room so the bar never covers content');
    await nav.getByRole('button', {name: 'More', exact: true}).click();
    await nav.getByRole('button', {name: 'Budget', exact: true}).click();
    await page.getByRole('heading', {name: 'Budget summary'}).waitFor();
    check(await nav.getByRole('button', {name: 'Budget', exact: true}).isHidden(), 'More opens the other sections and closes after a choice');
    await nav.getByRole('button', {name: 'AI planner', exact: true}).click();
    check(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth), 'nothing overflows sideways at 390px');
    text = await smallestText();
    check(text.smallest >= 11, 'no text at 390px is smaller than 11px (smallest ' + text.smallest + 'px in ' + text.where + ')');
    check(errors.length === 0, 'no page errors: ' + errors.join('; '));
    console.log('visual and mobile: ' + checks + ' checks passed');
  } finally {
    for (const trip of await api('list_trips').catch(() => [])) await api('delete_trip', {trip_id: trip.id}).catch(() => {});
    await browser.close();
  }
})().catch(error => { console.error(error); process.exit(1); });
