// Reading workout files for the import sheet (D-28 decision 4, P8.6): GPX
// and FIT files chosen on a workout's page, each read in memory and turned
// into previews (utils/routeParse.js#previewWorkouts: a workout's figures, its
// deterministic rkey and its stored-shape route), never stored.
//
//   const files = await readWorkoutFiles(input.files, { sport: 'run', routes: 'public' })
//   // → [{ name, workouts: [{ index, summary, sourceId, rkey, problem, route }] }
//   //    | { name, problem: 'unknown' | 'damaged' | 'empty' }]
//
// Which a file is goes by its bytes (".FIT" at offset 8; "<?xml" or "<gpx"
// at the start), else its extension, never `file.type` (a .fit file is often
// '' or application/octet-stream). A FIT file is read as bytes and handed to
// the parser transferred; a GPX file as its text.
//
// The parsing runs in a module Web Worker (services/routeParse.worker.js),
// built inside the call so this module imports in node, so a 50 MB file
// never freezes the page. Where there is no Worker, or its script fails to
// load (offline with the chunk not cached, a blocked worker), the same pure
// parser runs here, yielding to the page between files; it reads a file in
// one call, so here a file bigger than MAIN_THREAD_MAX_BYTES is refused
// unread with a line naming it (FILE_PROBLEMS 'too-big'), never parsed with
// the page frozen. The full track (every point and its times) lives only in
// the worker, or here, only while a file is read: what comes back holds no
// point.
import { FILE_PROBLEMS } from '../utils/routeParse.js'
import { previewFile } from './routeParse.worker.js'

const FIT_MAGIC = [0x2e, 0x46, 0x49, 0x54] // ".FIT"

/**
 * What a file's first bytes say it is: 'fit', 'gpx' or null (then its
 * extension decides). `head` is a Uint8Array of its first bytes.
 */
export function sniffFormat(head, name = '') {
  if (head && head.length >= 12 && FIT_MAGIC.every((b, i) => head[8 + i] === b)) return 'fit'
  if (head && head.length) {
    let i = 0
    // A UTF-8 byte order mark, then white space.
    if (head[0] === 0xef && head[1] === 0xbb && head[2] === 0xbf) i = 3
    while (i < head.length && (head[i] === 0x20 || head[i] === 0x09 || head[i] === 0x0a || head[i] === 0x0d)) i++
    const start = String.fromCharCode(...head.subarray(i, i + 5)).toLowerCase()
    if (start === '<?xml' || start.startsWith('<gpx')) return 'gpx'
  }
  const ext = String(name || '').toLowerCase().match(/\.([a-z0-9]+)$/)?.[1]
  if (ext === 'fit') return 'fit'
  if (ext === 'gpx') return 'gpx'
  return null
}

const yieldToPage = () => new Promise((resolve) => setTimeout(resolve, 0))

const MB = 1024 * 1024

/**
 * The biggest file of each format parsed here, on the page's own thread,
 * where there is no worker. The pure parser and the preview run in one
 * call, about 0.08 s a megabyte of GPX and up to 0.47 s a megabyte of FIT
 * in a browser (its points are packed far tighter), so these keep that call
 * to about half a second (6 MB of GPX is some 28,000 points with heart rate
 * and cadence; 1 MB of FIT 25,000 to 50,000); a bigger file is refused
 * rather than freezing the page for seconds. The worker reads any size.
 */
export const MAIN_THREAD_MAX_BYTES = Object.freeze({ gpx: 6 * MB, fit: 1 * MB })

const TOO_BIG = 'too-big'

// A file too big to parse here, refused in routeParse.js#FILE_PROBLEMS's
// words ('too-big': "Couldn’t read big-ride.gpx: it’s too big to read in
// this browser.", fileProblemLine names the file).
const tooBigHere = (format, size) => !!FILE_PROBLEMS[TOO_BIG] && Number(size) > (MAIN_THREAD_MAX_BYTES[format] ?? Infinity)

// What a file is, from its first bytes: { format } or { problem }.
async function sniffFile(file) {
  let head
  try {
    head = new Uint8Array(await file.slice(0, 64).arrayBuffer())
  } catch {
    return { problem: 'damaged' }
  }
  if (!head.length) return { problem: 'empty' }
  const format = sniffFormat(head, file.name)
  return format ? { format } : { problem: 'unknown' }
}

// One file's input for the parser: { format, input } or { problem }.
async function readBody(file, format) {
  try {
    if (format === 'fit') return { format, input: new Uint8Array(await file.arrayBuffer()) }
    return { format, input: await file.text() }
  } catch {
    return { problem: 'damaged' }
  }
}

