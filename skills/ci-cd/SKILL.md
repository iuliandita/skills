---
name: ci-cd
description: >
  CI/CD pipelines and runners: GitHub Actions, GitLab CI, Forgejo/Gitea Actions, Woodpecker. Use for failing or flaky jobs, caching, SHA pinning.
license: MIT
compatibility: "Optional: gh (GitHub CLI), glab (GitLab CLI), fj (Forgejo CLI), actionlint"
metadata:
  source: iuliandita/skills
  date_added: "2026-03-24"
  effort: high
  argument_hint: "[platform-or-workflow]"
---

# CI/CD Pipelines: Multi-Platform Production Infrastructure

Write, review, and architect CI/CD pipelines across GitHub Actions, GitLab CI/CD, Forgejo
Actions, Gitea Actions, and Woodpecker.

**Target versions**: see `references/versions.md` (verified per the receipt date
in that file). Do not restate version numbers here.

## When to use

- Writing or reviewing CI/CD pipeline configs (GitHub/Forgejo/Gitea Actions, `.gitlab-ci.yml`, `.woodpecker/*.yaml`)
- Designing pipeline architecture (stages, parallelism, caching, deployment strategies)
- Hardening pipelines against supply chain attacks (SHA pinning, image signing, provenance)
- Setting up security scanning in CI (SAST, SCA, container scanning, secret detection)
- Configuring runners (install, register, executor choice, hardening) - see `references/runners.md`
- Setting up caching strategies or artifact management
- PCI-DSS 4.0 compliance for CI/CD
- Migrating pipelines between platforms (GitLab -> GitHub, GitHub -> Forgejo)
- Troubleshooting failed pipelines, flaky jobs, or runner issues

## When NOT to use

- Kubernetes manifests, Helm charts, cluster architecture - use **kubernetes**
- Dockerfiles, Compose stacks, container image optimization - use **docker**
- Terraform/OpenTofu infrastructure-as-code - use **terraform**
- Ansible playbooks, configuration management - use **ansible**
- Security audits of application code (SAST findings, auth bugs) - use **security-audit**
- Correctness review of application code that happens to be pipeline-adjacent - use **code-review**.
  Pipeline config review, debugging, architecture, and CI-specific hardening stay in this skill.
- Database migration or schema work - use **databases**
- Commits, PRs/MRs, tags, and releases that trigger pipelines - use **git**

## AI Self-Check

Verify generated pipeline config against this list before returning it.

**Review mode:** when auditing an existing pipeline, each item that fails is a finding. Report
every failure with file and line reference.

- [ ] **Mutable references pinned**: third-party actions and images pinned to full commit SHA or digest, with a `# vX.Y.Z` comment; includes and templates pinned where supply-chain risk matters. The tj-actions, reviewdog, and Trivy compromises all moved mutable tags.
- [ ] **Permissions**: explicit `permissions:` block on every GitHub Actions workflow (read-only default). GitLab: protected variables scoped correctly. Pull-request workflows from forks stay read-only unless explicitly isolated.
- [ ] **No secrets in config**: no hardcoded tokens, passwords, or API keys. Use CI/CD secret variables or vault integration; for cloud deploys, OIDC or short-lived federation instead of long-lived static secrets.
- [ ] **No `latest` or floating aliases**: runner, tool, and base images use specific versions or SHA256 digests - `node:22`, not `node:lts`; `python:3.13`, not `python:3`. The pinning item above still applies.
- [ ] **Caching strategy**: dependency caches keyed by lockfile and toolchain version, with no broad caches that restore stale dependencies; build outputs use artifacts (not cache).
- [ ] **Fail-fast security**: SAST, dependency scanning, and secret detection run early (not after deployment).
- [ ] **Production authorization**: honor required environment approvals and the repository deployment policy; preserve explicit authorization already granted for the release, which does not waive required environment protection.
- [ ] **SBOM generation**: release pipelines generate and attach SBOMs (SPDX or CycloneDX). Useful inventory evidence; mandatory only when an applicable control/policy requires this format. Add provenance or attestations where the forge supports them.
- [ ] **Minimal scope**: jobs have minimum required permissions, access only needed secrets, and run only needed steps.
- [ ] **No `allow_failure` without justification**: if a job can fail, explain why in a comment.
- [ ] **Trigger scoping**: `on: push` without branch/path filters runs on every push to every branch - scope to `branches: [main]` and/or `paths:` filters. Same for GitLab: `rules:` with `if` conditions, not bare `only: [pushes]`. In monorepos, limit the matrix to what changed.
- [ ] **No expression injection** (GitHub Actions): `${{ }}` expressions never used directly in `run:` blocks. Assign to `env:` first. `github.event.*` is attacker-controlled. Avoid `github.ref_name` in security-sensitive contexts (injectable via crafted tag/branch names).
- [ ] **Runner trust checked**: advice distinguishes hosted, self-hosted, fork, and protected-branch execution.
- [ ] **Self-hosted runners ephemeral on public/untrusted repos**: non-ephemeral shell runners on repos that accept outside PRs is the top self-hosted-runner compromise vector. Verify `--ephemeral` (GitHub, Gitea) or, on Forgejo, a verified single-job exit lifecycle plus fresh per-job host/container state - a capacity limit or daemon restart alone is not ephemerality. Add approval gates for outside contributors. See `references/runners.md`.
- [ ] **Docker socket mount scope**: `/var/run/docker.sock` mounted into a job gives it root on the host. Only acceptable for trusted internal pipelines. Public/shared runners need DinD sidecar or rootless buildkit instead.
- [ ] **Scan gate has a baseline, not a blanket block**: container/IaC/SAST scanners introduced with `exit-code 1` and zero suppression always get disabled. Use the ratchet pattern (non-blocking -> baseline -> block new only) from `references/best-practices.md`.
- [ ] **Ignore-list entries have expiry dates**: every `.trivyignore`, `.grype.yaml`, Dependabot `ignore`, or Renovate `ignoreDeps` entry includes a comment with revisit date + owner. No dates = zombie tech debt.
- [ ] **Lockfiles committed**: `package-lock.json`, `bun.lock`, `Cargo.lock`, `go.sum`, `uv.lock` belong in version control for applications. Manifest-only commits break reproducibility.
- [ ] **Auto-merge gated on tests, not just lint**: Dependabot/Renovate auto-merge without test coverage of the changed area is a supply-chain shortcut.
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

