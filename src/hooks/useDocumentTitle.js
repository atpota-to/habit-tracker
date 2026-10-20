// useDocumentTitle(title): the browser tab's (and a screen reader's) name
// for a signed-out page, a public page or first run (WCAG 2.4.2): "Sign in ·
// [App name]", "Mira Okafor · [App name]". A falsy title leaves the tab as it
// is, so a page that only names itself signed out passes null signed in. The
// title before it comes back when the page goes, so the signed-in app keeps
// index.html's own.
import { useEffect } from 'react'

export function useDocumentTitle(title) {
  useEffect(() => {
    if (typeof document === 'undefined' || !title) return undefined
    const before = document.title
    document.title = title
    return () => {
      document.title = before
    }
  }, [title])
}

export default useDocumentTitle
