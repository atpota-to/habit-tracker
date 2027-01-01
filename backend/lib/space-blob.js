/**
 * An image from a record in a space: a group's picture (/groups/blob), a photo
 * on a private entry (/spaces/blob, decision D-50).
 *
 * A blob only a space's record names is served by com.atproto.space.getBlob
 * and nothing public. The person's own comes through their OAuth session;
 * another member's takes a space credential, as reading their records does
 * (lib/spaces.js). Only images are passed on, up to MAX_BLOB_BYTES.
 */

const { credentialHeaders, evictCredentials, getSpaceCredential, httpError, inTime, parseSpaceUri, readXrpcResponse, resolvePds } = require('./spaces');
const { publicFetch } = require('./hosts');

const MAX_BLOB_BYTES = 5 * 1024 * 1024;
const WORK_MS = 20 * 1000; // the function is stopped at 30 s (vercel.json)
const DID_RE = /^did:[a-z]+:[a-zA-Z0-9._:%-]+$/;
const CID_RE = /^[a-z2-7]{20,120}$/i;
const IMAGE_RE = /^image\/(png|jpeg|webp|gif)$/;

/** { type, bytes }; throws with a `status` for anything else. */
async function readSpaceImage(session, personDid, { space, repo, cid } = {}) {
  const p = parseSpaceUri(String(space || ''));
  if (!p || p.did || !DID_RE.test(String(repo || '')) || !CID_RE.test(String(cid || ''))) {
    throw httpError(400, 'A space, a repo and a CID are required');
  }
  const path = `/xrpc/com.atproto.space.getBlob?${new URLSearchParams({ space: p.spaceUri, repo, cid })}`;
  const signal = AbortSignal.timeout(WORK_MS);
  const up = await inTime(signal, 'getBlob', async () => {
    if (repo === personDid) return session.fetchHandler(path, { method: 'GET', signal });
    const entry = await getSpaceCredential(session, personDid, p.spaceUri);
    return publicFetch(new URL(path, await resolvePds(repo)), { headers: credentialHeaders(entry, repo), signal });
  });
  if (up.status === 401 && repo !== personDid) evictCredentials(personDid);
  if (!up.ok) await readXrpcResponse(up, 'getBlob'); // throws, with the host's words
  const type = String(up.headers.get('content-type') || '').split(';')[0].trim().toLowerCase();
  if (!IMAGE_RE.test(type)) throw httpError(415, 'Only images are passed on');
  if (Number(up.headers.get('content-length')) > MAX_BLOB_BYTES) throw httpError(413, 'Too large');
  const bytes = Buffer.from(await up.arrayBuffer());
  if (bytes.length > MAX_BLOB_BYTES) throw httpError(413, 'Too large');
  return { type, bytes };
}

function sendImage(res, { type, bytes }) {
  res.setHeader('content-type', type);
  res.setHeader('cache-control', 'private, max-age=3600');
  res.setHeader('x-content-type-options', 'nosniff');
  return res.status(200).send(bytes);
}

module.exports = { MAX_BLOB_BYTES, readSpaceImage, sendImage };
