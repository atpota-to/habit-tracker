// Layout helpers for the controls sections (10 to 14). Gallery only.
//
//   <Demos>                     a grid of phone-width columns
//     <Demo title="Footer" surface="page|canvas|dark|solid" color="brick" wide>
//       ...
//     </Demo>
//   </Demos>
//   <Stack>, <Row>, <Note>: spacing and a small caption.
import s from './controls-demo.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export function Demos({ children, wide = false }) {
  return <div className={cx(s.demos, wide && s.demosWide)}>{children}</div>
}

export function Demo({ title, note, surface = 'page', color, wide = false, tall = false, flush = false, snug = false, children }) {
  const surfaceProps =
    surface === 'dark'
      ? { 'data-surface': 'dark' }
      : surface === 'solid'
        ? { 'data-surface': 'solid', 'data-label': color || 'grey' }
        : color
          ? { 'data-label': color }
          : {}
  return (
    <div className={cx(s.demo, wide && s.wide)}>
      <h3 className={s.title}>{title}</h3>
      {note && <p className={s.note}>{note}</p>}
      <div className={cx(s.stage, s[surface], tall && s.tall, flush && s.flush, snug && s.snug)} {...surfaceProps}>
        {children}
      </div>
    </div>
  )
}

export function Stack({ gap = 'md', children, className }) {
  return <div className={cx(s.stack, s[`gap-${gap}`], className)}>{children}</div>
}

export function Row({ children, wrap = false, nowrap = false, align, className }) {
  return (
    <div className={cx(s.row, wrap && s.wrap, nowrap && s.nowrap, align === 'end' && s.alignEnd, className)}>
      {children}
    </div>
  )
}

export function Note({ children }) {
  return <p className={s.caption}>{children}</p>
}
