# Release Checklist

Releases are fully automated. A push to `main` runs the pipeline in
[docs/release-ci.md](release-ci.md), which owns how a release is decided,
versioned, built and published. This checklist is what to verify *before* your
change is merged to `main`, so that the automated release it may trigger is
sound.

## The gate

What the gate runs, and how CI uses it, is in
[docs/development.md](development.md), "Gate"; the run that proves the gate
can fail is in "Gate Self-Test". Check that the Swift `test` run of
[.github/workflows/swift.yml](../.github/workflows/swift.yml) on your pull
request's merge result is green before merging.

## Conventional commits drive the release

The pipeline computes the next version from the Conventional Commits since the last
`v*` tag, so the type prefix on your commits is what decides the bump:

- `feat:` → minor, `fix:` / `perf:` → patch, `type!:` or a `BREAKING CHANGE:`
  footer → major.
- `docs:`, `chore:`, `ci:`, `refactor:`, `test:`, `style:`, `build:` → no release
  on their own; the push is verified and packaged but not released.

`CHANGELOG.md` is written by the pipeline from the same commits. The pull
request's title, after its `type(scope): ` prefix, becomes the changelog line,
so write it for a reader of the changelog.

## Verify packaging before merge (optional, local)

The signed-packaging chain only fully finishes in CI (stapling needs a clean
network), but you can verify signing locally before merging a change that touches
packaging. This never releases anything — it only produces local artifacts.

Use a stable Developer ID identity; ad-hoc signing cannot prove that TCC grants
survive a rebuild. Set `NOTARY_PROFILE` (a `notarytool` keychain profile) to
notarize locally; without it a phase stops after signing.

For local experiments only, the signing script accepts ad-hoc signing when
`ALLOW_AD_HOC_SIGNING=1` is set, and refuses it otherwise for the reason above:

```sh
ALLOW_AD_HOC_SIGNING=1 SIGNING_IDENTITY=- Scripts/sign-and-notarize.sh app
```

1. Build, sign, and notarize the app bundle:

   ```sh
   SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
     NOTARY_PROFILE="…" Scripts/sign-and-notarize.sh app
   ```

2. Staple the ticket to the app — on a networked Mac:

   ```sh
   xcrun stapler staple .build/dist/Slovo.app
   ```

3. Package the stapled app into a signed, notarized `Slovo.dmg`:

   ```sh
   SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
     NOTARY_PROFILE="…" Scripts/sign-and-notarize.sh dmg
   ```

4. Staple the ticket to the DMG — on a networked Mac:

   ```sh
   xcrun stapler staple .build/dist/Slovo.dmg
   ```

Confirm both `notarytool` submissions report `Accepted`, then verify the signed,
stapled artifacts:

```sh
codesign --verify --deep --strict --verbose=2 .build/dist/Slovo.app
codesign --verify --verbose=2 .build/dist/Slovo.dmg
spctl --assess --type execute --verbose .build/dist/Slovo.app
xcrun stapler validate .build/dist/Slovo.app
xcrun stapler validate .build/dist/Slovo.dmg
```

## Manual behavior checks

- first launch shows setup only when required permissions are missing.
- Microphone and keyboard control (its names in System Settings are in
  `README.md`, "Requirements") prompts or deep links lead to the correct System
  Settings panes.
- Input Monitoring is shown only as targeted hotkey recovery after an event-tap
  startup failure.
- TCC grants survive rebuild when the signing identity is stable.
- The menu-bar icon renders through `NotoSansGlagolitic-Regular`; recording,
  processing, and idle states are visually distinct.
- Holding the configured push-to-talk key (`fn` by default) starts capture,
  releasing it stops capture, restores audio, and inserts text into a normal
  text field.
- A dictation leaves the previous clipboard in place.
- Nothing waits on a cue: the microphone opens without waiting for Start, and
  releasing the key ends the recording about 0.1 s later, not after the sound.
- A press while the speech model is still loading ("Preparing Speech Model") is
  refused: no microphone and no cue, and the loading glyph keeps pulsing.
- Switching keyboard control off while Slovo runs leaves typing in other apps
  working, and the menu shows "Slovo Setup Required" with no alert. After switching it
  on again and opening the Slovo menu, or clicking "Retry Setup" there, the next
  dictation inserts text.
