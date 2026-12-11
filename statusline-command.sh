#!/usr/bin/env bash
input=$(cat)

# Settings come from the environment first, then from the config file, then from
# the defaults. The file is parsed, never sourced: only STATUSLINE_<NAME>=<value>
# lines are read and nothing in it is executed.
load_config() {
  local file="${STATUSLINE_CONFIG:-$HOME/.claude/statusline.conf}" line key value
  [ -f "$file" ] && [ -r "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in STATUSLINE_*=*) ;; *) continue ;; esac
    key="${line%%=*}"
    value="${line#*=}"
    case "$key" in *[!A-Z0-9_]*) continue ;; esac
    # Surrounding double quotes are accepted and removed.
    case "$value" in \"*\") value="${value#\"}"; value="${value%\"}" ;; esac
    [ -n "${!key+set}" ] || printf -v "$key" '%s' "$value"
  done < "$file"
}
load_config

# Segments to display, in order; "/" starts a new line (see STATUSLINE_LAYOUT).
# Commas work as well as spaces. read -a splits without expanding globs.
segment_list="${STATUSLINE_SEGMENTS:-path git pr / model context quota_5h quota_7d cost cache}"
segment_list="${segment_list//,/ }"
read -r -a wanted <<< "$segment_list"

# Single jq call: extract every field needed in one pass to avoid spawning
# one jq process per field on every debounced status-line refresh.
#
# Séparateur = US (0x1f) et NON une tabulation : la tabulation fait partie des
# caractères d'espacement d'IFS, donc `read` fusionne les délimiteurs consécutifs
# et DÉCALE les champs dès qu'un champ intermédiaire est vide. Avec @tsv, un
# used_percentage à null (début de session, post-/compact) faisait lire le coût
# à la place du pourcentage de contexte. 0x1f n'est pas un caractère d'espacement :
# les champs vides sont préservés.
IFS=$'\x1f' read -r cwd model ctx_pct cost rate5h reset5h rate7d reset7d ctx_size effort cache_warm cache_expires pr_number pr_state pr_kind premium_requests ai_units <<< "$(printf '%s' "$input" | jq -r '
  # A missing or unexpectedly typed field becomes "" instead of failing the whole
  # program, which would blank every segment. Newlines and the separator are
  # removed from strings so they cannot shift the fields read by bash.
  def get(f): try f catch null;
  def str: if type == "string" then gsub("[\n\u001f]"; "") else "" end;
  def num: if type == "number" then tostring else "" end;
  def int: if type == "number" then floor | tostring else "" end;
  # Claude Code and Copilot CLI share most field names. Where Copilot differs, its
  # field is tried first and Claude Code, which does not send it, falls through.
  [
    (get(.workspace.current_dir) // get(.cwd) | str),
    (get(.model.display_name) | str),
    (get(.context_window.current_context_used_percentage) // get(.context_window.used_percentage) | num),
    (get(.cost.total_cost_usd) | num),
    (get(.rate_limits.five_hour.used_percentage) | num),
    (get(.rate_limits.five_hour.resets_at) | int),
    (get(.rate_limits.seven_day.used_percentage) | num),
    (get(.rate_limits.seven_day.resets_at) | int),
    (get(.context_window.displayed_context_limit) // get(.context_window.context_window_size) | int),
    (get(.effort.level) | str),
    (get(.prompt_cache.warm) | if type == "boolean" then tostring else "" end),
    (get(.prompt_cache.expires_at) | int),
    (get(.pr.number) | int),
    (get(.pr.review_state) | str),
    (get(.pr.kind) | str),
    (get(.cost.total_premium_requests) | num),
    (get(.ai_used.formatted) | str)
  ] | join("\u001f")
')"

# Display fields come from untrusted data (directory name, model name, branch):
# strip control characters so they cannot inject terminal escape sequences.
model=${model//[[:cntrl:]]/}
effort=${effort//[[:cntrl:]]/}

# Path: shorten home to ~
if [ -n "$cwd" ]; then
  home="$HOME"
  # Tilde held in a variable so that no bash version expands it.
  tilde="~"
  # Only the home directory itself and what is under it, not /home/bobby for a
  # home of /home/bob.
  case "$cwd" in
    "$home") short_path="$tilde" ;;
    "$home"/*) short_path="${tilde}${cwd#"$home"}" ;;
    *) short_path="$cwd" ;;
  esac
else
  short_path="$(pwd)"
  cwd="$short_path"
fi
# cwd itself stays untouched for git -C; only the displayed copy is sanitized.
short_path=${short_path//[[:cntrl:]]/}

# Optional path abbreviation, off by default (STATUSLINE_PATH_ABBREV=1 enables it).
# When the displayed path is longer than STATUSLINE_PATH_MAX_LEN, every directory
# but the last is cut to its shortest prefix that no sibling directory shares:
# ~/Documents/workspaces/Perso/yann -> ~/Doc/w/Pe/y
abbreviate_path() {
  local path="$1" parent rest part out="" i n prefix sib min taken
  case "$path" in
    "~"/*) parent="$HOME"; rest="${path#\~/}"; out="~" ;;
    /*)    parent=""; rest="${path#/}" ;;
    *)     printf '%s' "$path"; return ;;
  esac
  local parts
  IFS='/' read -r -a parts <<< "$rest"
  local last=$(( ${#parts[@]} - 1 ))
  for (( i = 0; i <= last; i++ )); do
    part="${parts[$i]}"
    if [ "$i" -lt "$last" ] && [ -d "$parent/$part" ] && [ -n "$part" ]; then
      min=1
      case "$part" in .*) min=2 ;; esac
      n="$min"
      while [ "$n" -lt "${#part}" ]; do
        prefix="${part:0:$n}"
        taken=0
        for sib in "$parent"/*/ "$parent"/.[!.]*/; do
          [ -d "$sib" ] || continue
          sib="${sib%/}"; sib="${sib##*/}"
          [ "$sib" = "$part" ] && continue
          case "$sib" in "$prefix"*) taken=1; break ;; esac
        done
        [ "$taken" -eq 0 ] && break
        n=$(( n + 1 ))
      done
      out="$out/${part:0:$n}"
    else
      out="$out/$part"
    fi
    parent="$parent/$part"
  done
  printf '%s' "$out"
}

if [ "${STATUSLINE_PATH_ABBREV:-0}" = "1" ]; then
  path_max="${STATUSLINE_PATH_MAX_LEN:-40}"
  case "$path_max" in ""|*[!0-9]*) path_max=40 ;; esac
  if [ "${#short_path}" -gt "$path_max" ]; then
    short_path=$(abbreviate_path "$short_path")
  fi
fi

# Git branch (empty if not a repo). --no-optional-locks avoids lock contention.
branch=""
if [[ " $segment_list " == *" git "* ]] && git -C "$cwd" --no-optional-locks rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$cwd" --no-optional-locks branch --show-current 2>/dev/null)
  if [ -z "$branch" ]; then
    branch=$(git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  fi
  branch=${branch//[[:cntrl:]]/}
fi

# Working tree state (STATUSLINE_SHOW_GIT_STATUS=0 hides it): "*" for uncommitted or untracked files,
# then the number of commits ahead of and behind the upstream branch.
git_state=""
if [ -n "$branch" ] && [ "${STATUSLINE_SHOW_GIT_STATUS:-1}" = "1" ]; then
  dirty=""
  ahead=0
  behind=0
  # Header lines come first, so reading stops at the first changed file.
  while IFS= read -r line; do
    case "$line" in
      "# branch.ab "*)
        read -r _ _ ahead behind <<< "$line"
        ahead="${ahead#+}"
        behind="${behind#-}"
        ;;
      "#"*) ;;
      *) dirty="*"; break ;;
    esac
  done < <(git -C "$cwd" --no-optional-locks status --porcelain=v2 --branch 2>/dev/null)
  git_state="$dirty"
  [ "$ahead" != "0" ] && git_state="${git_state}↑${ahead}"
  [ "$behind" != "0" ] && git_state="${git_state}↓${behind}"
fi

# Colors, as SGR parameters. STATUSLINE_THEME picks a palette; levels keep their
# meaning (ok < notice < warn < alert) in every theme. 38;5;N needs a 256-color
# terminal.
case "${STATUSLINE_THEME:-default}" in
  pastel)
    c_model="38;5;117" c_branch="38;5;223" c_path="38;5;151" c_sep="38;5;245" c_cost="38;5;183" c_info="38;5;111"
    c_ok="38;5;114" c_notice="38;5;222" c_warn="38;5;216" c_alert="38;5;210"
    ;;
  contrast)
    c_model="1;96" c_branch="1;93" c_path="1;92" c_sep="97" c_cost="1;95" c_info="1;94"
    c_ok="1;92" c_notice="1;93" c_warn="1;38;5;208" c_alert="1;91"
    ;;
  mono)
    # No hue: the higher levels stand out by weight, then reverse video.
    c_model="37" c_branch="37" c_path="37" c_sep="2;37" c_cost="37" c_info="37"
    c_ok="2;37" c_notice="37" c_warn="1;37" c_alert="1;7;37"
    ;;
  *)
    # Labels are dimmed; levels are not, so that yellow and orange stay distinct.
    c_model="2;36" c_branch="2;33" c_path="2;32" c_sep="2;37" c_cost="2;35" c_info="2;34"
    c_ok="32" c_notice="33" c_warn="38;5;208" c_alert="31"
    ;;
