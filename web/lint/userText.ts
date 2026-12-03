// An Oxlint plugin with the web's own rule (issue #156): user-visible text
// is written in src/ui/strings.ts, where each entry names the Pascal
// resourcestring that holds it, never where it is shown. As
// opensloper-make.sh check does for the Pascal, it looks where text is
// shown: an element's textContent, title, placeholder or label, its
// innerHTML or outerHTML, a message, alert or question, a text node, a
// string given to append and the other DOM calls that add nodes, a box's
// option, and a caption, hint or label field, however its name is written.
// A literal or template there with words in it is reported, also when it
// is one part of the value: joined with +, chosen by ? : or ?? ||, or in a
// template's ${}. A literal that is not shown to the user (CSS in a style
// element) is let through with
// "// oxlint-disable-next-line opensloper/user-text" and a reason.

// The few parts of a syntax tree the rule reads
interface Node {
  type: string;
}

// Properties whose text the user sees
const SHOWN_PROPERTIES = new Set(['textContent', 'innerText', 'title', 'placeholder', 'label', 'ariaLabel', 'alt']);
// Properties whose markup the user sees, as text once the tags are taken out
const MARKUP_PROPERTIES = new Set(['innerHTML', 'outerHTML']);
// Calls whose first argument the user reads
const MESSAGE_CALLS = new Set(['showMessage', 'alert', 'confirm', 'prompt', 'createTextNode']);
// DOM calls that put each string argument on the page as text
const NODE_CALLS = new Set(['append', 'prepend', 'replaceChildren', 'before', 'after', 'replaceWith']);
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

// The string a plain literal holds, or undefined
function literalString(node: unknown): string | undefined {
  return isNode(node) && node.type === 'Literal' && typeof node.value === 'string' ? node.value : undefined;
}

// The name an identifier, a string key or a member's property gives, or '':
// el.title, el['title'], { title: … } and { 'title': … } all give 'title'
function nameOf(node: unknown): string {
  if (!isNode(node)) {
    return '';
  }
  if (node.type === 'Identifier' && typeof node.name === 'string') {
    return node.name;
  }
  if (node.type === 'MemberExpression') {
    return node.computed === true ? (literalString(node.property) ?? '') : nameOf(node.property);
  }
  return literalString(node) ?? '';
}

// The name a property's key gives, computed ({ ['title']: … }) or not
function keyName(node: Record<string, unknown>): string {
  return node.computed === true ? (literalString(node.key) ?? '') : nameOf(node.key);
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

// Markup's text: its tags and character references taken out
function markupText(markup: string): string {
  return markup.replace(/<[^>]*>/g, ' ').replace(/&#?\w+;/g, ' ');
}

// Words: two letters together, in any script, or one letter of a script
// without capitals, such as Chinese, where one character can be a word.
// A lone Latin letter (an axis 'x', a unit) is not taken for a word.
function isWords(text: string): boolean {
  return /\p{L}{2}|(?![\p{Lu}\p{Ll}\p{Script=Latin}])\p{L}/u.test(text);
}

// The parts of an expression whose value can be written text: both sides of
// + and of ?? || &&, both choices of ? :, a template's ${} and what an
// assertion or parentheses hold
function valueParts(node: Node & Record<string, unknown>): unknown[] {
  switch (node.type) {
    case 'BinaryExpression':
      return node.operator === '+' ? [node.left, node.right] : [];
    case 'LogicalExpression':
      return [node.left, node.right];
    case 'ConditionalExpression':
      return [node.consequent, node.alternate];
    case 'TemplateLiteral':
      return Array.isArray(node.expressions) ? (node.expressions as unknown[]) : [];
    case 'TSAsExpression':
    case 'TSSatisfiesExpression':
    case 'TSNonNullExpression':
    case 'TSTypeAssertion':
    case 'ParenthesizedExpression':
      return [node.expression];
    default:
      return [];
  }
}

interface Context {
  report(problem: { node: Node; message: string }): void;
}

const userText = {
  meta: { type: 'problem', docs: { description: 'User-visible text belongs in src/ui/strings.ts' } },
  create(context: Context) {
    // Reports each literal or template with words that the value can be
    // made of; markup is read without its tags
    const check = (node: unknown, markup = false): void => {
      if (!isNode(node)) {
        return;
      }
      const text = writtenText(node);
      if (text !== undefined && isWords(markup ? markupText(text) : text)) {
        context.report({ node, message: MESSAGE });
        return;
      }
      for (const part of valueParts(node)) {
        check(part, markup);
      }
    };
    return {
      AssignmentExpression(node: Record<string, unknown>): void {
        if (!isNode(node.left) || node.left.type !== 'MemberExpression') {
          return;
        }
        const name = nameOf(node.left);
        if (SHOWN_PROPERTIES.has(name)) {
          check(node.right);
        } else if (MARKUP_PROPERTIES.has(name)) {
          check(node.right, true);
        }
      },
      CallExpression(node: Record<string, unknown>): void {
        const args = Array.isArray(node.arguments) ? (node.arguments as unknown[]) : [];
        const callee = nameOf(node.callee);
        if (MESSAGE_CALLS.has(callee)) {
          check(args[0]);
        } else if (NODE_CALLS.has(callee)) {
          for (const arg of args) {
            check(arg);
          }
        } else if (callee === 'insertAdjacentText') {
          check(args[1]);
        } else if (callee === 'insertAdjacentHTML') {
          check(args[1], true);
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
        if (SHOWN_FIELDS.has(keyName(node))) {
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
