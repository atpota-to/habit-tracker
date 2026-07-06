// The running time-tracking clock now lives in trackerStore as a PDS singleton
// (to.atpota.tracker.timer, rkey 'self') so it syncs across devices — start on
// one device, keep using the app while it runs, continue/stop on another. This
// module is a thin re-export kept so existing importers (`../state/clockStore.js`)
// don't churn; the implementation and reactive state are in trackerStore.
export {
  useClock,
  startClock,
  stopClock,
  cancelClock,
  setClockCategory,
  setClockNote,
} from './trackerStore.js'
