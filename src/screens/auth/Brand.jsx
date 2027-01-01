// The app's mark and name (first run's top row, the sign-in pages, the
// landing, the public bar), with a tag saying it is a beta while it is one
// (APP_STAGE). The mark is ui/BrandMark (D-42); the name and the stage live
// in src/constants/app.js with the manifest's and the share cards'.
// Decorative next to a page that names itself; `hidden={false}` where it is
// a link's words (the public bar) or the one place that says it is a beta
// (the landing). `fold`: in a row with more to carry (first run's top row,
// beside its progress), the name gives way under 380px and the mark stands
// for it.
import { APP_NAME, APP_STAGE } from '../../constants/app.js'
import { BrandMark, Chip } from '../../ui'
import s from './Brand.module.css'

export { APP_NAME }

export default function Brand({ size = 'md', hidden = true, fold = false, className }) {
  return (
    <span className={[s.brand, fold && s.fold, className].filter(Boolean).join(' ')} aria-hidden={hidden ? 'true' : undefined}>
      <BrandMark size={size === 'sm' ? 30 : 34} />
      <span className={s.name}>{APP_NAME}</span>
      {/* A real space (the flex box draws none): "Ethogram Beta", not "EthogramBeta". */}
      {APP_STAGE ? ' ' : null}
      {APP_STAGE && <Chip tone="badge">{APP_STAGE}</Chip>}
    </span>
  )
}
