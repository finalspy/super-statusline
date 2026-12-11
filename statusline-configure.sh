#!/usr/bin/env bash
# Interactive configurator for statusline-command.sh: asks one question at a
# time with a live preview of each choice, then writes the config file.
set -eu

script_dir=$(cd "$(dirname "$0")" && pwd)
statusline="${script_dir}/statusline-command.sh"
config="${STATUSLINE_CONFIG:-$HOME/.claude/statusline.conf}"

if [ ! -f "$statusline" ]; then
  echo "statusline-command.sh not found in ${script_dir}" >&2
  exit 1
fi

# Known segments and ready-made selections ("/" starts a new line).
segments="path git pr model context quota_5h quota_7d cost cache ram cpu disk battery"
preset_minimal="path git / model context"
preset_standard="path git / model context quota_5h quota_7d cost"
preset_full="path git pr / model context quota_5h quota_7d cost cache"

# Every setting with its default, in the order they are written to the file.
export STATUSLINE_SEGMENTS="$preset_full"
export STATUSLINE_SHOW_GIT_STATUS=1
export STATUSLINE_SHOW_EFFORT=1
export STATUSLINE_PATH_ABBREV=0
export STATUSLINE_PATH_MAX_LEN=40
export STATUSLINE_BARS=context
export STATUSLINE_BAR_STYLE=blocks
export STATUSLINE_RESET=clock
export STATUSLINE_QUOTA_COLOR=usage
export STATUSLINE_ICONS=none
export STATUSLINE_THEME=default
# Optional overrides: written to the file only when set.
export STATUSLINE_COLOR_PATH="" STATUSLINE_COLOR_GIT="" STATUSLINE_COLOR_MODEL=""
export STATUSLINE_COLOR_COST="" STATUSLINE_COLOR_SEPARATOR=""
export STATUSLINE_LAYOUT=auto
keys="STATUSLINE_SEGMENTS STATUSLINE_SHOW_GIT_STATUS STATUSLINE_SHOW_EFFORT STATUSLINE_PATH_ABBREV STATUSLINE_PATH_MAX_LEN STATUSLINE_BARS STATUSLINE_BAR_STYLE STATUSLINE_RESET STATUSLINE_QUOTA_COLOR STATUSLINE_ICONS STATUSLINE_THEME STATUSLINE_COLOR_PATH STATUSLINE_COLOR_GIT STATUSLINE_COLOR_MODEL STATUSLINE_COLOR_COST STATUSLINE_COLOR_SEPARATOR STATUSLINE_LAYOUT"

# Start from the current file, so that Enter keeps what is already configured.
if [ -f "$config" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    key="${line%%=*}"
    value="${line#*=}"
    case "$value" in \"*\") value="${value#\"}"; value="${value%\"}" ;; esac
    case " $keys " in
      *" $key "*) export "${key}=${value}" ;;
    esac
  done < "$config"
fi

# Sample session fed to the status line for the previews.
now=$(date +%s)
cwd=${PWD//\\/\\\\}
cwd=${cwd//\"/\\\"}
sample=$(cat <<EOF
{
  "workspace": {"current_dir": "${cwd}"},
  "model": {"display_name": "Opus 5"},
  "effort": {"level": "high"},
  "context_window": {"used_percentage": 43, "context_window_size": 200000},
  "cost": {"total_cost_usd": 1.23},
  "rate_limits": {
    "five_hour": {"used_percentage": 18, "resets_at": $(( now + 7200 ))},
    "seven_day": {"used_percentage": 83, "resets_at": $(( now + 259200 ))}
  },
  "prompt_cache": {"warm": true, "expires_at": $(( now + 3600 ))},
  "pr": {"number": 8, "review_state": "pending"}
}
EOF
)

columns=$(tput cols 2>/dev/null || echo 80)

preview() {
  printf '%s' "$sample" | STATUSLINE_CONFIG=/dev/null COLUMNS="$columns" bash "$statusline" | sed 's/^/    /'
  printf '\n'
}

screen() {
  if [ -t 1 ]; then
    printf '\033[H\033[2J'
  fi
  printf 'Status line configuration - %s\n\n' "$1"
}

# Reads one answer into $answer; quits without writing on "q" or end of input.
prompt() {
  printf '%s ' "$1"
  if ! IFS= read -r answer || [ "$answer" = "q" ]; then
    printf '\nAborted, nothing written.\n'
    # 3 tells the installer that this was a choice, not a failure.
    exit 3
  fi
}

# Usage: ask_toggle <SETTING> <title>
ask_toggle() {
  local key="STATUSLINE_$1" title="$2" current default
  current="${!key}"
  default="n"
  [ "$current" = "1" ] && default="y"
  while true; do
    screen "$title"
    echo "  y) with"
    export "${key}=1"
    preview
    echo
    echo "  n) without"
    export "${key}=0"
    preview
    echo
    export "${key}=${current}"
    prompt "[y/n, q to quit, Enter = ${default}]"
    case "${answer:-$default}" in
      y|Y) export "${key}=1"; return ;;
      n|N) export "${key}=0"; return ;;
    esac
  done
}

ask_path_length() {
  while true; do
    screen "Abbreviate the path above how many characters?"
    preview
    echo
    prompt "[number, q to quit, Enter = ${STATUSLINE_PATH_MAX_LEN}]"
    case "$answer" in
      "") return ;;
      *[!0-9]*) ;;
      *) export "STATUSLINE_PATH_MAX_LEN=${answer}"; return ;;
    esac
  done
}

