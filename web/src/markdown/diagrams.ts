// Draws Mermaid diagrams. Loaded on demand, only for documents that contain one (R13), so other
// documents never pay for the library. Runs with Mermaid's strict security level: no scripts or
// click handlers in diagrams, labels sanitised.
import mermaid from 'mermaid';
import type { DiagramResult } from './diagram-blocks.ts';

const cache = new Map<string, DiagramResult>(); // `${theme}\n${source}` → result; keeps reloads cheap
let configuredFor = '';
let counter = 0;

function css(name: string): string {
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim();
}

/** Colours come from theme.css (R17), so diagrams follow light and dark mode. */
function configure(theme: string): void {
  if (configuredFor === theme) return;
  configuredFor = theme;
  mermaid.initialize({
    startOnLoad: false,
    securityLevel: 'strict',
    suppressErrorRendering: true,
    theme: 'base',
    // Mermaid 12 defaults to the ELK layout, which is not bundled (licence; see THIRD_PARTY.md).
    // dagre is Mermaid's classic layout and MIT-licensed.
    layout: 'dagre',
    state: { layout: 'dagre' },
    darkMode: theme === 'dark',
    fontFamily: css('--pp-font-body'),
    themeVariables: {
      darkMode: theme === 'dark',
      background: css('--pp-bg'),
      fontFamily: css('--pp-font-body'),
      fontSize: '15px',
      primaryColor: css('--pp-accent-surface'),
      primaryTextColor: css('--pp-fg'),
      primaryBorderColor: css('--pp-accent'),
      secondaryColor: css('--pp-bg-secondary'),
      tertiaryColor: css('--pp-surface-code'),
      lineColor: css('--pp-fg-muted'),
      edgeLabelBackground: css('--pp-bg'),
      textColor: css('--pp-fg'),
      noteBkgColor: css('--pp-bg-secondary'),
      noteTextColor: css('--pp-fg'),
      noteBorderColor: css('--pp-border'),
      // Pie charts: light-to-strong tints with dark text, separated by thin rules.
      pie1: css('--pp-accent-surface'),
      pie2: css('--pp-surface-code'),
      pie3: css('--pp-border'),
      pieSectionTextColor: css('--pp-fg'),
      pieTitleTextColor: css('--pp-fg'),
      pieLegendTextColor: css('--pp-fg'),
      pieStrokeColor: css('--pp-fg-faint'),
      pieOuterStrokeColor: css('--pp-fg-faint'),
      pieStrokeWidth: '1px',
      pieOuterStrokeWidth: '1px',
      // Gantt charts.
      sectionBkgColor: css('--pp-bg-secondary'),
      altSectionBkgColor: css('--pp-bg'),
      gridColor: css('--pp-border'),
      taskBkgColor: css('--pp-accent-surface'),
      taskBorderColor: css('--pp-accent'),
      taskTextColor: css('--pp-fg'),
      taskTextOutsideColor: css('--pp-fg'),
      taskTextDarkColor: css('--pp-fg'),
      activeTaskBkgColor: css('--pp-accent-surface'),
      activeTaskBorderColor: css('--pp-accent'),
      doneTaskBkgColor: css('--pp-border'),
      doneTaskBorderColor: css('--pp-fg-faint'),
      todayLineColor: css('--pp-accent'),
    },
  });
}

export function currentTheme(): string {
  return matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
}

export async function renderDiagrams(sources: string[]): Promise<DiagramResult[]> {
  const theme = currentTheme();
  configure(theme);
  if (cache.size > 200) cache.clear();
  const results: DiagramResult[] = [];
  for (const source of sources) {
    const key = `${theme}\n${source}`;
    let result = cache.get(key);
    if (!result) {
      try {
        const { svg } = await mermaid.render(`pp-mermaid-${++counter}`, source);
        result = { svg };
      } catch (error) {
        result = { error: error instanceof Error ? error.message : String(error) };
      }
      cache.set(key, result);
    }
    results.push(result);
  }
  return results;
}
