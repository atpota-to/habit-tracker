import { Repeat2, Target, TrendingUp, ListChecks, NotebookPen } from 'lucide-react'

const MAP = { habit: Repeat2, target: Target, average: TrendingUp, project: ListChecks, logbook: NotebookPen }

export default function KindIcon({ kind, size = 18, strokeWidth = 2, ...rest }) {
  const Icon = MAP[kind] || Repeat2
  return <Icon size={size} strokeWidth={strokeWidth} {...rest} />
}
