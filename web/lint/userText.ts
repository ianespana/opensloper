// An Oxlint plugin with the web's own rule (issue #156): user-visible text
// is written in src/ui/strings.ts, where each entry names the Pascal
// resourcestring that holds it, never where it is shown. As
// opensloper-make.sh check does for the Pascal, it looks where text is
// shown: an element's textContent, title, placeholder or label, a message,
// alert or question, a box's option, and a caption, hint or label field.
// A literal there with words in it is reported. A literal that is not
// shown to the user (CSS in a style element) is let through with
// "// oxlint-disable-next-line opensloper/user-text" and a reason.

// The few parts of a syntax tree the rule reads
interface Node {
  type: string;
}

// Properties whose text the user sees
const SHOWN_PROPERTIES = new Set(['textContent', 'innerText', 'title', 'placeholder', 'label', 'ariaLabel', 'alt']);
// Calls whose first argument the user reads
const MESSAGE_CALLS = new Set(['showMessage', 'alert', 'confirm', 'prompt']);
// Attributes the user sees
const SHOWN_ATTRIBUTES = new Set(['title', 'aria-label', 'placeholder', 'alt']);
// Fields of the tables that captions, hints and labels are built from
const SHOWN_FIELDS = new Set(['caption', 'hint', 'label', 'title', 'message']);

const MESSAGE = 'user-visible text goes in src/ui/strings.ts, naming its resourcestring (issue #156)';

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

function isNode(value: unknown): value is Node & Record<string, unknown> {
  return isRecord(value) && typeof value.type === 'string';
}

// The name an identifier or a member's property gives, or ''
function nameOf(node: unknown): string {
  if (!isNode(node)) {
    return '';
  }
  if (node.type === 'Identifier' && typeof node.name === 'string') {
    return node.name;
  }
  if (node.type === 'MemberExpression' && node.computed !== true) {
    return nameOf(node.property);
  }
  return '';
}

// The text a literal or template writes, without what its ${} fill in; undefined for anything else
function writtenText(node: unknown): string | undefined {
  if (!isNode(node)) {
    return undefined;
  }
  if (node.type === 'Literal' && typeof node.value === 'string') {
    return node.value;
  }
  if (node.type === 'TemplateLiteral' && Array.isArray(node.quasis)) {
    return node.quasis
      .map((quasi: unknown) =>
        isRecord(quasi) && isRecord(quasi.value) && typeof quasi.value.cooked === 'string' ? quasi.value.cooked : '',
      )
      .join(' ');
  }
  return undefined;
}

// Words: two letters together
function hasWords(node: unknown): boolean {
  const text = writtenText(node);
  return text !== undefined && /[A-Za-z]{2}/.test(text);
}

interface Context {
  report(problem: { node: Node; message: string }): void;
}

const userText = {
  meta: { type: 'problem', docs: { description: 'User-visible text belongs in src/ui/strings.ts' } },
  create(context: Context) {
    const check = (node: unknown): void => {
      if (isNode(node) && hasWords(node)) {
        context.report({ node, message: MESSAGE });
      }
    };
    return {
      AssignmentExpression(node: Record<string, unknown>): void {
        if (isNode(node.left) && node.left.type === 'MemberExpression' && SHOWN_PROPERTIES.has(nameOf(node.left))) {
          check(node.right);
        }
      },
      CallExpression(node: Record<string, unknown>): void {
        const args = Array.isArray(node.arguments) ? (node.arguments as unknown[]) : [];
        const callee = nameOf(node.callee);
        if (MESSAGE_CALLS.has(callee)) {
          check(args[0]);
        } else if (callee === 'setAttribute' && SHOWN_ATTRIBUTES.has(writtenText(args[0]) ?? '')) {
          check(args[1]);
        }
      },
      NewExpression(node: Record<string, unknown>): void {
        if (nameOf(node.callee) === 'Option' && Array.isArray(node.arguments)) {
          check((node.arguments as unknown[])[0]);
        }
      },
      Property(node: Record<string, unknown>): void {
        if (node.computed !== true && SHOWN_FIELDS.has(nameOf(node.key))) {
          check(node.value);
        }
      },
    };
  },
};

export default {
  meta: { name: 'opensloper' },
  rules: { 'user-text': userText },
};
