#!/usr/bin/env bash
# Installs super-statusline: downloads the scripts, declares the status line in
# the settings of Claude Code and/or GitHub Copilot CLI, then offers to run the
# configurator. Safe to run again, which also updates the scripts.
#
#   curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh | bash
#
# Options (after "bash -s --" when piped):
#   --claude        set up Claude Code
#   --copilot       set up GitHub Copilot CLI
#   --force         replace an existing statusLine setting
#   --no-configure  do not offer the configurator
# Without --claude or --copilot, every tool found on the machine is set up.

# Everything lives in main(), called on the last line: a truncated download then
# runs nothing.
main() {
  set -euo pipefail

  local base_url="${STATUSLINE_BASE_URL:-https://raw.githubusercontent.com/finalspy/super-statusline/main}"
  local dir="${STATUSLINE_DIR:-$HOME/.claude/scripts}"
  local claude=0 copilot=0 force=0 configure=1 arg tool script answer command

  for arg in "$@"; do
    case "$arg" in
      --claude) claude=1 ;;
      --copilot) copilot=1 ;;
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

  # Detect before creating anything under ~/.claude.
  if [ "$claude" = 0 ] && [ "$copilot" = 0 ]; then
    if [ -d "$HOME/.claude" ] || command -v claude > /dev/null; then claude=1; fi
    if [ -d "$HOME/.copilot" ] || command -v copilot > /dev/null; then copilot=1; fi
  fi

  mkdir -p "$dir"
  for script in statusline-command.sh statusline-configure.sh; do
    # Download aside first, so a failure leaves the installed script untouched.
    curl -fsSL "${base_url}/${script}" -o "${dir}/${script}.new"
    chmod +x "${dir}/${script}.new"
    mv "${dir}/${script}.new" "${dir}/${script}"
    echo "Installed ${dir}/${script}"
  done

  # Written with ~ when possible, which keeps the settings file portable.
  command="${dir}/statusline-command.sh"
  case "$command" in
    "$HOME"/*) command="~${command#"$HOME"}" ;;
  esac

  if [ "$claude" = 1 ]; then
    declare_status_line "Claude Code" "$HOME/.claude/settings.json" "$command" "$force"
  fi
  if [ "$copilot" = 1 ]; then
    declare_status_line "Copilot CLI" "${COPILOT_HOME:-$HOME/.copilot}/settings.json" "$command" "$force"
  fi
  if [ "$claude" = 0 ] && [ "$copilot" = 0 ]; then
    echo "Neither Claude Code nor Copilot CLI found. Run again with --claude or --copilot."
  fi

  # When piped from curl, stdin is this script: questions go through the terminal.
  if [ "$configure" = 1 ] && [ -t 1 ] && (: < /dev/tty) 2> /dev/null; then
    printf 'Run the configurator now (segments, colors, icons)? [Y/n] '
    read -r answer < /dev/tty || answer="n"
    case "${answer:-y}" in
      y|Y) bash "${dir}/statusline-configure.sh" < /dev/tty ;;
    esac
  else
    echo "To customise it: ${dir}/statusline-configure.sh"
  fi

  echo "Done. Restart the tool to see the status line."
}

# Usage: declare_status_line <tool> <settings file> <command> <force 0|1>
declare_status_line() {
  local tool="$1" file="$2" command="$3" force="$4" current updated

  mkdir -p "$(dirname "$file")"
  [ -s "$file" ] || echo '{}' > "$file"

  # A file with comments is valid for the tool but not for jq: leave it alone.
  if ! current=$(jq -r '.statusLine.command // ""' "$file" 2> /dev/null); then
    echo "${tool}: could not parse ${file}. Add this key yourself:"
    echo "  \"statusLine\": { \"type\": \"command\", \"command\": \"${command}\" }"
    return 0
  fi

  if [ "$current" = "$command" ]; then
    echo "${tool}: already set up in ${file}"
    return 0
  fi
  if [ -n "$current" ] && [ "$force" != 1 ]; then
    echo "${tool}: ${file} already has a status line, left unchanged:"
    echo "  ${current}"
    echo "  Run again with --force to replace it."
    return 0
  fi

  updated=$(jq --arg command "$command" '.statusLine = {type: "command", command: $command}' "$file")
  cp "$file" "${file}.bak"
  # Written in place to keep the file's permissions.
  printf '%s\n' "$updated" > "$file"
  echo "${tool}: status line declared in ${file} (previous version: ${file}.bak)"
}

main "$@"
