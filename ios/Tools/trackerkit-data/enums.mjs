// F-enums (01 §4.5 and §4.6, K1.2): what the web's own code has for the
// enums of `Model/Enums.swift` that no lexicon declares, and for the lists
// it keeps beside a lexicon's. The enums a lexicon does declare are checked
// against `lexicons/*.json` itself, read in place by the Swift tests.
//
//   js-model-enums.json   constants/kinds.js, constants/spaces.js,
//                         utils/shareTriggers.js, utils/charts.js,
//                         utils/engagement.js, utils/checkin.js: the lists;
//                         kinds.js#hasActiveGoal: which goals are a goal;
//                         utils/images.js#imageCid: a blob's CID
//
// Lists keep the order the JS has them in. Where the JS has no list of its
// own (the reach aggregations, the share triggers) the values are the ones
// its tables hold, in the order they are first met.

// Each value once, in the order first met.
const unique = (values) => [...new Set(values)]

// A tracker's value, with every kind of thing in the place of its goal and
// of the goal's type.
const GOALS = [
  // 01 §6.8
  { goal: { type: 'streak' } },
  { goal: {} },
  {},
  { goal: { type: null } },
  { goal: { type: 'frobnicate' } },
  // a goal with every other key and no type
  { goal: { basis: 'count', targetValue: 10, cadence: { frequency: 'daily' } } },
  { goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 } },
  // a type that is not a string
  { goal: { type: '' } },
  { goal: { type: 'none' } },
  { goal: { type: 0 } },
  { goal: { type: false } },
  { goal: { type: true } },
  { goal: { type: [] } },
  { goal: { type: {} } },
  // a goal that is not an object
  { goal: null },
  { goal: 'streak' },
  { goal: '' },
  { goal: 5 },
  { goal: 0 },
  { goal: true },
  { goal: [] },
  { goal: [{ type: 'streak' }] },
]

// Blobs as a record holds one, whole and broken. `image` may be anything a
// record could hold in that place.
const BLOBS = [
  // 01 §6.13 test 9
  { $type: 'blob', ref: { $link: 'bafkreiabc' }, mimeType: 'image/jpeg', size: 12345 },
  { ref: 'bafkreixyz' },
  // as a PDS returns one, and the older shape with a bare `cid`
  { $type: 'blob', ref: { $link: 'bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku' }, mimeType: 'image/png', size: 1 },
  { cid: 'bafkreiabc', mimeType: 'image/jpeg' },
  { ref: { $link: 'bafkreiabc', extra: 1 } },
  { ref: { $link: 'bafkreiabc' }, cid: 'bafkreixyz' },
  { ref: ' ' },
  { ref: 'bafkreiabc ' },
  { ref: 'é' },
  // nothing to read
  {},
  { ref: null },
  { ref: '' },
  { ref: 0 },
  { ref: false },
  { ref: [] },
  { mimeType: 'image/jpeg', size: 1 },
  null,
  'bafkreiabc',
  5,
  true,
  [],
  [{ ref: 'bafkreiabc' }],
  // a ref that is truthy and is not a CID
  { ref: {} },
  { ref: { $link: '' } },
  { ref: { $link: null } },
  { ref: { $link: 5 } },
  { ref: { $link: true } },
  { ref: { $link: ['bafkreiabc'] } },
  { ref: { $link: { nested: 'bafkreiabc' } } },
  { ref: { link: 'bafkreiabc' } },
  { ref: 5 },
  { ref: true },
  { ref: ['bafkreiabc'] },
  { ref: [1, 2] },
]

