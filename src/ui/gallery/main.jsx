// Entry for ui-gallery.html (dev only). This is the gallery's composition
// root, so it is the one file under src/ui allowed to import src/app (the
// theme switch); the primitives themselves never do (architecture rule 1,
// enforced by scripts/design/check-tokens.mjs).
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import '../fonts.css'
import '../tokens.css'
import '../base.css'
import '../splash.css'
import { initTheme, setTheme } from '../../app/theme.js'
import Gallery from './Gallery.jsx'

const params = new URLSearchParams(window.location.search)
const pinned = params.get('theme')
if (pinned === 'light' || pinned === 'dark') setTheme(pinned, { persist: false })
else initTheme()

createRoot(document.getElementById('root')).render(
  <StrictMode>
    <Gallery only={params.get('section')} />
  </StrictMode>,
)
