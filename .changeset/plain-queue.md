---
"marked-incremental": patch
---

Skip general inline tokenization for plain lines queued inside Marked blocks, including table cells and list items. Track the number of skipped jobs with `stats.plainJobs`.
