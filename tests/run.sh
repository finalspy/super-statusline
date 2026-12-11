#!/usr/bin/env bash
# Tests for the status line and its configurator. Requires bash, jq and git.
# Expected outputs are literal strings: "$" and "~" must not expand.
# shellcheck disable=SC2016,SC2088
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Isolate from the settings of whoever runs the tests.
unset NO_COLOR COLUMNS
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

check "default order" \
  'Opus 5 (high) | ████░░░░░░ 43% (200k) | 5h:18% @10:50 | 7d:41% @Sun 08:30 | $1.23 | cache @10:50' \
  "$(render "$full" STATUSLINE_SEGMENTS='model context quota_5h quota_7d cost cache')"

check "default layout without a terminal width is one line" \
  '~/plain | PR #8 pending | Opus 5 (high) | ████░░░░░░ 43% (200k) | 5h:18% @10:50 | 7d:41% @Sun 08:30 | $1.23 | cache @10:50' \
  "$(render "$full")"

check "custom order, commas and unknown names" \
  '$1.23 | ~/plain' \
  "$(render "$full" 'STATUSLINE_SEGMENTS=cost,bogus,*,path')"

check "the home directory is written ~" \
  '~' \
  "$(render '{"cwd":"'"$HOME"'"}' STATUSLINE_SEGMENTS=path)"
check "a directory that only starts like the home is left whole" \
  "${HOME}by/x" \
  "$(render '{"cwd":"'"$HOME"'by/x"}' STATUSLINE_SEGMENTS=path)"

check "effort can be hidden" \
  'Opus 5' \
  "$(render "$full" STATUSLINE_SEGMENTS=model STATUSLINE_SHOW_EFFORT=0)"

# Shape sent by Copilot CLI 1.0.124: used_percentage and context_window_size are null.
copilot='{"cwd":"'"$HOME"'/plain","model":{"id":"auto","display_name":"Copilot Fusion"},
  "cost":{"total_premium_requests":2},
  "context_window":{"context_window_size":null,"used_percentage":null,
                    "displayed_context_limit":200000,"current_context_used_percentage":15},
  "ai_used":{"total_nano_aiu":256188000,"formatted":"0.26"}}'

check "Copilot CLI payload" \
  '~/plain | Copilot Fusion | █░░░░░░░░░ 15% (200k) | 2 req, 0.26 AIU' \
  "$(render "$copilot")"

# Usage: color_of <percentage>; prints the SGR parameters of the 5-hour quota.
color_of() {
  printf '{"rate_limits":{"five_hour":{"used_percentage":%s}}}' "$1" |
    STATUSLINE_SEGMENTS=quota_5h bash "$root/statusline-command.sh" |
    sed $'s/^\033\\[\\([0-9;]*\\)m.*/\\1/'
}

check "color levels" \
  '32 32 33 33 38;5;208 38;5;208 31' \
  "$(for p in 0 49 50 74 75 89 90; do color_of "$p"; echo; done | paste -sd " " -)"

check "NO_COLOR removes every escape sequence" \
  "$(render "$full")" \
  "$(printf '%s' "$full" | NO_COLOR=1 bash "$root/statusline-command.sh")"

check "bars on the quotas, ASCII style" \
  '[####------] 43% (200k) | 5h [-----] 18% @10:50 | 7d [##---] 41% @Sun 08:30' \
  "$(render "$full" STATUSLINE_SEGMENTS='context quota_5h quota_7d' STATUSLINE_BARS='context,quota_5h,quota_7d' STATUSLINE_BAR_STYLE=ascii)"

check "no bar at all" \
  '43% (200k) | 5h:18% @10:50' \
  "$(render "$full" STATUSLINE_SEGMENTS='context quota_5h' STATUSLINE_BARS=none)"

# 24 columns wide: fits in 30 only if each block counts as one column.
check "bar glyphs count as one column, even in the C locale" \
  '~/plain | ████░░░░░░ 43%' \
  "$(render '{'"$base"',"context_window":{"used_percentage":43}}' STATUSLINE_SEGMENTS='path / context' COLUMNS=30 LC_ALL=C)"

check "emoji icons" \
  '📁 ~/plain | 🤖 Opus 5 | 💰 $1.00' \
  "$(render '{'"$base"',"cost":{"total_cost_usd":1}}' STATUSLINE_ICONS=emoji)"

