---
description: How to change the cleanup prompt, its examples or the cleanup benchmark, and how to judge the result.
paths:
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Benchmarks/cleanup/**"
  - "Tools/cleanup-benchmark/**"
  - ".github/workflows/cleanup-benchmark.yml"
globs:
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Benchmarks/cleanup/**"
  - "Tools/cleanup-benchmark/**"
  - ".github/workflows/cleanup-benchmark.yml"
---

# Cleanup work

How to change the cleanup prompt, its examples or the cleanup benchmark, and how to judge the result.

## Writing a prompt rule

- State a new prompt rule positively where a positive form exists.
- Judge a rule by whether the cleanup answer keeps the meaning of the dictation and meets `.agents/rules/cleanup-intent.md`.
- Do not rewrite an existing rule for its form alone.
- Where a rule can be loosened or tightened, loosen it first.

## Proving a cleanup fix

- Prove a fix by running the old and the new version on the same inputs. Run them on the default cleanup model and on at least one other catalog model. One passing check proves nothing.
- Decide first whether a defect belongs to recognition or to cleanup. Which recognition errors cleanup repairs is in `.agents/rules/cleanup-intent.md`, principle 3.

## Samples and thresholds

- The samples together cover mixed speech in several languages and scripts, and a sample in any language counts in the pass rules like any other.
- Benchmark samples follow `Benchmarks/cleanup/README.md`: the raw transcript is in the form the recognizer outputs, and every reference belongs to one writing style.
- A threshold in a cleanup benchmark check states its basis beside it: the measured cleanup answers it comes from, or the policy that sets it.
