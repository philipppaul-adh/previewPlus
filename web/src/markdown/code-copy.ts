// A Copy button on code blocks. One button serves every block: it moves to the block under the
// pointer, so a 5 MB file with thousands of blocks gets no extra elements, and the document's
// own markup stays as rendered.
import { copy, flash } from './clipboard.ts';

/** Terminal sessions: lines starting with a prompt are commands, the rest is output. */
const SESSION_LABELS = new Set(['console', 'shellsession', 'terminal', 'shell']);
const PROMPT = /^(?:\$|%) /;
const CONTINUATION_PROMPT = /^> /;

/** Where a command stands after a line: inside a quote, inside a heredoc, or neither. */
type ShellState = { quote: string; heredoc: string };

/**
 * Reads one line of a command and returns whether the command goes on to the next line: an open
 * quote, an open heredoc, or a line ending in `\`, a pipe, `&&` or `||`. Updates `state`.
 */
function carriesOn(line: string, state: ShellState): boolean {
  if (state.heredoc) {
    if (line.trim() === state.heredoc) state.heredoc = '';
    return state.heredoc !== '';
  }
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (state.quote) {
      if (ch === '\\' && state.quote === '"') i++;
      else if (ch === state.quote) state.quote = '';
    } else if (ch === '\\') {
      i++;
    } else if (ch === "'" || ch === '"') {
      state.quote = ch;
    } else if (ch === '#' && (i === 0 || /\s/.test(line[i - 1]))) {
      break; // a comment
    }
  }
  if (state.quote) return true;
  const heredoc = /<<-?\s*['"]?(\w+)['"]?/.exec(line);
  if (heredoc) {
    state.heredoc = heredoc[1];
    return true;
  }
  return /(?:\\|\||&&)\s*$/.test(line);
}

/** Whether a single command line goes on to the next line. */
export function leavesCommandOpen(line: string): boolean {
  return carriesOn(line, { quote: '', heredoc: '' });
}

export type Copyable = { text: string; commands: boolean };

/** The commands of a terminal session, without prompts or output; null if it has no prompts. */
function sessionCommands(lines: string[]): string[] | null {
  const kept: string[] = [];
  let state: ShellState = { quote: '', heredoc: '' };
  let open = false; // the last kept line goes on to the next one
  for (const line of lines) {
    if (open) {
      // A continuation, written with the shell's "> " prompt (which a terminal also shows inside
      // quotes and heredocs) or just indented.
      const text = line.replace(CONTINUATION_PROMPT, '');
      kept.push(text);
      open = carriesOn(text, state);
    } else if (PROMPT.test(line)) {
      state = { quote: '', heredoc: '' };
      const text = line.replace(PROMPT, '');
      kept.push(text);
      open = carriesOn(text, state);
    }
    // anything else is output
  }
  return kept.length > 0 ? kept : null;
}

/**
 * What the button copies for a block with this text and fence label. Terminal sessions give their
 * commands without prompts or output, keeping the continuation lines of multi-line commands; a
 * shell block whose every line starts with `$ ` loses the `$ `. Everything else is copied as
 * written, without the fence's final newline.
 */
export function copyable(code: string, label: string): Copyable {
  const text = code.replace(/\n$/, '');
  const lines = text.split('\n');
  const commands = SESSION_LABELS.has(label.toLowerCase()) ? sessionCommands(lines) : null;
  if (commands) return { text: commands.join('\n'), commands: true };
  const filled = lines.filter((line) => line.trim() !== '');
  if (filled.length > 0 && filled.every((line) => line.startsWith('$ '))) {
    return { text: lines.map((line) => line.replace(/^\$ /, '')).join('\n'), commands: true };
  }
  return { text, commands: false };
}

function labelOf(code: Element): string {
  const match = /(?:^|\s)language-(\S+)/.exec(code.className);
  return match ? match[1] : '';
}

export function installCodeCopy(root: HTMLElement): void {
  let button: HTMLButtonElement | null = null;
  let block: HTMLPreElement | null = null;

  const place = (pre: HTMLPreElement) => {
    if (!button) {
      button = document.createElement('button');
      button.type = 'button';
      button.className = 'pp-code-copy';
      button.addEventListener('mousedown', (event) => event.preventDefault()); // keep focus on the page
      button.addEventListener('click', onClick);
      document.body.append(button);
    }
    block = pre;
    const code = pre.querySelector('code');
    const commands = code ? copyable(code.textContent ?? '', labelOf(code)).commands : false;
    button.textContent = commands ? 'Copy commands' : 'Copy';
    const box = pre.getBoundingClientRect();
    button.style.top = `${Math.round(box.top + scrollY + 6)}px`;
    button.style.left = `${Math.round(box.right + scrollX - 6)}px`;
    button.hidden = false;
  };

  const onClick = () => {
    const code = block?.querySelector('code');
    if (!code || !button) return;
    const { text } = copyable(code.textContent ?? '', labelOf(code));
    copy.text(text);
    flash(button, 'Copied');
  };

  root.addEventListener('mouseover', (event) => {
    const pre = (event.target as Element | null)?.closest?.<HTMLPreElement>('pre');
    if (pre && pre !== block && root.contains(pre) && pre.querySelector('code')) place(pre);
  });
  // Hide the button when the pointer leaves code and the button.
  document.addEventListener('mousemove', (event) => {
    if (!button || button.hidden) return;
    const over = event.target as Element | null;
    if (over === button || (block && block.contains(over))) return;
    button.hidden = true;
    block = null;
  }, { passive: true });
  // Follow the block when the layout moves it: window size, zoom, full width, the sidebar.
  const reposition = () => {
    if (block && button && !button.hidden && block.isConnected) place(block);
  };
  addEventListener('resize', reposition);
  new ResizeObserver(reposition).observe(root);
  // After a re-render the old block is gone.
  new MutationObserver(() => {
    if (block && !block.isConnected && button) {
      button.hidden = true;
      block = null;
    }
  }).observe(root, { childList: true });
}
