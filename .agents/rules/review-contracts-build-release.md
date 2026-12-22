---
description: Contracts of packaging, the plists, the release and benchmark workflows, the notices and the package manifest.
paths:
  - "Package.swift"
  - "Resources/**"
  - "slovo.entitlements"
  - "Scripts/**"
  - ".github/workflows/**"
  - "cliff.toml"
  - "CHANGELOG.md"
  - "THIRD-PARTY-NOTICES.md"
  - ".swiftlint.yml"
  - "README.md"
  - "CONTRIBUTING.md"
  - "docs/development.md"
  - "Sources/slovo/main.swift"
  - "Sources/slovo/AppMainMenu.swift"
  - "Sources/slovo/AppComposition.swift"
globs:
  - "Package.swift"
  - "Resources/**"
  - "slovo.entitlements"
  - "Scripts/**"
  - ".github/workflows/**"
  - "cliff.toml"
  - "CHANGELOG.md"
  - "THIRD-PARTY-NOTICES.md"
  - ".swiftlint.yml"
  - "README.md"
  - "CONTRIBUTING.md"
  - "docs/development.md"
  - "Sources/slovo/main.swift"
  - "Sources/slovo/AppMainMenu.swift"
  - "Sources/slovo/AppComposition.swift"
---

# Contracts: packaging, release, notices and the package manifest

Every reviewer of a change that touches the listed paths reads the change against these contracts. No test and no lint rule holds them. `.agents/rules/review-contracts.md` says what an entry is and how it is judged.

## Packaging and plist

- The app starts as an accessory menu-bar app. It has an Edit menu with paste
  and select all, and its status item draws an image, never a title string.
- The production composition builds the real adapters, except the injector, which
  the app hands in, and is seeded from the state it is handed, never from a config reload. The recorder starts from the
  stored microphone choice, and each composition preloads the speech model it was
  handed. Launch starts the pipeline, and the sequencer hands the down, up and
  cancel edges to the orchestrator.
- `Resources/Info.plist` marks the app as a menu-bar agent. It carries the
  identifier `com.slovo.app`, the executable `slovo`, the principal class
  `NSApplication` and a microphone usage description.
- The macOS floor stamp agrees across `Resources/Info.plist`, `Package.swift`,
  `Scripts/app-bundle.sh`, the platform badge in `README.md`, and the
  requirements lines of `README.md`, `CONTRIBUTING.md` and `docs/development.md`.
- `slovo.entitlements` allows audio input and sets no app sandbox.
- `Scripts/build_and_run.sh` under verify checks that the staged app's prompt
  examples folder equals the source folder, since a missing or partial folder
  would ship a cleanup prompt without its examples.
- `Scripts/sign-and-notarize.sh` signs with the hardened runtime and
  `slovo.entitlements`, and it notarizes through the notary tool. It passes the
  cache, config and security paths and `--disable-automatic-resolution` to Swift.
  Neither it nor `Scripts/app-bundle.sh` runs `rm -rf`.
- `Scripts/app-bundle.sh` finds the SQLCipher framework through a discovery
  function and hardcodes no path to it.
- Only the app target links Sparkle, with the framework rpath. The SlovoCore
  target stays Sparkle-free, and `Package.swift` links the Sparkle product from
  exactly one target.
- No packaging script signs with `--deep`. The flag appears only on verification
  lines in `Scripts/sign-and-notarize.sh`, `Scripts/build_and_run.sh` and
  `Scripts/app-bundle.sh`.
- The dev launcher stages and signs through the shared bundle steps in
  `Scripts/app-bundle.sh`. `Scripts/build_and_run.sh` stages the bundle before it
  signs, and signs the frameworks before the app.
- `Resources/Info.plist` carries the Sparkle feed URL, the public EdDSA key,
  automatic checks and install, an hourly check interval,
  verify-before-extraction, and `SUAllowsAutomaticUpdates`, so a manual check
  downloads the update even with Automatically Install Updates off
  (`SPUUpdaterSettings.m` and `SPUUpdater.m`, Sparkle 2.10.1). The public key
  never changes by accident, since a swap orphans every installed copy.
- `Scripts/diagnose.sh` runs the cleanup benchmark smoke script as its own stage.
  `Scripts/check-cleanup-benchmark-cli.sh` runs the built executable with the
  pass-through provider and one repetition, and sets no scratch path.

## Release automation

- The publish job in `.github/workflows/release.yml` runs on a macOS runner,
  since the stamping script uses PlistBuddy and plutil.
- `CHANGELOG.md` starts with the header text that `cliff.toml` strips, so a
  release does not write the header twice.
- `Resources/Info.plist` carries no `SlovoDevBuild` key.
- `Scripts/build_and_run.sh` writes the `SlovoDevBuild` marker into the staged
  plist copy only. That is the key's one write site.
- `Scripts/sign-and-notarize.sh`, `Scripts/app-bundle.sh` and
  `.github/workflows/release.yml` never mention the `SlovoDevBuild` marker.
- In `.github/workflows/cleanup-benchmark.yml`, the job that reads the OpenRouter
  key holds no deploy key and no write token. Only the `record` job names the
  `release-push` environment and holds `contents: write` and `pull-requests: write`.
- A degradation or a stale baseline ends the `benchmark` job green with its
  `outcome` set in the style's `outcome.txt`, which its artifact carries. A real
  error, a refused push or a refused pull-request creation turns the run red. No step of the
  workflow sets `continue-on-error`. The record commit is made only while `main`'s
  tip is the commit the run started from.
- The `benchmark` matrix sets `fail-fast: false`, so a failed style cancels no
  other style's paid run. `record` reads every style of the matrix and fails when a
  style's outcome file is missing, so no style is committed alone.
- The headers `chore(benchmark): record the cleanup baseline for …`,
  `chore(benchmark): re-record the cleanup baseline for …` and
  `chore(benchmark): accept the degraded cleanup baseline for …` are
  not release headers, so `decide` finds nothing to release, and they carry no skip
  token, so their push runs trunk verification.

## Notices

- `THIRD-PARTY-NOTICES.md` carries the copyright and permission notice of every
  bundled component and of the project, in each component's own words.
- Every external package that the app target links has a section in
  `THIRD-PARTY-NOTICES.md`. Tooling-only packages are exempt, and the file
  discloses them.

## Package manifest and lint configuration

- `Package.swift` depends on the argmax package and links the WhisperKit product
  into SlovoCore.
- Every Swift target in `Package.swift` uses the strict Swift settings.
- `Package.swift` pins SwiftLint by exact version. `Scripts/lint.sh` runs it
  through the package plugin in strict mode, with network access off, and never
  skips it when it is missing. `.swiftlint.yml` sets strict mode, opts in to every
  rule, enables every analyzer rule and turns off update checks.
- `.swiftlint.yml` never disables the concurrency-annotation rule or the
  unused-import rule, in any YAML spelling.
- Only the `CleanupBenchmark` library target links the vendored fuzzy target
  `CleanupBenchmarkFuzz`, and the app target links no judge dependency.
  `Package.swift` lists the fuzzy target as a dependency of no other target.

This file describes what `Package.swift`, `Resources/Info.plist`, `slovo.entitlements`, the scripts under `Scripts/`, the workflows under `.github/workflows/`, `cliff.toml` and `.swiftlint.yml` must do. A change that alters a contract edits its entry in the same change. A change that breaks an entry without editing it is a finding.
