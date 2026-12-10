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
segments="path git pr model context quota_5h quota_7d cost cache"
preset_minimal="path git / model context"
preset_standard="path git / model context quota_5h quota_7d cost"
preset_full="path git pr / model context quota_5h quota_7d cost cache"

# Every setting with its default, in the order they are written to the file.
export STATUSLINE_SEGMENTS="$preset_full"
export STATUSLINE_SHOW_GIT_STATUS=1
export STATUSLINE_SHOW_EFFORT=1
export STATUSLINE_PATH_ABBREV=0
export STATUSLINE_PATH_MAX_LEN=40
export STATUSLINE_LAYOUT=auto
keys="STATUSLINE_SEGMENTS STATUSLINE_SHOW_GIT_STATUS STATUSLINE_SHOW_EFFORT STATUSLINE_PATH_ABBREV STATUSLINE_PATH_MAX_LEN STATUSLINE_LAYOUT"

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
    exit 1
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

ask_layout() {
  local current="$STATUSLINE_LAYOUT" number=3 choice
  case "$current" in
    one) number=1 ;;
    two) number=2 ;;
  esac
  while true; do
    screen "Layout"
    for choice in "1 one line" "2 two lines" "3 auto: two lines only when the terminal is too narrow (recommended)"; do
      echo "  ${choice%% *}) ${choice#* }"
      case "${choice%% *}" in
        1) export STATUSLINE_LAYOUT=one ;;
        2) export STATUSLINE_LAYOUT=two ;;
        3) export STATUSLINE_LAYOUT=auto ;;
      esac
      preview
      echo
    done
    export "STATUSLINE_LAYOUT=${current}"
    prompt "[1/2/3, q to quit, Enter = ${number}]"
    case "${answer:-$number}" in
      1) export STATUSLINE_LAYOUT=one; return ;;
      2) export STATUSLINE_LAYOUT=two; return ;;
      3) export STATUSLINE_LAYOUT=auto; return ;;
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
ask_layout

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
    echo "${key}=${!key}"
  done
} > "$config"

cat <<EOF
Saved ${config}

The status line picks it up at its next refresh. In ~/.claude/settings.json the
command must run the script, without STATUSLINE_* variables in front of it
(they would take precedence over this file):

  "statusLine": { "type": "command", "command": "${statusline}" }
EOF
