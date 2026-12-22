---
description: Contracts of the menu, the glyph, the status item and the Settings panes, key removal and About included.
paths:
  - "Sources/slovo/**"
  - "Sources/SlovoCore/MenuBar/**"
  - "Sources/SlovoCore/About/**"
  - "Sources/SlovoCore/Store/**"
  - "Sources/SlovoCore/Config/**"
  - "Sources/SlovoCore/Hotkey/FnKeyAssignment.swift"
  - "Sources/SlovoCore/Audio/InputDeviceChoice.swift"
  - "Sources/SlovoCore/Audio/OutputMuteAvailability.swift"
  - "Sources/SlovoCore/Cleaner/KeychainOpenRouterKeyProvider.swift"
globs:
  - "Sources/slovo/**"
  - "Sources/SlovoCore/MenuBar/**"
  - "Sources/SlovoCore/About/**"
  - "Sources/SlovoCore/Store/**"
  - "Sources/SlovoCore/Config/**"
  - "Sources/SlovoCore/Hotkey/FnKeyAssignment.swift"
  - "Sources/SlovoCore/Audio/InputDeviceChoice.swift"
  - "Sources/SlovoCore/Audio/OutputMuteAvailability.swift"
  - "Sources/SlovoCore/Cleaner/KeychainOpenRouterKeyProvider.swift"
---

# Contracts: menu, glyph, status item and Settings

Every reviewer of a change that touches the listed paths reads the change against these contracts. No test and no lint rule holds them. `.agents/rules/review-contracts.md` says what an entry is and how it is judged.

## Menu and glyph

- Each menu open re-reads the fn-key assignment, the default output device and
  the input devices into the app state. The menu then shows what System Settings
  says now.
- The fn-key verdict reaches the menu only through the app state. The launch
  seed and the menu-open re-read take it from the reader, and the menu build
  passes the state's value. No code writes it as a literal.
- A transient status and a brief failure glyph clear themselves and never become
  the status line. Key-up and a silent cancel both stop, drain the pipeline, then
  settle to idle. Settling repaints the resting glyph and returns the line to the
  hold hint, unless the line on screen is a persistent notice or a brief one whose
  flash still shows.
- Between rebuilds, the status, keyboard control request, fn and update rows,
  the mute item and the Microphone submenu follow the app state through
  listeners. The request row shows only while the status line says keyboard
  control is denied. A rebuild writes them from the committed state, with the
  same renderers. One renderer writes the status row's title.
- The menu in use follows the app mode in the state. Onboarding, hotkey recovery,
  a refresh and Retry Setup each write the mode, so a setting changed during
  onboarding rebuilds the setup menu. The status item keeps one menu object, and
  each build refills it, so a menu being opened shows the mode its open found.
- Changing Mute Audio While Dictating applies to the next dictation without rebuilding
  the pipeline. The toggle only flips the stored setting, and the menu builder
  takes its flag from its input.
- The mute item is disabled, with the reason as its tooltip, where macOS can set
  neither mute nor volume. Launch registers a listener for the default output
  device, the listener writes the state, and each rebuild renders the
  availability onto the new item.
- The Microphone submenu lists the present devices, checks the chosen one and
  follows device changes. Launch reads the devices once. A rebuild renders the
  choice onto the new item, and a row writes the saved choice.
- A brief glyph reset that a newer flash superseded does nothing when its delay
  ends. The live reset always clears the brief-status state and repaints
  through the resting decision, which during a dictation gives the glyph back to
  the hold unless a notice that ended it holds the glyph.
- An empty result flashes the brief failure glyph and returns before any status
  line is written. That branch writes no status text.
- A brief flash sets the brief-status state, so settling to idle does not wipe
  it. It paints the failure glyph and schedules its own clear.
- Every glyph paints through the core glyph renderer, in the tint the core gives
  that glyph: red for the failure glyph, normal for any other.
- Every notice the pipeline reports is a failure. The line of a loading speech
  model is not a notice, so it can flash no glyph and queue no Error cue.
- A brief red flash never resets the line of a persistent failure to the idle
  hint. Its reset reads the line on screen, not the flash's own status.
- The menu model lists every row once from one input, the update row included, and
  the builder turns one item into one row. It takes every value from that input,
  never from the store. The rows that follow live state are written from the state
  the build is given, by the renderers their listeners call. No build asks the
  fn-key reader or the updater coordinator, so the menu cannot show a value that
  bypasses the app state.
- The resting-glyph painter reads the update indication from the store and
  picks the glyph through the core projection.
- Every updater event repaints the resting glyph, once and under no condition,
  so a later event overwrites a failed Restart's red flash. The core glyph logic
  decides whether the repaint may run over a live dictation.
- `Add Vocabulary…` is disabled while the vocabulary is unavailable. Its flag
  comes from the menu input.
