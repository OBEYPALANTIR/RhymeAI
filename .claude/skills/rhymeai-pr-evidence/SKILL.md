---
name: rhymeai-pr-evidence
description: "How a RhymeAI change gets from a worktree to main: branch and commit conventions, the run evidence a PR carries (path-free summary in its 'Run evidence' section), the Codex / CodeRabbit / Copilot review loop, rebase-merge and worktree cleanup. Use for: open a PR, evidence, review findings, merge, worktree, release APK, pre-release, TestFlight."
---

# RhymeAI PR and evidence

## Branch and commits

- Work in `.agents/worktrees/<slug>/` on `claude/<slug>-<yyyymmdd>` from fresh `origin/main`;
  the first push is `git push -u origin <branch>`.
  Exception, only when the owner says the task belongs to the AGENTS.md UI polish pass: cut the
  branch from fresh `origin/chore/ui-polish-2026-05` instead, open its PR against that branch
  (`gh pr create --base chore/ui-polish-2026-05`), so the merge and branch cleanup touch only
  the task branch, and use the pass's Conventional Commit scopes (`feat(ui)`, `fix(ui)`,
  `refactor(ui)`, `chore(ui)`, `test(ui)`, `style(ui)`). Other UI work starts from `origin/main`
  like any change.
  Never switch, pull or edit the primary checkout.
- Commit explicit paths in logical pieces; messages describe the resulting behaviour and the
  measured effect. No attribution lines, no model names.
- Push the branch; never push main; never `--admin`; never self-approve.

## Evidence

A reviewer should see that the change was run without reading the code. The PR body carries it:

- `## Run evidence`: a path-free summary with the headline counts, written inline (no `/Users` or
  `/Volumes` paths, no secrets, no owner lyrics; the repo is public). Nothing is uploaded, so no
  approval is needed.
- The suites that apply to the change: Android unit (+ androidTest compile), iOS
  `Writers BlockTests` on the authorized simulator (run by the verifier only, per the registry's
  `ios-tests` row), eval unit tests; the registry's `android-instrumented-tests` when runtime
  behaviour changed; an E2B before/after through `prompts.py` when a prompt changed; for a
  Compose/UI change, the registry's `android-ui-checks` list. A change that the
  orchestrator's Phase 3 exempts (Markdown docs, `CLAUDE.md`, `AGENTS.md`, `.claude/**` only) has
  no suite: say so instead.
- When visual behaviour changes, before/after screenshots from the authorized emulator (the QA
  app, per the registry's `android-device` row) or simulator (only when Writers Block is not
  installed there, and uninstalled right after, per the `ios-device` row), attached to the PR.
  Attaching publishes them, so this needs the owner's OK; never commit them (`CLAUDE.md`).

PR body shape: `## Behavior` (what and why, in words), `## Validation` (suites with counts, A/B
numbers), `## Run evidence` (the summary), `## Not covered` (honest gaps). Link the issue with
`Fixes #<n>` when one exists.

## Review loop

- Open with `gh pr create --body-file`, then hand the PR to the registry's `pr-watch` tool (with
  the app binding, do not poll checks yourself).
- Codex reviews on open; CodeRabbit and Copilot may too. Treat each finding as probably right:
  read the code path it names, fix on the same branch, have the verifier re-run every check the
  fix can affect (it owns the iOS stage and the non-mutating UI checks), reply on the thread with
  the commit, post a follow-up comment with the re-run counts, and request a re-review with
  `@codex review`.
- Merge only when the verifier's latest round ran on the final commit (a change Phase 3
  exempts has none), every CI check that ran on
  it is green (path filters can leave a PR with no checks; then the local suites in
  `## Validation` are the gate) and an independent non-author verdict exists on that commit
  (Codex's 👍 or "no major issues", or a `code-reviewer` run posted to the PR).
- `gh pr merge <n> --rebase --match-head-commit <sha>`, with `<sha>` the final commit those
  verdicts cover, so a later push cannot land unreviewed (no `--delete-branch`: the branch is
  still checked out in the worktree, so gh would skip the local delete). Then delete the
  untracked evidence files, `git worktree remove .agents/worktrees/<slug>` without `--force`,
  `git branch -D <branch>` (a rebase-merge leaves it looking unmerged), and
  `git push origin --delete <branch>` if the remote branch still exists. When the PR names an
  issue, record the merge sha on it with `gh issue comment`, and run `gh issue close <n>` if it
  is still open (`Fixes #<n>` closes it only when the PR merges into the default branch).

## Test builds for the owner

Every publish here needs the owner's OK. Debug builds are slow on device; use
`assembleBenchmark` (R8, debug-signed) for perceived performance. Publish test APKs as GitHub
pre-releases tagged `android-testing-<date>-<slug>` with the APK and its SHA-256 as assets.
TestFlight needs a build-number bump and the iOS Release gate, `./scripts/ios-release-smoke.sh`
(it installs the app on the simulator, so follow the registry's `ios-device` row). Export the
gate's archive with `xcodebuild -exportArchive` (method `app-store-connect`, destination `upload`)
and the App Store Connect API key from `~/.private_keys/appstoreconnect.env`, using **manual**
signing with the "Writers Block App Store" profile and the Apple Distribution certificate:
automatic signing fails because that key has no access to cloud-managed distribution certificates.