check "Nerd Font icons" \
  $'\xef\x81\xbc ~/plain | \xef\x8b\x9b Opus 5' \
  "$(render '{'"$base"'}' STATUSLINE_ICONS=nerd)"

# "XX ~/plain | XX Opus 5" is 22 columns: too wide for 25 minus the 4 of padding.
check "emoji icons count as two columns" \
  $'📁 ~/plain\n🤖 Opus 5' \
  "$(render '{'"$base"'}' STATUSLINE_ICONS=emoji STATUSLINE_SEGMENTS='path / model' COLUMNS=25 LC_ALL=C)"

# Usage: quota_in <used percentage> <seconds before renewal>
quota_in() {
  printf '{"rate_limits":{"five_hour":{"used_percentage":%s,"resets_at":%s}}}' "$1" $(( $(date +%s) + $2 ))
}

check "remaining time, hours" \
  '5h:18% in 2h05' \
  "$(render "$(quota_in 18 7530)" STATUSLINE_SEGMENTS=quota_5h STATUSLINE_RESET=remaining)"

check "remaining time, days" \
  '5h:18% in 3d4h' \
  "$(render "$(quota_in 18 273630)" STATUSLINE_SEGMENTS=quota_5h STATUSLINE_RESET=remaining)"

# Usage: pace_color <used percentage> <seconds before renewal>
pace_color() {
  quota_in "$1" "$2" |
    STATUSLINE_SEGMENTS=quota_5h STATUSLINE_QUOTA_COLOR=pace bash "$root/statusline-command.sh" |
    sed $'s/^\033\\[\\([0-9;]*\\)m.*/\\1/'
}

check "pace: 80% used just before the renewal is fine" "32" "$(pace_color 80 600)"
check "pace: 80% used in the first hour is not" "31" "$(pace_color 80 14400)"
check "pace: nearly exhausted is always red" "31" "$(pace_color 97 60)"

# Usage: first_color [NAME=value...]; SGR parameters of the path segment.
first_color() {
  printf '{}' | env STATUSLINE_SEGMENTS=path "$@" bash "$root/statusline-command.sh" |
    sed $'s/^\033\\[\\([0-9;]*\\)m.*/\\1/'
}

check "default theme" "2;32" "$(first_color)"
check "pastel theme" "38;5;151" "$(first_color STATUSLINE_THEME=pastel)"
check "mono theme" "37" "$(first_color STATUSLINE_THEME=mono)"
check "unknown theme falls back to the default" "2;32" "$(first_color STATUSLINE_THEME=nope)"
check "color override" "38;5;205" "$(first_color STATUSLINE_THEME=pastel STATUSLINE_COLOR_PATH=205)"
check "invalid color override is ignored" "2;32" "$(first_color STATUSLINE_COLOR_PATH=999)"
check "a color override cannot inject a sequence" "2;32" "$(first_color 'STATUSLINE_COLOR_PATH=1m')"

# Fake machine: 75% memory used, load 3.00 on 4 cores, battery at 8%.
fake="$tmp/machine"
mkdir -p "$fake/proc" "$fake/power/BAT0" "$fake/nopower" "$fake/bin"
printf 'MemTotal: 1000 kB\nMemFree: 10 kB\nMemAvailable: 250 kB\n' > "$fake/proc/meminfo"
echo '3.00 2.00 1.00 1/100 42' > "$fake/proc/loadavg"
echo 8 > "$fake/power/BAT0/capacity"
echo Discharging > "$fake/power/BAT0/status"
# The data volume of macOS reports 91%, any other mount point 57%.
printf '#!/bin/sh\nused=57\ncase "$2" in */data) used=91 ;; esac\necho "Filesystem 1024-blocks Used Available Capacity Mounted on"\necho "/dev/x 100 $used 43 $used%% $2"\n' > "$fake/bin/df"
mkdir -p "$fake/data"
chmod +x "$fake/bin/df"
machine() {
  render '{}' STATUSLINE_SEGMENTS='ram cpu disk battery' STATUSLINE_PROC_DIR="$fake/proc" \
    STATUSLINE_POWER_DIR="$fake/power" STATUSLINE_CORES=4 STATUSLINE_DATA_VOLUME="$fake/absent" \
    PATH="$fake/bin:$PATH" "$@"
}

