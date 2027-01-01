#!/usr/bin/env node
// Each deployment also carries the files under /assets/ that the builds of up to
// two days before had and this one hasn't.
//
// A deployment holds only what its own build wrote, and the app is deployed
// many times a day. A page that was open before one asks for the screens it
// hasn't loaded yet by the names its own build gave them: those were a 404 from
// the moment the next deployment was live, which was "This page didn't load" or
// a sudden reload (on 2027-01-01 about forty times). A file's name says what is
// in it (vite.config.js#namesHold), so files of several builds lie side by side
// and a page only ever asks for its own.
//
// They travel in node_modules/.cache, which Vercel hands from one build to the
// next (its build cache; "Restored build cache from previous deployment" in a
// build's log). Two builds at once hand on only what the last of them had, and
// a build made with no cache begins again with its own: a page still open on one
// before that is where it was before this.
//
// It runs after the build, so neither the page nor the service worker's list
// names any of them: nobody fetches one that isn't asked for. Nothing that goes
// wrong here fails a deployment.
//
//   npm run build                 on Vercel only (VERCEL); elsewhere it does nothing
//   node scripts/keep-files.mjs --dist <dir> --cache <dir>      by hand
//
// scripts/check-build.mjs runs it.
import { copyFileSync, mkdirSync, readFileSync, readdirSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

/** How long a file is carried once no build has it: longer than a page is left open without asking for a new build. */
export const KEEP_MS = 2 * 24 * 60 * 60 * 1000
/**
 * And how much of them at most, the ones longest gone going first. A deployment
 * leaves about 0.7 MB behind, so this is 80 or so: the two days, but on the
 * busiest ones.
 */
export const KEEP_BYTES = 60 * 1024 * 1024

// A file as the build names it: a name, a hash, an ending.
const NAME = /^[\w.-]+-[\w-]{8}\.\w+$/

const sizeOf = (file) => {
  try {
    const s = statSync(file)
    return s.isFile() ? s.size : -1
  } catch {
    return -1
  }
}

// Whole or not at all: a copy cut short never stands under a file's own name.
function copy(from, to) {
  try {
    copyFileSync(from, `${to}.part`)
    renameSync(`${to}.part`, to)
  } catch (e) {
    rmSync(`${to}.part`, { force: true })
    throw e
  }
}

// name -> { size, gone }: `gone` is when a build first came without it (ms), 0
// while the last build had it.
function readList(file) {
  try {
    const list = JSON.parse(readFileSync(file, 'utf8'))
    const good = ([name, f]) => NAME.test(name) && Number.isSafeInteger(f?.size) && Number.isSafeInteger(f?.gone) && f.gone >= 0
    return new Map(Object.entries(list).filter(good))
  } catch {
    return new Map()
  }
}

/**
 * Put the files of earlier builds into `dist`/assets and this build's into
 * `cache`. Returns what it did: { kept, bytes, dropped }.
 */
export function keepFiles({ dist, cache, now = Date.now() }) {
  const assets = path.join(dist, 'assets')
  const store = path.join(cache, 'assets')
  const listFile = path.join(cache, 'list.json')
  mkdirSync(store, { recursive: true })
  const list = readList(listFile)
  const built = new Set(readdirSync(assets).filter((name) => NAME.test(name) && sizeOf(path.join(assets, name)) >= 0))

  for (const name of built) {
    copy(path.join(assets, name), path.join(store, name))
    list.set(name, { size: sizeOf(path.join(assets, name)), gone: 0 })
  }

  // The ones just gone first, so those are what there is room for.
  const earlier = [...list].filter(([name]) => !built.has(name)).map(([name, f]) => ({ name, size: f.size, gone: f.gone || now }))
  earlier.sort((a, b) => b.gone - a.gone || (a.name < b.name ? -1 : 1))
  let kept = 0
  let bytes = 0
  let dropped = 0
  for (const { name, size, gone } of earlier) {
    const from = path.join(store, name)
    if (now - gone < KEEP_MS && bytes + size <= KEEP_BYTES && sizeOf(from) === size) {
      copy(from, path.join(assets, name))
      list.set(name, { size, gone })
      kept += 1
      bytes += size
    } else {
      list.delete(name)
      dropped += 1
    }
  }

  for (const name of readdirSync(store)) if (!list.has(name)) rmSync(path.join(store, name), { recursive: true, force: true })
  writeFileSync(`${listFile}.part`, JSON.stringify(Object.fromEntries(list)))
  renameSync(`${listFile}.part`, listFile)
  return { kept, bytes, dropped }
}

const arg = (name) => {
  const at = process.argv.indexOf(name)
  return at > 0 ? process.argv[at + 1] : undefined
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
  const dist = arg('--dist')
  const cache = arg('--cache')
  if (dist || cache || process.env.VERCEL) {
    try {
      const did = keepFiles({ dist: dist || path.join(root, 'dist'), cache: cache || path.join(root, 'node_modules/.cache/ethogram-files') })
      console.log(`Files of earlier builds: ${did.kept} carried (${(did.bytes / 1e6).toFixed(1)} MB), ${did.dropped} let go.`)
    } catch (e) {
      console.warn(`Files of earlier builds: none carried (${e?.message || e}).`)
    }
  }
}
