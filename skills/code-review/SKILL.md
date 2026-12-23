---
name: code-review
description: >
  Review a diff, file, or module for bugs, regressions, edge cases, races, and leaks. Use for "review this diff" or "is this change correct". Not security or repo audits.
license: MIT
compatibility: "Works on any codebase. Optional: git (diff scope, blame) and the project's own linters (tsc, eslint, ruff, mypy, shellcheck, terraform, ansible-lint)"
metadata:
  source: iuliandita/skills
  date_added: "2026-03-25"
  effort: high
  argument_hint: "<file-or-pattern>"
---

# Code Review: Deep Correctness Audit

Find bugs that actually break things. Not style, not slop - correctness, reliability, and logic errors that will bite in production.

Covers application code, shell, and infrastructure as code.

## When to use

- Checking recent changes for bugs, regressions, edge cases, or fragile assumptions, including before merge or release
- Looking for logic errors that static tooling may miss

Every finding answers one of:

1. **Will it crash?** - null derefs, unhandled errors, resource exhaustion, missing imports
2. **Will it do the wrong thing?** - logic errors, off-by-ones, wrong comparisons, missing cases
3. **Will it break later?** - race conditions, implicit ordering, fragile assumptions, API contract drift

## When NOT to use

- Style, verbosity, or machine-generated code quality issues - use **code-simplification**; if it would cause incorrect behavior, keep it here
- Exploitable vulnerabilities, auth flaws, or secret scanning - use **security-audit**
- Pipeline config review, pipeline architecture, runner behavior, caching, or deployment-job bugs - use **ci-cd**
- End-of-session doc hygiene or instruction-file cleanup - use **update-docs**
- One run across bugs, security, quality, and docs - use **repo-audit**
- Database engine configuration and operations - use **databases**; application-level query bugs stay here
- Creating or managing PRs/MRs - use **git**

## AI Self-Check

Before reporting any finding at >= 80% confidence, verify:

- [ ] **Read full context**: read the entire function/file, not just the flagged line, plus the callers when the bug depends on how it is called. A pattern that looks wrong in isolation might be correct in context
- [ ] **Check for tests**: is there a test covering this case? Is the test correct?
- [ ] **Check git blame**: is this new code or battle-tested? Exclude pre-existing issues only in a diff-scoped review
- [ ] **Check for explaining comments**: comments establish intent; check that the implementation actually satisfies that intent
- [ ] **Cite the evidence**: exact file, line, and code in the agreed review scope that proves the issue. No citation = no finding
- [ ] **Adversarial self-check**: argue against each finding. If the counter-argument is convincing, drop it
- [ ] **Construct a failing case**: every finding describes a plausible failing input, race, leak, or regression; for P0 findings, give the specific input or sequence that triggers the bug
- [ ] **Verify API/stdlib claims**: never assert API or stdlib behavior from memory. 18% of "high-confidence" AI review suggestions contain factual errors about framework behavior, so look up whether a function is stable-sorted, returns a view, or handles null before making it a finding
- [ ] **Boundary values on numeric inputs flagged**: trace zero, negative, and overflow values through the actual input contract and callers; require a reachable failure before assigning confidence
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

---

## Workflow

### Step 1: Scope the review

Default scope based on context:
- If invoked right after writing code in this session -> **self-check** (review what you just wrote)
- If there are uncommitted changes (`git diff --name-only`) -> **recent changes**
- If the user specifies files/dirs/commits -> **targeted review**
- If the user asks for the whole codebase -> **full codebase review**, prioritized as in "Prioritizing in Large Codebases" and reported by category
- Otherwise -> ask the user

**Large diffs (> 500 lines):** Chunk by file. Review each file with its surrounding context, then do a cross-file pass looking for integration issues (mismatched types across boundaries, inconsistent error handling, broken call chains). Large diffs are also a code smell worth noting in Observations.

### Step 2: Gather project context

Before reviewing any code, build context:
1. Read project instruction files (`AGENTS.md` or equivalent) if present - project conventions, patterns, known gotchas
2. Check the project's language/framework versions (package.json, pyproject.toml, go.mod, etc.)
3. Understand the architecture - monolith, microservices, CLI tool, library?
4. Note any custom error handling patterns, logging conventions, or testing requirements

This context prevents false positives. A pattern that's wrong in a React app might be correct in a Node CLI tool.

### Step 3: Run mechanical checks first (if available and practical)

