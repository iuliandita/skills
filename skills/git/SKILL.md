---
name: git
description: >
  Git commits, branches, rebases, conflicts, reflog recovery, tags, releases, PRs/MRs on GitHub, GitLab, Forgejo, Gitea. Not code review.
license: MIT
compatibility: "Requires git. Optional: gh (GitHub CLI), glab (GitLab CLI), fj (Forgejo CLI), git-filter-repo, git-cliff"
metadata:
  source: iuliandita/skills
  date_added: "2026-03-24"
  effort: high
  argument_hint: "[git-task-or-target]"
---

# Git: Multi-Forge Production Workflow

Perform git operations, create PRs/MRs, and cut releases on GitHub, GitLab, and Forgejo/Gitea.
The goal is clean, signed, traceable history.

**Target versions**: see `references/versions.md` (verified per the receipt date
in that file). When citing a version, give that date with it.

## When to use

- Commits, branches, merges, rebases, stashes, conflicts, and remotes, including multi-forge mirroring
- PRs/MRs, tags, changelogs, releases, branch protection, and rulesets
- Recovery (reflog, reset, revert, cherry-pick, bisect) and scrubbing sensitive data from history
- Git configuration: aliases, hooks, attributes, credentials, SSH keys, tokens, signing
- PCI-DSS change management evidence

## When NOT to use

- CI/CD pipeline design - use **ci-cd**; this skill handles git operations *within* pipelines, not pipeline architecture
- PR/MR code review - use **code-review**; this skill creates PRs, doesn't review code in them
- Full application security audit - use **security-audit**; this skill covers secrets *in git history* and git-specific security, not application-level vulnerability assessment
- Docker image tagging strategy - use **docker**; this skill handles git tags, not container tags
- Post-session or post-merge documentation sweeps (README, changelog, runbooks) - use **update-docs**

---

## AI Self-Check

AI tools consistently produce the same git mistakes. **Before performing any git operation,
verify against this list:**

- [ ] **State read first.** `git status` and `git diff` checked before a commit; files read before they are edited.
- [ ] **No destructive ops without confirmation.** `reset --hard`, `push --force`, `branch -D`, `clean -fd`, `checkout .`, and `rebase` on shared branches all require explicit user approval. Propose safer alternatives first (`revert`, new branch, `stash`). A needed force-push uses `--force-with-lease` (refuses if the remote has unfetched commits); plain `--force` also needs team coordination.
- [ ] **Authorship correct.** Check the project's instruction file for author overrides. Many setups have a local git config that's wrong for the remote (e.g., Forgejo identity vs GitHub identity).
- [ ] **No secrets in commits.** Check `git diff --cached` for API keys, tokens, passwords, `.env` files, private keys, and embedded connection strings before committing. If found, unstage immediately.
- [ ] **No AI attribution in commits.** Never add `Co-Authored-By` or `Signed-off-by` lines for AI, or any mention of AI tools. No exceptions unless the project explicitly requires it.
- [ ] **No local agent files in commits.** `.claude/`, `.cursor/`, `.codex/`, `.superpowers/`, `.worktrees/`, `docs/local/`, `PLAN.md`, `SECURITY-AUDIT.md` are local artifacts: verify `.gitignore` covers them BEFORE staging. Follow the repo's policy for `AGENTS.md` and other instruction files, and never mention local-only ones in commit messages.
- [ ] **Branch target correct.** Verify you're on the right branch before committing. Verify the PR/MR targets the right base branch.
- [ ] **Requester authorized for admin changes.** In shared chats, do not commit or push infrastructure, Kubernetes, secrets, firewall, or other admin changes from a participant who is not authorized to approve them. Stop and ask the authorized owner first.
- [ ] **Remote target correct.** Multi-remote setups exist. Check which remote(s) to push to. Some projects push to multiple remotes (e.g., Forgejo + GitHub).
- [ ] **Signing configured.** If the project requires signed commits, verify signing works before committing (`git log --show-signature -1`).
- [ ] **No `--no-verify`.** Never skip pre-commit hooks unless the user explicitly asks. Hooks exist for a reason - fix the underlying issue instead.
- [ ] **No interactive flags.** Never use `-i` (interactive) flags (`git rebase -i`, `git add -i`) in automated contexts - they require TTY input.
- [ ] **Tags pushed separately.** `git push` doesn't push tags by default. Push the release tag by name: `git push origin <tag>`. Never `git push --tags` (it pushes every local tag, including stale or experimental ones).
- [ ] **Forge-CLI subcommands verified.** Before scripting `fj`/`gh`/`glab`/`tea` commands in a runbook, hooks, or CI, confirm the subcommand and flags exist on the target version (`<cli> <cmd> --help`). These CLIs add, rename, and remove subcommands across minor versions; docs lag behind the binary.
- [ ] **Ref safety checked**: branch, remote, upstream, and worktree path are verified before history edits
- [ ] **Recovery path known**: reflog, backup branch, or bundle exists before destructive history operations
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

