---
description: How a review contract is written and judged; the contracts are in the review-contracts-* files.
paths:
  - "Sources/SlovoCore/Hotkey/**"
  - "Sources/SlovoCore/FSM/**"
  - "Sources/SlovoCore/Orchestrator*.swift"
  - "Sources/SlovoCore/Permissions/**"
  - "Sources/SlovoCore/Onboarding/**"
  - "Sources/SlovoCore/ASR/**"
  - "Sources/SlovoCore/Audio/**"
  - "Sources/SlovoCore/Resources/AudioCues/**"
  - "Sources/slovo/AppComposition.swift"
  - "Sources/slovo/AppDelegate.swift"
  - "Sources/slovo/AppDelegate+ModelGate.swift"
  - "Sources/slovo/AppDelegate+SoundCues.swift"
  - "Sources/slovo/AppDelegate+OutputMute.swift"
  - "Sources/slovo/AppDelegate+InputDevice.swift"
  - "Scripts/build_and_run.sh"
  - "THIRD-PARTY-NOTICES.md"
  - "Sources/SlovoCore/MenuBar/RestingGlyph.swift"
  - "README.md"
  - "Sources/slovo/Settings/GeneralSettingsPane.swift"
  - "Sources/slovo/AppDelegate+Glyph.swift"
  - "Sources/SlovoCore/Store/AppStoreEffects.swift"
  - "Sources/slovo/**"
  - "Sources/SlovoCore/MenuBar/**"
  - "Sources/SlovoCore/About/**"
  - "Sources/SlovoCore/Store/**"
  - "Sources/SlovoCore/Config/**"
  - "Sources/SlovoCore/Hotkey/FnKeyAssignment.swift"
  - "Sources/SlovoCore/Audio/InputDeviceChoice.swift"
  - "Sources/SlovoCore/Audio/OutputMuteAvailability.swift"
  - "Sources/SlovoCore/Cleaner/KeychainOpenRouterKeyProvider.swift"
  - "Sources/SlovoCore/Update/**"
  - "Sources/SlovoCore/MenuBar/UpdateRowItem.swift"
  - "Sources/SlovoCore/Store/AppState.swift"
  - "Sources/slovo/UpdaterCoordinator.swift"
  - "Sources/slovo/AppDelegate+UpdateMenu.swift"
  - "Sources/slovo/DictationMenuBuilder.swift"
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/Storage/**"
  - "Sources/SlovoCore/Composition/**"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Sources/SlovoCore/SlovoCoreResourceBundle.swift"
  - "Sources/SlovoCore/VisibleText.swift"
  - "Sources/slovo/AppDelegate+CleanupScope.swift"
  - "Sources/slovo/AppDelegate+Store.swift"
  - ".github/workflows/cleanup-benchmark.yml"
  - "Tools/cleanup-benchmark/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
  - "Package.swift"
  - "Resources/**"
  - "slovo.entitlements"
  - "Scripts/**"
  - ".github/workflows/**"
  - "cliff.toml"
  - "CHANGELOG.md"
  - ".swiftlint.yml"
  - "CONTRIBUTING.md"
  - "docs/development.md"
  - "Sources/slovo/main.swift"
  - "Sources/slovo/AppMainMenu.swift"
globs:
  - "Sources/SlovoCore/Hotkey/**"
  - "Sources/SlovoCore/FSM/**"
  - "Sources/SlovoCore/Orchestrator*.swift"
  - "Sources/SlovoCore/Permissions/**"
  - "Sources/SlovoCore/Onboarding/**"
  - "Sources/SlovoCore/ASR/**"
  - "Sources/SlovoCore/Audio/**"
  - "Sources/SlovoCore/Resources/AudioCues/**"
  - "Sources/slovo/AppComposition.swift"
  - "Sources/slovo/AppDelegate.swift"
  - "Sources/slovo/AppDelegate+ModelGate.swift"
  - "Sources/slovo/AppDelegate+SoundCues.swift"
  - "Sources/slovo/AppDelegate+OutputMute.swift"
  - "Sources/slovo/AppDelegate+InputDevice.swift"
  - "Scripts/build_and_run.sh"
  - "THIRD-PARTY-NOTICES.md"
  - "Sources/SlovoCore/MenuBar/RestingGlyph.swift"
  - "README.md"
  - "Sources/slovo/Settings/GeneralSettingsPane.swift"
  - "Sources/slovo/AppDelegate+Glyph.swift"
  - "Sources/SlovoCore/Store/AppStoreEffects.swift"
  - "Sources/slovo/**"
  - "Sources/SlovoCore/MenuBar/**"
  - "Sources/SlovoCore/About/**"
  - "Sources/SlovoCore/Store/**"
  - "Sources/SlovoCore/Config/**"
  - "Sources/SlovoCore/Hotkey/FnKeyAssignment.swift"
  - "Sources/SlovoCore/Audio/InputDeviceChoice.swift"
  - "Sources/SlovoCore/Audio/OutputMuteAvailability.swift"
  - "Sources/SlovoCore/Cleaner/KeychainOpenRouterKeyProvider.swift"
  - "Sources/SlovoCore/Update/**"
  - "Sources/SlovoCore/MenuBar/UpdateRowItem.swift"
  - "Sources/SlovoCore/Store/AppState.swift"
  - "Sources/slovo/UpdaterCoordinator.swift"
  - "Sources/slovo/AppDelegate+UpdateMenu.swift"
  - "Sources/slovo/DictationMenuBuilder.swift"
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/Storage/**"
  - "Sources/SlovoCore/Composition/**"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Sources/SlovoCore/SlovoCoreResourceBundle.swift"
  - "Sources/SlovoCore/VisibleText.swift"
  - "Sources/slovo/AppDelegate+CleanupScope.swift"
  - "Sources/slovo/AppDelegate+Store.swift"
  - ".github/workflows/cleanup-benchmark.yml"
  - "Tools/cleanup-benchmark/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
  - "Package.swift"
  - "Resources/**"
  - "slovo.entitlements"
  - "Scripts/**"
  - ".github/workflows/**"
  - "cliff.toml"
  - "CHANGELOG.md"
  - ".swiftlint.yml"
  - "CONTRIBUTING.md"
  - "docs/development.md"
  - "Sources/slovo/main.swift"
  - "Sources/slovo/AppMainMenu.swift"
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
