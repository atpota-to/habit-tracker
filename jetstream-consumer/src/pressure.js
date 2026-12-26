// pressure.js
// What the network sent and we still hold: waiting for a handle, for a host, or
// for the database. Over the most, both sockets stop being read until all of it
// is written. A flood of long records, or a database that is away, then costs
// time and not the process, which would only begin again at the same flood.

import { config } from './config.js';
import { valuesIn } from './hosts.js';
import { settled } from './order.js';

/** About the memory a message takes once it is read. */
const weigh = (data) => data.length * 2 + valuesIn(data) * 60;

/** Returns what to call with each message that is kept. `stream` is jetstream.js's, `flush` the writer's. */
export function createPressure({ stream, flush }) {
  let held = 0;
  let emptying = null;

  async function empty() {
    const had = held;
    stream.pause();
    try {
      await settled(config.holdMs);
      await flush();
    } finally {
      held -= had;
      emptying = null;
      stream.resume();
    }
  }

  return (data) => {
    held += weigh(data);
    if (held > config.holdMax) emptying ??= empty();
    return emptying;
  };
}