---

## Workflow

### Step 1: Identify the forge and project context

`git remote -v` shows the forge, or several of them. `.github/`, `.gitlab-ci.yml`, and `.forgejo/`
are only hints; for a PR/MR the target remote decides (Step 3b).

Read the project's instruction file (`AGENTS.md` or equivalent) for:
- **Commit conventions** (message format, scope list, authorship overrides)
- **Branch strategy** (trunk-based, feature branches, release branches)
- **Remote setup** (which remotes exist, which to push to, SSH keys)
- **Release process** (version bump files, tag format, changelog)
- **Signing requirements** (GPG, SSH, or unsigned)
- **Content restrictions** (domains, tool names, paths that must not appear in git history)

### Step 2: Determine the operation

Pick the matching step below. For any conflict, use the conflict rules in Step 3b.3. Signing, git configuration, history scrubbing, and branch
protection are in the references (see Reference Files).

### Step 3a: Commit workflow

Track these six steps as a checklist:

1. **Check state**: `git status` (never `-uall` on large repos) + `git diff` (staged and unstaged)
2. **Stage selectively**: check the changes, including untracked files, for secrets first (staging already writes them to the object database), then `git add <specific files>` - never `git add -A` or `git add .` without reviewing what's included. Leave out binaries and generated files that don't belong.
3. **Check the diff**: `git diff --cached` - read what you're about to commit. Look for secrets, debug code, TODO comments, accidental changes to unrelated files. If anything does not belong, unstage it (`git restore --staged <file>`) and return to step 2.
4. **Write the message**: follow the project's convention. Default format:

```
type(scope): concise description

Optional body explaining *why*, not *what*.
```

Select `type` from: `feat`, `fix`, `docs`, `refactor`, `chore`, `ci`, `build`, `revert`.
Extended types (use if the project convention allows): `test`, `perf`, `security`.
**Always check the project's instruction file and recent `git log` first** - the project may have a
different type list or naming convention. Project instructions override these defaults.

Use a **scope** (component, module, or area: `fix(auth): token expiry`) unless the change is truly
cross-cutting or the project doesn't use scopes.

**Breaking changes**: append `!` after the type/scope: `feat(api)!: drop v1 endpoints`.
For detailed breakage notes, add `BREAKING CHANGE:` in the commit body footer.

Message guidelines:
- Imperative mood, first line under 72 characters, body wrapped at 72
- Reference issue/ticket numbers where applicable
- **Casual, human-sounding tone.** Like a competent human wrote it, not an AI.
  Good: `fix(caddy): self-healing volume permissions`, `feat(auth): add OIDC login`
  Bad: "fix stuff", "wip", "update files", "enhance the robustness of the authentication module"
- **Plain ASCII only.** No em-dashes, curly quotes, ligatures, or fancy punctuation.

5. **Commit**: with any required authorship overrides and signing flags from project config.
6. **Verify**: `git log -1 --format="%h %s%n  Author: %an <%ae>%n  Committer: %cn <%ce>"` - check authorship, and the signature where signing is required (`git log --show-signature -1`), before pushing. If authorship is wrong and the commit is unpushed, fix the identity config, run `git commit --amend --reset-author --no-edit`, and repeat this step.

