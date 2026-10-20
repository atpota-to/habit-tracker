// The gallery's sections: every ./sections/*.jsx, in file-name order. Each
// module exports `title` (a string) and `Section` (a component that receives
// { theme: 'light' | 'dark' }). Name a file NN-Name.jsx to place it.
const modules = import.meta.glob('./sections/*.jsx', { eager: true })

export const SECTIONS = Object.keys(modules)
  .sort()
  .map((path) => {
    const name = path.replace(/^.*\//, '').replace(/\.jsx$/, '')
    const mod = modules[path]
    return { name, slug: name.replace(/^\d+-/, '').toLowerCase(), title: mod.title || name, Section: mod.Section }
  })
  .filter((s) => typeof s.Section === 'function')

// ?section= accepts the file name ("00-Tokens") or the name without its
// number ("tokens"), in any case.
export function findSection(query) {
  const q = String(query || '').toLowerCase()
  return SECTIONS.find((s) => s.name.toLowerCase() === q || s.slug === q) || null
}
