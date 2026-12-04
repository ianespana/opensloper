// The canvas's right-click menu (issue #283), as the desktop's: the commands
// that fit what is selected, Change Point To, and Select Here and Connected
// to pick an object. What it holds is the engine's (editor_context_menu,
// Sloper.Editor.ContextMenu); this draws it and says which entry was chosen.
import { idField, idsField, recordsField, stringField, type JsonRecord } from '../engine/replies.ts';
import { STRINGS } from './strings.ts';

// One command, as editor_context_menu gives it: action is selectionCommand,
// changePoint, transform, pieceView, cut, copy, paste or delete, and name
// the command as the method that runs it takes it
export interface ContextItem {
  action: string;
  group: string;
  name: string;
  caption: string;
  icon: string;
}

export interface ContextPick {
  id: string;
  caption: string;
}

export interface ContextMenuModel {
  // What the commands act on, selected before the menu shows
  selection: string[];
  items: ContextItem[];
  here: ContextPick[];
  connected: ContextPick[];
}

export interface ContextMenuChoice {
  // Runs a command on the selection
  run(item: ContextItem): void;
  // Selects one object, from Select Here or Connected
  pick(id: string): void;
}

const CHANGE_POINT = 'changePoint';

export function parseContextMenu(answer: JsonRecord): ContextMenuModel {
  const picks = (name: string): ContextPick[] =>
    recordsField(answer, name).flatMap((pick) => {
      const id = idField(pick, 'id');
      return id === undefined ? [] : [{ id, caption: stringField(pick, 'caption') ?? id }];
    });
  return {
    selection: idsField(answer, 'selection'),
    items: recordsField(answer, 'items').map((item) => ({
      action: stringField(item, 'action') ?? '',
      group: stringField(item, 'group') ?? '',
      name: stringField(item, 'name') ?? '',
      caption: stringField(item, 'caption') ?? '',
      icon: stringField(item, 'icon') ?? '',
    })),
    here: picks('here'),
    connected: picks('connected'),
  };
}

// The menu open, if any: a new right-click or a choice closes it
let open: { close: () => void } | undefined;

export function closeContextMenu(): void {
  open?.close();
}

// Shows Menu at a place in the page, unless it has nothing to offer
export function showContextMenu(
  menu: ContextMenuModel,
  clientX: number,
  clientY: number,
  choice: ContextMenuChoice,
): void {
  closeContextMenu();
  const make = window.document.createElement.bind(window.document);
  const root = list();
  const close = (): void => {
    root.remove();
    window.removeEventListener('pointerdown', outside, true);
    window.removeEventListener('keydown', key, true);
    window.removeEventListener('blur', close);
    window.removeEventListener('resize', close);
    open = undefined;
  };
  const outside = (event: PointerEvent): void => {
    if (!(event.target instanceof Node) || !root.contains(event.target)) {
      close();
    }
  };
  const key = (event: KeyboardEvent): void => {
    if (event.key === 'Escape') {
      event.preventDefault();
      event.stopPropagation();
      close();
    } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      event.stopPropagation();
      moveFocus(event.key === 'ArrowUp');
    }
  };

  function list(): HTMLUListElement {
    const element = make('ul');
    element.className = 'context-menu';
    element.setAttribute('role', 'menu');
    return element;
  }

  // An entry without an icon keeps its place, so the captions line up
  function iconOf(icon: string): HTMLElement {
    if (icon === '') {
      const blank = make('span');
      blank.className = 'no-icon';
      return blank;
    }
    const image = make('img');
    image.alt = '';
    image.src = `icons/${icon}.svg`;
    return image;
  }

  function entry(into: HTMLUListElement, caption: string, icon: string, action: () => void): void {
    const item = make('li');
    const button = make('button');
    button.type = 'button';
    button.setAttribute('role', 'menuitem');
    const image = iconOf(icon);
    const label = make('span');
    label.textContent = caption;
    button.append(image, label);
    button.addEventListener('click', () => {
      close();
      action();
    });
    item.append(button);
    into.append(item);
  }

  function divider(into: HTMLUListElement): void {
    const item = make('li');
    item.className = 'divider';
    item.setAttribute('role', 'separator');
    into.append(item);
  }

  // A submenu opens beside its entry on hover, or on a click or tap
  function submenu(into: HTMLUListElement, caption: string): HTMLUListElement {
    const item = make('li');
    item.className = 'submenu';
    const button = make('button');
    button.type = 'button';
    button.setAttribute('role', 'menuitem');
    button.setAttribute('aria-haspopup', 'menu');
    const image = iconOf('');
    const label = make('span');
    label.textContent = caption;
    button.append(image, label);
    const inner = list();
    button.addEventListener('click', () => {
      for (const other of into.querySelectorAll(':scope > li.submenu.opened')) {
        if (other !== item) {
          other.classList.remove('opened');
        }
      }
      item.classList.toggle('opened');
      if (item.classList.contains('opened')) {
        inner.querySelector('button')?.focus();
      }
    });
    item.append(button, inner);
    into.append(item);
    return inner;
  }

  function picks(caption: string, objects: readonly ContextPick[]): void {
    const inner = submenu(root, caption);
    for (const pick of objects) {
      entry(inner, pick.caption, '', () => {
        choice.pick(pick.id);
      });
    }
  }

  function moveFocus(up: boolean): void {
    const active = window.document.activeElement;
    const within = active instanceof HTMLElement ? active.closest('ul') : null;
    const menuList = within !== null && root.contains(within) ? within : root;
    const buttons = [...menuList.querySelectorAll<HTMLButtonElement>(':scope > li > button')];
    const at = buttons.findIndex((button) => button === active);
    const next = at < 0 ? (up ? buttons.length - 1 : 0) : (at + (up ? -1 : 1) + buttons.length) % buttons.length;
    buttons[next]?.focus();
  }

  let group: string | undefined;
  let changePoint: HTMLUListElement | undefined;
  for (const item of menu.items) {
    if (item.group !== group && group !== undefined) {
      divider(root);
    }
    group = item.group;
    if (item.action === CHANGE_POINT) {
      changePoint ??= submenu(root, STRINGS.contextChangeTo);
      entry(changePoint, item.caption, item.icon, () => {
        choice.run(item);
      });
    } else {
      entry(root, item.caption, item.icon, () => {
        choice.run(item);
      });
    }
  }
  // Select Here only when there is more than one to choose from
  const pickLists = menu.here.length > 1 || menu.connected.length > 0;
  if (pickLists && root.childElementCount > 0) {
    divider(root);
  }
  if (menu.here.length > 1) {
    picks(STRINGS.contextSelectHere, menu.here);
  }
  if (menu.connected.length > 0) {
    picks(STRINGS.contextConnected, menu.connected);
  }
  if (root.childElementCount === 0) {
    return;
  }
  window.document.body.append(root);
  // Kept inside the window, as a desktop menu is
  const width = root.offsetWidth;
  const height = root.offsetHeight;
  root.style.left = `${Math.max(0, Math.min(clientX, window.innerWidth - width))}px`;
  root.style.top = `${Math.max(0, Math.min(clientY, window.innerHeight - height))}px`;
  root.classList.toggle('open-left', clientX + 2 * width > window.innerWidth);
  window.addEventListener('pointerdown', outside, true);
  window.addEventListener('keydown', key, true);
  window.addEventListener('blur', close);
  window.addEventListener('resize', close);
  open = { close };
  // The menu takes the keys, without marking an entry the pointer is not on
  root.tabIndex = -1;
  root.focus();
}
