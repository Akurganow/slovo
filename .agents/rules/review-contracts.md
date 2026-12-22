---
description: How a review contract is written and judged; the contracts are in the review-contracts-* files.
paths:
  - "Sources/**"
  - "Scripts/**"
  - "Resources/**"
  - "Tools/cleanup-benchmark/**"
  - ".github/workflows/**"
  - "Package.swift"
  - "slovo.entitlements"
  - ".swiftlint.yml"
  - "cliff.toml"
  - "README.md"
  - "CONTRIBUTING.md"
  - "CHANGELOG.md"
  - "THIRD-PARTY-NOTICES.md"
  - "docs/development.md"
globs:
  - "Sources/**"
  - "Scripts/**"
  - "Resources/**"
  - "Tools/cleanup-benchmark/**"
  - ".github/workflows/**"
  - "Package.swift"
  - "slovo.entitlements"
  - ".swiftlint.yml"
  - "cliff.toml"
  - "README.md"
  - "CONTRIBUTING.md"
  - "CHANGELOG.md"
  - "THIRD-PARTY-NOTICES.md"
  - "docs/development.md"
---

# Contracts a reviewer checks

These are contracts of the product's code that no test and no lint rule holds.
Every reviewer of a change reads the change against them. The owner decided
that no test reads a repository file as text: «чтобы не было тестов, которые
читают исходники. Чтение исходников — это уровень линтера, а не тестирования.»
The bans a rule can name on its own are ast-grep rules under `Lint/rules/`.
Every other contract is an entry in one of the files below: what must be
present, ordered or counted, and the bans that belong to one of those contracts.

An entry states behaviour a user or a maintainer observes. Where the contract
is a file's content, the entry names the file.

## Where the contracts are

Each area has one file. A reviewer reads the files whose paths the change touches.

- `.agents/rules/review-contracts-dictation.md`: the hotkey and dictation path, speech recognition, audio capture and sound cues.
- `.agents/rules/review-contracts-interface.md`: the menu, the glyph, the status item and the Settings panes, key removal and About included.
- `.agents/rules/review-contracts-updates.md`: the updater and its menu row.
- `.agents/rules/review-contracts-cleanup.md`: the cleanup wiring, the OpenRouter key and the benchmark's trigger list.
- `.agents/rules/review-contracts-build-release.md`: packaging, the plists, the release and benchmark workflows, the notices and the package manifest.

Each area file that has single-site entries ends with an "At most once" section for the entries of its area that have exactly one site. Zero sites is as much a defect as two.

This file describes what the product's code must do. A change that alters a contract edits its entry in the same change. A change that breaks an entry without editing it is a finding.
