import assert from 'node:assert/strict';
import { test } from 'node:test';
import { endGrips, gripAt, parseEnds, type EdgeEnd } from '../src/editor/endGrips.ts';

const ENDS: EdgeEnd[] = [
  {
    edge: '3',
    end: 'start',
    line: [
      { x: 0, y: 0 },
      { x: 5, y: 0 },
      { x: 100, y: 0 },
    ],
  },
  {
    edge: '3',
    end: 'end',
    line: [
      { x: 100, y: 0 },
      { x: 0, y: 0 },
    ],
  },
];

void test('grips lie along the edge, in from its ends', () => {
  assert.deepEqual(endGrips(ENDS, 10), [
    { edge: '3', end: 'start', at: { x: 10, y: 0 } },
    { edge: '3', end: 'end', at: { x: 90, y: 0 } },
  ]);
});

void test('an edge too short for its grips has none', () => {
  assert.equal(endGrips(ENDS, 25).length, 2);
  assert.equal(endGrips(ENDS, 25.1).length, 0);
});

void test('the nearest grip is hit, but not from nearer the end itself', () => {
  assert.equal(gripAt(ENDS, { x: 12, y: 1 }, 7, 10)?.end, 'start');
  assert.equal(gripAt(ENDS, { x: 88, y: 1 }, 7, 10)?.end, 'end');
  assert.equal(gripAt(ENDS, { x: 4, y: 0 }, 7, 10), undefined);
  assert.equal(gripAt(ENDS, { x: 50, y: 0 }, 7, 10), undefined);
});

void test('the engine answer is read', () => {
  const ends = parseEnds({
    ends: [
      { edge: 3, end: 'start', line: [0, 0, 5, 0] },
      { edge: 3, end: 'middle', line: [] },
    ],
  });
  assert.equal(ends.length, 1);
  assert.deepEqual(ends[0]?.line, [
    { x: 0, y: 0 },
    { x: 5, y: 0 },
  ]);
});
