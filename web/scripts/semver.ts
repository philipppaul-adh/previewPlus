import { realpathSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// Semantic Versioning 2.0.0 (https://semver.org) for scripts/release.sh: checks a version and
// compares two. Build metadata (+...) is not accepted: releases are told apart by their number.
//   node web/scripts/semver.ts valid 1.2.0-rc.1      exit 0 if valid, 1 if not
//   node web/scripts/semver.ts compare 1.2.0 1.10.0  prints -1, 0 or 1
//   node web/scripts/semver.ts core 1.2.0-rc.1       prints 1.2.0 (for CFBundleShortVersionString)

const NUMBER = '0|[1-9]\\d*';
const IDENTIFIER = `(?:${NUMBER}|\\d*[A-Za-z-][0-9A-Za-z-]*)`;
const PATTERN = new RegExp(`^(${NUMBER})\\.(${NUMBER})\\.(${NUMBER})(?:-(${IDENTIFIER}(?:\\.${IDENTIFIER})*))?$`);

export type Version = { major: number; minor: number; patch: number; prerelease: string[] };

/** The parts of a version such as 1.2.0 or 1.2.0-rc.1, or null if it is not one. */
export function parse(text: string): Version | null {
  const match = PATTERN.exec(text);
  if (!match) return null;
  const [major, minor, patch] = [match[1], match[2], match[3]].map(Number);
  if (![major, minor, patch].every(Number.isSafeInteger)) return null;
  return { major, minor, patch, prerelease: match[4] ? match[4].split('.') : [] };
}

/** -1, 0 or 1, by semver precedence: 1.0.0-alpha < 1.0.0-alpha.1 < 1.0.0-beta < 1.0.0. */
export function compare(a: string, b: string): number {
  const x = parse(a);
  const y = parse(b);
  if (!x || !y) throw new Error(`not a semantic version: ${x ? b : a}`);
  for (const key of ['major', 'minor', 'patch'] as const) {
    if (x[key] !== y[key]) return x[key] < y[key] ? -1 : 1;
  }
  // A pre-release comes before its release.
  if (x.prerelease.length === 0 || y.prerelease.length === 0) {
    return Math.sign(y.prerelease.length - x.prerelease.length);
  }
  for (let i = 0; i < Math.max(x.prerelease.length, y.prerelease.length); i++) {
    const p = x.prerelease[i];
    const q = y.prerelease[i];
    if (p === undefined) return -1; // fewer identifiers come first
    if (q === undefined) return 1;
    if (p === q) continue;
    const pNumeric = /^\d+$/.test(p);
    const qNumeric = /^\d+$/.test(q);
    if (pNumeric && qNumeric) return BigInt(p) < BigInt(q) ? -1 : 1; // no size limit in semver
    if (pNumeric !== qNumeric) return pNumeric ? -1 : 1; // numbers come before words
    return p < q ? -1 : 1; // ASCII order
  }
  return 0;
}

/** The version without its pre-release part: Apple's version strings take only numbers. */
export function core(text: string): string {
  const version = parse(text);
  if (!version) throw new Error(`not a semantic version: ${text}`);
  return `${version.major}.${version.minor}.${version.patch}`;
}

// Run as a script, not imported. (import.meta.main needs Node 24.2; this works on every Node
// that runs TypeScript.)
if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [command, a, b] = process.argv.slice(2);
  try {
    if (command === 'valid' && a !== undefined) process.exit(parse(a) ? 0 : 1);
    else if (command === 'compare' && a !== undefined && b !== undefined) console.log(compare(a, b));
    else if (command === 'core' && a !== undefined) console.log(core(a));
    else throw new Error('usage: semver.ts valid V | compare A B | core V');
  } catch (error) {
    console.error(`semver.ts: ${(error as Error).message}`);
    process.exit(2);
  }
}
