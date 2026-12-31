// Sharing (a tracker's settings): who can see it, who can like and reply
// (WhoFields#EngagementChoice: the five modes with your default marked, so
// Save stamps a real mode), and posting to Bluesky as you log. A tracker in a space gets the hard stop
// printed instead of the controls: it never posts, and its likes and replies
// stay off (data-map §2.15, §2.19, the leak rule). Off your profile, the
// opt-in says its posts are public on Bluesky anyway. Preview a post builds
// the post from the settings on screen (the Message and Include the figure
// as they are now, saved or not), and the composer's privacy sentence reads
// the visibility chosen here, saved or not.
//
// A form's columns with no choice of their own follow the tracker (P8.3):
// on a stored unlisted form, How you log it draws them Off your profile, so
// choosing Public here makes them public too, and the line under Who can see
// it names them ("Calories will be public too.": trackerForm
// #columnsFollowingTracker, #columnsFollowWords), as New tracker's step 4
// does. A tracker with no such column draws what it did.
import { Button, Checkbox, Field, Select, Stepper } from '../../../ui'
import { previewTrackerShare } from '../../../state/trackerStore.js'
import { useSpaces } from '../../../state/spaceStore.js'
import { columnsFollowWords, columnsFollowingTracker } from '../../../utils/trackerForm.js'
import { hasConnection } from '../../../utils/connection.js'
import { clampEvery, shareUnitWords, triggersFor } from '../../../utils/shareTriggers.js'
import { autoShareWords } from '../../../utils/shareCompose.js'
import { substrateOf } from '../../../constants/kinds.js'
import { effectiveEngagement } from '../../../utils/engagement.js'
import { EngagementChoice, SpaceVisibility, VisibilityChoice } from './WhoFields.jsx'
import { SECTION_TITLES, SectionWrap } from './Sections.jsx'
import s from './Form.module.css'

export const SHARE_MESSAGE_MAX = 200

/**
 * @param {{ tracker: object, draft: object, patch: Function, share: object, setShare: Function,
 *   defaultEngagement: string, autoShareOn: boolean, online?: boolean, spaceLabel?: string, headingLevel?: number }} props
 */
export default function SharingSection({ tracker, draft, patch, share, setShare, defaultEngagement = 'everyone', autoShareOn = true, online = true, spaceLabel, headingLevel = 2, bare = false }) {
  // Whether A private space is offered here, as How you log it's column choices read it.
  const privateOffered = !!useSpaces().supported
  if (tracker.space) {
    return (
      <SectionWrap bare={bare} title={SECTION_TITLES.sharing} headingLevel={headingLevel}>
        <div className={s.stack}>
          <SpaceVisibility label={spaceLabel} />
          <p className={s.note}>A tracker in a space never posts to Bluesky, and it can't be liked or replied to, so nothing here leaves the space.</p>
        </div>
      </SectionWrap>
    )
  }
  const substrate = substrateOf(tracker)
  const connected = hasConnection(tracker)
  const triggers = triggersFor({ substrate, value: { ...tracker.value, goal: draft.goal || undefined } })
  const trigger = triggers.some((t) => t.value === share.trigger) ? share.trigger : 'cadence'
  const unit = shareUnitWords(substrate)
  const set = (p) => setShare({ ...share, ...p })
  const chosen = draft.visibility === 'public' ? 'public' : 'unlisted'
  const visibility = <VisibilityChoice value={chosen} onChange={(v) => patch({ visibility: v })} fallback={null} />
  // The columns drawn Off your profile only because the stored tracker is.
  const following =
    substrate === 'dataset'
      ? columnsFollowingTracker(draft.config?.fields, { visibility: tracker.value?.visibility === 'public' ? 'public' : 'unlisted', inSpace: false, privateOffered })
      : []
  const followWords = columnsFollowWords(following, chosen)
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.sharing} headingLevel={headingLevel}>
      <div className={s.stack}>
        {following.length ? (
          <div className={s.tight}>
            {visibility}
            {/* Kept mounted while columns follow, so choosing Public announces it. */}
            <p role="status" className={followWords ? s.note : 'sr'}>
              {followWords}
            </p>
          </div>
        ) : (
          visibility
        )}
        <p className={s.note}>Off your profile also hides what you logged before. Public doesn’t share what you logged while it was off your profile.</p>
        {/* The one control New tracker uses too; a tracker with no mode of its own is open to everyone, as its viewers read it. */}
        <EngagementChoice
          value={draft.engagement || ''}
          unset="everyone"
          saved={effectiveEngagement(tracker)}
          defaultEngagement={defaultEngagement}
          onChange={(engagement) => patch({ engagement })}
        />
        {connected ? (
          <p className={s.note}>It logs itself from another app, so there is nothing to post to Bluesky as you log.</p>
        ) : (
          <div className={s.tight}>
            <Checkbox
              label="Post to Bluesky as you log"
              description={autoShareWords({ enabled: !!share.enabled, offProfile: draft.visibility !== 'public' })}
              checked={!!share.enabled}
              onChange={(e) => set({ enabled: e.target.checked })}
            />
            {!autoShareOn && <p className={s.note}>Posting to Bluesky is paused for your account. Turn it back on in Settings.</p>}
            {share.enabled && (
              <>
                <Select label="When it posts" lead="Posts" look="outline" value={trigger} options={triggers} onChange={(t) => set({ trigger: t })} />
                {trigger === 'cadence' && (
                  <div className={s.group}>
                    <span className={s.miniLabel}>Every</span>
                    <Stepper
                      label="Post every"
                      value={clampEvery(share.every)}
                      min={1}
                      max={365}
                      surface="page"
                      unit={clampEvery(share.every) === 1 ? unit.one : unit.many}
                      onChange={(every) => set({ every: clampEvery(every) })}
                    />
                  </div>
                )}
                <Checkbox label="Include the figure" description="Your total or your streak, with the post." checked={share.includeStreak !== false} onChange={(e) => set({ includeStreak: e.target.checked })} />
                <Field label="Message" note="optional" value={share.message || ''} maxLength={SHARE_MESSAGE_MAX} placeholder="Keeping myself honest." onChange={(e) => set({ message: e.target.value })} />
                <div className={s.tight}>
                  <div>
                    {/* The post as these settings word it (the draft's message, figure and visibility, saved or not); it opens the composer, which posts only when asked. */}
                    <Button variant="secondary" size="sm" onClick={() => previewTrackerShare(tracker, { share, visibility: draft.visibility === 'public' ? 'public' : 'unlisted' })}>
                      Preview a post
                    </Button>
                  </div>
                  {!online && <p className={s.note}>You're offline. The preview opens, but posting needs a connection.</p>}
                </div>
              </>
            )}
          </div>
        )}
      </div>
    </SectionWrap>
  )
}
