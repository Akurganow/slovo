---
name: open-pull-request
description: "Check a change before its pull request opens: the commit header, CI skip instructions, the CI run to cite, the privacy table and the docs."
---

# Open a pull request

Run these checks before a pull request opens. `AGENTS.md`, "Before you open a pull
request", holds each rule in one sentence. This skill holds the reasons and their
sources.

## The header

Title the pull request as a Conventional Commit header — `feat:`, `fix:`,
`perf:` — whenever it carries a releasable change. Every pull request is merged
as a squash merge. GitHub's default squash message takes its header from
the pull request title, or from the single commit's message on a one-commit
branch (code host documentation, "Configuring commit squashing for pull
requests", `github/docs` at `0b183d5`). Give both the same conventional header.
Any other header merges green and releases nothing: the push runs trunk
verification, with no version, no tag, and no GitHub Release
(`docs/release-ci.md`).

## No CI skip instruction

No commit message carries a CI skip instruction: `[skip ci]`, `[ci skip]`,
`[no ci]`, `[skip actions]`, `[actions skip]`, or a `skip-checks:true` or
`skip-checks: true` trailer. GitHub runs no `push` or `pull_request` workflow for
a commit that carries one (code host documentation, "Skipping workflow runs",
`github/docs` at `1484a08`). GitHub's default squash message carries the single
commit's message, or the pull request title and the list of commits (code host
documentation, "Configuring commit squashing for pull requests", `github/docs`
at `0b183d5`). An instruction in any branch commit thus reaches `main` and skips
every push-triggered run there, so a releasable merge never publishes
(`AGENTS.md`, "Standing owner directives", 12).

GitHub matches the string, not its intent. A sentence that only describes the
release job's skip still triggers one, so describe the skip in words and never
write a token or the trailer. The one exception is the version-bump commit
`.github/workflows/release.yml` writes itself (`docs/release-ci.md`, "Why one run
does everything (no PAT, no double-fire)"). Whoever commits, a person or a role,
checks the message before every commit.

## The CI run to cite

Prove the change by CI's Swift `test` run — `Scripts/diagnose.sh` in full on a
macOS runner — on the pull request's merge result, cited by number and
conclusion. A local `Scripts/diagnose.sh` is a convenience for whoever is already
at a Mac, never something to ask the owner for.

## Privacy

Keep raw audio local. Send off the Mac only what `docs/privacy.md`, "Data Paths",
lists. Change that table in the same change that adds a datum or a request.

## Secrets and docs

- Never commit secrets, local databases, seed files, or signing material.
- Update the docs when user-visible behavior, setup, privacy, or the release
  workflow changes.
