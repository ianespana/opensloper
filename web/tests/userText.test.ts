// The opensloper/user-text lint rule (issue #156): Oxlint runs it on a file
// of cases, and each line marked "// reported" must be reported, no other
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { test } from 'node:test';

const CASES = `declare const el: HTMLElement;
declare const name: string;
declare const flag: boolean;
declare function showMessage(text: string): void;
el.textContent = 'Save the pattern'; // reported
el.textContent = \`Open \${name}\`; // reported
el.textContent = 'Pieces: ' + name; // reported
el.textContent = flag ? 'Yes please' : 'No thanks'; // reported
el.textContent = name ?? 'Default name'; // reported
el.textContent = name || \`\${flag ? 'Shown' : ''}\`; // reported
el.textContent = ('Wrapped text' as string); // reported
el['title'] = 'Computed tip'; // reported
const quoted = { 'caption': 'Quoted key' }; // reported
const computed = { ['hint']: 'Computed key' }; // reported
el.innerHTML = '<b>Bold text</b>'; // reported
el.outerHTML = '<p>Paragraph</p>'; // reported
el.append('Save file'); // reported
el.replaceChildren(name, ' ', 'More words'); // reported
el.before('Before it'); // reported
el.insertAdjacentText('beforeend', 'Added text'); // reported
el.insertAdjacentHTML('beforeend', '<i>Added</i>'); // reported
el.append(document.createTextNode('Some text')); // reported
el.setAttribute('aria-label', 'Close'); // reported
showMessage('Something failed'); // reported
el.title = 'Größe'; // reported
el.title = '保存'; // reported
el.title = '存'; // reported
el.title = 'Да'; // reported
el.textContent = '';
el.textContent = name;
el.textContent = '12 / ' + name;
el.textContent = 'x';
el.textContent = flag ? '+' : '−';
el.innerHTML = '<div class="row"></div>';
el.innerHTML = '&nbsp;';
el.append(' ', name);
el.setAttribute('class', 'tool button');
el.dataset['kind'] = 'point line';
const plain = { kind: 'Not shown' };
void quoted, computed, plain;
`;

// The lines of Source that Oxlint reports with the rule alone
function reportedLines(source: string): Set<number> {
  const folder = mkdtempSync(join(tmpdir(), 'user-text-'));
  try {
    writeFileSync(join(folder, 'cases.ts'), source);
    writeFileSync(
      join(folder, '.oxlintrc.json'),
      JSON.stringify({
        plugins: [],
        categories: {},
        jsPlugins: [resolve('lint/userText.ts')],
        rules: { 'opensloper/user-text': 'error' },
      }),
    );
    const run = spawnSync(
      process.execPath,
      [resolve('node_modules/oxlint/bin/oxlint'), '-c', '.oxlintrc.json', '--format', 'unix', 'cases.ts'],
      { cwd: folder, encoding: 'utf8' },
    );
    const lines = [...run.stdout.matchAll(/^cases\.ts:(\d+):\d+: .*user-text/gm)].map((match) => Number(match[1]));
    assert.ok(run.status === 0 || lines.length > 0, `oxlint failed: ${run.stdout}${run.stderr}`);
    return new Set(lines);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
}

void test('user-text reports shown literals with words, however they are written', () => {
  const marked = CASES.split('\n')
    .map((line, index) => (line.endsWith('// reported') ? index + 1 : 0))
    .filter((line) => line > 0);
  assert.deepEqual(reportedLines(CASES), new Set(marked));
});
