# Accessibility

The aim is a status line that stays readable whatever your terminal, eyes or
tools.

## What is in place

- Color never carries information on its own: every colored value also shows its
  number or a word (`83%`, `cache:cold`, `PR #8 pending`).
- The context bar uses the ASCII characters `#` and `-`.
- You choose what is shown, in which order and on how many lines, so you can cut
  it down to what you need.
- The configurator is plain text, driven by the keyboard only.

## Supported environments

Terminals with ANSI color support, under Claude Code or GitHub Copilot CLI.
Linux is what the automated tests run on.

## Known limitations

- Colors are dimmed ANSI colors: on some themes the contrast is low. They can only
  be changed by editing the `COLOR_*` constants in `statusline-command.sh`.
- There is no option to turn colors off (`NO_COLOR` is not honoured).
- Screen readers may read the context bar character by character. Removing
  `context` from `STATUSLINE_SEGMENTS` hides it, percentage included.
- Git markers use the `↑` and `↓` characters;
  `STATUSLINE_SHOW_GIT_STATUS=0` hides them.

## Reporting a barrier

[Open an issue](https://github.com/finalspy/super-statusline/issues/new/choose)
with your terminal, theme or assistive technology, and what you could not read or
do.