esac

# STATUSLINE_COLOR_<PATH|GIT|MODEL|COST|SEPARATOR>=0..255 overrides one color.
# Usage: override_color <variable> <value>
override_color() {
  case "$2" in
    ""|*[!0-9]*|????*) return 0 ;;
  esac
  [ "$2" -le 255 ] && printf -v "$1" '38;5;%s' "$2"
  return 0
}
override_color c_path "${STATUSLINE_COLOR_PATH:-}"
override_color c_branch "${STATUSLINE_COLOR_GIT:-}"
override_color c_model "${STATUSLINE_COLOR_MODEL:-}"
override_color c_cost "${STATUSLINE_COLOR_COST:-}"
override_color c_sep "${STATUSLINE_COLOR_SEPARATOR:-}"

esc=$'\033['
COLOR_MODEL="${esc}${c_model}m"
COLOR_BRANCH="${esc}${c_branch}m"
COLOR_PATH="${esc}${c_path}m"
COLOR_SEP="${esc}${c_sep}m"
COLOR_COST="${esc}${c_cost}m"
COLOR_INFO="${esc}${c_info}m"
COLOR_OK="${esc}${c_ok}m"
COLOR_NOTICE="${esc}${c_notice}m"
COLOR_WARN="${esc}${c_warn}m"
COLOR_ALERT="${esc}${c_alert}m"
RESET="${esc}0m"
# https://no-color.org: any non-empty NO_COLOR turns every color off.
if [ -n "${NO_COLOR:-}" ]; then
  COLOR_MODEL="" COLOR_BRANCH="" COLOR_PATH="" COLOR_SEP="" COLOR_COST="" COLOR_INFO=""
  COLOR_OK="" COLOR_NOTICE="" COLOR_WARN="" COLOR_ALERT="" RESET=""
