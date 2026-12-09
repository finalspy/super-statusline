Closes #__ISSUE__

Adds a `7d:41% @Tue 09:00` segment, read from `.rate_limits.seven_day`. It is omitted when the field is absent. Day names stay in English whatever the system locale. The 5-hour and weekly segments now share one `quota_segment` function. The README is updated.

**Merge order: after #6.** This branch is stacked on it, so the diff also shows the commits of #6 until that one is merged. I will rebase on `main` afterwards.

Verified with `bash -n` and sample inputs: both windows, a single window, no `rate_limits`, French locale.
