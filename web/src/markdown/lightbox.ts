// Enlarges an image or a diagram: a click shows it alone over the window, fitted to size. Pinch,
// ⌘-scroll or + and - zoom; dragging pans; double-click switches between fit and actual size;
// Esc or a click beside it closes. The toolbar copies the picture. Nothing new loads: the
// overlay shows the same image or a copy of the drawn SVG.
import { copy, flash } from './clipboard.ts';

export const MIN_ZOOM = 0.1;
export const MAX_ZOOM = 8;

/** The zoom that fits `width` x `height` into the space, never above actual size. */
export function fitZoom(width: number, height: number, spaceWidth: number, spaceHeight: number): number {
  if (width <= 0 || height <= 0) return 1;
  return Math.min(1, spaceWidth / width, spaceHeight / height);
}

export function clampZoom(zoom: number): number {
  return Math.min(MAX_ZOOM, Math.max(MIN_ZOOM, zoom));
}

/** Images inside a link open the link instead, and broken or blocked images do not enlarge. */
function target(element: Element | null): HTMLImageElement | SVGSVGElement | null {
  if (!element || element.closest('a[href], .pp-lightbox')) return null;
  const image = element.closest<HTMLImageElement>('.markdown-body img');
  if (image) return image.complete && image.naturalWidth > 0 ? image : null;
  return element.closest<SVGSVGElement>('.markdown-body .pp-mermaid > svg');
}

type State = { zoom: number; x: number; y: number; width: number; height: number };

