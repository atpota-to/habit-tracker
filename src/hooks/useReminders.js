// Check-in reminders on this device (plan P6.3, docs/design/reminders.md).
//
//   const r = useCheckinReminder({ checkin, device, draft, isNew, saving })
//   r.row          utils/reminders.js#reminderRow: { state, checked, disabled, description, showPrivacy }
//   r.toggle(on)   the switch's press: asks for permission and subscribes in
//                  the press itself (Safari needs the gesture), then turns the
//                  reminder on or off on the backend
//   r.kind         the schedule kind as edited (the privacy sentence's word)
//   r.reminding    this app's server holds, or after Save will hold, this
//                  device's times for it (the When line changes)
//   r.afterSave(res, draft)   after the page's Save: send what was saved
//   r.discard()    drop a choice that was waiting for Save
//   r.forget()     the check-in is being deleted: drop its reminder
//
// When the check-in as edited asks at different moments from the one saved
// (or it's new), turning the switch on subscribes now and sends the schedule
// on Save ("Turns on when you save"), so the backend never holds times that
// were never saved.
//
//   useAppReminders()   mounted once at the root (app/AppRoot.jsx), so every
//                       reminder this device has stays in step wherever the
//                       app is open: on sign-in, on coming online, on coming
//                       back to the app after a while (a sign-out elsewhere
//                       deletes this device's reminders on the server), on a
//                       new time zone, when the push service changes this
//                       browser's subscription; it turns them off when
//                       notifications are blocked or the server says
//                       reminders are off, and routes a pressed reminder
//                       inside the app (so a form's leave guard still asks).
//   syncReminders(...)  the same, once (first run calls it after a replay).
//
// Every step for one check-in runs one at a time (`serial`), so a sync in
// flight can't put back a reminder the switch has just turned off.
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useSync } from '../state/syncStore.js'
import { useCheckinConfig, useCheckinsKnown, useLoadSettled } from '../state/trackerStore.js'
import { deviceSettingsFor, setCheckinDevice, useCheckinDevice } from '../state/checkinDevice.js'
import { getNavigator } from '../state/router.js'
import { pushToast } from '../state/toastStore.js'
import * as push from '../services/pushService.js'
import { reminderEligibility, reminderFingerprint, reminderRow, reminderSchedule, sameMoments } from '../utils/reminders.js'
import { deviceFromDraft, scheduleFromDraft } from '../utils/checkinSetup.js'

const ON_FAILED = 'Reminders couldn’t be turned on. Try again.'
const OFF_FAILED = 'Reminders couldn’t be turned off. Try again.'
const NO_WORKER = 'This browser couldn’t set up reminders. Reload the app and try again.'
const SAVE_FAILED = 'The reminder wasn’t updated. Open the check-in again to try once more.'

// Coming back to the app after this long asks the server again.
const RECHECK_MS = 15 * 60 * 1000

/** This device's IANA time zone ('Europe/London'); 'UTC' when the browser won't say. */
export function deviceTimeZone() {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC'
  } catch {
    return 'UTC'
  }
}

/** The device's time zone, read again whenever the app comes back to the front (a flight, a new zone). */
export function useDeviceTimeZone() {
  const [zone, setZone] = useState(deviceTimeZone)
  useEffect(() => {
    if (typeof window === 'undefined' || typeof document === 'undefined') return undefined
    const read = () => setZone(deviceTimeZone())
    const onVisible = () => document.visibilityState === 'visible' && read()
    document.addEventListener('visibilitychange', onVisible)
    window.addEventListener('focus', read)
    return () => {
      document.removeEventListener('visibilitychange', onVisible)
      window.removeEventListener('focus', read)
    }
  }, [])
  return zone
}

/* ==========================================================================
   Plain steps (they outlive the page: Save leaves it straight away)
   ========================================================================== */

// One check-in's steps run one after another.
const locks = new Map()
function serial(checkinId, fn) {
  const prev = locks.get(checkinId) || Promise.resolve()
  const next = prev.catch(() => {}).then(fn)
  locks.set(checkinId, next)
  next
    .catch(() => {})
    .finally(() => {
      if (locks.get(checkinId) === next) locks.delete(checkinId)
    })
  return next
}

