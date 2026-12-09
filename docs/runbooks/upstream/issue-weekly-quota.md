The status line shows the 5-hour quota, but not the weekly one, which is often the limit that matters over a few days of work.

Claude Code already provides it on stdin: `.rate_limits.seven_day.used_percentage` and `.rate_limits.seven_day.resets_at`.

Proposal: add a segment next to the 5-hour one, with the renewal day and time:

```
5h:18% @14:30 | 7d:41% @Tue 09:00
```

The segment is omitted when the field is absent.

Builds on #5 (renewal time of the 5-hour window).
