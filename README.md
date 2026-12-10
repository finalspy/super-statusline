# super-statusline

A configurable status line for [Claude Code](https://claude.com/claude-code) and
[GitHub Copilot CLI](https://github.com/github/copilot-cli): where you are, what
state your repository is in, and **what the session is actually consuming**.

![The status line under Claude Code and under GitHub Copilot CLI: path, git branch and pull request on the first line; model, context bar, quotas and cost on the second.](docs/media/overview.svg)

- **Filesystem, git, then AI**: the order of a shell prompt, from the most stable
  information to the fastest changing.
- **Your order**: one setting picks the segments, their order and the line breaks.
- **Interactive configurator**: presets and a live preview, no file to edit.
- **Fits the terminal**: one line when there is room, two when there is not.
- **Plain bash**: `bash`, `jq` and `git`, nothing else.

## Why

An agent that works well is an agent whose budget you can see. The context fills
up quietly, the cost adds up quietly, the quota drains quietly — and you only
notice at the point where the session degrades or stops. A status line keeps
those numbers **permanently** visible, with no command to type.

It is also a teaching tool: a bar that turns yellow and then red teaches you,
within a few sessions, to split the work up, to start a fresh session at the
right moment, and to `/compact` before you are forced to.

## Install

![Animated screencast of the installation: download the two scripts, add the statusLine key to the settings file, restart.](docs/media/install.svg)

**Requirements**: `bash`, `jq`, `git` (the git segment is simply omitted outside
a repository).

### 1. Download the scripts

Same step for both tools. They go under `~/.claude/scripts/` even if you only use
Copilot CLI: it is just a folder, Claude Code does not need to be installed.

```sh
mkdir -p ~/.claude/scripts
for script in statusline-command.sh statusline-configure.sh; do
  curl -fsSL "https://raw.githubusercontent.com/finalspy/super-statusline/main/$script" \
    -o ~/.claude/scripts/"$script"
  chmod +x ~/.claude/scripts/"$script"
done
```

### 2. Declare the status line

Add the `statusLine` key to the settings file of the tool you use (both, if you
use both). If the file already exists, keep its other keys.

| Tool | Settings file |
|---|---|
| Claude Code | `~/.claude/settings.json` |
| GitHub Copilot CLI | `~/.copilot/settings.json` |

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.claude/scripts/statusline-command.sh"
  }
}
```

For a single project with Claude Code, put the key in that repository's
`.claude/settings.json` instead.

### 3. Restart the tool

The line shows up under the prompt.

### 4. Make it yours (optional)

```sh
~/.claude/scripts/statusline-configure.sh
```

Both tools read the same config file, `~/.claude/statusline.conf`. To give
Copilot CLI its own, set this as its `command`:

```
STATUSLINE_CONFIG=~/.copilot/statusline.conf ~/.claude/scripts/statusline-command.sh
```

and create that file with:

```sh
STATUSLINE_CONFIG=~/.copilot/statusline.conf ~/.claude/scripts/statusline-configure.sh
```

### What differs under Copilot CLI

Checked with version 1.0.124:

- `cost` shows premium requests and AI units, e.g. `2 req, 0.26 AIU`;
- `quota_5h`, `quota_7d`, `cache`, `pr` and the reasoning effort are not shown:
  Copilot does not send that data.

## Segments

| Name | Shows | Details |
|---|---|---|
| `path` | current directory | `$HOME` collapsed to `~`; [abbreviation](#path-abbreviation) available |
| `git` | `develop *↑2↓1` | branch, or short SHA when HEAD is detached; `*` uncommitted or untracked files, `↑n` / `↓n` commits ahead of / behind upstream |
| `pr` | `PR #8 pending` | open pull request (`MR !8` for a GitLab merge request) and its review state |
| `model` | `Opus 5 (high)` | model, then reasoning effort when the model has one |
| `context` | `[####------] 43% (200k)` | context usage and the model's window size. With auto-compact on, recent Claude Code versions compute the percentage against the auto-compact window |
| `quota_5h` | `5h:18% @14:30` | 5-hour quota and its renewal time (Pro/Max subscribers only) |
| `quota_7d` | `7d:41% @Tue 09:00` | weekly quota and its renewal day and time (Pro/Max subscribers only) |
| `cost` | `$1.23` | session cost, a client-side estimate in USD (premium requests and AI units under Copilot CLI) |
| `cache` | `cache @13:30` | until when the prompt cache stays warm, or `cache:cold` |

