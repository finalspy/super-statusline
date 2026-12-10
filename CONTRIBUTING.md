# Contributing

Thanks for helping. Bug reports, ideas and pull requests are all welcome. By
taking part you agree to the [code of conduct](CODE_OF_CONDUCT.md).

Security problems do not go in public issues: see [SECURITY.md](SECURITY.md).

## Setup

You need `bash`, `jq`, `git` and [`shellcheck`](https://www.shellcheck.net/).
There is no build step.

```sh
git clone https://github.com/finalspy/super-statusline.git
cd super-statusline
bash tests/run.sh
shellcheck statusline-command.sh statusline-configure.sh install.sh tests/run.sh scripts/release.sh
```

## Making a change

1. For anything bigger than a small fix, open an issue first.
2. Branch from `develop`, named `<type>/<short-description>` with type
   `feature`, `bugfix`, `hotfix` or `chore` (documentation goes under `chore`).
3. Add a `check` in `tests/run.sh` for any change of behaviour, and update the
   README when what the user sees changes.
4. Open the pull request against `develop`. History stays linear: rebase, do not
   merge.

## Commit messages

[Conventional Commits](https://www.conventionalcommits.org/): `type(scope): message`,
with type `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `chore` or `ci`.
They decide the version number and become the release notes.

## Ground rules for the script

- One `jq` call: the status line is refreshed constantly.
- Everything read from stdin is untrusted: strip control characters before
  printing, and never evaluate the config file.
- A missing or malformed field hides its own segment, nothing else.
- Keep it working with both GNU and BSD/macOS tools.
