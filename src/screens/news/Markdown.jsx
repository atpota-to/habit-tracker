// An update's text, drawn from utils/markdown.js's blocks: no HTML is ever
// taken from it, and a link only goes to http, https or mailto
// (markdown.js#safeHref). One to the app itself moves in the app; any other
// opens beside it. Headings start at h2, under the page's title.
import { Fragment, useMemo } from 'react'
import { Link } from 'react-router-dom'
import { APP_ORIGIN } from '../../constants/app.js'
import { markdownBlocks } from '../../utils/markdown.js'
import s from './News.module.css'

/** The path in the app an address leads to, or null for one outside it. */
function pathInApp(href) {
  try {
    const url = new URL(href)
    return url.origin === APP_ORIGIN ? `${url.pathname}${url.search}${url.hash}` : null
  } catch {
    return null
  }
}

function Inline({ nodes }) {
  return nodes.map((n, i) => {
    switch (n.type) {
      case 'strong':
        return (
          <strong key={i}>
            <Inline nodes={n.children} />
          </strong>
        )
      case 'em':
        return (
          <em key={i}>
            <Inline nodes={n.children} />
          </em>
        )
      case 'code':
        return <code key={i}>{n.text}</code>
      case 'br':
        return <br key={i} />
      case 'link': {
        const words = <Inline nodes={n.children} />
        const to = pathInApp(n.href)
        if (to) {
          return (
            <Link key={i} to={to}>
              {words}
            </Link>
          )
        }
        return (
          <a key={i} href={n.href} target="_blank" rel="noopener noreferrer">
            {words}
          </a>
        )
      }
      default:
        return <Fragment key={i}>{n.text}</Fragment>
    }
  })
}

function Blocks({ blocks }) {
  return blocks.map((b, i) => {
    switch (b.type) {
      case 'h': {
        const H = b.level > 2 ? 'h3' : 'h2'
        return (
          <H key={i}>
            <Inline nodes={b.children} />
          </H>
        )
      }
      case 'ul':
      case 'ol': {
        const L = b.type
        return (
          <L key={i} start={b.start > 1 ? b.start : undefined}>
            {b.items.map((item, j) => (
              <li key={j}>
                <Inline nodes={item} />
              </li>
            ))}
          </L>
        )
      }
      case 'quote':
        return (
          <blockquote key={i}>
            <Blocks blocks={b.children} />
          </blockquote>
        )
      case 'code':
        // It scrolls sideways where a line is long, so it can be Tabbed to.
        return (
          <pre key={i} tabIndex={0} role="region" aria-label="Code">
            <code>{b.text}</code>
          </pre>
        )
      case 'hr':
        return <hr key={i} />
      default:
        return (
          <p key={i}>
            <Inline nodes={b.children} />
          </p>
        )
    }
  })
}

/** `text` in Markdown; or `plain`, words with no marks, a paragraph a line. */
export default function Markdown({ text, plain }) {
  const blocks = useMemo(() => (text ? markdownBlocks(text) : String(plain || '').split(/\n+/).filter((l) => l.trim()).map((l) => ({ type: 'p', children: [{ type: 'text', text: l }] }))), [text, plain])
  return (
    <div className={s.prose}>
      <Blocks blocks={blocks} />
    </div>
  )
}
