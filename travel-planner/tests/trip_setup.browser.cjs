/** Travel-style questions after creating a trip (#99): optional, saved per trip, used by the AI planner. No model calls. */
const {browserWorkspace} = require('./browser_workspace.cjs');
const assert = require('node:assert/strict');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const appUrl = process.env.TRAVEL_APP_URL || 'http://localhost:8000';
const apiUrl = process.env.TRAVEL_API_URL || 'http://localhost:8001/api/server';

(async () => {
  const browser = await chromium.launch({channel: process.env.TRAVEL_BROWSER_CHANNEL});
  const page = await browser.newPage({viewport: {width: 1440, height: 1000}});
  const workspace_key = await browserWorkspace(page);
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
  async function createTrip(title) {
    await page.getByRole('button', {name: /Plan a new trip/}).click();
    await page.getByLabel('Trip name', {exact: true}).fill(title);
    await page.getByLabel('Destination', {exact: true}).fill('Lisbon');
    await page.getByLabel('Departure date').fill('2027-03-01');
    await page.getByLabel('Return date').fill('2027-03-04');
    await page.getByRole('button', {name: /Review trip brief/}).click();
    const saving = page.waitForResponse(r => r.url().endsWith('/function/save_trip') && r.ok());
    await page.getByRole('button', {name: 'Confirm and create trip'}).click();
    return (await (await saving).json()).data.result;
  }
  const setup = page.getByRole('region', {name: 'How do you like to travel?'});
  try {
    await page.goto(appUrl);
    const trip = await createTrip('Setup questions trip');
    await setup.waitFor();
    for (const group of ['Pace', "Who's coming?", 'Budget style']) await setup.getByRole('group', {name: group}).first().waitFor();
    assert.equal(await setup.getByRole('button', {name: /Balanced/}).getAttribute('aria-pressed'), 'true');
    assert.equal((await api('trip_setup', {trip_id: trip.id})).answered, false);
    passed('a new trip opens with optional travel-style questions and nothing saved yet');

    await setup.getByRole('button', {name: /Relax/}).click();
    await setup.getByRole('button', {name: 'Family'}).click();
    await setup.getByLabel('Kids are coming').check();
    await setup.getByLabel('Bringing a pet').check();
    await setup.getByLabel('Need step-free access').check();
    await setup.getByRole('button', {name: 'Comfort'}).click();
    await setup.getByRole('button', {name: 'Comfort'}).click();
    assert.equal(await setup.getByRole('button', {name: 'Comfort'}).getAttribute('aria-pressed'), 'false');
    await setup.getByRole('button', {name: 'Budget', exact: true}).click();
    await setup.getByRole('button', {name: 'Save preferences'}).click();
    await setup.waitFor({state: 'detached'});
    await page.getByText('Travel preferences saved. The assistant will plan with them.').waitFor();
    assert.deepEqual(await api('trip_setup', {trip_id: trip.id}),
      {answered: true, travelers: 'family', children: true, pets: true, step_free: true, budget_style: 'budget',
        preferences: {pet_friendly: true, pace: 'relax'}, trip_version: (await api('trip_setup', {trip_id: trip.id})).trip_version});
    passed('answers save for this trip, and tapping a chosen option again clears it');

    const planner = page.getByRole('region', {name: 'AI planning workspace'});
    await planner.waitFor();
    await planner.getByRole('button', {name: 'Relax', exact: true}).and(page.locator('[aria-pressed=true]')).waitFor();
    await planner.getByRole('button', {name: /Pet-friendly/}).and(page.locator('[aria-pressed=true]')).waitFor();
    passed('the AI planner shows the saved pace and pet-friendly choice');

    await planner.getByRole('button', {name: 'Intense', exact: true}).click();
    await planner.getByRole('button', {name: 'Intense', exact: true}).and(page.locator('[aria-pressed=true]')).waitFor();
    await planner.getByRole('button', {name: 'Edit travel style'}).click();
    await setup.waitFor();
    await page.waitForFunction(() => document.activeElement && document.activeElement.id === 'trip-setup-title');
    assert.equal(await setup.getByRole('button', {name: 'Family'}).getAttribute('aria-pressed'), 'true');
    assert.equal(await setup.getByLabel('Need step-free access').isChecked(), true);
    assert.equal(await setup.getByRole('button', {name: /Intense/}).getAttribute('aria-pressed'), 'true');
    // A pace change made elsewhere after the form opened is not overwritten: the form reloads instead.
    const current = await api('trip_setup', {trip_id: trip.id});
    await api('assistant_save_preferences', {trip_id: trip.id, pet_friendly: true, pace: 'relax', expected_version: current.trip_version});
    await setup.getByRole('button', {name: 'Save preferences'}).click();
    await setup.getByText('Your trip changed since these questions opened.', {exact: false}).waitFor();
    assert.equal(await setup.getByRole('button', {name: /Relax/}).getAttribute('aria-pressed'), 'true');
    assert.equal((await api('trip_setup', {trip_id: trip.id})).preferences.pace, 'relax');
    await setup.getByRole('button', {name: 'Skip for now'}).click();
    await setup.waitFor({state: 'detached'});
    assert.equal((await api('trip_setup', {trip_id: trip.id})).travelers, 'family');
    passed('Edit travel style reopens the saved answers, a stale save reloads instead of overwriting, and Skip changes nothing');

    const other = await createTrip('Skipped questions trip');
    await setup.waitFor();
    await setup.getByRole('button', {name: 'Skip for now'}).click();
    await setup.waitFor({state: 'detached'});
    assert.equal((await api('trip_setup', {trip_id: other.id})).answered, false);
    assert.deepEqual((await api('assistant_state', {trip_id: other.id})).preferences, {pet_friendly: false, pace: 'balanced'});
    passed('skipping leaves the new trip on default preferences');

    await page.locator('.trip-card').filter({hasText: 'Setup questions trip'}).click();
    await page.getByRole('button', {name: /^Edit trip/}).first().click();
    await page.getByRole('button', {name: 'Save changes'}).click();
    await page.getByText('Trip saved.').waitFor();
    assert.equal(await setup.count(), 0);
    passed('editing an existing trip does not ask the questions again');

    await page.locator('.tabs').getByRole('button', {name: 'AI planner', exact: true}).click();
    await page.setViewportSize({width: 390, height: 844});
    await page.getByRole('region', {name: 'AI planning workspace'}).getByRole('button', {name: 'Edit travel style'}).click();
    await setup.waitFor();
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
    passed('the questions fit a phone screen');

    assert.deepEqual(errors, []);
    console.log(checks + ' browser checks passed');
  } finally {
    for (const trip of await api('list_trips').catch(() => [])) await api('delete_trip', {trip_id: trip.id}).catch(() => {});
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
