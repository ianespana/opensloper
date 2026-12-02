// Drives the built apps together in headless Chromium, served side by side as
// on the site: the Design app's Publish… opens the Publish app in a new tab,
// handing it the pattern as it stands, unsaved edits and all, with its
// measurement file, and Publish starts a layout for them. Edit in
// Measurements App hands the set and pattern to a new Measurements tab, which
// checks the one against the other; when it saves the set, the Design page
// takes it again. New Set starts an empty set the pattern uses at once.
import assert from 'node:assert/strict';
import { join } from 'node:path';
import {
  launchBrowser,
  queuePicks,
  serveApp,
  standInPickers,
  waitForData,
  waitForStatus,
  watchProblems,
} from './browser.ts';

const PATTERNS = '../docs/examples/skirt-block';

const { port, close } = await serveApp({ root: 'out' });
const browser = await launchBrowser();
try {
  const design = await browser.newPage();
  await design.setViewport({ width: 1240, height: 800 });
  const problems = watchProblems(design);
  // Uploads and downloads, so nothing is handed over with a file handle
  await design.evaluateOnNewDocument(() => {
    for (const name of ['showOpenFilePicker', 'showSaveFilePicker', 'showDirectoryPicker']) {
      Object.defineProperty(window, name, { value: undefined });
    }
  });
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

  // Edit in Measurements App, chosen from the box by its first letter, as a
  // key press lets the page open a tab
  await design.bringToFront();
  const measuring = browser.waitForTarget((target) => target.url().includes('/measurements/'));
  await design.focus('#measurements-box');
  await design.keyboard.press('E');
  const measurements = await (await measuring).page();
  assert.ok(measurements !== null, 'the Measurements tab');
  const measurementsProblems = watchProblems(measurements);
  await waitForStatus(measurements, 'Checking against skirt-darts.sloper');
  assert.equal(
    await measurements.$eval('#set-name', (field) => (field instanceof HTMLInputElement ? field.value : '')),
    'Tutorial',
    'the set opened',
  );
  // Its save is written to a file, which the Design page takes again
  await measurements.evaluate(standInPickers);
  await queuePicks(measurements, 'skirt.slm');
  await measurements.click('#set-name', { count: 3 });
  await measurements.keyboard.type('Linked');
  await measurements.keyboard.press('Enter');
  await waitForData(measurements, 'undo', 'Change name');
  await measurements.keyboard.down('Control');
  await measurements.keyboard.press('s');
  await measurements.keyboard.up('Control');
  await waitForStatus(measurements, 'Saved skirt.slm');
  // A tab behind another draws no frames, so waiting on it would not look again
  await design.bringToFront();
  await waitForStatus(design, 'Measurements from skirt.slm, as the Measurements app saved it');

  // New Set: an empty set named after the pattern, used at once
  await design.bringToFront();
  await design.select('#measurements-box', 'new');
  await waitForStatus(design, 'Measurements from skirt-darts.slm');

  assert.deepEqual(problems, [], 'no errors on the Design page');
  assert.deepEqual(publishProblems, [], 'no errors on the Publish page');
  assert.deepEqual(measurementsProblems, [], 'no errors on the Measurements page');
  console.log(
    'App links: Publish… started a layout in a new Publish tab; Edit in Measurements App opened the set in a new ' +
      'Measurements tab, whose save the Design page took again; New Set started an empty set',
  );
} finally {
  await browser.close();
  close();
}
