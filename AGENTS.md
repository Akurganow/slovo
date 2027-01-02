# Agent & contributor guide

This file is the shared brief for anyone changing Slovo — human contributor or AI
coding agent. It follows the [agents.md](https://agents.md) convention: it states
what the app must do and the invariants a change must never break. For the human
workflow (setup, tests, packaging, the pull-request checklist) see
[CONTRIBUTING.md](CONTRIBUTING.md); for the licensing terms see
[LICENSE](LICENSE).

## Glossary

Each term has one meaning. The repository names that meaning with that term and
no other word.

| Term | What it is | What it is not |
| :-- | :-- | :-- |
| dev build | The signed app that `Scripts/build_and_run.sh` builds at `.build/dev-run/Slovo.app` and runs from there. Where no local build is possible, the app that the `dev-build` label builds | A release build |
| release build | The app the release pipeline builds, signs, notarizes and publishes with a release. Sparkle updates it | A dev build |
| release | A version the release pipeline publishes after a merge with a release header | A dev build or any local build |
| release header | A commit header that the release pipeline treats as a release: `feat:`, `fix:` or `perf:`, with or without a scope, or any commit marked breaking by `!` or a `BREAKING CHANGE` footer | A releasable change |
| releasable change | A change to what the release build contains or does: product code under `Sources/`, a resource, a bundled notice or a linked dependency | A change only to docs, CI, tests, `Tools/` or a script that no release step runs |
| owner's check | The owner's live use of a dev build before a merge | The gate, or a change review |
| gate | The `test` job of `.github/workflows/swift.yml` (`.agents/rules/verification.md`) | A product gate, which is always named with its qualifier, such as the dictation gate |
| change review | An independent review of a change, made by a separate agent or person, by a method chosen for the change | The review bot's pass, or the owner's check |
| review bot | The automated reviewer, configured by `.coderabbit.yaml`, that comments on a pull request | A change review |
| role | An agent that a caller fires and that runs unattended | An interactive session |
| caller | What fires a role and carries the facts of its environment | Part of the repository: its text lives outside the tree |
| interactive session | A session a person drives in chat | A role |
| department | A topic that `LAWMAN.md` lists under "Departments", with the document that judges it | A rule file, or the role that audits the topic |
| precedent | A recorded Lawman ruling under `.lawman/precedents/` | A rule |
| benchmark judge | The cleanup benchmark's scoring of a cleanup answer against its references | An agent's own grading |
| cleanup | The model step that rewrites the raw transcript in the chosen writing style, and translates it when asked | Recognition |
| raw transcript | The final transcript of recognition | A cleanup answer |
| cleanup answer | The text one cleanup attempt returns for a dictation | A reference |
| cleanup check | The comparison of a cleanup answer with the raw transcript, which the decision model Jev makes after each cleanup in the app | The benchmark judge |
| raw mode | Cleanup effectively off: the Clean Up Dictation toggle is off, or no OpenRouter key is set | A cleanup failure |
| cleanup failure | A provider, network, refusal or configuration error, after which Slovo inserts the raw transcript | A bad cleanup |
| bad cleanup | A cleanup answer that responds to or acts on the dictation, or loses its meaning | A cleanup failure, or a change that keeps the meaning |
| filler | A word that only fills a pause, such as «ну», «короче» or "um" | The same word where it carries a meaning, a doubt or an emotion |
| clumsy phrase | The right words in the wrong order or wrongly linked: «про конкретно эту диктовку» for «конкретно про эту диктовку» | A slip, or a casual word |
| slip | A wrong word, or a wrong form of a word, that the speaker says without noticing: «кнопка не нажимался» | A clumsy phrase, a self-correction or a recognition error |
| self-correction | A correction the speaker makes aloud: «в пятницу, ой, нет, в четверг» | A slip |
| false start | A phrase the speaker begins, drops and at once says another way | An abandoned thought |
| abandoned thought | A phrase the speaker leaves unfinished and replaces with nothing | A false start |
| recognition error | Text that differs from what the speaker said, a phrase nobody said included | A slip, or an English term written in Cyrillic |
| writing style | Casual, Formal or Chat, the form cleanup writes in | Translation |
| reference | The text that a cleanup answer for one benchmark sample is scored against, in one writing style | A baseline |
| baseline | The recorded per-model scores in `Benchmarks/cleanup/baseline*.json` | A reference, or the old version's result before a fix |
| post-release run | The paid run of `.github/workflows/cleanup-benchmark.yml` over every cleanup catalog model. It starts after a release that changes a file its `changes` job lists, or on a manual dispatch on `main`. It records the baselines, or opens a pull request for them | The test suite, or a batch run while tuning |
| mixed speech | Speech that switches language within one utterance, in any language the speech model supports | Russian with English only |
| dictation length | The number of characters of transcript that cleanup processes | A duration of speech |
| vocabulary | The user's list of terms in Settings → Vocabulary | A language's word list |
| pronunciation | How a vocabulary term is said, in the International Phonetic Alphabet. The cleanup model writes it once for each term, and only the sound-alike search reads it | The raw transcript |
| vocabulary hint | A line of the cleanup prompt that names a vocabulary term the transcript may hold | The language hint |
| language hint | The keyboard input-source language, sent to cleanup as advice | A vocabulary hint, or the recognition language |

## Standing owner directives

Non-negotiable working rules from the project owner, recorded here so they never
have to be repeated. Every agent and contributor follows them without being asked.

1. **Refactoring bar.** A refactoring must shrink the code OR shrink cognitive
   load; the two must never both grow in one change. At least one strictly
   decreases.
2. **Legacy dies in the same commit that makes it legacy.** Never park removed or
   superseded code "on disk pending deletion approval" — no build-excluded
   corpses, no "delete later" comments. The change that makes something legacy
   deletes it.
3. **The owner manually verifies every deliverable.** Any work, a role's or an
   interactive session's, is done when its pull request is merged, after the
   owner's check of its dev build where the change needs one. An interactive
   session merges only on the owner's word in its chat, and a role never merges
   (see "Dev builds" and "The path to done" below).
4. **Design attractor: data-driven.** Prefer directions that centralize state as
   data and derive views/effects as projections of it (reducers/selectors idiom:
   view = f(state), a single mutation path, effects as data). An attractor, not a
   straitjacket — but when several designs fit, pick the one that moves this way.
5. **Milliseconds never justify complexity; reliability does.** A mechanism whose
   only benefit is shaving time off an edge case is not worth building. A
   mechanism that makes the app safer or more reliable earns its keep — but the
   more moving parts, the likelier the failure, so always prefer the smallest
   mechanism that delivers the reliability.
6. **Documentation first.** Read the official documentation before the source;
   read the source only where the documentation does not answer.
7. **Nobody checks their own work.** Implementing, reviewing and declaring
   done are three different agents or people.
8. **Prefer a mature dependency over hand-rolled code.** Hand-rolled code
   carries a comment saying why no dependency fits. No automated finding
   proposes a new dependency: vetting one is a person's decision.
9. **Strict about our own data, never strict at the agent.** Enforce in code,
   not in instructions to a model. Where reliability matters, the agent
   selects rather than restates.
10. **Published history is never rewritten.** Commit identity is whatever the
    environment produces.
11. **Versions are never moved by hand.** The release tooling moves them.
12. **The merge is the release confirmation.** A merge with a release
    header publishes on its own. Never build a switch that stops a merged change
    from publishing.
13. **Attribution may name the model and the tool that produced a text,
    anywhere. A session link never appears in anything published:** it opens
    only for the owner, so to anyone else it is noise.

## Product intent — how the app must work

Slovo is a private, on-device push-to-talk dictation app for macOS. One dictation:

1. **Key down** — microphone capture AND speech recognition both start immediately.
2. **While the key is held** — recognition receives audio continuously and
   transcribes live (low latency).
3. **Key up** — recording ends with the audio buffer being filled, up to about
   0.1 s later, so the end of the last word is kept. The transcript is already
   ready, or nearly ready.
4. **Immediately after key up** — cleanup runs (via OpenRouter), and the cleanup
   check compares the answer with the raw transcript. After a doubtful
   answer the transcript is cleaned again, up to three attempts in all within one time
   limit, and the best answer is inserted. Nothing on screen says that cleanup was
   repeated, or that the answer stayed doubtful or went in unchecked.
5. **Cleanup is always attempted while the cleanup setting is on (the default).**
   With cleanup on, the raw transcript is inserted directly only on a genuine
   cleanup failure (unavailable / refused / misconfigured / provider or network
   error). Raw mode is a first-class mode, not a cleanup failure: with the
   "Clean Up Dictation" toggle off (menu bar or Settings), or with no OpenRouter
   key configured, the raw transcript is inserted once at key-up with zero
   network requests; translation is unavailable there. The cleanup setting is
   read once, when recording begins.
6. The final text — cleaned when cleanup is on, raw in raw mode — is inserted
   into the focused app.

What the owner expects of a cleanup answer is in `.agents/rules/cleanup-intent.md`.
Writing styles and punctuation come from the cleanup prompt and its examples.
Code trims only the edges of the cleanup answer.

Clarifications:

- **"Live" means LOW LATENCY (text ready at key-up), NOT a visible running
  transcript.** No overlay, no partial text on screen. In BOTH modes the final
  text is inserted exactly once at key-up: the cleanup answer while cleanup is on
  (raw only on a genuine cleanup failure), the raw transcript in raw mode.
- **A press made while the previous dictation is still being processed is
  refused, not queued.** Nothing happens: no microphone, no cues, no failure
  glyph, and releasing the key does nothing either. Slovo judges a press by the
  moment it was made, so a press made an instant before the previous dictation
  finished is refused too. A cancelled hold leaves the same brief wind-down.
  The next press dictates normally.
- **A press made before the speech model is loaded, or before macOS has answered
  the request for its list of audio components, is refused too.** The first
  microphone start of a process waits for that list without a timeout (a stack
  sample on macOS 27.0.1). The press opens no microphone, mutes nothing and plays
  no cue, and it leaves the menu bar on the pulsing loading glyph with the status
  line "Preparing Speech Model".
  After a failed load Slovo retries on its own, with growing pauses, and
  shows no separate failure state.
- **Translate hold.** Translation is driven by a configurable **translate key**
  (Control by default), drawn from the same pool as the push-to-talk key and
  never the same key — the two settings are mutually exclusive. By default it is
  an *additional* key: press it at any moment while the push-to-talk key is down
  and that one dictation translates. Slovo sees ⌃ and fn in every keystroke, so
  they also count when already down as the hold begins; a sided ⌘, ⌥ or ⇧ is
  noticed only when that key itself moves, so it must go down during the hold.
  With "Use as Additional Key" off it is *standalone* — a push-to-talk key of
  its own whose every dictation translates, while the main key keeps dictating
  plainly. Either way the single cleanup step also translates the result into
  the target language chosen in Settings or the menu-bar dropdown, then inserts
  it. A plain hold (translate key untouched) must never translate, and translate
  requires that the app is not in raw mode — in raw mode the translate key adds
  no translation to the dictation. The defaults preserve today's behavior
  exactly.
- **Recording glyph family.** The recording glyph names the mode: the Glagolitic
  letter Cherv "Ⱍ" (U+2C1D) while a plain hold records with cleanup on, Glagoli
  "Ⰳ" (U+2C03) in raw mode (either cause), and Pokoji "Ⱂ" (U+2C12) while a dictation is set to translate — from the moment an
  additional translate key joins the hold (live, mid-hold), or from key-down for a
  standalone translate hold, so the mode is visible at a glance. Raw wins over
  translate: in raw mode the glyph stays Glagoli. The resting idle glyph
  shows Slovo "Ⱄ" (U+2C14) normally, swapping to Nash "Ⱀ" (U+2C10) while a
  downloaded update awaits **Restart** or **Install…**. The failure glyph "Ⱁ"
  (U+2C11) is unchanged.
  During a hold the glyph follows the current switch, not the setting the
  dictation began with. A failure flash during a hold that goes on lasts its
  moment, then the glyph shows what is happening: recording while the key is
  held, processing after key-up. After a failure that cut the recording short,
  no recording glyph returns.
- **Mute Audio While Dictating.** A switch in Settings → General and in the menu-bar
  dropdown (on by default) silences system audio output while the key is held and
  restores it afterward; turning it off leaves system audio untouched during
  dictation. On an output device where macOS can set neither the mute nor the
  volume, both switches are disabled and Settings explains why.
- **Microphone.** A **Microphone** choice in Settings → General and in the
  menu-bar dropdown picks the input device dictation records from. It offers
  System Default (the default) or one specific device, remembered across launches.
  When the chosen device is not connected or has no input, dictation records from
  the system default with no failure glyph and no cue. Only Settings says so,
  naming both devices. A change applies from the next dictation; a dictation in progress
  keeps its device.
- **Settings during a hold.** A dictation keeps the settings it had when its
  recording began: the Clean Up Dictation toggle, cleanup model,
  writing style, target language, Mute Audio While Dictating and
  recognition language. A change made during a hold applies from the next
  dictation. A hold that began with cleanup on sends its transcript for cleanup
  even if cleanup is switched off before key-up.
- **Sound cues.** A switch in Settings → General and beside Mute Audio While
  Dictating in the menu-bar dropdown, on by default. Its behaviour is in
  `.agents/rules/sound-cues.md`.
- **The copied clipboard comes back after the paste.** Slovo puts back what the
  user had copied once it sees the inserted text land in the focused field, or 3 s
  after the text was sent. Until then the clipboard holds the dictated text, and
  any newer write wins. A press during that pause dictates; quitting Slovo puts the
  copied contents back first.
- **Empty result** (key held but only silence): the menu bar briefly shows the
  red failure glyph "Ⱁ" (U+2C11), nothing is inserted, and cleanup is never
  called — an empty or whitespace-only transcript must reach neither OpenRouter
  nor the pasteboard. There is no alert dialog or persistent notice; when Sound
  Cues is on, the non-focus-stealing Error cue accompanies the glyph. The one
  exception is the accepted quiet-room stray phrase of
  `.agents/rules/sound-cues.md`.
- **Errors surface through the menu-bar icon/status and the optional Error audio
  cue** — never an alert dialog or focus-stealing notification. Slovo types into
  the user's current app; stealing focus destroys the workflow it exists to serve.
- Runs fully on-device for recognition (privacy). Must recognize mixed speech
  at quality at least the current Whisper large-v3 level (see principles).

## Non-negotiable principles

1. **Intent is primary.** Understand the *real* intent behind a request or issue.
   Never reinterpret, substitute, or "translate" it into a more convenient concept.
   If the intent is genuinely ambiguous, ask before building — do not
   guess-and-assemble.

2. **Do not react — engineer.** Do not jam the intent into the first
   implementation that seems to fit. That is not engineering.

3. **Prepare before acting.** Real engineering starts with preparation: formulate
   the task/problem explicitly, establish the full requirement set, research the
   reality, and evaluate options against the requirements *with evidence*. Only
   then act. Do not run to demolish.

4. **Do not replace a component without proof.** Do not swap out a working
   component (e.g. the ASR engine) unless you have proven both that the change is
   *necessary* and that the replacement is the *best* choice for the task.

5. **"Do not break" is implicit in every task.** "Do not break" ≠ "break and then
   fix." Never degrade working functionality as a step toward a goal.

6. **Do not regress quality.** Recognition and output quality must be at least as
   good as today's. For Slovo specifically: mixed speech must keep working in
   every language the speech model supports, as it does today, and recognition
   quality must be at least the current Whisper large-v3 level.

7. **Ground decisions in evidence.** Read the official documentation. Do not assert
   confidently without proof; state what you actually checked and what remains
   unverified. Root-cause evidence holds for any install, never for one machine's
   state. Users' logs cannot be obtained, so a reported fault is reproduced on a
   dev build.

8. **Communicate in plain, behavior-level language** — describe behavior the user
   observes, not internal code or jargon.

## Engineering process

### Dev builds

A dev build is the app the owner checks before a change ships. A change that
alters how the app behaves or looks, so that it could break, misbehave or look
wrong, needs a dev build and the owner's check. A refactoring that the
unchanged tests cover needs neither. Every dev build comes with numbered check
steps for the changes it carries, so the owner knows exactly what to check.

It is built locally where a local build is available, and by the `dev-build`
label on the pull request where none is. A role never runs `Scripts/build_and_run.sh`, so its
pull request gets the dev build from the label. A fork's pull request needs a
local build, because the packaging job runs only when the pull request's head is
in this repository.
Release builds are made only on GitHub, by CI, after a pull request merges
([docs/release-ci.md](docs/release-ci.md)). A local or dev build is never a
release. The `dev-build-check` skill holds the commands, the verification and
the steps for the owner's check.

### Decide RED→GREEN by Cynefin

Before starting a RED→GREEN cycle, classify the change with Cynefin and decide
whether the cycle is warranted at all:

- **Clear/Obvious domain** — an elementary edit whose correctness is directly
  observable (one wire field, a constant, a list entry, a doc line): skip the
  RED→GREEN ceremony. Make the change and verify it directly — a focused
  assertion, a one-shot live check against the real dependency, or plain
  inspection. Example: adding `reasoning: {effort: "none"}` to the OpenRouter
  request body, verified by one live call per catalog model.
- **Complicated/Complex domain** — behavior can regress invisibly, interactions
  or concurrency are involved, or the failure mode is not directly observable:
  full RED→GREEN applies (proven-red test first, then the fix).

### Tests must be able to fail

Whenever a test is written (either path above), it must be demonstrably able to go
red on broken code. A test that stays green on both the correct and a mutated
implementation proves nothing — prove RED before GREEN, and document the concrete
breakage each regression test catches. The rest of what a test must earn is in
`.agents/rules/tests.md`.

### The path to done

1. Work on a branch.
2. Run several change reviews, each by a separate agent. The agent doing the
   work picks the review methods that fit the change, from the skills and
   plugins its harness offers. A prose review for a text change is one example.
3. If the change needs a dev build and a local build is available, build the
   dev build. Then comes the owner's check.
4. Push the branch and open a draft pull request, whose merge result passes the
   gate (CI's Swift `test` run, `Scripts/diagnose.sh` on a macOS runner).
5. If the change needs a dev build and no local build is available (a role, a
   cloud session), add the `dev-build` label to the pull request. Then comes
   the owner's check.
6. Mark the pull request ready. The review bot reviews it, unless a bot account
   opened it.
7. Merge on the owner's word.

A change to the app after the owner's check repeats the dev build and the
check. Parked branches are not a deliverable. An interactive session pushes a
branch only when the owner asks, and merges only on the owner's word in its
chat. No role ever pushes to `main` or merges
(`.agents/rules/boundaries.md`, "Decisions that need a person").

### New checks

A new gate stage, lint rule or a new stop condition in a role's run goes in
only on the owner's agreement.

### License compliance is part of every change

Slovo is GPLv3. Any change that adds, removes, or updates a dependency,
bundles a new resource, or brings in external code must keep the license
posture correct IN THE SAME CHANGE: verify the component's license is
GPLv3-compatible, and keep the third-party notices artifact (and the
README license section) current so every shipped component's copyright and
permission notice travels with the binary. Never vendor code or assets
whose license is unknown or incompatible (e.g. PolyForm Noncommercial —
a real trap already caught once: Lightning-SimulWhisper).

### Before you open a pull request

- A releasable change gets a `feat:`, `fix:` or
  `perf:` header on the pull request title and on the single commit. A commit
  with no release header merges green and releases nothing.
- No commit message carries a CI skip instruction: `[skip ci]`, `[ci skip]`,
  `[no ci]`, `[skip actions]`, `[actions skip]`, or a `skip-checks:true` or
  `skip-checks: true` trailer. Describe a skip in words, never with a token.
  Whoever commits checks the message before every commit.
- Cite CI's Swift `test` run on the pull request's merge result by number and
  conclusion. A local `Scripts/diagnose.sh` is never something to ask the owner
  for.
- Keep raw audio local, and send off the Mac only what `docs/privacy.md`, "Data
  Paths", lists; change that table in the same change that adds a datum or a
  request.
- Never commit secrets, local databases, seed files, or signing material.
- Update the docs when user-visible behavior, setup, privacy, or the release
  workflow changes.

The `open-pull-request` skill holds the reasons, their sources and the checks.
See [CONTRIBUTING.md](CONTRIBUTING.md) for the full checklist and commands.

## This repository's own machinery

`LAWMAN.md` is the constitution Lawman's agents read over this repository,
and it names the rule files they load before they change code.

What agents share is in `.agents/rules/`, one file per job, and in
`.agents/skills/`, one directory per procedure. `.claude/rules` and
`.claude/skills` are links into them, so there is one text rather than two that
drift apart. The front matter of a rule file is described in
`.agents/rules/context.md`.

What fires an agent, and how often, belongs to its caller: see
`.agents/rules/context.md`, "The context standard".

No role makes these writes. A person makes all of them, and an interactive
session makes the first two on the owner's word in its chat:

- merging a pull request, which every change a role makes needs to reach
  `main`, and which starts every release;
- creating a label;
- renaming or deleting a label;
- creating, changing or deleting a caller.

The lists below name every rule file and every skill, for a harness that does
not read their front matter.

Rules:

- `.agents/rules/boundaries.md` — Paths closed to hand edits, what never enters the tree or a published page, and the decisions that need a person, or an interactive session on the owner's word.
- `.agents/rules/verification.md` — The gate CI runs, what a green run does not prove, and what a result may claim.
- `.agents/rules/context.md` — Precedence between instruction texts, and the standard every agent instruction in this repository is written to.
- `.agents/rules/claims.md` — What a sentence about an outside system must cite beside it.
- `.agents/rules/tests.md` — What a test must earn beyond being able to fail, and how a review judges a test.
- `.agents/rules/design-vocabulary.md` — Words for a design objection, and the shapes in this tree that already have a recorded reason.
- `.agents/rules/text-residue.md` — What a code generator leaves behind in comments, names, tests and docs, and how each kind is measured.
- `.agents/rules/review-contracts.md` — How a review contract is written and judged; the contracts are in the review-contracts-* files.
- `.agents/rules/review-contracts-dictation.md` — Contracts of the hotkey and dictation path, speech recognition, audio capture and sound cues.
- `.agents/rules/review-contracts-interface.md` — Contracts of the menu, the glyph, the status item and the Settings panes, key removal and About included.
- `.agents/rules/review-contracts-updates.md` — Contracts of the updater and its menu row.
- `.agents/rules/review-contracts-cleanup.md` — Contracts of the cleanup wiring, the OpenRouter key and the benchmark's trigger list.
- `.agents/rules/review-contracts-build-release.md` — Contracts of packaging, the plists, the release and benchmark workflows, the notices and the package manifest.
- `.agents/rules/sound-cues.md` — How sound cues and Mute Audio While Dictating behave during a dictation.
- `.agents/rules/cleanup-intent.md` — What the owner expects of a cleanup answer, what cleanup repairs, what it leaves, and what a writing style may change.
- `.agents/rules/cleanup-work.md` — How to change the cleanup prompt, its examples or the cleanup benchmark, and how to judge the result.

Skills:

- `.agents/skills/dev-build-check/SKILL.md` — Decide whether a change needs a dev build, build and verify it, prove it carries the branch's change, and write the owner's check steps. Use before asking the owner to check a change.
- `.agents/skills/open-pull-request/SKILL.md` — Check a change before its pull request opens: the commit header, CI skip instructions and the CI run to cite.
- `.agents/skills/cleanup-prompt-change/SKILL.md` — Change the cleanup prompt or its examples to alter model behaviour, and prove the result on the benchmark without wasting paid runs.
