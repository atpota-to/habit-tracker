# Brand kit

The app's mark and banners as files, for places outside the app: profile
pictures, store listings, decks, link previews made by hand. The app's own
icons (the PWA icons, the favicon, the notification badge) are in `public/`
and are not these files.

Everything here is generated. The mark is one drawing,
`src/ui/brandMark.js`, coloured by the `--brand-*` tokens in
`src/ui/tokens.css`; the banners are `scripts/brand/banners.mjs`. To change
anything, edit the source, then run `node scripts/brand/render-brand.mjs` and
commit what it writes. Don't edit the files in this folder by hand.

## The mark

A sheet of days, tilted, on two sheets of paper, on the app's ink tile. Each
row is a tracker and each cell a day; the filled cells spell an E. The
decision and its reasons are D-40 in `docs/design/decisions.md`.

| File | Use it for |
| --- | --- |
| `avatar/avatar-1024.png` (also 800, 512, 400) | A profile picture. Square, ink to the edges; the drawing is sized to stay inside the circle a site cuts from it. |
| `avatar/avatar-circle-1024.png` (also 512) | The same, already cut to a circle, transparent outside it. For a page that won't cut it for you. |
| `avatar/avatar.svg` | The profile picture as a vector. |
| `icon/png/icon-square-<size>.png` | An app icon where the platform rounds the corners itself (app stores, iOS). Full square, no rounding. Sizes 1024 to 16. |
| `icon/png/icon-rounded-<size>.png` | The icon with its corners already rounded, transparent outside them. For web pages, documents and decks. |
| `icon/png/icon-maskable-<size>.png` | Android and installed web apps, which cut their own shape from the icon. The drawing is smaller, with a wide margin. |
| `icon/svg/*.svg` | Vectors of the three. The soft shadow under each sheet is an SVG filter, which some older tools leave out; the PNGs always carry it. |

Under about 24 pixels the three sheets run together. The app's favicon
(`public/favicon.svg`) draws two sheets, a little larger, for that reason;
prefer it to `icon-square-16.png` for a tab or a list.

The mark's own picture is the same on light and dark pages. Its tile is the
app's ink, `#17161D`.

## Banners

Five, each 3 to 1. `-3000x1000` is the one to upload (Bluesky, and X at double
size); `-1500x500` is the same at half the size.

| File | What it is |
| --- | --- |
| `banners/banner-1-board-*` | The landing page as a strip: the headline and a sample week's tiles. |
| `banners/banner-2-sheet-*` | The mark's sheet as two weeks, a row a tracker and a cell a day. |
| `banners/banner-3-cards-*` | Four questions from an evening check-in. |
| `banners/banner-4-tiles-*` | The board alone, dark, at the mark's tilt. No words. |
| `banners/banner-5-wordmark-*` | The mark's E in cells, then the rest of the name. |

The lower left of each banner is kept free of words, since a profile picture
sits over that corner on most sites. They are drawings in the app's look, not
screenshots, and their figures are the landing page's sample week.

## Colours and type

The mark's colours, as `src/ui/tokens.css` has them:

| | Hex | Token |
| --- | --- | --- |
| Tile | `#17161D` | `--checkin` |
| Front sheet | `#FFFFFF` | `--brand-sheet` |
| Paper | `#D5D3DC` | `--brand-paper` |
| Paper, furthest | `#A9A7B3` | `--brand-paper-far` |
| Empty cell | `#E8E8E8` | `--brand-cell` |
| Brick | `#C8432B` | `--brand-brick` |
| Mustard | `#F2B53A` | `--brand-mustard` |
| Moss | `#1F7A50` | `--brand-moss` |
| Slate | `#2563C9` | `--brand-slate` |
| Plum | `#5B47D6` | `--brand-plum` |

The name is set in Gabarito at weight 800; other text is Rethink Sans. Both
are open fonts (SIL Open Font License), installed from `@fontsource`.

## Rendering

```
node scripts/brand/render-brand.mjs            # everything
node scripts/brand/render-brand.mjs mark       # only the icons and pictures
node scripts/brand/render-brand.mjs banners    # only the banners
node scripts/icons/render-icons.mjs            # the app's own icons, in public/
```

Both need Playwright and a Chromium, which are not in `package.json` (a
global `playwright` or a local `playwright-core`). A PNG's bytes can differ
between Chromium versions without the picture changing.
