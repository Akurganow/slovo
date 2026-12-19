# Contributing

Thanks for taking the time to improve Slovo.

## Development Setup

Requirements:

- Apple Silicon Mac.
- Xcode 26.4 or newer, the first release carrying the Swift 6.3 toolchain, which
  needs macOS 26.2 or newer on the build machine. The shipped app runs on
  macOS 15 (Sequoia) or newer.
- A stable code-signing identity for packaged app testing.
- [ast-grep](https://ast-grep.github.io/), for `Scripts/lint.sh` and so for
  `Scripts/diagnose.sh`. Install the version `.github/workflows/swift.yml` pins
  (`AST_GREP_VERSION`) from the [ast-grep releases](https://github.com/ast-grep/ast-grep/releases)
  and put its `ast-grep` binary on `PATH`.
- [jscpd](https://github.com/kucherenko/jscpd), for the same script. Install the
  version `.github/workflows/swift.yml` pins (`JSCPD_VERSION`) from the
  [jscpd releases](https://github.com/kucherenko/jscpd/releases) and put its
  `jscpd` binary on `PATH`. Homebrew's `jscpd` formula installs its current
  release, which can differ from the pin; the stage prints the version it ran.
- [Lefthook](https://github.com/evilmartians/lefthook), which runs the hooks of
  `lefthook.yml`: the jscpd scan before each commit that stages a Swift file.
  Whoever commits, a person or an agent, turns it on once per clone with
  `lefthook install`.

Install Swift package dependencies from the checked-in lockfile:

```sh
swift build --disable-automatic-resolution
```

Run the full gate locally when you want it before pushing:

```sh
Scripts/diagnose.sh
```

What it runs, and how CI uses it, is in [docs/development.md](docs/development.md),
"Full Gate".

## Project Rules

- Keep raw audio local. Send off the Mac only what [docs/privacy.md](docs/privacy.md),
  "Data Paths", lists.
- Store API keys only in Keychain or development-only environment variables.
- Never commit `.env`, signing keys, credential files, local databases, or seed
  files.
- Keep comments short and focused on intent or invariants.
- Prefer small, behavior-focused pull requests.
- Update documentation when user-visible behavior, setup, privacy, or release
  workflow changes.

## Tests

Slovo uses Swift Testing, and ast-grep rules under `Lint/rules/` check the code's
constructs. New behavior should have a
test that can fail on a concrete broken implementation, not just pass on the
current code. What else a test must earn here is in
[.agents/rules/tests.md](.agents/rules/tests.md).

Useful commands:

```sh
swift test --disable-automatic-resolution
Scripts/lint.sh
Scripts/diagnose.sh
```

## Packaging

Releases are automated from `main`; see [docs/release-ci.md](docs/release-ci.md).
Nobody edits a version by hand; the release pipeline stamps it
([docs/release-ci.md](docs/release-ci.md), "Versioning"). Local packaging,
ad-hoc signing included, is in
[docs/release-checklist.md](docs/release-checklist.md), "Verify packaging before
merge (optional, local)".

For manual testing on a Mac that cannot build or sign locally, the owner can
dispatch the on-demand [Dev Build workflow](.github/workflows/dev-build.yml) —
manually from the Actions tab, or by applying the `dev-build` label to a pull
request — which produces a signed (but not notarized) DMG; see
[docs/release-ci.md](docs/release-ci.md#dev-builds-on-demand).

## Pull Request Checklist

- [ ] The change is scoped to one behavior or documentation goal.
- [ ] The Swift check — CI's `test` job, `Scripts/diagnose.sh` on a macOS
      runner — is green on the pull request's merge result.
- [ ] The title is a Conventional Commit header (`feat:`, `fix:`, `perf:`)
      when the change is release-worthy, and the branch's commits carry the
      same header. GitHub pre-fills the squash commit's header from the
      title, or from the single commit's message. `git-cliff` classifies
      that header (`cliff.toml`). Any other header merges green but releases
      nothing ([docs/release-ci.md](docs/release-ci.md)).
- [ ] No commit message on the branch carries a CI skip instruction
      ([AGENTS.md](AGENTS.md#before-you-open-a-pull-request)).
- [ ] No secrets, local databases, seeds, or signing material are staged.
- [ ] User-facing behavior changes are documented.
- [ ] Security or privacy boundary changes are called out explicitly.
