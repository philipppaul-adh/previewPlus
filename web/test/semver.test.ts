import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { compare, core, parse } from '../scripts/semver.ts';

test('semver: valid versions', () => {
  for (const v of ['0.1.0', '1.0.0', '10.20.30', '1.0.0-rc.1', '1.0.0-alpha', '1.0.0-0.3.7', '1.0.0-x-y.7z.92']) {
    assert.ok(parse(v), v);
  }
});

test('semver: invalid versions', () => {
  for (const v of ['', '1', '1.0', 'v1.0.0', '01.0.0', '1.02.0', '1.0.0-', '1.0.0-01', '1.0.0-rc..1',
    '1.0.0+build.1', '1.0.0 ', ' 1.0.0', '1.0.0-rc_1', '99999999999999999999.0.0']) {
    assert.equal(parse(v), null, JSON.stringify(v));
  }
});

test('semver: precedence follows semver.org', () => {
  // The example chain from the specification, section 11.
  const chain = ['1.0.0-alpha', '1.0.0-alpha.1', '1.0.0-alpha.beta', '1.0.0-beta', '1.0.0-beta.2',
    '1.0.0-beta.11', '1.0.0-rc.1', '1.0.0'];
  for (let i = 0; i < chain.length - 1; i++) {
    assert.equal(compare(chain[i], chain[i + 1]), -1, `${chain[i]} < ${chain[i + 1]}`);
    assert.equal(compare(chain[i + 1], chain[i]), 1, `${chain[i + 1]} > ${chain[i]}`);
  }
  assert.equal(compare('1.2.0', '1.10.0'), -1, 'numbers, not text');
  assert.equal(compare('2.0.0', '1.99.99'), 1);
  assert.equal(compare('0.1.0', '0.1.0'), 0);
  // Numeric identifiers have no size limit: compared exactly, not as rounded floats.
  assert.equal(compare('1.0.0-9007199254740993', '1.0.0-9007199254740992'), 1);
  assert.equal(compare('1.0.0-9007199254740992', '1.0.0-9007199254740993'), -1);
  assert.throws(() => compare('1.0', '1.0.0'));
});

test('semver: the core drops the pre-release part', () => {
  assert.equal(core('1.2.0-rc.1'), '1.2.0');
  assert.equal(core('0.1.0'), '0.1.0');
});

test('semver: the command line release.sh uses', () => {
  const script = fileURLToPath(new URL('../scripts/semver.ts', import.meta.url));
  const run = (...args: string[]) => execFileSync(process.execPath, [script, ...args], { encoding: 'utf8' }).trim();
  assert.equal(run('compare', '0.1.0', '0.2.0'), '-1');
  assert.equal(run('core', '1.0.0-beta.2'), '1.0.0');
  assert.doesNotThrow(() => run('valid', '1.0.0'));
  assert.throws(() => run('valid', '1.0'), 'exit 1 for an invalid version');
  assert.throws(() => run('compare', 'x', '1.0.0'), 'exit 2 for bad input');
});
