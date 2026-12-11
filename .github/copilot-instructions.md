# Repository instructions

## Project shape

This is a small, dependency-light Bash status-line program for Claude Code and
GitHub Copilot CLI. It has two executable scripts, plus `install.sh` which downloads and declares them:

- `statusline-command.sh` receives session JSON on stdin and writes one or more
  ANSI-colored lines to stdout.
- `statusline-configure.sh` interactively creates `~/.claude/statusline.conf`
  and previews changes by calling `statusline-command.sh`.

The user-facing behavior and configuration contract are documented in
`README.md`. The test suite is `tests/run.sh`; CI runs it plus ShellCheck.

## Web configurator

`web/` is a static SvelteKit site. `web/src/lib/render.ts` mirrors the rendering
of `statusline-command.sh`: change both together, then run `pnpm test` in
`web/`, which compares their output byte for byte.

## Build, lint, and test commands

This project has no build step or package manifest.

Run the complete suite:

```sh
bash tests/run.sh
```

Run the repository lint:

```sh
shellcheck statusline-command.sh statusline-configure.sh install.sh tests/run.sh scripts/release.sh
```

There is no test-name filter or test runner framework. To exercise one scenario,
run the command script directly with representative JSON. For example:

```sh
printf '{"cwd":"%s","model":{"display_name":"Opus 5"},"context_window":{"used_percentage":42.7,"context_window_size":200000}}' "$PWD" |
  bash statusline-command.sh
```

CI also runs the same lint and full test commands on Ubuntu in
`.github/workflows/ci.yml`.

## Architecture and data flow

`statusline-command.sh` is the main execution path:

1. Read the session JSON from stdin.
2. Resolve settings from environment variables, then the config file, then
   defaults.
3. Extract all needed fields in one `jq -r` invocation and split the result with
   US (`0x1f`) as a separator, preserving empty fields.
4. Build optional path, git, PR, model, context, quota, cost, and cache segments.
5. Assemble segments according to `STATUSLINE_SEGMENTS` and
   `STATUSLINE_LAYOUT`, stripping color only when plain-width layout checks need
   it.

Configuration is intentionally parsed rather than sourced: only
`STATUSLINE_*=*` lines with an all-uppercase/alphanumeric/underscore key are
loaded, and surrounding quotes are removed. Environment variables override the
file. The config is at `~/.claude/statusline.conf` unless `STATUSLINE_CONFIG`
points elsewhere.

The segments and layout modes are a public interface. Unknown segment names are
ignored, `/` marks a line break, and missing or unexpectedly typed JSON fields
must hide only their own segment.

## Repository conventions

- Keep both scripts portable to Bash and reasonable macOS/Linux environments.
  Do not replace shell branches or GNU/BSD fallbacks without testing both.
- Claude Code and Copilot CLI share most field names. Where Copilot differs,
  read its field first with a `//` fallback to the Claude Code one, and cover both
  shapes in the tests.
- Preserve a single `jq` call in `statusline-command.sh`; the status line is
  refreshed frequently, and one call per field would be too expensive.
- Preserve US (`0x1f`) as the inter-field separator. Tabs are IFS whitespace and
  can shift fields when an intermediate value is empty.
- Treat stdin and display data as untrusted: unexpected JSON types must not
  fail the whole status line, and control characters must be removed before
  terminal output.
- Use `/usr/bin/printf` and `LC_ALL=C` when formatting locale-sensitive numbers.
  A direct Bash arithmetic or formatted `printf` path is not equivalent across
  locales.
- Git operations should use `git -C "$cwd"` and `--no-optional-locks`.
- Config keys are `STATUSLINE_*`, with defaults centralized by fallbacks in
  `statusline-command.sh` and with matching entries in the configurator.
- Tests use literal ASCII output with ANSI escapes removed. They isolate
  `HOME`, `STATUSLINE_*`, and `TZ`; add a focused `check` call in `tests/run.sh`
  for behavior changes.
