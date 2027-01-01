// Every name the app's code uses is one that something declares, in the code
// as written and as the build compiles it.
//
// Nothing else would say so: the dev server and the preview harness hand the
// browser the source nearly as it is, and a missing name throws only when its
// line runs. Both faults this was written for were found on the live site or
// by reading: a default parameter with `?.()` in it, which the build's
// compiler (esbuild 0.25.12, at Vite's own browser targets) turned into code
// naming a variable nothing declares, so pressing Undo on any toast threw
// before it undid anything; and a sheet printing a line from a function it
// never imported.
//
//   node scripts/check-names.mjs

import { readdirSync, readFileSync } from 'node:fs'
import { dirname, join, relative } from 'node:path'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import { resolveConfig, transformWithEsbuild } from 'vite'

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..')
// Babel comes with @vitejs/plugin-react, so it is asked for from there.
const fromPlugin = createRequire(createRequire(import.meta.url).resolve('@vitejs/plugin-react'))
const { parseSync, traverse } = fromPlugin('@babel/core')

// What the browser, a worker or the build gives without an import.
const GIVEN = new Set([
  ...Object.getOwnPropertyNames(globalThis),
  'window', 'document', 'self', 'location', 'history', 'localStorage', 'sessionStorage', 'indexedDB', 'IDBKeyRange',
  'matchMedia', 'getComputedStyle', 'requestAnimationFrame', 'cancelAnimationFrame', 'requestIdleCallback',
  'cancelIdleCallback', 'MutationObserver', 'ResizeObserver', 'IntersectionObserver', 'Notification', 'Image', 'Node',
  'Element', 'HTMLElement', 'HTMLInputElement', 'HTMLTextAreaElement', 'HTMLSelectElement', 'KeyboardEvent',
  'MouseEvent', 'PointerEvent', 'CSS', 'DOMMatrixReadOnly', 'FileReader', 'OffscreenCanvas', 'createImageBitmap', 'Worker', 'DOMParser', 'caches',
  'visualViewport', 'scrollTo', 'scrollY', 'innerHeight', 'innerWidth', 'arguments', 'undefined',
  // vite.config.js's own `define`s
  ...Object.keys((await resolveConfig({ root: ROOT, logLevel: 'silent' }, 'build')).define || {}),
])

/** The names `code` reads or writes that nothing in it declares, with their lines. */
export function undeclared(code) {
  const ast = parseSync(code, {
    sourceType: 'module', configFile: false, babelrc: false, parserOpts: { plugins: ['jsx'] },
  })
  let out = []
  traverse(ast, {
    Program(path) {
      out = Object.entries(path.scope.globals)
        .filter(([name]) => !GIVEN.has(name))
        .map(([name, node]) => ({ name, line: node.loc?.start.line || 0 }))
      path.stop()
    },
  })
  return out
}

const walk = (dir) => readdirSync(dir, { withFileTypes: true }).flatMap((e) => (
  e.isDirectory() ? walk(join(dir, e.name)) : /\.jsx?$/.test(e.name) ? [join(dir, e.name)] : []
))

let passed = 0
const failed = []
const ok = (name, cond, more = '') => {
  if (cond) passed += 1
  else failed.push(`${name}${more ? `: ${more}` : ''}`)
}

const { build } = await resolveConfig({ root: ROOT, logLevel: 'silent' }, 'build')
const compiled = async (code, file) => (
  await transformWithEsbuild(code, file, { target: build.target, jsx: 'automatic', sourcemap: false })
).code

// It sees what it is here to see: the two faults, as they were written. The
// first is the compiler's, so a compiler that gets it right passes too.
ok('a name nobody imported is seen', undeclared('export const line = () => libraryOfflineWords("films")').some((u) => u.name === 'libraryOfflineWords'))
ok('a name that is declared, or the browser’s own, is not', undeclared('import { a } from "./a.js"; export const b = (c = window.d) => a(c, document, setTimeout)').length === 0)

const files = [...walk(join(ROOT, 'src')), join(ROOT, 'oauth-client-backend.js')]
for (const file of files) {
  const code = readFileSync(file, 'utf8')
  const where = relative(ROOT, file)
  const say = (list) => list.map((u) => `${u.name} (line ${u.line})`).join(', ')
  const asWritten = undeclared(code)
  ok(`${where} uses a name nothing declares`, asWritten.length === 0, say(asWritten))
  const asBuilt = undeclared(await compiled(code, file))
  ok(`${where}, compiled for the build's browsers, uses a name nothing declares`, asBuilt.length === 0 || asWritten.length > 0, say(asBuilt))
}

console.log(`${passed} passed, ${failed.length} failed (${files.length} files)`)
for (const f of failed) console.log(`  FAIL ${f}`)
process.exit(failed.length ? 1 : 0)
