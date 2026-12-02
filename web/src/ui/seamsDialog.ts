// The box Suggest Seams opens, as Sloper.UI.SuggestSeams: the pairs of edges
// that look sewn together, none ticked, each worded as the engine gives it
// (editor_seam_suggestions); Add Seams passes the ticked ones back.
import type { JsonRecord } from '../engine/replies.ts';
import { stringField } from '../engine/replies.ts';
import { STRINGS } from './strings.ts';

// The pairs ticked, as editor_add_seams takes them; undefined when cancelled
export function chooseSeams(title: string, suggestions: readonly JsonRecord[]): Promise<JsonRecord[] | undefined> {
  const make = window.document.createElement.bind(window.document);
  const dialog = make('dialog');
  dialog.className = 'seams-dialog';
  const heading = make('h2');
  heading.textContent = title;
  const list = make('div');
  list.className = 'seams-list';
  const boxes = suggestions.map((suggestion) => {
    const label = make('label');
    const box = make('input');
    box.type = 'checkbox';
    label.append(box, stringField(suggestion, 'caption') ?? '');
    list.append(label);
    return box;
  });
  const buttons = make('div');
  buttons.className = 'seams-buttons';
  const add = make('button');
  add.type = 'button';
  add.className = 'default';
  add.textContent = STRINGS.addSeams;
  add.disabled = true;
  const cancel = make('button');
  cancel.type = 'button';
  cancel.textContent = STRINGS.deleteCancel;
  buttons.append(add, cancel);
  list.addEventListener('change', () => {
    add.disabled = !boxes.some((box) => box.checked);
  });
  let chosen: JsonRecord[] | undefined;
  add.addEventListener('click', () => {
    chosen = suggestions
      .filter((_suggestion, index) => boxes[index]?.checked === true)
      .map((suggestion) => ({ sideA: suggestion.sideA, sideB: suggestion.sideB }));
    dialog.close();
  });
  cancel.addEventListener('click', () => {
    dialog.close();
  });
  dialog.append(heading, list, buttons);
  window.document.body.append(dialog);
  dialog.showModal();
  boxes[0]?.focus();
  // Escape closes it too, with nothing chosen
  return new Promise((resolve) => {
    dialog.addEventListener('close', () => {
      dialog.remove();
      resolve(chosen);
    });
  });
}
