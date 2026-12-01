// The box that asks what to do with the users of an object being deleted, as
// Sloper.UI.DeleteDialog: delete them too, detach them, or cancel. What it
// says is the engine's (editor_delete_plan).
import type { PatternDocument } from '../document/patternDocument.ts';
import { booleanField, isRecord, stringField, type JsonRecord } from '../engine/replies.ts';
import { STRINGS } from './strings.ts';

// What editor_delete and editor_variable_delete take as inUse
export type InUseChoice = 'refuse' | 'delete' | 'detach';

// Asks nothing, with 'refuse', when there is no choice to make; undefined
// when the user cancels
export async function askDelete(
  document: PatternDocument,
  selection: readonly unknown[],
): Promise<InUseChoice | undefined> {
  const plan = await document.read('editor_delete_plan', { selection: [...selection] });
  return booleanField(plan, 'inUse') === true ? showDeleteDialog(plan) : 'refuse';
}

function showDeleteDialog(plan: JsonRecord): Promise<InUseChoice | undefined> {
  const make = window.document.createElement.bind(window.document);
  const dialog = make('dialog');
  dialog.className = 'delete-dialog';
  const title = make('h2');
  title.textContent = STRINGS.deleteTitle;
  const question = make('p');
  question.textContent = stringField(plan, 'question') ?? '';
  const options = make('div');
  options.className = 'delete-options';
  let chosen: InUseChoice | undefined;
  const addOption = (caption: string, choice: 'delete' | 'detach'): void => {
    const option = plan[choice];
    const refusal = isRecord(option) ? (stringField(option, 'refusal') ?? '') : '';
    const button = make('button');
    button.type = 'button';
    button.textContent = caption;
    button.disabled = refusal !== '';
    button.dataset.choice = choice;
    button.addEventListener('click', () => {
      chosen = choice;
      dialog.close();
    });
    const text = make('p');
    text.textContent = refusal !== '' || !isRecord(option) ? refusal : (stringField(option, 'text') ?? '');
    options.append(button, text);
  };
  addOption(STRINGS.deleteAll, 'delete');
  addOption(STRINGS.deleteDetach, 'detach');
  const cancel = make('button');
  cancel.type = 'button';
  cancel.textContent = STRINGS.deleteCancel;
  cancel.className = 'default';
  cancel.addEventListener('click', () => {
    dialog.close();
  });
  options.append(cancel);
  dialog.append(title, question, options);
  window.document.body.append(dialog);
  dialog.showModal();
  cancel.focus();
  // Escape closes it too, with nothing chosen
  return new Promise((resolve) => {
    dialog.addEventListener('close', () => {
      dialog.remove();
      resolve(chosen);
    });
  });
}