Run the project's own tools: `tsc --noEmit`, `eslint`, `ruff check`, `mypy`, `shellcheck`, `terraform validate`, `ansible-lint`. Skip a tool when:
- the project has no config for it (`shellcheck` needs none and is always worth running; run `ansible-lint` without one when the project is primarily Ansible)
- it is slow or not ready: `tsc` on 500+ TS files, `terraform validate` before `terraform init`
- the diff is small (< 5 files) or the user just wants a quick review

**When a tool isn't installed** (check with `command -v <tool>`): don't skip it silently. Tell the user once which tools are missing, with the package name and install command (for example "shellcheck isn't installed - consider `pacman -S shellcheck`"), then continue the review without it.

### Step 4: Review with four focus areas

Evaluate all four as you read; intent comes first because the rest depends on it.

1. **Intent**: what the code is supposed to do, from surrounding code, commit messages, PR descriptions, and comments.
2. **Logic paths**: every branch, loop, and condition on the happy path, each error path, and at boundaries (empty, zero, max, null, negative); all cases handled.
3. **Contracts**: argument types and shapes, input validation at API boundaries, state preconditions, error context, symmetric acquire and release.
4. **Conventions that affect behavior**: project rules on errors, transactions, and APIs; consistency with surrounding state handling; framework idioms; required tests on critical paths.

**Boundary value analysis** deserves special attention. Trace page=1, page=0, page=-1,
zero page size, the final page, and arithmetic overflow against the function's contract and
actual callers. Report a missing guard when invalid input can reach an operation that fails
or returns an incorrect result. `LIMIT` exceeding the remaining SQL rows is normally valid;
a slice end beyond an array may panic. Do not invent downstream division or assume every
numeric boundary is a bug. Apply the same evidence and confidence threshold as other findings.

**Downstream impact**: when reviewing changes to exported functions, interfaces, or API endpoints, grep for all callers/consumers. For config/env var changes, check all files that reference the changed key. A boolean toggle in one file can break feature-flag logic across twelve modules.

### Step 5: Score each finding

Rate every potential issue on a confidence scale of 0-100:

| Score | Meaning | Action |
|-------|---------|--------|
| 0 | False positive. Does not hold up under scrutiny. | Discard |
| 25 | Might be real. Could also be intentional or context-dependent. | Discard |
| 50 | Evidence is mixed; the failure has not been established. | Discard |
| 75 | Very likely real, but a material assumption remains. | Borderline |
| 80+ | Supported by concrete evidence and surrounding context; severity is separate. | **Report** |
| 100 | Dead certain. The code is definitively wrong. Evidence is unambiguous. | **Report** |

**Only report findings scored >= 80.** Quality over quantity. A report with 3 real bugs beats one with 20 maybes.

**Self-review mode exception:** When reviewing code you just wrote in this session, lower the threshold to >= 70%. The cost of fixing is near-zero right now, and you can skip the git blame step (everything is new). Focus harder on logic paths and contracts - that's where fresh code has the most bugs.

**Finding cap:** If you have more than 8-10 reportable findings, something is wrong - either the code is catastrophically bad (say so in the summary) or your threshold is too low. Prioritize ruthlessly. Wall-of-text reviews get ignored.

For each significant code change, ask: **What are the three most likely failure modes?** This question catches architecture-level bugs that line-by-line review misses - especially in AI-generated code where individual lines look fine but the overall design has gaps.

Before assigning a score, run the AI Self-Check list above. If you cannot cite the evidence or construct the failing input, return to Step 4 for that finding or lower the score rather than reporting it.

### Step 6: Report

Present findings grouped by severity, with concrete fixes. See Output Format below.

---

## Universal Patterns (All Languages)

Read `references/universal-patterns.md` for the full cross-language bug catalog.

Always check its ten buckets before calling a review complete: logic errors, null or absent values, error-handling gaps, races and shared state, resource leaks, boundaries and edge cases, API and data contracts, real performance traps, correctness-relevant convention violations, and tests that pass without proving the behavior.

---

## Prioritizing in Large Codebases

For full codebase reviews on repos with 100+ files, you can't read everything. Prioritize:

1. **Recently changed files** (`git log --since='2 weeks ago' --name-only`) - fresh code has more bugs
2. **Critical paths** - auth, payments, data mutations, API handlers, middleware
3. **Entry points** - main files, route definitions, CLI commands, event handlers
4. **Files without tests** - `git ls-files '*.ts' | while read f; do test -f "${f%.ts}.test.ts" || echo "$f"; done`
5. **Complex files** - long functions, high cyclomatic complexity, many branches
6. **Shared utilities** - bugs here multiply across the codebase