fi

# Sets $level_color for a usage percentage (integer).
set_level_color() {
  if [ "$1" -lt 50 ]; then
    level_color="$COLOR_OK"
  elif [ "$1" -lt 75 ]; then
    level_color="$COLOR_NOTICE"
  elif [ "$1" -lt 90 ]; then
    level_color="$COLOR_WARN"
  else
    level_color="$COLOR_ALERT"
  fi
}

# Progress bars. STATUSLINE_BARS lists the segments that get one ("none" for no
# bar); STATUSLINE_BAR_STYLE is "blocks" or "ascii".
bar_list="${STATUSLINE_BARS:-context}"
bar_list="${bar_list//,/ }"

has_bar() {
  [[ " $bar_list " == *" $1 "* ]]
}

# Sets $bar for a usage percentage (integer) and a width in characters.
make_bar() {
  local pct="$1" width="$2" filled i full="█" rest="░"
  [ "${STATUSLINE_BAR_STYLE:-blocks}" = "ascii" ] && full="#" rest="-"
  filled=$(( pct * width / 100 ))
  [ "$filled" -gt "$width" ] && filled="$width"
  bar=""
  for (( i = 0; i < width; i++ )); do
    if [ "$i" -lt "$filled" ]; then bar="${bar}${full}"; else bar="${bar}${rest}"; fi
  done
  [ "$full" = "#" ] && bar="[${bar}]"
}

