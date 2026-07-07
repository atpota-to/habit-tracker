// agent.js
// The authenticated bot account. Wraps an AtpAgent (app-password login, the same
// pattern as mcp/src/atproto.js) and exposes two delivery primitives:
//
//   sendMention(did, handle, body)  → a public app.bsky.feed.post that @-mentions
//                                     the recipient (a real mention facet, so they
//                                     get a Bluesky notification).
//   sendDM(did, body)               → a private chat.bsky.convo message, proxied
//                                     to the Bluesky chat service.
//
// DM caveat: Bluesky only lets the bot START a conversation if the recipient's
// chat settings allow it (they follow the bot, or allow messages from everyone).
// When they don't, getConvoForMembers/sendMessage throws — the caller records a
// 'failed' delivery and moves on (no retry storm).

import { AtpAgent } from '@atproto/api';
import { config } from './config.js';
import { logger } from './logger.js';
import { clip } from './format.js';

const utf8Len = (s) => Buffer.byteLength(s, 'utf8');

export class BotAgent {
  constructor(agent) {
    this.agent = agent;
    this.chatAgent = agent.withProxy('bsky_chat', config.chatServiceDid);
    this.handleCache = new Map(); // did -> handle
  }

  static async login() {
    const agent = new AtpAgent({ service: config.bot.service });
    await agent.login({ identifier: config.bot.identifier, password: config.bot.appPassword });
    if (!agent.session?.did) throw new Error('Login succeeded but no DID was returned');
    logger.info(`Signed in as ${agent.session.handle} (${agent.session.did})`);
    return new BotAgent(agent);
  }

  get did() {
    return this.agent.session?.did || null;
  }

  // Resolve a DID → handle (for rendering the @-mention). Caches; falls back to
  // the DID itself if resolution fails.
  async resolveHandle(did, hint) {
    if (hint) {
      this.handleCache.set(did, hint);
      return hint;
    }
    if (this.handleCache.has(did)) return this.handleCache.get(did);
    let handle = did;
    try {
      const res = await this.agent.getProfile({ actor: did });
      handle = res?.data?.handle || did;
    } catch (e) {
      logger.debug(`resolveHandle(${did}) failed: ${e.message}`);
    }
    this.handleCache.set(did, handle);
    return handle;
  }

  // Public @-mention reply post. `body` is the notification sentence; we prepend
  // "@handle " with a mention facet so the recipient is actually notified, and
  // append the app link when configured.
  async sendMention(did, handleHint, body) {
    const handle = await this.resolveHandle(did, handleHint);
    const mention = `@${handle}`;
    const link = config.appBaseUrl ? `\n\n${config.appBaseUrl}` : '';
    const text = clip(`${mention} ${body}`) + link;

    // The mention facet spans the leading "@handle" bytes.
    const byteEnd = utf8Len(mention);
    const facets = [
      {
        index: { byteStart: 0, byteEnd },
        features: [{ $type: 'app.bsky.richtext.facet#mention', did }],
      },
    ];

    if (config.dryRun) {
      logger.info(`[dry-run] mention → ${handle}: ${text.replace(/\n/g, ' ')}`);
      return;
    }
    await this.agent.com.atproto.repo.createRecord({
      repo: this.did,
      collection: 'app.bsky.feed.post',
      record: {
        $type: 'app.bsky.feed.post',
        text,
        facets,
        createdAt: new Date().toISOString(),
      },
    });
  }

  // Private DM. Finds/creates the 1:1 convo, then sends the message. The app link
  // is appended when configured. Throws if the recipient's chat settings block a
  // bot-initiated conversation — the caller treats that as a 'failed' delivery.
  async sendDM(did, body) {
    const link = config.appBaseUrl ? `\n\n${config.appBaseUrl}` : '';
    const text = clip(body, 900) + link;

    if (config.dryRun) {
      logger.info(`[dry-run] DM → ${did}: ${text.replace(/\n/g, ' ')}`);
      return;
    }
    const convo = await this.chatAgent.chat.bsky.convo.getConvoForMembers({ members: [did] });
    const convoId = convo?.data?.convo?.id;
    if (!convoId) throw new Error('no convo id returned');
    await this.chatAgent.chat.bsky.convo.sendMessage({ convoId, message: { text } });
  }
}