// Something changed for every reminder at once (a new subscription): the
// app-level sync runs again.
const resyncListeners = new Set()
function requestResync() {
  resyncListeners.forEach((l) => l())
}

// Send one check-in's schedule with this browser's subscription, and mark the
// device as reminded. Throws when the backend refuses or can't be reached.
async function registerNow({ oauthClient, did, schedule, subscription }) {
  const before = push.sentEndpoint(did)
  await push.putReminder(oauthClient, subscription, schedule)
  push.rememberSent(did, schedule.checkinId, reminderFingerprint(schedule), subscription.endpoint)
  setCheckinDevice(schedule.checkinId, { remind: true })
  if (before && before !== subscription.endpoint) {
    // A new subscription (the push service changed it, or the server's keys
    // did): the old one's reminders go, and the others move to this one.
    push.deleteReminder(oauthClient, before, null).catch(() => {})
    requestResync()
  }
}

// Off on the backend (by this browser's subscription, or the endpoint it last
// sent with when the browser has dropped it: notifications blocked), the
// subscription dropped when it was the last one, the device flag cleared.
// Throws (and changes nothing here) when the backend can't be told.
async function offNow({ oauthClient, did, checkinId }) {
  const sub = await push.deviceSubscription()
  const endpoint = sub?.endpoint || push.sentEndpoint(did)
  if (endpoint) {
    const { remaining } = await push.deleteReminder(oauthClient, endpoint, checkinId)
    if (!remaining && sub) await sub.unsubscribe().catch(() => {})
  }
  push.forgetSent(did, checkinId)
  setCheckinDevice(checkinId, { remind: false })
}

/** Turn one check-in's reminder off on this device. Throws when the backend can't be told. */
export function turnReminderOff({ oauthClient, did, checkinId }) {
  return serial(checkinId, () => offNow({ oauthClient, did, checkinId }))
}

/**
 * Bring the backend in step for one check-in this device reminds about.
 * `schedule` null means it can't remind any more (its kind changed): off.
 * `listed` false (the backend said it hasn't got it) forces a re-send.
 * `ifFlagged`: only while the device still has it on (a sync, not a press).
 * Resolves 'sent' | 'same' | 'off' | 'unknown'.
 */
export function syncReminder({ oauthClient, did, checkinId, schedule, listed, ifFlagged = false }) {
  return serial(checkinId, async () => {
    if (ifFlagged && !deviceSettingsFor(checkinId).remind) return 'off'
    if (!schedule) {
      await offNow({ oauthClient, did, checkinId })
      return 'off'
    }
    let sub = await push.deviceSubscription()
    if (!sub) {
      // The subscription went (cleared, expired, another key): get a new one
      // when permission still stands, else this device isn't reminded any more.
      const config = await push.getPushConfig()
      if (config.status !== 'configured') return 'unknown'
      const got = push.notificationPermission() === 'granted' ? await push.subscribeDevice(config.publicKey) : { ok: false, reason: 'denied' }
      if (!got.ok) {
        // A worker still installing is asked again next time.
        if (got.reason === 'no-worker' || got.reason === 'failed') return 'unknown'
        await offNow({ oauthClient, did, checkinId })
        return 'off'
      }
      sub = got.subscription
    }
    if (listed !== false && push.sentFingerprint(did, checkinId, sub.endpoint) === reminderFingerprint(schedule)) return 'same'
    await registerNow({ oauthClient, did, schedule, subscription: sub })
    return 'sent'
  })
}

const flaggedIds = (deviceSnap) =>
  Object.entries(deviceSnap?.checkins || {})
    .filter(([, v]) => v?.remind === true)
    .map(([id]) => id)
    .sort()