# Context window usage (only when the API has already returned a
# percentage; null happens at session start and right after /compact).
ctx_segment=""
if [ -n "$ctx_pct" ]; then
  # "env printf" et non le builtin bash : sous LANG=fr_FR.UTF-8, le builtin
  # refuse "23.5" (« invalid number »), affiche 0 et pollue stderr — et le
  # préfixe LC_ALL=C ne recharge pas la locale d'un builtin sur bash 3.2.
  # env le cherche dans le PATH : /usr/bin/printf n'existe pas partout (NixOS).
  # awk n'est pas une alternative : il rend "0,15" (virgule) sur macOS.
  ctx_int=$(LC_ALL=C env printf '%.0f' "$ctx_pct" 2>/dev/null)
  [ -z "$ctx_int" ] && ctx_int=0
  set_level_color "$ctx_int"

  # Window size of the model, e.g. (200k) or (1M); omitted when absent.
  ctx_label=""
  case "$ctx_size" in
    ""|*[!0-9]*) ;;
    *)
      if [ "$ctx_size" -ge 1000000 ]; then
        ctx_label=" ($(( ctx_size / 1000000 ))M)"
      elif [ "$ctx_size" -ge 1000 ]; then
        ctx_label=" ($(( ctx_size / 1000 ))k)"
      fi
      ;;
  esac

  ctx_text="${ctx_int}%${ctx_label}"
  if has_bar context; then
    make_bar "$ctx_int" 10
    ctx_text="${bar} ${ctx_text}"
  fi

  ctx_segment="${level_color}${ctx_text}${RESET}"
fi

# Session cost: Claude Code sends an estimate in USD; Copilot CLI sends premium
# requests and AI units instead.
cost_segment=""
if [ -n "$cost" ]; then
  cost_fmt=$(LC_ALL=C env printf '%.2f' "$cost" 2>/dev/null)
  [ -z "$cost_fmt" ] && cost_fmt="0.00"
  cost_segment="${COLOR_COST}\$${cost_fmt}${RESET}"
else
  cost_text=""
  case "$premium_requests" in
    ""|*[!0-9.]*) ;;
    *) cost_text="${premium_requests} req" ;;
  esac
  case "$ai_units" in
    ""|*[!0-9.]*) ;;
    *) cost_text="${cost_text:+${cost_text}, }${ai_units} AIU" ;;
  esac
  [ -n "$cost_text" ] && cost_segment="${COLOR_COST}${cost_text}${RESET}"
fi

# Colors a quota by how fast it is being spent rather than by how much is used:
# the gap, in points, between the share of the quota used and the share of the
# window elapsed. Nearly exhausted is always red.
# Usage: set_pace_color <used percentage> <elapsed percentage>
set_pace_color() {
  local gap=$(( $1 - $2 ))
  if [ "$1" -ge 95 ] || [ "$gap" -gt 25 ]; then
    level_color="$COLOR_ALERT"
  elif [ "$gap" -gt 10 ]; then
    level_color="$COLOR_WARN"
  elif [ "$gap" -gt 0 ]; then
    level_color="$COLOR_NOTICE"
  else
    level_color="$COLOR_OK"
  fi
}

