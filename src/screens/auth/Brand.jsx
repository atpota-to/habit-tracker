// The app's mark and name (D0a's top row, the sign-in pages, the landing).
// The name is the placeholder until decision D-14 picks one (spec 10.7); it
// lives in src/constants/app.js with the manifest's and the share cards'.
// Decorative next to a page that names itself; `as="span"` inside a link.
import { APP_NAME } from '../../constants/app.js'
import s from './Brand.module.css'

export { APP_NAME }

export default function Brand({ size = 'md', hidden = true, className }) {
  return (
    <span className={[s.brand, size === 'sm' ? s.sm : null, className].filter(Boolean).join(' ')} aria-hidden={hidden ? 'true' : undefined}>
      <span className={s.mark}>
        <span className={s.dot} />
      </span>
      <span className={s.name}>{APP_NAME}</span>
    </span>
  )
}