- A failed vocabulary edit, an Open at Login that is turned on and does not read
  back as on, and an open of the notices file or a System Settings pane that fails
  flash the user-action failure glyph.

## Settings panes

- The Cleanup pane subscribes to the app store and reads cleanup availability
  from it, so it repaints on store writes.
- The Clean Up Dictation switch is disabled while the state says the toggle
  cannot change. It carries its title and its status line.
- The Cleanup status text comes from the cleanup availability, never from a
  string in the pane.
- Exactly one section carries the availability gate: the Cleanup section. The
  model row sits inside it and reads no key state itself, so it grays with no
  key like writing style and translate.
- Each pane control writes through the store's bindings, and an action with an
  effect outside the store goes through the settings actions seam. Only a user
  action writes the cleanup model: the picker and the custom model button. The
  Cleanup pane renders the state's model selection and derives none of its own.
- The General pane re-reads Open at Login each time it appears, each time a Slovo
  window becomes key and after every change, since the setting can change outside
  Slovo while the window is closed or open. A reopened window makes no pane appear
  again.
- The General mute switch is disabled, with the reason in its row, where macOS
  can set neither mute nor volume.
- The Microphone picker lists the present devices and an absent chosen device,
  names the fallback, and writes the choice to the store.
- Each key picker shows the other picker's key as a disabled row, so the two
  cannot select the same key.
- The translate row shows the main key plus the dropdown only while the
  translate key is additional.
- The Cleanup pane's translate caption names the configured keys and the right
  gesture for an additional and a standalone translate key.
- The Vocabulary pane has a selectable list with a visible minus control. The
  control removes the selection and is disabled while nothing is selected. The
  pane re-reads the table each time it appears and each time a Slovo window becomes
  key.
  While the vocabulary is unavailable, the pane says so in place of the empty
  state and disables both controls.
- The Settings window activates the app before it shows, so it does not open
  behind other apps. The opener uses no Settings link route.
- The menu's add-key item shows the key window, and the window's Save routes
  through the app's key-save path.
- The main menu, which a menu-bar app never shows, carries the shortcuts of Slovo's
  windows: Close, Undo, Redo, Cut, Copy, Paste, Select All and Quit.
- The text entry window builds a fresh view on every show, so no stale text
  lingers. Its secure field takes focus when the window opens.
- In the text entry window, Confirm sends the trimmed text to the confirm action.
  Cancel and Esc close the window without confirming, and empty text cannot be
  confirmed. The app activates before the window shows.
- Confirming closes the text entry window, so a window holding the entered secret
  does not linger and a second save is impossible.
- The Cleanup pane has a translation language picker built from the
  recognition-language catalog, with no Auto row, bound to the store.
- About Slovo opens Settings on the About pane. Settings opens the last pane,
  which a toolbar observation records in the store. Only the open that builds the
  window switches by pane. A later open switches as a toolbar click does.

## Key removal

- The Remove Key button shows only while a key is saved, and key presence alone
  gates it, from one render site. It has the destructive role and asks for
  confirmation inside the Settings window.
- The pane decides whether a key is saved from the observed cleanup availability.
  It never uses the key provider, a state field or a local copy.
- The Remove Key button only raises the confirmation. Nothing is removed before
  the user confirms, and the dialog's confirm action is the only removal call in
  the row.
- The pane removes the key through the settings actions seam. It never calls the
  key provider or the Keychain.
- A failed key save or removal flashes the failure glyph and applies no scope
  event. Key presence is read back after the failure as after a success.
- The four Remove Key strings read exactly: the button "Remove Key…", the dialog
  title "Remove the OpenRouter API key?", the confirm action "Remove Key", and the
  message "Cleanup will turn off until you add a key again."
- The real key removal calls the Keychain delete, and removing an absent key
  counts as success.

## Status item

- At launch the app writes the preferred menu-bar position through the injected
  defaults before it creates the status item.
- The status item's autosave name is the constant the position seed is keyed on,
  never a string literal.
- To VoiceOver the status item is labelled "Slovo" in every state, and its value is
  the first row of the menu in use, from the launch on.

## About pane

- The About pane observes the store, so its keycaps follow a key change. It reads
  the version, the build number and the dev-build marker from the bundle.
- The About pane shows the Slovo glyph, the version line and both configured keys
  as keycaps. The keys come from the configuration, never from literals.
- The About pane has an Acknowledgements action that opens the bundled
  third-party notices file.

## At most once

This entry has exactly one site. Zero sites is as much a defect as two. An ast-grep rule bans a second site: `Lint/rules/config-loaded-once-never-saved.yml`. The entry holds the count.

- The app reads the saved config exactly once, to seed the store. Only the
  store's persistence subscriber saves it.

This file describes what the app target under `Sources/slovo/` and the menu, store, config and about code of `Sources/SlovoCore/` must do. A change that alters a contract edits its entry in the same change. A change that breaks an entry without editing it is a finding.
