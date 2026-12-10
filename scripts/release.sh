#!/usr/bin/env bash
# Tags HEAD with the next semantic version and publishes the GitHub release.
# The commits since the last tag decide the number: a breaking change ("!" or a
# BREAKING CHANGE footer) bumps major, "feat" bumps minor, anything else patch.
# Does nothing when HEAD is already tagged, so it is safe to run again.
# Usage: release.sh [--dry-run]    (publishing needs gh and GH_TOKEN)
set -euo pipefail

semver='^[0-9]+\.[0-9]+\.[0-9]+$'

tagged=$(git tag --points-at HEAD | grep -E "$semver" || true)
if [ -n "$tagged" ]; then
  echo "HEAD is already released as ${tagged}"
  exit 0
fi

last=$(git tag --merged HEAD | grep -E "$semver" | sort -V | tail -n 1 || true)

if [ -z "$last" ]; then
  next="1.0.0"
  range="HEAD"
else
  range="${last}..HEAD"
  subjects=$(git log "$range" --format=%s)
  bodies=$(git log "$range" --format=%b)
  IFS=. read -r major minor patch <<< "$last"
  if grep -qE '^[a-z]+(\([^)]*\))?!:' <<< "$subjects" || grep -q '^BREAKING CHANGE:' <<< "$bodies"; then
    next="$(( major + 1 )).0.0"
  elif grep -qE '^feat(\([^)]*\))?:' <<< "$subjects"; then
    next="${major}.$(( minor + 1 )).0"
  else
    next="${major}.${minor}.$(( patch + 1 ))"
  fi
fi

notes=$(git log "$range" --no-merges --format='- %s')

if [ "${1:-}" = "--dry-run" ]; then
  printf 'Next release: %s\n%s\n' "$next" "$notes"
  exit 0
fi

# Creates the tag and the release in one step.
gh release create "$next" --target "$(git rev-parse HEAD)" --title "$next" --notes "$notes"
