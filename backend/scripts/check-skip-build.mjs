#!/usr/bin/env node
/**
 * check-skip-build — when Vercel may leave a push alone
 * (scripts/skip-build.sh, vercel.json's ignoreCommand). The real script, run
 * in a small repository made for it, cloned as Vercel clones: ten commits
 * deep.
 *
 *   node scripts/check-skip-build.mjs     (npm run check runs it too)
 *   → exits 0 when every check passes
 *
 * What it holds to: exit 0, which skips, only when nothing that runs in
 * backend/ has changed since the last deployment, however many commits ago,
 * not even to be put back; exit 1, which builds, for any other case and for
 * whatever it can't tell.
 */

import { spawnSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { dirname, join, resolve } from 'node:path';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');
const { ignoreCommand } = require('../vercel.json');

let failures = 0;
let checks = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; console.error(`  ✗ ${what}`); } };
function group(name, fn) {
  const before = failures;
  try {
    fn();
  } catch (e) {
    failures++;
    console.error(`  ✗ ${name} threw: ${e.stack || e}`);
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`);
}

/* ── A repository of its own, and Vercel's clone of it ───────────────────── */

const ROOT = mkdtempSync(join(tmpdir(), 'skip-build-'));
const REPO = join(ROOT, 'repo');
// Nothing of whoever runs this: no settings, hooks or repository of theirs.
const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(GIT_|VERCEL_)/.test(k)));
Object.assign(env, { GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_NOSYSTEM: '1', GIT_AUTHOR_NAME: 'x', GIT_AUTHOR_EMAIL: 'x@x.test', GIT_COMMITTER_NAME: 'x', GIT_COMMITTER_EMAIL: 'x@x.test' });
function git(cwd, ...args) {
  const r = spawnSync('git', args, { cwd, env, encoding: 'utf8' });
  if (r.status !== 0) throw new Error(`git ${args.join(' ')}: ${r.stderr || r.error}`);
  return r.stdout.trim();
}
/** A commit that writes `files` (null: takes it away); its sha. */
function commit(files) {
  for (const [file, text] of Object.entries(files)) {
    if (text === null) rmSync(join(REPO, file));
    else {
      mkdirSync(dirname(join(REPO, file)), { recursive: true });
      writeFileSync(join(REPO, file), text);
    }
  }
  git(REPO, 'add', '-A');
  git(REPO, 'commit', '-q', '-m', 'x');
  return git(REPO, 'rev-parse', 'HEAD');
}
let clones = 0;
/** The ignoreCommand over a fresh clone of the repository as it is, in backend/ as Vercel runs it. */
function run(previous, { now = git(REPO, 'rev-parse', 'HEAD'), in: dir = 'backend', spoil } = {}) {
  const clone = join(ROOT, `clone-${++clones}`);
  git(ROOT, 'clone', '-q', '--depth', '10', `file://${REPO}`, clone);
  spoil?.(clone);
  const set = { ...env, ...(previous !== undefined && { VERCEL_GIT_PREVIOUS_SHA: previous }), ...(now !== undefined && { VERCEL_GIT_COMMIT_SHA: now }) };
  const r = spawnSync('sh', ['-c', ignoreCommand], { cwd: join(clone, dir), env: set, encoding: 'utf8' });
  return { code: r.status, said: r.stdout };
}
const skips = (r, what) => ok(r.code === 0 && /^Skipped/.test(r.said), `${what}: skipped (${r.code}: ${r.said})`);
const builds = (r, why, what) => ok(r.code === 1 && why.test(r.said), `${what}: built (${r.code}: ${r.said})`);

try {
  git(ROOT, 'init', '-q', '-b', 'main', REPO);
  mkdirSync(join(REPO, 'backend/scripts'), { recursive: true });
  copyFileSync(join(BACKEND, 'scripts/skip-build.sh'), join(REPO, 'backend/scripts/skip-build.sh'));
  const first = commit({ 'backend/api/a.js': '1', 'backend/lib/b.js': '1', 'backend/package.json': '{}', 'backend/package-lock.json': '{}', 'backend/vercel.json': '{}', 'backend/README.md': '1', 'backend/scripts/check-a.mjs': '1', 'src/app.js': '1', 'docs/a.md': '1' });

  group('a push that changes nothing that runs here: skipped', () => {
    let deployed = first;
    for (const [what, files] of [
      ['the app and the docs', { 'src/app.js': '2', 'docs/a.md': '2' }],
      ['a folder of the same name elsewhere', { 'src/backend/api/a.js': '1', 'api/og.js': '1' }],
      ['this folder\'s README, and one further in', { 'backend/README.md': '2', 'backend/lib/NOTES.md': '1' }],
      ['its checks', { 'backend/scripts/check-a.mjs': '2' }],
    ]) {
      const now = commit(files);
      skips(run(deployed), what);
      deployed = now;
    }
  });

  group('anything that runs here: built', () => {
    for (const [what, files] of [
      ['an endpoint', { 'backend/api/a.js': '2' }],
      ['lib/', { 'backend/lib/b.js': '2' }],
      ['a new file', { 'backend/lib/c.js': '1' }],
      ['one gone', { 'backend/lib/c.js': null }],
      ['the packages', { 'backend/package.json': '{"a":1}' }],
      ['their versions alone', { 'backend/package-lock.json': '{"a":1}' }],
      ['vercel.json', { 'backend/vercel.json': '{"a":1}' }],
      ['with much else', { 'backend/api/a.js': '3', 'src/app.js': '3', 'backend/README.md': '3' }],
    ]) {
      const deployed = git(REPO, 'rev-parse', 'HEAD');
      commit(files);
      builds(run(deployed), /changed since/, what);
    }
  });

  group('the last deployment counts, not the last commit', () => {
    const deployed = commit({ 'src/app.js': '4' });
    commit({ 'backend/api/a.js': '4' });
    commit({ 'src/app.js': '5' });
    builds(run(deployed), /backend\/api\/a\.js/, 'an endpoint, then the app, in one push');
    // The first push may still be building, and would be what stays live.
    commit({ 'backend/api/a.js': '3' });
    builds(run(deployed), /and put back:\nbackend\/api\/a\.js/, 'and put back as it was, in another');
  });

  group('a merge counts as what it brought, not as how it got there', () => {
    const deployed = commit({ 'src/app.js': '6' });
    git(REPO, 'checkout', '-q', '-b', 'side');
    for (let i = 0; i < 12; i++) commit({ 'src/side.js': `${i}`, 'backend/lib/b.js': i < 11 ? `side ${i}` : '2' });
    git(REPO, 'checkout', '-q', 'main');
    commit({ 'docs/a.md': '6' });
    git(REPO, 'merge', '-q', '--no-ff', '-m', 'x', 'side');
    skips(run(deployed), 'a long branch that leaves backend/ as it was');
    const before = git(REPO, 'rev-parse', 'HEAD');
    git(REPO, 'checkout', '-q', 'side');
    commit({ 'backend/lib/b.js': 'merged' });
    git(REPO, 'checkout', '-q', 'main');
    git(REPO, 'merge', '-q', '--no-ff', '-m', 'x', 'side');
    builds(run(before), /changed since/, 'one that changes it');
    commit({ 'backend/lib/b.js': '2' });
    builds(run(before), /and put back/, 'and the merge undone');
  });

  group('whatever it can\'t tell: built', () => {
    const deployed = git(REPO, 'rev-parse', 'HEAD');
    const now = commit({ 'docs/a.md': '3' });
    skips(run(deployed), 'this push, when all is well');
    builds(run(undefined), /no deployment/, 'nothing deployed before');
    builds(run(''), /no deployment/, 'nothing deployed before, said as an empty word');
    builds(run(now), /asked for again/, 'the same commit again');
    builds(run(deployed, { now: '' }), /isn't named/, 'no commit named');
    builds(run('0123456789012345678901234567890123456789'), /isn't in this clone/, 'a commit nobody has');
    builds(run('not a commit'), /isn't in this clone/, 'a word that is no commit');
    builds(run(git(REPO, 'rev-parse', `${deployed}:backend`)), /isn't in this clone/, 'something else of git\'s');
    builds(run(deployed, { now: '0123456789012345678901234567890123456789' }), /couldn't compare/, 'a commit that isn\'t here to compare with');
    builds(run(deployed, { spoil: (clone) => rmSync(join(clone, '.git'), { recursive: true }) }), /isn't in this clone/, 'no repository');
    builds(run(deployed, { spoil: (clone) => { rmSync(join(clone, '.git/index')); writeFileSync(join(clone, '.git/HEAD'), 'x'); } }), /isn't in this clone/, 'a broken one');
    for (let i = 0; i < 9; i++) commit({ 'docs/a.md': `more ${i}` });
    builds(run(deployed), /isn't in this clone/, 'deployed more than ten commits ago');
  });
} finally {
  rmSync(ROOT, { recursive: true, force: true });
}

/* ── What it leaves out ──────────────────────────────────────────────────── */

group('nothing that runs here reads what it doesn\'t look at', () => {
  const files = ['api', 'lib'].flatMap((d) => readdirSync(join(BACKEND, d), { recursive: true }).filter((f) => f.endsWith('.js')).map((f) => join(BACKEND, d, f)));
  ok(files.length > 30, `(${files.length} files)`);
  for (const file of files) {
    for (const [, path] of readFileSync(file, 'utf8').matchAll(/(?:require|import|join|resolve|readFileSync)\(\s*(?:__dirname,\s*)?['"](\.[^'"]*)['"]/g)) {
      const to = resolve(dirname(file), path);
      ok((to.startsWith(join(BACKEND, 'api')) || to.startsWith(join(BACKEND, 'lib')) || to === join(BACKEND, 'package.json')) && !to.endsWith('.md'), `${file.slice(BACKEND.length + 1)} reads ${path}`);
    }
  }
});

console.log(`\n${checks - failures} of ${checks} checks passed`);
process.exit(failures ? 1 : 0);
