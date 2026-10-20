// After "Show older" (History, Journal) the first new row takes focus: its
// first button (the ⋯), else the row itself. The last page takes the button
// away, so without this focus would fall to <body> (spec §8).
//
//   focusRowAt(() => [...list.querySelectorAll(':scope > li')], countBefore)
//
// `rows` is read after the next frame, once the new rows are drawn.
export function focusRowAt(rows, index) {
  const go = () => {
    const row = rows()[index]
    if (!row) return
    const button = row.querySelector('button')
    if (button) return button.focus()
    row.setAttribute('tabindex', '-1')
    row.focus()
  }
  if (typeof requestAnimationFrame === 'function') requestAnimationFrame(go)
  else setTimeout(go, 0)
}
