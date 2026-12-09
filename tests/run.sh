#!/usr/bin/env bash
# Tests for the status line and its configurator. Requires bash, jq and git.
# Expected outputs are literal strings: "$" and "~" must not expand.
# shellcheck disable=SC2016,SC2088
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Isolate from the settings of whoever runs the tests.
for var in $(compgen -v STATUSLINE_); do
  unset "$var"
done
export HOME="$tmp/home"
export TZ=UTC
mkdir -p "$HOME/plain"

failures=0

# Usage: render <json> [NAME=value...]; prints the status line without colors.
render() {
  local json="$1"
  shift
  printf '%s' "$json" | env "$@" bash "$root/statusline-command.sh" | sed $'s/\033\\[[0-9;]*m//g'
}

# Usage: check <name> <expected> <actual>
check() {
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s\n     expected: %q\n     actual:   %q\n' "$1" "$2" "$3"
    failures=$(( failures + 1 ))
  fi
}

base='"workspace":{"current_dir":"'"$HOME"'/plain"},"model":{"display_name":"Opus 5"}'
full='{'"$base"',"effort":{"level":"high"},
  "context_window":{"used_percentage":42.7,"context_window_size":200000},
  "cost":{"total_cost_usd":1.2345},
  "rate_limits":{"five_hour":{"used_percentage":18,"resets_at":1893495000},
                 "seven_day":{"used_percentage":41,"resets_at":1893918600}},
  "prompt_cache":{"warm":true,"expires_at":1893495000},
  "pr":{"number":8,"review_state":"pending"}}'

check "default segments" \
  'Opus 5 | ~/plain | [####------] 43% (200k) | $1.23 | 5h:18% @10:50 | 7d:41% @Sun 08:30' \
  "$(render "$full")"

check "optional segments" \
  'Opus 5 (high) | ~/plain | PR #8 pending | [####------] 43% (200k) | $1.23 | 5h:18% @10:50 | 7d:41% @Sun 08:30 | cache @10:50' \
  "$(render "$full" STATUSLINE_SHOW_EFFORT=1 STATUSLINE_SHOW_PR=1 STATUSLINE_SHOW_CACHE=1)"

check "two-line layout" \
  $'Opus 5 | ~/plain\n$1.00' \
  "$(render '{'"$base"',"cost":{"total_cost_usd":1}}' STATUSLINE_LAYOUT=two)"

check "auto layout, wide terminal" \
  'Opus 5 | ~/plain | $1.00' \
  "$(render '{'"$base"',"cost":{"total_cost_usd":1}}' STATUSLINE_LAYOUT=auto COLUMNS=80)"

check "auto layout, narrow terminal" \
  $'Opus 5 | ~/plain\n$1.00' \
  "$(render '{'"$base"',"cost":{"total_cost_usd":1}}' STATUSLINE_LAYOUT=auto COLUMNS=20)"

check "unexpected types keep the other segments" \
  'Opus 5 | ~/plain | $1.00' \
  "$(render '{'"$base"',"context_window":"x","rate_limits":7,"pr":[],"cost":{"total_cost_usd":1}}')"

check "control characters are removed from the model name" \
  'A[31mB | ~/plain' \
  "$(render '{"cwd":"'"$HOME"'/plain","model":{"display_name":"A\u001b[31m\nB"}}')"

printf 'STATUSLINE_SHOW_MODEL=0\nSTATUSLINE_SHOW_PATH=1\nSTATUSLINE_PATH_MAX_LEN=$(touch %s/executed)\n' "$tmp" > "$tmp/conf"
check "config file hides a segment" \
  '~/plain' \
  "$(render '{'"$base"'}' "STATUSLINE_CONFIG=$tmp/conf")"
check "environment overrides the config file" \
  'Opus 5 | ~/plain' \
  "$(render '{'"$base"'}' "STATUSLINE_CONFIG=$tmp/conf" STATUSLINE_SHOW_MODEL=1 STATUSLINE_PATH_ABBREV=1)"
check "config file content is never executed" \
  "absent" \
  "$([ -e "$tmp/executed" ] && echo present || echo absent)"

repo="$tmp/repo"
git init -q "$repo"
git -C "$repo" symbolic-ref HEAD refs/heads/work
touch "$repo/new-file"
check "git status marks uncommitted files" \
  "work * | $repo" \
  "$(render '{"cwd":"'"$repo"'"}' STATUSLINE_SHOW_GIT_STATUS=1)"

# 20 empty answers accept every default and confirm the save.
printf '\n%.0s' {1..20} | STATUSLINE_CONFIG="$tmp/wizard.conf" bash "$root/statusline-configure.sh" > /dev/null
check "configurator writes the defaults" \
  "STATUSLINE_LAYOUT=one" \
  "$(grep '^STATUSLINE_LAYOUT=' "$tmp/wizard.conf" 2>/dev/null)"

echo q | STATUSLINE_CONFIG="$tmp/aborted.conf" bash "$root/statusline-configure.sh" > /dev/null
check "configurator writes nothing when quit" \
  "absent" \
  "$([ -e "$tmp/aborted.conf" ] && echo present || echo absent)"

if [ "$failures" -gt 0 ]; then
  printf '\n%s test(s) failed\n' "$failures"
  exit 1
fi
printf '\nAll tests passed\n'
