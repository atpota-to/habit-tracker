// F-registry (01 §3.1, §4.4 and §4.8, K1.2): the web's collection registry
// and the two ways it handles a public record's URI, so the Swift registry
// (`Model/Collections.swift`) and `Util/AtURI.swift` are checked against the
// JS and not against a copy of it in a spec.
//
//   js-model-registry.json   trackerService.js: NS, TRACKER_COLLECTIONS,
//                            TRACKER_SUBSTRATES and buildAtUri; folders.js:
//                            the collection of a public record URI
//
// Keys keep the registry's own order: TrackerCollection's cases follow it.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')

// folders.js keeps `collectionOf` to itself, and its answer for a public URI
// is one regular expression. That expression is taken out of the file's
// text, so this stops when the file no longer reads a URI that way.
function publicUriPattern(fail) {
  const source = fs.readFileSync(path.join(ROOT, 'src/utils/folders.js'), 'utf8')
  const found = /const m = \/(\^at:.+?\$)\/\.exec\(uri \|\| ''\)\n\s*return m \? m\[1\] : null/.exec(source)
  if (!found) fail('src/utils/folders.js#collectionOf no longer reads a public URI with the expression this exporter looks for')
  return new RegExp(found[1])
}

const NS = 'to.atpota.tracker'
const GROUP = `at://did:plc:me/space/${NS}.group/3kgrp`

// Whole and broken URIs. null stands for a value that is not a string.
const URIS = [
  `at://did:plc:me/${NS}.number/3kabc`, `at://did:plc:me/${NS}.challenge/3k`, `at://did:plc:me/${NS}.dashboard.widget/3kw`,
  `at://did:plc:me/${NS}.entry/p253xkuz3ucjy`, `at://did:web:example.com/${NS}.checkins/self`, 'at://did/app.bsky.feed.post/3k',
  'at://did/c/r', 'at://did/c/', 'at://did/c', 'at://did', 'at://', 'at://did//r', 'at:///c/r', 'at:////', 'at://did/c/r/x', 'at://did/c/r/',
  'at://did/c//r', 'http://did/c/r', 'AT://did/c/r', 'at:/did/c/r', 'at//did/c/r', ' at://did/c/r', 'at://did/c/r ', 'at://did/c/r\n',
  'at://did/c\n/r', '\nat://did/c/r', 'at://did/c/r?x=1', 'at://did/c/r#f', 'at://did/ /r', 'at://d i d/c o l/r k', 'at://é/日本/😀',
  'at://did/ć/r', 'at://did/́c/r', 'at://did/c/́', 'at://did́/c/r', 'at://did/c/ŕ', 'xat://did/c/r',
  'at://did/c/r\u0000', 'at://a/space/b', 'at://a/space/b/c', GROUP, `${GROUP}/did:plc:me/${NS}.number/3kaaa`,
  `${GROUP}/did:plc:me/${NS}.number`, '', 'did/c/r', '/', 'a/b/c', 'at://did:plc:me', null,
]

export default function register({ fixture, load, fail, LONDON }) {
  fixture('js-model-registry', async () => {
    const svc = await load('src/services/trackerService.js')
    const { isChallengeUri } = await load('src/utils/folders.js')
    const { isSpaceUri } = await load('src/utils/spaceUri.js')
    const pattern = publicUriPattern(fail)
    const collectionOf = (uri) => pattern.exec(uri || '')?.[1] ?? null
    // The expression taken from the text is the one the module runs.
    for (const uri of URIS) {
      if (isSpaceUri(uri)) continue
      if (isChallengeUri(uri) !== (collectionOf(uri) === svc.TRACKER_COLLECTIONS.challenge)) fail(`folders.js#isChallengeUri(${JSON.stringify(uri)}) is not what its expression gives`)
    }
    const parts = [
      ['did:plc:x', `${NS}.number`, '3k'], ['did:plc:preview7harness7fixturez', `${NS}.entry`, 'p253xkuz3ucjy'], ['did:web:example.com', `${NS}.checkins`, 'self'],
      ['did:plc:me', `${NS}.dashboard.widget`, '3kw'], ['', '', ''], ['did', 'c', ''], ['é', '日本', '😀'], ['a/b', 'c', 'd'],
    ]
    return {
      about:
        'trackerService.js: `ns` is NS, `collections` TRACKER_COLLECTIONS (in its own key order) and `substrates` TRACKER_SUBSTRATES; buildAtUri: buildAtUri(...a). publicCollection: `c` is what folders.js#collectionOf reads as the collection of a URI that is not a permissioned one (its regular expression alone, so a row for a permissioned URI says what that expression gives, not what collectionOf gives); a `uri` of null is a value that is not a string.',
      ns: svc.NS,
      collections: svc.TRACKER_COLLECTIONS,
      substrates: svc.TRACKER_SUBSTRATES,
      buildAtUri: parts.map((a) => ({ a, uri: svc.buildAtUri(...a) })),
      publicCollection: URIS.map((uri) => ({ uri, c: collectionOf(uri) })),
    }
  }, { zone: LONDON, depth: 2 })
}
