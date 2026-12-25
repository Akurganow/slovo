# Development

## Requirements

The toolchain and build-machine requirements are in
[CONTRIBUTING.md](../CONTRIBUTING.md), "Development Setup". The release build runs on
macOS 15 (Sequoia) or newer.

## Build

```sh
swift build --disable-automatic-resolution
```

## Run

```sh
SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
  Scripts/build_and_run.sh --verify
```

The development run script rebuilds the `slovo` product, stages
`.build/dev-run/Slovo.app`, signs it with a stable local code-signing identity
and the app entitlements, opens the menu-bar app, and verifies that the `slovo`
process runs from the staged bundle. Stable signing is required for macOS TCC
permission persistence. The script signs with `SIGNING_IDENTITY` when it is set, and
otherwise with the keychain's code-signing identity when exactly one is
valid. Failing both, it signs ad-hoc when `ALLOW_AD_HOC_SIGNING=1` is set,
and otherwise stops with a hint to set one of the two variables. Ad-hoc
builds are not valid for user testing.

## Test

```sh
swift test --disable-automatic-resolution
```

Use focused tests while iterating:

```sh
swift test --filter AppShellPackagingTests --disable-automatic-resolution
```

## Gate

When you want a pre-check before pushing, run `Scripts/diagnose.sh`, the gate's first command:

```sh
Scripts/diagnose.sh
```

`Scripts/diagnose.sh` runs build, tests, a cleanup-benchmark CLI smoke check,
and strict lint as separate stages. This keeps one failure from hiding another. CI runs
this same script ([swift.yml](../.github/workflows/swift.yml)) on every pull
request into `main`, and on every release and dev build: the same stages, on a
GitHub macOS runner.
That run is the gate; a local run is a pre-check.

## Lint And Static Checks

```sh
Scripts/lint.sh
```

The lint script runs:

- explicit target dependency import checks
- shell syntax checks
- plist and entitlements linting
- the ast-grep scan: every rule in the directory `sgconfig.yml` names
  (`Lint/rules/`) fences a construct with no legitimate reading here, such as
  generator residue (catalogue: `.agents/rules/text-residue.md`) or a banned
  call. Each rule's `message` states the harm and the fix, and one finding
  fails the stage
- the jscpd scan: one clone under a path `.jscpd.json` names fails the stage.
  `.agents/rules/verification.md`, the `jscpd-scan` row, says what a clone is
- strict SwiftLint
- SwiftLint analyzer checks over `Sources/` and `Tools/`, backed by a
  compiler log. The log must carry a `swiftc` invocation for every module
  the analyzer reads, and SwiftPM logs only what it actually compiles, so the
  stage touches those sources first to force their modules to rebuild
  (dependencies stay warm). The analyzer stage then fails when SwiftLint reads a
  different number of files than it was given. `Tests/` is not analyzed:
  SourceKit crashes expanding the Swift Testing macros when it type-checks a
  test file for the analyzer

## Gate Self-Test

The gate has an intentional red-path check, run by CI as the gate's second command:

```sh
SLOVO_GATE_SELFTEST=red swift test --disable-automatic-resolution --filter gateGoesRedWhenSelfTestArmed
```

The run must exit non-zero. That proves the gate can go red when armed.

## Cleanup Benchmark

Compare cleanup candidates with the non-product benchmark executable. A full run
takes a long time, so start it detached and let it record its answers:

```sh
swift build --disable-automatic-resolution --product slovo-cleanup-benchmark
mkdir -p tmp
nohup .build/debug/slovo-cleanup-benchmark \
  --env-file .env \
  --providers catalog \
  --judge \
  --baseline Benchmarks/cleanup/baseline.json \
  --outputs-file tmp/cleanup-answers.jsonl \
  --failure-breakdown \
  --category-breakdown \
  > tmp/cleanup-report.csv 2> tmp/cleanup-progress.log &
```

The run ends with a verdict for each model. `Benchmarks/cleanup/README.md`, "Running
the benchmark judge", explains the flags. The run survives the terminal. Start the
built binary, as above: `swift run` resets the signal handling `nohup` sets, so the
run would end with the terminal (source code, SwiftPM,
`Sources/Commands/SwiftRunCommand.swift`, `execute(path:args:)`, tag
`swift-6.3-RELEASE`). The same command resumes a stopped run from the answers file
and repeats no answered call. The report is written only when the whole run
completes, so watch the progress log. To check only that the benchmark runs, with no
network request, use `--providers passthrough` and leave out `--env-file`, `--judge`
and `--baseline`.

The benchmark reads API keys from environment variables or the optional env file,
not from Keychain. It prints aggregate latency, quality counts, and optional
failure-code counts only; transcripts and cleanup answers stay out of the report.
OpenRouter candidates and `--judge` require `OPENROUTER_API_KEY`; `passthrough` is
the local baseline and does not read network credentials.

See [cleanup-benchmark.md](references/cleanup-benchmark.md) for sample-file
format and benchmark reporting notes.

## Speech Test Corpus

