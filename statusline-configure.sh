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

# Every setting with its default, in the order they are written to the file.
SETTINGS="
SHOW_MODEL=1
SHOW_EFFORT=0
SHOW_BRANCH=1
SHOW_GIT_STATUS=0
SHOW_PATH=1
PATH_ABBREV=0
PATH_MAX_LEN=40
SHOW_PR=0
SHOW_CONTEXT=1
SHOW_COST=1
SHOW_QUOTA_5H=1
SHOW_QUOTA_7D=1
SHOW_CACHE=0
LAYOUT=one
"

keys=""
for entry in $SETTINGS; do
  key="STATUSLINE_${entry%%=*}"
  keys="${keys} ${key}"
  export "${key}=${entry#*=}"
done

# Start from the current file, so that Enter keeps what is already configured.
if [ -f "$config" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    key="${line%%=*}"
    case " $keys " in
      *" $key "*) export "${key}=${line#*=}" ;;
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

ask_layout() {
  local current="$STATUSLINE_LAYOUT" number=1 choice
  case "$current" in
    two) number=2 ;;
    auto) number=3 ;;
  esac
  while true; do
    screen "Layout"
    for choice in "1 one line" "2 two lines" "3 auto: two lines only when the terminal is too narrow"; do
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

ask_toggle SHOW_MODEL "Model name"
if [ "$STATUSLINE_SHOW_MODEL" = "1" ]; then
  ask_toggle SHOW_EFFORT "Reasoning effort after the model"
fi
ask_toggle SHOW_BRANCH "Git branch"
if [ "$STATUSLINE_SHOW_BRANCH" = "1" ]; then
  ask_toggle SHOW_GIT_STATUS "Uncommitted changes (*) and commits ahead/behind (visible if this repository has any)"
fi
ask_toggle SHOW_PATH "Current path"
if [ "$STATUSLINE_SHOW_PATH" = "1" ]; then
  ask_toggle PATH_ABBREV "Abbreviate long paths"
  if [ "$STATUSLINE_PATH_ABBREV" = "1" ]; then
    ask_path_length
  fi
fi
ask_toggle SHOW_PR "Open pull request and review state"
ask_toggle SHOW_CONTEXT "Context window usage"
ask_toggle SHOW_COST "Session cost"
ask_toggle SHOW_QUOTA_5H "5-hour quota (Pro/Max)"
ask_toggle SHOW_QUOTA_7D "Weekly quota (Pro/Max)"
ask_toggle SHOW_CACHE "Prompt cache expiry"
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
