// The box File > New opens while the web has no Preferences: the new
// pattern's unit, preset to the open pattern's. Its texts and units are
// editor_tables' newPattern; it looks as the Convert Pattern Units box does.
import type { NewPatternInfo } from '../editor/scene.ts';
import { STRINGS } from './strings.ts';

// The unit chosen, as editor_new takes it; undefined when cancelled
export function chooseNewUnit(info: NewPatternInfo, current: string): Promise<string | undefined> {
  const make = window.document.createElement.bind(window.document);
  const dialog = make('dialog');
  dialog.className = 'convert-dialog new-pattern';
  const heading = make('h2');
  heading.textContent = info.title;
  const label = make('label');
  label.className = 'new-unit';
  const box = make('select');
  box.id = 'new-units';
  for (const unit of info.units) {
    box.add(new Option(unit.caption, unit.name, false, unit.name === current));
  }
  label.append(info.unit, box);
  const buttons = make('div');
  buttons.className = 'convert-buttons';
  const create = make('button');
  create.type = 'button';
  create.className = 'default';
  create.textContent = info.create;
  const cancel = make('button');
  cancel.type = 'button';
  cancel.textContent = STRINGS.deleteCancel;
  buttons.append(create, cancel);
  dialog.append(heading, label, buttons);
  let chosen: string | undefined;
  create.addEventListener('click', () => {
    chosen = box.value;
    dialog.close();
  });
  cancel.addEventListener('click', () => {
    dialog.close();
  });
  window.document.body.append(dialog);
  dialog.showModal();
  box.focus();
  // Escape closes it too, with nothing chosen
  return new Promise((resolve) => {
    dialog.addEventListener('close', () => {
      dialog.remove();
      resolve(chosen);
    });
  });
}
