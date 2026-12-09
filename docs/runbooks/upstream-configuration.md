# Upstream contribution: configuration series

Second series, on top of [upstream-contribution.md](upstream-contribution.md). Run that one first: its pull requests come earlier in the merge order.

## Branches, in merge order

Each branch is stacked on the previous one. "Parent" is the commit it was built on, used for rebasing.

| # | Branch | Parent |
|---|---|---|
| 1 | `bugfix/statusline-unexpected-input-types` | `6fa70d0` |
| 2 | `feature/statusline-config-file` | `01c112b` |
| 3 | `feature/statusline-git-status` | `87b3032` |
| 4 | `feature/statusline-effort` | `db698eb` |
| 5 | `feature/statusline-cache-expiry` | `1f5c409` |
| 6 | `feature/statusline-pr-segment` | `e128e59` |
| 7 | `feature/statusline-two-line-layout` | `6f5a26e` |
| 8 | `feature/statusline-configurator` | `1f06f43` |
| 9 | `chore/statusline-tests` | `698aaf4` |

The whole series sits on #3, #4, #6, #8, weekly quota, quota colors and context window size.

With that many pull requests still open upstream, consider opening only the first two and waiting for the maintainer's reaction.

## 1. Push

```sh
git push -u fork \
  bugfix/statusline-unexpected-input-types \
  feature/statusline-config-file \
  feature/statusline-git-status \
  feature/statusline-effort \
  feature/statusline-cache-expiry \
  feature/statusline-pr-segment \
  feature/statusline-two-line-layout \
  feature/statusline-configurator \
  chore/statusline-tests
```

## 2. Create the issues and pull requests

From a branch that contains this runbook. The script creates each issue, then its pull request with the right `Closes #n` and merge order. It can be run again: what exists is reused.

```sh
bash docs/runbooks/upstream/configuration/create-issues-and-prs.sh      # whole series
bash docs/runbooks/upstream/configuration/create-issues-and-prs.sh 2    # first two only
```

Texts are in `docs/runbooks/upstream/configuration/*.md`; edit them before running.

## 3. Rebase after upstream merges

When everything before a branch is merged upstream, with `<parent>` and `<branch>` from the table:

```sh
git fetch origin
git rebase --onto origin/main <parent> <branch>
git push --force-with-lease fork <branch>
```
