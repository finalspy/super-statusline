Closes #__ISSUE__

Quota segments are blue below 50%, yellow from 50 to 79% and red from 80%, the same thresholds as the context bar. The README is updated.

**Merge order: after #6, then after the weekly quota PR (issue #__WEEKLY__).** This branch is stacked on both, so the diff also shows their commits until they are merged. I will rebase on `main` afterwards.

Verified with `bash -n` and sample inputs at 10%, 50% and 79.6%.