check "machine segments" 'ram 75% | cpu 75% | disk 57% | bat 8%' "$(machine)"
check "machine segments with bars" \
  'ram [###--] 75% | bat [-----] 8%' \
  "$(machine STATUSLINE_SEGMENTS='ram battery' STATUSLINE_BARS='ram battery' STATUSLINE_BAR_STYLE=ascii)"
check "the macOS data volume is measured when it exists" \
  'disk 91%' \
  "$(machine STATUSLINE_SEGMENTS=disk STATUSLINE_DATA_VOLUME="$fake/data")"
check "no battery, no segment" \
  'ram 75%' \
  "$(machine STATUSLINE_SEGMENTS='ram battery' STATUSLINE_POWER_DIR="$fake/nopower")"
# Usage: battery_color; SGR parameters of the battery segment.
battery_color() {
  printf '{}' | STATUSLINE_SEGMENTS=battery STATUSLINE_POWER_DIR="$fake/power" bash "$root/statusline-command.sh" |
    sed $'s/^\033\\[\\([0-9;]*\\)m.*/\\1/'
}
check "a nearly empty battery is red" "31" "$(battery_color)"
echo Charging > "$fake/power/BAT0/status"
check "a charging battery is green and marked" 'bat 8%+' "$(machine STATUSLINE_SEGMENTS=battery)"
check "a charging battery is green" "32" "$(battery_color)"
check "real machine data is readable" \
  "yes" \
  "$([[ "$(render '{}' STATUSLINE_SEGMENTS='ram cpu disk')" =~ ^ram\ [0-9]+%\ \|\ cpu\ [0-9]+%\ \|\ disk\ [0-9]+%$ ]] && echo yes || echo no)"

two='{'"$base"',"cost":{"total_cost_usd":1}}'

check "two-line layout" \
  $'~/plain\nOpus 5 | $1.00' \
  "$(render "$two" STATUSLINE_LAYOUT=two)"

check "auto layout, wide terminal" \
  '~/plain | Opus 5 | $1.00' \
  "$(render "$two" COLUMNS=80)"

check "auto layout, narrow terminal" \
  $'~/plain\nOpus 5 | $1.00' \
  "$(render "$two" COLUMNS=20)"

check "one-line layout ignores the width" \
  '~/plain | Opus 5 | $1.00' \
  "$(render "$two" STATUSLINE_LAYOUT=one COLUMNS=20)"

check "unexpected types keep the other segments" \
  '~/plain | Opus 5 | $1.00' \
  "$(render '{'"$base"',"context_window":"x","rate_limits":7,"pr":[],"cost":{"total_cost_usd":1}}')"

