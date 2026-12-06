const {randomUUID} = require('node:crypto');

// In UI tests the API fixture client and the browser represent the same visitor.
// The first-run guide is dismissed unless a test asks to see it.
async function browserWorkspace(page, key = randomUUID(), {firstRunGuide = false} = {}) {
  await page.addInitScript(([value, guide]) => {
    localStorage.setItem('jacroam.private-workspace.v1', value);
    if (!guide) localStorage.setItem('jacroam.first-run-guide.v1', 'dismissed');
  }, [key, firstRunGuide]);
  return key;
}

module.exports = {browserWorkspace};