ask_preset() {
  local current="$STATUSLINE_SEGMENTS"
  while true; do
    screen "Which segments?"
    echo "  1) minimal"
    export STATUSLINE_SEGMENTS="$preset_minimal"
    preview
    echo
    echo "  2) standard"
    export STATUSLINE_SEGMENTS="$preset_standard"
    preview
    echo
    echo "  3) full"
    export STATUSLINE_SEGMENTS="$preset_full"
    preview
    echo
    echo "  k) keep the current selection"
    export STATUSLINE_SEGMENTS="$current"
    preview
    echo
    prompt "[1/2/3/k, q to quit, Enter = k]"
    case "${answer:-k}" in
      1) export STATUSLINE_SEGMENTS="$preset_minimal"; return ;;
      2) export STATUSLINE_SEGMENTS="$preset_standard"; return ;;
      3) export STATUSLINE_SEGMENTS="$preset_full"; return ;;
      k|K) return ;;
    esac
  done
}

ask_order() {
  local name names valid error=""
  while true; do
    screen "Order"
    preview
    echo
    echo "  Current:   ${STATUSLINE_SEGMENTS}"
    echo "  Available: ${segments}"
    echo
    echo "  Type the segments you want, in order. \"/\" starts a new line."
    [ -n "$error" ] && echo "  ${error}"
    prompt "[new list, q to quit, Enter = keep]"
    [ -n "$answer" ] || return 0
    read -r -a names <<< "${answer//,/ }"
    valid=""
    error=""
    for name in ${names[@]+"${names[@]}"}; do
      case " $segments / " in
        *" $name "*) valid="${valid:+${valid} }${name}" ;;
        *) error="Unknown segment: ${name}" ;;
      esac
    done
    if [ -z "$error" ] && [ -n "$valid" ]; then
      export STATUSLINE_SEGMENTS="$valid"
    fi
  done
}

# Usage: shown <segment>
shown() {
  [[ " ${STATUSLINE_SEGMENTS//,/ } " == *" $1 "* ]]
}

# Usage: ask_choice <SETTING> <title> <value> <label> [<value> <label>]...
# Shows every value with its preview; Enter keeps the current one.
ask_choice() {
  local key="STATUSLINE_$1" title="$2" current default=1 i
  local values=() labels=()
  shift 2
  while [ "$#" -ge 2 ]; do
    values+=("$1")
    labels+=("$2")
    shift 2
  done
  current="${!key}"
  for i in "${!values[@]}"; do
    [ "${values[$i]}" = "$current" ] && default=$(( i + 1 ))
  done
  while true; do
    screen "$title"
    for i in "${!values[@]}"; do
      echo "  $(( i + 1 ))) ${labels[$i]}"
      export "${key}=${values[$i]}"
      preview
      echo
    done
    export "${key}=${current}"
    prompt "[1-${#values[@]}, q to quit, Enter = ${default}]"
    answer="${answer:-$default}"
    case "$answer" in *[!0-9]*) continue ;; esac
    if [ "$answer" -ge 1 ] && [ "$answer" -le "${#values[@]}" ]; then
      export "${key}=${values[$(( answer - 1 ))]}"
      return
    fi
  done
}

