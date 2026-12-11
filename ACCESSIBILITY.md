# Accessibility

The aim is a status line that stays readable whatever your terminal, eyes or
tools.

## What is in place

- Color never carries information on its own: every colored value also shows its
  number or a word (`83%`, `cache:cold`, `PR #8 pending`). The exception is
  `STATUSLINE_QUOTA_COLOR=pace`, where the color also reflects how fast a quota
  is spent; it is off by default.
- Setting `NO_COLOR` removes all colors.
- Progress bars can be switched to ASCII or removed (`STATUSLINE_BAR_STYLE`,
  `STATUSLINE_BARS`).
- Icons are off by default.
- A high-contrast and a monochrome theme are available (`STATUSLINE_THEME`).
- You choose what is shown, in which order and on how many lines.
- The configurator is plain text, driven by the keyboard only.

## Supported environments

Terminals with ANSI color support, under Claude Code or GitHub Copilot CLI
(Factory Droid is experimental). The automated tests run on Linux and macOS.

## Known limitations

- With the default theme, dimmed colors have low contrast on some terminals:
  use `STATUSLINE_THEME=contrast`.
- The orange level, and the `pastel` theme, need a 256-color terminal.
- Screen readers may read a progress bar character by character:
  `STATUSLINE_BARS=none` keeps the percentages only.
- Git markers use the `↑` and `↓` characters;
  `STATUSLINE_SHOW_GIT_STATUS=0` hides them.

## Reporting a barrier

[Open an issue](https://github.com/finalspy/super-statusline/issues/new/choose)
with your terminal, theme or assistive technology, and what you could not read or
do.
