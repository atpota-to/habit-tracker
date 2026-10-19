// Friends (placeholder; P5.1 builds it): friends' check-ins (Following, All,
// Discover), likes, replies, paging. Groups and challenges is a row away.
import { Link } from 'react-router-dom'
import { List, ListRow } from '../../ui'
import { GROUPS_PATH } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Friends() {
  return (
    <Placeholder name="friends" title="Friends" plan="P5.1" what="the feed of friends’ check-ins: Following, All and Discover">
      <List label="Friends">
        <ListRow variant="card" title="Groups and challenges" href={GROUPS_PATH} linkAs={Link} />
      </List>
    </Placeholder>
  )
}
