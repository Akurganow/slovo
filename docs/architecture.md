# Architecture

Slovo is a native Swift menu-bar app with a small composition root and testable
core seams. The normative behavior contract (the dictation lifecycle, cleanup
on/off semantics, translate hold, empty-result and error handling, the glyph
family) lives in `AGENTS.md` → "Product intent"; this document describes the
structure and mechanisms that implement it and does not repeat that contract.

## Pipeline

The dictation flow is:

```text
key down -> start microphone + recognition; audio delivers from the first frame
ready    -> start Start cue (nothing waits on it)
cue done -> mute output (when enabled); dropped if the hold ended
key held -> convert each delivered audio chunk -> update live recognition
key up   -> take the last buffer -> stop capture -> restore output -> queue End -> finalize -> clean -> inject
```

Raw audio stays on the Mac and is transcribed on-device through WhisperKit
(Whisper large-v3 turbo; the speech engine of the Argmax OSS SDK, formerly the
standalone WhisperKit package). What leaves the Mac is listed in
[docs/privacy.md](privacy.md), "Data Paths".

## Core Components

- `CGEventTapHotkeyMonitor` observes the configured push-to-talk key (`fn` / Globe by
  default, one side of ⌘, ⌥, ⇧, or ⌃ for either Control key) through a key tap that
  runs on a thread of its own, so a busy main thread never holds up typing;
  `HotkeyDecisionCore` is the pure, unit-tested policy that turns key events
  into start / stop (plain or translate) / silent-cancel decisions. When macOS
  disables the tap, the monitor releases an open hold and reports the disable, and
  the app checks the Accessibility permission. With it the app enables the tap again;
  without it the app removes the tap and shows the setup menu. The same check runs
  on the two permission notices of macOS and when Slovo becomes active
  (`docs/references/macos-fn-hotkey.md`, "slovo gotchas").
- `SystemAudioController` mutes and restores system output during recording, when
  the "Mute Audio While Dictating" setting is on (the default).
  `CoreAudioOutputMute.outputMuteAvailability()` reports whether the default
  output device has a mute or volume control macOS can set. On a device without
  one, the menu item and the Settings toggle are disabled.
  A failed restore shows in the status line and leaves output muted. Slovo keeps
  it and tries it again at the next dictation, until a try succeeds or a rebuild of
  the pipeline (**Retry Setup**, a permission grant) drops it. A device that no
  longer exists needs no restore.
- `AudioRecorder` captures native microphone buffers and delivers every callback,
  whole and unaltered, from the first frame. Asked to stop at key-up, it waits for the
  first buffer whose sound, by the tap's capture time, ends after that request, and
  then stops. It waits 150 ms at most, in case the engine has stopped by itself. A
  cancel stops at once and drops the buffer being filled. Each chunk is a detached
  copy, because it outlives the tap callback. Nothing is withheld for a cue. The
  recorder tags each chunk with the capture device's preferred stereo pair, read once per
  capture start. The converter mixes that pair to mono before resampling; a mono
  device passes through unchanged. With a chosen microphone present, the recorder
  assigns it to the fresh engine's input node. A chosen device that is absent falls
  back to the system default. On both paths the tap takes the node's input format,
  read after any assignment, since the node's output format can still be the
  previous device's.
- `DictationCueController` snapshots the on-by-default Sound Cues preference per
  session and serializes Start, End, and Error through the public macOS alert-sound
  channel. Playback is never awaited by a dictation step: the readiness cue's
  completion returns as an ordinary `startCueFinished` event that mutes output,
  and a playback deadline keeps a cue that never reports completion from
  stranding the queue and the mute.
  `OneShotAction` names the invariant that only the first caller resumes the
  continuation, and only its value is handed on. It can be raced directly from many
  callers released by a spin barrier — pinning that the guard is ATOMIC, which
  racing playback against the deadline never could: that pair's timing is bounded
  by wake-up precision. Each cue's playback history is a closed set of five events
  reported through one injected function, and one writer logs them as public fixed
  text in category `dictation`. The events hold a cue name and a number, never user
  text, and the doc comment of `CuePlaybackEvent` defines `elapsedMs`, the `ms=` of
  the log lines. Inside one dictation's queue, a cue's terminal event precedes the
  next cue's request.
  The orchestrator's `cue.error reason=` line is separate: info level, and not one
  of the five events.
  Ending a session detaches the FIFO tail, so one dictation's remaining audio never
  delays the next one's cue. End marks the end of audio recording rather than a
  successful transcription, so key-up queues it directly — after the restore, since
  End sent into muted output would not be heard — and later failures append Error
  behind it. macOS alert volume owns loudness; Slovo stores no volume value.
