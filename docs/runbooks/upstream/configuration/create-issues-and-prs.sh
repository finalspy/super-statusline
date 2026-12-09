#!/usr/bin/env bash
# Creates, in merge order, one upstream issue and one pull request per branch of
# the configuration series. Safe to run again: existing ones are reused.
# The branches must already be on the fork.
# Usage: create-issues-and-prs.sh [how many, from the start of the series]
set -euo pipefail

repo="MrZzE00/2026-statusline"
owner="finalspy"
dir=$(cd "$(dirname "$0")" && pwd)

# slug|branch|title
series="unexpected-types|bugfix/statusline-unexpected-input-types|fix(statusline): keep the other segments when a field has an unexpected type
config-file|feature/statusline-config-file|feat(statusline): choose the displayed segments from a config file
git-status|feature/statusline-git-status|feat(statusline): show the working tree state next to the branch
effort|feature/statusline-effort|feat(statusline): show the reasoning effort next to the model
cache-expiry|feature/statusline-cache-expiry|feat(statusline): show until when the prompt cache stays warm
pr-segment|feature/statusline-pr-segment|feat(statusline): show the open pull request and its review state
two-line-layout|feature/statusline-two-line-layout|feat(statusline): add a two-line layout, forced or based on terminal width
configurator|feature/statusline-configurator|feat(statusline): add an interactive configurator with live preview
tests|chore/statusline-tests|test(statusline): add tests and a lint workflow"

total=$(printf '%s\n' "$series" | wc -l)
limit="${1:-$total}"
previous=""
count=0

while IFS='|' read -r slug branch title; do
  count=$(( count + 1 ))
  [ "$count" -le "$limit" ] || break
  # Issue titles drop the "type(scope): " prefix.
  subject="${title#*: }"
  subject="$(printf '%s' "${subject:0:1}" | tr '[:lower:]' '[:upper:]')${subject:1}"

  issue=$(gh issue list -R "$repo" --state all --limit 200 --json number,title |
    jq -r --arg t "$subject" 'map(select(.title == $t)) | .[0].number // empty')
  if [ -z "$issue" ]; then
    url=$(gh issue create -R "$repo" --title "$subject" --body-file "$dir/$slug.issue.md" </dev/null)
    issue="${url##*/}"
  fi

  order="**Merge order:** after #3, #4, #6, #8 and the weekly quota, quota colors and context size pull requests"
  [ -n "$previous" ] && order="${order}, then after the one closing #${previous}"
  order="${order}. This branch is stacked on them, so the diff also shows their commits until they are merged. I will rebase on \`main\` as they land."
  body="Closes #${issue}

$(cat "$dir/$slug.pr.md")

${order}"

  pr=$(gh pr list -R "$repo" --state all --limit 200 --json number,headRefName |
    jq -r --arg b "$branch" 'map(select(.headRefName == $b)) | .[0].number // empty')
  if [ -z "$pr" ]; then
    gh pr create -R "$repo" --base main --head "${owner}:${branch}" --title "$title" --body "$body" </dev/null
  else
    echo "PR #${pr} already exists for ${branch}"
  fi
  previous="$issue"
done <<< "$series"
