// The top of the Trackers screens (D4, D5, DD3; Insights, D-51): the title
// with Search and New on a phone (the search field opens under the title),
// or the search field and the List | Board | Insights switch beside the
// title on desktop (New is the sidebar's). The phone's switch sits under
// the title, across the width.
// PastLimitNote is what the list and the board say once, over their
// trackers, while some are read only past the free limit (D-43): how many,
// why, and Support the app.
import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, IconButton, Icons, SearchField } from '../../ui'
import { ScreenHeader } from '../../app/Screen.jsx'
import { focusSearch, useShortcuts } from '../../app/keyboard.js'
import { NEW_TRACKER_PATH } from '../../app/nav.js'
import { useCheckinDevice } from '../../state/checkinDevice.js'
import { useRoom } from '../../state/trackerStore.js'
import { pastLimitWords } from '../../utils/limits.js'
import LimitNote from '../shared/LimitNote.jsx'
import ViewSwitch from './ViewSwitch.jsx'
import s from './Trackers.module.css'

export function TrackersHeader({ view, titleId, phone, query, setQuery, search, searchOpen, setSearchOpen }) {
  const { keyboardShortcuts } = useCheckinDevice()
  // "/" focuses search everywhere (spec §8). Under 1000px the field only
  // exists once opened, so "/" opens it (TrackersPhoneTop then focuses it).
  useShortcuts({
    '/': () => {
      if (focusSearch()) return true
      if (!phone) return false
      setSearchOpen(true)
      return true
    },
  })
  const actions = phone ? (
    <>
      <IconButton
        label="Search trackers"
        icon={<Icons.search size={20} />}
        aria-expanded={searchOpen}
        onClick={() => {
          if (searchOpen) setQuery('')
          setSearchOpen(!searchOpen)
        }}
      />
      <Button variant="primary" size="sm" pill icon={<Icons.plus size={18} />} href={NEW_TRACKER_PATH} linkAs={Link}>
        New
      </Button>
    </>
  ) : (
    <>
      <SearchField
        size="sm"
        label="Search trackers"
        placeholder="Search trackers"
        kbd={keyboardShortcuts ? '/' : undefined}
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        onClear={() => setQuery('')}
        data-shortcut="search"
        className={s.deskSearch}
      />
      <ViewSwitch value={view} search={search} />
    </>
  )
  // One header for both views, at the page's own measure: the search and the
  // switch hold still when the switch is pressed (the list under it keeps
  // its 760px).
  return <ScreenHeader title="Trackers" titleId={titleId} actions={actions} />
}

/** Under the title on a phone: the search field once opened, then the switch. */
export function TrackersPhoneTop({ view, query, setQuery, search, searchOpen, setSearchOpen }) {
  const field = useRef(null)
  const [focusNext, setFocusNext] = useState(false)
  useEffect(() => {
    if (searchOpen && focusNext) {
      field.current?.focus()
      setFocusNext(false)
    }
  }, [searchOpen, focusNext])
  useEffect(() => {
    if (searchOpen) setFocusNext(true)
  }, [searchOpen])
  return (
    <>
      {searchOpen && (
        <div className={s.searchRow}>
          <SearchField
            ref={field}
            label="Search trackers"
            placeholder="Search trackers"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onClear={() => setQuery('')}
            onKeyDown={(e) => {
              if (e.key === 'Escape' && !query) setSearchOpen(false)
            }}
            data-shortcut="search"
          />
        </div>
      )}
      <ViewSwitch value={view} stretch search={search} className={s.switchRow} />
    </>
  )
}

/**
 * Over the trackers of either view while some are past the free limit: the
 * one place Trackers says why rows and tiles read "read only", with Support
 * the app beside it (spec §6 "Free limits"). Nothing while there is room.
 */
export function PastLimitNote() {
  const room = useRoom()
  const words = pastLimitWords(room)
  if (!words) return null
  return <LimitNote className={s.pastLimit}>{words}</LimitNote>
}
