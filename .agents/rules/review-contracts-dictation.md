---
description: Contracts of the hotkey and dictation path, speech recognition, audio capture and sound cues.
paths:
  - "Sources/SlovoCore/Hotkey/**"
  - "Sources/SlovoCore/FSM/**"
  - "Sources/SlovoCore/Orchestrator*.swift"
  - "Sources/SlovoCore/Permissions/**"
  - "Sources/SlovoCore/Onboarding/**"
  - "Sources/SlovoCore/ASR/**"
  - "Sources/SlovoCore/Audio/**"
  - "Sources/SlovoCore/Injection/**"
  - "Sources/SlovoCore/Resources/AudioCues/**"
  - "Package.resolved"
  - "Sources/slovo/main.swift"
  - "Sources/slovo/AppComposition.swift"
  - "Sources/slovo/AppDelegate.swift"
  - "Sources/slovo/AppDelegate+ModelGate.swift"
  - "Sources/slovo/AppDelegate+SoundCues.swift"
  - "Sources/slovo/AppDelegate+OutputMute.swift"
  - "Sources/slovo/AppDelegate+InputDevice.swift"
  - "Sources/slovo/AppDelegate+KeyboardAccess.swift"
  - "Scripts/build_and_run.sh"
  - "THIRD-PARTY-NOTICES.md"
  - "Sources/SlovoCore/MenuBar/RestingGlyph.swift"
  - "README.md"
  - "Sources/slovo/Settings/GeneralSettingsPane.swift"
  - "Sources/slovo/AppDelegate+Glyph.swift"
  - "Sources/SlovoCore/Store/AppStoreEffects.swift"
globs:
  - "Sources/SlovoCore/Hotkey/**"
  - "Sources/SlovoCore/FSM/**"
  - "Sources/SlovoCore/Orchestrator*.swift"
  - "Sources/SlovoCore/Permissions/**"
  - "Sources/SlovoCore/Onboarding/**"
  - "Sources/SlovoCore/ASR/**"
  - "Sources/SlovoCore/Audio/**"
  - "Sources/SlovoCore/Injection/**"
  - "Sources/SlovoCore/Resources/AudioCues/**"
  - "Package.resolved"
  - "Sources/slovo/main.swift"
  - "Sources/slovo/AppComposition.swift"
  - "Sources/slovo/AppDelegate.swift"
  - "Sources/slovo/AppDelegate+ModelGate.swift"
  - "Sources/slovo/AppDelegate+SoundCues.swift"
  - "Sources/slovo/AppDelegate+OutputMute.swift"
  - "Sources/slovo/AppDelegate+InputDevice.swift"
  - "Sources/slovo/AppDelegate+KeyboardAccess.swift"
  - "Scripts/build_and_run.sh"
  - "THIRD-PARTY-NOTICES.md"
  - "Sources/SlovoCore/MenuBar/RestingGlyph.swift"
  - "README.md"
  - "Sources/slovo/Settings/GeneralSettingsPane.swift"
  - "Sources/slovo/AppDelegate+Glyph.swift"
  - "Sources/SlovoCore/Store/AppStoreEffects.swift"
---

# Contracts: hotkey, dictation, recognition, audio and sound cues

Every reviewer of a change that touches the listed paths reads the change against these contracts. No test and no lint rule holds them. `.agents/rules/review-contracts.md` says what an entry is and how it is judged.

## Hotkey and dictation path

- First run asks macOS for nothing by itself. The setup menu has a request row for
  the microphone and for Accessibility, each only while it is missing. Choosing a
  row asks macOS. The answer "granted" retries the setup, and any other opens the
  System Settings pane.
- A hotkey tap that fails to start shows the hotkey recovery menu. Its request row
  is the only place that asks for Input Monitoring.
- Every key edge reaches the dictation orchestrator through one ordered
  sequencer. No edge runs on its own task, so a quick press and release cannot
  swap places.
- Retry Setup while a rebuild still runs starts no second rebuild. The new
  rebuild waits for the old key sequencer to finish.
- A press made while the previous dictation is processing is refused before the
  app marks any session active. Its release then has nothing to stop. One check
  reads the stamp that marks such a press.
- A press made while the dictation gate is closed opens no microphone and starts
  no session. The check comes before any session starts.
- The release of a refused press does nothing, so it cannot overwrite the
  loading glyph.
- The recording glyph comes from one path that takes the hold's phase and reads
  the live cleanup setting once. The key-down arm and the translate-latch arm
  both paint through it, and neither reads the cleanup setting itself. A
  translate key joining mid-hold and a cleanup switch changed mid-hold each repaint
  the glyph, and raw wins over translate.
- During a dictation every repaint of the glyph goes through
  `RestingGlyph.derive`. A failure flash, or a notice that ended the dictation,
  owns the glyph; otherwise the glyph shows the hold's phase. The key-down,
  key-up and translate-latch arms set the live dictation and repaint through it.
- The dictation gate opens only when the model load finished successfully and the
  request for macOS's list of audio components has returned, and only for the
  composition that is still current. The composition exposes both as one task the
  dictation gate awaits. That request waits without a timeout (`AGENTS.md`,
  "Product intent — how the app must work"), so it runs on its own queue, never on
  the main actor or the cooperative pool.
