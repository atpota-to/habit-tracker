import { useEffect, useRef } from 'react'

/**
 * Begin the reads a page's address allows while its record is still being read
 * (utils/headStart.js). `key` names what is wanted, or is null when there is
 * nothing to begin (the record is here, or the device is offline); `begin()`
 * starts the reads and returns what lets go of them.
 *
 * They are let go of when the page goes or turns to another address, never as
 * the record lands: the parts that take them mount in that same moment.
 */
export function useHeadStart(key, begin) {
  const letGo = useRef(null)
  useEffect(() => {
    if (!key) return
    letGo.current?.()
    letGo.current = begin() || null
    // `key` names everything `begin` closes over.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key])
  useEffect(
    () => () => {
      letGo.current?.()
      letGo.current = null
    },
    [],
  )
}