Skip: vendored code, generated files, test fixtures/snapshots, documentation, static assets.

For targeted reviews (diff/specific files), start with changed public interfaces, shared utilities, migrations, and concurrency boundaries, then read the full files being changed plus their immediate callers/callees. Context matters - a function that looks fine in isolation might be called incorrectly. Use tests and static analysis to validate suspected issues instead of reading the entire repo linearly.

---

## Language and Domain Highlights

Read `references/language-highlights.md` for the key highlights of each language and domain in scope. The full catalogs are the per-language files under Reference Files.

---

## What NOT to Flag

- **Pre-existing bugs** - issues on lines not touched by the current changes (when reviewing a diff).
- **Linter/compiler catches** - missing imports, type errors, formatting. The toolchain handles these.
- **Test-only code** - relaxed error handling in test fixtures/helpers is often fine.
- **Defensive code at boundaries** - input validation on external data is correct, not a bug.
- **Known framework quirks** - patterns that look wrong but are idiomatic for the framework.
- **TODOs with issue references** - `// TODO(#1234)` shows awareness, not negligence.
- **Generated / vendored code** - lock files, compiled output, auto-generated types, vendored deps. Schema migrations are not in this group, even when a tool scaffolded them: review them with the Databases checks.
- **Previously reviewed code** - if invoked multiple times in a session, focus on changes since the last review.
- **Rewrite requests** - do not request rewrites unless the current structure blocks correctness or maintainability.
- **Missing tests in general** - call out missing tests only when a specific behavior or risk needs coverage.

---

## Severity Classification

Each reported finding (confidence >= 80) uses the shared severity scale:

- **P0** - must fix: will crash, corrupt data, or produce wrong results in normal usage. Includes null derefs on common paths, data loss, race conditions that affect correctness, broken error propagation that hides failures, and security-adjacent logic errors such as auth bypass through a logic bug.
- **P1** - should fix: will cause problems under specific realistic conditions or degrade reliability over time. Includes edge case crashes, resource leaks, performance traps that will eventually hit, missing error handling on external operations, and convention violations that cause bugs in this codebase.
- **P2** - nice to fix: lower-urgency correctness risk, missing focused regression coverage for a confirmed bug, or maintainability issue with a plausible future failure mode.
- **P3** - backlog: real but non-urgent follow-up that should not block the reviewed change.
- **info** - informational: verified observation with no immediate action.

Rule of thumb: if you'd wake someone up at 2am over it, it's P0. If it can wait for the next sprint, it's P1. If it belongs in a backlog but still has a plausible failure mode, it's P2/P3.

---

## Output Format

Use the report templates in `references/report-format.md`: one for findings grouped by severity with before/after fixes, one for a clean review that still lists what was checked and which linters ran or were missing. Read it before writing the final report.

---

## Reference Files

- `references/universal-patterns.md` - cross-language bug patterns and failure modes
- `references/typescript.md` - TypeScript and JavaScript bug patterns
- `references/python.md` - Python bug patterns
- `references/shell.md` - shell bug patterns
- `references/java.md` - Java bug patterns
- `references/go.md` - Go bug patterns
- `references/iac.md` - infrastructure-as-code bug patterns
- `references/cicd-pipelines.md` - CI/CD bug patterns
- `references/ai-age-patterns.md` - AI-age correctness patterns and hallucination-driven bugs
- `references/databases.md` - application-level database bug patterns
- `references/report-format.md` - report templates for findings and clean reviews (read at Step 6)
- `references/language-highlights.md` - key highlights per language and domain, with the rule for languages that have no dedicated file

---

## Output Contract

Follow `references/output-contract.md` on every invocation. Path: `docs/local/audits/code-review/<YYYY-MM-DD>-<slug>.md`.

---

## Rules

- **One finding per bug, not per occurrence.** If the same pattern appears in 5 files, report it once with the affected locations. Don't pad the report.
- **Show the fix.** Every finding must include a concrete code fix, not just a description of the problem. If you can't show a fix, the finding isn't specific enough.
- **Don't repeat dismissed findings.** If the user acknowledged or dismissed a finding in this session, don't re-report it on subsequent invocations. They heard you the first time.
