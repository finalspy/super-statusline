Closes #__ISSUE__

Shows the model's context window size after the percentage, e.g. `[####------] 43% (200k)` or `(1M)`, read from `.context_window.context_window_size`. Omitted when the field is absent. The README is updated.

**Merge order: any, ideally last.** Branched from `main`. It edits the same `jq` field list as #4, #6 and the weekly quota PR, so whichever is merged later needs a small rebase, which I will do.

Verified with `bash -n` and sample inputs: 200k, 1M, field absent, percentage `null`.
