# super-statusline

A configurable status line for [Claude Code](https://claude.com/claude-code),
[GitHub Copilot CLI](https://github.com/github/copilot-cli) and, experimentally,
[Factory Droid](https://factory.ai): where you are, what state your repository is
in, and **what the session is actually consuming**.

**[Try it in your browser](https://finalspy.github.io/super-statusline/)** ·
**[Install](#install)** · **[Supported tools](#supported-tools)** ·
**[Configure](#configuration)** · **[Segments](#segments)**

![The status line under Claude Code and under GitHub Copilot CLI: path, git branch and pull request on the first line; model, context bar, quotas and cost on the second.](docs/media/overview.svg)

- **Filesystem, git, then AI**: the order of a shell prompt, from the most stable
  information to the fastest changing.
- **Your order**: one setting picks the segments, their order and the line breaks.
- **Colors that warn you**: green, yellow, orange then red as context and quotas
  fill up.
- **One-command guided install**, then an interactive configurator with a live preview:
  bars, icons (emoji or Nerd Font), presets.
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

## Supported tools

| Tool | Status | What you get |
|---|---|---|
| Claude Code | ✅ supported | every segment |
| GitHub Copilot CLI | ✅ supported | path, git, model, context, cost as premium requests and AI units ([details](#what-differs-under-copilot-cli)) |
| Factory Droid | 🧪 experimental | declared by the installer, not yet tested against a real session ([details](#factory-droid-experimental)) |

### Why not the others?

This status line is a script: the tool has to **run a command of yours, send it
the session data and display what it prints**. A tool without that hook cannot be
supported from the outside, whatever we write here. State as of December 2026,
from their documentation:

| Tool | Why it is not supported |
|---|---|
| OpenAI Codex CLI | its footer only offers a list of built-in items to pick from |
| Gemini CLI | its footer items can only be shown or hidden |
| Kiro CLI | no custom status line setting documented |
| Aider | no status line option |
| OpenCode | no command hook; it would take a dedicated plugin ([on the roadmap](#roadmap)) |
| Qwen Code, Cursor CLI | not confirmed either way: their documentation could not be checked |

If one of them gains such a hook, or you know we missed it,
[open an issue](https://github.com/finalspy/super-statusline/issues/new/choose).

## Install

![Animated screencast of the installation: one command, choose the tools from a list, three steps, then the status line appears.](docs/media/install.svg)

**Requirements**: `bash`, `curl`, `jq`, `git`.

```sh
curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh | bash
```

It guides you through it:

1. **Pick your tools** from a list; those found on your machine are preselected,
   so Enter is usually enough.
2. It **downloads the scripts** into `~/.claude/scripts/` (just a folder: Claude
   Code does not need to be installed).
3. It **declares the status line** in each tool's settings, keeping your other
   settings and a `.bak` of the file. An existing status line is left alone
   unless you pass `--force`.
4. It offers to run the [configurator](#configurator).

Then restart your tool. Run the same command again to update, or to add a tool.

To skip the question about tools:

```sh
curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh |
  bash -s -- --copilot --no-configure
```

Options: `--claude`, `--copilot`, `--droid`, `--force`, `--no-configure`.

### By hand

1. Download the scripts:

```sh
mkdir -p ~/.claude/scripts
for script in statusline-command.sh statusline-configure.sh; do
  curl -fsSL "https://raw.githubusercontent.com/finalspy/super-statusline/main/$script" \
    -o ~/.claude/scripts/"$script"
  chmod +x ~/.claude/scripts/"$script"
done
```

2. Add the `statusLine` key to the settings file of your tool, keeping its other
   keys: `~/.claude/settings.json` for Claude Code (or a project's
   `.claude/settings.json`), `~/.copilot/settings.json` for Copilot CLI. Droid
   takes a [different shape](#factory-droid-experimental).

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.claude/scripts/statusline-command.sh"
  }
}
```

3. Restart the tool. The line shows up under the prompt.

### A separate configuration for Copilot CLI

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

### Factory Droid (experimental)

Droid can run a status line command, but its documentation does not say what data
it sends. Until it has been tested against a real session, expect the path and git
segments to work and others to be missing.

1. Install Droid and sign in, following
   [Factory's quickstart](https://docs.factory.com/droid-cli/quickstart):

```sh
curl -fsSL https://app.factory.ai/cli | sh
droid
```

2. Install the status line for it:

```sh
curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh |
  bash -s -- --droid
```

   which writes this to `~/.factory/settings.json`, with your home directory
   spelled out:

```json
{
  "statusLine": {
    "command": "/home/you/.claude/scripts/statusline-command.sh",
    "maxRows": 2
  }
}
```

3. Restart Droid. To help finish the support,
   [send us what Droid sends](CONTRIBUTING.md#supporting-a-tool).

## Segments

| Name | Shows | Details |
|---|---|---|
| `path` | current directory | `$HOME` collapsed to `~`; [abbreviation](#path-abbreviation) available |
| `git` | `develop *↑2↓1` | branch, or short SHA when HEAD is detached; `*` uncommitted or untracked files, `↑n` / `↓n` commits ahead of / behind upstream |
| `pr` | `PR #8 pending` | open pull request (`MR !8` for a GitLab merge request) and its review state |
| `model` | `Opus 5 (high)` | model, then reasoning effort when the model has one |
| `context` | `████░░░░░░ 43% (200k)` | context usage and the model's window size. With auto-compact on, recent Claude Code versions compute the percentage against the auto-compact window |
| `quota_5h` | `5h:18% @14:30` | 5-hour quota and its renewal time, or the time left (`5h:18% in 2h05`); Pro/Max subscribers only |
| `quota_7d` | `7d:41% @Tue 09:00` | weekly quota and its renewal day and time (Pro/Max subscribers only) |
| `cost` | `$1.23` | session cost, a client-side estimate in USD (premium requests and AI units under Copilot CLI) |
| `cache` | `cache @13:30` | until when the prompt cache stays warm, or `cache:cold` |
| `ram` | `ram 62%` | memory in use ([machine segments](#machine-segments)) |
| `cpu` | `cpu 35%` | one-minute load average over the number of cores; can exceed 100% |
| `disk` | `disk 57%` | space used on `/` (on macOS, on the data volume) |
| `battery` | `bat 47%` | battery charge, `+` while charging; hidden on machines without one |

### Colors

Context and quotas are colored by how much is used:

| Used | Color |
|---|---|
| below 50% | green |
| 50 to 74% | yellow |
| 75 to 89% | orange (needs a 256-color terminal) |
| 90% and more | red |

With `STATUSLINE_QUOTA_COLOR=pace`, quotas are colored by **how fast** you spend
them instead: 80% used ten minutes before the renewal is green, 80% used in the
first hour is red. The color follows the gap between the share used and the share
of the window elapsed: none or negative is green, up to 10 points yellow, up to
25 orange, beyond that red. From 95% used it is always red.

Set [`NO_COLOR`](https://no-color.org) to turn all colors off.

### Machine segments

`ram`, `cpu`, `disk` and `battery` are off by default. Add the ones you want:

```
STATUSLINE_SEGMENTS=path git / model context quota_5h / ram cpu disk battery
STATUSLINE_LAYOUT=two
```

They use the same colors as the rest, except the battery, which turns red when
**low**. They can have a bar too (`STATUSLINE_BARS=context ram battery`).

The status line only refreshes when the session does. To keep these values current
while idle, add `refreshInterval` (in seconds) to the `statusLine` settings of
Claude Code or Copilot CLI:

```json
"statusLine": {
  "type": "command",
  "command": "~/.claude/scripts/statusline-command.sh",
  "refreshInterval": 30
}
```

### Missing data

A segment whose data is missing **disappears** rather than showing a zero: at the
start of a session and right after a `/compact`, the context percentage is
unknown — a bar at 0% would be a lie.

## Configuration

Three ways, all producing the same file: the web configurator, the terminal
configurator, or editing the file yourself.

### Web configurator

**<https://finalspy.github.io/super-statusline/>**

Pick a ready-made status line or build your own: choose and reorder segments,
themes, colors, bars and icons, and watch the preview. Then copy one command into
your terminal; it writes `~/.claude/statusline.conf` and keeps the previous one as
`statusline.conf.bak`. A share link carries the whole configuration.

The preview is a TypeScript copy of the script's rendering. CI compares both on
every change and does not publish the site if they differ.

### Configurator

![Animated screencast of the configurator: choosing a preset, the order, the options, progress bars, quota display, icons and layout, with a preview of each choice.](docs/media/configure.svg)

```sh
~/.claude/scripts/statusline-configure.sh
```

It asks, with a preview of each answer: a preset (minimal, standard, full or your
current selection), the order of the segments, the options of those you kept,
progress bars, quota display, icons and layout. Run it again at any time: Enter keeps the current value. It writes
nothing if you quit, and keeps a `.bak` of the previous file.

It expects `statusline-command.sh` in the same directory.

### Config file

The configurator writes `~/.claude/statusline.conf`, which you can also edit by
hand: one `NAME=value` per line.

```
STATUSLINE_SEGMENTS=path git / model context quota_5h cost
STATUSLINE_BARS=context quota_5h quota_7d
STATUSLINE_ICONS=emoji
```

| Setting | Default | Effect |
|---|---|---|
| `STATUSLINE_SEGMENTS` | `path git pr / model context quota_5h quota_7d cost cache` | segments to show, in order; `/` marks a line break; spaces or commas |
| `STATUSLINE_LAYOUT` | `auto` | `auto`: break at `/` only when one line does not fit the terminal; `one`: never; `two`: always |
| `STATUSLINE_SHOW_GIT_STATUS` | `1` | `*`, `↑n` and `↓n` after the branch |
| `STATUSLINE_SHOW_EFFORT` | `1` | reasoning effort after the model |
| `STATUSLINE_PATH_ABBREV` | `0` | abbreviate long paths |
| `STATUSLINE_PATH_MAX_LEN` | `40` | length above which the path is abbreviated |
| `STATUSLINE_BARS` | `context` | segments with a progress bar: `context`, `quota_5h`, `quota_7d`, `ram`, `cpu`, `disk`, `battery`, or `none` |
| `STATUSLINE_BAR_STYLE` | `blocks` | `blocks` (`████░░`) or `ascii` (`[####--]`) |
| `STATUSLINE_RESET` | `clock` | quota renewal as a `clock` time or the time `remaining` |
| `STATUSLINE_QUOTA_COLOR` | `usage` | quota color by `usage` or by [`pace`](#colors) |
| `STATUSLINE_ICONS` | `none` | `none`, `emoji` or `nerd` ([Nerd Font](#icons)) |
| `STATUSLINE_THEME` | `default` | `default`, `pastel`, `contrast` or `mono` ([themes](#themes-and-colors)) |
| `STATUSLINE_COLOR_<NAME>` | unset | color 0-255 for `PATH`, `GIT`, `MODEL`, `COST` or `SEPARATOR` |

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

### Icons

`STATUSLINE_ICONS=emoji` puts an emoji before each segment and works in most
terminals. `STATUSLINE_ICONS=nerd` looks sharper but needs a
[Nerd Font](https://www.nerdfonts.com) selected in your terminal; without it you
get boxes or blanks. The configurator shows these steps when you pick it.

Linux:

```sh
mkdir -p ~/.local/share/fonts/JetBrainsMonoNerd
curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz \
  | tar -xJ -C ~/.local/share/fonts/JetBrainsMonoNerd
fc-cache -f
```

macOS:

```sh
brew install --cask font-jetbrains-mono-nerd-font
```

Windows (also for WSL): download the font from nerdfonts.com and install it on
the Windows side.

Then select `JetBrainsMono Nerd Font` in your terminal settings (VS Code and
VSCodium: `terminal.integrated.fontFamily`) and restart it. The `MesloLGS NF`
font of Powerlevel10k works too.

### Themes and colors

`STATUSLINE_THEME` changes the whole palette:

| Theme | Look |
|---|---|
| `default` | dimmed terminal colors |
| `pastel` | softer 256-color palette |
| `contrast` | bright and bold, for low-contrast screens |
| `mono` | no hue: higher usage is bold, then reversed |

To change a single color, give its number in the
[256-color palette](https://en.wikipedia.org/wiki/ANSI_escape_code#8-bit):

```
STATUSLINE_THEME=pastel
STATUSLINE_COLOR_PATH=205
```

`PATH`, `GIT`, `MODEL`, `COST` and `SEPARATOR` can be set this way. Usage colors
come from the theme, so that they keep going from "fine" to "alert".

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
shellcheck statusline-command.sh statusline-configure.sh install.sh tests/run.sh scripts/release.sh
```

Every push to `main` that passes the tests is released automatically: the
version follows the [Conventional Commits](https://www.conventionalcommits.org/)
since the last tag. `bash scripts/release.sh --dry-run` shows what comes next.

The images are generated from the real scripts: run
`node scripts/generate-media.mjs` (needs Node.js) after changing what is displayed.

## Roadmap

- [ ] **Factory Droid**: test against a real session, map the data it sends, and
  drop the "experimental" label.
- [ ] **OpenCode**: prototype a TUI plugin that runs the status line in its
  footer. To check first: whether a plugin can read token usage and the context
  size (not documented), and whether colors and two lines render there. Without
  the context bar it is probably not worth maintaining.

Help is welcome on both: see [CONTRIBUTING.md](CONTRIBUTING.md#supporting-a-tool).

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
