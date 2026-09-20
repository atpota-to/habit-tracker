import { useEffect, useState } from 'react'
import DiscoverTrackerCard from './DiscoverTrackerCard.jsx'
import { Words, Group, Empty, SkeletonLines, TextInput } from './mt/index.js'
import { SUBSTRATE_ORDER, SUBSTRATE_META } from '../constants/kinds.js'
import { loadDiscoverTrackers, isDiscoveryConfigured } from '../services/discoveryService.js'

const FILTERS = ['all', ...SUBSTRATE_ORDER]

// DISCOVER — public tracks other people made (MULTITRACK §G "Sessions").
//
// A search line, one row of filter words over another of sort words, then a
// run of rows with a Save word. No grid of cards, no chips: a choice is a row
// of words with an ink line under the chosen one.
export default function DiscoverView({ sort = 'popular', onSortChange }) {
  const [kind, setKind] = useState('all')
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState('loading')
  const [items, setItems] = useState([])
  const [configured, setConfigured] = useState(isDiscoveryConfigured())

  useEffect(() => {
    let cancelled = false
    setStatus('loading')
    const t = setTimeout(
      () => {
        loadDiscoverTrackers({ kind, sort, search })
          .then((res) => {
            if (cancelled) return
            setConfigured(res.configured)
            setItems(res.items)
            setStatus('ready')
          })
          .catch(() => {
            if (!cancelled) setStatus('error')
          })
      },
      search ? 250 : 0,
    ) // debounce typing
    return () => {
      cancelled = true
      clearTimeout(t)
    }
  }, [kind, sort, search])

  if (!configured) {
    return (
      <Empty
        title="Not switched on yet"
        copy="Public tracks show up here once the shared index is live. You will be able to save any of them to your own list in one tap."
      />
    )
  }

  return (
    <div className="mt-feed-disc">
      <div className="mt-feed-search">
        <TextInput
          type="search"
          value={search}
          onChange={setSearch}
          placeholder="Search public tracks"
          label="Search public tracks"
          autoCapitalize="off"
          autoCorrect="off"
          spellCheck={false}
        />
      </div>

      <div className="mt-feed-filters">
        <Words
          value={kind}
          onChange={setKind}
          ariaLabel="Kind"
          options={FILTERS.map((f) => ({ id: f, label: f === 'all' ? 'All' : SUBSTRATE_META[f].label }))}
        />
        {onSortChange ? (
          <Words
            value={sort}
            onChange={onSortChange}
            ariaLabel="Order"
            options={[
              { id: 'popular', label: 'Popular' },
              { id: 'recent', label: 'Recent' },
            ]}
          />
        ) : null}
      </div>

      {/* Skeletons stand in for structure whose content is unknown — while a
          refinement is in flight the previous results stay on screen and swap
          in place, instead of flashing placeholder rows per keystroke. */}
      {status === 'loading' && items.length === 0 ? (
        <SkeletonLines n={6} />
      ) : status === 'error' ? (
        <Empty title="Out of reach" copy="Couldn’t reach the shared index. Try again shortly." />
      ) : status === 'ready' && items.length === 0 ? (
        <Empty
          title={search ? 'Nothing matches' : 'No public tracks yet'}
          copy={search ? `Nothing matches “${search.trim()}”.` : 'When someone makes a track public, it shows up here.'}
        />
      ) : (
        <Group as="ul">
          {items.map((it) => (
            <li key={it.uri}>
              <DiscoverTrackerCard item={it} />
            </li>
          ))}
        </Group>
      )}
    </div>
  )
}
