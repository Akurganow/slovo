---
description: The gate CI runs, what a green run does not prove, and what a result may claim.
alwaysApply: true
---

# Verification: the gate and what it does not prove

The commands CI runs as the gate, what each proves, which CI run covers a
commit, what a result may claim, what the gate rejects, and what a green run
leaves unproven. CI's own invocation is recorded in
`.github/workflows/swift.yml`. Every other environment's invocation lives in
its caller.

## The gate

The gate is the `test` job of `.github/workflows/swift.yml`. It runs two
commands, and both must hold.

1. `Scripts/diagnose.sh` exits 0. It runs every stage below without failing
   fast, prints `--- PASS: <stage>` or `--- FAIL: <stage>` for each, and ends
   with the complete failure set.
2. The armed gate-integrity run exits non-zero:

   ```sh
   SLOVO_GATE_SELFTEST=red swift test --disable-automatic-resolution --filter gateGoesRedWhenSelfTestArmed
   ```

   It proves the test stage can go red. A test stage that ran nothing would
   pass `Scripts/diagnose.sh` and fail here.

### Stages of `Scripts/diagnose.sh`

| Stage | Run by, and passes when | What it proves |
| :-- | :-- | :-- |
| `swift-build` | `swift build --disable-automatic-resolution`, with cache, configuration and security paths under `.build/`; exits 0 | Every target compiles against the checked-in `Package.resolved`. Every Swift target compiles with warnings as errors, complete strict concurrency checking and actor data-race checks (`Package.swift`). It lints nothing: lint is the `strict-lint` stage |
| `swift-test` | `swift test --disable-automatic-resolution`, same paths; exits 0 | The test targets build, and every test runs and passes |
| `cleanup-benchmark-cli` | `Scripts/check-cleanup-benchmark-cli.sh`; exits 0 | The benchmark executable runs one sample through its pass-through provider and prints its CSV header and one passing row. It runs the built binary, which `swift-build` never does |
| `strict-lint` | `Scripts/lint.sh`; exits 0 | Every stage of the next table passed |

### Stages of `Scripts/lint.sh`

Each passes when `Scripts/lint.sh` prints `--- PASS: <stage>` for it.

| Stage | What it proves |
| :-- | :-- |
| `explicit-target-imports` | Every module imports only the targets it declares as dependencies. The build of `swift-build` does not check this |
| `bash-syntax:<script>` | `bash -n` parses each script under `Scripts/` |
| `plist-lint` | `plutil -lint` parses `Resources/Info.plist` and `slovo.entitlements` |
| `prompt-examples-schema` | `xmllint --schema` validates every file under `Sources/SlovoCore/Resources/PromptExamples` against `Lint/schemas/prompt-examples.xsd`: the root, the element order, and one non-empty text per style |
| `ast-grep-scan` | No file under the scanned paths holds a construct that a rule under `Lint/rules/` bans. `sgconfig.yml` lists the rules, and every rule has severity `error` |
| `jscpd-scan` | jscpd, with `.jscpd.json`, finds no clone under the paths that file names: a block of Swift code repeated token for token over at least jscpd's `min_tokens` tokens and `min_lines` lines. `jscpd --config .jscpd.json --debug` prints both values (`jscpd --help` of jscpd 5.4.4). One clone fails the stage, and so does a scan that reads no file |
| `swiftlint-strict` | SwiftLint's command plugin lints the configuration's whole `included:` set in strict mode, `Package.swift` among it, so a warning fails |
| `swiftlint-compiler-log` | After every Swift file under `Sources` and `Tools` is touched, a verbose build exits 0, writes its log to `.build/swiftlint-compiler.log`, and prints the modules with a compiler invocation in it. That every analyzed file has one is checked by `swiftlint-analyze` |
| `swiftlint-analyze` | SwiftLint's analyzer rules pass in strict mode on every Swift file under `Sources` and `Tools`, and the analyzer read as many files as it was given |

### What needs the toolchain, and what writes

