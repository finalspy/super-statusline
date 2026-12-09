# statusline-command.sh

A status line for [Claude Code](https://claude.com/claude-code) that shows, on
every refresh, **what the session is actually consuming**: how full the context
window is, the estimated cost, and how much of the 5-hour and weekly quotas is
already gone.

```
Opus 5 | webapp-6demos | ~/Desktop/DROPS/2026-WAXConf | [####------] 43% (200k) | $1.23 | 5h:18% @14:30 | 7d:41% @Tue 09:00
```

Left to right: model, git branch, current path, context bar, session cost,
5-hour quota, weekly quota.

## Why

An agent that works well is an agent whose budget you can see. The context fills
up quietly, the cost adds up quietly, the quota drains quietly — and you only
notice at the point where the session degrades or stops. A status line keeps
those three numbers **permanently** visible, with no command to type.

It is also a teaching tool: a bar that turns yellow and then red teaches you,
within a few sessions, to split the work up, to start a fresh session at the
right moment, and to `/compact` before you are forced to.

Shared for the talk **"Heroes: save the token, save the world"**
(WAX 2026, Marseille).

## Install

**Requirements**: `bash`, `jq`, `git` (the branch segment is simply omitted
outside a repository).

1. Grab the script:

```sh
mkdir -p ~/.claude/scripts
curl -fsSL https://raw.githubusercontent.com/MrZzE00/2026-statusline/main/statusline-command.sh \
  -o ~/.claude/scripts/statusline-command.sh
chmod +x ~/.claude/scripts/statusline-command.sh
```

2. Declare it in `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.claude/scripts/statusline-command.sh"
  }
}
```

3. Restart Claude Code. The line shows up under the prompt.

To enable it for a single project, put the same key in that repository's
`.claude/settings.json` instead of the global file.

## What the script does

Claude Code writes a JSON object describing the session state to stdin, and
renders the script's stdout as the status line. This script reads the fields it
needs in **a single `jq` call** — one call per field would be paid on every
refresh — then assembles the segments.

| Segment | JSON source | Behaviour |
|---|---|---|
| Model | `.model.display_name` | omitted when absent |
| Branch | `git branch --show-current` | short SHA when HEAD is detached; omitted outside a repo |
| Path | `.workspace.current_dir` / `.cwd` | `$HOME` collapsed to `~` |
| Context | `.context_window.used_percentage`, `.context_window_size` | 10-step bar, green < 50%, yellow 50-79%, red ≥ 80%; `(200k)` / `(1M)` is the model's window size, omitted when absent. With auto-compact on, recent Claude Code versions compute the percentage against the auto-compact window |
| Cost | `.cost.total_cost_usd` | client-side estimate, in USD |
| 5-hour quota | `.rate_limits.five_hour.used_percentage`, `.resets_at` | Pro/Max subscribers only; `@HH:MM` is the window renewal time (local time), omitted when absent |
| Weekly quota | `.rate_limits.seven_day.used_percentage`, `.resets_at` | Pro/Max subscribers only; `@Day HH:MM` is the window renewal time (local time), omitted when absent |

Both quota segments are blue below 50%, yellow from 50 to 79% and red from 80%.

Any segment whose data is missing **disappears** rather than showing a zero: at
the start of a session and right after a `/compact`, the context percentage is
`null` — a bar at 0% would be a lie.

## Configuration

The quickest way is the interactive configurator: it asks about each segment,
shows a preview of every choice, then writes the config file.

```sh
curl -fsSL https://raw.githubusercontent.com/MrZzE00/2026-statusline/main/statusline-configure.sh \
  -o ~/.claude/scripts/statusline-configure.sh
bash ~/.claude/scripts/statusline-configure.sh
```

It expects `statusline-command.sh` in the same directory. Run it again at any time:
the current values are the default answers.

By hand instead: create `~/.claude/statusline.conf` with one `NAME=value` per line,
without quotes. Lines that do not start with `STATUSLINE_` are ignored.

```
STATUSLINE_SHOW_COST=0
STATUSLINE_PATH_ABBREV=1
STATUSLINE_PATH_MAX_LEN=30
```

| Setting | Default | Effect |
|---|---|---|
| `STATUSLINE_SHOW_MODEL` | `1` | model name |
| `STATUSLINE_SHOW_EFFORT` | `0` | reasoning effort after the model, e.g. `(high)`; omitted for models without it |
| `STATUSLINE_SHOW_BRANCH` | `1` | git branch |
| `STATUSLINE_SHOW_GIT_STATUS` | `0` | after the branch: `*` for uncommitted or untracked files, `↑n` / `↓n` commits ahead of / behind upstream |
| `STATUSLINE_SHOW_PATH` | `1` | current path |
| `STATUSLINE_SHOW_PR` | `0` | open pull / merge request and its review state, e.g. `PR #8 pending` |
| `STATUSLINE_SHOW_CONTEXT` | `1` | context bar |
| `STATUSLINE_SHOW_COST` | `1` | session cost |
| `STATUSLINE_SHOW_QUOTA_5H` | `1` | 5-hour quota |
| `STATUSLINE_SHOW_QUOTA_7D` | `1` | weekly quota |
| `STATUSLINE_SHOW_CACHE` | `0` | prompt cache: `cache @HH:MM` (warm until then) or `cache:cold` |
| `STATUSLINE_PATH_ABBREV` | `0` | abbreviate long paths, see below |
| `STATUSLINE_PATH_MAX_LEN` | `40` | length above which the path is abbreviated |
| `STATUSLINE_LAYOUT` | `one` | `one` line, `two` lines (session, then consumption), or `auto`: two only when one does not fit the terminal width |

An environment variable of the same name takes precedence over the file.
`STATUSLINE_CONFIG` points to a different file.

## Path abbreviation

Off by default. Set `STATUSLINE_PATH_ABBREV=1` to shorten long paths the way
many shell prompts do: when the displayed path exceeds `STATUSLINE_PATH_MAX_LEN`
characters (default `40`), every directory but the last is cut to the shortest
prefix that no sibling directory shares.

```
~/Documents/workspaces/Perso/yann/opensource/2026-statusline
~/Doc/w/Pe/y/o/2026-statusline
```

Set it in the config file, or in the `statusLine` command:
`"command": "STATUSLINE_PATH_ABBREV=1 ~/.claude/scripts/statusline-command.sh"`.

## Customising

Almost everything sits near the top of the file:

- **colours**: the `COLOR_*` constants, dimmed ANSI sequences (`$'\033[2;..m'`);
- **bar and quota thresholds**: the `-lt 50` and `-lt 80` comparisons;
- **bar width**: `bar_width=10`;
- **segment order and presence**: the `segments+=(...)` block at the end;
- **bar characters**: `#` and `-`, deliberately ASCII so they stay legible on a
  conference terminal or a projector.

## Testing without launching Claude Code

```sh
echo '{"workspace":{"current_dir":"'"$HOME"'"},"model":{"display_name":"Opus 5"},
       "context_window":{"used_percentage":42.7,"context_window_size":200000},"cost":{"total_cost_usd":1.2345},
       "rate_limits":{"five_hour":{"used_percentage":18,"resets_at":1893495000},
                      "seven_day":{"used_percentage":41,"resets_at":1893918600}}}' | ./statusline-command.sh
```

## Development

```sh
bash tests/run.sh
shellcheck statusline-command.sh statusline-configure.sh tests/run.sh
```

## License

MIT — see [LICENSE](LICENSE). Take it, change it, pass it on.