- **First run downloads the model once.** Every step below is read from one stream,
  opened before Slovo launches:
  `log stream --level info --predicate 'subsystem == "com.slovo.app"'`.
  - Quit Slovo. Remove `~/Library/Application Support/slovo/models`. Run
    `tccutil reset Microphone com.slovo.app` and
    `tccutil reset Accessibility com.slovo.app`.
  - Launch. The menu bar shows "Slovo Setup Required" and the log shows
    `onboarding pending`.
  - Grant Microphone, then keyboard control, from that menu while the model
    downloads. Request Keyboard Control Access opens System Settings; grant it
    there, then open the Slovo menu again.
  - The log shows exactly one `asr.modelLoad state=started` and one
    `state=finished ms=… source=download`, then `production composition started`.
  - The first dictation afterwards inserts text.
- **A rebuild reuses the model already loaded.** Same stream, model left in the
  cache from the check above:
  - Quit Slovo. Run `tccutil reset Accessibility com.slovo.app`. Launch.
  - The log shows one `asr.modelLoad state=started`, one
    `state=finished ms=… source=cache`, and `onboarding pending`.
  - Click "Retry Setup" in the "Slovo Setup Required" menu. Wait for the next
    `onboarding pending` line, then click it once more.
  - Neither click logs a new `asr.modelLoad state=started`.
  - Grant keyboard control from that menu and open the Slovo menu again. The log shows
    `production composition started` and still no new `asr.modelLoad` line.
  - The next dictation starts immediately, with no "Preparing Speech Model" pulse.
- **A failed first load retries on its own.** Same stream:
  - Quit Slovo. Remove `~/Library/Application Support/slovo/models`. Turn the
    network off. Launch.
  - The log shows `asr.modelLoad state=failed` lines at growing intervals and the
    glyph keeps pulsing.
  - Press the push-to-talk key. No orange microphone indicator appears in the menu
    bar and no cue plays.
  - Turn the network on. Within about a minute the log shows a new
    `asr.modelLoad state=started`; `state=finished ms=… source=download` follows
    when the download completes. The pulse then stops, and the next dictation
    inserts text.
- **A cached model loads offline.** Same stream, model left in the cache from the
  check above:
  - Quit Slovo. Turn off Wi-Fi (and any wired network). Open the log stream. Launch.
  - The log shows one `asr.modelLoad state=started` and one
    `state=finished ms=… source=cache`.
  - The first dictation inserts text. Turn the network back on.
- **A missing model file is downloaded again.** Same stream, model cached, network on:
  - Quit Slovo. Delete one file inside
    `~/Library/Application Support/slovo/models/models/argmaxinc/whisperkit-coreml/openai_whisper-large-v3-v20240930_turbo_632MB/AudioEncoder.mlmodelc/`
    (for example `weights/weight.bin`). Launch.
  - The log shows `state=finished ms=… source=download`; the file is back.
  - The first dictation inserts text. The next launch shows `source=cache`.
- The stuck loading pulse — a gated pipeline replaced by one that needs setup —
  requires losing a permission while the speech model loads, so it is not checked by
  hand.
  `.agents/rules/review-contracts-dictation.md` holds the contract for a reviewer.
- Changing the recognition language in Settings → General while idle applies to the
  next dictation with no "Preparing Speech Model" pulse and no model reload, and
  that dictation recognises in the new language.
- With Sound Cues on, Start plays once capture and recognition are ready. Speech
  begun at key-down reaches the transcript from its first word. Output is muted
  after Start, not before.
- With Sound Cues on, the first-run log stream shows `cue.requested` then
  `cue.completed` for Start and for End, as plain text and not `<private>`.
- End is queued at key-up — it marks the end of AUDIO RECORDING, not a successful
  transcription — and comes just after the glyph change rather than trailing the text.
  It never delays cleanup or translation.
- Sound Cues follows the macOS alert-volume setting at zero, middle, and maximum;
  turning it off in either General Settings or the adjacent menu switch silences
  Start, End, and Error on the next dictation.
- A user-muted output stays muted, intentional cancellation is silent, and each
  red dictation-failure glyph produces one Error cue. Update-install failure does
  not use the dictation cue path.
- On an output device with no mute or volume control macOS can set, the
  dropdown's **Mute Audio While Dictating** item and the Settings toggle are both
  disabled with their checkmark kept, and Settings states the reason. On the
  built-in output both are enabled.
- With a 4-channel USB audio interface as the system input, a microphone on input
  1 and then on input 2 each inserts text. Audio played through the interface's
  loopback pair while the key is held stays out of dictation. A stereo webcam
  microphone still inserts text.
