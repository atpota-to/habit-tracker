#!/bin/sh
# Vercel's "ignored build step" for the web app (vercel.json's ignoreCommand):
# exit 0 skips the deployment, exit 1 builds it. Any other code is not
# documented, so this only ever ends in one of the two.
#
# A deployment that changes nothing still costs everyone who opens the app
# after it an update behind the boot screen and a reload, so a merge that
# only touched the docs, the iOS app or a server makes none. It skips only
# when it is sure. Everything that is in doubt builds: no earlier deployment
# on this branch, one that isn't in this clone (Vercel's is ten commits
# deep), the same commit again (a redeploy, often for an environment
# variable), a git that fails. The folders below are the ones the build never
# reads, so a new folder counts until it is listed here.
#
# It compares with the last commit that was deployed, not with the parent, so
# a push of several commits is seen whole, and so is a change whose own build
# failed or was skipped. What was changed and put back counts as changed:
# pushes build side by side, so the change may be building now, and would go
# live with nothing after it to take it back. A commit a force push dropped
# can't be seen from here: take a change back with a revert, or redeploy.
# scripts/check-build.mjs runs every branch of it.
# The backend is its own project with its own vercel.json.

build() {
  echo "Building: $1."
  exit 1
}

prev=$VERCEL_GIT_PREVIOUS_SHA
[ -n "$prev" ] || build 'no earlier deployment to compare with'
top=$(git rev-parse --show-toplevel 2>/dev/null) && cd "$top" || build 'this is not a git clone'
was=$(git rev-parse --quiet --verify "$prev^{commit}" 2>/dev/null) || build "the last deployed commit ($prev) is not in this clone"
now=$(git rev-parse --quiet --verify 'HEAD^{commit}') || build 'there is no commit here'
[ "$was" != "$now" ] || build 'this commit is the one already deployed'

# What the web app is built from: everything but these.
set -- . \
  ':(exclude).github' \
  ':(exclude)backend' \
  ':(exclude)brand' \
  ':(exclude)docs' \
  ':(exclude)group-host' \
  ':(exclude)ios' \
  ':(exclude)jetstream-consumer' \
  ':(exclude)lexicons' \
  ':(exclude)mcp' \
  ':(exclude)sql' \
  ':(exclude,glob)*.md'

git diff --quiet "$was" "$now" -- "$@"
case $? in
  0) ;;
  1) build "the web app's files have changed since $was" ;;
  *) build 'the two commits could not be compared' ;;
esac
# Each state of the branch between the two; a merge counts as what it brought.
between=$(git log --first-parent -m --format= --name-only "$was..$now" -- "$@") || build 'the commits between the two could not be read'
[ -z "$between" ] || build "the web app's files have changed since $was, and been put back"

echo "Skipping: nothing the web app is built from has changed since $was."
exit 0
