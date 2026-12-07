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

function post(message: Record<string, unknown>): void {
  window.webkit?.messageHandlers?.previewPlus?.postMessage(message);
}

async function fetchDocument(): Promise<string> {
  const response = await fetch('viewer://document', { cache: 'no-store' });
  if (!response.ok) throw new Error(`Could not read the file (${response.status})`);
  return response.text();
}

/** Runs `render` now and again on every reload, keeping the scroll position (R6). */
function start(render: () => Promise<void>): void {
  let running: Promise<void> = Promise.resolve();

  async function run(isReload: boolean): Promise<void> {
    const scrolling = document.scrollingElement ?? document.documentElement;
    const top = scrolling.scrollTop;
    const atBottom = isReload && top > 0 && top + innerHeight >= scrolling.scrollHeight - 2;
    try {
      await render();
    } catch (error) {
      showError(error);
    }
    if (isReload) {
      scrolling.scrollTop = atBottom ? scrolling.scrollHeight : top;
    }
    post({ type: 'rendered' });
  }

  window.previewPlus = {
    reload() {
      running = running.then(() => run(true));
      return running;
    },
  };
  running = run(false);
}

function showError(error: unknown): void {
  const box = document.createElement('p');
  box.className = 'pp-error';
  box.textContent = error instanceof Error ? error.message : String(error);
  document.body.replaceChildren(box);
}

export const host = { post, fetchDocument, start };
