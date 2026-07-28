import { cx } from '../../utils/grain.js'

/**
 * Banner — an inline notice in a bordered rectangle. Quiet by default; `err`
 * turns it red, which is the only semantic colour Grain keeps.
 *
 *   <Banner action={<Btn size="sm" onClick={retry}>Retry</Btn>}>
 *     The feed is offline. Your logs are still saving.
 *   </Banner>
 */
export default function Banner({ tone = 'dim', action, className, children, ...rest }) {
  return (
    <div
      className={cx('g-banner', tone === 'err' && 'g-banner--err', className)}
      role={tone === 'err' ? 'alert' : undefined}
      {...rest}
    >
      <div className="g-spread">
        <span className="g-grow">{children}</span>
        {action}
      </div>
    </div>
  )
}
