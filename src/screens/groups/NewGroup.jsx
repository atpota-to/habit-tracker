// New group (data-map §6.11): a private group without a challenge, its name
// and its first members. Built by plan P6.10.
import Placeholder from '../Placeholder.jsx'
import { GROUPS_PATH, useBack } from '../../app/nav.js'

export default function NewGroup() {
  const back = useBack(GROUPS_PATH, 'Groups')
  return <Placeholder name="new-group" title="New group" back={back} plan="P6.10" what="a new group" />
}