- Showing the setup menu clears the loading pulse, whether inherited or the
  composition's own. No key tap runs behind that menu, so nothing else would clear
  it.
- The key monitor is built from the saved key configuration, the push-to-talk
  key and the translate key, never from a literal.
- The key tap observes key-down events, so a key combination interrupts a hold
  on a modifier alone.
- The tap callback never enables the tap. When macOS disables it, the callback
  releases an open hold and reports the disable to the app. Only the app enables the
  tap again, after it read the Accessibility permission. Without the permission it
  removes the tap and shows the setup menu.
- That check runs on each disable, on macOS's two permission notices and when the
  app becomes active, never on a timer. It does nothing while a setup or recovery
  menu is in use or a rebuild runs.
- The Accessibility permission counts as granted only when macOS says so and a
  throwaway active tap can be created. The start, the setup menu, the permission
  request and the check take this one answer. The throwaway tap sits at the tail,
  matches no real event and is invalidated at once.
- When the key tap is disabled or removed during a hold, the stop the app
  synthesizes carries the mode of that hold. A translate dictation is not downgraded
  to plain.
- The monitor's `stop()` returns after the tap thread ended, and no key edge follows
  its return.
- A key-down that is not the trigger reports only that a key went down. The
  modifier-change case reads the key code to detect the trigger key.
- The copied clipboard comes back only once the focused field's caret sits right
  after the inserted text, or 3 s after ⌘V. The reader reads three attributes only,
  the application's role, the focused element and its selected range, never the
  text. It sets nothing in another app but its own messaging timeout, and runs its
  Accessibility calls on its own serial queue, never on the main actor or the
  cooperative pool.
- A dictation ends once ⌘V is posted. The injector's pending task waits and then
  takes the slot, and the next insertion awaits that task before its snapshot.
- Quitting takes the pending restore: `applicationWillTerminate` calls the
  injector's synchronous take, which closes the slot, so an insertion that starts
  its lock acquisition later touches nothing. The delegate implements no
  `applicationShouldTerminate`.

## Speech recognition and audio capture

- Speech models download into a base under Application Support. The shared speech
  model builds the WhisperKit transcriber, and the engine's load takes its
  configurations from helpers that require that base.
- No request to Hugging Face carries the user's token. `Sources/slovo/main.swift`
  removes the variables the speech library reads it from before any other statement.
  A change that updates that library checks where the new version looks for a token.
- A speech session decodes with the loaded model's tokenizer and the session's own
  language.
- The live recognition session connects the audio bridge, the loop-exit signal,
  the tail planner, the terminal-hallucination guard and the tail decode. No test
  can build it without a real model engine.
- At key-up the live session stops the live loop, cancels its task and only then
  waits for it, so the pass in flight is interrupted. Every plan that returns
  text runs a final decode, so no text comes from an interrupted pass.
- At key-up the recorder delivers the buffer being filled whole, then stops, and a
  deadline bounds that wait. A cancel, a failed begin and a new start stop the
  capture at once.
- A late microphone callback from a stopped session is rejected. Each tap
  callback carries its session's token, and teardown rejects a stale token before
  it clears the session.
- The recorder assigns a chosen device first. It then reads the node's input
  format, validates it before it installs the tap, and taps with that input
  format.
- The recorder reads the stereo channel pair of the device the capture uses. On
  the default path that device comes from the default-input read, not from the
  audio unit.

## Sound cues

- One Sound Cues preference in the store drives the General pane, the menu toggle
  and the cue controller before the next dictation starts. Only the composition
  owns the controller's initial value. The orchestrator holds no cue preference.
- The cue controller creates a system sound id, plays it as an alert sound with a
  completion, and disposes it.
- A failed mute is reported at once and the hold records on. A failed restore is
  reported after its transition's other effects, so its Error follows End and a
  cancel plays none. A device with no mute or volume lever reports nothing. Slovo
  keeps a failed restore and tries it again at the next dictation's mute step and
  restore step, until one succeeds.
- The cue sound files, their packaging checks, their license notice and the
  README feature line stay in step. `Scripts/build_and_run.sh` checks each
  packaged cue file under verify. `THIRD-PARTY-NOTICES.md` keeps the CC0
  attribution, the source files and the conversion recipe. `README.md` lists
  Sound Cues as a feature and says cue loudness follows the system alert volume.

## At most once

Each entry below has exactly one site. Zero sites is as much a defect as two. No ast-grep rule bans a second site, so these entries hold the count.

- The app builds one injector for the process and hands it to every
  composition, so a rebuild neither loses the restore a dictation left pending
  nor starts a second injector that does not know of it.
- The app builds one speech model for the process and injects it into every
  composition. A composition builds no engine of its own, so a rebuild never
  starts a second download of the same model.
- The app reconfigures the running key tap from one call site, with the value
  the store's subscriber hands the hotkey target. Every key setting applies in
  place without a rebuild.

This file describes what the product code under `Sources/SlovoCore/Hotkey/`, `Sources/SlovoCore/Orchestrator.swift`, `Sources/SlovoCore/ASR/`, `Sources/SlovoCore/Audio/`, `Sources/SlovoCore/Injection/` and `main.swift` and the composition and delegate files of `Sources/slovo/` must do. A change that alters a contract edits its entry in the same change. A change that breaks an entry without editing it is a finding.