# Sets $duration from a number of seconds: 3d4h, 2h05 or 12m.
set_duration() {
  local days=$(( $1 / 86400 )) hours=$(( $1 % 86400 / 3600 )) minutes=$(( $1 % 3600 / 60 ))
  if [ "$days" -gt 0 ]; then
    duration="${days}d${hours}h"
  elif [ "$hours" -gt 0 ]; then
    duration="${hours}h$(( minutes / 10 ))$(( minutes % 10 ))"
  else
    duration="${minutes}m"
  fi
}

# Claude.ai rate-limit usage, 5-hour and 7-day windows (Pro/Max subscribers
# only; each window is absent independently).
# STATUSLINE_RESET shows the renewal as a "clock" time or the time "remaining";
# STATUSLINE_QUOTA_COLOR colors by "usage" or by "pace".
# Usage: quota_segment <name> <label> <used_percentage> <resets_at> <date format> <window seconds>
quota_segment() {
  local name="$1" label="$2" pct="$3" reset="$4" fmt="$5" window="$6" pct_int text when left now
  [ -n "$pct" ] || return 0
  pct_int=$(LC_ALL=C env printf '%.0f' "$pct" 2>/dev/null)
  [ -z "$pct_int" ] && pct_int=0
  if has_bar "$name"; then
    make_bar "$pct_int" 5
    text="${label} ${bar} ${pct_int}%"
  else
    text="${label}:${pct_int}%"
  fi
  set_level_color "$pct_int"
  # Window renewal (epoch seconds, shown in local time). Only digits are
  # accepted before calling date. GNU date uses -d @N, BSD/macOS date uses -r N.
  # LC_ALL=C keeps day names in English whatever the system locale.
  case "$reset" in
    ""|*[!0-9]*) ;;
    *)
      # STATUSLINE_NOW sets the clock in tests. Arithmetic expansion evaluates
      # what it is given, so anything but digits is ignored.
      now="${STATUSLINE_NOW:-}"
      case "$now" in ""|*[!0-9]*) now=$(date +%s) ;; esac
      left=$(( reset - 10#$now ))
      if [ "${STATUSLINE_QUOTA_COLOR:-usage}" = "pace" ] && [ "$left" -gt 0 ] && [ "$left" -le "$window" ]; then
        set_pace_color "$pct_int" $(( (window - left) * 100 / window ))
      fi
      if [ "${STATUSLINE_RESET:-clock}" = "remaining" ]; then
        if [ "$left" -gt 0 ]; then
          set_duration "$left"
          text="${text} in ${duration}"
        fi
      else
        when=$(LC_ALL=C date -d "@$reset" +"$fmt" 2>/dev/null || LC_ALL=C date -r "$reset" +"$fmt" 2>/dev/null)
        [ -n "$when" ] && text="${text} @${when}"
      fi
      ;;
  esac
  printf '%s' "${level_color}${text}${RESET}"
}

rate_segment=$(quota_segment quota_5h "5h" "$rate5h" "$reset5h" "%H:%M" 18000)
week_segment=$(quota_segment quota_7d "7d" "$rate7d" "$reset7d" "%a %H:%M" 604800)

# Prompt cache: until when it stays warm. Once cold, the next
# request pays to write the whole context again.
cache_segment=""
case "$cache_warm" in
  true)
    case "$cache_expires" in
      ""|*[!0-9]*) ;;
      *)
        cache_hm=$(date -d "@$cache_expires" +%H:%M 2>/dev/null || date -r "$cache_expires" +%H:%M 2>/dev/null)
        [ -n "$cache_hm" ] && cache_segment="${COLOR_INFO}cache @${cache_hm}${RESET}"
        ;;
    esac
    ;;
  false) cache_segment="${COLOR_NOTICE}cache:cold${RESET}" ;;
