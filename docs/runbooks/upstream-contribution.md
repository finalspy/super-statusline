# Upstream contribution: context size and quotas

Target repository: `MrZzE00/2026-statusline`. Branches are pushed to the `finalspy` fork.

## Branches

| Branch | Based on | Content |
|---|---|---|
| `feature/statusline-weekly-quota` | `feature/statusline-5h-reset-time` (PR #6) | weekly quota segment |
| `feature/statusline-quota-colors` | `feature/statusline-weekly-quota` | threshold colors on quotas |
| `feature/statusline-context-window-size` | upstream `main` | context window size |

## Recommended merge order

1. PR #3, install location (docs)
2. PR #4, escape injection fix
3. PR #6, 5-hour renewal time
4. PR #8, path abbreviation
5. Weekly quota
6. Quota colors
7. Context window size

Hard dependencies: weekly quota needs #6, quota colors needs weekly quota. The rest is a recommendation that limits conflicts.

## 1. Push

```sh
git push -u fork feature/statusline-weekly-quota feature/statusline-quota-colors feature/statusline-context-window-size
```

## 2. Create the issues, then the PRs

Run from the repository root, on a branch that contains `docs/runbooks/upstream/`, in a single shell session (the PR commands reuse the issue numbers).

```sh
REPO=MrZzE00/2026-statusline
D=docs/runbooks/upstream

url=$(gh issue create -R $REPO --title "Show the weekly quota and its renewal time" --body-file $D/issue-weekly-quota.md); WEEKLY=${url##*/}
url=$(gh issue create -R $REPO --title "Color the quota segments by usage level" --body-file $D/issue-quota-colors.md); COLORS=${url##*/}
url=$(gh issue create -R $REPO --title "Show the context window size next to the usage bar" --body-file $D/issue-context-size.md); CTXSIZE=${url##*/}
echo "weekly=$WEEKLY colors=$COLORS context=$CTXSIZE"
```

Check that three numbers are printed, then:

```sh
gh pr create -R $REPO --base main --head finalspy:feature/statusline-weekly-quota \
  --title "feat(statusline): show the weekly quota and its renewal time" \
  --body "$(sed "s/__ISSUE__/$WEEKLY/" $D/pr-weekly-quota.md)"

gh pr create -R $REPO --base main --head finalspy:feature/statusline-quota-colors \
  --title "feat(statusline): color the quota segments by usage level" \
  --body "$(sed "s/__ISSUE__/$COLORS/;s/__WEEKLY__/$WEEKLY/" $D/pr-quota-colors.md)"

gh pr create -R $REPO --base main --head finalspy:feature/statusline-context-window-size \
  --title "feat(statusline): show the context window size next to the usage bar" \
  --body "$(sed "s/__ISSUE__/$CTXSIZE/" $D/pr-context-size.md)"
```

## 3. Rebase after upstream merges

Always start with `git fetch origin`. The `--onto` form works whether the maintainer merges, rebases or squashes.

After #6 is merged (`0b7276a` is the tip of #6 the weekly branch was built on):

```sh
git rebase --onto origin/main 0b7276a feature/statusline-weekly-quota
git push --force-with-lease fork feature/statusline-weekly-quota
```

After the weekly quota PR is merged (`f5c4587` is the weekly commit the colors branch was built on):

```sh
git rebase --onto origin/main f5c4587 feature/statusline-quota-colors
git push --force-with-lease fork feature/statusline-quota-colors
```

For the context size branch, after the other PRs are merged:

```sh
git rebase origin/main feature/statusline-context-window-size
git push --force-with-lease fork feature/statusline-context-window-size
```

Expected conflicts are on the `IFS=... read` line, the `jq` field list and the README examples: keep every variable and field from both sides, in the same order in `read` and in `jq`, and keep `printf '%s' "$input"` once #4 is in. The resolved result is the script on `chore/upstream-contribution-context-quotas`.
