#!/usr/bin/env bash
# Pushes a CI job's results folder as a single commit to a throwaway branch (force-pushed each run).
# Usage: publish_results.sh <results-dir> <branch>
set -u
DIR=$1; BRANCH=$2
mkdir -p "$DIR"
cd "$DIR" || exit 0
echo "sha=${GITHUB_SHA:-} run=${GITHUB_RUN_ID:-} job=${GITHUB_JOB:-} at=$(date -u +%FT%TZ)" > RUN.txt
rm -rf .git
git init -q -b results
git add -A
git -c user.name="bug-syndicate-ci" -c user.email="ci@bugsyndicate.invalid" commit -qm "CI results for ${GITHUB_SHA:-local}" || exit 0
git push -fq "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" "results:refs/heads/${BRANCH}" || echo "push of results failed"
