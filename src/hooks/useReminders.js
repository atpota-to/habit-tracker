// Check-in reminders on this device (plan P6.3, docs/design/reminders.md).
//
//   const r = useCheckinReminder({ checkin, device, draft, isNew, saving })
//   r.row          utils/reminders.js#reminderRow: { state, checked, disabled, description, showPrivacy }
//   r.toggle(on)   the switch's press: asks for permission and subscribes in
//                  the press itself (Safari needs the gesture), then turns the
//                  reminder on or off on the backend
//   r.kind         the schedule kind as edited (the privacy sentence's word)
//   r.reminding    this device has the reminder on (the When line changes)
//   r.afterSave(res, draft)   after the page's Save: send what was saved
//   r.discard()    drop a choice that was waiting for Save
//   r.forget()     the check-in is being deleted: drop its reminder
//
// When the check-in as edited asks at different moments from the one saved
// (or it's new), turning the switch on subscribes now and sends the schedule
// on Save ("Turns on when you save"), so the backend never holds times that
// were never saved. While the page is open it also keeps the backend in step:
// a schedule saved elsewhere, a new time zone, a schedule the backend lost.
//
// Also exported for pages that hold no form: useReminderSync / syncReminders
// (the check-ins list re-sends what changed for every check-in this device
// reminds about).
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useSync } from '../state/syncStore.js'
import { useCheckinConfig } from '../state/trackerStore.js'
import { deviceSettingsFor, setCheckinDevice } from '../state/checkinDevice.js'
import { pushToast } from '../state/toastStore.js'
import * as push from '../services/pushService.js'
import { reminderEligibility, reminderFingerprint, reminderRow, reminderSchedule, sameMoments } from '../utils/reminders.js'
import { deviceFromDraft, scheduleFromDraft } from '../utils/checkinSetup.js'

const ON_FAILED = 'Reminders couldn’t be turned on. Try again.'
const OFF_FAILED = 'Reminders couldn’t be turned off. Try again.'
const NO_WORKER = 'This browser couldn’t set up reminders. Reload the app and try again.'
const SAVE_FAILED = 'The reminder wasn’t updated. Open the check-in again to try once more.'

/** This device's IANA time zone ('Europe/London'); 'UTC' when the browser won't say. */
export function deviceTimeZone() {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC'
  } catch {
    return 'UTC'
  }
}

/* ==========================================================================
   Plain steps (they outlive the page: Save leaves it straight away)
   ========================================================================== */

// Send one check-in's schedule with this browser's subscription, and mark the
// device as reminded. Throws when the backend refuses or can't be reached.
async function register({ oauthClient, did, schedule, subscription }) {
  await push.putReminder(oauthClient, subscription, schedule)
  push.rememberSent(did, schedule.checkinId, reminderFingerprint(schedule), subscription.endpoint)
  setCheckinDevice(schedule.checkinId, { remind: true })
}

/**
 * Turn one check-in's reminder off on this device: off on the backend, the
 * browser's subscription dropped when it was the last one, the device flag
 * cleared. Throws (and changes nothing here) when the backend can't be told.
 */
export async function turnReminderOff({ oauthClient, did, checkinId }) {
  const sub = await push.deviceSubscription()
  if (sub) {
    const { remaining } = await push.deleteReminder(oauthClient, sub.endpoint, checkinId)
    if (!remaining) await sub.unsubscribe().catch(() => {})
  }
  push.forgetSent(did, checkinId)
  setCheckinDevice(checkinId, { remind: false })
}

/**
 * Bring the backend in step for one check-in this device reminds about.
 * `schedule` null means it can't remind any more (its kind changed): off.
 * `listed` false (the backend said it hasn't got it) forces a re-send.
 * Resolves 'sent' | 'same' | 'off' | 'unknown'.
 */
