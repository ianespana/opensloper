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

// The fill calls in Source, each with its name and how many values it is given
function fillCalls(source: string): { name: string; args: number }[] {
  return [...source.matchAll(/fill\('([^']+)'/g)].map((match) => {
    let depth = 0;
    let args = 0;
    for (let at = (match.index ?? 0) + match[0].length; at < source.length; at += 1) {
      const char = source[at];
      if (char === '(' || char === '[') {
        depth += 1;
      } else if ((char === ')' || char === ']') && depth > 0) {
        depth -= 1;
      } else if (char === ')') {
        break;
      } else if (char === ',' && depth === 0) {
        args += 1;
      } else if (char === "'" || char === '"') {
        // Skips a quoted argument, which may hold commas
        const end = source.indexOf(char, at + 1);
        at = end < 0 ? source.length : end;
      }
    }
    return { name: match[1] ?? '', args };
  });
}

// How many values a Pascal Format template takes: the highest index used, so
// a template that repeats one by index counts it once
function placeholders(template: string): number {
  let next = 0;
  let count = 0;
  for (const match of template.matchAll(/%(?:(\d+):)?(?:\.\d+)?([sdgf%])/g)) {
    if (match[2] === '%') {
      continue;
    }
    const at = match[1] === undefined ? next : Number(match[1]);
    next = at + 1;
    count = Math.max(count, next);
  }
  return count;
}

// The specifiers in Template that format() cannot fill as Pascal's Format
// would: %f (format gives significant figures, not decimals), a width (%2d,
// %-8s), a precision of 0, or a kind it does not know. %% and the forms
// format() handles are left out.
function unsupported(template: string): string[] {
  return [...template.matchAll(/%[^a-zA-Z%]*[a-zA-Z%]?/g)]
    .map((match) => match[0])
    .filter((spec) => !/^%(?:%|(?:\d+:)?(?:[sd]|(?:\.[1-9]\d*)?g))$/.test(spec));
}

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

void test('the specifiers format() cannot fill are found', () => {
  assert.deepEqual(unsupported('%s, %d, %1:s, %0:d, %g, %.4g and 100%%'), []);
  assert.deepEqual(unsupported('%.2f mm'), ['%.2f']);
  assert.deepEqual(unsupported('%f'), ['%f']);
  assert.deepEqual(unsupported('%2d of %-8s'), ['%2d', '%-8s']);
  assert.deepEqual(unsupported('%.0g'), ['%.0g']);
  assert.deepEqual(unsupported('%x and a lone % at the end %'), ['%x', '% a', '%']);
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
    const text = new Map(
      isRecord(strings)
        ? Object.entries(strings).flatMap(([name, value]) => (typeof value === 'string' ? [[name, value]] : []))
        : [],
    );
    const missing = names.filter((name) => !text.has(name.toLowerCase()));
    assert.deepEqual(missing, [], 'names the engine does not have');
    // Each template is given as many values as its text has placeholders
    const mismatched = fillCalls(source).flatMap(({ name, args }) => {
      const wanted = placeholders(text.get(name.toLowerCase()) ?? '');
      return wanted === args ? [] : [`${name}: ${String(args)} given, ${String(wanted)} wanted`];
    });
    assert.deepEqual(mismatched, [], 'templates given the wrong number of values');
    // Each template only uses what format() fills as Pascal's Format does
    const unfillable = fillCalls(source).flatMap(({ name }) => {
      const specs = unsupported(text.get(name.toLowerCase()) ?? '');
      return specs.length === 0 ? [] : [`${name}: ${specs.join(' ')}`];
    });
    assert.deepEqual(unfillable, [], 'templates with specifiers format() cannot fill');
  } finally {
    rmSync(folder, { recursive: true });
  }
});
