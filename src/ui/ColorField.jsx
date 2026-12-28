// ColorField: pick any colour (spec 5, D-36): a field of one hue's shades
// (paler to the left, darker to the foot) and the hue slider under it.
//
//   const [hsv, setHsv] = useState({ h: 328, s: 0.8, v: 0.76 })
//   <ColorField hue={hsv.h} saturation={hsv.s} brightness={hsv.v}
//     color={hsvToHex(hsv)} onChange={setHsv} />
//
// The field answers a press and a drag anywhere on it. Its thumb is a
// slider for the keyboard: the arrows move it a step (Shift: ten), left and
// right through the saturation, up and down through the brightness; Home
// and End go to the palest and the fullest, Page Up and Page Down to the
// lightest and the darkest. It says both figures as its value. The hue is a
// native range input, so it takes the arrows, Home and End itself. Pair it
// with a hex field: typing one is the way in that needs neither.
//
// Props
//   hue          0 to 360
//   saturation   0 to 1
//   brightness   0 to 1 (HSV's value)
//   color        the hex these make, painted inside the thumb
//   onChange     ({ h, s, v }) => void
//   shadeLabel, hueLabel   names for the two controls ("Shade", "Hue")
import { useRef } from 'react'
import s from './ColorField.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const clamp = (n) => Math.min(1, Math.max(0, n))
const pct = (n) => Math.round(n * 100)

export default function ColorField({ hue = 0, saturation = 0, brightness = 0, color, onChange, shadeLabel = 'Shade', hueLabel = 'Hue', className }) {
  const area = useRef(null)
  const dragging = useRef(false)
  const set = (next) => onChange?.({ h: hue, s: saturation, v: brightness, ...next })

  const fromPoint = (e) => {
    const box = area.current?.getBoundingClientRect()
    if (!box?.width || !box.height) return
    set({ s: clamp((e.clientX - box.left) / box.width), v: clamp(1 - (e.clientY - box.top) / box.height) })
  }
  const onPointerDown = (e) => {
    if (e.button) return
    dragging.current = true
    e.currentTarget.setPointerCapture?.(e.pointerId)
    fromPoint(e)
  }
  const onPointerMove = (e) => {
    if (dragging.current) fromPoint(e)
  }
  const stop = () => {
    dragging.current = false
  }
  const onKeyDown = (e) => {
    const step = e.shiftKey ? 0.1 : 0.01
    const moves = {
      ArrowLeft: { s: clamp(saturation - step) },
      ArrowRight: { s: clamp(saturation + step) },
      ArrowUp: { v: clamp(brightness + step) },
      ArrowDown: { v: clamp(brightness - step) },
      Home: { s: 0 },
      End: { s: 1 },
      PageUp: { v: 1 },
      PageDown: { v: 0 },
    }
    const next = moves[e.key]
    if (!next) return
    e.preventDefault()
    set(next)
  }

  return (
    <div className={cx(s.root, className)}>
      <div
        ref={area}
        className={s.area}
        data-hue=""
        style={{ '--hue': Math.round(hue) }}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={stop}
        onPointerCancel={stop}
      >
        <span
          role="slider"
          tabIndex={0}
          className={s.thumb}
          aria-label={shadeLabel}
          aria-valuemin={0}
          aria-valuemax={100}
          aria-valuenow={pct(saturation)}
          aria-valuetext={`Saturation ${pct(saturation)}%, brightness ${pct(brightness)}%`}
          style={{ left: `${saturation * 100}%`, top: `${(1 - brightness) * 100}%`, '--picked': color }}
          onKeyDown={onKeyDown}
        />
      </div>
      <input
        type="range"
        className={s.hue}
        data-hue=""
        style={{ '--hue': Math.round(hue) }}
        min={0}
        max={360}
        step={1}
        value={Math.round(hue)}
        aria-label={hueLabel}
        aria-valuetext={`${Math.round(hue)} degrees`}
        onChange={(e) => set({ h: Number(e.target.value) })}
      />
    </div>
  )
}
