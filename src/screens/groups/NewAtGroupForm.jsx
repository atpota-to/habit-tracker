// New group's form for a group of its own (docs/GROUPS.md): an Atmosphere
// Group, an account on the app's group host with its own name, members and
// roles. Rendered by NewGroup.jsx in place of the private group's form when
// "A group of its own" is chosen, in the same flow layout.
//
// Asks for its name, its address (one label under the host's domain, made
// from the name until you change it), what it's about, who can join, and
// whether anyone may read its name and about. The address is checked as it is
// typed (hooks/useAddressCheck.js, D-83) and the field shows whether it can be
// had; what stands in the way is said at the field it is about, and the foot
// keeps what is about neither. Making it is NET: the host
// makes the group's account, its two spaces and your admin role, and the app
// writes your confirmation (state/groupStore.js#startGroup). Tracking in it
// is set up from its page, where signing in as the group lets the app make
// the group's tracker space.
import { useId, useRef, useState } from 'react'
import { Button, Checkbox, ChoiceCard, ChoiceGroup, Field, PrivacyNote, TextArea } from '../../ui'
import { startGroup } from '../../state/groupStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { GROUP_COPY, GROUP_DESCRIPTION_MAX, GROUP_NAME_MAX, JOIN_POLICIES } from '../../constants/groups.js'
import { useAddressCheck } from '../../hooks/useAddressCheck.js'
import { addressProblem, suggestAddress } from '../../utils/atgroups.js'
import c from './NewChallenge.module.css'
import s from './NewGroup.module.css'

export default function NewAtGroupForm({ titleId, kindPicker, host, online, phone, onMade, onDraft }) {
  const whyId = useId()
  const nameRef = useRef(null)
  const addressRef = useRef(null)
  const domain = host?.domains?.[0] ? String(host.domains[0]).replace(/^\./, '') : ''
  const [draft, setDraft] = useState({ name: '', address: '', addressTouched: false, description: '', joinPolicy: 'approval', publicMeta: true })
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  // Why the name was refused, until it is changed.
  const [nameRefusal, setNameRefusal] = useState('')
  const check = useAddressCheck(draft.address, domain, { online })
  const patch = (p) => {
    setError('')
    if ('name' in p) setNameRefusal('')
    setDraft((d) => {
      const next = { ...d, ...p }
      if ('name' in p && !d.addressTouched) next.address = suggestAddress(p.name)
      onDraft?.(!!(next.name.trim() || next.description.trim()))
      return next
    })
  }
  const name = draft.name.trim()
  const nameProblem = !name ? 'Give the group a name.' : nameRefusal || null
  const addrProblem = check.status === 'no' ? check.words : addressProblem(draft.address)
  const why = !online ? 'You’re offline. Making a group needs a connection.' : error

  const submit = async (e) => {
    e?.preventDefault?.()
    if (busy) return
    if (nameProblem || addrProblem) {
      setTried(true)
      ;(nameProblem ? nameRef : addressRef).current?.focus()
      return
    }
    if (!online) return
    setBusy(true)
    try {
      const out = await startGroup({
        address: draft.address.trim(),
        domain,
        name: name.slice(0, GROUP_NAME_MAX),
        description: draft.description.trim(),
        joinPolicy: draft.joinPolicy,
        metaPublicRead: draft.publicMeta,
      })
      if (out.did) onMade({ did: out.did, handle: `${draft.address.trim()}.${domain}`, name })
      else if (check.refused(out.code)) addressRef.current?.focus()
      else if (out.code === 'NameNotAllowed') {
        setNameRefusal(out.error)
        nameRef.current?.focus()
      } else setError(out.error || 'Couldn’t start the group.')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className={c.form} onSubmit={submit} noValidate>
      <div className={c.content}>
        <h1 id={titleId} className={c.title}>
          {GROUP_COPY.kindAsk}
        </h1>
        {kindPicker}
        <Field
          ref={nameRef}
          label="Name"
          value={draft.name}
          maxLength={GROUP_NAME_MAX}
          autoComplete="off"
          error={nameRefusal || (tried && nameProblem) || undefined}
          onChange={(e) => patch({ name: e.target.value })}
        />
        <Field
          ref={addressRef}
          label="Address"
          status={check.status}
          hint={check.status === 'no' ? undefined : check.words || undefined}
          value={draft.address}
          autoComplete="off"
          autoCapitalize="none"
          spellCheck={false}
          maxLength={63}
          error={check.status === 'no' || tried ? addrProblem || undefined : undefined}
          onChange={(e) => patch({ address: e.target.value.toLowerCase(), addressTouched: true })}
        />
        <TextArea label="About it (optional)" rows={3} maxLength={GROUP_DESCRIPTION_MAX} value={draft.description} onChange={(e) => patch({ description: e.target.value })} />
        <ChoiceGroup legend="Who can join" value={draft.joinPolicy} onChange={(v) => patch({ joinPolicy: v })}>
          {JOIN_POLICIES.map((p) => (
            <ChoiceCard key={p} value={p} title={GROUP_COPY.joinPolicy[p].label} />
          ))}
        </ChoiceGroup>
        <Checkbox
          label="Anyone can see its name and about"
          description={draft.publicMeta ? 'Even people who aren’t in it, in any app.' : 'Only its members see them.'}
          checked={draft.publicMeta}
          onChange={(e) => patch({ publicMeta: e.target.checked })}
        />
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
          {host?.host ? `It lives on ${host.host}. What’s in it is for its members.` : 'What’s in it is for its members.'}
        </PrivacyNote>
      </div>
      <div className={c.foot}>
        <p id={whyId} className={`${c.footNote} ${s.why}`} role="status">
          {why}
        </p>
        <div className={c.footRow}>
          <Button type="submit" full busy={busy} busyLabel="Making it" disabled={!online} kbd={phone ? undefined : 'Enter'} aria-describedby={why ? whyId : undefined}>
            {name ? `Make ${name}` : 'Make the group'}
          </Button>
        </div>
      </div>
    </form>
  )
}
