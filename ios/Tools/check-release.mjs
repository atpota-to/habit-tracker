// Reads a Release build of the app as App Review gets it, and says what
// shouldn't be there (README F7.3; docs/ios/app-review.md "The release build"):
//
//     node ios/Tools/check-release.mjs <Tracker.xcarchive | Tracker.app>
//
// It looks in the files, the names and words of each binary, the symbols each
// one asks the system for, the Info.plist and the privacy manifests. What is a
// Debug build's own is read from the source: a type declared nowhere but in
// `#if DEBUG` has its name in no Release binary. Exits 1 with a line for each
// fault. A signed one must have every entitlement of `ios/Config`; an unsigned
// one is for this check alone, and it says so. A Mac's: it uses `plutil`,
// `nm`, `strings` and `codesign`.

import { execFileSync } from 'node:child_process'
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs'
import { basename, dirname, extname, join, relative } from 'node:path'
import { fileURLToPath } from 'node:url'

const ios = dirname(dirname(fileURLToPath(import.meta.url)))
const run = (tool, ...args) => execFileSync('xcrun', [tool, ...args], { encoding: 'latin1', maxBuffer: 2 ** 30, stdio: ['ignore', 'pipe', 'ignore'] })
const plist = (file) => JSON.parse(execFileSync('plutil', ['-convert', 'json', '-o', '-', file], { encoding: 'utf8' }))
// What a bundle's signature lets it do; null when it isn't signed.
const entitlements = (bundle) => {
  try {
    const xml = execFileSync('codesign', ['-d', '--entitlements', '-', '--xml', bundle], { stdio: ['ignore', 'pipe', 'ignore'] })
    return xml.length ? JSON.parse(execFileSync('plutil', ['-convert', 'json', '-o', '-', '-'], { input: xml, encoding: 'utf8' })) : {}
  } catch { return null }
}
const walk = (dir) => readdirSync(dir, { withFileTypes: true })
  .flatMap((e) => (e.isDirectory() ? walk(join(dir, e.name)) : [join(dir, e.name)]))

const given = process.argv[2]
if (!given || !existsSync(given)) {
  console.error('usage: node ios/Tools/check-release.mjs <Tracker.xcarchive | Tracker.app>')
  process.exit(2)
}
const app = extname(given.replace(/\/$/, '')) === '.xcarchive' ? join(given, 'Products/Applications/Tracker.app') : given
const faults = [], unsigned = []
const check = (ok, words) => { if (!ok) faults.push(words) }

// The types of `folders`, by whether a Release build compiles them.
function typesOf(...folders) {
  const release = new Set(), debug = new Set()
  for (const file of folders.flatMap((f) => (existsSync(join(ios, f)) ? walk(join(ios, f)) : [])).filter((f) => f.endsWith('.swift'))) {
    const conditions = []
    for (const line of readFileSync(file, 'utf8').split('\n')) {
      const word = line.trim()
      if (word.startsWith('#if')) conditions.push(word === '#if DEBUG')
      else if (word.startsWith('#else') && conditions.length) conditions[conditions.length - 1] = false
      else if (word.startsWith('#endif')) conditions.pop()
      const name = word.startsWith('//') ? null : word.match(/^(?:@\w+(?:\([^)]*\))? )*(?:\w+ )*(?:struct|class|enum|actor) ([A-Z]\w+)/)?.[1]
      if (name) (conditions.includes(true) ? debug : release).add(name)
    }
  }
  // A name of one word, a `Later` or a `Book`, may be the app's own word.
  return { release, debug: [...debug].filter((name) => !release.has(name) && /[a-z][A-Z]/.test(name)) }
}
const types = typesOf('Tracker', 'TrackerWidgets', 'TrackerGlance', 'Packages/TrackerKit/Sources')

// Apple's required-reason APIs, as the linker and the Objective-C runtime name them.
const required = {
  FileTimestamp: /^_(?:[fl]?stat(?:at)?(?:\$INODE64)?|f?getattrlist(?:bulk|at)?|NSFile(?:Creation|Modification)Date|NSURL(?:Creation|ContentModification)DateKey)$/,
  SystemBootTime: /^_mach_absolute_time$/,
  DiskSpace: /^_(?:f?statv?fs(?:\$INODE64)?|NSFileSystem(?:Free)?Size|NSURLVolume(?:Available|Total)Capacity\w*Key)$/,
  UserDefaults: /^_OBJC_CLASS_\$_NSUserDefaults$/,
}
const selectors = {
  FileTimestamp: ['fileModificationDate', 'fileCreationDate'], SystemBootTime: ['systemUptime'], ActiveKeyboards: ['activeInputModes'],
}

// Classes Apple wants a purpose string for, none of which the app uses: its
// photos come from the system's picker, its routes from Apple Health.
const unasked = ['CLLocationManager', 'PHPhotoLibrary', 'AVCaptureDevice', 'CNContactStore', 'EKEventStore', 'CMPedometer', 'ATTrackingManager', 'ASIdentifierManager', 'LAContext']

const bundles = [app, ...(existsSync(join(app, 'PlugIns')) ? readdirSync(join(app, 'PlugIns')).filter((p) => p.endsWith('.appex')).map((p) => join(app, 'PlugIns', p)) : [])]
check(bundles.length === 2, `expected the app and one extension: ${bundles.map((b) => basename(b)).join(', ')}`)

