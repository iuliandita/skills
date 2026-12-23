---
name: dev-cycle
description: >
  Full feature workflow: branch, implement, check, review, PR, merge, release. Use for "let's add X" or "ship this". Single git steps go to git.
license: MIT
compatibility: "Requires git. Optional forge CLIs by host: gh (GitHub), glab (GitLab), fj (Forgejo), tea (Gitea). Bitbucket uses web UI or REST API. Bare git (no remote) works via format-patch/bundle. Uses jq for JSON output and rg (ripgrep) for version search. Delegates to git, testing, code-review, update-docs, and a brainstorming skill if installed."
metadata:
  source: iuliandita/skills
  date_added: "2026-04-14"
  effort: high
  argument_hint: "[start|finish] [description]"
---

# Dev Cycle: Start-to-Finish Workflow

Takes a unit of work from branch creation to merge and release, in two modes that usually run in
different sessions: **start** (branch, then spec or hand off) and **finish** (verify, review, PR,
CI, merge, release).

It delegates to **git**, **testing**, **code-review**, **update-docs**, and an installed
brainstorming skill rather than reimplementing them.

## When to use

- User signals the start of a unit of work: "start working on X", "let's add Y",
  "kick off the Z refactor", "new feature branch for ..."
- User signals the end of a unit of work: "wrap this up", "ship this", "ready
  to merge", "finish and release", "close out", "finalize"
- Branch is clearly a feature branch and the user is about to stop touching code
- A PR is about to be opened, or CI just went green on one

## When NOT to use

- Heavyweight, planned milestones with phases and formal requirements - use a dedicated milestone/phase skill if your environment has one (e.g., the GSD family `gsd-new-milestone` / `gsd-plan-phase` / `gsd-execute-phase`). Skip this skill entirely for multi-week coordinated initiatives with stakeholders.
- Single git operations (just commit, just push, just cut a release) - use **git**
- Roadmap idea capture without starting code - use **roadmap**
- Pure brainstorming without any start-of-work intent - use a brainstorming skill directly
- Post-merge retrospective or documentation cleanup alone - use **update-docs**
- Full repo audits (security, bugs, slop) - use **repo-audit** (quick or exhaustive mode)

## AI Self-Check

Before declaring start-mode complete:

- [ ] Base branch came from `origin/HEAD` or the user, was clean, and was fast-forwarded before branching
- [ ] New branch starts from the base branch, not from another feature branch
- [ ] Size classification stated with its signals; large work has a spec
- [ ] No implementation code written, unless the work is explicitly small or the user asked for the full cycle

Before declaring finish-mode complete:

- [ ] Every B1-B8 item in the Mode B checklist is done with evidence, or reported as open
- [ ] No `--no-verify`, no force-push, no destructive reset - if blocked, fix the root cause
- [ ] **Dirty tree protected**: unrelated user changes are identified and left intact
- [ ] **Remote/branch target checked**: base branch, upstream, and PR target are verified before push, merge, or release
- [ ] No AI attribution in commits, PR/MR text, tags, or release notes
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

## Workflow

### Step 0: Detect mode

Pick the mode from user intent + repo state. Do not assume.

| Signal | Likely mode |
|--------|-------------|
| "start", "kick off", "new branch for", "let's build", no feature branch yet | **start** |
| "ship", "wrap up", "merge this", "release", "finalize", feature branch active with commits ahead of base | **finish** |
| Branch clean + no explicit signal | ask the user which mode |
| User ran the skill with `start` or `finish` as an argument | honor the argument |
| "full cycle", "start through finish", "release and deploy in one go" | **start**, then continue into finish without pausing at the handoff |

If in doubt, determine the base branch and check for commits:

```bash
BASE_BRANCH=$(git symbolic-ref --quiet refs/remotes/origin/HEAD | sed 's|refs/remotes/origin/||')
git branch --show-current
if [ -z "$BASE_BRANCH" ]; then
  echo "origin/HEAD is unset: run 'git remote set-head origin --auto', or ask the user for the base branch" >&2
else
  git log --oneline "origin/$BASE_BRANCH"..HEAD   # commits ahead of base: the mode signal
fi
git log --oneline @{u}.. 2>/dev/null            # unpushed commits, if an upstream exists
```

