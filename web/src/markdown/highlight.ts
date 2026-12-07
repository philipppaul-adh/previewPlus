// Syntax highlighting for fenced code blocks (R9), with highlight.js. Loaded only for documents
// with a labelled code block, and each language only when a block uses it. The output is spans
// with hljs-* classes; markdown.css colours them from theme variables (R17), so the page needs
// no inline styles. See README for why highlight.js and not Shiki.
import hljs from 'highlight.js/lib/core';
import type { LanguageFn } from 'highlight.js';

type Loader = () => Promise<{ default: LanguageFn }>;

/** The supported languages. Every one is a separate chunk. */
export const LANGUAGES: Record<string, Loader> = {
  bash: () => import('highlight.js/lib/languages/bash'),
  c: () => import('highlight.js/lib/languages/c'),
  cpp: () => import('highlight.js/lib/languages/cpp'),
  csharp: () => import('highlight.js/lib/languages/csharp'),
  css: () => import('highlight.js/lib/languages/css'),
  dart: () => import('highlight.js/lib/languages/dart'),
  diff: () => import('highlight.js/lib/languages/diff'),
  dockerfile: () => import('highlight.js/lib/languages/dockerfile'),
  elixir: () => import('highlight.js/lib/languages/elixir'),
  go: () => import('highlight.js/lib/languages/go'),
  graphql: () => import('highlight.js/lib/languages/graphql'),
  haskell: () => import('highlight.js/lib/languages/haskell'),
  ini: () => import('highlight.js/lib/languages/ini'),
  java: () => import('highlight.js/lib/languages/java'),
  javascript: () => import('highlight.js/lib/languages/javascript'),
  json: () => import('highlight.js/lib/languages/json'),
  kotlin: () => import('highlight.js/lib/languages/kotlin'),
  lua: () => import('highlight.js/lib/languages/lua'),
  makefile: () => import('highlight.js/lib/languages/makefile'),
  markdown: () => import('highlight.js/lib/languages/markdown'),
  objectivec: () => import('highlight.js/lib/languages/objectivec'),
  perl: () => import('highlight.js/lib/languages/perl'),
  php: () => import('highlight.js/lib/languages/php'),
  plaintext: () => import('highlight.js/lib/languages/plaintext'),
  powershell: () => import('highlight.js/lib/languages/powershell'),
  python: () => import('highlight.js/lib/languages/python'),
  r: () => import('highlight.js/lib/languages/r'),
  ruby: () => import('highlight.js/lib/languages/ruby'),
  rust: () => import('highlight.js/lib/languages/rust'),
  scala: () => import('highlight.js/lib/languages/scala'),
  scss: () => import('highlight.js/lib/languages/scss'),
  shell: () => import('highlight.js/lib/languages/shell'),
  sql: () => import('highlight.js/lib/languages/sql'),
  swift: () => import('highlight.js/lib/languages/swift'),
  typescript: () => import('highlight.js/lib/languages/typescript'),
  xml: () => import('highlight.js/lib/languages/xml'),
  yaml: () => import('highlight.js/lib/languages/yaml'),
};

/**
 * Fence labels that name a language by another word. Holds every alias the languages declare
 * themselves (a test checks this), plus names other tools use, such as VS Code's `shellscript`.
 */
