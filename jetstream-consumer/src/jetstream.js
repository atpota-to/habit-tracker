// jetstream.js
// Connects to one or more Bluesky Jetstream instances at once and feeds every
// parsed event to a single onEvent handler. Consuming multiple instances guards
// against a single one silently dropping records; duplicates are harmless
// because downstream writes are idempotent (upsert by uri) and an event that
// isn't newer than the last of its record is ignored. Each connection reconnects
// independently with exponential backoff.

import WebSocket from 'ws';
import { config } from './config.js';
import { logger } from './logger.js';
import { WANTED_COLLECTIONS } from './collections.js';
import { loadCursor } from './cursor.js';

function buildUrl(host) {
  const params = WANTED_COLLECTIONS.map((c) => `wantedCollections=${encodeURIComponent(c)}`);
  const cursor = loadCursor();
  if (cursor) {
    const rewound = parseInt(cursor, 10) - config.cursorRewindUs;
    params.push(`cursor=${rewound}`);
  }
  return `wss://${host}/subscribe?${params.join('&')}`;
}

/**
 * One host, for as long as it isn't closed. `url()` is asked for at each
 * connection; `hello()`, if any, is what to send as one opens; `alive()` is told
 * of every message and every answer to a ping.
 */
function createConnection(host, onEvent, { url = () => buildUrl(host), hello, alive, Socket = WebSocket } = {}) {
  let ws = null;
  let heartbeat = null;
  let backoff = config.reconnectBaseMs;
  let closedByUs = false;
  let paused = false;

  function connect() {
    logger.info('Connecting to Jetstream', { host });
    ws = new Socket(url());

    ws.on('open', () => {
      backoff = config.reconnectBaseMs;
      logger.info('Connected to Jetstream', { host });
      if (hello) ws.send(hello());
      if (paused) ws.pause();
      heartbeat = setInterval(() => {
        if (ws?.readyState === WebSocket.OPEN) ws.ping();
      }, 30000);
      if (heartbeat.unref) heartbeat.unref();
    });

    if (alive) ws.on('pong', alive);
    ws.on('message', (data) => {
      alive?.();
      let event;
      try {
        event = JSON.parse(data.toString());
      } catch (err) {
        logger.debug('Bad message', { host, err });
        return;
      }
      const failed = (err) => logger.error('Event handler error', { err });
      try {
        onEvent(event, data)?.catch(failed);
      } catch (err) {
        failed(err);
      }
    });

    ws.on('error', (err) => logger.warn('WebSocket error', { host, err: err.message }));

    ws.on('close', () => {
      if (heartbeat) clearInterval(heartbeat);
      heartbeat = null;
      if (closedByUs) return;
      logger.warn('Connection closed; reconnecting', { host, inMs: backoff });
      setTimeout(connect, backoff);
      backoff = Math.min(backoff * 2, config.reconnectMaxMs);
    });
  }

  connect();

  return {
    /** Nothing more is read until `resume`; what the host can't send it keeps, or sends again from the cursor. */
    pause() {
      paused = true;
      ws.pause();
    },
    resume() {
      paused = false;
      ws.resume();
    },
    /** Nothing to an unopened one: `hello` says it all as it opens. */
    send(text) {
      if (ws?.readyState === WebSocket.OPEN) ws.send(text);
    },
    close() {
      closedByUs = true;
      if (heartbeat) clearInterval(heartbeat);
      try {
        ws?.close();
      } catch {
        /* ignore */
      }
    },
  };
}

/**
 * Another subscription at the same hosts, for some accounts only. Their list is
 * too long for an address, so it goes in a message, and `requireHello` keeps the
 * host from sending everybody's until it has it. `wanted()` gives `{ collections,
 * dids, cursor }` as they are now; never call this with no `dids`, which to
 * Jetstream means everyone. `update()` after the accounts changed.
 * https://github.com/bluesky-social/jetstream-legacy#subscriber-sourced-messages
 */
export function connectAccounts({ onEvent, alive, wanted, Socket }) {
  const hello = () => {
    const { collections, dids } = wanted();
    if (!dids.length) throw new Error('no accounts to listen to');
    return JSON.stringify({ type: 'options_update', payload: { wantedCollections: collections, wantedDids: dids } });
  };
  const url = (host) => () => {
    return `wss://${host}/subscribe?requireHello=true&cursor=${wanted().cursor}`;
  };
  const conns = config.jetstreamHosts.map((host) => createConnection(host, onEvent, { url: url(host), hello, alive, Socket }));
  return {
    update: () => conns.forEach((c) => c.send(hello())),
    close: () => conns.forEach((c) => c.close()),
  };
}

export function connectJetstream({ onEvent }) {
  logger.info('Starting Jetstream connections', { hosts: config.jetstreamHosts });
  const conns = config.jetstreamHosts.map((host) => createConnection(host, onEvent));
  return {
    pause: () => conns.forEach((c) => c.pause()),
    resume: () => conns.forEach((c) => c.resume()),
    close() {
      conns.forEach((c) => c.close());
    },
  };
}
