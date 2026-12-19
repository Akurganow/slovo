---
name: dev-build-check
description: Build, verify and launch the local dev build, prove it carries the branch's change, and write the owner's check steps. Use before asking the owner to check a change.
---

# Dev build check

A dev build is the app the owner checks before a change ships (`AGENTS.md`,
"Glossary"). This skill builds it, proves what runs, and writes the steps the
owner follows.

## Build and launch

- **Where a local build is available, the dev build is the local one.** Set
  `SIGNING_IDENTITY` in your environment to your own stable code-signing
  identity, then run the repository launcher:

  ```sh
  Scripts/build_and_run.sh --verify
  ```

  The launcher stops any running `slovo` process, builds from the working tree,
  stages and signs `.build/dev-run/Slovo.app`, and launches it.
- Do not substitute ad-hoc signing, a raw SwiftPM executable, or a hand-built
  app bundle.
- A role whose caller runs where a local build is available builds the same way.
- **Where no local build is available, the dev build comes from the
  `dev-build` label on the pull request.** CI builds and signs, without
  notarizing, the pull request's merge result. The packaging job runs only when
  the pull request's head is in this repository, so a fork's pull request needs
  a local build.
- Build and relaunch only as part of a check the owner asked for.

## Prove what runs

Before asking for a check, and after every relaunch, verify all of these.

- `.build/dev-run/Slovo.app` passes strict code-sign validation.
- It is signed by the identity in `SIGNING_IDENTITY`.
- It has bundle identifier `com.slovo.app`.
- The running `slovo` process executes from that exact bundle.
- The running bundle carries the branch's change. Sparkle can install a release
  over the dev build when the app quits, so a bundle that ran before may be a
  release. The staged `Contents/Info.plist` of a dev build holds the
  `SlovoDevBuild` key, and a release build holds none. Rebuild after the last
  edit, so that the bundle is newer than the last change to a source file.

For a build from the `dev-build` label, verify the downloaded app the same way,
against the identity it was signed with.

## Write the owner's check steps

In an interactive session, write a few short numbered steps that need only the
owner's hands and eyes.

- Each step is a short dictation, or a look at one thing on screen.
- No step asks for a restart, a logout or a shutdown.
- Read the logs yourself and never ask the owner to read them. The subsystem is
  `com.slovo.app`: `log stream --level info --predicate 'subsystem == "com.slovo.app"'`
  (`docs/release-checklist.md`).
