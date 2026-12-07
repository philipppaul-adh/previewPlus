// Document stats: words, reading time and task progress. Pure, so Node tests can run it;
// stats-view.ts shows the results at the foot of the table of contents.

/** Words per minute for the reading-time estimate. */
export const WORDS_PER_MINUTE = 230;
/** Text beyond this is not counted word by word; the count is scaled up instead. */
export const COUNT_LIMIT = 1_000_000;

const segmenter = new Intl.Segmenter(undefined, { granularity: 'word' });

/** Words in `text`. Chinese and Japanese count per word as the system segments them. */
export function countWords(text: string): number {
  const sample = text.length > COUNT_LIMIT ? text.slice(0, COUNT_LIMIT) : text;
  let words = 0;
  for (const part of segmenter.segment(sample)) if (part.isWordLike) words++;
  return sample === text ? words : Math.round(words * (text.length / sample.length));
}

export function readingMinutes(words: number): number {
  return words === 0 ? 0 : Math.max(1, Math.round(words / WORDS_PER_MINUTE));
}

export type Item = { kind: 'heading'; level: number; id: string } | { kind: 'task'; done: boolean };
export type Tasks = { done: number; total: number };

/**
 * Tasks per heading, from the page's headings and checkboxes in document order. A heading's
 * section runs to the next heading of the same or a higher level, so it includes its subsections.
 */
export function sectionTasks(items: Item[]): Map<string, Tasks> {
  const result = new Map<string, Tasks>();
  const open: { level: number; tasks: Tasks }[] = [];
  for (const item of items) {
    if (item.kind === 'heading') {
      while (open.length > 0 && open[open.length - 1].level >= item.level) open.pop();
      const tasks = { done: 0, total: 0 };
      result.set(item.id, tasks);
      open.push({ level: item.level, tasks });
    } else {
      for (const section of open) {
        section.tasks.total++;
        if (item.done) section.tasks.done++;
      }
    }
  }
  for (const [id, tasks] of result) if (tasks.total === 0) result.delete(id);
  return result;
}

export function formatStats(words: number, tasks: Tasks): string {
  const parts = [`${words.toLocaleString('en-US')} ${words === 1 ? 'word' : 'words'}`];
  const minutes = readingMinutes(words);
  if (minutes > 0) parts.push(`${minutes} min`);
  if (tasks.total > 0) parts.push(`${tasks.done} of ${tasks.total} tasks done`);
  return parts.join(' · ');
}
