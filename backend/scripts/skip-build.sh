#!/bin/bash
# skip-build: whether Vercel can leave this push alone (vercel.json's
# ignoreCommand). Vercel runs it in backend/ before it builds: exit 0 skips
# the build, exit 1 goes on with it.
#
# Most pushes to main are to the app, the docs, iOS or the consumer, and each
# would put the same server in production again, with its caches empty.
#
# It skips only when nothing that runs here has changed since the commit that
# was last deployed (not since the commit before, since one push can bring
# many), and builds whenever it can't tell. What was changed and put back counts
# as changed: pushes build side by side, so the change may be building now, and
# would go live with nothing after it to take it back.
# scripts/check-skip-build.mjs goes through each way out.

build() {
  echo "Building: $1"
  exit 1
}

before=$VERCEL_GIT_PREVIOUS_SHA # the last successful deployment of this branch
now=$VERCEL_GIT_COMMIT_SHA

[ -n "$before" ] || build "no deployment of this branch to compare with"
[ -n "$now" ] || build "this commit isn't named"
# A redeploy by hand, which is how a changed environment variable goes live.
[ "$before" != "$now" ] || build "the commit that is deployed, asked for again"
# Vercel clones the last ten commits only.
git cat-file -e "$before^{commit}" 2>/dev/null || build "$before isn't in this clone"

# backend/ is all there is to look at: nothing in api/ or lib/ reads a file
# outside it, nor anything in scripts/.
runs=(. ':(exclude)*.md' ':(exclude)scripts')
changed=$(git diff --name-only "$before" "$now" -- "${runs[@]}") || build "git couldn't compare $before with $now"
[ -z "$changed" ] || build "changed since $before:
$changed"
# Each state of main between the two (a merge counts as what it brought).
between=$(git log --first-parent -m --format= --name-only "$before..$now" -- "${runs[@]}") || build "git couldn't read what came after $before"
[ -z "$between" ] || build "changed since $before, and put back:
$between"

echo "Skipped: nothing that runs in backend/ has changed since $before"
exit 0