### Step 3b: PR/MR workflow

**First check**: does the project use feature branches? Read the project instruction file. The default
here assumes collaborative development with review. Working directly on `main` is acceptable for a
solo project when the user or its instructions explicitly prefer it.

Identify the forge from the selected PR/MR target remote with `git remote get-url <remote>`.
Resolve SSH aliases and confirm ambiguous self-hosted forges from repository configuration
or the remote's web UI. Then check for the matching CLI (`gh`, `glab`, or `fj`). See
`references/forge-workflows.md` for forge-specific commands and web/API fallbacks.

Select verification from the diff and repository policy. Opening a PR does not by itself
justify a full build, integration suite, or release pipeline. Run affected checks and
honor required merge gates; reuse passing results for the same revision and relevant inputs.
If CI does unnecessary work, use **ci-cd** to scope its triggers and jobs rather than
bypassing checks or repeatedly dispatching the full pipeline.

General flow:
1. **Create feature branch**: `git checkout -b type/short-description` (e.g., `feat/user-search`, `fix/auth-bypass`), lowercase and hyphenated. The prefix is the commit type, or `security/` for a security fix (consider if this should be a private advisory instead).
2. **Make changes**: each commit should be a logical unit.
3. **Rebase onto base**: `git fetch <target-remote>`, then `git rebase <target-remote>/<base>`. Never merge the base into the feature branch. Resolve conflicts: look for `<<<<<<<`, `=======`, `>>>>>>>` markers, keep the correct content from both sides (often both additions belong), then `git add` and `git rebase --continue`. For merge strategy guidance, see `references/forge-workflows.md`.

   **Dependency file conflicts** (`package.json`, `Cargo.toml`, `go.mod`, `pyproject.toml`), here and in any other merge or rebase: keep additions from both branches; when the same dependency has conflicting version pins, reconcile both branches' constraints and intent, then let the package manager resolve a compatible version and validate the affected behavior. Do not use `--ours` or `--theirs` for dependency manifest conflicts - these silently drop one branch's additions. Never hand-edit or hand-merge the lock file: after resolving the manifest, regenerate it with `npm install`, `yarn install`, `go mod tidy`, `uv sync`, or `cargo update --workspace` (not `cargo generate-lockfile`, which bumps every crate).
4. **Push**: `git push -u <push-remote> feat/short-description`. Then verify the remote actually
   advanced: compare `git rev-parse HEAD` with the forge PR/MR head SHA (`gh pr view ...`,
   `glab mr view ...`, or forge API). Do not rely on a terse or aliased push wrapper alone.
   If upstream tracking is missing or odd, push the exact refspec explicitly and re-check the
   PR/MR head before claiming the update landed.
5. **Create PR/MR**: target the selected repository and base branch with its forge CLI or web UI.
   Use a clear title under 70 characters and a short body covering the change and verification.
6. **Review cycle**: address feedback with follow-up commits by default. Rebase and push with `--force-with-lease` only on a private feature branch after explicit user confirmation and a fresh fetch. Never rewrite a shared branch.
7. **Merge**: squash-merge for clean history (default), or rebase-merge if commit history is meaningful.
8. **Cleanup after merge**: use the target remote's default branch from
   `git ls-remote --symref <target-remote> HEAD`, subject to repository rules. With a clean
   checkout and that local branch available in this worktree, fetch the target remote.
   Verify the local default is an ancestor of its remote-tracking branch before switching
   to it and running `git merge --ff-only <target-remote>/<default>`. Leave dirty, divergent,
   or unavailable checkouts alone. Delete branches only as repository policy allows and
   use `git branch -d <feature>` for local cleanup when Git can verify it was merged.

### Step 3c: Release workflow

Read `references/forge-workflows.md` for forge-specific release creation.

**Versioning scheme**: semver `vMAJOR.MINOR.PATCH` with optional pre-release suffixes. When starting
work on a new minor version, tag `vX.Y.0-alpha.1` and increment (`-alpha.2`, `-alpha.3`) as you
iterate; when stable, drop the suffix. Alpha tags still get a forge release, marked pre-release,
and the project instruction file defines whether they trigger image builds. Stable and patch
releases get the full path: tag, release, image build, deploy.

