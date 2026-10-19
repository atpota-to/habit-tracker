// "How your data works" in the three visibility words (spec 7): Public, Off
// your profile, and a private space with SPACE_COPY.notEncrypted after it.
// One source for the landing and first run (D0b's "Who can see each one"),
// so the two never drift apart.
//
//   <DataLevels />                    a stack of sunken cards (a phone, first run)
//   <DataLevels layout="landing" />   on desktop, three surface cards in a row
import { Icons } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import s from './DataLevels.module.css'

export const DATA_WORDS = [
  {
    id: 'public',
    icon: <Icons.globe size={20} />,
    word: 'Public',
    text: 'On your profile and in friends’ feeds, like a Bluesky post.',
  },
  {
    id: 'off',
    icon: <Icons.eyeOff size={20} />,
    word: 'Off your profile',
    text: 'Kept off feeds and your profile here. The record can still be looked up, like an unlisted link. New trackers start here.',
  },
  {
    id: 'space',
    icon: <Icons.lock size={20} />,
    word: 'A private space',
    text: 'Only the people in it can ask for it.',
    more: SPACE_COPY.notEncrypted,
  },
]

export default function DataLevels({ layout = 'stack', className }) {
  return (
    <dl className={[s.levels, className].filter(Boolean).join(' ')} data-layout={layout}>
      {DATA_WORDS.map((d) => (
        <div key={d.id} className={s.level}>
          <dt>
            <span className={s.icon} aria-hidden="true">
              {d.icon}
            </span>
            {d.word}
          </dt>
          <dd>
            {d.text}
            {d.more && <span className={s.more}>{d.more}</span>}
          </dd>
        </div>
      ))}
    </dl>
  )
}