for (const file of walk(app)) {
  const name = relative(app, file)
  check(!/(?:^|\/)fixture-|\.storekit$|\.xcconfig$|\.swift$|\.debug\.dylib$|__preview\.dylib$|\.xctest\//.test(name), `file: ${name}`)
}
check(!existsSync(join(app, 'Frameworks')), 'Frameworks/: the app links nothing of anyone else’s')

for (const bundle of bundles) {
  const name = basename(bundle), info = plist(join(bundle, 'Info.plist')), binary = join(bundle, info.CFBundleExecutable)
  // Xcode puts a Debug build's code in a library beside the executable.
  const binaries = [binary, ...readdirSync(bundle).filter((f) => f.endsWith('.dylib')).map((f) => join(bundle, f))]
  const say = (ok, words) => check(ok, `${name}: ${words}`)
  const lines = binaries.flatMap((b) => run('strings', '-a', '-n', '4', b).split('\n')), text = lines.join('\n'), words = new Set(lines)
  const undefinedSymbols = binaries.flatMap((b) => run('nm', '-u', b).split('\n')).map((l) => l.trim())

  // A name of Release's own, so that finding none of Debug's means something.
  const has = (type) => words.has(type) || text.includes(`${type.length}${type}`)
  say([...types.release].filter(has).length > 50, 'the names in this binary can’t be read')
  const left = types.debug.filter(has)
  say(!left.length, `Debug's own types: ${left.join(', ')}`)
  for (const word of ['preview7harness7', '/Users/', '/private/tmp', '/DerivedData/', '-support-state', 'fixture-snapshot']) {
    const line = lines.find((l) => l.includes(word))
    say(line === undefined, `“${word}” in: ${line?.slice(0, 160)}`)
  }

  const calls = new Set(Object.entries(required).filter(([, symbol]) => undefinedSymbols.some((s) => symbol.test(s))).map(([category]) => category))
  for (const [category, names] of Object.entries(selectors)) if (names.some((n) => words.has(n))) calls.add(category)
  if (!existsSync(join(bundle, 'PrivacyInfo.xcprivacy'))) { say(false, 'no privacy manifest'); continue }
  const manifest = plist(join(bundle, 'PrivacyInfo.xcprivacy'))
  const declared = manifest.NSPrivacyAccessedAPITypes.map((a) => a.NSPrivacyAccessedAPIType.replace('NSPrivacyAccessedAPICategory', ''))
  say([...calls].sort().join() === [...declared].sort().join(), `required reasons: the binary calls ${[...calls].join(', ') || 'none'}; the manifest has ${declared.join(', ') || 'none'}`)
  say(manifest.NSPrivacyTracking === false, 'NSPrivacyTracking')

  for (const one of unasked) say(!undefinedSymbols.includes(`_OBJC_CLASS_$_${one}`), `uses ${one}, which needs a purpose string or an answer on the label`)
  say(!JSON.stringify(info).includes('$('), 'Info.plist has a build setting left as it was written')
  if (bundle === app) say(/^https:\/\/[^/]/.test(info.TrackerBackendURL ?? ''), 'TrackerBackendURL is empty or no address: nobody could sign in')
  // Signing it later wouldn't bring them back: an export signs with what the
  // archive's own signature holds. A simulator's build has none to read.
  if (info.DTPlatformName === 'iphoneos') {
    const held = entitlements(bundle)
    if (!held) unsigned.push(name)
    else {
      const asked = plist(join(ios, 'Config', `${bundle === app ? 'Tracker' : 'TrackerWidgets'}.entitlements`))
      for (const [key, value] of Object.entries(asked)) {
        const has = Array.isArray(value) ? value.every((v) => held[key]?.includes?.(v)) : held[key] === value
        say(has, `signed without ${key}`)
      }
    }
  }
  const reasons = Object.keys(info).filter((k) => k.endsWith('UsageDescription')).sort()
  say(reasons.join() === (bundle === app ? 'NSCameraUsageDescription,NSHealthShareUsageDescription,NSHealthUpdateUsageDescription' : ''), `purpose strings: ${reasons.join(', ')}`)
  for (const key of ['CFBundleURLTypes', 'NSAppTransportSecurity', 'UIFileSharingEnabled', 'LSSupportsOpeningDocumentsInPlace']) say(!(key in info), key)

  const collected = manifest.NSPrivacyCollectedDataTypes.map((d) => d.NSPrivacyCollectedDataType.replace('NSPrivacyCollectedDataType', '') + (d.NSPrivacyCollectedDataTypeLinked ? '' : ' (not linked)'))
  console.log(`${name} ${info.CFBundleShortVersionString} (${info.CFBundleVersion}), ${(statSync(binary).size / 1e6).toFixed(1)} MB
  required reasons: ${declared.join(', ')}
  collected: ${collected.join(', ') || 'nothing'}`)
  for (const key of Object.keys(info).filter((k) => /^Tracker\w+URL$/.test(k)).sort()) console.log(`  ${key}: ${info[key] || '(empty)'}`)
}

console.log(faults.length ? `\n${faults.length} fault(s):\n- ${faults.join('\n- ')}` : `\nok: none of Debug's ${types.debug.length} types, no fixture, no path of the Mac that built it`)
if (unsigned.length) console.log(`\nNOT SIGNED: ${unsigned.join(', ')}. For this check alone: never sign or upload this one, as it would go without Apple Health and the App Group. Archive again with your team.`)
process.exit(faults.length ? 1 : 0)
