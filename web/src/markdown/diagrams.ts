// Draws Mermaid diagrams. Loaded on demand, only for documents that contain one (R13), so other
// documents never pay for the library. Runs with Mermaid's strict security level: no scripts or
// click handlers in diagrams, labels sanitised.
import mermaid from 'mermaid';
import type { DiagramResult } from './diagram-blocks.ts';

const cache = new Map<string, DiagramResult>(); // `${theme} ${width}\n${source}` → result; keeps reloads cheap
let configuredFor = '';
let counter = 0;

function css(name: string): string {
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim();
}

/** The width diagrams can use: the text column's, without its padding. */
function columnWidth(): number {
  const column = document.querySelector<HTMLElement>('.markdown-body');
  if (!column) return 800;
  const style = getComputedStyle(column);
  return Math.round(column.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)) || 800;
}

/**
 * A print look: black outlines on white (white on dark grey in dark mode), pale yellow notes,
 * grey pies. Colours come from theme.css (R17), so diagrams follow light and dark mode.
 */
function configure(key: string, theme: string, width: number): void {
  if (configuredFor === key) return;
  configuredFor = key;
  const dark = theme === 'dark';
  const fill = css('--pp-diagram-fill');
  const fillAlt = css('--pp-diagram-fill-alt');
  const stroke = css('--pp-diagram-stroke');
  const text = css('--pp-diagram-text');
  const note = css('--pp-diagram-note');
  const noteStroke = css('--pp-diagram-note-stroke');
  const font = css('--pp-font-body');
  const pie = Object.fromEntries(css('--pp-diagram-pie').split(',')
    .map((colour, i) => [`pie${i + 1}`, colour.trim()]));
  mermaid.initialize({
    startOnLoad: false,
    securityLevel: 'strict',
    suppressErrorRendering: true,
    theme: 'base',
    // Mermaid 12 defaults to the ELK layout, which is not bundled (licence; see THIRD_PARTY.md).
    // dagre is Mermaid's classic layout and MIT-licensed.
    layout: 'dagre',
    state: { layout: 'dagre' },
    // Gantt charts take the width of the element Mermaid draws in, which is not the column, and
    // then shrink to fit. Draw them at the column's width with text the size of other diagrams'.
    gantt: { useWidth: width, fontSize: 14, sectionFontSize: 14, barHeight: 24, barGap: 6, leftPadding: 100 },
    darkMode: dark,
    fontFamily: font,
    themeVariables: {
      darkMode: dark,
      background: css('--pp-bg'),
      fontFamily: font,
      fontSize: '15px',
      primaryColor: fill,
      primaryTextColor: text,
      primaryBorderColor: stroke,
      secondaryColor: fillAlt,
      secondaryTextColor: text,
      secondaryBorderColor: stroke,
      tertiaryColor: fillAlt,
      tertiaryTextColor: text,
      tertiaryBorderColor: stroke,
      lineColor: stroke,
      textColor: text,
      edgeLabelBackground: css('--pp-bg'),
      clusterBkg: fillAlt,
      clusterBorder: stroke,
      noteBkgColor: note,
      noteTextColor: text,
      noteBorderColor: noteStroke,
      actorBkg: fill,
      actorBorder: stroke,
      actorTextColor: text,
      actorLineColor: stroke,
      signalColor: stroke,
      signalTextColor: text,
      labelBoxBkgColor: fill,
      labelBoxBorderColor: stroke,
      labelTextColor: text,
      // Pie charts: grey shades parted by thin lines, all solid.
      ...pie,
      pieOpacity: '1',
      pieSectionTextColor: text,
      pieTitleTextColor: text,
      pieLegendTextColor: text,
      pieStrokeColor: stroke,
      pieOuterStrokeColor: stroke,
      pieStrokeWidth: '1px',
      pieOuterStrokeWidth: '1px',
      // Gantt charts: open boxes for tasks to come, grey for active and darker grey for done.
      sectionBkgColor: fillAlt,
      altSectionBkgColor: css('--pp-bg'),
      sectionBkgColor2: fillAlt,
      gridColor: css('--pp-border'),
      taskBkgColor: fill,
      taskBorderColor: stroke,
      taskTextColor: text,
      taskTextOutsideColor: text,
      taskTextDarkColor: text,
      taskTextLightColor: text,
      activeTaskBkgColor: fillAlt,
      activeTaskBorderColor: stroke,
      doneTaskBkgColor: css('--pp-diagram-done'),
      doneTaskBorderColor: stroke,
      critBkgColor: fill,
      critBorderColor: css('--pp-diagram-today'),
      todayLineColor: css('--pp-diagram-today'),
    },
  });
}

/**
 * Wide diagrams shrink to fit the column, but only to MIN_SCALE: below it their text gets too
 * small to read, so they keep that size and scroll sideways in their box instead.
 */
const MIN_SCALE = 0.75; // 15 px text no smaller than about 11 px

function limitShrinking(svg: string): string {
  return svg.replace(/^(<svg\b[^>]*?style="[^"]*?)max-width:\s*([\d.]+)px;?/, (_, head: string, max: string) =>
    `${head}max-width: ${max}px; min-width: ${Math.round(Number(max) * MIN_SCALE)}px;`);
}

export function currentTheme(): string {
  return matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
}

export async function renderDiagrams(sources: string[]): Promise<DiagramResult[]> {
  const theme = currentTheme();
  const width = columnWidth();
  configure(`${theme} ${width}`, theme, width);
  if (cache.size > 200) cache.clear();
  const results: DiagramResult[] = [];
  for (const source of sources) {
    const key = `${theme} ${width}\n${source}`;
    let result = cache.get(key);
    if (!result) {
      try {
        const { svg } = await mermaid.render(`pp-mermaid-${++counter}`, source);
        result = { svg: limitShrinking(svg) };
      } catch (error) {
        result = { error: error instanceof Error ? error.message : String(error) };
      }
      cache.set(key, result);
    }
    results.push(result);
  }
  return results;
}