export default function register({ fixture, load, fail, LONDON }) {
  fixture('js-model-enums', async () => {
    const kinds = await load('src/constants/kinds.js')
    const spaces = await load('src/constants/spaces.js')
    const share = await load('src/utils/shareTriggers.js')
    const charts = await load('src/utils/charts.js')
    const engagement = await load('src/utils/engagement.js')
    const checkin = await load('src/utils/checkin.js')
    const { imageCid } = await load('src/utils/images.js')

    // charts.js#widgetConfig writes `basis` as the part of a dataset
    // source's id before the colon. The ids are datasetSources': the rows,
    // a field, a rollup.
    const sources = charts.datasetSources({
      value: { fields: [{ key: 'reps', label: 'Reps', type: 'number' }], rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * 2' }] },
    })
    const widgetBases = sources.map((s) => charts.widgetConfig({ type: 'line', isDataset: true, source: s.id }).basis)
    if (widgetBases.some((b) => typeof b !== 'string')) fail('charts.js#widgetConfig no longer writes `basis` for a dataset source')

    // A blob's CID. imageCid takes the image object (`{ image: blob }`), as
    // useAvatarUrl hands it a profile's blob. Where the answer is null, or
    // is the text the ref or its `$link` holds, it is a row of `blobCid`.
    // Where the JS made a text out of something else (`ref.toString()`), or
    // handed back a `$link` that is not a string, the row is in `coerced`.
    const blobCid = []
    const coerced = []
    for (const blob of BLOBS) {
      const js = imageCid({ image: blob })
      const ref = blob && typeof blob === 'object' && !Array.isArray(blob) ? blob.ref : undefined
      const spelled = typeof js === 'string' && (js === ref || (ref && typeof ref === 'object' && js === ref.$link))
      if (js === null || spelled) blobCid.push({ blob, cid: js })
      else coerced.push({ blob, js })
    }

    return {
      about:
        'The lists the web has for enums no lexicon declares, or keeps beside a lexicon, and two readings of a record. substrateOrder: kinds.js SUBSTRATE_ORDER. inputMethods: INPUT_METHODS, by substrate. inputMethodMeta: the keys of INPUT_METHOD_META. goalTypes: the values of GOAL_TYPES. goalsOffered and reachAggs: every value in GOALS_FOR_INPUT and in REACH_AGG_FOR_INPUT, each once. shareTriggers: every `value` in shareTriggers.js TRIGGERS, each once. destinations: the values of spaces.js DESTINATION. widgetTypes, widgetPeriods and widgetStats: the keys of charts.js TYPE_WORD, PERIOD_WORD and STAT_WORD; widgetAggregations: the ids of WIDGET_OPTIONS.aggregation; widgetBases: the `basis` charts.js#widgetConfig writes for each of datasetSources (the rows, a field, a rollup). engagementModes: engagement.js ENGAGEMENT_MODES. scheduleKinds: checkin.js SCHEDULE_KINDS. activeGoal: kinds.js#hasActiveGoal({ value }) for the `value` of a tracker. blobCid: images.js#imageCid({ image: blob }) as `cid`, where it is null or the text the ref holds; coerced: the blobs where the JS made its answer (`js`) out of something that is not a CID.',
      substrateOrder: kinds.SUBSTRATE_ORDER,
      inputMethods: kinds.INPUT_METHODS,
      inputMethodMeta: Object.keys(kinds.INPUT_METHOD_META),
      goalTypes: Object.values(kinds.GOAL_TYPES),
      goalsOffered: unique(Object.values(kinds.GOALS_FOR_INPUT).flat()),
      reachAggs: unique(Object.values(kinds.REACH_AGG_FOR_INPUT).flat()),
      shareTriggers: unique(Object.values(share.TRIGGERS).flatMap((list) => list.map((t) => t.value))),
      destinations: Object.values(spaces.DESTINATION),
      widgetTypes: Object.keys(charts.TYPE_WORD),
      widgetPeriods: Object.keys(charts.PERIOD_WORD),
      widgetStats: Object.keys(charts.STAT_WORD),
      widgetAggregations: charts.WIDGET_OPTIONS.aggregation.map((a) => a.id),
      widgetBases,
      engagementModes: engagement.ENGAGEMENT_MODES,
      scheduleKinds: checkin.SCHEDULE_KINDS,
      activeGoal: GOALS.map((value) => ({ value, active: kinds.hasActiveGoal({ value }) })),
      blobCid,
      coerced,
    }
  }, { zone: LONDON, depth: 2 })
}
