# Slovo

Slovo is a private, on-device push-to-talk dictation app for macOS. Hold your
push-to-talk key — the `fn` / Globe key by default — speak, release, and Slovo
inserts the cleanup answer into the focused field.

The privacy boundary is deliberately narrow: raw audio stays on the Mac, and
speech is recognized on the Mac. While cleanup is on (the default), each
dictation's transcript goes to OpenRouter for model-routed cleanup. In
raw mode, nothing is sent to OpenRouter. [docs/privacy.md](docs/privacy.md),
"Data Paths", lists everything Slovo sends.

[![Swift CI](https://github.com/Akurganow/slovo/actions/workflows/swift.yml/badge.svg)](https://github.com/Akurganow/slovo/actions/workflows/swift.yml)
[![Release](https://img.shields.io/github/v/release/Akurganow/slovo)](https://github.com/Akurganow/slovo/releases/latest)
[![License: GPL v3](https://img.shields.io/github/license/Akurganow/slovo)](LICENSE)
![Platform](https://img.shields.io/badge/platform-macOS%2015%2B-blue)
![Swift](https://img.shields.io/badge/swift-6.3-orange)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-support-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/akurganow)

This is an early release: the app is usable and ships as a Developer ID
signed, notarized DMG, but recognition and cleanup quality are still being
tuned.

## Features

- Push-to-talk dictation from a configurable key — the `fn` / Globe key by
  default, or one side of ⌘, ⌥, ⇧ — or ⌃, where either Control key counts —
  chosen in Settings.
- Local speech capture and on-device transcription through WhisperKit
  (Whisper large-v3 turbo; part of the Argmax OSS SDK, formerly the
  standalone WhisperKit package), including mixed speech.
- Cleanup through OpenRouter, with curated routed models and custom
  OpenRouter model ids. Pick a model under **Model** in **Settings → Cleanup**
  or from **Cleanup Model: …** in the menu bar. A custom id goes in the field
  under the list and takes effect with **Use**. Once Slovo knows which models
  your key can call, the curated models in both places are limited to those.
- A cleanup switch, on by default: **Clean Up Dictation** in the menu bar and in
  **Settings → Cleanup**. Turn it off for the explicit
  raw mode: the raw transcript lands in the focused field once
  at key-up, near-instantly.
  Translation is unavailable in raw mode. With no OpenRouter key saved,
  Slovo is in raw mode as well: the menu shows **Add OpenRouter Key…** in place of the
  switch, and the Settings switch is off and cannot be turned on.
- Optional per-dictation translation from a **Translate Key** of its own — ⌃ by
  default, drawn from the same pool as the push-to-talk key and never the same
  key. It is an *additional* key by default: hold it together with the
  push-to-talk key and that dictation is translated into your target language as
  part of the same cleanup step. Turn **Use as Additional Key** off and it
  becomes a second push-to-talk key that always translates. Either way a plain
  hold is unchanged.
- Optional muting of system audio while dictating. A **Mute Audio While
  Dictating** switch (on by default) sits in Settings → General and in the
  menu-bar dropdown. It silences playback while speech is delivered to
  recognition and restores it afterward. On an output device where macOS can set
  neither the mute nor the volume, both switches are disabled, and Settings
  explains why.
- A **Microphone** choice in the menu-bar dropdown and in Settings → General picks
  the input dictation records from: **System Default** (the default) or one
  specific device. A chosen device that is not connected falls back to the system
  default, and Settings says so.
- Multi-channel audio interfaces are recorded from their main stereo pair, the two
  inputs macOS uses for stereo. A loopback pair on other channels stays out of
  dictation.
- **Sound Cues** for recording readiness, key-up, and failures (on by default),
  switchable in Settings → General or beside Mute Audio While Dictating in the menu-bar dropdown. Cues
  never hold up dictation: the microphone opens without waiting for a cue, and
  releasing the key ends the recording without waiting for one. Nothing is cut from
  the recording for a cue, so you can speak at the press. In a quiet room, a press with no
  speech can insert a stray phrase as text. Turning Sound Cues off
  avoids it. End marks the end of recording rather than a successful
  transcription: it plays at key-up, just after the glyph change, and never
  delays cleanup. Error accompanies the red failure glyph. Intentional
  cancellation stays silent. Cue loudness follows the macOS system alert volume,
  and Slovo has no separate volume control.
- Language hint: Slovo reads the language of your active keyboard on your Mac,
  then sends it to OpenRouter with the transcript as advisory context. It
  nudges the model toward the language you dictate in.
  [docs/privacy.md](docs/privacy.md), "Data Paths", lists what is sent.
- OpenRouter API key stored in macOS Keychain. Add it through the menu-bar
  **Add OpenRouter Key…** window or **Settings → Cleanup**. A **Remove Key…**
  button in **Settings → Cleanup** deletes it, and cleanup then turns off until
  you add a key again. When Slovo reads the key, and when it makes the key-scope
  request, is in [docs/privacy.md](docs/privacy.md), "Keychain" and "Cloud
  Cleanup".
- Clipboard-based text insertion with secure-input checks and clipboard
  restore.
- Local SQLite personalization store for the vocabulary, encrypted at rest
  with SQLCipher — add and remove terms in **Settings → Vocabulary**, or use the
  menu-bar **Add Vocabulary…** quick action — to protect your own terms during
  cleanup. Cleanup is also pointed at transcript words that only sound like one
  of your terms. If the database cannot be opened or read, the pane says the
  vocabulary is unavailable, adding and removing are disabled, and dictation
  continues without vocabulary.
- Menu-bar status glyphs (Glagolitic letters) for idle, recording, and
  processing states — resting idle shows `Ⱄ` normally, swapping to `Ⱀ`
  when a downloaded update awaits your click; the recording glyph names the mode:
  `Ⱍ` clean, `Ⰳ` raw, `Ⱂ` translate — plus a monochrome app icon that follows
  the system theme.
- A native **Settings** window, opened from **Settings…** in the menu bar. It
  opens on the pane you last viewed, never on **About**, and on **General**
  after a launch.
  - **General**: hotkeys, language, microphone, mute, cues, bias, login, updates.
  - **Cleanup**: the switch, model, **Writing Style** (**Formal**, **Casual** or
    **Chat**; Casual by default), target, key.
  - **Vocabulary**: your terms.
  - **About**: the quick guide and version, described below.
- **Vocabulary Bias (Experimental)**, off by default, also passes the
  top-ranked vocabulary terms that fit a short prompt to the on-device speech
  recognizer, ranked by each term's weight and its recent cleanup corrections.
  Your vocabulary reaches cleanup whether it is on or off.
- An **About** pane in Settings with a built-in quick guide (dictate,
  cleanup, translate, vocabulary) and the running version. **About Slovo**
  in the menu bar opens it.
- Silent automatic updates with an always-visible menu-bar update row:
  **Check for Updates…** runs a manual silent check, **Checking…** shows while
  any check runs, **Update Check Failed** shows after a failed check,
  download or **Install…** until the next check starts, **Downloading v…** shows
  while an update downloads, and a downloaded update switches the status bar glyph to `Ⱀ` and
  offers **Update Ready — v…** / **Restart**. When macOS needs an administrator to
  replace the app, the row offers **Install…** instead, which opens the updater's
  own window; that window never appears by itself. The **Automatically Install
  Updates** switch (Settings → General, on by default) turns scheduled checking off.
- Strict Swift build, test, concurrency, lint, ast-grep rule and duplicate-code checks.

## Requirements

- Apple Silicon Mac.
- macOS 15 (Sequoia) or newer.
- Microphone and keyboard control permissions. Privacy & Security in System
  Settings lists keyboard control as **Accessibility** on macOS 15 and 26
  (macOS User Guide, "Allow accessibility apps to access your Mac", versions
  15.0 and 26), and as **Device Control and Data Access** on macOS 27.0.1 (a
  run of System Settings on that release; the guide's version 27 still says
  Accessibility). The **Request Keyboard Control Access** row asks macOS for
  it and opens that list as well. The same row appears under **Keyboard Control
  Denied**, the status a dictation leaves when it cannot insert its text because
  keyboard control is off.
  Input Monitoring may be requested only as a targeted hotkey recovery step if
  the event tap cannot start.
- An OpenRouter API key for cleanup (optional — without one, Slovo still
  dictates, inserting the raw transcript).

On first use, WhisperKit downloads the speech model from Hugging Face; later
launches load the copy Slovo keeps and contact Hugging Face only when that copy
fails to load or its tokenizer file is missing or unreadable. When Slovo
contacts Hugging Face is in
[docs/privacy.md](docs/privacy.md), "Speech Model". Transcription itself runs
on the Mac.

## Install

1. Download `Slovo.dmg` from the
   [latest release](https://github.com/Akurganow/slovo/releases/latest).
2. Open the DMG and drag **Slovo** into **Applications**.
3. Launch Slovo from Applications. It lives in the menu bar — there is no
   Dock icon.
4. Slovo asks for no permission by itself. Open the Slovo menu, choose each
   request row it shows, and grant the permission. Keyboard control is required
   for the global `fn` / Globe hotkey and for typing the text. Until microphone
   and keyboard control are granted, the menu shows **Slovo Setup Required**, a
   request row for each missing permission, and **Retry Setup**.
   If the hotkey cannot start, it shows **Slovo Hotkey Setup Required** with
   **Request Input Monitoring Access** and **Retry Setup**.
5. Cleanup is optional: open the menu-bar item, choose **Add OpenRouter
   Key…**, and save your OpenRouter API key in the small key window to enable
   it (the key can be managed later in **Settings → Cleanup**). Optionally use
   the menu-bar **Add Vocabulary…** action to protect your own terms.

## Usage

1. Hold `fn` / Globe. Microphone capture and on-device transcription start
   immediately. With **Sound Cues** on, Start plays once both are ready. You need
   not wait for it. If **Mute Audio While Dictating** is on, playback is muted once Start
   is done.
2. Speak. While the key is held, transcription keeps up with your speech,
   so the transcript is already ready (or nearly ready) the moment you
   release.
3. Release `fn` / Globe. Slovo records for up to about a tenth of a second more, so
   the end of your last word is not lost. Cleanup runs immediately through OpenRouter, then
   the cleanup answer is inserted into the focused field. With **Clean Up
   Dictation** off (or no key saved), the raw transcript is inserted instead,
   near-instantly and with no cleanup request.
4. If you held the key but only silence was captured, nothing is inserted and
   the menu-bar icon briefly shows the red failure glyph `Ⱁ`. With Sound Cues
   on you hear End at key-up, since recording did end, and then Error — no
   alert dialog or persistent notice.
5. If cleanup itself fails (unavailable, refused, misconfigured, a
   provider/network error, a reply that broke off or has nothing visible in it,
   or a request that runs past its time limit, which grows with the length of
   the text from 10 seconds to a minute), the raw transcript is inserted instead
   and the menu-bar icon briefly shows the failure glyph `Ⱁ`. Raw mode is not a cleanup
   failure — it inserts silently, with no failure glyph.

To translate a dictation, use the **Translate Key** — ⌃ out of the box, and
any other key from the same pool in **Settings → General**. By default it is
an additional key: press it at any moment while the push-to-talk key is down,
and that dictation is cleaned and translated into your target language in the
same single step, then inserted. Slovo sees ⌃ and `fn` in every keystroke, so
they count even if you were already holding one; a sided ⌘, ⌥ or ⇧ is noticed
only when that key itself moves, so it has to go down during the hold. A plain
hold (translate key untouched) is unchanged. Turn **Use as Additional Key**
off and the translate key stands alone: hold it by itself to dictate, and that
dictation is always translated, while the push-to-talk key keeps working as
plain dictation.
While a dictation is set to translate, the menu-bar recording glyph is the
Glagolitic letter Pokoji `Ⱂ` instead of the clean-mode recording glyph `Ⱍ` —
it switches the moment an additional translate key joins the hold, and shows
from the start of a standalone translate hold, so the mode is visible at a
glance. Translation requires cleanup: while **Clean Up Dictation** is off, the
translate key adds no translation and the recording glyph stays the raw-mode
`Ⰳ`.
Choose the target — the **Recognition Language** list without **Auto** — from the
menu bar (**Translate to: …**) or **Settings → Cleanup**. If cleanup fails, the
raw untranslated transcript is inserted with the same `Ⱁ` notice — translation
adds no new error surface.

Failures surface through the menu-bar icon and, while **Sound Cues** is on, the
Error cue — never a dialog or focus-stealing notification, since Slovo types
into whichever app you're already using. Intentional cancellation is silent.
Open the menu for the reason: after most failures its first row names it, such
as **Secure Field Active** when Slovo refused to paste because secure input was
on, and it stays until your next dictation. **Sound Not Muted** and **Could
Not Restore Sound** stay the same way: Slovo could not silence system audio for
the hold, or could not turn it back on afterward; neither stops the dictation.
Slovo tries the failed restore again at your next dictation.
**Inserted as Spoken**, after a cleanup fallback, clears after about a second,
and a hold with no speech shows
only the glyph. With nothing to report, that row reads the hold hint, for
example “Hold fn to talk”. Under it, a row shows how to
translate: **Add ⌃ to translate** while the translate key is additional,
**Hold ⌃ to translate** while it stands alone (with your own keys in place of
⌃). With fn as the push-to-talk key or the translate key, and the Globe key also
assigned a macOS action, the menu adds a row between those two. It asks you to
set “Press 🌐 key to” to “Do Nothing” in System Settings ▸ Keyboard.

### When sound cues stop playing

If Start, End and Error are all silent while dictation still works, read the cue
log. With **Sound Cues** off there are no `cue.` lines, by design. If
`cue.completed` lines appear while you hear nothing, macOS reported the cue
finished. Check the alert volume and the output device. The recovery below does
not apply then.

Slovo writes each cue to the log as plain text. Run this in Terminal:

```sh
/usr/bin/log show --last 1h --style compact --predicate 'subsystem == "com.slovo.app" AND eventMessage BEGINSWITH "cue."'
```

On macOS 27.0, `/usr/bin/log help show` lists the options. It also says output
holds default-level messages only, so the info-level `cue.error reason=` line
does not appear.

What Slovo observed: a healthy cue shows `cue.requested`, then `cue.completed`
with its time in `ms`. A `cue.deadlineElapsed` line press after press means macOS
did not report the cue finished. A `cue.late` line for the same cue carries in
`ms` how long macOS took. No order is promised between a cue's `cue.late` and its
`cue.deadlineElapsed`. Lines of different dictations may interleave, so read them
per cue name. A `cue.failed` line means a cue sound did not load. The recovery
below does not apply to it.

Running `sudo killall systemsoundserverd` in Terminal with an administrator
account made cue sounds play again. It was checked on macOS 27.0 and macOS 26,
and not on other versions.

## Privacy Model

Slovo has two different data paths:

- Audio path: microphone audio is captured and transcribed on the Mac through
  WhisperKit. Raw audio never leaves the machine. The Whisper model is a
  third-party asset, cached under Application Support. Transcription itself
  makes no network call.
- Cleanup path: while cleanup is on, each dictation's transcript goes to
  OpenRouter, which routes the request to the selected model id;
  [docs/privacy.md](docs/privacy.md), "Data Paths", lists the rest of what Slovo
  sends. In raw mode, nothing is sent to OpenRouter, and
  the raw transcript is inserted once at key-up.

In both modes the final text is inserted with a clipboard-based paste: Slovo
snapshots the clipboard, writes the text with conceal markers that ask
clipboard managers not to record it, pastes, and restores the previous
clipboard contents afterward unless the clipboard changed in the meantime
([docs/privacy.md](docs/privacy.md), "Clipboard").

Secrets are not stored in the repository. The OpenRouter API key is stored
as a macOS Keychain item. The personalization database is encrypted at rest
with SQLCipher, under a key derived from this Mac's hardware identifier and
stored nowhere, so a copy of it that leaves the Mac is unreadable without that
Mac's hardware identifier; the flip side is that it opens only on the Mac that
created it, and once an encrypting build has opened it, older Slovo builds can
no longer read it. Local personalization databases, seed files, dotenv files,
signing keys, and credential bundles are ignored by Git. See
[docs/privacy.md](docs/privacy.md) for what the encryption does and does not
protect against.

## Configuration

Runtime settings are stored in `UserDefaults`. The OpenRouter API key is
stored in Keychain:

- OpenRouter service/account: `slovo` / `openrouter-api-key`
- ASR backend/model: `whisperkit` / `large-v3-v20240930_turbo_632MB`

A stored setting this version cannot read returns to its default, and the other
settings are kept. An unknown recognition backend also resets the recognition
model; an unknown cleanup provider, an unreadable cleanup switch or an unreadable
cleanup section turns the Clean Up Dictation toggle off; and two colliding hotkeys both return to their
defaults. A stored value that cannot be decoded as a whole (not JSON, or not a
JSON object) returns every setting to its default.

## Build And Test

Building from source requires Xcode with the Swift 6.3 toolchain — see
[CONTRIBUTING.md](CONTRIBUTING.md) for the full contributor setup. Install
dependencies through Swift Package Manager using the checked-in
`Package.resolved` file:

```sh
swift build --disable-automatic-resolution
swift test --disable-automatic-resolution
```

When you want a pre-check before pushing, run `Scripts/diagnose.sh`, the gate's first command:

```sh
Scripts/diagnose.sh
```

What it runs, and how CI uses it, is in [docs/development.md](docs/development.md),
"Gate".

Compare cleanup latency and quality with the non-product benchmark:

```sh
swift run --disable-automatic-resolution slovo-cleanup-benchmark \
  --env-file .env \
  --providers catalog,passthrough \
  --repetitions 10 \
  --failure-breakdown \
  --category-breakdown
```

See [docs/references/cleanup-benchmark.md](docs/references/cleanup-benchmark.md)
for the report format and for where each run's results are kept.

## Run Locally

For a fast signed development launch, build and open a staged menu-bar
bundle:

```sh
SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
  Scripts/build_and_run.sh --verify
```

The script rebuilds the `slovo` product, stages `.build/dev-run/Slovo.app`,
signs it with a stable local code-signing identity and the app
entitlements, opens it, and verifies that the `slovo` process runs from the
staged bundle.
Stable signing is required for macOS TCC permission persistence; pass the
identity explicitly so a different certificate cannot be selected implicitly.

Releases are automated from `main`; see [docs/release-ci.md](docs/release-ci.md).
To package and notarize a build locally before merge, follow
[docs/release-checklist.md](docs/release-checklist.md), "Verify packaging before
merge (optional, local)".

After first launch, grant the requested setup permissions in System
Settings, then choose **Retry Setup** in the Slovo menu and add the OpenRouter
key.

## Documentation

- [Architecture](docs/architecture.md)
- [Privacy and security](docs/privacy.md)
- [Development](docs/development.md)
- [Development reference library](docs/references/README.md)
- [Release checklist](docs/release-checklist.md)
- [Release CI/CD](docs/release-ci.md)
- [Cleanup benchmark reference](docs/references/cleanup-benchmark.md)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). The short version: keep changes
small, see the gate green on your pull request, do not commit secrets
or local personalization data, and document behavior changes in English.

## What Slovo Is Not

Slovo is deliberately small: hold a key, speak, release, get clean text.
Everything it does serves that single loop — dictate, clean up, optionally
translate, insert. To stay simple and unobtrusive, Slovo intentionally does
not implement:

- **No history.** Slovo keeps no transcript or cleanup answer after the text is
  inserted — no transcript log to browse, search, or leak. When cleanup corrects
  one of your vocabulary terms, Slovo records which term and when, encrypted on
  your Mac and never sent. Records older than 90 days are ignored and are deleted
  when the next one is written ([docs/privacy.md](docs/privacy.md)).
- **No main window.** No overlay, no visible live transcript — only the
  menu-bar icon and the on-demand Settings and Add Vocabulary panels.
- **No features beyond the loop.** No meeting recording or file
  transcription, no voice commands or computer control, no snippets,
  modes, or personas.

This is today's deliberate scope, not a forever promise — but a feature
request that adds a new step to that loop will most likely be declined.

If you want a more capable or professional tool, these are excellent and
serve different needs:

- [Wispr Flow](https://wisprflow.ai) — polished, cross-platform AI
  dictation for everyday professional writing.
- [superwhisper](https://superwhisper.com) — deeply customizable Mac
  dictation with local or cloud models.
- [Spokenly](https://spokenly.app) — cross-platform dictation with local
  Whisper models, BYOK cloud providers, and AI text processing.
- [Talon](https://talonvoice.com) — full hands-free computer control,
  built for accessibility and voice coding.

And if you like Slovo's open-source, on-device approach but want more
features, have a look at [VoiceInk](https://tryvoiceink.com) (GPLv3,
built on whisper.cpp).

## Support

Slovo is free, open source, and has no telemetry or paid tier. If it's useful
to you, [support development on Ko-fi](https://ko-fi.com/akurganow) — it goes
toward the Apple Developer Program membership and test hardware that keep
releases signed and notarized.

## Security

See [SECURITY.md](SECURITY.md). Please do not include API keys,
transcripts, vocabulary, local databases, or private work
terminology in public issues.

## License

Copyright (C) 2026 Alexander Kurganov.

GNU General Public License v3.0. See [LICENSE](LICENSE).

Slovo is copyleft: any distributed work based on this source must itself
be released under the GPLv3.

The release build's app bundle redistributes several third-party components, all
under permissive licenses compatible with the GPLv3: WhisperKit
(argmax-oss-swift, MIT — with an Apache-2.0 portion, swift-transformers),
GRDB.swift (MIT, taken from Zetetic's SQLCipher-enabled distribution),
SQLCipher Community Edition (BSD-3-Clause), Settings (MIT), Sparkle (MIT,
with four external notices for bsdiff, sais-lite, ed25519, and
SUSignatureVerifier), a Swift rewrite of Apache Commons Codec's Double
Metaphone (Apache-2.0), and the modified AbdrTar Bank Elhaz “Lower & Soft”
sound cues (CC0 1.0). Applicable copyright and permission notices, plus the
audio sources and transformation recipe, are in
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), which also ships inside the
app (Settings ▸ About ▸ Acknowledgements).

`swift-argument-parser` (Apache-2.0) is resolved by the package graph but
not linked into the shipped executable, and SwiftLint is a build-time lint
tool only — neither is redistributed. The vendored RapidFuzz (MIT,
`Tools/cleanup-benchmark-fuzz`) is benchmark-only tooling: the app does not link it.
