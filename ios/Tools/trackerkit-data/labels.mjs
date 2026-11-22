// utils/labels.js#labelOf over a wide set of raw `color` values, for
// LabelsTests to hold the Swift port against (04 §2.13, §5.12): every
// three-digit hex, a spread of six-digit ones (a third of them beside the
// saturation and lightness cut-offs), every six-digit hex that sits on the
// saturation cut-off itself, and the strings that are not a hex.
export default function register({ fixture, load, fail }) {
  fixture(
    'labels-of-hex',
    async () => {
      const { labelOf, labelName, LABEL_IDS } = await load('src/utils/labels.js')
      // One letter a label, so a row of answers is one string.
      const codes = { brick: 'b', slate: 's', mustard: 'm', moss: 'o', plum: 'p', kraft: 'k' }
      const none = '-'
      if (LABEL_IDS.join() !== Object.keys(codes).join()) fail(`labels.js has the labels ${LABEL_IDS.join(', ')}: give each a code letter here`)
      const code = (raw) => {
        const id = labelOf(raw)
        return id === null ? none : (codes[id] ?? fail(`labelOf(${JSON.stringify(raw)}) answered ${JSON.stringify(id)}`))
      }

      // Every #rgb: grid[r] holds the 256 answers for that red digit, green
      // digit by green digit, blue digit by blue digit.
      const digits = '0123456789abcdef'
      const grid = [...digits].map((r) => [...digits].flatMap((g) => [...digits].map((b) => code(`#${r}${g}${b}`))).join(''))

      // Six-digit hexes from a fixed walk (the LCG of Numerical Recipes), so
      // the file never changes: any colour, then near-greys (beside the
      // saturation cut-off), near-blacks and near-whites (beside the two
      // lightness cut-offs).
      let state = 0x6c616265
      const next = (lo, hi) => {
        state = (Math.imul(state, 1664525) + 1013904223) >>> 0
        return lo + ((state >>> 8) % (hi - lo + 1))
      }
      const clamp = (v) => Math.min(255, Math.max(0, v))
      const hex = (r, g, b) => [r, g, b].map((v) => v.toString(16).padStart(2, '0')).join('')
      const hexes = []
      for (let i = 0; i < 1024; i++) hexes.push(hex(next(0, 255), next(0, 255), next(0, 255)))
      for (let i = 0; i < 256; i++) {
        const base = next(60, 200)
        hexes.push(hex(base, clamp(base + next(-36, 36)), clamp(base + next(-36, 36))))
      }
      for (let i = 0; i < 256; i++) hexes.push(hex(next(0, 45), next(0, 45), next(0, 45)))
      for (let i = 0; i < 256; i++) hexes.push(hex(next(215, 255), next(215, 255), next(215, 255)))
      // 32 hexes a row, with the JS's answer for each.
      const rows = (list) => {
        const out = []
        for (let i = 0; i < list.length; i += 32) {
          // Upper case and no # on every other row: both are read the same.
          const spelled = list.slice(i, i + 32).map((h) => ((i / 32) % 2 ? h.toUpperCase() : `#${h}`))
          out.push({ hex: spelled.join(' '), codes: spelled.map(code).join('') })
        }
        return out
      }
      const samples = rows(hexes)

      // The hexes on the saturation cut-off itself. labelOf drops a colour
      // whose saturation is under 0.12, so one at exactly 0.12 keeps its
      // label, and only such a hex tells `<` from `<=`. The walk above never
      // lands on one, and no #rgb can. hexToHsl is not exported, so its
      // lightness and saturation are spelled again here, only to choose
      // what to ask: the answers are labelOf's. Saturation follows from the
      // largest and the smallest channel, so those pairs are walked, then
      // every hex that has the pair.
      const CUT = 0.12
      const onCut = []
      for (let hi = 1; hi < 256; hi++) {
        for (let lo = 0; lo < hi; lo++) {
          const [max, min] = [hi / 255, lo / 255]
          const l = (max + min) / 2
          if ((max - min) / (1 - Math.abs(2 * l - 1) || 1) !== CUT) continue
          for (let r = lo; r <= hi; r++) {
            for (let g = lo; g <= hi; g++) {
              for (let b = lo; b <= hi; b++) if (Math.max(r, g, b) === hi && Math.min(r, g, b) === lo) onCut.push(hex(r, g, b))
            }
          }
        }
      }
      if (!onCut.length) fail(`no six-digit hex has a saturation of exactly ${CUT} any more: read labels.js#hexToHsl and labelOf, and choose the cut-off cases again`)

      // What is not a six- or three-digit hex, and ids as people type them.
      const strings = [
        'brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'Brick', 'SLATE', ' MOSS ', '\tKraft\n', '\u00a0plum\ufeff', '\u212araft',
        'grey', 'gray', 'none', 'GREY', ' None ', 'gre', 'greys', 'teal', 'red', 'mo ss', 'brick moss', 'brick,', '',
        ' ', '\u0085moss', '\u200bmoss', '#', '#f', '#ff', '#ffff', '#fffff', '#fffffff', '#c8432b80', '#12345', '#ggg', '#gggggg',
        '##abc', '# abc', '#abc ', ' #abc', 'abc', 'ABC', 'aBcDeF', '#ABCDEF', '0x3e6ca0', 'rgb(200, 67, 43)', '#c8432b', 'C8432B',
        '\uff23\uff18\uff14\uff13\uff12\uff22', '#\u0661\u0662\u0663', 'a\ud83d\ude00', '\u0130', 'bri\u0307ck', 'BR\u0130CK',
      ]
      return {
        ids: LABEL_IDS,
        names: LABEL_IDS.map((id) => labelName(id)),
        noneName: labelName(null),
        codes: { ...codes, none },
        digits,
        grid,
        samples,
        cutOff: rows(onCut),
        // `units` is the string as UTF-16 code units, which is what a test
        // builds it from: several hold a character no editor shows. `raw`
        // spells the same string for a reader.
        strings: strings.map((raw) => ({
          raw: raw.replace(/[^\x20-\x7e]/g, (c) => `\\u${c.charCodeAt(0).toString(16).padStart(4, '0')}`),
          units: [...raw].flatMap((c) => [...Array(c.length).keys()].map((k) => c.charCodeAt(k))),
          label: labelOf(raw),
        })),
      }
    },
    { depth: 2 },
  )
}
