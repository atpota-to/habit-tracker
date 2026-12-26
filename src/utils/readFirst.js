// Words that ask for a press are up for a moment before one answers them: a
// double press (half a second at the most) on whatever brought them up ends
// on them, unread. A sheet asks it of its data-final button (ui/Sheet.jsx),
// and so does whatever a second press answers ("Sign out again to discard
// it."). Times are performance.now()'s, as an event's timeStamp is.
export const READ_MS = 600

/** Was the press at `pressed` made for words that came up at `cameUp`? */
export const wasRead = (pressed, cameUp) => pressed - cameUp >= READ_MS

// How long a notice waits for the second press it asks for.
const AGAIN_MS = 60 * 1000

/**
 * What a press means to a notice that asks for a second one, up since `cameUp`
 * (-Infinity for none): 'answer', the second press; 'ask', the first, so say
 * it; 'early', the end of a double press: the words are up already and stay
 * as they are.
 */
export function pressOnNotice(pressed, cameUp) {
  if (!(pressed - cameUp < AGAIN_MS)) return 'ask'
  return wasRead(pressed, cameUp) ? 'answer' : 'early'
}