## Workflow

### Step 1: Identify the platform

| Signal | Platform |
|--------|----------|
| `.github/workflows/*.yml` | GitHub Actions |
| `.gitlab-ci.yml` | GitLab CI/CD |
| `.forgejo/workflows/*.yml` | Forgejo Actions |
| `.gitea/workflows/*.yml` | Gitea Actions |
| `.woodpecker/*.yaml` or `.woodpecker.yaml` | Woodpecker (Gitea/Forgejo) |
| User says "work" / "gitlab" / `glab` | GitLab CI/CD |
| User says "home" / "forgejo" / `fj` | Forgejo Actions |
| User says "gitea" | Gitea Actions (or Woodpecker if 1.20 or older) |
| User says "github" / "ghcr" / `gh` | GitHub Actions |

If unclear, ask before writing config. GitHub Actions syntax that "mostly works" in Forgejo
breaks silently on edge cases.

### Step 2: Gather requirements

Establish the triggers, build stack, tests, deployment target, compliance requirements, and
whether runners are self-hosted (affects available tools and caching).

### Step 3: Apply platform-specific patterns

Read the platform file, then the topic files that apply:

- `references/github-actions.md` - GitHub Actions patterns, templates, and security hardening
- `references/gitlab-ci.md` - GitLab CI/CD 19.x patterns, SaaS vs self-managed differences, Catalog, Components, security
- `references/forgejo-gitea-actions.md` - Forgejo Actions templates, SHA discovery, gotchas, and `fj`; Gitea Actions, troubleshooting, Woodpecker, and Drone migration. For Forgejo, start with its "Key differences from GitHub Actions" table: the syntax is reused without a compatibility guarantee
- `references/runners.md` - self-hosted runners, all 5 implementations: install, register, executor choice, Linux vs macOS, hardening
- `references/monorepo-patterns.md` - several services sharing a library: path-based triggering, shared library detection, selective builds, Python monorepos
- `references/best-practices.md` - dependency updates, layered linting, scanning matrix, review gates, merge queues, rollout order
- `references/supply-chain.md` - incident timeline, SHA pinning, SBOM/SLSA, image signing, PCI-DSS, post-compromise response; its AI-Age Supply Chain Risks section covers slopsquatting, AI agents in CI/CD, and prompt injection in pipelines

For a requested deployment pipeline, account for every lifecycle stage selected in Step 2 and
include an explicit deployment job or a clearly marked deployment placeholder. Name its target
environment and authorization/protection requirement. Label test/build-only output as incomplete
for deployment. Do not add a deploy stage to a CI-only request.

### Step 4: Validate