A feature branch with commits ahead of base strongly signals finish mode.

## Mode A: Start

Detailed steps live in `references/start.md`.

### Step A1: Verify clean state and pull

Run these, stopping on any failure:

```bash
git rev-parse --is-inside-work-tree  # must be inside a git repo
git diff --quiet && git diff --cached --quiet  # tracked worktree and index must be clean
git status --porcelain               # inspect untracked files; allowed, but report them and never auto-stash or auto-commit
git fetch origin --prune
git checkout "$BASE_BRANCH"          # usually main or master
git pull --ff-only                   # refuse non-fast-forward
```

If `BASE_BRANCH` is unknown, run the Step 0 lookup or ask the user. Never guess between `main` and `master`.
Report the detected base branch and the exact clean-state, fetch, and fast-forward checks that ran,
including any untracked files or unavailable remote update.

### Step A2: Size-detect

Read `references/size-heuristics.md` for the full table. Fast path:

- **Small** (dive in): typo, rename, dep bump, single-file fix, <20 LOC estimated, user said "quick"/"tiny"
- **Large** (brainstorm): new feature, refactor, new dependency, public API change, multi-module, user said "properly" or "design"
- **Ambiguous**: ask 1-2 disambiguating questions; default to large if uncertain

State the classification and the signals: "Classifying this as **large** because it adds a new public endpoint and touches the auth module."

### Step A3: Create the feature branch

Delegate branch naming and creation to the **git** skill. If it isn't available, follow the pattern of recent branches or default to `type/short-description` (e.g., `feat/oauth-login`, `fix/token-refresh-race`).

```bash
git checkout -b "$BRANCH_NAME"
```

### Step A4: For large work, brainstorm or spec

Use the first that works: `superpowers:brainstorming`, any other installed brainstorming skill
(e.g., `brainstorm`, `gsd-explore`), or inline questions asked one at a time: the goal in one
sentence, the measurable outcome, what is out of scope, the hardest constraints, what could go
wrong, and what existing code or skills to reuse.

**Headless/non-interactive contexts** (Claude Code `--bare`, Codex `exec`, Cursor Automations) cannot prompt the user. Without a brainstorming skill there, write a minimal `SPEC.md` with Goal/Constraints/Risks from available context (issue body, branch name, git log), mark unknowns with `TODO:`, and continue to handoff. Do not block waiting for answers that can't come.

Write the spec to `SPEC.md` at the repo root (or `specs/<branch-name>.md` if the repo already has a `specs/` dir). Commit it as the first commit on the new branch. Spec file format in `references/start.md`.

### Step A5: Hand off

End start mode with a handoff that states:

- the branch name and the classification
- the skills that fit the domain ("touches Dockerfile - use **docker** when editing", "adds K8s manifests - use **kubernetes**")
- that **dev-cycle** runs again in finish mode when ready to ship
- whether **testing**, **update-docs**, and **security-audit** will apply at finish time, with any
  skipped handoff justified from the change scope

Do not continue into implementation unless the user explicitly asked for the full cycle in this session. Then implement and run finish mode without pausing, still starting it with verification.

## Mode B: Finish

Detailed steps and per-forge commands live in `references/finish.md`.

Copy this checklist and track progress:

```
- [ ] B1: Forge, base branch, and branch scope confirmed
- [ ] B2: Checks and required gates pass (fix and re-run until green)
- [ ] B3: Docs and version sites synced; tests re-run if version strings changed
- [ ] B4: Code review on BASE..HEAD; blocking fixes return to B2
- [ ] B5: Pushed and PR/MR opened
- [ ] B6: CI verified green by explicit status query; failures return to B2
- [ ] B7: Merged with an explicit conventional subject; merge SHA recorded
- [ ] B8: Release cut and workflow verified, or skipped with the signal count
```

### Step B1: Pre-close audit and forge detection