nerd_font_help() {
  cat <<'EOF'
  Nerd Font icons need a patched font, selected in your terminal.

  1. Install one, for example JetBrainsMono Nerd Font:

     Linux:
       mkdir -p ~/.local/share/fonts/JetBrainsMonoNerd
       curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz \
         | tar -xJ -C ~/.local/share/fonts/JetBrainsMonoNerd
       fc-cache -f

     macOS:
       brew install --cask font-jetbrains-mono-nerd-font

     Windows (also for WSL): download it from https://www.nerdfonts.com and
     install it on the Windows side.

  2. Select "JetBrainsMono Nerd Font" in your terminal's settings
     (VS Code / VSCodium: terminal.integrated.fontFamily).

  3. Restart the terminal.

  Already using Powerlevel10k with "MesloLGS NF"? You have what it takes.
EOF
}

# Icons, with the installation steps when Nerd Font is chosen.
ask_icons() {
  local previous
  while true; do
    previous="$STATUSLINE_ICONS"
    ask_choice ICONS "Icons" \
      none "none" \
      emoji "emoji (works everywhere)" \
      nerd "Nerd Font (needs a patched font; boxes or blanks below mean it is missing)"
    [ "$STATUSLINE_ICONS" = "nerd" ] || return 0
    screen "Nerd Font"
    nerd_font_help
    echo
    preview
    echo
    echo "  k) keep Nerd Font icons (they display, or I will install the font)"
    echo "  b) back to the icon choice"
    prompt "[k/b, q to quit, Enter = k]"
    case "${answer:-k}" in
      b|B) export STATUSLINE_ICONS="$previous" ;;
      *) return 0 ;;
    esac
  done
}

ask_preset
ask_order
if shown git; then
  ask_toggle SHOW_GIT_STATUS "Uncommitted changes (*) and commits ahead/behind (visible if this repository has any)"
fi
if shown model; then
  ask_toggle SHOW_EFFORT "Reasoning effort after the model"
fi
if shown path; then
  ask_toggle PATH_ABBREV "Abbreviate long paths"
  if [ "$STATUSLINE_PATH_ABBREV" = "1" ]; then
    ask_path_length
  fi
fi
if shown context || shown quota_5h || shown quota_7d; then
  bar_choices=(
    context "on the context only"
    "context quota_5h quota_7d" "on the context and the quotas"
    none "no bar, percentages only"
  )
  # A set written by hand or by the web configurator stays selectable, so that
  # Enter keeps it.
  STATUSLINE_BARS="${STATUSLINE_BARS//,/ }"
  case "$STATUSLINE_BARS" in
    ""|context|"context quota_5h quota_7d"|none) ;;
    *) bar_choices+=("$STATUSLINE_BARS" "keep the current bars: ${STATUSLINE_BARS}") ;;
  esac
  ask_choice BARS "Progress bars" "${bar_choices[@]}"
  if [ "$STATUSLINE_BARS" != "none" ]; then
    ask_choice BAR_STYLE "Bar style" blocks "blocks" ascii "ASCII"
  fi
fi
if shown quota_5h || shown quota_7d; then
  ask_choice RESET "Quota renewal" clock "time of the renewal" remaining "time left"
  ask_choice QUOTA_COLOR "Quota colors" \
    usage "by usage: green below 50%, yellow, orange from 75%, red from 90%" \
    pace "by pace: red when you spend faster than the window elapses"
fi
ask_icons
ask_choice THEME "Color theme" \
  default "default" \
  pastel "pastel" \
  contrast "high contrast" \
  mono "monochrome"
ask_choice LAYOUT "Layout" \
  one "one line" \
  two "two lines" \
  auto "auto: two lines only when the terminal is too narrow (recommended)"

screen "Result"
preview
echo
prompt "Save to ${config}? [Y/n]"
case "${answer:-y}" in
  y|Y) ;;
  *) echo "Nothing written."; exit 0 ;;
esac

mkdir -p "$(dirname "$config")"
if [ -f "$config" ]; then
  cp "$config" "${config}.bak"
  echo "Previous file kept as ${config}.bak"
fi
{
  echo "# Written by statusline-configure.sh"
  for key in $keys; do
    # "&&" must not end the script under set -e when the last value is empty.
    [ -n "${!key}" ] && echo "${key}=${!key}"
  done
} > "$config" || {
  # Explicit: bash 3.2 does not stop on a failed redirection, even under set -e.
  echo "Could not write ${config}" >&2
  exit 1
}

cat <<EOF
Saved ${config}

The status line picks it up at its next refresh.

Not showing? Declare it with the installer, or check that your tool's statusLine
command is ${statusline}, without STATUSLINE_*
variables in front of it (they would take precedence over this file).
EOF
