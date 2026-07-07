// format.js — pure notification → message text. No I/O.
//
// Turns a trackerapp_notifications row into a human sentence. The SAME copy is
// used for both channels; the agent layer prepends the recipient's @-mention for
// the public-mention channel and (optionally) appends the app link.

// A short noun for the thing an actor engaged with, from the subject NSID.
function subjectNoun(collection) {
  switch (collection) {
    case 'to.atpota.tracker.entry':
      return 'log';
    case 'to.atpota.tracker.number':
    case 'to.atpota.tracker.time':
    case 'to.atpota.tracker.list':
    case 'to.atpota.tracker.dataset':
    case 'to.atpota.tracker.game':
    case 'to.atpota.tracker.project':
      return 'tracker';
    case 'to.atpota.tracker.challenge':
      return 'challenge';
    default:
      return 'post';
  }
}

// How the actor is named in the sentence. Plain text "@handle" (NOT a real
// mention facet) so we don't also ping the actor. Falls back to "Someone".
function actorName(n) {
  return n?.actor_handle ? `@${n.actor_handle}` : 'Someone';
}

// The core sentence for a notification. Returns a plain string (no leading
// mention, no trailing link — the agent adds those per channel).
export function notificationBody(n) {
  const who = actorName(n);
  const rec = n?.record || {};
  switch (n?.type) {
    case 'challenge_invite': {
      const name = rec.name ? ` “${rec.name}”` : '';
      return `${who} invited you to a challenge${name}.`;
    }
    case 'challenge_join':
      return `${who} joined your challenge.`;
    case 'comment': {
      const text = String(rec.text || '').trim();
      const snippet = text ? ` “${text.length > 140 ? text.slice(0, 139) + '…' : text}”` : '';
      return `${who} replied to you${snippet}.`;
    }
    case 'follow':
      return `${who} started following you.`;
    case 'like':
      return `${who} liked your ${subjectNoun(n.subject_collection)}.`;
    case 'referral':
      return `${who} joined through your invite.`;
    default:
      return `${who} sent you a notification.`;
  }
}

// Cap a post/message to a safe grapheme-ish length (Bluesky posts are 300
// graphemes; DMs are longer, but keeping both tidy is fine). Counts by code
// points so we don't split a surrogate pair.
export function clip(text, max = 280) {
  const cps = Array.from(text);
  if (cps.length <= max) return text;
  return cps.slice(0, max - 1).join('') + '…';
}