First, detect the forge - every later step dispatches on it. `references/finish.md` Step B1 has the full detection block. Read `git remote get-url origin`, pattern-match on host, set `$FORGE` to one of `github | gitlab | forgejo | gitea | bitbucket | unknown | bare`. Forgejo uses the Forgejo CLI (`fj`); Gitea gets its own value and uses the Gitea community CLI (`tea`).

Before any push or PR command, report the detected forge, the exact origin URL evidence used for
that classification, and the base branch used for the comparison. Stop when forge or base evidence
is ambiguous.

Then sanity-check the branch:

```bash
# Staged or modified files block closing. Untracked files are fine (not part of HEAD).
git diff --cached --stat; git diff --stat
# Compare against the fetched remote base: a stale local base inflates the commit list.
# With no remote ($FORGE=bare), skip the fetch and set BASE_REF="$BASE_BRANCH".
git fetch origin "$BASE_BRANCH"
BASE_REF="origin/$BASE_BRANCH"
git log --oneline "$BASE_REF"..HEAD   # commits exist on this branch
git diff "$BASE_REF"..HEAD --stat     # scope sanity check
```

If the branch has no commits or the diff is empty, stop - there's nothing to ship.

### Step B2: Run lint, type, and tests

Use the **testing** skill to run checks appropriate to the changed behavior and every required
repository gate. Prefer the project's own scripts (`Makefile`, `justfile`, `scripts/`) over ad hoc
commands, and run the narrowest meaningful checks while iterating.
Delegate only when the check workload benefits from a separate worker.
Do not add tests that merely mirror a reversible, low-impact edit; keep new tests proportional
to the change. After checks pass, expand
or repeat them only for new changes, failures, or unresolved concerns.

If the **testing** skill isn't available, read the toolchain table in `references/finish.md` Step B2
before running checks, and detect in order, first match wins: language manifests, task
runners (`Makefile`, `justfile`, `Taskfile.yml`), executable files in `scripts/` or `bin/` named
like `lint|test|check|ci|validate|verify`, then commands documented in `README.md` or
`CONTRIBUTING.md`. If no language manifest matches, **continue** down the list.

**If nothing detectable**: report that verification is unresolved. Inspect the changed artifact
with a suitable parser or direct check when available; do not call that a passed test suite.
Complete independent authorized preparation, then ask for the missing verification command
before merge or release. Never silently waive a required check.

Inspect the actual output. "Exit 0" is not verification - tests that didn't run also return 0. Confirm the suite was exercised.

**Failed required checks block merge and release.** Diagnose whether the failure comes from
this change or the baseline. Fix in-scope failures and re-run affected checks. Report unrelated
failures without silently fixing them; continue independent authorized documentation and review
preparation. Keep the release gate blocked and state what remains. Never use `--no-verify` or
skip failing tests to manufacture a pass.

### Step B3: Sync docs and versions

**Part 1 - Delegate to `update-docs`** for README, CHANGELOG, roadmap, instruction files, companion-file drift. Invoke as a review-and-fix pass, not read-only. Address each finding or defer it with a note. If the repo has a gitignored `ROADMAP.md`, check off shipped items (**roadmap**).

**Refresh affected gitignored docs too**: `CLAUDE.md`, `AGENTS.md`, `.claude/`, `.codex/`, `.opencode/`, `.planning/`, and companion files when this branch changes their guidance. Keep private edits local. Do not sweep unrelated private automation or configuration; stage only reviewed public documentation.

**Part 2 - Version-bump sites**. The detection script needs `jq` and `rg` (`for t in jq rg; do command -v "$t" >/dev/null || echo "missing: $t"; done`). First read the current version from the primary source (see `references/version-bump-sites.md` for the detection script - it checks `package.json`, `pyproject.toml`, `Cargo.toml`, then falls back to the latest semver tag). If no primary source exists, ask the user what the current version is before proceeding.

Then find and update version strings: package manifests, `Dockerfile` (LABEL, image tags, default
ARGs), Compose and Kubernetes/Kustomize image tags, Helm `Chart.yaml` (`version` and `appVersion`)
and `values.yaml`, `README.md` badges, and a `CHANGELOG.md` section with today's date.

