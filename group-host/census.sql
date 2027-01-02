-- How many people are in each group here, as one line of JSON (census.sh; README.md,
-- "Counting the groups").
--
-- This is all of what leaves the host's database for the app's Groups we host page, so what
-- isn't selected here can't be shown there: no member, no role, nobody who started a group or
-- asked to join one, no name, no record, and nothing about when a group was last used.
-- scripts/check-group-census.mjs holds it to that, over the host's own schema.
SELECT json_object(
	'v', 1,
	'at', unixepoch() * 1000,
	-- Everyone in any of them, once each: a figure, never the list it is counted from.
	'people', (
		SELECT COUNT(DISTINCT m.path)
		FROM account a
		JOIN space_record m ON m.did = a.did AND m.space = 'at:space/' || a.did || '/org.atgrp.members/self'
		WHERE m.path >= 'org.atgrp.membership/' AND m.path < 'org.atgrp.membership0'
	),
	-- json(): what comes out of a subquery is a list in some releases of sqlite and a string in others.
	'groups', json((
		SELECT json_group_array(json_object(
			'did', g.did,
			'address', g.handle,
			-- The day it started here, or came here from another host. Not the time.
			'since', date(g.created_at, 'unixepoch'),
			'members', (
				SELECT COUNT(*)
				FROM space_record m
				WHERE m.did = g.did AND m.space = 'at:space/' || g.did || '/org.atgrp.members/self'
					AND m.path >= 'org.atgrp.membership/' AND m.path < 'org.atgrp.membership0'
			),
			'state', CASE
				WHEN EXISTS (SELECT 1 FROM host_takedown t WHERE t.did = g.did) THEN 'down'
				WHEN EXISTS (SELECT 1 FROM group_receive r WHERE r.did = g.did) THEN 'arriving'
				WHEN EXISTS (SELECT 1 FROM account_import i WHERE i.did = g.did) THEN 'arriving'
				WHEN EXISTS (SELECT 1 FROM deactivation d WHERE d.did = g.did) THEN 'off'
				ELSE 'on'
			END,
			-- Whether anyone may read its name and picture. Anyone can ask the host that.
			'public', json(CASE WHEN EXISTS (
				SELECT 1 FROM space s
				WHERE s.uri = 'at:space/' || g.did || '/org.atgrp.meta/self' AND s.public_read <> 0
			) THEN 'true' ELSE 'false' END)
		))
		FROM (SELECT did, handle, created_at FROM account ORDER BY created_at DESC, did) g
	))
);