Track these six steps as a checklist:

1. **Version bump**: update all version files (check the project instruction file for the list - every project is different).
2. **Commit**: `chore: bump version to X.Y.Z` (or `chore: bump version to X.Y.Z-alpha.N`)
3. **Tag**: `git tag -a vX.Y.Z -m "vX.Y.Z"` (annotated tags, not lightweight).
4. **Push**: push commits AND tags. `git push origin main && git push origin vX.Y.Z`. If multi-remote, push to all.
5. **Create release**: GitHub (`gh release create`), GitLab (`glab release create`), or Forgejo (API/web).
   For alpha/pre-release: `gh release create vX.Y.Z-alpha.N --prerelease --title "vX.Y.Z-alpha.N"`
6. **Verify**: check that CI/CD picked up the tag and started the release pipeline. If it did
   not, confirm the tag reached the remote (`git ls-remote --tags origin vX.Y.Z`) and matches
   the workflow's tag trigger, then return to step 4.

**Changelog generation**: default to the project's existing tool. With none, use
`gh release create --generate-notes` (PR titles since the last tag) on GitHub, or `git-cliff`
when the project keeps a committed `CHANGELOG.md`. The `!` marker and consistent scopes make
either output more useful.

### Step 3d: Recovery operations

Read `references/recovery-and-maintenance.md` for detailed recovery
procedures (reflog, bisect, rerere, filter-repo, etc.).

Git almost never loses data. Reflog retention is configurable: defaults are 90 days for reachable entries and 30 for unreachable entries; expiration and GC can remove recovery data.

- **Undo last commit**: `git reset --soft HEAD~1` keeps the changes; `git reset --hard HEAD~1` discards them - **DESTRUCTIVE, confirm first**
- **Revert a pushed commit**: `git revert <sha>` (creates a new commit, safe for shared branches)
- **Lost commit or deleted branch**: find the SHA in `git reflog`, then `git checkout -b branch-name <sha>`
- **Find which commit broke something**: `git bisect start HEAD v1.0.0 && git bisect run <test command>`. Exit codes: 0 = good, 1-127 except 125 = bad, 125 = skip this commit, 128-255 = abort the bisect immediately.
- **Squash last N commits (no interactive rebase)**: `git reset --soft HEAD~N && git commit -m "feat: combined change"`
- **Scrub secrets from history**: rotate the secret first, then follow "Secret remediation" in `references/security-and-signing.md` before running anything. Stop if `command -v git-filter-repo` finds nothing (`pipx install git-filter-repo`, or the distro package). The rewrite needs explicit approval, team coordination, and a pre-rewrite bundle; force-push ALL branches and tags with a per-ref `--force-with-lease`. Pass the leaked value only through a mode-0600 temporary replacement file populated from a secret manager or no-echo stdin, removed after use - never in argv, command text, or shell history.

---

### Step 3e: Diverged branch resolution

When `git pull` fails with "divergent branches" or `git status` shows "have diverged":

1. **Understand the divergence**: `git log --oneline HEAD..origin/branch` (what remote has) and `git log --oneline origin/branch..HEAD` (what you have locally).
2. **Choose strategy based on context**; if unclear, inspect both histories and repository policy first, and do not run a configuration-dependent pull as a probe:
   - **Your commits matter, or both sides have real work**: `git pull --rebase origin branch`, resolving conflicts at each step.
   - **Only the remote commits matter** (someone force-pushed, or you want to discard local): `git reset --hard origin/branch` - **DESTRUCTIVE, confirm first**.
3. **After resolving**: verify with `git log --oneline -10` that history looks correct.
4. **Prevent recurrence**: if this was caused by force-push on a shared branch, set up branch protection. If caused by forgetting to pull before committing, consider `git config pull.rebase true` for rebase-on-pull default.

---

### Step 3f: Bulk repo update workflow

When asked to pull or update many repositories under a directory, keep the run sequential,
auditable, and conservative. Track steps 3-7 per repository, and give a reason for each one skipped.