esac

# Open pull request (GitHub) or merge request (GitLab) of the branch.
pr_segment=""
case "$pr_number" in
  ""|*[!0-9]*) ;;
  *)
    pr_text="PR #${pr_number}"
    [ "$pr_kind" = "mr" ] && pr_text="MR !${pr_number}"
    pr_color="$COLOR_INFO"
    case "$pr_state" in
      approved)          pr_text="${pr_text} approved"; pr_color="$COLOR_OK" ;;
      changes_requested) pr_text="${pr_text} changes requested"; pr_color="$COLOR_ALERT" ;;
      pending)           pr_text="${pr_text} pending"; pr_color="$COLOR_NOTICE" ;;
      draft)             pr_text="${pr_text} draft"; pr_color="$COLOR_SEP" ;;
    esac
    pr_segment="${pr_color}${pr_text}${RESET}"
    ;;
esac

# Machine segments, off unless listed. Each reads Linux files first, then the
# macOS command, and disappears when neither gives a number.
# STATUSLINE_PROC_DIR and STATUSLINE_POWER_DIR exist for the tests.
proc_dir="${STATUSLINE_PROC_DIR:-/proc}"
power_dir="${STATUSLINE_POWER_DIR:-/sys/class/power_supply}"

wanted_segment() {
  [[ " $segment_list " == *" $1 "* ]]
}

# Usage: machine_segment <name> <label> <percentage> <percentage that sets the color> [suffix]
machine_segment() {
  local name="$1" label="$2" pct="$3" level="$4" suffix="${5:-}" text
  case "$pct" in ""|*[!0-9]*) return 0 ;; esac
  set_level_color "$level"
  if has_bar "$name"; then
    make_bar "$pct" 5
    text="${label} ${bar} ${pct}%${suffix}"
  else
    text="${label} ${pct}%${suffix}"
  fi
  printf '%s' "${level_color}${text}${RESET}"
}

# Memory in use, in percent.
ram_percentage() {
  local key value total="" available="" page pages
  if [ -r "$proc_dir/meminfo" ]; then
    while read -r key value _; do
      case "$key" in
        MemTotal:) total="$value" ;;
        MemAvailable:) available="$value" ;;
      esac
    done < "$proc_dir/meminfo"
    case "$total$available" in ""|*[!0-9]*) return 0 ;; esac
    [ -n "$available" ] && [ "${total:-0}" -gt 0 ] && echo $(( (total - available) * 100 / total ))
  elif command -v vm_stat > /dev/null; then
    # Active, wired and compressed pages, over the physical memory.
    total=$(sysctl -n hw.memsize 2>/dev/null)
    page=$(sysctl -n hw.pagesize 2>/dev/null)
    pages=$(vm_stat | awk -F: '/Pages active|Pages wired down|Pages occupied by compressor/ { sum += $2 } END { printf "%d", sum }')
    case "$total$page$pages" in ""|*[!0-9]*) return 0 ;; esac
    [ "${total:-0}" -gt 0 ] && echo $(( pages * page * 100 / total ))
  fi
}

