// View controls overlaid on the content's top-right corner: Use Full Width and a light/dark switch.
// The shell owns both settings; a click asks it to change one, and the page shows the result
// (the html.pp-full-width class, and prefers-color-scheme, which follows the app's appearance).
import { host } from '../shared/host.ts';

const darkQuery = matchMedia('(prefers-color-scheme: dark)');

function button(className: string, message: string): HTMLButtonElement {
  const control = document.createElement('button');
  control.type = 'button';
  control.className = `pp-control ${className}`;
  // Keep keyboard focus on the document, so arrow keys and Space keep scrolling it.
  control.addEventListener('mousedown', (event) => event.preventDefault());
  control.addEventListener('click', () => host.post({ type: message }));
  return control;
}

export function installViewControls(): void {
  const bar = document.createElement('div');
  bar.className = 'pp-view-controls';
  bar.setAttribute('role', 'toolbar');
  bar.setAttribute('aria-label', 'View');
  const width = button('pp-control-width', 'toggleFullWidth');
  const theme = button('pp-control-theme', 'toggleAppearance');
  bar.append(width, theme);
  document.body.append(bar);

  const update = () => {
    const full = document.documentElement.classList.contains('pp-full-width');
    width.setAttribute('aria-pressed', String(full));
    width.title = full ? 'Use Reading Width' : 'Use Full Width';
    width.setAttribute('aria-label', 'Use Full Width');
    theme.title = darkQuery.matches ? 'Switch to Light Mode' : 'Switch to Dark Mode';
    theme.setAttribute('aria-label', theme.title);
  };
  update();
  new MutationObserver(update).observe(document.documentElement, { attributes: true, attributeFilter: ['class'] });
  darkQuery.addEventListener('change', update);
}