1. Discover only real repo roots first, usually direct children of the requested directory
   unless the user explicitly asks for a recursive scan. Avoid vendored repos, worktrees,
   dependency caches, and generated checkouts.
2. Process repos one at a time. This avoids hammering SSH remotes, rate
   limits, or firewall protections.
3. For each repo, record the branch, upstream, and dirty state before changing anything.
4. Run `git fetch --all --prune`, then `git pull --ff-only --recurse-submodules` only
   when an upstream exists. Do not create merge commits during bulk maintenance.
   When submodules are present, also run `git submodule update --init --recursive` after
   the pull - `--recurse-submodules` updates existing submodule checkouts but does not
   initialize new submodules added since the last pull.
5. If authorized to stash local changes, record the original index and worktree diffs,
   create a named stash, fast-forward, then use `git stash apply --index` with that stash's
   exact object id. Keep it until both content and the staged/unstaged split are verified.
6. If applying the index conflicts, preserve the stash and stop updating that repository.
   Resolve against the saved staged and unstaged patches deliberately; never blanket-unstage
   user work. Report the unresolved repository and continue independent repositories.
7. Verify every repo with `git rev-list --left-right --count HEAD...@{u}` and
   `git status --porcelain`. Report repos that remain dirty or have no upstream.

---

## Multi-Forge Patterns

- Keep `origin` as the primary development remote and name mirrors explicitly.
- Push to multiple remotes explicitly; do not make "push everywhere" the default.
- Use separate SSH keys per forge.
- Remember that CLI auth can be overridden by environment variables, especially `GITHUB_TOKEN`.

Detailed multi-forge workflows stay in `references/forge-workflows.md`.

---

## Commit Signing

Sign commits, because unsigned authorship is trivial to spoof. SSH signing is the default
recommendation for most teams. GPG still matters where long-lived key
lifecycles or policy require it. gitsign suits low-management open-source flows, but it changes
the trust model. Setup is in `references/security-and-signing.md`.

---

## Security

- Use secure credential helpers, not plaintext storage.
- Use hooks for secrets, lint, and branch protection, but treat untrusted hook configs as code execution surfaces.
- If a secret hit history, scrub it and rotate it. History rewriting does not undo the exposure.

Details, including hardening and cloning untrusted repositories, are in `references/security-and-signing.md`.

---

## PCI-DSS 4.0 Change Evidence

For repositories in PCI scope, use signed commits, protected branches, required review, linked test
and security checks, and retained or exported forge audit evidence for the organization's applicable software
change controls. Map each control to the current PCI DSS text with the assessor; Git configuration
alone does not prove training, environment separation, or the full change-management process.
Signed commits authenticate a signing key under the chosen trust model. They do not prove that the
signer completed security training or that the change was reviewed, tested, or authorized.
Git history is part of the audit trail: do not rewrite it on release branches.

---

## Reference Files

- `references/forge-workflows.md` - GitHub, GitLab, and Forgejo-specific patterns for PRs/MRs,
  releases, branch protection, rulesets, CLI usage, and API calls
- `references/security-and-signing.md` - commit signing setup (SSH/GPG/gitsign), credential
  management, secret scanning, CVE reference, git security hardening
- `references/recovery-and-maintenance.md` - reflog, bisect, rerere, filter-repo, stash,
  worktree, submodule/subtree, large repo optimization, housekeeping
- `references/versions.md` - dated version receipts (pins, sources, security floors)

## Output Contract

Follow `references/output-contract.md` to analyze, review, audit, or improve existing content;
do other git work and answer questions without it. Path: `docs/local/audits/git/<YYYY-MM-DD>-<slug>.md`.

## Rules

The AI Self-Check above holds the per-operation guards (confirmation for destructive ops,
authorship, selective staging, hooks, tags, force-push, admin authorization). These add:

- **Show the target set before cleanup.** Never run commands that delete branches, tags, or
  ignored files without listing what they will remove first.
- **Prefer revert over history rewrite on shared branches.** Rewrites need a force-push and
  break every other clone.