# One-minute load average over the number of cores, in percent. It can exceed
# 100. An instant CPU measure would need two samples and slow every refresh.
cpu_percentage() {
  local load="" cores whole decimals
  if [ -r "$proc_dir/loadavg" ]; then
    read -r load _ < "$proc_dir/loadavg"
  else
    load=$(sysctl -n vm.loadavg 2>/dev/null)
    load="${load#\{ }"
    load="${load%% *}"
  fi
  cores="${STATUSLINE_CORES:-$(getconf _NPROCESSORS_ONLN 2>/dev/null)}"
  case "$load" in *.*) ;; *) return 0 ;; esac
  whole="${load%.*}"
  decimals="${load#*.}00"
  decimals="${decimals:0:2}"
  case "$whole$decimals$cores" in ""|*[!0-9]*) return 0 ;; esac
  [ "${cores:-0}" -gt 0 ] && echo $(( (10#$whole * 100 + 10#$decimals) / cores ))
}

# Space used on /, in percent. On macOS, / is the read-only system volume: the
# user's files fill the data volume. STATUSLINE_DATA_VOLUME exists for the tests.
disk_percentage() {
  local mount="${STATUSLINE_DATA_VOLUME:-/System/Volumes/Data}"
  [ -d "$mount" ] || mount=/
  df -P "$mount" 2>/dev/null | awk 'NR == 2 { sub(/%/, "", $5); print $5 }'
}

# Sets $battery_pct and $battery_charging; both stay empty without a battery.
read_battery() {
  local dir state out pattern
  battery_pct=""
  battery_charging=""
  if [ -d "$power_dir" ]; then
    for dir in "$power_dir"/BAT*; do
      [ -r "$dir/capacity" ] || continue
      read -r battery_pct < "$dir/capacity"
      state=""
      [ -r "$dir/status" ] && read -r state < "$dir/status"
      [ "$state" = "Charging" ] && battery_charging="+"
      break
    done
  elif command -v pmset > /dev/null; then
    out=$(pmset -g batt 2>/dev/null)
    # In a variable: a literal ";" would end the [[ ]] expression.
    pattern='([0-9]+)%; ([a-zA-Z]+)'
    if [[ "$out" =~ $pattern ]]; then
      battery_pct="${BASH_REMATCH[1]}"
      [ "${BASH_REMATCH[2]}" = "charging" ] && battery_charging="+"
    fi
  fi
}

ram_segment=""
if wanted_segment ram; then
  pct=$(ram_percentage)
  ram_segment=$(machine_segment ram "ram" "$pct" "${pct:-0}")
fi
cpu_segment=""
if wanted_segment cpu; then
  pct=$(cpu_percentage)
  cpu_segment=$(machine_segment cpu "cpu" "$pct" "${pct:-0}")
fi
disk_segment=""
if wanted_segment disk; then
  pct=$(disk_percentage)
  disk_segment=$(machine_segment disk "disk" "$pct" "${pct:-0}")
fi
battery_segment=""
if wanted_segment battery; then
  read_battery
  case "$battery_pct" in
    ""|*[!0-9]*) ;;
    *)
      # A battery is worse when low: color by what is missing, green on charge.
      level=$(( 100 - battery_pct ))
      [ -n "$battery_charging" ] && level=0
      battery_segment=$(machine_segment battery "bat" "$battery_pct" "$level" "$battery_charging")
      ;;
  esac
fi

model_segment=""
if [ -n "$model" ]; then
  effort_label=""
  [ -n "$effort" ] && [ "${STATUSLINE_SHOW_EFFORT:-1}" = "1" ] && effort_label=" (${effort})"
  model_segment="${COLOR_MODEL}${model}${effort_label}${RESET}"
fi
branch_segment=""
[ -n "$branch" ] && branch_segment="${COLOR_BRANCH}${branch}${git_state:+ ${git_state}}${RESET}"