Lint generated config (`actionlint` for GitHub/Forgejo/Gitea Actions, `glab ci lint` for GitLab).
Detect first: `command -v actionlint >/dev/null || echo "actionlint missing"`. If the linter or
the AI Self-Check fails, fix the config and return to Step 3; repeat until clean. Report any linter you could not run.
actionlint only auto-discovers `.github/workflows`; pass `.forgejo/workflows/*.yml` paths
explicitly. Declare custom runner labels under `self-hosted-runner.labels` in `actionlint.yaml`;
never change `runs-on` only to satisfy the linter.

## Dependency update PRs

For Renovate or Dependabot PRs, read the changelog and release notes across the version
range, identify affected callers, and choose a behavioral check for the changed dependency.
Check CI, lockfile consistency, and grouped updates before merging. See
`references/dependency-prs.md` for triage and when to close or pin an update.

## Cross-Platform Patterns

### Stage ordering (all platforms)

Select stages by changed behavior, dependencies, and repository policy; this is an ordering
guide, not a requirement to run every stage on every PR. Start with fast affected checks.
Build or run integration suites when the change can affect their results; reserve unrelated
expensive matrices and release work for suitable scheduled, post-merge, or release runs.
See `references/best-practices.md` for check selection and conditional required gates.

Default order: lint, test, build, scan the build output, deploy.

### Caching strategy

Cache is a speed optimization, not a correctness mechanism: it may evict at any time and
pipelines must work without it. Artifacts are for inter-job data. `astral-sh/setup-uv` and
`actions/setup-go` have built-in caches, and `actions/setup-python` takes `cache: pip` or `cache: poetry`. GitLab keys on
`cache:key:files`. For Docker layers use a BuildKit cache mount or a registry cache
(`--cache-from type=gha` on GitHub, `--cache-from $CI_REGISTRY_IMAGE:cache` on GitLab).

### Secret management

| Platform | Mechanism | Scope control |
|----------|-----------|---------------|
| **GitHub** | Repository/org/environment secrets | Per-environment, per-repo, per-org. Deployment branches. |
| **GitLab** | CI/CD variables (project/group/instance) | Protected branches/tags, environments, masked in logs. |
| **Forgejo** | Repository/org secrets | Per-repo, per-org. No environment scoping yet. |

Never echo secrets, pass them as CLI args (visible in `ps`), or write them to logs or artifacts.
Use environment variables or file-based injection. Never use protected variables on unprotected
branches; GitLab leaves them silently empty there.

### Credential lifecycle

Trace issuer trust, job identity, secret injection, downstream permissions, rotation, and revocation. Test expired or revoked credentials in an approved nonproduction job and confirm logs, caches, and artifacts contain no values. Keep provisioning/state concerns with **terraform** and workload refresh/reload with **kubernetes**; document the owner at each boundary.

### Deployment gates

| Environment | Trigger | Approval |
|-------------|---------|----------|
| **Dev/Preview** | Relevant app changes or requested preview | Per project policy |
| **Staging** | Merge to main | None (auto-deploy) |
| **Production** | Tag or manual dispatch | Required reviewer(s) |

GitLab: `when: manual` + `environment:`. GitHub: `environment:` with protection rules.
Forgejo: manual dispatch (`workflow_dispatch`).

## PCI-DSS: CI/CD Compliance Mapping

For in-scope systems, map controls to the actual requirement and assessment evidence:

| Requirement | CI/CD contribution |
|---|---|
| 6.2.3 | Review bespoke/custom software before release; document coverage and findings handling |
| 6.3.2 | Maintain software/component inventory; an SBOM can support this |
| 6.5.1 | Record production change approval, testing, impact, and recovery procedures |

Tool presence does not establish compliance. Artifact signing and SBOM formats are useful
controls, not universally prescribed PCI implementations. See `references/supply-chain.md`
for assessment boundaries and primary sources.

## Template Conventions

- **`@<sha>`** in GitHub Actions templates is a placeholder. Replace it with the real 40-character
  commit SHA for the indicated version, from the action's releases page.
- **Image tags** in templates use floating minor versions (e.g., `oven/bun:1.2`, `docker:29.9`)
  for readability. For production, pin to a specific patch version or SHA256 digest.

## Output Contract

Follow `references/output-contract.md` when analyzing, reviewing, auditing, or improving existing
pipelines; answer questions and build new config without it. Path:
`docs/local/audits/ci-cd/<YYYY-MM-DD>-<slug>.md`.

## Rules

- **Test the pipeline itself.** Use `act` for GitHub Actions or `gitlab-ci-local` for GitLab,
  or the platform's dry-run mode. Don't discover pipeline bugs in production.