- `WhisperKitTranscriber` feeds audio into WhisperKit's live transcriber and
  finalizes only its unfinished tail at key-up: it interrupts the live pass in
  flight, waits at most for the model call it is in, and decodes from what the
  last completed pass confirmed. An interrupted pass leaves no live text.
  Slovo guards that tail against
  a hallucinated ending when it is shorter than one model window and live
  recognition already holds text for it. The condition concerns the tail, not
  the whole recording, so a long dictation confirmed up to its last few seconds
  is still guarded. The guard rejects a terminal addition only when the final
  decode is the exact normalized live tail text plus an anomalous suffix. Every
  word of that suffix must also start strictly after the recorded audio ends.
  A hold with fewer than two frames of above-threshold voice energy finishes empty
  without a final decode, so Whisper does not decode a hold with no voice energy. A
  cue the microphone hears
  can supply that energy, so in a quiet room a press with no speech can insert a
  stray phrase. This is accepted, and Sound Cues off avoids it. The model
  remains resident between dictations, and the recognition language reaches the
  decoder per session rather than the model load, so changing it costs no reload.
  Known constraint: WhisperKit's decode loop caps every 30 s window at 223
  iterations shared between prefill and sampled output, leaving ~219 sampled
  tokens, while fast Russian speech (~180 wpm at the measured 2.38 tokens/word)
  demands ~214 — dictation runs near the truncation ceiling by construction,
  observed live once as a five-fallback decode (2026-08-12).
- `WhisperKitTranscriptText.compose` guarantees the token-clean text domain in
  two layers: the compose-site sanitizer is the authoritative guarantor — every
  `finish()` outcome routes through it, stripping ASR special tokens
  (`<|...|>`) by surface form, independent of the WhisperKit version — and the
  decoder's `skipSpecialTokens` option is the first-line, token-ID-exact
  optimization. Neither the cleaner nor the paste path ever sees a special
  token.
- `Cleaner` rewrites the transcript into final prose. `CleanupRoute` is the one
  the app and the cleanup benchmark build: it reaches a model through the
  `CleanupProvider` port ("Cleanup Mechanism"). The app builds it with a `CleanupCheck`,
  the benchmark without one. It throws when the first attempt fails; the orchestrator then
  reports the failure and inserts the raw transcript. It hands a `CleanupError` to the
  observer the app wires, and logs any other error as unexpected.
- `Injector` inserts the final text into the focused field with an atomic paste.
- `CleanupAvailability` is the app layer's single source of truth for whether
  cleanup is effectively on and, when off, why (toggled off vs. no OpenRouter
  key). The menu, Settings, the recording glyph, and the dictation's settings
  all read this one derivation (`preference && providerReady`), so the state is
  never re-derived divergently. Its derivation is the `cleanupAvailability`
  selector on `AppState` (see App State); the store publishes synchronously, so
  the Settings pane and the menu reflect a change within one runloop turn.
- `PersonalizationSource` supplies the vocabulary.
- `InputSourceLanguageReading` supplies the language hint — the
  active keyboard language — as advisory context for the cleanup prompt.
- `Orchestrator` owns the runtime state transitions (`DictationFsm`).
  `HotkeyEdgeSequencer` orders production key edges and stamps those sent while
  an earlier edge is still in flight, which the key-down arm refuses. `deliver`
  is the orchestrator's only entry for key edges. A dictation reads
  `AppState.dictationSettings` once, when its recording begins. A readiness
  continuation that outlives its dictation is cancelled when the dictation
  returns to idle.

The app target owns OS-specific adapters and production composition. The speech
model is built once per process and injected into every composition, so a rebuild —
a granted permission, Retry Setup, the hotkey retry — starts no second concurrent
load. Each composition's warm-up joins the load in flight and, when a load fails,
retries it on its own with growing pauses until the model loads. Beside the load it
asks macOS for the list of audio components, which the first
`AVAudioEngine.inputNode` of a process waits for without a timeout (a stack sample on
macOS 27.0.1). The dictation gate opens only once the model is loaded and that request
has returned. Only the composition still wired may open the dictation gate. The
personalization database is likewise opened once per launch and handed to every
composition, so a rebuild opens no second connection to it. When it does not open,
the app logs one fixed line and the cleanup prompt carries no vocabulary until the
next launch.
`SlovoCore` owns the seams, value types, state machine, storage, cleanup,
transcription, and injection behavior.

