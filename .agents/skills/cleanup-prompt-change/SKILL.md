---
name: cleanup-prompt-change
description: Change the cleanup prompt or its examples to alter model behaviour, and prove the result on the benchmark without wasting paid runs.
---

# Cleanup prompt change

The cleanup prompt, its examples and the vocabulary and language hints it carries
decide what the model writes. A change to them that is meant to alter model
behaviour goes in this order:

1. Gather evidence from real answers.
2. Check whether a smaller fix is enough: remove, move, reformat or reorder.
3. The owner approves the proposal.
4. Make one planned measurement.

A Clear-domain edit (`AGENTS.md`, "Gate RED→GREEN by Cynefin") skips this order.

## Prove the change

Prove it as `.agents/rules/cleanup-work.md` says: the old and the new version on
the same inputs.

## Spend paid runs once

- Before paying for a run, reuse the recorded numbers and the run artifacts.
- Tune on small batches of cases. Run the whole set only as the final check.
- The post-release run is CI's. It starts after a release.
