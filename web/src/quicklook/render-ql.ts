// Markdown to HTML for the Quick Look extension. Runs in JavaScriptCore (no DOM, no fetch, no
// dynamic import), because Quick Look shows data-based HTML previews without running script.
// Bundled as one IIFE that sets `globalThis.previewPlusQuickLook`.
import hljs from 'highlight.js/lib/core';
import type { LanguageFn } from 'highlight.js';
import bash from 'highlight.js/lib/languages/bash';
import c from 'highlight.js/lib/languages/c';
import cpp from 'highlight.js/lib/languages/cpp';
import csharp from 'highlight.js/lib/languages/csharp';
import css from 'highlight.js/lib/languages/css';
import dart from 'highlight.js/lib/languages/dart';
import diff from 'highlight.js/lib/languages/diff';
import dockerfile from 'highlight.js/lib/languages/dockerfile';
import elixir from 'highlight.js/lib/languages/elixir';
import go from 'highlight.js/lib/languages/go';
import graphql from 'highlight.js/lib/languages/graphql';
import haskell from 'highlight.js/lib/languages/haskell';
import ini from 'highlight.js/lib/languages/ini';
import java from 'highlight.js/lib/languages/java';
import javascript from 'highlight.js/lib/languages/javascript';
import json from 'highlight.js/lib/languages/json';
import kotlin from 'highlight.js/lib/languages/kotlin';
import lua from 'highlight.js/lib/languages/lua';
import makefile from 'highlight.js/lib/languages/makefile';
import markdown from 'highlight.js/lib/languages/markdown';
import objectivec from 'highlight.js/lib/languages/objectivec';
import perl from 'highlight.js/lib/languages/perl';
import php from 'highlight.js/lib/languages/php';
import plaintext from 'highlight.js/lib/languages/plaintext';
import powershell from 'highlight.js/lib/languages/powershell';
import python from 'highlight.js/lib/languages/python';
import r from 'highlight.js/lib/languages/r';
import ruby from 'highlight.js/lib/languages/ruby';
import rust from 'highlight.js/lib/languages/rust';
import scala from 'highlight.js/lib/languages/scala';
import scss from 'highlight.js/lib/languages/scss';
import shell from 'highlight.js/lib/languages/shell';
import sql from 'highlight.js/lib/languages/sql';
import swift from 'highlight.js/lib/languages/swift';
import typescript from 'highlight.js/lib/languages/typescript';
import xml from 'highlight.js/lib/languages/xml';
import yaml from 'highlight.js/lib/languages/yaml';
import { codeLanguages, createMarkdown, parse, renderParsed } from '../markdown/render.ts';
import { EMBEDS, LANGUAGES, highlighter, resolveLanguage } from '../markdown/highlight.ts';

/** The app's languages (highlight.ts), imported statically so registering needs no promise. */
const STATIC: Record<string, LanguageFn> = {
  bash, c, cpp, csharp, css, dart, diff, dockerfile, elixir, go, graphql, haskell, ini, java,
  javascript, json, kotlin, lua, makefile, markdown, objectivec, perl, php, plaintext, powershell,
  python, r, ruby, rust, scala, scss, shell, sql, swift, typescript, xml, yaml,
};

/** Returns the attachment id (`cid:` URL without the scheme) for a relative image path, or null. */
export type ResolveImage = (path: string) => string | null | undefined;

type Env = { images?: Map<string, string | null>; resolveImage?: ResolveImage };

const RESOURCE = 'viewer://resource/';
const md = createMarkdown();

// images.ts points local images at viewer://resource/<path>, which Quick Look cannot load. Ask
// the host for an attachment instead; a path it refuses (unreadable, outside the folder, not an
// image) becomes the same placeholder as a blocked image.
const viewerImage = md.renderer.rules.image!;
md.renderer.rules.image = (tokens, idx, options, rawEnv, self) => {
  const html = viewerImage(tokens, idx, options, rawEnv, self);
  const env = (rawEnv ?? {}) as Env;
  const token = tokens[idx];
  const src = String(token.attrGet('src') ?? '');
  if (!src.startsWith(RESOURCE)) return html;
  const path = src.slice(RESOURCE.length);
  const images = (env.images ??= new Map());
  if (!images.has(path)) images.set(path, env.resolveImage?.(path) ?? null);
  const id = images.get(path);
  if (!id) {
    const alt = String(token.attrGet('alt') ?? '');
    const label = alt ? `Image not available in Quick Look: ${alt}` : 'Image not available in Quick Look';
    return `<span class="pp-image-blocked">${md.utils.escapeHtml(label)}</span>`;
  }
  token.attrSet('src', `cid:${id}`);
  if (token.attrs) token.attrs = token.attrs.filter(([name]) => name !== 'loading');
  return self.renderToken(tokens, idx, options);
};

function register(labels: Iterable<string>): void {
  const add = (name: string): void => {
    if (hljs.getLanguage(name) || !STATIC[name]) return;
    hljs.registerLanguage(name, STATIC[name]);
    for (const embedded of EMBEDS[name] ?? []) add(embedded);
  };
  for (const label of labels) {
    const name = resolveLanguage(label);
    if (name) add(name);
  }
}

/** Renders a Markdown document to the HTML that goes inside `<main class="markdown-body">`. */
export function render(source: string, resolveImage?: ResolveImage): string {
  const parsed = parse(md, source);
  const labels = codeLanguages(parsed);
  register(labels);
  (parsed.env as Env).resolveImage = resolveImage;
  return renderParsed(md, parsed, labels.size > 0 ? highlighter() : undefined).html;
}

/** Languages highlight.ts supports that this bundle lacks; a test expects none. */
export function missingLanguages(): string[] {
  return Object.keys(LANGUAGES).filter((name) => !Object.hasOwn(STATIC, name));
}

(globalThis as Record<string, unknown>).previewPlusQuickLook = { render, missingLanguages };