A corpus of synthetic speech is published for recognition checks: dictation-style
phrases in several languages, many of them mixed speech. It lives
outside Git, as the OCI artifact `ghcr.io/akurganow/slovo-corpus`, and anyone can download it without signing in.
Install [ORAS](https://oras.land/docs/installation) (docs version 1.3), then
download the corpus into the ignored `tmp/` folder, check it and unpack it:

```sh
oras pull ghcr.io/akurganow/slovo-corpus:1 -o tmp/speech-corpus
(cd tmp/speech-corpus && shasum -a 256 -c SHA256SUMS && for t in *.tar; do tar -xf "$t"; done)
```

`meta.tar` holds the corpus `README.md`, which lists the languages, voices and
manifest fields, the license and how to credit the corpus. It also says which
clips have unreliable onsets (`split_method` `aligned`). Keep them out of onset
or timing tests. Each other tar holds one provider's clips, so unpack only the
ones you need.

A tag can be moved, so record the `Digest:` line `oras pull` prints and pull by
digest (`ghcr.io/akurganow/slovo-corpus@sha256:<digest>`) to get the exact
corpus you tested against. Never commit the audio.

## Packaging

Releases are automated from `main`; see [docs/release-ci.md](release-ci.md).
Local packaging, ad-hoc signing included, is in
[docs/release-checklist.md](release-checklist.md), "Verify packaging before
merge (optional, local)".

## Repository Hygiene

- Keep repository artifacts in English.
- Do not commit local databases, seed files, dotenv files, signing keys, tokens,
  or credential bundles.
- Keep workflow scratch notes outside Git.
- Update public docs when setup, privacy, packaging, or cleanup behavior changes.

## Manual hotkey checks (hardware-only)

The `CGEventTap` is exercised by hand — the decision logic is unit-tested via
`HotkeyDecisionCore`, but the live tap is not in CI. After changing the hotkey
tap, verify on a real keyboard:

- **fn (default):** hold fn, speak, release — text is inserted; the fn press is
  suppressed (the Globe/Emoji picker never appears).
- **fn conflict notice:** with the fn trigger selected and Slovo left running, set
  "Press 🌐 key to" in System Settings ▸ Keyboard to anything but "Do Nothing",
  then REOPEN the dropdown — the remedy line is there, directly under the hold
  hint. Set it back to "Do Nothing", reopen once more, and the line is gone. No
  relaunch and no settings change in Slovo: the notice is re-read from the system
  on every menu open.
- **fn release on an external keyboard:** hold fn, press and release other
  modifiers mid-hold, then release fn — the session ends on the fn release and
  never earlier, and never stays stuck recording.
- **Each side of ⌘, ⌥, ⇧ (six choices):** select one in Settings → General, then
  hold that exact key alone to dictate; the modifier still works normally
  system-wide (it is not suppressed), and the SAME modifier on the other side must
  NOT dictate. ⌃ is offered too, as a single entry standing for both Control keys.
- **Cross-side release:** with (say) Right ⌥ selected, hold Right ⌥ and speak,
  press and hold Left ⌥ mid-hold, then release Right ⌥ — the session must END on that
  release even though Left ⌥ still holds the ⌥ bit (the recording glyph leaves
  the recording state and the dictated text inserts), never staying stuck
  recording.
- **Retired Right ⌃:** an install that had Right ⌃ selected loads with the trigger
  at fn and the other settings kept; a translate key stored as fn then collides,
  so both keys return to their defaults.
- **Interrupt:** hold the selected modifier and press another key mid-hold
  (e.g. Right ⌘ then C) — dictation is cancelled silently (nothing inserted, no
  error, menu-bar glyph returns to idle) and the real shortcut still fires.
- **Live change:** switch the key in Settings → General while idle — the new key works
  on the next dictation with no "Preparing Speech Model" pulse.
- **Change during a hold:** hold the push-to-talk key and switch it in Settings with the
  mouse, then release — recording ends on that release, and the new key works next.
- **Translate Key, additional (the default):** hold the push-to-talk key and press
  the translate key (⌃ by default) at any point before releasing — the dictation is
  translated into the configured target (menu bar / Settings → Cleanup), and the
  menu-bar recording glyph switches to Pokoji `Ⱂ` live, at that moment; a hold
  without it is not translated and keeps the plain recording glyph.
- **Additional key already down:** with ⌃ (or fn) as the translate key, hold it
  BEFORE the push-to-talk key and dictate — it counts, and `Ⱂ` shows from the
  start. With a sided ⌘/⌥/⇧ as the translate key the same sequence does NOT
  translate: only its press during the hold is visible to Slovo, which is what the
  README and AGENTS.md say.
- **Translate Key, standalone:** turn "Use as Additional Key" off in Settings →
  General, then hold the translate key alone — it dictates and always translates,
  showing `Ⱂ` from key-down, while the push-to-talk key still dictates plainly.
- **Two keys, one pool:** in Settings → General the key selected in one picker
  reads greyed and unselectable in the other, so the two can never collide; the
  translate row shows `<push-to-talk key> +` before its dropdown only while the
  key is additional. While cleanup is on, the menu-bar dropdown's translate hint
  tracks both settings ("Add ⌃ to translate" / "Hold ⌃ to translate").

## Manual About-pane check (UI-only)

The About pane and the way Settings opens are presented through AppKit and are
not exercised in CI. After changing them, verify by hand:

- **Opens on About:** choose **About Slovo** from the menu bar. Settings opens
  on About, in front of the current app. The version line and both keycaps match
  the current build and the configured keys.
- **Last pane:** view Vocabulary, close Settings, then choose **Settings…**: it
  opens on Vocabulary. Click About in the toolbar, close Settings, and choose
  **Settings…** again: it still opens on Vocabulary. Each reopened pane shows
  its content, and the window fits that pane's height.
- **Dev-build marker:** on a dev build (`Scripts/build_and_run.sh`) the header
  version line ends with the Glagolitic capital Dobro `Ⰴ` — the marker stamped as
  the `SlovoDevBuild` Info.plist key by the launcher. A release build shows the
  plain `Version <version> (<build>)` line with no marker; the key never exists in
  a CI-packaged artifact.

## Manual auto-update checks (release-only)

The silent Sparkle pipeline is not exercised in CI (out-of-process installer,
real signatures). After a change to the update path, verify by hand:

- **Silent update:** install a previous release build into `/Applications`,
  publish a newer test release, then launch the old build. Within the hourly
  window it downloads silently — no window, no notification — and the dropdown's
  always-visible update row shows "Checking…" during the check, "Downloading
  v<next>", then the hybrid "Update Ready — v<next>" row (grey status line;
  "Restart" in white under highlight), while the resting menu-bar glyph switches
  to Nash "Ⱀ" (U+2C10).
