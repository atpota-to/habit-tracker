/**
 * "There is no such record", kept apart from a 404 that says nothing of it.
 *
 * The app takes a record for missing only when the host says so
 * (src/utils/recordNotFound.js): a bare 404 is also what a server in front of
 * the host answers while the host is away. Most hosts say it in an XRPC
 * error, which the SDK passes on. Some say "record not found" in plain text,
 * which the SDK drops, leaving a bare 404: that one is given its XRPC name.
 */

const WORDS = /could not locate record|record not found/i;

/** `session` as an Agent takes it, a plain-text "record not found" worded as the XRPC error it is. */
function sayingNoRecord(session) {
  return {
    did: session.did,
    async fetchHandler(url, init) {
      const res = await session.fetchHandler(url, init);
      if (res.ok || !/^text\/plain\b/i.test(res.headers.get('content-type') || '')) return res;
      const text = await res.clone().text();
      if (!WORDS.test(text)) return res;
      return new Response(JSON.stringify({ error: 'RecordNotFound', message: text.trim().slice(0, 300) }), {
        status: res.status,
        headers: { 'content-type': 'application/json' },
      });
    },
  };
}

/** Whether an XRPC error says there is no such record. */
const saysNoRecord = (body) => body?.error === 'RecordNotFound' || WORDS.test(String(body?.message || ''));

module.exports = { sayingNoRecord, saysNoRecord };
