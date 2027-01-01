// Not found: any path no route knows (and a record permalink to something
// with no screen).
import { Link } from 'react-router-dom'
import { Button, Empty, Icons } from '../../ui'
import { HOME_PATH } from '../../app/nav.js'
import { Page } from '../../app/Screen.jsx'

export default function NotFound() {
  return (
    <Page name="not-found" title="Page not found">
      <Empty
        icon={<Icons.alert size={22} />}
        title="Nothing lives at this address"
        action={
          <Button size="sm" href={HOME_PATH} linkAs={Link}>
            Go to Home
          </Button>
        }
      >
        The link may be old, or the page may have moved.
      </Empty>
    </Page>
  )
}
