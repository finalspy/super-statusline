#!/usr/bin/env bash
# Guided installer for super-statusline: asks which tools should show the status
# line, downloads the scripts, declares them in each tool's settings, then offers
# to run the configurator. Safe to run again, which also updates the scripts.
#
#   curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh | bash
#
# Options (after "bash -s --" when piped), to skip the question about tools:
#   --claude        set up Claude Code
#   --copilot       set up GitHub Copilot CLI
#   --droid         set up Factory Droid (experimental)
#   --force         replace an existing statusLine setting
#   --no-configure  do not offer the configurator
# Without a terminal to ask, every tool found on the machine is set up.

# Everything lives in main(), called on the last line: a truncated download then
# runs nothing.
main() {
  set -euo pipefail

  local base_url="${STATUSLINE_BASE_URL:-https://raw.githubusercontent.com/finalspy/super-statusline/main}"
  local dir="${STATUSLINE_DIR:-$HOME/.claude/scripts}"
  local force=0 configure=1 interactive=0 arg tool script answer command unquoted selected=""

  for arg in "$@"; do
    case "$arg" in
      --claude | --copilot | --droid) selected="${selected} ${arg#--}" ;;
      --force) force=1 ;;
      --no-configure) configure=0 ;;
      *) echo "Unknown option: ${arg}" >&2; return 2 ;;
    esac
  done

  for tool in curl jq git; do
    if ! command -v "$tool" > /dev/null; then
      echo "Missing requirement: ${tool}. Install it, then run this again." >&2
      return 1
    fi
  done

  # When piped from curl, stdin is this script: answers come from the terminal,
  # opened once on descriptor 3. STATUSLINE_TTY replaces it in tests.
  if [ -n "${STATUSLINE_TTY:-}" ]; then
    exec 3< "$STATUSLINE_TTY"
    interactive=1
  elif [ -t 1 ] && (: < /dev/tty) 2> /dev/null; then
    exec 3< /dev/tty
    interactive=1
  fi

  echo "super-statusline installer"

  # Detect before creating anything under ~/.claude.
  if [ -z "$selected" ]; then
    local found=""
    for tool in claude copilot droid; do
      if is_found "$tool"; then found="${found} ${tool}"; fi
    done
    if [ "$interactive" = 1 ]; then
      choose_tools "$found"
    else
      selected="$found"
    fi
  fi

  printf '\nStep 1/3: download the scripts\n'
  mkdir -p "$dir"
  for script in statusline-command.sh statusline-configure.sh; do
    # Download aside first, so a failure leaves the installed script untouched.
    curl -fsSL "${base_url}/${script}" -o "${dir}/${script}.new"
    chmod +x "${dir}/${script}.new"
    mv "${dir}/${script}.new" "${dir}/${script}"
    echo "  Installed ${dir}/${script}"
  done

  printf '\nStep 2/3: declare the status line\n'
  # The tools run the command through a shell, hence the quoting. Written with ~
  # when possible, which keeps the settings file portable.
  script="${dir}/statusline-command.sh"
  # The ~ is meant to be written as is: the tool's shell expands it.
  # "unquoted" is what earlier versions wrote, replaced without asking.
  # shellcheck disable=SC2088
  case "$script" in
    "$HOME"/*)
      command="~/$(shell_quote "${script#"$HOME"/}")"
      unquoted="~/${script#"$HOME"/}"
      ;;
    *)
      command=$(shell_quote "$script")
      unquoted="$script"
      ;;
  esac

  for tool in $selected; do
    case "$tool" in
      claude)
        declare_status_line "Claude Code" "$HOME/.claude/settings.json" "$force" \
          "$(jq -cn --arg c "$command" '{type: "command", command: $c}')" "$unquoted"
        ;;
      copilot)
        declare_status_line "Copilot CLI" "${COPILOT_HOME:-$HOME/.copilot}/settings.json" "$force" \
          "$(jq -cn --arg c "$command" '{type: "command", command: $c}')" "$unquoted"
        ;;
      droid)
        # Droid does not say whether it expands "~": give it the full path.
        declare_status_line "Droid" "$HOME/.factory/settings.json" "$force" \
          "$(jq -cn --arg c "$(shell_quote "$script")" '{command: $c, maxRows: 2}')" "$script"
        echo "  Droid support is experimental: some segments may be missing."
        ;;
    esac
  done
  if [ -z "$selected" ]; then
    echo "  No tool selected. Run again with --claude, --copilot or --droid."
  fi

  printf '\nStep 3/3: make it yours (segments, colors, bars, icons)\n'
  answer="n"
  if [ "$configure" = 1 ] && [ "$interactive" = 1 ]; then
    printf '  Run the configurator now? [Y/n] '
    read -r answer <&3 || answer="n"
  fi
  case "${answer:-y}" in
    y | Y)
      # Quitting the configurator (status 3) must not make the installation look
      # failed. Any other failure must.
      local status=0
      bash "${dir}/statusline-configure.sh" <&3 || status=$?
      case "$status" in
        0) ;;
        3) echo "  Configurator stopped. Later: ${dir}/statusline-configure.sh" ;;
        *)
          echo "The status line is installed, but the configurator failed." >&2
          return "$status"
          ;;
      esac
      ;;
    *) echo "  Later: ${dir}/statusline-configure.sh" ;;
  esac

  printf '\nDone. Restart your tool to see the status line.\n'
}

# Prints a path as one shell word, quoted only when it needs to be.
shell_quote() {
  case "$1" in
    *[!A-Za-z0-9_./-]*) printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")" ;;
    *) printf '%s' "$1" ;;
  esac
}

tool_label() {
  case "$1" in
    claude) echo "Claude Code" ;;
    copilot) echo "GitHub Copilot CLI" ;;
    droid) echo "Factory Droid (experimental)" ;;
  esac
}

# A tool counts as found when its command or its settings folder exists.
is_found() {
  case "$1" in
    claude) [ -d "$HOME/.claude" ] || command -v claude > /dev/null ;;
    copilot) [ -d "${COPILOT_HOME:-$HOME/.copilot}" ] || command -v copilot > /dev/null ;;
    droid) [ -d "$HOME/.factory" ] || command -v droid > /dev/null ;;
  esac
}

# Asks which tools to set up and stores them in $selected (a variable of main).
# Usage: choose_tools <tools found>
choose_tools() {
  local found="$1" tool number=0 defaults="" reply item valid state

  printf '\nWhich tools should show the status line?\n\n'
  for tool in claude copilot droid; do
    number=$(( number + 1 ))
    state="not found"
    case " $found " in
      *" $tool "*)
        state="found"
        defaults="${defaults:+${defaults} }${number}"
        ;;
    esac
    printf '  %s) %-30s %s\n' "$number" "$(tool_label "$tool")" "$state"
  done
  echo

  while true; do
    printf 'Numbers, separated by spaces%s: ' "${defaults:+ [Enter = ${defaults}]}"
    if ! read -r reply <&3; then
      printf '\nAborted, nothing installed.\n'
      exit 1
    fi
    reply="${reply:-$defaults}"
    selected=""
    valid=1
    for item in ${reply//,/ }; do
      case "$item" in
        1) selected="${selected} claude" ;;
        2) selected="${selected} copilot" ;;
        3) selected="${selected} droid" ;;
        *) valid=0 ;;
      esac
    done
    if [ "$valid" = 1 ] && [ -n "$selected" ]; then
      return 0
    fi
    echo "Please answer with 1, 2 and/or 3."
  done
}

# Usage: declare_status_line <tool> <settings file> <force 0|1> <statusLine JSON>
#          <command written by earlier versions>
declare_status_line() {
  local tool="$1" file="$2" force="$3" value="$4" previous="$5" current command updated

  mkdir -p "$(dirname "$file")"
  [ -s "$file" ] || echo '{}' > "$file"

  # A file with comments is valid for the tool but not for jq: leave it alone.
  if ! current=$(jq -r '.statusLine.command // ""' "$file" 2> /dev/null); then
    echo "  ${tool}: could not parse ${file}. Add this key yourself:"
    echo "    \"statusLine\": ${value}"
    return 0
  fi

  command=$(jq -r .command <<< "$value")
  if [ "$current" = "$command" ]; then
    echo "  ${tool}: already set up in ${file}"
    return 0
  fi
  if [ -n "$current" ] && [ "$current" != "$previous" ] && [ "$force" != 1 ]; then
    echo "  ${tool}: ${file} already has a status line, left unchanged:"
    echo "    ${current}"
    echo "    Run again with --force to replace it."
    return 0
  fi

  updated=$(jq --argjson value "$value" '.statusLine = $value' "$file")
  cp "$file" "${file}.bak"
  # Written in place to keep the file's permissions.
  printf '%s\n' "$updated" > "$file"
  echo "  ${tool}: declared in ${file} (previous version: ${file}.bak)"
}

main "$@"
