# Changelog

All notable changes to this project are documented here.

The format follows Keep a Changelog, and this project uses Semantic Versioning
once public releases begin.

## [0.46.3] - 2027-01-02

### Fixed

- Keep the user's Hugging Face token out of model downloads (#337)

## [0.46.2] - 2026-12-27

### Fixed

- Send no keyboard language when the layout names none (#334)

## [0.46.1] - 2026-12-26

### Fixed

- Name the target language again after a dictation to translate (#330)

## [0.46.0] - 2026-12-26

### Added

- Weigh how alike vocabulary terms sound and learn how each is said (#329)

## [0.45.0] - 2026-12-26

### Added

- Check every cleanup answer and clean again after a doubtful one (#326)

## [0.44.6] - 2026-12-25

### Fixed

- Update dependency sparkle-project/sparkle to from: "2.11.1" (#302)

## [0.44.5] - 2026-12-25

### Fixed

- Update dependency sqlcipher/grdb.swift to from: "7.12.1" (#283)

## [0.44.4] - 2026-12-25

### Fixed

- Update dependency argmaxinc/argmax-oss-swift to from: "1.2.0" (#301)

## [0.44.3] - 2026-12-22

### Fixed

- Keep Slovo running when an app reports an impossible caret position (#323)

## [0.44.2] - 2026-12-22

### Fixed

- Do not show a recording while macOS keeps the microphone from opening (#321)

## [0.44.1] - 2026-12-22

### Fixed

- Show in the menu, the icon and Settings only what is true now (#320)

## [0.44.0] - 2026-12-22

### Added

- Remove the experimental vocabulary bias (#318)

## [0.43.9] - 2026-12-22

### Fixed

- Offer a new check when a downloaded update fails to install (#317)

## [0.43.8] - 2026-12-22

### Fixed

- Keep dictated text off the clipboard of your other devices (#314)

## [0.43.7] - 2026-12-22

### Fixed

- Handle a failed cleanup in one place and drop unused cleanup settings code (#315)

## [0.43.6] - 2026-12-22

### Fixed

- Let an update that needs an administrator be installed from the menu (#306)

## [0.43.5] - 2026-12-22

### Fixed

- Keep the keyboard working when Accessibility is switched off for Slovo (#312)

## [0.43.4] - 2026-12-22

### Fixed

- Insert the dictated text on Dvorak and Turkish F keyboards (#309)

## [0.43.3] - 2026-12-22

### Fixed

- Insert the spoken text when the cleanup answer broke off (#307)

## [0.43.2] - 2026-12-22

### Fixed

- Keep the last tenth of a second of a dictation (#308)

## [0.43.1] - 2026-12-21

### Fixed

- Finish a manual update check when automatic updates are off (#305)

## [0.43.0] - 2026-12-19

### Added

- Name the Accessibility permission keyboard control and offer it beside its denial (#296)

## [0.42.3] - 2026-12-19

### Fixed

- Remove repeated Swift code and fail lint on new repeats (#295)

## [0.42.2] - 2026-12-19

### Fixed

- Restore the clipboard only after the dictated text lands (#297)

## [0.42.1] - 2026-12-19

### Fixed

- Name the Clean Up Dictation switch in About and General copy (#294)

## [0.42.0] - 2026-12-10

### Added

- Point cleanup at transcript words that sound like a vocabulary term (#289)

## [0.41.2] - 2026-12-09

### Fixed

- Give a long transcript more time for cleanup (#286)

## [0.41.1] - 2026-12-09

### Changed

- Stop waiting for the live recognition pass at key-up (#284)

## [0.41.0] - 2026-12-05

### Added

- Cache the cleanup prompt, drop the spell and grammar hints, and keep cleanup from answering an agent (#279)

## [0.40.1] - 2026-12-02

### Fixed

- Drop the dictated period from the Chat English-pronoun example and address Polish recipients with Państwo (#272)

## [0.40.0] - 2026-11-29

### Added

- Give each writing style its own examples and references and build the cleanup prompt from pieces (#269)

## [0.39.1] - 2026-11-25

### Fixed

- Keep everyday words that match a vocabulary term, and drop Mistral Small 4 (#251)

## [0.39.0] - 2026-11-25

### Added

- Offer MiMo V2.6 Flash for cleanup and drop Gemini and MiniMax (#249)

## [0.38.1] - 2026-11-23

### Fixed

- Test the app shell by running its code (#243)

## [0.38.0] - 2026-11-23

### Added

- Show the failures that were silent and give the app one label style (#240)

## [0.37.13] - 2026-11-23

### Fixed

- Keep the update row's title and give the menu-bar glyph one painter and one readiness state (#237)

## [0.37.12] - 2026-11-23

### Fixed

- Keep the settings a dictation started with and give the orchestrator one entry for key edges (#233)

## [0.37.11] - 2026-11-23

### Fixed

- Insert the spoken text on an unexpected cleaner error and delete dead orchestrator code (#226)

## [0.37.10] - 2026-11-22

### Fixed

- Load the cached speech model offline and keep dictation closed until it loads (#221)

## [0.37.9] - 2026-11-22

### Fixed

- Insert the spoken text when cleanup is empty or runs past 10 seconds (#222)

## [0.37.8] - 2026-11-12

### Fixed

- Keep dictation working when the vocabulary database does not open (#220)

## [0.37.7] - 2026-11-12

### Fixed

- Run the key tap on its own thread and finish a dictation when its key setting changes mid-hold (#219)

## [0.37.6] - 2026-11-12

### Fixed

- Log failed output mute, restore and microphone start with their status (#213)

## [0.37.5] - 2026-11-12

### Fixed

- Keep your other settings when one stored setting cannot be read (#216)

## [0.37.4] - 2026-11-12

### Fixed

- Keep a clipboard copy made right after a dictation, and do not paste when the clipboard write fails (#214)

## [0.37.3] - 2026-11-12

### Fixed

- Update GRDB.swift to 7.12.0, SQLCipher.swift to 4.20.0, Sparkle to 2.10.1, install-action to v2.90.3 (#211)

## [0.37.2] - 2026-10-25

### Fixed

- Stop withholding captured audio across the Start cue and log every cue in clear text (#196)

## [0.37.1] - 2026-10-08

### Fixed

- Pin the git-cliff install action and keep it away from the deploy key (#148)

## [0.37.0] - 2026-10-08

### Added

- Replace Claude Haiku 4.5 with Claude Haiku 5.5 in the cleanup catalog (#147)

## [0.36.0] - 2026-10-07

### Added

- Choose the microphone and capture multi-channel interfaces (#141)

## [0.35.0] - 2026-10-03

### Added

- Move About into the Settings window as its last pane (#132)

## [0.34.0] - 2026-10-03

### Added

- Disable Mute Audio While Dictating on output devices macOS cannot mute (#130)

## [0.33.2] - 2026-10-02

### Fixed

- Keep the status line and menu mode across menu rebuilds (#129)

## [0.33.1] - 2026-10-02

### Fixed

- Settings panes follow changes made elsewhere while open (#127)

## [0.33.0] - 2026-09-27

### Added

- Refresh the model catalog and tighten the prompt (#114)

## [0.32.2] - 2026-09-26

### Fixed

- Take the OpenRouter key only from Settings and show when saving or removing it fails (#109)

## [0.32.1] - 2026-09-26

### Fixed

- Stop declaring an unused Speech Recognition permission (#107)

## [0.32.0] - 2026-09-19

### Added

- Refuse a press made while the previous dictation is processing (#81)

## [0.31.1] - 2026-09-19

### Fixed

- Refresh the release-tooling lockfile, drop dead test scaffolding, correct stale prose (#80)

## [0.31.0] - 2026-09-19

### Added

- One speech model per process, live recognition language, named failures in the log (#78)

## [0.30.2] - 2026-09-05

### Fixed

- Let the build and plugin stages fail, and analyze what SourceKit can read (#42)

## [0.30.1] - 2026-09-05

### Fixed

- Abort a superseded failure-glyph reset instead of clearing the newer glyph (#40)

## [0.30.0] - 2026-08-26

### Added

- Offer only the cleanup models the OpenRouter key can call (#34)

## [0.29.1] - 2026-08-18

### Fixed

- Never execute an instruction-shaped transcript (#29)

## [0.29.0] - 2026-08-14

### Added

- Gate fully silent holds instead of decoding hallucinations (#28)

## [0.28.1] - 2026-08-14

### Fixed

- Retry an empty biased tail decode without bias (#27)

## [0.28.0] - 2026-08-14

### Added

- Encrypt the personalization database at rest with SQLCipher (#26)

## [0.27.0] - 2026-08-14

### Added

- Rank the ASR bias head by observed vocabulary misses (#25)

## [0.26.0] - 2026-08-13

### Added

- Release the macOS 15 support landed in #24

## [0.25.0] - 2026-08-13

### Added

- Cleanup vocabulary correction and experimental ASR vocabulary bias v2 (#23)

## [0.24.2] - 2026-08-12

### Fixed

- Point the OpenRouter referer header at the real repository URL (#22)

## [0.24.1] - 2026-08-10

### Fixed

- Move the update row below both key hints (#20)

## [0.24.0] - 2026-08-10

### Added

- Add on-device grammar findings to the cleanup advisory (#19)

## [0.23.0] - 2026-08-07

### Added

- Configurable translate key (#15)

## [0.22.1] - 2026-08-06

### Fixed

- Update Sparkle to 2.9.5 (security) (#14)

## [0.22.0] - 2026-08-03

### Added

- Show Glagolitic Nash glyph while update awaits restart (#12)

## [0.21.0] - 2026-08-02

### Added

- Optional audio cues for push-to-talk dictation (#11)

## [0.20.0] - 2026-07-30

### Added

- Dev-build marker on the About version line

### Fixed

- Seed preferred status-item position so the icon lands visibly on crowded bars
- Either-side Option trigger, robust fn release edge, fn-conflict menu notice
- Per-side trigger set, drop Control, stop on the trigger's own key code
- Report Preparing Speech Model only when the model actually loads

## [0.19.0] - 2026-07-25

### Added

- Write dictated math expressions in conventional notation
- Add a detached full-benchmark launcher with inspectable state
- Add shared set of language-neutral formula exemplars

## [0.18.0] - 2026-07-25

### Added

- Rework both prompts around a bundled few-shot example catalog

## [0.17.0] - 2026-07-24

### Added

- Break the key-up latency span into attributable marks
- Confirm streamed segments during the hold, decode only the tail
- Shorten the failure-glyph flash to one second

## [0.16.0] - 2026-07-23

### Added

- Always-visible actionable update row with manual check

## [0.15.0] - 2026-07-23

### Added

- Semantic recording-glyph family — Cherv clean, Glagoli raw
- Remove-key button with funnel-routed availability refresh
- No-key cleanup affordances and menu restructure

### Fixed

- Present the keyboard language as the most likely dictation language
- Enforce the token-clean transcript domain at the source
- The cleanup pane observes availability instead of snapshotting
- Latch translate from a pre-held left Control at the start edge
- Intercept an empty transcript before cleanup and injection
- Dedicated add-key window replaces the settings-pane detour

## [0.14.2] - 2026-07-19

### Fixed

- Correct the About copy and set the wordmark in Glagolitic

## [0.14.1] - 2026-07-18

### Fixed

- Clear the update row's stale VoiceOver label outside ready

## [0.14.0] - 2026-07-18

### Added

- Add automatic updates via Sparkle

## [0.13.1] - 2026-07-18

### Fixed

- Place About as the first interactive menu item

## [0.13.0] - 2026-07-18

### Added

- Add About window with quick guide and version

## [0.12.0] - 2026-07-17

### Added

- Mark translate hold with the Pokoji recording glyph

## [0.11.0] - 2026-07-17

### Added

- Translate mode on push-to-talk + Control

## [0.10.0] - 2026-07-17

### Added

- Add menu-bar switch to mute system audio while dictating

### Fixed

- Render the menu-bar failure glyph red
- Run the publish job on macOS for the version stamp

## [0.9.0] - 2026-07-14

### Fixed

- For short dictations where live recognition has produced text but has not yet
  confirmed any prefix, Slovo now rejects an added terminal suffix only when the
  final decode is the exact normalized live result plus anomalous words
  timestamped strictly beyond the recorded audio. Every uncertain case keeps the
  final decode.

## [0.8.0] - 2026-07-13

### Changed

- On-device speech recognition now runs continuously while push-to-talk is held,
  so only the final audio tail remains to finish after key release before cleanup.

### Fixed

- The Add Vocabulary field now receives keyboard focus as soon as its window
  opens, allowing immediate typing without an extra click.

## [0.7.0] - 2026-07-12

### Changed

- GPT-5.6 Luna replaces GPT-5.4 nano as the default cleanup model. Existing
  selections of the retired GPT-5.4 nano catalog entry migrate to the new
  default; custom OpenRouter model ids remain unchanged.
- MiniMax M3 is now available as an additional curated cleanup model.
- The cleanup benchmark reference includes fresh 10-repetition measurements
  for GPT-5.6 Luna and MiniMax M3 over the 31-sample suite.

## [0.6.0] - 2026-07-11

### Added

- **Open at login** — a toggle in Settings → General starts Slovo automatically
  when you sign in (off by default), using the system login-item mechanism
  (`SMAppService`).
- Vocabulary editing in Settings → Vocabulary now has the native macOS ＋ / －
  controls below the list: select a term and click － to remove it, or click ＋
  to add terms. Swipe-to-delete and the Delete key still work.

## [0.5.0] - 2026-07-11

### Added

- The push-to-talk key is now configurable. Keep the default `fn` / Globe key
  or choose a right-hand modifier (⌘, ⌥, ⌃, ⇧) in **Settings → General**;
  a right-hand modifier still works normally on its own, and pressing another
  key mid-hold silently cancels the dictation so the real shortcut fires.
- A native **Settings** window with General, Cleanup, and Vocabulary tabs
  replaces the old modal dialogs — enter your OpenRouter key, pick the
  push-to-talk key and recognition language, choose the cleanup model and
  style, and add or remove vocabulary terms in one place.
- On-device cleanup hints: your active keyboard language and the system spell
  checker are passed to the cleanup model as advisory context to improve short
  or ambiguous phrases. Nothing but transcript text leaves the Mac, and the
  spell-check hints have a toggle in **Settings → Cleanup**.
- The recognition-language picker now offers every language WhisperKit
  supports, sourced directly from the library — a WhisperKit update that adds
  languages surfaces them automatically, with no hardcoded list to maintain.
  **Automatic** stays the default and handles mixed Russian + English best.

### Changed

- Configuration and key entry moved out of modal alerts into the Settings
  window; errors still surface only through the menu-bar icon.

## [0.4.0] - 2026-07-07

### Fixed

- Cleanup no longer adds words you did not dictate. Several cleanup models
  appended closing pleasantries such as "thank you" or "спасибо" that were never
  spoken; the cleanup instructions now explicitly forbid inventing content.
- Dictated text is reliably inserted instead of your previous clipboard contents.
  In slower apps (for example Codex and other Electron-based apps) the clipboard
  was restored before the paste landed, so the old clipboard was pasted; the
  restore now waits long enough (300 ms) for the paste to complete.
- Distribution packaging now staples the notarization ticket to `Slovo.app`
  before copying it into the DMG, then notarizes and staples the DMG. This avoids
  publishing a drag-installed app bundle that passes online Gatekeeper checks but
  is missing its own stapled ticket.

### Changed

- Switching the cleanup model takes effect immediately and no longer shows the
  "Preparing Speech Model" loading indicator or reloads the on-device speech
  model — only the cleanup step changes.
- First-run setup is guided from the menu-bar status and menu; the modal
  "Continue Setup" dialog was removed (it reappeared once for every missing
  permission and merely preceded the system prompt).

## [0.3.1] - 2026-07-03

### Fixed

- Recording no longer crashes after an audio device change. Changing the input
  or output device between dictations (for example unplugging headphones) left
  the reused audio engine with a stale hardware format, so the next capture
  raised an uncatchable exception. Each capture now builds a fresh engine, tracks
  `AVAudioEngineConfigurationChange`, and turns any residual format mismatch into
  a recoverable menu-bar status instead of aborting.

## [0.3.0] - 2026-07-03

### Added

- Distributable notarized DMG. The packaging script signs with Developer ID,
  notarizes through `notarytool`, and builds a drag-to-Applications DMG.
  Developer ID signing and notarization are now configured — previously a known
  limitation.
- Application icon: the Glagolitic capital letter Slovo (Ⱄ) as a strictly
  monochrome pair that follows the system light and dark appearance.
- "Add Vocabulary..." menu item to add comma-separated terms that cleanup
  preserves verbatim; new terms apply on the next dictation without a restart.

### Changed

- Menu-bar state glyphs are uppercase Glagolitic letters throughout.

### Fixed

- Saving the OpenRouter key no longer triggers a repeated Keychain password
  prompt. The key item is recreated so the running app owns it, instead of
  writing into an access list left by a differently signed build.

## [0.2.0] - 2026-07-03

### Changed

- Simplified transcript cleanup to OpenRouter-only routed model selection.
- Removed direct Anthropic/OpenAI cleanup providers and embedded local cleanup
  models.
- Updated the cleanup benchmark to compare OpenRouter model ids against the
  local pass-through baseline.
- Relicensed the project under the GNU General Public License v3.0.

## [0.0.1] - 2026-06-30

### Added

- Initial macOS menu-bar dictation app.
- Push-to-talk `fn` / Globe trigger with system-output mute and restore.
- Local microphone capture and WhisperKit-backed transcription path.
- Optional transcript cleanup through Anthropic or OpenAI.
- Provider-specific cleanup model selection from menu controls.
- macOS Keychain storage for Anthropic and OpenAI API keys.
- Clipboard paste injection with secure-input checks and clipboard restore.
- Local SQLite personalization schema and vocabulary path.
- AppKit status menu, setup prompts, and signed `.app` packaging script.
- Strict Swift build settings, Swift Testing coverage, SwiftLint, and static
  guard checks.

### Known Limitations

- Developer ID signing and notarization are not configured in the repository.
- Real TCC permission persistence and ASR bias effectiveness remain L4 manual
  checks on the user's Mac.
- Cleanup latency depends on the selected cloud provider and model.