export async function syncReminder({ oauthClient, did, checkinId, schedule, listed }) {
  if (!schedule) {
    await turnReminderOff({ oauthClient, did, checkinId })
    return 'off'
  }
  let sub = await push.deviceSubscription()
  if (!sub) {
    // The subscription went (cleared, expired, another key): get a new one
    // when permission still stands, else this device isn't reminded any more.
    const config = await push.getPushConfig()
    if (config.status !== 'configured') return 'unknown'
    const got = push.notificationPermission() === 'granted' ? await push.subscribeDevice(config.publicKey) : { ok: false }
    if (!got.ok) {
      push.forgetSent(did, checkinId)
      setCheckinDevice(checkinId, { remind: false })
      return 'off'
    }
    sub = got.subscription
  }
  if (listed !== false && push.sentFingerprint(did, checkinId, sub.endpoint) === reminderFingerprint(schedule)) return 'same'
  await register({ oauthClient, did, schedule, subscription: sub })
  return 'sent'
}

/**
 * The check-ins list: re-send what changed for every check-in this device
 * reminds about (a new time zone, a rename or pause on another device), put
 * back what the backend lost, and turn off reminders for check-ins that are
 * gone (only once the check-ins record is `known`). Quiet: never toasts,
 * never throws.
 */
export async function syncReminders({ oauthClient, did, checkins, deviceSnap, pausedUntil = null, known = false }) {
  try {
    const flagged = Object.entries(deviceSnap?.checkins || {})
      .filter(([, v]) => v?.remind === true)
      .map(([id]) => id)
    if (!did || !flagged.length || push.pushSupport() !== 'ok') return
    const config = await push.getPushConfig()
    if (config.status !== 'configured') return
    const sub = await push.deviceSubscription()
    let listed = null
    if (sub) {
      try {
        const st = await push.reminderStatus(oauthClient, sub.endpoint)
        if (Array.isArray(st.checkins)) listed = new Set(st.checkins.map((c) => c.checkinId))
      } catch {}
    }
    const timezone = deviceTimeZone()
    for (const id of flagged) {
      const checkin = (checkins || []).find((c) => c?.id === id)
      try {
        if (!checkin) {
          if (known) await turnReminderOff({ oauthClient, did, checkinId: id })
          continue
        }
        const schedule = reminderSchedule(checkin, deviceSettingsFor(id), { timezone, pausedUntil })
        await syncReminder({ oauthClient, did, checkinId: id, schedule, listed: listed ? listed.has(id) : undefined })
      } catch {}
    }
  } catch {}
}

// After Save: send what was saved, or turn the reminder off.
async function applyAfterSave({ oauthClient, did, id, draft, want, wasOn, timezone, pausedUntil }) {
  try {
    if (!want) {
      if (wasOn) await turnReminderOff({ oauthClient, did, checkinId: id })
      return
    }
    const checkin = { id, name: String(draft?.name || '').trim(), schedule: scheduleFromDraft(draft), paused: !!draft?.paused }
    const schedule = reminderSchedule(checkin, deviceSettingsFor(id), { timezone, pausedUntil })
    await syncReminder({ oauthClient, did, checkinId: id, schedule })
  } catch {
    pushToast(SAVE_FAILED, 'error', 6000)
  }
}

/**
 * The check-ins list: syncReminders once the record is known, and again when
 * what this device reminds about changes (a check-in renamed or re-timed, the
 * zone, coming back online). Renders nothing, returns nothing.
 */
