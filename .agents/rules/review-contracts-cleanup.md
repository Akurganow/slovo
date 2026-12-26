---
description: Contracts of the cleanup wiring, the OpenRouter key and the benchmark's trigger list.
paths:
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/Storage/**"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Sources/SlovoCore/SlovoCoreResourceBundle.swift"
  - "Sources/SlovoCore/VisibleText.swift"
  - "Sources/SlovoCore/Store/AppStoreEffects.swift"
  - "Sources/slovo/AppComposition.swift"
  - "Sources/slovo/AppDelegate.swift"
  - "Sources/slovo/AppDelegate+CleanupScope.swift"
  - "Sources/slovo/AppDelegate+ModelGate.swift"
  - "Sources/slovo/AppDelegate+Store.swift"
  - ".github/workflows/cleanup-benchmark.yml"
  - "Tools/cleanup-benchmark/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
globs:
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/Storage/**"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Sources/SlovoCore/SlovoCoreResourceBundle.swift"
  - "Sources/SlovoCore/VisibleText.swift"
  - "Sources/SlovoCore/Store/AppStoreEffects.swift"
  - "Sources/slovo/AppComposition.swift"
  - "Sources/slovo/AppDelegate.swift"
  - "Sources/slovo/AppDelegate+CleanupScope.swift"
  - "Sources/slovo/AppDelegate+ModelGate.swift"
  - "Sources/slovo/AppDelegate+Store.swift"
  - ".github/workflows/cleanup-benchmark.yml"
  - "Tools/cleanup-benchmark/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
---

# Contracts: cleanup wiring and its benchmark trigger

Every reviewer of a change that touches the listed paths reads the change against these contracts. No test and no lint rule holds them. `.agents/rules/review-contracts.md` says what an entry is and how it is judged.

## Cleanup wiring

- The production composition passes the input-source language reader to the
  pipeline.
- The input-source reader takes the copied keyboard input source as retained
  and its language property as unretained. No test reaches the input-source
  service, so only a live run proves this.
- The personalization database passphrase derives from this Mac's hardware
  identity, never from a literal shared by all installs.
- The Keychain presence check runs an attributes-only query for one match and
  treats success as present. The composition computes the first-run steps and
  takes key presence from the state it is handed.
- Nothing before the hotkey starts reads the Keychain secret, so the pipeline
  works without a key and no Keychain prompt races the key tap.
- Model-scope events fire only after the hotkey monitor started, inside the
  success path, never on the failure path. The status item exists and the store
  effects start before the pipeline starts.
- The scope fetcher logs exactly five fixed events: a successful fetch with its
  count, and four failures (missing key, offline, API error, malformed answer).
- The packaged app looks for the named SlovoCore resource bundle under the app's
  resource root first. It falls back to the linked bundle, and returns nil when
  neither exists.
- Key presence in the store has three writes, each read from the app-owned key
  provider: the launch seed in `AppDelegate.init`, the write in `startPipeline`
  before `AppComposition.makeLive` builds the composition, and the helper that
  ends every key save or removal. The delegate's live default provider is the
  Keychain provider, `makeLive` receives that same provider, and the composition
  exposes none.
- Each cleanup, check and pronunciation request gets one network session of its own,
  which is invalidated when the request ends, however it ends.
- The app reads the OpenRouter key only from the Keychain. Only the benchmark
  tool reads it from the environment.
- The `changes` job of `.github/workflows/cleanup-benchmark.yml` lists every file
  whose content reaches the prompt of a first cleanup attempt: the prompt builder, the
  examples, the vocabulary hint search and the language names. A change that makes another
  file reach that prompt adds that file to the list in the same change. The benchmark
  builds its route without a check, so the check's files are not on the list. Its terms
  carry no pronunciation, so the file that writes one in Latin letters is not either.

## At most once

Each entry below has exactly one site. Zero sites is as much a defect as two. For the first, an ast-grep rule bans a site outside the one allowed place: `Lint/rules/personalization-database-opened-once.yml`. The first entry holds the count. No rule bans a second site of the second.

- The personalization database opens at one site, once per launch. The opener is
  declared once and called once, and the pipeline build, the pipeline start and
  Settings never call it.
- The model-scope fetch has one call site, in the target closure that the store's
  fetch subscriber runs. The composition and the app wire the failure observer,
  and the failure feed writes no config.

This file describes what the cleanup code under `Sources/SlovoCore/Cleaner/`, `Sources/SlovoCore/Personalization/` and `Sources/SlovoCore/Hints/`, and `.github/workflows/cleanup-benchmark.yml` must do. A change that alters a contract edits its entry in the same change. A change that breaks an entry without editing it is a finding.
