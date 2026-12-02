// The web apps' text (issue #156): Pascal's Format as the templates use it,
// and every resourcestring strings.ts names is one the engine has
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { isRecord } from '../src/engine/replies.ts';
import { fill, format } from '../src/ui/strings.ts';

const SERVE_WASM = new URL('../engine/out/engine_serve.wasm', import.meta.url);

void test('%s and %d in turn', () => {
  assert.equal(format('Problems: %d, %d stop printing', [3, 1]), 'Problems: 3, 1 stop printing');
  assert.equal(format('Started a layout for %s', ['skirt.sloper']), 'Started a layout for skirt.sloper');
  assert.equal(format('%d pieces', [2.7]), '2 pieces');
});

void test('by index, to a precision, and a percent sign', () => {
  assert.equal(format('%1:s before %0:s', ['b', 'a']), 'a before b');
  assert.equal(format('%0:s, then %s', ['a', 'b']), 'a, then b');
  assert.equal(format('%.4g mm', [12.34567]), '12.35 mm');
  assert.equal(format('100%% and %s', ['more']), '100% and more');
});

void test('a missing argument leaves its specifier', () => {
  assert.equal(format('%s and %s', ['one']), 'one and %s');
});

void test('a name the engine has not given stays as it is', () => {
  assert.equal(fill('Sloper.Unknown.rsNothing', 1), 'Sloper.Unknown.rsNothing');
});

void test('every resourcestring strings.ts names is in the engine', { skip: !existsSync(SERVE_WASM) }, () => {
  const source = readFileSync(new URL('../src/ui/strings.ts', import.meta.url), 'utf8');
  const names = [...source.matchAll(/'(Sloper(?:\.\w+)+\.rs\w+)'/g)].map((match) => match[1] ?? '');
  assert.ok(names.length > 0, 'strings.ts names resourcestrings');
  const folder = mkdtempSync(join(tmpdir(), 'opensloper-strings-'));
  try {
    const run = spawnSync(
      process.execPath,
      ['--no-warnings', new URL('../engine/run.mjs', import.meta.url).pathname, folder],
      { input: `${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'editor_strings' })}\n`, encoding: 'utf8' },
    );
    const reply: unknown = JSON.parse(run.stdout.split('\n')[0] ?? '');
    const result = isRecord(reply) ? reply.result : undefined;
    const strings = isRecord(result) ? result.strings : undefined;
    const known = new Set(isRecord(strings) ? Object.keys(strings) : []);
    const missing = names.filter((name) => !known.has(name.toLowerCase()));
    assert.deepEqual(missing, [], 'names the engine does not have');
  } finally {
    rmSync(folder, { recursive: true });
  }
});