Explain the version and prepare a concrete diff. Existing release authorization covers applying it; ask only when that authority or an agreed version decision is missing.

**Part 3 - Tests reflect new version**. If tests reference version strings (snapshots, integration tests pulling images by tag, fixtures hardcoding versions), update them and rerun the suite.

### Step B4: Final code review

Delegate to the **code-review** skill with the diff scope `BASE_BRANCH..HEAD`: the full change, not just the last commit.

If the review surfaces blocking issues, fix them and loop back to Step B2 (tests may now be affected).

### Step B5: Push and open PR

Delegate to the **git** skill - it handles forge routing. If unavailable, dispatch on `$FORGE` from Step B1. Full per-forge commands in `references/finish.md`.

| `$FORGE` | Push + PR |
|----------|-----------|
| `github` | `git push -u origin <branch>` + `gh pr create` |
| `gitlab` | same push + `glab mr create --target-branch` |
| `forgejo` | same push + `fj pr create "<title>" --base <base>` |
| `gitea` | same push + `tea pulls create --base --head` |
| `bitbucket` | push + announce web-UI URL (no official CLI) |
| `unknown` (self-hosted) | push + announce branch URL; ask user what forge this is |
| `bare` (no remote) | `git format-patch` or `git bundle` - share file with reviewer |

The PR/MR body has a summary and a test plan.

No AI attribution: no `Co-Authored-By` trailers, no "Generated with Claude Code" lines, no robot emoji. Strip them from any commit-helper template before committing.

### Step B6: Watch CI

Dispatch on `$FORGE`. Watch commands can exit 0 on failure, so confirm every check with an explicit status query (or the web UI) before merging. If this change edits the pipeline itself, use **ci-cd** for it and confirm the expected jobs actually ran.

| `$FORGE` | Command | Trap |
|----------|---------|------|
| `github` | `gh pr checks --watch --fail-fast` then verify via `gh pr view --json statusCheckRollup` | exits 0/1/8, and returns when done, not only when green; treat anything non-zero as not-ready |
| `gitlab` | `glab ci status --live` then `glab mr view --output json` | `--live` doesn't always exit non-zero on failure; verify explicitly, or with `glab api projects/$PROJECT_ID/pipelines/$PIPELINE_ID` |
| `forgejo` | `fj pr status --wait`, then `fj actions tasks` to list runs | `fj` has no log streaming or re-run; confirm the run in the web UI |
| `gitea` | `tea actions runs list` (per-PR status in the web UI) | `tea pulls` has no `status` subcommand; run listing is `tea actions runs list` on tea versions that support it, else the web UI |
| `bitbucket` | No CLI - watch web UI or poll Pipelines REST API | Manual confirmation before merge |
| `unknown` | Ask user which CI is wired (Jenkins, Drone, Woodpecker, Buildkite, Teamcity) and point them at the URL | Assume nothing |
| `bare` | No remote CI; rely on B2 local output | N/A |

If CI fails, fix the root cause, return to Step B2, then push and watch again - don't retry hoping for flakiness to resolve. If genuinely flaky (rerunning the identical commit passes), rerun and note it in the PR body.

### Step B7: Merge

Once CI is green, dispatch on `$FORGE`. A finish-mode request is the intent to merge; a start-mode request alone is not. Merged history is hard to undo after others pull.

| `$FORGE` | Merge command | Delete-branch flag |
|----------|---------------|--------------------|
| `github` | `gh pr merge --squash --subject "..." --body "..."` / `--rebase` / `--merge` | `--delete-branch` |
| `gitlab` | `glab mr merge --squash --squash-message "..."` / `--rebase` / (default = merge commit) | `--remove-source-branch` |
| `forgejo` | `fj pr merge <pr> --method squash --title "..." --message "..."` / `merge\|rebase\|rebase-merge` | `--delete` removes the source branch |
| `gitea` | `tea pulls merge <pr> --style squash --title "..." --message "..."` / `merge\|rebase\|rebase-merge` | Delete via web UI or follow-up `git push origin --delete <branch>` |
| `bitbucket` | Web UI or REST API with `"merge_strategy": "squash"` (no subject/body field - set the commit message field manually) | `"close_source_branch": true` |
| `unknown`/`bare` | Local: `git merge --no-ff` (or `--ff-only` after rebase) on base, push, `git branch -d` | N/A |

