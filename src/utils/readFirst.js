// Words that ask for a press are up for a moment before one answers them: a
// double press (half a second at the most) on whatever brought them up ends
// on them, unread. ui/Sheet.jsx asks it for every sheet's `data-final`
// button; a second press that answers a notice asks for itself.
export const READ_MS = 600

/** Was the press at `pressed` made for words that came up at `cameUp`? (Both on performance.now()'s clock, as an event's timeStamp is.) */
export const wasRead = (pressed, cameUp) => pressed - cameUp >= READ_MS
