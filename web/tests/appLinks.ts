// Drives the built apps together in headless Chromium, served side by side as
// on the site: the Design app's Publish… opens the Publish app in a new tab,
// handing it the pattern as it stands, unsaved edits and all, with its
// measurement file, and Publish starts a layout for them.
import assert from 'node:assert/strict';
import { join } from 'node:path';
import { launchBrowser, serveApp, waitForData, waitForStatus, watchProblems } from './browser.ts';

const PATTERNS = '../docs/examples/skirt-block';

const { port, close } = await serveApp({ root: 'out' });
const browser = await launchBrowser();
try {
  const design = await browser.newPage();
  await design.setViewport({ width: 1240, height: 800 });
  const problems = watchProblems(design);
  await design.goto(`http://127.0.0.1:${String(port)}/design/`);
  await design.waitForSelector('body[data-ready="true"]');
  const input = await design.$('input#open-input');
  assert.ok(input !== null, 'the open input');
  await input.uploadFile(join(PATTERNS, 'skirt-darts.sloper'), join(PATTERNS, 'skirt.slm'));
  await waitForStatus(design, 'Measurements from skirt.slm');
  // An edit not saved, which Publish gets too
  const canvas = await design.$('#canvas');
  const box = await canvas?.boundingBox();
  assert.ok(box !== null && box !== undefined, 'the canvas has a place');
  await design.keyboard.press('p');
  await design.mouse.click(box.x + 30, box.y + 30);
  await waitForData(design, 'undo', 'Add point');

  const opened = browser.waitForTarget((target) => target.url().includes('/publish/'));
  await design.click('#toolbar button[title^="Lay out and print the pattern"]');
  const publish = await (await opened).page();
  assert.ok(publish !== null, 'the Publish tab');
  const publishProblems = watchProblems(publish);
  await waitForStatus(publish, 'Started a layout for skirt-darts.sloper');
  assert.ok(!publish.url().includes('handoff'), 'the address loses the handoff, so a reload does not wait');
  assert.equal(await publish.title(), '• skirt-darts — OpenSloper Publish', 'named after the pattern');

  assert.deepEqual(problems, [], 'no errors on the Design page');
  assert.deepEqual(publishProblems, [], 'no errors on the Publish page');
  console.log(
    'App links: Publish… handed the pattern and its measurements to a new Publish tab, which started a layout',
  );
} finally {
  await browser.close();
  close();
}
