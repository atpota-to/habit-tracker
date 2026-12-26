/**
 * A write turned back without the host's word for it.
 *
 * A host refuses a write in an XRPC error: JSON with a name in `error`. A
 * server in front of it answers with a page, or with nothing, while the host is
 * away. The SDK gives such an answer a name of its own, and some a status of
 * its own (a bare 404 is `XRPCNotSupported`, a 402 or a 410 a 400 `InvalidRequest`), so
 * the app would take it for the host's refusal and give the change up. It is
 * named here, before the SDK reads it, and the app tries the write again
 * (src/state/trackerStore.js#isUnclear). A write into a space reaches the app
 * as the host answered it (lib/spaces.js), so it needs none of this.
 */

// About the request itself, whoever answers (and 429 asks to wait): the same one
// gets the same answer. Any other 4xx without a name says nothing of the write.
const TAKEN_AT_THEIR_WORD = new Set([400, 413, 414, 415, 422, 429, 431]);
const isRefusal = (status) => status >= 400 && status < 500 && !TAKEN_AT_THEIR_WORD.has(status);
const HOST_UNCLEAR = 'HOST_UNCLEAR';

const nameIn = (text) => {
  try {
    const name = JSON.parse(text)?.error;
    return typeof name === 'string' ? name : '';
  } catch {
    return '';
  }
};

/** `session` as an Agent takes it, each such answer an XRPC error named `HOST_UNCLEAR`. */
function namingUnclear(session) {
  return {
    did: session.did,
    async fetchHandler(url, init) {
      const res = await session.fetchHandler(url, init);
      if (!isRefusal(res.status) || nameIn(await res.clone().text())) return res;
      const headers = new Headers(res.headers);
      for (const h of ['content-encoding', 'content-length']) headers.delete(h);
      headers.set('content-type', 'application/json');
      return new Response(JSON.stringify({ error: HOST_UNCLEAR, message: `No clear answer from the host (HTTP ${res.status})` }), { status: res.status, headers });
    },
  };
}

module.exports = { HOST_UNCLEAR, namingUnclear };
