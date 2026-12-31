// What the iPhone and iPad app adds, under the landing's "Coming soon to
// iPhone and iPad" (the owner's ask, 2026-12-31). The app is built and not
// yet on the App Store (docs/ios/README.md), so the section says it is
// coming and nothing here is a link. Each card says only what the app does
// today: Apple Health behind its opt-in, with its figures on the device
// unless a tracker's are copied into the account (docs/ios/port/25); the
// Shortcuts actions, Siri and Spotlight (21); the three widgets, the three
// Control Center controls and the running clock's Live Activity (21).
//
// The web's alone: the iOS app's own landing doesn't draw it (00 §7, C-303).
import { Icons } from '../../ui'
import WordCards from './WordCards.jsx'

export const IOS_WORDS = [
  {
    id: 'health',
    icon: <Icons.heart size={20} />,
    word: 'Apple Health',
    text: 'Fill a tracker in from Apple Health, or save what you log to it. It’s off until you turn it on, and figures from Health stay on your device unless you copy them into your account.',
  },
  {
    id: 'shortcuts',
    icon: <Icons.bubble size={20} />,
    word: 'Shortcuts and Siri',
    text: 'Log a value, mark a habit done or start a timer from Shortcuts, Siri or Spotlight.',
  },
  {
    id: 'widgets',
    icon: <Icons.form size={20} />,
    word: 'Widgets',
    text: 'Your next check-in and today’s progress on the Home Screen, controls in Control Center, and a Live Activity while a timer runs.',
  },
]

export default function IosSoon({ layout = 'stack', className }) {
  return <WordCards words={IOS_WORDS} layout={layout} className={className} />
}
