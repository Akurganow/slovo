---
name: cleanup-prompt-change
description: Change the cleanup prompt or its examples to alter model behaviour, and prove the result on the benchmark without wasting paid runs.
---

# Cleanup prompt change

The cleanup prompt, its examples and the vocabulary and language hints it carries
decide what the model writes. A change to them that is meant to alter model
behaviour goes in this order:

1. Gather evidence from real cleanup answers.
2. Check whether a smaller fix is enough: remove, move, reformat or reorder.
3. Write the proposal. The owner approves it.
4. Make one planned measurement.

An edit not meant to alter model behaviour, such as a typo, skips this order.

## Prove the change

Prove it as `.agents/rules/cleanup-work.md` says: run the old and the new version
on the same inputs, on the default cleanup model and on at least one other
catalog model.

## Spend paid runs once

- Before paying for a run, reuse the recorded numbers and the run artifacts.
- Tune on small batches of samples. Run the whole set only as the final check.
- The post-release run is CI's. It starts after a release that changes a file its
  `changes` job lists.