export function useReminderSync({ checkins, known, deviceSnap }) {
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  const { online } = useSync()
  const config = useCheckinConfig()
  const pausedUntil = typeof config?.value?.pausedUntil === 'string' ? config.value.pausedUntil : null
  const timezone = useMemo(deviceTimeZone, [])
  const print = useMemo(() => {
    const ids = Object.entries(deviceSnap?.checkins || {})
      .filter(([, v]) => v?.remind === true)
      .map(([id]) => id)
      .sort()
    return JSON.stringify(
      ids.map((id) => {
        const c = (checkins || []).find((x) => x?.id === id)
        return [id, c ? reminderFingerprint(reminderSchedule(c, deviceSettingsFor(id), { timezone, pausedUntil })) : null]
      }),
    )
    // deviceSnap is the snapshot deviceSettingsFor reads.
  }, [checkins, deviceSnap, timezone, pausedUntil]) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (!did || !known || online === false || print === '[]') return
    syncReminders({ oauthClient, did, checkins, deviceSnap, pausedUntil, known })
    // print stands for checkins and deviceSnap.
  }, [did, known, online, print]) // eslint-disable-line react-hooks/exhaustive-deps
}

/* ==========================================================================
   The hook behind the setup page's switch
   ========================================================================== */

export function useCheckinReminder({ checkin, device, draft, isNew = false, saving = false }) {
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  const { online } = useSync()
  const config = useCheckinConfig()
  const pausedUntil = typeof config?.value?.pausedUntil === 'string' ? config.value.pausedUntil : null
  const [support] = useState(() => push.pushSupport())
  const [server, setServer] = useState(() => push.cachedPushConfig())
  const [permission, setPermission] = useState(() => push.notificationPermission())
  const [busy, setBusy] = useState(null)
  // A choice made here that waits for Save: true (turn on), false (leave off).
  const [wanted, setWanted] = useState(null)
  const timezone = useMemo(deviceTimeZone, [])
  const mounted = useRef(true)
  useEffect(() => {
    mounted.current = true
    return () => {
      mounted.current = false
    }
  }, [])

  // Is the backend set up? Asked again on coming back online.
  useEffect(() => {
    if (support !== 'ok') return undefined
    let live = true
    push.getPushConfig().then((c) => live && setServer(c))
    return () => {
      live = false
    }
  }, [support, online])

  useEffect(() => push.watchPermission(setPermission), [])

  const id = checkin?.id || null
  const flag = !!device?.remind
  const saved = useMemo(() => (checkin ? reminderSchedule(checkin, device, { timezone, pausedUntil }) : null), [checkin, device, timezone, pausedUntil])
  const edited = useMemo(() => {
    if (!draft) return { checkin: checkin || null, device: device || {} }
    return {
      checkin: { id: id || 'new', name: draft.name, schedule: scheduleFromDraft(draft), paused: !!draft.paused },
      device: { ...(device || {}), ...deviceFromDraft(draft) },
    }
  }, [draft, checkin, device, id])
  const editedSchedule = useMemo(
    () => (edited.checkin ? reminderSchedule(edited.checkin, edited.device, { timezone, pausedUntil }) : null),
    [edited, timezone, pausedUntil],
  )
  const eligibility = edited.checkin ? reminderEligibility(edited.checkin, edited.device) : 'ok'
  // Would Save change when it reminds? Then a reminder turned on now waits for it.
  const waitsForSave = isNew || !saved || !sameMoments(editedSchedule, saved)
  const on = wanted ?? flag
  const row = reminderRow({ support, eligibility, config: server.status, permission, online, on, pending: wanted === true, busy })

  const toggle = useCallback(
    async (next) => {
      if (row.disabled) return
      if (next) {
        setBusy('on')
        try {
          // First await: the permission prompt has to come from the press.
          const got = await push.subscribeDevice(server.publicKey)
          if (!got.ok) {
            if (mounted.current) setPermission(push.notificationPermission())
            if (got.reason === 'no-worker' || got.reason === 'failed') pushToast(NO_WORKER, 'error', 6000)
            return
          }
          if (waitsForSave) {
            if (mounted.current) setWanted(true)
            return
          }
          await register({ oauthClient, did, schedule: saved, subscription: got.subscription })
          if (mounted.current) setWanted(null)
        } catch {
          pushToast(ON_FAILED, 'error', 6000)
        } finally {
          if (mounted.current) setBusy(null)
        }
        return
      }
      // Off. A choice still waiting for Save is just dropped.
      if (isNew || !flag) {
        setWanted(isNew ? false : null)
        return
      }
      setBusy('off')
      try {
        await turnReminderOff({ oauthClient, did, checkinId: id })
        if (mounted.current) setWanted(null)
      } catch {
        pushToast(OFF_FAILED, 'error', 6000)
      } finally {
        if (mounted.current) setBusy(null)
      }
    },
    [row.disabled, server.publicKey, waitsForSave, oauthClient, did, saved, isNew, flag, id],
  )

  // A reminder waiting for Save whose reason went (the edits were undone):
  // send it now, with the subscription the press made.
  const deferring = useRef(false)
  useEffect(() => {
    // (Not while the page saves: afterSave sends it then.)
    if (wanted !== true || waitsForSave || saving || !saved || !did || deferring.current) return
    deferring.current = true
    setBusy('on')
    syncReminder({ oauthClient, did, checkinId: saved.checkinId, schedule: saved, listed: false })
      .then(() => mounted.current && setWanted(null))
      .catch(() => pushToast(ON_FAILED, 'error', 6000))
      .finally(() => {
        deferring.current = false
        if (mounted.current) setBusy(null)
      })
  }, [wanted, waitsForSave, saving, saved, did, oauthClient])

  // Keep the backend in step while the page is open: what's saved here (a
  // save on another device, a new time zone), permission taken away in the
  // browser's settings, a schedule the backend no longer has (asked once).
  const statusAsked = useRef(false)
  const syncing = useRef(false)
  const savedPrint = reminderFingerprint(saved)
  useEffect(() => {
    if (!flag || !id || isNew || busy || saving || wanted !== null || !did) return
    if (support !== 'ok' || server.status !== 'configured' || online === false || syncing.current) return
    syncing.current = true
    ;(async () => {
      try {
        if (permission === 'denied' || permission === 'unsupported') {
          push.forgetSent(did, id)
          setCheckinDevice(id, { remind: false })
          return
        }
        let listed
        if (!statusAsked.current) {
          statusAsked.current = true
          const sub = await push.deviceSubscription()
          if (sub) {
            try {
              const st = await push.reminderStatus(oauthClient, sub.endpoint)
              if (Array.isArray(st.checkins)) listed = st.checkins.some((c) => c.checkinId === id)
            } catch {}
          }
        }
        await syncReminder({ oauthClient, did, checkinId: id, schedule: saved, listed })
      } catch {
        // Quiet: the switch still shows the device's choice; the next visit tries again.
      } finally {
        syncing.current = false
      }
    })()
    // savedPrint stands for `saved`.
  }, [flag, id, isNew, busy, saving, wanted, did, support, server.status, online, permission, savedPrint]) // eslint-disable-line react-hooks/exhaustive-deps

  const afterSave = useCallback(
    (res, savedDraft) => {
      const newId = res?.id
      if (!newId || !did || server.status !== 'configured') return
      const want = wanted ?? flag
      setWanted(null)
      if (!want && !flag) return
      applyAfterSave({ oauthClient, did, id: newId, draft: savedDraft, want, wasOn: flag, timezone, pausedUntil })
    },
    [did, server.status, wanted, flag, oauthClient, timezone, pausedUntil],
  )

  const discard = useCallback(() => setWanted(null), [])

  const forget = useCallback(() => {
    if (!flag || !id || !did) return
    push
      .deviceSubscription()
      .then((sub) => sub && push.deleteReminder(oauthClient, sub.endpoint, id).then((r) => !r.remaining && sub.unsubscribe()))
      .catch(() => {})
      .finally(() => push.forgetSent(did, id))
  }, [flag, id, did, oauthClient])

  return {
    row,
    toggle,
    kind: edited.checkin?.schedule?.kind || null,
    reminding: flag && row.state === 'on',
    afterSave,
    discard,
    forget,
  }
}

export default useCheckinReminder