- `bash -n` needs nothing but a shell, so it can run anywhere and be
  confirmed. `plutil -lint` and `xmllint` need macOS, not the toolchain. `ast-grep-scan`
  and `jscpd-scan` need only the ast-grep and jscpd binaries, at the versions
  `.github/workflows/swift.yml` installs. Every other stage needs the toolchain `CONTRIBUTING.md`,
  "Development Setup", requires.
- `bash -n`, `plutil -lint`, `xmllint`, `ast-grep-scan` and `jscpd-scan` write nothing, so
  they may run in place.
- Every other stage writes. Builds, tests and plugins write under `.build/`,
  which version control ignores. `Scripts/check-cleanup-benchmark-cli.sh`
  writes to the temporary directory. `swiftlint-compiler-log` touches the
  modification time of every Swift file under `Sources` and `Tools`. Run
  them in a copy, never in the clone.

## Which run covers a commit

- **A commit on `main`:** the Release run of `.github/workflows/release.yml`
  for that commit. Its `test` job calls `.github/workflows/swift.yml`, and
  the run names that workflow at the same commit among its referenced
  workflows.
- **A release bookkeeping commit on `main`**, headed
  `chore(release): v<version> [skip ci]`, has no run of its own: CI skips
  it. It changes only `CHANGELOG.md` and the version fields of
  `Resources/Info.plist`. The Release run of its parent covers the rest of
  its tree.
- **A baseline commit on `main`**, any header `chore(benchmark): …`, carries no
  skip token. That is the record commit and the squash of a merged baseline pull
  request. Its own Release run, a trunk verification, covers each. The cleanup
  benchmark that wrote the entries is a run of its own, so the Release run's
  conclusion stays the gate's.
- **A pull-request head:** the Swift run of `.github/workflows/swift.yml`
  for that head, which tests the pull request's merge result.
- Cite the run by number and conclusion. A run cancelled because a newer
  push to the same ref superseded it proves nothing. The newer run covers the
  newer head.

## What a result may claim

- **Prove the toolchain is present** before claiming any build, test or lint
  result. The toolchain is the one `CONTRIBUTING.md`, "Development Setup",
  requires. Without it, evidence is reading code, reading history and
  reading CI.
- **The confidence ladder.** Every conclusion carries one of three words.

  | Word | Meaning |
  | :-- | :-- |
  | `confirmed` | Something was actually run, and its output is quoted |
  | `demonstrated` | Nothing could run, and every step of the path is shown in quoted code with nothing resting on an unverified assumption |
  | `plausible` | Reasoned, not shown in full |

  Never present one as another.
- **A check not run is reported as not run**, with what substituted for it.
  An absent toolchain is a standing condition, stated where the report says
  what its evidence rests on. It is never a blocker.
- **A real CI run substitutes for a local one.** Cite that run by number and
  conclusion. A claim that rests on a stage needing the toolchain, at a
  commit no run covers, stays `plausible`.
- **CI's run is the gate of record. A local `Scripts/diagnose.sh` run, the gate's first command, is a pre-check.** The
  owner decided this, because a role's toolchain can differ from CI's runner
  image. A local red that CI does not reproduce is reported as a local
  result.

## Other checks CI runs

- **CodeQL**, `.github/workflows/codeql.yml`, builds the package for analysis
  and scans it, on every pull request into `main` and every push to `main`.
  It is not the gate. Its open alerts are a lead for a security review.
- **Packaging.** The Release run's `package` job and
  `.github/workflows/dev-build.yml` build, sign and verify the app after the
  gate passes. They are not the gate.
- **The post-release run**, `.github/workflows/cleanup-benchmark.yml`. It makes paid
  model calls and is not the gate. `docs/release-ci.md`, "Cleanup benchmark",
  says when it is red or green.

## What the gate rejects

This is the fence. A finding about anything here is a misread, because it
cannot exist on a green `main`.

- A compiler warning in any Swift target, an incomplete strict-concurrency
  check, or a static actor data-race violation.
- A violation of any SwiftLint rule `.swiftlint.yml` leaves enabled, in
  strict mode: every opt-in and analyzer rule except the disabled list.
