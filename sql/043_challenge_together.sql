-- ============================================================================
-- 043_challenge_together.sql: what everyone in a challenge has added up, for one
-- with a target they reach together (D-81 §14, docs/design/decisions.md)
--
-- `trackerapp_challenge_together(uris)`: for each public challenge named, the sum
-- of its board. It reads the board as the app does, through 038's
-- trackerapp_challenge_standings, so a hidden challenge answers nothing and an
-- account a moderator stopped isn't in the sum; and only a board whose figures
-- add up (`measure` 'total', 'rows' or 'column': never an average, a streak or a
-- project's steps). The sum is in what the records store (metres at their scale,
-- seconds, rows), as the board's own `total` is. A challenge nobody has logged
-- for has no row.
--
-- Nothing is written, no table or column is added, and the consumer is unchanged:
-- a challenge's `sharedTarget` is in the record it keeps whole, and the app reads
-- it from there.
--
-- WHEN: after 038 and 039. Before or after the web app that asks: until it is in,
-- the app says everyone's total isn't online yet. Safe to run again. It is a
-- function and not a view so that 038 and 039, which take the standings view down
-- and make it again, can be run again without this one in their way: it finds the
-- new view by its name.
-- ============================================================================

CREATE OR REPLACE FUNCTION trackerapp.trackerapp_challenge_together(p_uris TEXT[])
RETURNS TABLE (challenge_uri TEXT, total NUMERIC)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT s.challenge_uri, SUM(s.total)
  FROM trackerapp.trackerapp_challenge_standings s
  WHERE s.challenge_uri = ANY (p_uris[1:100])
    AND s.measure IN ('total', 'rows', 'column')
  GROUP BY s.challenge_uri
$$;

REVOKE ALL ON FUNCTION trackerapp.trackerapp_challenge_together(TEXT[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_challenge_together(TEXT[]) TO anon, authenticated, service_role;
