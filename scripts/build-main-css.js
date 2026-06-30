// Concatenates src/styles/main/*.css (in filename order) into public/main.css.
// Mirrors anisota's build-main-css: edit the partials, never public/main.css.
import { readdirSync, readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const srcDir = join(root, 'src', 'styles', 'main')
const publicDir = join(root, 'public')
const out = join(publicDir, 'main.css')

const parts = []
if (existsSync(srcDir)) {
  const files = readdirSync(srcDir)
    .filter((f) => f.endsWith('.css'))
    .sort()
  for (const f of files) {
    parts.push(`/* ===== ${f} ===== */\n${readFileSync(join(srcDir, f), 'utf8')}`)
  }
}

if (!existsSync(publicDir)) mkdirSync(publicDir, { recursive: true })
const header = '/* GENERATED FILE — do not edit. Source: src/styles/main/*.css */\n\n'
writeFileSync(out, header + parts.join('\n\n'))
console.log(`build-main-css: wrote ${out} from ${parts.length} partial(s)`)