// One file parsed here (no worker, or it broke on this file): its previews,
// or { problem }. `read` is the body already read, if any; a FIT file's
// bytes transferred to a worker are gone, so they are read again.
async function parseHere(file, format, read, opts) {
  if (tooBigHere(format, file.size)) return { problem: TOO_BIG }
  let body = read
  if (!body || (body.input instanceof Uint8Array && body.input.byteLength === 0)) body = await readBody(file, format)
  if (body.problem) return body
  await yieldToPage()
  return previewFile(body.input, opts)
}

// How long a new worker has to answer its first ping before the files are
// parsed here instead (a script that never loads and never says so).
const READY_MS = 5000

// The worker, or null where there can't be one.
function makeWorker() {
  if (typeof Worker === 'undefined') return null
  try {
    return new Worker(new URL('./routeParse.worker.js', import.meta.url), { type: 'module' })
  } catch {
    return null
  }
}

/**
 * A parser over one worker: parse(input, opts) → Promise<previews>, or null
 * when the worker is broken (the caller parses here instead). It pings
 * first: a worker that doesn't answer within READY_MS, or fails to load, is
 * broken. close() ends it.
 */
function workerParser() {
  let worker = makeWorker()
  if (!worker) return null
  let seq = 0
  const waiting = new Map()
  let broken = false
  let settle = null
  const ready = new Promise((resolve) => {
    settle = resolve
  })
  const timer = setTimeout(() => fail(), READY_MS)
  function fail() {
    broken = true
    clearTimeout(timer)
    settle(false)
    for (const resolve of waiting.values()) resolve(null)
    waiting.clear()
    try {
      worker?.terminate()
    } catch {
      /* already gone */
    }
    worker = null
  }
  worker.addEventListener('message', (ev) => {
    const { id, pong, ...rest } = ev.data || {}
    if (pong) {
      clearTimeout(timer)
      settle(true)
      return
    }
    const resolve = waiting.get(id)
    if (!resolve) return
    waiting.delete(id)
    resolve(rest)
  })
  // A script that fails to load, or an uncaught error in it: every file not
  // answered yet is parsed here instead.
  worker.addEventListener('error', (ev) => {
    ev?.preventDefault?.()
    fail()
  })
  worker.addEventListener('messageerror', fail)
  try {
    worker.postMessage({ ping: true })
  } catch {
    fail()
  }
  return {
    get broken() {
      return broken
    },
    async parse(input, opts) {
      if (!(await ready) || broken || !worker) return null
      const id = ++seq
      return new Promise((resolve) => {
        waiting.set(id, resolve)
        try {
          const transfer = input instanceof Uint8Array ? [input.buffer] : []
          worker.postMessage({ id, input, sport: opts.sport ?? null, routes: opts.routes ?? null }, transfer)
        } catch {
          waiting.delete(id)
          resolve(null)
        }
      })
    },
    close() {
      clearTimeout(timer)
      settle(false)
      try {
        worker?.terminate()
      } catch {
        /* already gone */
      }
      worker = null
    },
  }
}

/**
 * Read workout files (a FileList or an array of File or Blob with a
 * `name`): [{ name, workouts?, problem? }] in the order given, `workouts`
 * routeParse.js#previewWorkouts's (the figures, sourceId, rkey, problem and the
 * stored-shape route for `routes`), `problem` a FILE_PROBLEMS code for a
 * file that can't be read ('too-big' for one over MAIN_THREAD_MAX_BYTES
 * where there is no worker). opts: { sport (the tracker's sport id), routes
 * ('public' | 'private' | null: fieldPrivacy.js#routeVisibility),
 * onFile(i, result) after each file }.
 */
export async function readWorkoutFiles(files, { sport = null, routes = null, onFile = null } = {}) {
  const list = Array.from(files || [])
  const out = []
  if (!list.length) return out
  const parser = workerParser()
  const opts = { sport, routes }
  try {
    for (let i = 0; i < list.length; i++) {
      const file = list[i]
      const name = String(file?.name || '')
      const kind = await sniffFile(file)
      let res
      if (kind.problem) res = kind
      else if (!parser || parser.broken) res = await parseHere(file, kind.format, null, opts)
      else {
        // A FIT file's bytes go to the worker transferred, so keep nothing of
        // them here; a broken worker answers null and the file is parsed
        // here (read again, since a transferred buffer is gone).
        const read = await readBody(file, kind.format)
        if (read.problem) res = read
        else res = (await parser.parse(read.input, opts)) || (await parseHere(file, kind.format, read, opts))
      }
      const result = res.problem ? { name, problem: res.problem } : { name, workouts: res.workouts || [] }
      out.push(result)
      onFile?.(i, result)
      if (!parser || parser.broken) await yieldToPage()
    }
  } finally {
    parser?.close()
  }
  return out
}