The context bar is green below 50%, yellow from 50 to 79% and red from 80%. The
quotas use the same thresholds, starting from blue.

A segment whose data is missing **disappears** rather than showing a zero: at the
start of a session and right after a `/compact`, the context percentage is
unknown — a bar at 0% would be a lie.

## Configuration

### Configurator

![Animated screencast of the configurator: choosing a preset, the order, the options and the layout, with a preview of each choice.](docs/media/configure.svg)

```sh
~/.claude/scripts/statusline-configure.sh
```

It asks, with a preview of each answer: a preset (minimal, standard, full or your
current selection), the order of the segments, the options of those you kept and
the layout. Run it again at any time: Enter keeps the current value. It writes
nothing if you quit, and keeps a `.bak` of the previous file.

It expects `statusline-command.sh` in the same directory.

### Config file

The configurator writes `~/.claude/statusline.conf`, which you can also edit by
hand: one `NAME=value` per line.

```
STATUSLINE_SEGMENTS=path git / model context quota_5h cost
STATUSLINE_PATH_ABBREV=1
STATUSLINE_PATH_MAX_LEN=30
```

| Setting | Default | Effect |
|---|---|---|
| `STATUSLINE_SEGMENTS` | `path git pr / model context quota_5h quota_7d cost cache` | segments to show, in order; `/` marks a line break; spaces or commas |
| `STATUSLINE_LAYOUT` | `auto` | `auto`: break at `/` only when one line does not fit the terminal; `one`: never; `two`: always |
| `STATUSLINE_SHOW_GIT_STATUS` | `1` | `*`, `↑n` and `↓n` after the branch |
| `STATUSLINE_SHOW_EFFORT` | `1` | reasoning effort after the model |
| `STATUSLINE_PATH_ABBREV` | `0` | abbreviate long paths |
| `STATUSLINE_PATH_MAX_LEN` | `40` | length above which the path is abbreviated |

Lines that do not start with `STATUSLINE_` are ignored, and the file is parsed,
never executed. An environment variable of the same name takes precedence over
the file. `STATUSLINE_CONFIG` points to a different file.

### Path abbreviation

With `STATUSLINE_PATH_ABBREV=1`, when the path exceeds `STATUSLINE_PATH_MAX_LEN`
characters, every directory but the last is cut to the shortest prefix that no
sibling directory shares:

```
~/Documents/workspaces/Perso/yann/opensource/super-statusline
~/Doc/w/Pe/y/o/super-statusline
```

### Colors and bar

These live in the script itself: the `COLOR_*` constants (dimmed ANSI
sequences), the `-lt 50` and `-lt 80` thresholds, and `bar_width=10`. The bar
uses `#` and `-`, deliberately ASCII so it stays legible on a projector.

## How it works

The CLI writes a JSON object describing the session to stdin and renders the
script's stdout as the status line. The script reads every field it needs in **a
single `jq` call** — one call per field would be paid on every refresh — then
assembles the segments in the requested order. A field with an unexpected type
only hides its own segment.

Try it without launching Claude Code:

```sh
echo '{"workspace":{"current_dir":"'"$HOME"'"},"model":{"display_name":"Opus 5"},
       "context_window":{"used_percentage":42.7,"context_window_size":200000},"cost":{"total_cost_usd":1.2345},
       "rate_limits":{"five_hour":{"used_percentage":18,"resets_at":1893495000},
                      "seven_day":{"used_percentage":41,"resets_at":1893918600}}}' | ./statusline-command.sh
```

## Development

```sh
bash tests/run.sh
shellcheck statusline-command.sh statusline-configure.sh tests/run.sh scripts/release.sh
```

Every push to `main` that passes the tests is released automatically: the
version follows the [Conventional Commits](https://www.conventionalcommits.org/)
since the last tag. `bash scripts/release.sh --dry-run` shows what comes next.

The images are generated from the real scripts: run
`node scripts/generate-media.mjs` (needs Node.js) after changing what is displayed.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md), the [code of conduct](CODE_OF_CONDUCT.md),
the [security policy](SECURITY.md) and the [accessibility statement](ACCESSIBILITY.md).

## Credits

super-statusline started as
[2026-statusline](https://github.com/MrZzE00/2026-statusline) by
[Norbert Jeff Nadir](https://github.com/MrZzE00), written for the talk
**"Heroes: save the token, save the world"** (WAX 2026, Marseille). The idea of
keeping the session budget permanently visible, and the first version of the
script, are theirs.

## License

MIT — see [LICENSE](LICENSE). Take it, change it, pass it on.