function open(source: HTMLImageElement | SVGSVGElement): void {
  const isImage = source instanceof HTMLImageElement;
  const width = isImage ? source.naturalWidth : source.viewBox.baseVal?.width || source.getBoundingClientRect().width;
  const height = isImage ? source.naturalHeight : source.viewBox.baseVal?.height || source.getBoundingClientRect().height;

  const overlay = document.createElement('div');
  overlay.className = 'pp-lightbox';
  overlay.setAttribute('role', 'dialog');
  overlay.setAttribute('aria-modal', 'true');
  overlay.setAttribute('aria-label', isImage ? 'Image' : 'Diagram');
  overlay.tabIndex = -1;

  const stage = document.createElement('div');
  stage.className = 'pp-lightbox-stage';
  const picture = isImage ? source.cloneNode(false) as HTMLImageElement : source.cloneNode(true) as SVGSVGElement;
  picture.removeAttribute('style'); // Mermaid's max-width; the overlay sizes it
  picture.removeAttribute('loading');
  picture.setAttribute('width', String(width));
  picture.setAttribute('height', String(height));
  picture.classList.add('pp-lightbox-picture');
  stage.append(picture);

  const bar = document.createElement('div');
  bar.className = 'pp-lightbox-bar';
  bar.setAttribute('role', 'toolbar');
  const tool = (label: string, action: (button: HTMLButtonElement) => void) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = label;
    button.addEventListener('click', (event) => {
      event.stopPropagation();
      action(button);
    });
    bar.append(button);
    return button;
  };
  const zoomLabel = document.createElement('span');
  zoomLabel.className = 'pp-lightbox-zoom';

  overlay.append(stage, bar);
  document.body.append(overlay);
  document.documentElement.classList.add('pp-lightbox-open');

  const state: State = { zoom: 1, x: 0, y: 0, width, height };
  const space = () => ({ width: overlay.clientWidth - 48, height: overlay.clientHeight - 96 });
  const apply = () => {
    picture.style.transform = `translate(${state.x}px, ${state.y}px) scale(${state.zoom})`;
    zoomLabel.textContent = `${Math.round(state.zoom * 100)}%`;
  };
  const fit = () => {
    const { width: w, height: h } = space();
    state.zoom = fitZoom(width, height, w, h);
    state.x = 0;
    state.y = 0;
    apply();
  };
  /** Zooms by `factor` keeping the point (cx, cy), relative to the stage centre, in place. */
  const zoomBy = (factor: number, cx = 0, cy = 0) => {
    const next = clampZoom(state.zoom * factor);
    const ratio = next / state.zoom;
    state.x = cx - (cx - state.x) * ratio;
    state.y = cy - (cy - state.y) * ratio;
    state.zoom = next;
    apply();
  };
  const fromCentre = (event: MouseEvent) => {
    const box = stage.getBoundingClientRect();
    return [event.clientX - box.left - box.width / 2, event.clientY - box.top - box.height / 2] as const;
  };

  tool('Fit', fit);
  tool('Actual Size', () => {
    state.zoom = 1;
    state.x = 0;
    state.y = 0;
    apply();
  });
  bar.append(zoomLabel);
  tool('Copy Image', (button) => {
    // An image file is copied whole. A diagram, or an image written into the document as a data:
    // URL, is copied as the window shows it: the part inside the stage, at the current zoom.
    const src = isImage ? source.getAttribute('src') ?? '' : '';
    if (src.startsWith('viewer://resource/')) {
      copy.imageFile(src);
    } else {
      const visible = intersect(picture.getBoundingClientRect(), stage.getBoundingClientRect());
      if (!visible) return;
      copy.snapshot(visible);
    }
    flash(button, 'Copied');
  });
  if (!isImage) {
    tool('Copy SVG', (button) => {
      copy.svg(new XMLSerializer().serializeToString(source));
      flash(button, 'Copied');
    });
  }
  tool('Close', () => close());

  // Pan by dragging.
  let drag: { x: number; y: number; startX: number; startY: number } | null = null;
  stage.addEventListener('pointerdown', (event) => {
    if (event.button !== 0 || event.target === stage) return;
    event.preventDefault();
    drag = { x: event.clientX, y: event.clientY, startX: state.x, startY: state.y };
    stage.setPointerCapture?.(event.pointerId);
    stage.classList.add('pp-dragging');
  });
  stage.addEventListener('pointermove', (event) => {
    if (!drag) return;
    state.x = drag.startX + event.clientX - drag.x;
    state.y = drag.startY + event.clientY - drag.y;
    apply();
  });
  const endDrag = () => {
    drag = null;
    stage.classList.remove('pp-dragging');
  };
  stage.addEventListener('pointerup', endDrag);
  stage.addEventListener('pointercancel', endDrag);

  // ⌘-scroll and pinch (WebKit sends pinches as wheel events with ctrlKey) zoom; plain scrolling pans.
  overlay.addEventListener('wheel', (event) => {
    event.preventDefault();
    if (event.ctrlKey || event.metaKey) {
      const [cx, cy] = fromCentre(event);
      zoomBy(Math.exp(-event.deltaY / 200), cx, cy);
    } else {
      state.x -= event.deltaX;
      state.y -= event.deltaY;
      apply();
    }
  }, { passive: false });

  // Trackpad pinches arrive as WebKit gesture events, with the scale since the pinch began.
  let pinchStart = 1;
  overlay.addEventListener('gesturestart', (event) => {
    event.preventDefault();
    pinchStart = state.zoom;
  });
  overlay.addEventListener('gesturechange', (event) => {
    event.preventDefault();
    const scale = (event as Event & { scale?: number }).scale ?? 1;
    zoomBy(clampZoom(pinchStart * scale) / state.zoom);
  });

  stage.addEventListener('dblclick', (event) => {
    const [cx, cy] = fromCentre(event);
    const { width: w, height: h } = space();
    const fitted = fitZoom(width, height, w, h);
    if (Math.abs(state.zoom - fitted) < 0.01 && fitted < 1) zoomBy(1 / state.zoom, cx, cy);
    else fit();
  });

  // A click beside the picture closes; a click on it does nothing.
  overlay.addEventListener('click', (event) => {
    if (event.target === overlay || event.target === stage) close();
  });

  const onKey = (event: KeyboardEvent) => {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    let handled = true;
    if (event.key === 'Escape') close();
    else if (event.key === '+' || event.key === '=') zoomBy(1.25);
    else if (event.key === '-') zoomBy(0.8);
    else if (event.key === '0') fit();
    else handled = false;
    if (handled) event.preventDefault();
  };
  document.addEventListener('keydown', onKey, true);
  const onResize = () => fit();
  addEventListener('resize', onResize);

  function close(): void {
    closeOpen = null;
    document.removeEventListener('keydown', onKey, true);
    removeEventListener('resize', onResize);
    overlay.remove();
    document.documentElement.classList.remove('pp-lightbox-open');
  }

  closeOpen = close;
  fit();
  overlay.focus({ preventScroll: true });
}

let closeOpen: (() => void) | null = null;

/** Closes the overlay, if one is open. A re-render calls this: the picture it shows is gone. */
export function closeLightbox(): void {
  closeOpen?.();
}

/** The overlap of two rectangles, or null if they do not overlap. */
export function intersect(a: DOMRectReadOnly, b: DOMRectReadOnly): DOMRect | null {
  const left = Math.max(a.left, b.left);
  const top = Math.max(a.top, b.top);
  const right = Math.min(a.right, b.right);
  const bottom = Math.min(a.bottom, b.bottom);
  return right > left && bottom > top ? new DOMRect(left, top, right - left, bottom - top) : null;
}

export function installLightbox(): void {
  document.addEventListener('click', (event) => {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.shiftKey) return;
    const source = target(event.target as Element | null);
    if (!source) return;
    event.preventDefault();
    open(source);
  });
}
