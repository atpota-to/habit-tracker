// The app's mark and name (first run's top row, the sign-in pages, the
// landing, the public bar). The mark is ui/BrandMark (D-32); the name lives
// in src/constants/app.js with the manifest's and the share cards'.
// Decorative next to a page that names itself; `hidden={false}` where it is
// a link's words (the public bar).
import { APP_NAME } from '../../constants/app.js'
import { BrandMark } from '../../ui'
import s from './Brand.module.css'

export { APP_NAME }

export default function Brand({ size = 'md', hidden = true, className }) {
  return (
    <span className={[s.brand, className].filter(Boolean).join(' ')} aria-hidden={hidden ? 'true' : undefined}>
      <BrandMark size={size === 'sm' ? 30 : 34} />
      <span className={s.name}>{APP_NAME}</span>
    </span>
  )
}
