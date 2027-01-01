// A profile's head and its tabs (D15), drawn once for someone's profile
// (Profile.jsx) and your own on You (you/You.jsx), so the two always match:
// the picture, the name, the handle, the bio, the level and streak chips,
// followers and following, and a row of buttons. It only lays out what it is
// given; who may see what, and what each button does, is the screen's.
//
//   <ProfileHead top={<BackLink …/>} avatarName={name} avatarUrl={url}
//     title={<h1 id={id} className={s.name}>Mira</h1>} handle={<p …>@mira.test</p>}
//     bio="…" chips={['Level 14 · Dedicated']} followers={{ figure, noun, href }} … />
//   <ProfileTabs tab={tab} hrefOf={(t) => profilePath(actor, t)} />
import { forwardRef, useEffect, useRef } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { Avatar, Chip, Segmented, Skeleton } from '../../ui'
import { FIRST_OF_VISIT, isPushed } from '../../app/nav.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { PROFILE_TABS } from '../../utils/friendsProfile.js'
import s from './Profile.module.css'

/** A click the browser takes itself (a new tab or window), or one already handled. */
export const modified = (e) => e && (e.defaultPrevented || e.button > 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey)

/**
 * Props
 *   top           a row over the picture (the way back and More); none on You
 *   beside        what sits at the right, level with the picture (You's
 *                 Settings and Notifications)
 *   avatarName, avatarUrl   the picture
 *   title         the name's line, with the page's h1 in it (Profile.module.css .name)
 *   handle        the handle's line, drawn as given
 *   bio           words, or nothing
 *   meta          false leaves out the chips and the counts
 *   chips         the level and the streak, as words (empty ones are left out)
 *   chipLoading   hold the level's place while it reads
 *   followers, following   `{ figure, noun, href }`
 *   actions       the row of buttons, and `actionsRef` to reach it
 */
export function ProfileHead({ top, beside, avatarName, avatarUrl, title, handle, bio, meta = true, chips = [], chipLoading = false, followers, following, actions, actionsRef }) {
  const said = chips.filter(Boolean)
  const face = <Avatar name={avatarName} src={avatarUrl || undefined} size={76} />
  return (
    <header className={s.head}>
      {top && <div className={s.backRow}>{top}</div>}
      <div className={beside ? `${s.who} ${s.whoTop}` : s.who}>
        {beside ? (
          <div className={s.faceRow}>
            {face}
            <span className={s.beside}>{beside}</span>
          </div>
        ) : (
          face
        )}
        {title}
        {handle}
        {bio && <p className={s.bio}>{bio}</p>}
        {meta && (
          // Two groups that wrap whole (the chips, then the counts), so a
          // phone never leaves "180 following" alone on a line.
          <div className={s.meta}>
            {(said.length > 0 || chipLoading) && (
              <span className={s.chips}>
                {/* The level's place while it reads, a "Level 14 · Dedicated" wide, so the counts barely move when it lands. */}
                {chipLoading && <Skeleton width={128} height={28} radius={14} />}
                {said.map((words) => (
                  <Chip key={words} tone="neutral" size="sm" className={s.levelChip}>
                    {words}
                  </Chip>
                ))}
              </span>
            )}
            <span className={s.counts}>
              {[followers, following].filter(Boolean).map((c) => (
                <Link key={c.href} to={c.href} className={s.count}>
                  {c.figure && <strong>{c.figure}</strong>} {c.noun}
                </Link>
              ))}
            </span>
          </div>
        )}
        {actions && (
          <div ref={actionsRef} className={s.actions}>
            {actions}
          </div>
        )}
      </div>
    </header>
  )
}

// A tab switch remounts the page when it moves between /profile/:actor and
// /profile/:actor/:tab (two routes), so the segment that had focus is gone.
// A press here hands focus to the new current segment once it mounts.
//
// Signed out a press replaces the page instead of pushing it, with its
// location state: a pushed profile still pops to where it came from, and
// the visit's first page stays the first (the replace's fresh key would read
// as pushed, so it carries FIRST_OF_VISIT). Signed in it pushes, as before.
let armedAt = 0
const TabLink = forwardRef(function TabLink({ onClick, ...props }, ref) {
  const location = useLocation()
  const signedOut = useSignedOut()
  const view = signedOut ? { replace: true, state: isPushed(location) ? location.state : { ...location.state, ...FIRST_OF_VISIT } } : null
  return (
    <Link
      ref={ref}
      preventScrollReset
      {...view}
      {...props}
      onClick={(e) => {
        onClick?.(e)
        if (!modified(e)) armedAt = Date.now()
      }}
    />
  )
})

/** Trackers | Check-ins | Badges, each a link: `hrefOf(tab)` is its address (`undefined` for the first). */
export function ProfileTabs({ tab, hrefOf }) {
  const box = useRef(null)
  useEffect(() => {
    if (!armedAt) return
    const fresh = Date.now() - armedAt < 5000
    armedAt = 0
    if (fresh) box.current?.querySelector('[aria-current="page"]')?.focus({ preventScroll: true })
  }, [tab])
  const items = PROFILE_TABS.map((t) => ({ ...t, href: hrefOf(t.value === 'trackers' ? undefined : t.value) }))
  return (
    <div ref={box} className={s.tabs}>
      <Segmented kind="nav" label="Profile" items={items} value={tab} linkAs={TabLink} />
    </div>
  )
}