check "control characters are removed from the model name" \
  '~/plain | A[31mB' \
  "$(render '{"cwd":"'"$HOME"'/plain","model":{"display_name":"A\u001b[31m\nB"}}')"

printf 'STATUSLINE_SEGMENTS="path"\nSTATUSLINE_PATH_MAX_LEN=$(touch %s/executed)\n' "$tmp" > "$tmp/conf"
check "config file selects the segments, quotes accepted" \
  '~/plain' \
  "$(render '{'"$base"'}' "STATUSLINE_CONFIG=$tmp/conf")"
check "environment overrides the config file" \
  'Opus 5' \
  "$(render '{'"$base"'}' "STATUSLINE_CONFIG=$tmp/conf" STATUSLINE_SEGMENTS=model STATUSLINE_PATH_ABBREV=1)"
check "config file content is never executed" \
  "absent" \
  "$([ -e "$tmp/executed" ] && echo present || echo absent)"

printf 'STATUSLINE_NOW=x[$(touch %s/clock)]\n' "$tmp" > "$tmp/clock.conf"
check "a clock override that is not a number is ignored" \
  '5h:18% in 2h05' \
  "$(render "$(quota_in 18 7530)" STATUSLINE_SEGMENTS=quota_5h STATUSLINE_RESET=remaining "STATUSLINE_CONFIG=$tmp/clock.conf")"
check "the clock override is never executed" \
  "absent" \
  "$([ -e "$tmp/clock" ] && echo present || echo absent)"

repo="$tmp/repo"
git init -q "$repo"
git -C "$repo" symbolic-ref HEAD refs/heads/work
touch "$repo/new-file"
check "git status marks uncommitted files" \
  "$repo | work *" \
  "$(render '{"cwd":"'"$repo"'"}')"

# Empty answers accept every default and confirm the save.
printf '\n%.0s' {1..20} | STATUSLINE_CONFIG="$tmp/wizard.conf" bash "$root/statusline-configure.sh" > /dev/null
check "configurator writes the defaults" \
  "STATUSLINE_LAYOUT=auto" \
  "$(grep '^STATUSLINE_LAYOUT=' "$tmp/wizard.conf" 2>/dev/null)"

# Preset 1, then a custom order with a typo first, then defaults.
printf '1\nmodle\ncost / path\n\n\n\n\n\n\n' | STATUSLINE_CONFIG="$tmp/custom.conf" bash "$root/statusline-configure.sh" > /dev/null
check "configurator saves a custom order" \
  "STATUSLINE_SEGMENTS=cost / path" \
  "$(grep '^STATUSLINE_SEGMENTS=' "$tmp/custom.conf" 2>/dev/null)"

# Full preset, keep order, 3 toggles, bars on quotas, ASCII, time left, pace,
# Nerd Font then back, emoji, pastel theme, layout, save.
printf '3\n\n\n\n\n2\n2\n2\n2\n3\nb\n2\n2\n\n\n' | STATUSLINE_CONFIG="$tmp/display.conf" bash "$root/statusline-configure.sh" > "$tmp/display.out"
check "configurator saves the display choices" \
  'STATUSLINE_BARS=context quota_5h quota_7d STATUSLINE_BAR_STYLE=ascii STATUSLINE_RESET=remaining STATUSLINE_QUOTA_COLOR=pace STATUSLINE_ICONS=emoji' \
  "$(grep -E '^STATUSLINE_(BARS|BAR_STYLE|RESET|QUOTA_COLOR|ICONS)=' "$tmp/display.conf" 2>/dev/null | paste -sd ' ' -)"
check "configurator saves the theme" \
  "STATUSLINE_THEME=pastel" \
  "$(grep '^STATUSLINE_THEME=' "$tmp/display.conf")"
echo 'STATUSLINE_COLOR_PATH=205' >> "$tmp/display.conf"
printf '\n%.0s' {1..20} | STATUSLINE_CONFIG="$tmp/display.conf" bash "$root/statusline-configure.sh" > /dev/null
check "configurator keeps hand-written color overrides" \
  "STATUSLINE_COLOR_PATH=205" \
  "$(grep '^STATUSLINE_COLOR_' "$tmp/display.conf")"
check "choosing Nerd Font shows how to install it" \
  "present" \
  "$(grep -q 'font-jetbrains-mono-nerd-font' "$tmp/display.out" && echo present || echo absent)"

printf 'STATUSLINE_SEGMENTS=context ram battery\nSTATUSLINE_BARS=context ram battery\n' > "$tmp/bars.conf"
printf '\n%.0s' {1..20} | STATUSLINE_CONFIG="$tmp/bars.conf" bash "$root/statusline-configure.sh" > /dev/null
check "configurator keeps a custom set of bars" \
  "STATUSLINE_BARS=context ram battery" \
  "$(grep '^STATUSLINE_BARS=' "$tmp/bars.conf")"

echo q | STATUSLINE_CONFIG="$tmp/aborted.conf" bash "$root/statusline-configure.sh" > /dev/null
check "configurator writes nothing when quit" \
  "absent" \
  "$([ -e "$tmp/aborted.conf" ] && echo present || echo absent)"

# Usage: install [options...]; installs from this checkout into a fresh HOME.
install_home="$tmp/install"
install() {
  HOME="$install_home" STATUSLINE_BASE_URL="file://$root" bash "$root/install.sh" --no-configure "$@"
}
settings="$install_home/.claude/settings.json"
mkdir -p "$install_home/.claude"
echo '{"theme":"dark"}' > "$settings"

install --claude > /dev/null
check "installer declares the status line and keeps other settings" \
  '{"theme":"dark","statusLine":{"type":"command","command":"~/.claude/scripts/statusline-command.sh"}}' \
  "$(jq -c . "$settings")"
check "installer makes the script executable" \
  "yes" \
  "$([ -x "$install_home/.claude/scripts/statusline-command.sh" ] && echo yes || echo no)"

echo '{"statusLine":{"type":"command","command":"mine"}}' > "$settings"
install --claude > /dev/null
check "installer keeps an existing status line" "mine" "$(jq -r .statusLine.command "$settings")"
install --claude --force > /dev/null
check "installer replaces it with --force" \
  '~/.claude/scripts/statusline-command.sh' \
  "$(jq -r .statusLine.command "$settings")"

mkdir -p "$install_home/.copilot"
printf '// comment\n{}\n' > "$install_home/.copilot/settings.json"
install --copilot > /dev/null
check "installer leaves a settings file it cannot parse" \
  $'// comment\n{}' \
  "$(cat "$install_home/.copilot/settings.json")"

install --droid > /dev/null
check "installer declares Droid with the full path, two rows" \
  "{\"command\":\"$install_home/.claude/scripts/statusline-command.sh\",\"maxRows\":2}" \
  "$(jq -c .statusLine "$install_home/.factory/settings.json")"

# Guided install: a wrong answer is asked again, then only Droid is chosen.
rm -rf "$install_home"
printf '9\n3\n' > "$tmp/answers"
STATUSLINE_TTY="$tmp/answers" install > "$tmp/guided.out"
check "guided install sets up only the chosen tool" \
  "droid" \
  "$([ -f "$install_home/.factory/settings.json" ] && [ ! -f "$install_home/.claude/settings.json" ] && [ ! -f "$install_home/.copilot/settings.json" ] && echo droid || echo other)"
check "guided install lists the tools and rejects a wrong answer" \
  "yes" \
  "$(grep -q 'GitHub Copilot CLI' "$tmp/guided.out" && grep -q 'Please answer' "$tmp/guided.out" && echo yes || echo no)"

# Usage: run_declared <directory>; installs there, then runs the declared command.
run_declared() {
  rm -rf "$install_home"
  STATUSLINE_DIR="$1" install --claude > /dev/null
  printf '{"model":{"display_name":"Opus 5"}}' |
    HOME="$install_home" STATUSLINE_SEGMENTS=model sh -c "$(jq -r .statusLine.command "$settings")" |
    sed $'s/\033\\[[0-9;]*m//g'
}
check "the declared command works from a directory with a space" \
  "Opus 5" "$(run_declared "$install_home/My Tools")"
check "the declared command works from a directory with a quote, outside HOME" \
  "Opus 5" "$(run_declared "$tmp/it's here")"

rm -rf "$install_home"
mkdir -p "$install_home/.claude"
echo '{"statusLine":{"type":"command","command":"~/My Tools/statusline-command.sh"}}' > "$settings"
STATUSLINE_DIR="$install_home/My Tools" install --claude > /dev/null
check "installer repairs the unquoted command of an earlier version" \
  "~/'My Tools/statusline-command.sh'" \
  "$(jq -r .statusLine.command "$settings")"

rm -rf "$install_home"
printf 'y\nq\n' > "$tmp/answers"
status=0
HOME="$install_home" STATUSLINE_BASE_URL="file://$root" STATUSLINE_TTY="$tmp/answers" \
  bash "$root/install.sh" --claude > "$tmp/quit.out" || status=$?
check "quitting the configurator still completes the installation" \
  "0 yes" \
  "$status $(grep -q '^Done\.' "$tmp/quit.out" && echo yes || echo no)"

# A directory where the configuration file should be makes the write fail.
rm -rf "$install_home"
mkdir -p "$install_home/blocked"
printf 'y\n' > "$tmp/answers"
printf '\n%.0s' {1..20} >> "$tmp/answers"
status=0
HOME="$install_home" STATUSLINE_BASE_URL="file://$root" STATUSLINE_TTY="$tmp/answers" \
  STATUSLINE_CONFIG="$install_home/blocked" \
  bash "$root/install.sh" --claude > "$tmp/broken.out" 2>&1 || status=$?
check "a failing configurator fails the installation" \
  "yes no" \
  "$([ "$status" -ne 0 ] && echo yes || echo no) $(grep -q '^Done\.' "$tmp/broken.out" && echo yes || echo no)"

if [ "$failures" -gt 0 ]; then
  printf '\n%s test(s) failed\n' "$failures"
  exit 1
fi
printf '\nAll tests passed\n'
