#!/usr/bin/env node
// Cache the app's web fonts (Archivo + Archivo Narrow from Google Fonts) under
// scripts/preview/fonts/ so the preview harness can serve them offline. Without
// this the harness stubs every external request and screenshots render in the
// machine's fallback sans, which is useless for judging type against the
// artboards. Uses curl (it honours HTTPS_PROXY); re-run to refresh. Output is
// git-ignored.
import { execFileSync } from 'node:child_process'
import { mkdirSync, writeFileSync, existsSync } from 'node:fs'
import { join, dirname, basename } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const DIR = join(HERE, 'fonts')
const UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36'
const CSS_URL =
  'https://fonts.googleapis.com/css2?family=Archivo:wght@400;500;600;700&family=Archivo+Narrow:wght@400;500;600;700&display=swap'

mkdirSync(DIR, { recursive: true })
const css = execFileSync('curl', ['-sSL', '-m', '30', '-A', UA, CSS_URL], { encoding: 'utf8' })
if (!/@font-face/.test(css)) throw new Error('Google Fonts did not return @font-face rules:\n' + css.slice(0, 300))
const urls = [...new Set([...css.matchAll(/url\((https:\/\/fonts\.gstatic\.com\/[^)]+)\)/g)].map((m) => m[1]))]
let fetched = 0
for (const u of urls) {
  const file = join(DIR, basename(new URL(u).pathname))
  if (existsSync(file)) continue
  execFileSync('curl', ['-sSL', '-m', '30', '-A', UA, '-o', file, u])
  fetched++
}
writeFileSync(join(DIR, 'fonts.css'), css)
console.log(`${urls.length} font files (${fetched} new) + fonts.css in ${DIR}`)