## Cleanup Mechanism

Cleanup has one runtime provider: the OpenRouter Chat Completions API. The app
stores one OpenRouter key in Keychain and exposes model selection as curated
OpenRouter model ids and a custom id entry. Selecting a model changes only the
model id. `KeychainOpenRouterKeyProvider` reads the key's value from Keychain on the
first request that needs it and keeps it in memory; a successful save replaces
the copy, and a failed save or a successful removal drops it. The key-scope
request (`/models/user`) is not tied to a dictation. `CleanupScopeReducer`
decides when it is sent: every occasion but one goes through `fetchIfReady`,
which needs cleanup effectively on, the pipeline started, the scope unknown and
no fetch in flight. A dictation whose first cleanup request fails with
`CleanupError.modelUnavailable` (the adapter's mapping of HTTP status 404) starts a fetch directly, with cleanup
on and the pipeline started. The reducer reads that case and no HTTP status. It
keeps the old scope until the answer replaces it; a failed fetch resets the
scope to unknown. The occasions are listed in [docs/privacy.md](privacy.md),
"Cloud Cleanup".

Before each cleanup, Slovo adds an advisory language hint to the prompt — the
active keyboard language, when macOS reports one — which the model may use but
never must. The prompt also lists every vocabulary term. When the transcript holds a term only in
another letter case (the everyday word "ads" against the term ADS), the advisory
also names that text, so the model keeps it as transcribed unless the sentence
uses it as the name. When
transcript words sound like a term (the recognizer's spelling of it as another word,
as several, or in another script), the advisory quotes those words beside the term
and tells the model to write the term where the sentence uses it as that term and to
keep the ordinary word where it does not. `SoundAlikeSearch` finds them: it compares
runs of consecutive transcript words with the term's spelling, all in Latin letters
without marks (`TermSearch.latinFold`): the system's Any-Latin transform writes them,
and the `š`, `č`, `ž` and `dž` that it writes, never those of a word in Latin letters,
become `sh`, `ch`, `zh` and `j`. A run sounds like the spelling when their Double
Metaphone codes meet and at most half of the letters differ, or when at most a fifth of
the letters differ, whatever the codes. The rule is the same for every term. A run in
another script than the term's is also compared with the term's pronunciation, how the
term is said in the International Phonetic Alphabet, which `IPATransliteration` writes
in Latin letters; without a common code a quarter of the letters may differ there, and
`j` and `y` count as `i`, since the transform writes `й` as `j` (run on macOS 27.0.1)
where the pronunciation has `ɪ`. Of overlapping runs the one with the smallest share of
differing letters is kept. A word is the text between two spaces, so in a script written
without spaces between words (Chinese or Japanese, for example) a whole run is compared
as one word: a short run can match a term, a phrase matches only when all of it sounds
like the term.
Words the transcript already spells as the term are no find, nor is a run in Latin letters
for a term in others (`git` with `гит` listed). Where two finds overlap, a term in the
run's own script wins over a term in another one.
The search only advises; the model decides, and a dictation with no such word gets
no sound-alike line. The advisory holds
the keyboard-language lines first, then the letter-case lines, then the
sound-alike lines. What the request carries is listed in
[docs/privacy.md](privacy.md), "Data Paths".

The cleanup model writes each pronunciation, once per term. `AppState.pronunciationConditions`
holds what a request for one depends on: the key-scope generation, the cleanup model and
the number of terms. It is nil while no term waits, cleanup is off or the pipeline has not
started. For each new value `AppStoreEffects` cancels the task before it and starts one, which
takes a waiting term at random, asks for it with `TermPronunciationRequest`, stores the
first reading and reads the vocabulary again. After a failed request the task pauses, from
one second doubling to an hour, and a success resets the pause. It ends when no key can be
read, since each read can raise the Keychain dialog. So a launch, a new term and a saved key
are one case. The pronunciation reaches only the search, never a prompt or a check request.

Both prompts (cleanup and translate) are built by `PromptBuilder` as one
concatenation: the shared dictation block, the shared cleanup rules, the style
piece (its rules the same in both modes, plus the English-you line a translation
inserts), and exactly one language piece, either keep the language or translate
into the target. Around them sits a bundled
few-shot example catalog: `PromptExampleCatalog` loads the
`Sources/SlovoCore/Resources/PromptExamples` folder (a SwiftPM resource of
`SlovoCore`, one XML file per example) and selects exemplars by the active
writing style, and in translation also by the target language, including a shared language-neutral set that
teaches the model to write dictated math expressions in conventional notation.
The files in the repository are the single source of truth for the examples,
and `Lint/schemas/prompt-examples.xsd` fixes their format; no prompt text is
assembled from string literals scattered in code.

A translate hold reuses the cleanup request, which also translates into the
configured target language.

### The cleanup check

`CleanupRoute.clean` compares every answer with the raw transcript when it was built with a
`CleanupCheck`. The check gives a risk from 0 to 1. An answer is inserted at once when the
check accepts it, when the check gave no result, or when no time was left to check it.
After a doubtful answer the transcript is cleaned again, up to three attempts in all: the repeat sends the same
system and user messages, the answer before it as an assistant message, and a user message that
names what the check found (`CleanupPrompt.revision`). When no further attempt can follow, or a
later attempt fails, the answer with the lowest risk is inserted, the earliest of equal ones.
Nothing on screen says that cleanup was repeated or that the answer stayed doubtful. A failure of the first
attempt is a cleanup failure; a later one is only logged.

One clock covers all of it: it runs from the start of the first attempt to
`CleanupDefaults.deadline(forTranscript:)`. Every attempt gets what is left, and a check gets
what is left, 3 s at most.

`JevCleanupCheck` sends one request to Jev through OpenRouter's Decisions API, and never
repeats it. `CleanupCheckQuestions` is the one file that holds the model id, the questions, the
thresholds and the text of the message. The risk of an answer is the highest
risk of all its questions. A tag in the answer that the transcript does not hold is found by code
and makes the risk 1. The questions,
thresholds and message were measured together on `typesafe/jev-1.16-20261216`, with GPT-6 Luna
and Claude Haiku 5.5 as the cleanup models, so a change to one of them needs a new measurement.

`cleanup.checked` is the readable line of a checked cleanup, and `cleanup.checkFailure` that of
a check without a result. What they hold is in [docs/privacy.md](privacy.md), "Logging".
`CleanupRoute.cleanReportingCost`, which the benchmark calls, sends one attempt and no check, so
the benchmark measures the model alone.

### The provider port

`CleanupProvider` is the port to a cleanup model. An adapter maps a
`CleanupPrompt` to its provider's request format and sampling settings, sends it
over its own transport, and returns a `CleanupReply` (the text and, when the
provider names one, the cost in US dollars) or throws a `CleanupError`. Any other
error is a defect and reaches the orchestrator's unexpected-error path.

`CleanupRoute` sits above the port. It builds the prompt, trims whitespace and line
breaks at the edges of the reply (the one edit Slovo makes to the model's text;
its words and marks stay), rejects a reply with no visible character as `.noText`,
and writes the outcome lines:
`cleanup ok`, `len=N` and `cleanup failed: <token>`, and no outcome line for
`.missingKey`. The token is `CleanupError.logToken`, one switch with no
`default`, so a new case is a compile error there. The route does not fall back to
the raw transcript: the benchmark calls it directly and records each failure.

`OpenRouterProvider` is the one adapter. It keeps the key read, the request
format, its sampling (temperature 0, reasoning off) and the transport lines
`cleanup.request` and `cleanup.failure`, which carry the HTTP status and the
request's own time. It maps HTTP status 404 to `.modelUnavailable`, 429 to
`.rateLimited`, every other status of 400 or more to `.refused`, and a 200 reply whose
visible text broke off to `.incomplete`: its `finish_reason` is `error`, `length` or
`content_filter`, or its choice holds an `error`. The `kind` of a `cleanup.failure`
line is the error's `logToken`, except `undecodable` for a 200 reply it could read no
text from, so the readable line tells an unreadable reply from a refusal.

`CleanupPrompt` holds two texts and, for a repeat, a `revision`. `systemText` is the instruction block, the same for
every dictation of one style, mode and translation target. `userText` is the
vocabulary block, the advisory block, the transcript in its tags and, for a translation,
the line that names the target language, joined by blank lines; a block that does not
exist is left out. The line is the first translation rule of the instruction block,
repeated after the transcript: with only the instruction block naming the target,
`anthropic/claude-haiku-5.5` answered many long dictations in the transcript's language
(a run through OpenRouter with the prompt of `6fd892c`). The vocabulary and advisory
blocks stand beside the transcript, and the instruction block's dictation block is sent
under the tag `<context>`. Both were chosen by measurement: with the two blocks in the
system message, or with that block tagged `<dictation>`, `anthropic/claude-haiku-5.5`
answered some dictations addressed to an agent instead of cleaning them (runs through
OpenRouter; pull request 276 holds the record). The benchmark's prompt hash covers
both texts with an empty transcript and, for a sample that carries a vocabulary or language
hints, its whole request.
For Anthropic and OpenAI model ids, `OpenRouterProvider` sends `systemText` as one
text part with the one-hour `cache_control` marker. Other models get the plain
string. The constant `session_id` `slovo-cleanup` is OpenRouter's sticky-routing key.

`CleanupDefaults.deadline(forTranscript:)` gives the deadline of a cleanup with its
repeats and checks: a base, plus a rate per UTF-8 byte of the raw transcript, up to a cap. The numbers stand
beside the function, each with what it covers. `PromptBuilder` sets it on
`CleanupPrompt.deadline` from the raw transcript alone, `CleanupRoute` lowers it for a repeat,
and each transport enforces it.
`OpenRouterTransport` sends the cleanup, the check and the pronunciation requests: it sets the key and the app's
headers, builds one ephemeral session per request with both timers set to the request's limit, and
invalidates the session when the request ends. So the cleanup, with its repeats and checks, holds
a dictation for at most that deadline.

### The provider tag

`cleanup.provider` is a stored tag that this build reads and never writes. An absent
tag and `"openrouter"` mean OpenRouter to every build. Builds from v0.37.5
(`05720c1`), this one included, switch the Clean Up Dictation toggle off for any
other tag and keep every other setting. Builds before v0.37.5 refuse the whole
config and use the defaults.

The rule guards a downgrade. Another tag may stand for cleanup on the Mac, and a
build that ignored it would send the transcript to OpenRouter with the key it holds.
Keeping the transcript on the Mac outranks keeping settings through a downgrade, so
a second provider would store its tag under this key, never under a new one that no
old build reads.

## Storage

Slovo uses SQLite through GRDB for local personalization data:

- `vocabulary` stores spelling anchors, term weights and pronunciations. A null
  pronunciation means that no answer is stored yet, and an empty one that the answer
  held none.
- `corrections` and `profile` exist for migration stability; no current code
  reads or writes them.
- `vocabulary.created_at`, `vocabulary.source` and `vocabulary.lang` are written and
  never used. They stay: removing a column takes a new migration on every user's database
  and buys no behavior.

The store is encrypted at rest with SQLCipher — GRDB comes from Zetetic's
SQLCipher-enabled distribution, and the key is derived from this Mac's hardware
identifier and stored nowhere.

The repository tracks only the migrations. Local databases and seed files
are never committed.

## Menu-Bar App

The app is packaged as an `LSUIElement` menu-bar app with no Dock icon. Its
`NSStatusItem` shows the mode glyph (see `AGENTS.md` for the glyph family,
including Nash "Ⱀ" when an update is ready) and
its dropdown holds a single live status line (carrying the hold-to-talk hint
when idle) plus an always-visible update row — **Check for Updates…** when idle
(a manual silent check, greyed out while the updater reports it cannot check),
**Checking…** during any check, then silent download progress and the hybrid
**Update Ready — v… / Restart** line (**Install…** in place of **Restart** when
macOS needs an administrator), or **Update Check Failed** (a grey line
that reads **Check for Updates…** under highlight) after a failed check,
download or installation until the next check starts. The row renders the pure
`UpdateIndication` state folded from the silent Sparkle pipeline, with the check action following
the updater's own `canCheckForUpdates` answer in the app state. Below it sits the cleanup block: the **Clean Up
Dictation** switch, cleanup model selection, and the translate-to target
language; while no OpenRouter key is saved the whole block collapses to a single
**Add OpenRouter Key…** item that opens a dedicated key-entry window. Then come
vocabulary quick-add, the **Microphone** submenu, and the Mute Audio While Dictating and Sound Cues switches, then a bottom section
with **Settings…**, **About**, and quit; setup actions replace the
dropdown until permissions are granted. The **Settings…** window covers the
push-to-talk key, the translate key, recognition language, microphone, Mute Audio While Dictating,
Sound Cues, launch at
login, automatic updates, cleanup model and style, translation target,
OpenRouter key, and vocabulary. Its last pane, About, carries a quick guide and
the running version, and **About** in the dropdown opens Settings on it.
**Settings…** reopens the pane viewed last, never About, and opens General after
a launch. All configuration is native windows — there are no modal alerts.

## App State

`AppState` is one value: the persisted `Config`, the mirrors the app keeps of
state stored elsewhere, and eight runtime fields described below. The mirrors are whether an OpenRouter key is in the
Keychain, the key's model scope, and the vocabulary table. Derived values, such
as cleanup availability, the effective cleanup config and the menu's input, are
computed properties on `AppState`.

`AppStore.update` is the one mutation path, and `private(set)` makes the compiler
hold it. Each update feeds the cleanup availability edge to the scope reducer, so
the scope state always agrees with availability. It refuses a `Config` that
`ConfigStore` would refuse to save, and an update that changes nothing publishes
nothing.

Effects are subscribers keyed on slices of the state. `AppStoreEffects.wire` in
SlovoCore registers them: saving `Config`, the hotkey tap and the cue
controller. It also registers the recorder's input device, the updater switch,
the scope fetch and the pronunciations. The app target adds only what needs AppKit: the menu's
build subscriber and its row listeners, described below, a listener on cleanup
availability that repaints the glyph, and a subscriber that gives VoiceOver the
menu's first row as the status item's value.

An effect that is not a function of state stays reducer output, as in
`DictationFsm`, or an explicit trigger, as the idle-glyph repaint below.
No subscriber writes to the store while it is being notified.
Work a subscriber starts may write later through `update`, as the scope fetch
and the pronunciations do.

The eight runtime fields are never persisted:

- the menu mode: dictation, onboarding with its pending permission steps, or
  hotkey recovery
- the status line: idle, preparing the speech model, recording, processing, or a
  status message
- whether macOS also claims the fn key
- the update indication folded from Sparkle's callbacks
- whether the updater can start a check now
- whether the default output device can be muted
- the present input devices and the system default input
- the last settings pane, which **Settings…** opens

A key-value observation of the Settings toolbar's selection writes the last
settings pane. `AppState.recordSettingsPane` never records About, so
**Settings…** never opens on it.

The status menu is a projection of that state. `DictationMenu.items` lists every
row of the dictation dropdown once, and the builder turns each item into one
row. One build subscriber, keyed on the menu mode plus the values the dropdown
shows, refills the status item's one menu for the mode, so a menu that is being
opened shows a mode its own open found, such as a granted permission. Six rows
follow live state: the status line, the keyboard control request, the fn notice,
the update row, the mute item's availability and the Microphone submenu. Each
has one renderer, which the build and the row's listener both call. So a rebuild
keeps the status line, and a status change never rebuilds the menu. Opening the
menu re-reads the fn assignment, the output device's mute availability and the
input devices, and re-renders the update row. A CoreAudio listener on the
default output device also writes the availability, so an open Settings window
follows a device switch. A second listener, on the device list and the default
input, writes the input devices. The Microphone submenu and an open Settings
window then follow a plug, an unplug or a default-input change.

One effect is not a projection of state. The idle glyph repaints on every Sparkle
callback, changed indication or not, through the coordinator's per-event
callback. So a later Sparkle event repaints idle over a failed Restart's red
flash; this is kept on purpose.

## Build Boundaries

SwiftPM is the source of truth. All Swift targets build with warnings as errors,
strict concurrency checking, and actor data-race checks; the one Objective-C
target (`SlovoObjC`, an exception-catcher shim Swift cannot express) is exempt,
since those settings do not apply to `.m` sources. SwiftLint is pinned through a
SwiftPM plugin and is part of the gate.

`SlovoCore` stays free of the app shell and of Sparkle: it declares no
dependency on either (`Package.swift`), and the `explicit-target-imports` stage
of `Scripts/lint.sh` refuses an import of a target a module does not declare.