export const ALIASES: Record<string, string> = {
  sh: 'bash', zsh: 'bash', shellscript: 'bash',
  h: 'c',
  cc: 'cpp', 'c++': 'cpp', 'h++': 'cpp', hpp: 'cpp', hh: 'cpp', hxx: 'cpp', cxx: 'cpp',
  cs: 'csharp', 'c#': 'csharp',
  patch: 'diff',
  docker: 'dockerfile',
  ex: 'elixir', exs: 'elixir',
  golang: 'go',
  gql: 'graphql',
  hs: 'haskell',
  toml: 'ini',
  jsp: 'java',
  js: 'javascript', jsx: 'javascript', mjs: 'javascript', cjs: 'javascript',
  jsonc: 'json', json5: 'json',
  kt: 'kotlin', kts: 'kotlin', ktm: 'kotlin', ktx: 'kotlin',
  pluto: 'lua',
  mk: 'makefile', mak: 'makefile', make: 'makefile',
  md: 'markdown', mkdown: 'markdown', mkd: 'markdown',
  mm: 'objectivec', objc: 'objectivec', 'obj-c': 'objectivec', 'obj-c++': 'objectivec',
  'objective-c': 'objectivec', 'objective-c++': 'objectivec',
  pl: 'perl', pm: 'perl',
  text: 'plaintext', txt: 'plaintext',
  pwsh: 'powershell', ps: 'powershell', ps1: 'powershell',
  py: 'python', gyp: 'python', ipython: 'python',
  rb: 'ruby', gemspec: 'ruby', podspec: 'ruby', thor: 'ruby', irb: 'ruby',
  rs: 'rust',
  console: 'shell', shellsession: 'shell', terminal: 'shell',
  ts: 'typescript', tsx: 'typescript', mts: 'typescript', cts: 'typescript',
  html: 'xml', xhtml: 'xml', rss: 'xml', atom: 'xml', xjb: 'xml', xsd: 'xml', xsl: 'xml',
  plist: 'xml', wsf: 'xml', svg: 'xml',
  yml: 'yaml',
};

/** Languages another one embeds: HTML's <style> and <script>, the commands in a shell session. */
export const EMBEDS: Record<string, string[]> = {
  xml: ['css', 'javascript'],
  markdown: ['xml'],
  shell: ['bash'],
  php: ['xml'],
};

/** The language a fence label names, or undefined if it is not supported. */
export function resolveLanguage(label: string): string | undefined {
  const name = label.toLowerCase();
  if (Object.hasOwn(LANGUAGES, name)) return name;
  return Object.hasOwn(ALIASES, name) ? ALIASES[name] : undefined;
}

/** Registers the languages these labels name, with what they embed. Unknown labels are skipped. */
export async function loadLanguages(labels: Iterable<string>): Promise<void> {
  const wanted = new Set<string>();
  const add = (name: string): void => {
    if (wanted.has(name)) return;
    wanted.add(name);
    for (const embedded of EMBEDS[name] ?? []) add(embedded);
  };
  for (const label of labels) {
    const name = resolveLanguage(label);
    if (name) add(name);
  }
  await Promise.all([...wanted].filter((name) => !hljs.getLanguage(name)).map(async (name) => {
    const module = await LANGUAGES[name]();
    hljs.registerLanguage(name, module.default);
  }));
}

/** Whether every language these labels name, with what it embeds, is registered already. */
export function allLoaded(labels: Iterable<string>): boolean {
  for (const label of labels) {
    const name = resolveLanguage(label);
    if (!name) continue;
    if (!hljs.getLanguage(name) || (EMBEDS[name] ?? []).some((embedded) => !hljs.getLanguage(embedded))) return false;
  }
  return true;
}

/** Code beyond this many characters per document stays plain, so a huge file renders quickly. */
export const DEFAULT_BUDGET = 1_000_000;

/**
 * A markdown-it `highlight` function for one render. Returns '' (escaped plain text) for
 * unknown or unloaded languages, once the budget is spent, and if highlight.js fails.
 */
export function highlighter(budget = DEFAULT_BUDGET): (code: string, label: string) => string {
  let left = budget;
  return (code, label) => {
    const name = resolveLanguage(label);
    if (!name || !hljs.getLanguage(name) || code.length > left) return '';
    left -= code.length;
    try {
      return hljs.highlight(code, { language: name, ignoreIllegals: true }).value;
    } catch {
      return '';
    }
  };
}

/**
 * Colours the code blocks already on the page, for a first render that did not wait for the
 * languages to load. The result equals colouring during rendering: the block's text is the
 * fence's content, and markdown-it put the label in the class. Returns the blocks coloured.
 */
export function highlightBlocks(root: ParentNode, budget = DEFAULT_BUDGET): number {
  const colour = highlighter(budget);
  let count = 0;
  for (const code of root.querySelectorAll<HTMLElement>('pre > code[class^="language-"]')) {
    const label = code.className.slice('language-'.length).split(/\s+/)[0] ?? '';
    const html = colour(code.textContent ?? '', label);
    if (!html) continue;
    code.innerHTML = html; // highlight.js escapes the code; the policy blocks script regardless
    count++;
  }
  return count;
}
