---
name: dev-build-check
description: Decide whether a change needs a dev build, build and verify it, prove it carries the branch's change, and write the owner's check steps. Use before asking the owner to check a change.
---

# Dev build check

A dev build is the app the owner checks before a change ships (`AGENTS.md`,
"Dev builds"). This skill decides whether a change needs one, builds it, proves
what runs, and writes the steps the owner follows.

## When a dev build is needed

A change that alters how the app behaves or looks, so that it could break,
misbehave or look wrong, needs a dev build and the owner's check. A refactoring
that the unchanged tests cover needs neither.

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
- **Where no local build is available, the dev build comes from the
  `dev-build` label on the pull request.** A role never runs `Scripts/build_and_run.sh`, so its
  pull request needing the owner's check gets the dev build this way. CI builds
  and signs, without notarizing, the pull request's merge result. The packaging
  job runs only when the pull request's head is in this repository, so a fork's
  pull request needs a local build.
- Build and relaunch only for a dev build that the path to done needs, or for a
  check the owner asked for.

## Prove what runs

Before asking for a check, and after every relaunch of a local build, verify all
of these.

- `.build/dev-run/Slovo.app` passes strict code-sign validation.
- It is signed by the identity in `SIGNING_IDENTITY`.
- It has bundle identifier `com.slovo.app`.
- The running `slovo` process executes from that exact bundle.
- The running bundle carries the branch's change. `Resources/Info.plist` turns on
  automatic checks and install, and the dev build keeps those keys, so a
  downloaded release can replace the dev build when the app quits. A bundle that
  ran before may be a release. The staged `Contents/Info.plist` of a local dev
  build holds the `SlovoDevBuild` key, and a release build holds none. Rebuild
  after the last edit, so that the bundle is newer than the last change to a
  source file.

For a build from the `dev-build` label, verify the downloaded app the same way,
against the identity it was signed with. `.github/workflows/dev-build.yml` writes
no `SlovoDevBuild` key. Prove the content by the version suffix
`-dev.<run number>` and by the run's head commit, which the pull request comment
names.

## Write the owner's check steps

Every dev build comes with a few short numbered steps for the changes it carries,
so that the owner knows exactly what to check. They need only the owner's hands
and eyes. An interactive session gives them in chat, and a role in its pull
request description.

- Each step is a short dictation, or a look at one thing on screen.
- No step asks for a restart, a logout or a shutdown.
- Read the logs yourself and never ask the owner to read them. The subsystem is
  `com.slovo.app`: `log stream --level info --predicate 'subsystem == "com.slovo.app"'`
  (`docs/release-checklist.md`).