- **Failed check and busy updater:** with the network off, a check ends on the
  grey "Update Check Failed" row ("Check for Updates…" in white under highlight)
  that stays until the next check starts. While the updater cannot check, the
  "Check for Updates…" and "Update Check Failed" rows are greyed out and do nothing.
- **App folder the user cannot write:** with the network on, copy a release build
  that has the **Install…** row and is older than the published one into a new
  folder, take the write permission off that folder (`chmod 555`), quit Slovo,
  launch the copy and click **Check for Updates…** if no check starts by itself.
  The row goes from "Downloading v<next>" to "Update Ready — v<next>"
  ("Install…" in white under highlight), the resting glyph switches to Nash "Ⱀ",
  and no window appears. **Install…** opens the updater's own window. Closing it
  brings back "Check for Updates…", and a click on that brings back "Update
  Ready". **Install Update** in the window makes macOS ask for an administrator (a
  run on macOS 27.0.1).
  The window then comes to the front with **Install and Relaunch**, which replaces
  the app and relaunches it.
- **Both apply paths:** clicking **Restart** installs and relaunches into the new
  version; ignoring it and Quitting normally installs on the way out, so the next
  launch is the new version. The app never restarts on its own.
- **Toggle off:** with Settings → General "Automatically Install Updates" off,
  Slovo fetches no appcast and downloads nothing on its own; only a click on the
  menu-bar "Check for Updates…" row runs a check. When a newer release exists,
  that check downloads it, the row offers **Restart**, and without Restart the
  update installs at the next quit.
- **Mandatory negative Team-ID check (before the first release):** feed the
  installed framework a correctly-EdDSA-signed DMG whose bundle is signed by a
  DIFFERENT Team ID — it MUST be rejected and silently discarded (nothing
  installed, no indication). This is the proof of the same-Developer-ID
  authenticity guarantee (closes design open-question OQ5).

## Manual macOS 15 floor check (oldest-OS-only)

The gate never runs on the floor: the Swift 6.3 toolchain is Xcode 26.4 or
newer, which does not install below macOS 26.2, so every CI runner and dev Mac is
newer than the oldest OS the app claims to support. No amount of green CI proves
the binary still launches on macOS 15.

**Owner:** the maintainer cutting the release.

**Trigger:** before shipping a release that touches the floor — a change to the
deployment target in `Package.swift`, to `LSMinimumSystemVersion`, to the actool
`--minimum-deployment-target` flag in `Scripts/app-bundle.sh`, or adoption of a
system API newer than the floor.

**Procedure:** package a signed build (`Scripts/sign-and-notarize.sh app`), copy
the resulting `Slovo.app` to a Mac running macOS 15 (Sequoia), and verify:

- **Launch:** the app starts with no dyld or missing-symbol error, and its glyph
  appears in the menu bar.
- **One full dictation round:** hold the push-to-talk key, speak, release — the
  cleanup answer lands in the frontmost app.
- **Update check:** the dropdown's "Check for Updates…" row completes and reports
  a result instead of an error.

**Passing:** all three succeed on the macOS 15 machine. Any failure is a floor
violation — the deployment target claims an OS the binary cannot actually run on —
not a defect of that particular Mac, and it blocks the release until either the
cause is fixed or the floor is raised to an OS that does work.