async function syncOnce({ oauthClient, did, checkins, deviceSnap, pausedUntil = null, known = false, timezone }) {
  try {
    const flagged = flaggedIds(deviceSnap)
    if (!did || !flagged.length || push.pushSupport() !== 'ok') return
    const config = await push.getPushConfig()
    // Off on this device: notifications blocked in the browser, or the
    // server itself says reminders are off. Its copy of the times goes too.
    if (push.notificationPermission() === 'denied' || (config.status === 'unconfigured' && config.said)) {
      for (const id of flagged) {
        try {
          await turnReminderOff({ oauthClient, did, checkinId: id })
        } catch {}
      }
      return
    }
    if (config.status !== 'configured') return
    const sub = await push.deviceSubscription()
    let listed = null
    if (sub) {
      try {
        const st = await push.reminderStatus(oauthClient, sub.endpoint)
        if (Array.isArray(st.checkins)) listed = new Set(st.checkins.map((c) => c.checkinId))
      } catch {}
    }
    const zone = timezone || deviceTimeZone()
    for (const id of flagged) {
      const checkin = (checkins || []).find((c) => c?.id === id)
      try {
        if (!checkin) {
          if (known) await turnReminderOff({ oauthClient, did, checkinId: id })
          continue
        }
        const schedule = reminderSchedule(checkin, deviceSettingsFor(id), { timezone: zone, pausedUntil })
        await syncReminder({ oauthClient, did, checkinId: id, schedule, listed: listed ? listed.has(id) : undefined, ifFlagged: true })
      } catch {}
    }
  } catch {}
}

/**
 * Re-send what changed for every check-in this device reminds about (a new
 * time zone, a rename or pause on another device), put back what the backend
 * lost, turn off reminders for check-ins that are gone (only once the
 * check-ins record is `known` from a load), and turn them all off when
 * notifications are blocked or the server says reminders are off. Quiet:
 * never toasts, never throws. One run at a time; a call during a run is run
 * once more after it.
 */