- The dropdown's **Microphone** submenu lists System Default, then each input
  device, and checks the choice. Choosing a device records from it on the next
  dictation. With that device unplugged, dictation records from the system default
  with no failure glyph, no row is checked, and Settings → General names both
  devices; replugging clears the line. The choice survives a relaunch.
- Silence plays Start, End, then Error — the recording did end, so End belongs —
  and the log line shows `plan=silent`, nothing is inserted. A failure DURING
  recording plays Start then Error alone, since no recording ended. A later
  cleanup or insertion failure plays Start, End, then Error in FIFO order.
- Secure-input fields fail closed without writing transcript text to the
  clipboard.
- Offline, refused, unavailable, or misconfigured cleanup, a reply that broke off
  or has nothing visible in it, or a request that runs past its time limit
  (10 seconds for the shortest text, growing with its length up to a minute)
  falls back to the raw transcript and preserves the user's words.
- An Error cue on a dictation that DID insert text means cleanup failed and the raw
  transcript was used. The same stream names the cause:
  `cleanup.failure kind=… status=… ms=…` for a provider failure, or
  `cleanup.failure kind=unexpected` for an error that is not a provider failure,
  then `cue.error reason=cleanupUnavailableInsertedAsSpoken`.
- The key-scope request and the Keychain read follow [docs/privacy.md](privacy.md),
  "Keychain" and "Cloud Cleanup": check that the request goes out once the
  hotkey is ready, before any dictation, and only while Clean Up Dictation is
  on.
- `biasTerms` reach the transcriber path on a real on-device run. The switch ships
  OFF, so this needs Settings → General → "Vocabulary Bias (Experimental)" turned
  ON first; otherwise the pass exercises only the unbiased path. Efficacy and
  safety are decided by the vocabulary-bias gate below, not by this plumbing check.
- cleanup substitutes NOTHING into a phrase of ordinary words that collide with
  short vocabulary entries (dictate plain-English sentences using words like
  "rooms", "cop", "ads" in their everyday sense). The cleanup prompt lists EVERY
  vocabulary term, and its "never introduce a term the speaker did not say" guard
  was written when that list was a quarter as long as it was when this check was
  added; nothing automated measures spurious substitution, so this is the only
  place it is checked.
- privacy holds: raw audio stays local, nothing leaves the Mac that
  [docs/privacy.md](privacy.md) does not list, secrets are never logged, cleanup
  is always attempted through OpenRouter while it is on, and fallback inserts the
  raw transcript only when cleanup is unavailable, refused, or misconfigured.

## Vocabulary bias — on-device gate (experimental toggle)

Efficacy and safety of the bias prompt are decided here, not by unit tests: the
prompt rides EVERY decode window. The switch ships OFF, so the biased arm exists
only once Settings → General → "Vocabulary Bias (Experimental)" is turned ON —
turn it on for the vocabulary-bias gate, and leave it off afterwards unless that gate passed.
The app retains no raw audio and has no file-replay command, so the two arms are
two LIVE passes, not two decodes of one recording. Write down a fixed five-item
phrase set — a >30 s phrase, two medium phrases, a bare-acronym phrase, and a
silent hold — and dictate that same set twice: once with the toggle ON, once with
it OFF, speaking each item the same way in both passes. The criteria below are
per-arm telemetry, so they never require the two arms to agree word for word:

- every phrase comes back non-empty and matches the dictated source, modulo the
  vocabulary terms themselves.
- zero temperature fallbacks on both arms.
- `ru` detected on every window on both arms.
- the confirmed boundary advances past 30 s on the >30 s phrase on both arms.
- a SILENT hold with the toggle ON yields an empty transcript and inserts nothing
  — now via the silence gate, which decides before the tail decode on both arms.
- a NORMAL-voice dictation at arm's length WITH THE TOGGLE ON still transcribes.
  This probes the silence gate's boundary rather than fixing a floor on whispers:
  occasionally trimming genuinely quiet speech is accepted product behavior.

Any failure keeps the toggle off. A recorded-audio replay harness — decoding one
captured file through both arms — would be the stricter instrument and remains
the natural next step for this gate.

Supersession note: a 2026-07-02 A/B concluded that WhisperKit + turbo returns
deterministically EMPTY output for ANY non-nil `promptTokens` (recorded then as
"turbo prompt bug, #24"). The 2026-08-12 run contradicts the "ANY": a 96-token
prompt produced size-dependent, NON-empty failures — single mega-segments and
hallucinated transcript prefixes. This gate discriminates the sampling-headroom
model — prompt tokens are spent inside the window's 223-iteration budget, so an
oversized prompt truncates decoding — against that July claim.
