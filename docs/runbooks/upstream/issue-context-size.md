The context segment shows a percentage but not what it is a percentage of: 43% of a 200k window and 43% of a 1M window are very different amounts.

Claude Code provides the size on stdin: `.context_window.context_window_size`.

Proposal: show it next to the percentage:

```
[####------] 43% (200k)
```
