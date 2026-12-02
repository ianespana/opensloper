// The box Convert Pattern Units opens, as Sloper.UI.ConvertUnits: the unit to
// convert to, and a row for each number the formulas leave open, to mark as a
// length or a number. What it says and lists is the engine's
// (editor_convert_plan), asked again after each mark, so the rows that follow
// from it fill in; Convert waits until no number is open.
import type { PatternDocument } from '../document/patternDocument.ts';
import { booleanField, recordsField, stringField, stringsField, type JsonRecord } from '../engine/replies.ts';
import { STRINGS } from './strings.ts';

// A row's role, as the engine names it; open until marked or settled
const OPEN_ROLE = 'open';
const ROLES = [OPEN_ROLE, 'length', 'number'] as const;

// What editor_convert_units takes; undefined when cancelled
export interface Conversion {
  units: string;
  marks: JsonRecord[];
}

interface Row {
  // The number, as a mark names it
  id: unknown;
  field: string;
  token: unknown;
  box: HTMLSelectElement;
  byHand: boolean;
}

export async function chooseConversion(document: PatternDocument): Promise<Conversion | undefined> {
  const plan = await document.read('editor_convert_plan', {});
  return showConvertDialog(document, plan);
}

function showConvertDialog(document: PatternDocument, plan: JsonRecord): Promise<Conversion | undefined> {
  const make = window.document.createElement.bind(window.document);
  const dialog = make('dialog');
  dialog.className = 'convert-dialog';
  const paragraph = (text: string): HTMLParagraphElement => {
    const shown = make('p');
    shown.textContent = text;
    return shown;
  };
  const heading = make('h2');
  heading.textContent = stringField(plan, 'title') ?? '';
  const target = make('select');
  target.id = 'convert-units';
  for (const unit of recordsField(plan, 'targets')) {
    target.add(new Option(stringField(unit, 'caption') ?? '', stringField(unit, 'name') ?? ''));
  }
  dialog.append(
    heading,
    paragraph(stringField(plan, 'from') ?? ''),
    target,
    paragraph(stringField(plan, 'intro') ?? ''),
  );
  const skipped = stringField(plan, 'skippedText') ?? '';
  if (skipped !== '') {
    dialog.append(paragraph(skipped));
  }
  dialog.append(paragraph(stringField(plan, 'rowsText') ?? ''));
  const captions = stringsField(plan, 'roles') ?? [];
  const list = make('div');
  list.className = 'convert-rows';
  const rows: Row[] = recordsField(plan, 'rows').map((record) => {
    const caption = make('span');
    caption.textContent = stringField(record, 'caption') ?? '';
    const box = make('select');
    ROLES.forEach((role, index) => {
      box.add(new Option(captions[index] ?? role, role));
    });
    list.append(caption, box);
    return { id: record.id, field: stringField(record, 'field') ?? '', token: record.token, box, byHand: false };
  });
  if (rows.length > 0) {
    dialog.append(list);
  }
  const buttons = make('div');
  buttons.className = 'convert-buttons';
  const convert = make('button');
  convert.type = 'button';
  convert.className = 'default';
  convert.textContent = stringField(plan, 'convert') ?? '';
  const cancel = make('button');
  cancel.type = 'button';
  cancel.textContent = STRINGS.deleteCancel;
  buttons.append(convert, cancel);
  dialog.append(buttons);

  const marks = (): JsonRecord[] =>
    rows
      .filter((row) => row.byHand)
      .map((row) => ({ id: row.id, field: row.field, token: row.token, role: row.box.value }));
  // The rows not marked by hand show what follows from the marks; only the
  // answer to the latest marks is shown
  let asked = 0;
  const follow = async (): Promise<void> => {
    asked += 1;
    const question = asked;
    const answer = await document.read('editor_convert_plan', { marks: marks() });
    if (question !== asked) {
      return;
    }
    recordsField(answer, 'rows').forEach((record, index) => {
      const row = rows[index];
      if (row !== undefined && !row.byHand) {
        row.box.value = stringField(record, 'role') ?? OPEN_ROLE;
      }
    });
    convert.disabled = booleanField(answer, 'ready') !== true;
  };
  convert.disabled = booleanField(plan, 'ready') !== true;
  for (const row of rows) {
    row.box.addEventListener('change', () => {
      // Choose… again hands the row back to what follows from the others
      row.byHand = row.box.value !== OPEN_ROLE;
      follow().catch(() => {
        convert.disabled = true;
      });
    });
  }
  let chosen: Conversion | undefined;
  convert.addEventListener('click', () => {
    chosen = { units: target.value, marks: marks() };
    dialog.close();
  });
  cancel.addEventListener('click', () => {
    dialog.close();
  });
  window.document.body.append(dialog);
  dialog.showModal();
  target.focus();
  // Escape closes it too, with nothing chosen
  return new Promise((resolve) => {
    dialog.addEventListener('close', () => {
      dialog.remove();
      resolve(chosen);
    });
  });
}
