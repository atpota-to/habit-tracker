import { Repeat2, Target, TrendingUp, ListChecks } from 'lucide-react'

const MAP = { habit: Repeat2, target: Target, average: TrendingUp, project: ListChecks }

export default function KindIcon({ kind, size = 18, strokeWidth = 2, ...rest }) {
  const Icon = MAP[kind] || Repeat2
  return <Icon size={size} strokeWidth={strokeWidth} {...rest} />
}
