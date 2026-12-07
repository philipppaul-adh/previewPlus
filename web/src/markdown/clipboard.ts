// Copying from the page. The page cannot write the clipboard itself (navigator.clipboard is not
// available to the viewer: scheme), so it asks the shell, which writes NSPasteboard. The page only
// sends text and coordinates out; the shell never runs anything the page sends.
import { host } from '../shared/host.ts';

export const copy = {
  text: (text: string) => host.post({ type: 'copy', text }),
  /** An SVG drawing, as SVG and as text. */
  svg: (svg: string) => host.post({ type: 'copySvg', svg }),
  /** An image the page shows from viewer://resource/; the shell reads the file again itself. */
  imageFile: (src: string) => host.post({ type: 'copyImageFile', src }),
  /** What the window shows in this rectangle (CSS pixels, relative to the viewport). */
  snapshot: (rect: DOMRect) =>
    host.post({ type: 'copySnapshot', x: rect.x, y: rect.y, width: rect.width, height: rect.height }),
  /** A link to a heading; the shell knows the file name. */
  headingLink: (slug: string, text: string, markdown: boolean) =>
    host.post({ type: 'copyHeadingLink', slug, text, markdown }),
};

let flashTimer = 0;

/** Shows a short note ("Copied") next to `target`, then hides it. */
export function flash(target: Element, message: string): void {
  let note = document.querySelector<HTMLElement>('.pp-flash');
  if (!note) {
    note = document.createElement('div');
    note.className = 'pp-flash';
    note.setAttribute('role', 'status');
    document.body.append(note);
  }
  note.textContent = message;
  const box = target.getBoundingClientRect();
  note.style.left = `${Math.round(box.left + box.width / 2 + scrollX)}px`;
  note.style.top = `${Math.round(box.top + scrollY - 6)}px`;
  note.classList.add('pp-flash-on');
  clearTimeout(flashTimer);
  flashTimer = window.setTimeout(() => note?.classList.remove('pp-flash-on'), 1400);
}
