// "How your data works" in the three visibility words (spec 7): Public, Off
// your profile, and a private space with SPACE_COPY.notEncrypted after it.
// The landing's (first run says the same in D0b's one sentence, SetupStep).
// "New trackers start here" is the new-account default (D-6), and a health
// tracker asks instead (D-34): true for whoever reads the landing. A visitor's
// account may not get spaces yet (they
// need this app to switch them on and the host to serve them, and the
// landing can't know which), so the space card says so rather than promise
// one.
//
//   <DataLevels />                    a stack of sunken cards (a phone)
//   <DataLevels layout="landing" />   on desktop, three surface cards in a row
import { Icons } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import s from './DataLevels.module.css'

export const DATA_WORDS = [
  {
    id: 'public',
    icon: <Icons.globe size={20} />,
    word: 'Public',
    text: 'On your profile and in friends’ feeds, like a Bluesky post. New trackers start here, except health ones, which ask you first.',
  },
  {
    id: 'off',
    icon: <Icons.eyeOff size={20} />,
    word: 'Off your profile',
    text: 'Kept off feeds and your profile here. The record can still be looked up, like an unlisted link.',
  },
  {
    id: 'space',
    icon: <Icons.lock size={20} />,
    word: 'A private space',
    text: 'Only the people in it can ask for it. Spaces are new, so you may not be able to make one yet.',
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
