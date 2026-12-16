// An account as the sign-in page and the Accounts sheet draw it.
//
//   <AccountFace account={identity} />      "Is this you?": the face at 60,
//                                           the name, the handle
//   <AccountRow account={entry} onClick />  a saved account in a list: the
//                                           face at 40, the name, "@handle ·
//                                           here yesterday"
//
// `account` is a found identity or a saved entry (utils/accounts.js): { did,
// handle, displayName, avatar, lastUsed? }. The face is decorative: the name
// beside it says whose it is.
import { Avatar, ListRow } from '../../ui'
import { accountHandle, accountMeta, accountName } from '../../utils/accounts.js'
import s from './Accounts.module.css'

export function AccountFace({ account }) {
  const name = accountName(account)
  const handle = accountHandle(account)
  return (
    <div className={s.face}>
      <Avatar name={name} src={account?.avatar || undefined} size={60} />
      <span className={s.faceText}>
        <span className={s.faceName}>{name}</span>
        {handle && handle !== name && <span className={s.faceHandle}>{handle}</span>}
      </span>
    </div>
  )
}

/**
 * A saved account's row. `subtitle` defaults to its handle and when this
 * device last used it; `busy` words the row's value while it is on its way
 * ("Opening bsky.social"), and marks it aria-busy.
 */
export function AccountRow({ account, onClick, href, linkAs, current = false, busy = '', subtitle, value, trailing, chevron, now }) {
  const name = accountName(account)
  return (
    <ListRow
      title={name}
      subtitle={subtitle ?? accountMeta(account, now)}
      leading={<Avatar name={name} src={account?.avatar || undefined} size={40} />}
      value={busy || value}
      onClick={onClick}
      href={href}
      linkAs={linkAs}
      current={current}
      trailing={trailing}
      chevron={busy ? false : chevron}
      aria-busy={busy ? 'true' : undefined}
      size="lg"
    />
  )
}

export default AccountFace
