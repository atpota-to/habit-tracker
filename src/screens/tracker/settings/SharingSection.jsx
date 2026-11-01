// Sharing (a tracker's settings): who can see it, who can like and reply
// (WhoFields#EngagementChoice: the five modes with your default marked, so
// Save stamps a real mode), and posting to Bluesky as you log. A tracker in a space gets the hard stop
// printed instead of the controls: it never posts, and its likes and replies
// stay off (data-map §2.15, §2.19, the leak rule), said by where it is (your
// private space, or its group: a group is never called a space). Off your profile, the
// opt-in says its posts are public on Bluesky anyway. Preview a post builds
// the post from the settings on screen (the Message and Include the figure
// as they are now, saved or not), and the composer's privacy sentence reads
// the visibility chosen here, saved or not.
import { Button, Checkbox, Field, Select, Stepper } from '../../../ui'
import { previewTrackerShare, spaceOf } from '../../../state/trackerStore.js'
import { hasConnection } from '../../../utils/connection.js'
import { clampEvery, shareUnitWords, triggersFor } from '../../../utils/shareTriggers.js'
import { autoShareWords } from '../../../utils/shareCompose.js'
import { substrateOf } from '../../../constants/kinds.js'
import { groupKindOf } from '../../../utils/spaceUri.js'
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
  if (tracker.space) {
    return (
      <SectionWrap bare={bare} title={SECTION_TITLES.sharing} headingLevel={headingLevel}>
        <div className={s.stack}>
          {/* Its space leads the note with the group's kind (one this app made, or a group host's). */}
          <SpaceVisibility label={spaceLabel} space={spaceOf(tracker)} />
          <p className={s.note}>It never posts to Bluesky, and it can’t be liked or replied to, so nothing here leaves {groupKindOf(spaceOf(tracker)) ? 'the group' : 'your private space'}.</p>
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
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.sharing} headingLevel={headingLevel}>
      <div className={s.stack}>
        <VisibilityChoice value={draft.visibility === 'public' ? 'public' : 'unlisted'} onChange={(visibility) => patch({ visibility })} fallback={null} />
        <p className={s.note}>What you logged before keeps the visibility it was logged with.</p>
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
