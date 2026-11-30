// Keys as the engine's tables write them, parsed as Sloper.Core.Shortcuts' ParseShortcut does
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { matchesShortcut, parseShortcut, shortcutText } from '../src/ui/shortcuts.ts';

void test('a letter', () => {
  assert.deepEqual(parseShortcut('P'), { key: 'P', mod: false, ctrl: false, shift: false, alt: false });
});

void test('modifiers', () => {
  assert.deepEqual(parseShortcut('Mod+Shift+Z'), { key: 'Z', mod: true, ctrl: false, shift: true, alt: false });
  assert.deepEqual(parseShortcut('Ctrl+Tab'), { key: 'Tab', mod: false, ctrl: true, shift: false, alt: false });
});

void test('keys by name are as the browser names them', () => {
  assert.equal(parseShortcut('Mod+Plus')?.key, '+');
  assert.equal(parseShortcut('Escape')?.key, 'Escape');
  assert.equal(parseShortcut('Left')?.key, 'ArrowLeft');
});

void test('what is not one key press', () => {
  assert.equal(parseShortcut('Arrows'), undefined);
  assert.equal(parseShortcut('Mod'), undefined);
  assert.equal(parseShortcut('A+B'), undefined);
  assert.equal(parseShortcut(''), undefined);
});

void test('keys as people read them', () => {
  assert.equal(shortcutText('Mod+Shift+Z', false), 'Ctrl+Shift+Z');
  assert.equal(shortcutText('Mod+Shift+Z', true), 'Cmd+Shift+Z');
  assert.equal(shortcutText('Mod+Plus', false), 'Ctrl++');
  assert.equal(shortcutText('Mod+Minus', false), 'Ctrl+-');
  assert.equal(shortcutText('Z', false), 'Z');
  assert.equal(shortcutText('', false), '');
});

const press = (key: string, shiftKey: boolean, ctrlKey = true): KeyboardEvent =>
  // Only what matchesShortcut reads, as Node has no KeyboardEvent
  // oxlint-disable-next-line typescript/no-unsafe-type-assertion
  ({ key, shiftKey, ctrlKey, metaKey: ctrlKey, altKey: false }) as KeyboardEvent;

void test('Plus with or without Shift, and = on its key', () => {
  const plus = parseShortcut('Mod+Plus');
  const minus = parseShortcut('Mod+Minus');
  assert.ok(plus !== undefined && minus !== undefined);
  assert.ok(matchesShortcut(press('+', false), plus), 'the number pad');
  assert.ok(matchesShortcut(press('+', true), plus), 'Shift and =');
  assert.ok(matchesShortcut(press('=', false), plus), '=');
  assert.ok(!matchesShortcut(press('=', false, false), plus), 'not typing');
  assert.ok(matchesShortcut(press('-', false), minus), 'minus');
  assert.ok(!matchesShortcut(press('-', true), minus), 'not Shift and minus');
});