For squash merges, always pass an explicit conventional subject such as
`type(scope): desc (#PR_NUMBER)` and a `Closes #ISSUE_NUMBER` body. Without it, the forge falls
back to the PR title as the commit subject, which is not always conventional. Keep the PR and
issue numbers distinct. Per-forge commands are in `references/finish.md`.

Check the repo's merge convention before picking a style. If multiple are allowed, match recent merge history: `git log --merges --oneline "$BASE_BRANCH" | head -5`.

### Step B8: Release (conditional)

**First, `git fetch --tags origin` if a remote exists** - local-only tag checks miss remote release history.

**Auto-skip unless at least 2 independent release signals are present.** A single stale tag or lonely CHANGELOG is not a convention, and do not create one to qualify. Detection commands live in `references/finish.md` Step B8. Signals:

- Semver tags (`git tag -l 'v[0-9]*'`)
- CHANGELOG / CHANGES / HISTORY file
- Release workflow file (GitHub Actions, GitLab CI, Forgejo/Gitea Actions, Woodpecker, Drone)
- Forge-native release history (`gh release list`, `glab release list`, `fj release`, `tea releases list`)
- Published package (non-private `package.json`, `[project]` in `pyproject.toml`, `[package]` in `Cargo.toml`)

**Hard skips**: `package.json` has `"private": true`, or `$FORGE=bare` with no local-tag-only intent (ask user).

If release-capable:

1. Determine bump type (breaking -> major, feature -> minor, fix -> patch). Ask if unclear. Announce the version, bump sites, and plan. Existing authorization remains valid within its scope; ask before pushing the tag only when that authority is missing or the scope changes.
2. Guard against existing tag via `git rev-parse --verify --quiet "refs/tags/v$NEW_VERSION"` (note: `git tag -l` always exits 0 so it cannot be used as a guard).
3. Tag the merge commit on `$BASE_BRANCH` and push. The tag matches the bumped version and the dated CHANGELOG section.
4. Create a forge-native release object (`gh release create`, `glab release create`, `fj release`, `tea releases create`) - Bitbucket and bare have no platform release object; the tag itself IS the release.
5. Watch the release workflow with the forge-appropriate exit-status flag. `gh run watch` exits 0 on workflow failure without `--exit-status`. After the watch, confirm with an explicit status query.

Full procedures, the extract-changelog function, and per-forge release-watch commands are in `references/finish.md`.

## Output Contract

Follow `references/output-contract.md` when analyzing, reviewing, auditing, or improving existing
content; run start and finish mode without it. Path:
`docs/local/audits/dev-cycle/<YYYY-MM-DD>-<slug>.md`.

## Reference Files

- `references/start.md` - start-mode details: branch naming conventions, spec file template, brainstorming fallback chain
- `references/finish.md` - finish-mode details: forge and toolchain detection, per-forge and bare-git commands, CI watch traps, release cutting, rollback, and a worked GitHub run from B1 to B8
- `references/size-heuristics.md` - size-classification table, edge cases, and ambiguity questions
- `references/version-bump-sites.md` - version detection script and version locations across common ecosystems

## Rules

1. **Show evidence, not claims.** Put concrete verification (test counts, lint output, CI run URL) in PRs and final summaries; reviewers cannot approve what they cannot verify.
2. **Don't bundle unrelated work.** If mid-finish you notice a bug outside the branch's scope, file it (roadmap skill or an issue) - don't sneak it into the PR.
3. **Plain ASCII only.** No em-dashes, no `--` substitutes, no curly quotes, no decorative emoji. Functional status markers (`[OK]`, `[FAIL]`, severity emoji in reports from delegated skills) are fine.
4. **Keep the modes apart.** Start mode ends with a handoff, not implementation. Finish mode starts with verification, not committing new code. An explicit full-cycle request runs both back to back.
5. **Read before edit.** Read each file in the current session before you modify it.
