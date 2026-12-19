---
description: Contracts of the updater and its menu row.
paths:
  - "Sources/SlovoCore/Update/**"
  - "Sources/SlovoCore/MenuBar/UpdateRowItem.swift"
  - "Sources/SlovoCore/Store/AppState.swift"
  - "Sources/slovo/UpdaterCoordinator.swift"
  - "Sources/slovo/AppDelegate+UpdateMenu.swift"
  - "Sources/slovo/Settings/GeneralSettingsPane.swift"
  - "Sources/slovo/DictationMenuBuilder.swift"
globs:
  - "Sources/SlovoCore/Update/**"
  - "Sources/SlovoCore/MenuBar/UpdateRowItem.swift"
  - "Sources/SlovoCore/Store/AppState.swift"
  - "Sources/slovo/UpdaterCoordinator.swift"
  - "Sources/slovo/AppDelegate+UpdateMenu.swift"
  - "Sources/slovo/Settings/GeneralSettingsPane.swift"
  - "Sources/slovo/DictationMenuBuilder.swift"
---

# Contracts: the updater and its menu row

Every reviewer of a change that touches the listed paths reads the change against these contracts. No test and no lint rule holds them. `.agents/rules/review-contracts.md` says what an entry is and how it is judged.

## Updates

- The Check for Updates menu action calls the update coordinator's manual check.
- The manual check runs the silent background check, only when the updater can
  check, and shows Checking at once.
- The check row acts only while the updater can check. A KVO observation writes
  that answer into the state.
- A failed check or download keeps the failed row until the next check starts. A
  no-update abort and a cancelled download are not failures.
- The app builds one updater directly. It uses no stock updater controller, no
  legacy updater class and no check that shows an alert.
- The saved Automatically Install Updates choice is applied before the updater
  starts, so a user who chose Off gets no first check.
- The install-on-quit answer is yes, and the handler the updater passes is kept
  for the Restart click.
- The updater delegate opts into gentle reminders, answers no to the stock
  scheduled-update alert and never prompts for check permission.
- The dictation dropdown has its own menu delegate, so the update row re-syncs on
  each open.
- The update row is one persistent menu item that is changed in place. The
  renderer builds no menu items, and the menu-open re-sync renders the row from
  state.
- Settings, General has the Automatically Install Updates switch, bound to the
  store.

## At most once

This entry has exactly one site. Zero sites is as much a defect as two. An ast-grep rule bans a second site: `Lint/rules/single-relaunch-call-site.yml`. The entry holds the count.

- The app calls the install-and-relaunch action from exactly one place. Zero
  calls would leave no Restart path.

This file describes what the update code under `Sources/SlovoCore/Update/` and the updater files of `Sources/slovo/` must do. A change that alters a contract edits its entry in the same change. A change that breaks an entry without editing it is a finding.