- An import of a target a module does not declare.
- What a rule under `Lint/rules/` bans, in code ast-grep's Swift grammar
  parses ("What a green run does not prove", "The grammar gap of ast-grep").
  Each rule's message states the harm and the fix
  (`.agents/rules/text-residue.md`, "The fence").
- A clone, as the `jscpd-scan` row of "Stages of `Scripts/lint.sh`" defines
  it.
- A `.gitignore` that would admit a seed file, a local database or key
  material. The one test under `Tests/GateChecksTests` asks git.
- A script that does not parse, and a plist or entitlements file that does
  not lint.
- Any defect a test in the suite turns red.

## What a green run does not prove

- **The test tree under the analyzer.** `swiftlint analyze` never reads
  `Tests/`: SourceKit crashes expanding the Swift Testing macros
  (`Scripts/lint.sh`, `generate_swiftlint_compiler_log`). A report counts
  that check as not run. No link to the upstream defect is recorded in the
  tree. For the same reason `unused_declaration` is disabled, so no stage
  looks for dead code.
- **Disabled lint rules.** Every rule `.swiftlint.yml` disables fences
  nothing, `force_unwrapping` among them.
- **The review contracts.** No stage checks an entry in
  the area files that `.agents/rules/review-contracts.md` lists. A reviewer reads
  the change against them.
- **Near-miss, short and oversized clones.** jscpd matches unchanged token
  runs only. A repeat with other names or other literals passes `jscpd-scan`
  when no unchanged run in it reaches both minimums, and so does a repeat under
  either minimum, a long one packed onto a few lines included. A file larger
  than jscpd's `max_size`, which `--debug` also prints, is skipped with a
  warning, and the stage passes. Source: a run of jscpd 5.4.4 on planted files.
- **The grammar gap of ast-grep.** Its Swift grammar fails to parse some valid
  Swift. Known cases include an `if let x = await <expr> {` binding and a local
  `nonisolated(unsafe) let`. After such a line, a rule can stay silent for the
  rest of the enclosing function, and the scan reports no error. Source: a run
  of the version `.github/workflows/swift.yml` installs, on a planted file.
- **Whether a rule can fire.** No stage plants a violation to show that a rule
  under `Lint/rules/` goes red. A rule that stops matching passes silently.
- **The Objective-C target.** `Sources/SlovoObjC` is outside the Swift
  settings and the lint stages.
- **The app's floor.** CI runs only on its macOS 26 image. Runtime on the
  oldest supported macOS is checked by hand (`docs/development.md`, "Manual
  macOS 15 floor check (oldest-OS-only)").
- **Effects outside the process.** Microphone capture, the Accessibility
  and Input Monitoring grants, the global key tap, insertion into the
  focused app, muting system output, the read of the keyboard input
  source, the Keychain, the cleanup provider's network call and the update
  feed are proven only by a live run of a built app: the owner's check of a
  dev build (`AGENTS.md`, "Standing owner directives", 3).
- **Recognition quality.** No stage measures recognition of mixed speech, in
  any language the speech model supports, against the quality bar
  (`AGENTS.md`, "Non-negotiable principles", 6).
- **Cleanup quality.** The gate measures none of it. Its benchmark stage runs
  only the pass-through provider, which proves the harness runs, not that
  cleanup is good. The post-release run measures it after a release that
  changes a file its `changes` job lists.
- **Signing and packaging.** The gate builds no app bundle. Signing,
  notarization and stapling are proven only by the packaging jobs.
- **Another toolchain.** CI's runner image chooses its Xcode. A green there
  proves that toolchain only ("What a result may claim").

This file describes `.github/workflows/swift.yml`, `Scripts/diagnose.sh`,
`Scripts/lint.sh`, `sgconfig.yml`, `Lint/rules/`, `Lint/schemas/`, `.jscpd.json`,
`.github/workflows/cleanup-benchmark.yml` and the workflows they serve.
Where CI and this file disagree, CI is right and this file is stale.