let _syncing = null
let _again = null
export function syncReminders(args) {
  if (_syncing) {
    _again = args
    return _syncing
  }
  _syncing = (async () => {
    await syncOnce(args)
    while (_again) {
      const next = _again
      _again = null
      await syncOnce(next)
    }
  })().finally(() => {
    _syncing = null
  })
  return _syncing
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

// A pressed reminder while the app is open: route there inside the app.
function openFromReminder(path) {
  const nav = getNavigator()
  if (!nav || typeof path !== 'string' || !/^\/(?![/\\])/.test(path)) return false
  nav(path)
  return true
}

/**
 * The app-wide half (see the top of this file). Mounted once, in AppRoot.
 * Renders nothing, returns nothing.
 */
export function useAppReminders() {
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  const { online } = useSync()
  const config = useCheckinConfig()
  const known = useCheckinsKnown()
  // Only whether a load has come back: the whole store would re-render this
  // (it sits in AppRoot) on every write.
  const settled = useLoadSettled()
  const deviceSnap = useCheckinDevice()
  const timezone = useDeviceTimeZone()
  const [permission, setPermission] = useState(() => push.notificationPermission())
  const [nudge, setNudge] = useState(0)
  const pausedUntil = typeof config?.value?.pausedUntil === 'string' ? config.value.pausedUntil : null
  const checkins = config?.value?.checkins

  useEffect(() => push.watchPermission(setPermission), [])
  useEffect(() => {
    const bump = () => setNudge((n) => n + 1)
    resyncListeners.add(bump)
    const stop = push.listenToWorker({ onOpen: openFromReminder, onResync: bump })
    let last = Date.now()
    const onVisible = () => {
      if (document.visibilityState !== 'visible' || Date.now() - last < RECHECK_MS) return
      last = Date.now()
      bump()
    }
    if (typeof document !== 'undefined') document.addEventListener('visibilitychange', onVisible)
    return () => {
      resyncListeners.delete(bump)
      stop()
      if (typeof document !== 'undefined') document.removeEventListener('visibilitychange', onVisible)
    }
  }, [])

  // What this device reminds about, as it would be sent: a change re-sends.
  const print = useMemo(() => {
    const ids = flaggedIds(deviceSnap)
    return JSON.stringify(
      ids.map((id) => {
        const c = (checkins || []).find((x) => x?.id === id)
        return [id, c ? reminderFingerprint(reminderSchedule(c, deviceSettingsFor(id), { timezone, pausedUntil })) : null]
      }),
    )
    // deviceSnap is the snapshot deviceSettingsFor reads.
  }, [checkins, deviceSnap, timezone, pausedUntil]) // eslint-disable-line react-hooks/exhaustive-deps
  const loaded = known && settled
  useEffect(() => {
    if (!did || !known || online === false || print === '[]') return
    syncReminders({ oauthClient, did, checkins, deviceSnap, pausedUntil, known: loaded, timezone })
    // print stands for checkins, deviceSnap and timezone.
  }, [did, known, loaded, online, print, permission, nudge]) // eslint-disable-line react-hooks/exhaustive-deps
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
  const timezone = useDeviceTimeZone()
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
  const savedEligibility = checkin ? reminderEligibility(checkin, device) : 'kind'
  // Would Save change when it reminds? Then a reminder turned on now waits for it.
  const waitsForSave = isNew || !saved || !sameMoments(editedSchedule, saved)
  const on = wanted ?? flag
  // Reminding now, and the edits waiting for Save can't remind: Save ends it.
  const endsOnSave = flag && !isNew && savedEligibility === 'ok' && eligibility !== 'ok'
  const row = reminderRow({ support, eligibility, config: server.status, permission, online, on, pending: wanted === true, busy, endsOnSave })

  const toggle = useCallback(
    async (next) => {
      if (row.disabled) return
      if (next) {
        setBusy('on')
        try {
          // First await: the permission prompt has to come from the press.
          const got = await push.subscribeDevice(server.publicKey)
          // Read permission again whatever happened: Safari and iOS don't
          // tell the Permissions API when the prompt is answered.
          if (mounted.current) setPermission(push.notificationPermission())
          if (!got.ok) {
            if (got.reason === 'no-worker' || got.reason === 'failed') pushToast(NO_WORKER, 'error', 6000)
            return
          }
          if (waitsForSave) {
            if (mounted.current) setWanted(true)
            return
          }
          await serial(saved.checkinId, () => registerNow({ oauthClient, did, schedule: saved, subscription: got.subscription }))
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

  // While the page is open: a schedule the backend no longer has (asked once
  // here; the app-level sync, useAppReminders, keeps the rest in step).
  const statusAsked = useRef(false)
  useEffect(() => {
    if (statusAsked.current || !flag || !id || isNew || busy || saving || wanted !== null || !did) return
    if (support !== 'ok' || server.status !== 'configured' || online === false || permission !== 'granted') return
    statusAsked.current = true
    ;(async () => {
      try {
        const sub = await push.deviceSubscription()
        if (!sub) return
        const st = await push.reminderStatus(oauthClient, sub.endpoint)
        if (!Array.isArray(st.checkins) || st.checkins.some((c) => c.checkinId === id)) return
        await syncReminder({ oauthClient, did, checkinId: id, schedule: saved, listed: false, ifFlagged: true })
      } catch {
        // Quiet: the switch still shows the device's choice; the next visit tries again.
      }
    })()
  }, [flag, id, isNew, busy, saving, wanted, did, support, server.status, online, permission]) // eslint-disable-line react-hooks/exhaustive-deps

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
    serial(id, async () => {
      const sub = await push.deviceSubscription()
      const endpoint = sub?.endpoint || push.sentEndpoint(did)
      if (!endpoint) return
      const r = await push.deleteReminder(oauthClient, endpoint, id)
      if (!r.remaining && sub) await sub.unsubscribe().catch(() => {})
    })
      .catch(() => {})
      .finally(() => push.forgetSent(did, id))
  }, [flag, id, did, oauthClient])

  return {
    row,
    toggle,
    kind: edited.checkin?.schedule?.kind || null,
    // The When line's "the times stay on this device" stops being true as
    // soon as this device has the reminder on (whatever the row shows while
    // it checks, is offline or waits), or will on Save; it stays until Save
    // turns it off.
    reminding: flag || wanted === true,
    afterSave,
    discard,
    forget,
  }
}

export default useCheckinReminder
