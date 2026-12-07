// Bridge between page scripts and the native shell. Shared by all web renderers.

interface MessageHandler {
  postMessage(message: unknown): void;
}

declare global {
  interface Window {
    webkit?: { messageHandlers?: Record<string, MessageHandler> };
    previewPlus?: { reload(): Promise<void> };
  }
}

export type Renderer = {
  /** Slow work that does not touch the page yet, such as parsing. */
  prepare(source: string): Promise<unknown> | unknown;
  /** Swaps the prepared result into the page. Must be synchronous so the scroll position holds. */
  commit(prepared: unknown): void;
};

function post(message: Record<string, unknown>): void {
  window.webkit?.messageHandlers?.previewPlus?.postMessage(message);
}

async function fetchDocument(): Promise<string> {
  const response = await fetch('viewer://document', { cache: 'no-store' });
  if (response.status === 413) throw new Error('This file is too large to show.');
  if (response.status === 403) throw new Error('You do not have permission to read this file.');
  if (!response.ok) throw new Error(`The file could not be read (${response.status}).`);
  return response.text();
}

/**
 * Renders now and again on every reload (R6). Reloads that arrive while one runs are merged into
 * a single follow-up run. The scroll position is read right before the swap, so scrolling during
 * a slow reload is kept.
 */
function start(renderer: Renderer): void {
  let running: Promise<void> | null = null;
  let again = false;

  async function run(isReload: boolean): Promise<void> {
    try {
      const prepared = await renderer.prepare(await fetchDocument());
      const scrolling = document.scrollingElement ?? document.documentElement;
      const top = scrolling.scrollTop;
      const atBottom = isReload && top > 0 && top + innerHeight >= scrolling.scrollHeight - 2;
      renderer.commit(prepared);
      hideError();
      if (isReload) scrolling.scrollTop = atBottom ? scrolling.scrollHeight : top;
    } catch (error) {
      showError(error);
    }
    post({ type: 'rendered' });
  }

  function schedule(isReload: boolean): Promise<void> {
    if (running) {
      again = true;
      return running;
    }
    running = run(isReload).finally(() => {
      running = null;
      if (again) {
        again = false;
        void schedule(true);
      }
    });
    return running;
  }

  window.previewPlus = { reload: () => schedule(true) };
  void schedule(false);
}

// Held by reference, not by id: a document heading could produce any id.
let errorElement: HTMLElement | null = null;

function errorBox(): HTMLElement {
  if (!errorElement) {
    errorElement = document.createElement('p');
    errorElement.className = 'pp-error';
    errorElement.setAttribute('role', 'alert');
    document.body.prepend(errorElement);
  }
  return errorElement;
}

function showError(error: unknown): void {
  const box = errorBox();
  box.textContent = error instanceof Error ? error.message : String(error);
  box.hidden = false;
}

function hideError(): void {
  if (errorElement) errorElement.hidden = true;
}

export const host = { post, fetchDocument, start };
