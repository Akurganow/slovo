---
description: Paths closed to hand edits, what never enters the tree or a published page, and the decisions that need a person, or an interactive session on the owner's word.
alwaysApply: true
---

# Boundaries: closed paths and decisions that need a person

Paths closed to hand edits, what never enters the tree or a published page, and the decisions that need a person, or an interactive session on the owner's word.

## Closed paths

A path here is never edited by hand, by a person or a role. A wrong value in
one is judged at whatever writes it. A rule that cannot be a path, such as
one key inside an ordinary file, lives only in this table.

| Path | Why it is closed | Where the decision is recorded |
| :-- | :-- | :-- |
| `CHANGELOG.md` | The release pipeline writes each section from the merged commit headers | `docs/release-ci.md`, "Changelog" |
| The keys `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` | The release pipeline stamps the version. Nobody moves a version by hand | `docs/release-ci.md`, "Versioning"; `CONTRIBUTING.md`, "Packaging" |
| Tags `v*` | Only the release pipeline creates them | `docs/release-ci.md`, "Why one run does everything (no PAT, no double-fire)" |
| `Benchmarks/cleanup/baseline.json`, `Benchmarks/cleanup/baseline-formal.json`, `Benchmarks/cleanup/baseline-chat.json` | One baseline per writing style. The benchmark command writes each, and the post-release run records them on `main`, or in a pull request. Never edited by hand | `docs/release-ci.md`, "Cleanup benchmark" |
| `data/seed*.sql`, `data/*.db*` | Vocabulary and the local database. Never committed | `.gitignore`; `AGENTS.md`, "Before you open a pull request" |
| `secrets/`, `.env*`, `*.key`, `*.pem`, `*.p12`, `*.p8`, `*.token`, `credentials*.json`, `id_rsa*` | Key material and credentials. Never committed | `.gitignore`; `AGENTS.md`, "Before you open a pull request" |

## What never appears in the tree or on a published page

A published page is an issue, a comment, a pull request, a commit message or
a release.

- Secrets, local databases, seed files and signing material (`AGENTS.md`,
  "Before you open a pull request").
- Raw audio, transcripts, vocabulary and private work terms
  (`SECURITY.md`, "Sensitive Data").
- A session link (`AGENTS.md`, "Standing owner directives").
- A fact of the machine a caller runs on: its paths, tool versions,
  accounts, identities or schedule. The owner decided this: such facts
  belong to the caller (`.agents/rules/context.md`, "The context standard").

## Decisions that need a person

The writes that only a person, or an interactive session on the owner's word,
makes are listed in `AGENTS.md`, "This repository's own machinery".

**No role ever pushes to `main`.** Not a commit, a merge, a tag, a branch
update or a force-push, by any route, for any reason.

- A change a role makes reaches `main` only through the merge of its pull
  request. The owner merges it, or an interactive session merges it on the
  owner's word in that session's chat.
- A role whose work needs a commit on `main` stops, writes nothing more, and
  says so in its report.

The release pipeline and the post-release run commit to `main`:
`.github/workflows/release.yml` for the version bump, and
`.github/workflows/cleanup-benchmark.yml` for the baseline record. Neither
workflow is a role.

This file describes `.gitignore`, the release pipeline of
`.github/workflows/release.yml` and the post-release run of
`.github/workflows/cleanup-benchmark.yml`. Where they disagree with it, they win
and this file is stale.
