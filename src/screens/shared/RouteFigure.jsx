// A workout's route drawn as a line (D-28 decision 3, P8.6): the stored
// polyline decoded and projected into a fixed box per size
// (utils/route.js#decodePolyline, #projectRoute: equirectangular, aspect
// kept, north up), then drawn by ui/charts/RouteLine in the tracker's label
// colour. No map, nothing fetched. Null when the line has fewer than two
// points, so a caller draws nothing in its place.
//
//   <RouteFigure polyline={route.polyline} tracker={tracker} label="Route of the run on Saturday, 10.2 km" size="lg" />
//
// `color` (a label id) wins over the tracker's; with neither, the line takes
// the nearest data-label (a tile's). Which route a viewer may see is the
// caller's (utils/fieldPrivacy.js: routeOf for the owner, broadcastRoute for
// anyone else); this only draws what it is given.
import { useMemo } from 'react'
import { RouteLine } from '../../ui'
import { decodePolyline, projectRoute } from '../../utils/route.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'

// The viewBox for each size, near the box RouteLine gives it, so a mark's
// radius reads close to its pixels; pad keeps the marks inside.
const BOXES = {
  sm: { width: 64, height: 48, pad: 5 },
  md: { width: 160, height: 100, pad: 7 },
  lg: { width: 320, height: 180, pad: 10 },
}

export default function RouteFigure({ polyline, tracker = null, color = null, label, size = 'md', tone = 'surface', className }) {
  const sz = BOXES[size] ? size : 'md'
  const geometry = useMemo(() => {
    if (typeof polyline !== 'string' || !polyline) return null
    let points
    try {
      points = decodePolyline(polyline)
    } catch {
      return null
    }
    if (!Array.isArray(points) || points.length < 2) return null
    return projectRoute(points, BOXES[sz])
  }, [polyline, sz])
  if (!geometry) return null
  const paint = color || (tracker ? colorIdOf(tracker) : undefined)
  return (
    <RouteLine
      d={geometry.d}
      start={geometry.start}
      end={geometry.end}
      width={geometry.width}
      height={geometry.height}
      label={label}
      size={sz}
      tone={tone}
      color={paint}
      className={className}
    />
  )
}