# Icons before each segment: STATUSLINE_ICONS is "none" (default), "emoji", or
# "nerd" (needs a Nerd Font in the terminal). Sets $icon and $icon_cells, the
# placeholder used to measure its width.
set_icon() {
  icon=""
  icon_cells="x"
  case "${STATUSLINE_ICONS:-none}" in
    emoji)
      icon_cells="xx"
      case "$1" in
        path)      icon="📁" ;;
        git)       icon="🌿" ;;
        pr)        icon="🔀" ;;
        model)     icon="🤖" ;;
        context)   icon="🧠" ;;
        quota_5h)  icon="⏳" ;;
        quota_7d)  icon="📅" ;;
        cost)      icon="💰" ;;
        cache)     icon="💾" ;;
        ram)       icon="🧮" ;;
        cpu)       icon="🔥" ;;
        disk)      icon="💽" ;;
        battery)   icon="🔋" ;;
      esac
      ;;
    nerd)
      # UTF-8 bytes of the code points: bash 3.2 has no \u escape.
      case "$1" in
        path)      icon=$'\xef\x81\xbc' ;;
        git)       icon=$'\xee\x82\xa0' ;;
        pr)        icon=$'\xef\x84\xa6' ;;
        model)     icon=$'\xef\x8b\x9b' ;;
        context)   icon=$'\xef\x83\xa4' ;;
        quota_5h)  icon=$'\xef\x80\x97' ;;
        quota_7d)  icon=$'\xef\x81\xb3' ;;
        cost)      icon=$'\xef\x83\x96' ;;
        cache)     icon=$'\xef\x87\x80' ;;
        ram)       icon=$'\xef\x86\xb3' ;;
        cpu)       icon=$'\xef\x82\x85' ;;
        disk)      icon=$'\xef\x82\xa0' ;;
        battery)   icon=$'\xef\x89\x80' ;;
      esac
      ;;
  esac
}

# Assemble in the requested order, both as a single line and broken at each "/".
# Segments without data and unknown names are skipped.
nl=$'\n'
separator=" ${COLOR_SEP}|${RESET} "
single=""
broken=""
line=""
extra_glyphs=()
# The trailing "/" flushes the last line.
for name in ${wanted[@]+"${wanted[@]}"} /; do
  text=""
  case "$name" in
    /)
      [ -n "$line" ] && broken="${broken:+${broken}${nl}}${line}"
      line=""
      continue
      ;;
    path)     text="${COLOR_PATH}${short_path}${RESET}" ;;
    git)      text="$branch_segment" ;;
    pr)       text="$pr_segment" ;;
    model)    text="$model_segment" ;;
    context)  text="$ctx_segment" ;;
    quota_5h) text="$rate_segment" ;;
    quota_7d) text="$week_segment" ;;
    cost)     text="$cost_segment" ;;
    cache)    text="$cache_segment" ;;
    ram)      text="$ram_segment" ;;
    cpu)      text="$cpu_segment" ;;
    disk)     text="$disk_segment" ;;
    battery)  text="$battery_segment" ;;
  esac
  [ -n "$text" ] || continue
  set_icon "$name"
  if [ -n "$icon" ]; then
    # Inside the segment's own color, so right after its first escape sequence.
    color=""
    [[ "$text" == $'\033'* ]] && color="${text%%m*}m"
    text="${color}${icon} ${text#"$color"}"
    extra_glyphs+=("${icon}=${icon_cells}")
  fi
  single="${single:+${single}${separator}}${text}"
  line="${line:+${line}${separator}}${text}"
done

# Layout: "auto" (default) breaks the lines only when the single line is wider
# than the terminal (COLUMNS is set by Claude Code), "one" never, "two" always.
output="$single"
case "${STATUSLINE_LAYOUT:-auto}" in
  one) ;;
  two) output="$broken" ;;
  *)
    case "${COLUMNS:-}" in
      ""|*[!0-9]*) ;;
      *)
        shopt -s extglob
        plain="${single//$'\033'\[*([0-9;])m/}"
        # Count each multi-byte glyph as one column, whatever the locale.
        for glyph in "█" "░" "↑" "↓" "→"; do
          plain="${plain//$glyph/x}"
        done
        for glyph in ${extra_glyphs[@]+"${extra_glyphs[@]}"}; do
          plain="${plain//${glyph%=*}/${glyph#*=}}"
        done
        # Claude Code keeps a few columns for its own padding.
        [ "${#plain}" -gt $(( COLUMNS - 4 )) ] && output="$broken"
        ;;
    esac
    ;;
esac

printf '%s' "$output"
