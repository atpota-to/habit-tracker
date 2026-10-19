// SkipLink: the first stop on every page, hidden until it takes focus; it
// moves focus to the screen's <main id="main">. A button-like link that
// never touches history (a hash change would be a router navigation).
import { focusMain } from './useRouteFocus.js'
import s from './SkipLink.module.css'

export default function SkipLink() {
  return (
    <a
      href="#main"
      className={`sr-focusable ${s.skip}`}
      onClick={(e) => {
        e.preventDefault()
        const main = document.getElementById('main')
        if (main) {
          main.focus()
          main.scrollIntoView({ block: 'start' })
        }
      }}
    >
      Skip to content
    </a>
  )
}
