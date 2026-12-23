---
name: update-docs
description: >
  Update READMEs, changelogs, API docs, runbooks, and instruction files after changes; fix doc drift. Use for "update the docs" or a release sweep.
license: MIT
compatibility: "Requires git. Optional: python3 (link check), wc (size audits)"
metadata:
  source: iuliandita/skills
  date_added: "2026-03-25"
  effort: medium
  argument_hint: "[doc-or-path] (e.g., CLAUDE.md, docs/runbook.md)"
---

# Update Docs

Post-change documentation sweep. Captures non-obvious knowledge into the right docs, trims bloat, and keeps the repo's documentation surfaces aligned after changes that likely introduced drift.

## When to use

- After changes to infrastructure, configuration, architecture, operations, APIs, features, setup, or release and install paths
- After a merged PR, release cut, or version bump that likely caused doc drift
- When asked to refresh docs, instruction files, runbooks, changelogs, API docs, roadmaps, or README content
- When a session uncovered new gotchas, or the repo's docs are too thin and a minimal bootstrap is worth suggesting

## When NOT to use

- Writing a full documentation set from scratch without user approval
- Code correctness or security review - use **code-review** or **security-audit**
- Code quality, slop, or maintainability cleanup - use **code-simplification**
- Prompt authoring or reusable skill-file maintenance - use **prompt-generator** or **skill-creator**
- Full codebase audit across multiple domains - use **repo-audit** (it invokes update-docs as one pass)
- Git commit messages, PR descriptions, release announcement copy, or tag operations - use **git**
- Roadmap prioritisation and backlog shaping belongs to the **roadmap** skill; moving shipped `[planned]` / `[exploring]` items is roadmap Mode 2; stated version numbers and highlight prose belong here

---

## AI Self-Check

Before presenting documentation updates, verify:

- [ ] Existing doc surface checked first before creating a new markdown file
- [ ] README, changelog, API, roadmap, feature, runbook, and migration docs updated only where the change affected them and users need it
- [ ] No stale counts, dates, scores, or run references introduced or left in the docs in scope (Step 1.6)
- [ ] `.env.example` updated if env vars or runtime config changed
- [ ] **Docs match code**: commands, flags, config names, screenshots, and API examples are checked against the changed implementation
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

## Core Principle

**Document what the reader needs to act, in the file they will actually check.** Explain setup, public behavior, and required defaults when that audience needs them; avoid duplicating implementation inventories. Document: gotchas, decisions, failure modes, workarounds, implicit dependencies, release-facing deltas, and "the thing that took 30 minutes to figure out."

---

## Workflow

**Audit-only mode:** When invoked by repo-audit or asked to report/check docs, inspect applicable Steps 1-7, including companion shape and drift, without editing. Skip commit Step 8. Scope all checks to documentation affected by the requested change; private configuration and unrelated roadmaps are not an automatic sweep target.

Track Steps 1-8 as a checklist, including 1.5 and 1.6.

### 1. Identify What Changed

Check git diff and conversation context to understand what was modified:

```bash
# Uncommitted changes
git diff --name-only

# Committed changes since the last tag, or the last 10 commits without one
if BASE=$(git describe --tags --abbrev=0 2>/dev/null); then
  git log --oneline "$BASE..HEAD"   # empty output = no commits since $BASE
else
  echo "No tag; showing last 10 commits"
  git log --oneline -10
fi
```

If a roadmap states an older released version than the last tag, start from that version's tag instead.

Scan for changes in: configuration, infrastructure, service deployments, scripts, CI workflows, network/IP assignments, service versions, and anything operational.

### 1.5. Roadmap Freshness Check

Run this check whenever the repo has a roadmap - committed OR gitignored; private ones drift hardest. If none is found, the step is silent; absence of `ROADMAP.md` is not an error.

Run the script in `references/roadmap-freshness.md`. It discovers every roadmap file (tracked and gitignored), parses each `Current` / `Updated` / `Version` header, and reports `ROADMAP DRIFT` when the stated version is older than the latest tag, a release was cut after the header date, or the header is more than 14 calendar days behind HEAD. On drift it widens `RANGE` for Step 2. The reference also has the side-channel check for stale `Scanned` / `as of` dates inside the roadmap body; report those as separate observations.

When you update a roadmap and private and public ones both exist, update both: the public one carries user-visible highlights only, the private one internal detail.

Do NOT fabricate refreshed content. Call the staleness out so the user can decide whether to refresh manually.

### 1.6. Evidence Freshness Check

Evidence claims rot quietly: benchmark dates, run IDs, scores, skill or test counts, release
versions, "latest run". Whenever touching README, CHANGELOG, release docs, project status docs, or
any doc with evidence or quality wording, search it and the other tracked docs in scope
(`git grep -nE <pattern> -- '*.md'`) for dates, `N/N` ratios, counts, scores, and
"latest" or "current" claims.

Every claim needs its own artifact re-read in the same session: a count from the repo inventory
(`git ls-files '<the tracked glob the claim describes>' | wc -l`), a score or run ID from the file
that records it, a date from the report it came from. Never restate one from an earlier session or
from the doc making the claim.

When a stale evidence claim is found, either update it from the source artifact or rewrite it to
avoid brittle counts. Good: "Current repository gates pass for the public skill collection."
Risky: "Current gates pass for all 42 skills" unless you verified the count in the same run.

### 2. Categorize Doc Impact

Map each change to its documentation targets with the change-type table and the gotcha placement heuristic in `references/doc-targets.md`.

### 3. Check Whether the Repo's Docs Surface Is Missing or Too Thin

The docs are too thin when there is no `docs/` directory and no durable markdown beyond a stub `README.md`, when the `README.md` gives no setup, usage, API, or feature overview, or when changes keep causing drift with nowhere sensible to record it. Treat that as a separate observation before editing anything:

- Suggest a minimal docs bootstrap as a dismissable recommendation, small, concrete, and tailored to the repo type, for example `README.md`, `CHANGELOG.md`, `API.md`, `ROADMAP.md`, or `docs/adr/`. Don't create a full documentation set unless the user explicitly asks, and don't block routine doc maintenance on the suggestion.
- If the user declines, continue with the best available existing doc surface and note the limitation.
- With no docs at all, add a minimal entry to the project instruction file (CLAUDE.md, AGENTS.md, or equivalent) with the gotcha or operational note that prompted this. If the project has no instruction file, tell the user and suggest creating one with the essential gotcha; don't block on it.

### 4. Update Affected Docs

**For each affected doc, read it first, then make targeted edits.**

#### What to ADD:
- Gotchas that aren't obvious from code, and implicit dependencies between components (e.g., "must restart pod after SealedSecret update")
- Failure modes with their symptoms (e.g., "PLEG unhealthy = container runtime frozen"), and workarounds
- Operational constraints (e.g., "serial: 1 required - removing it updates all nodes simultaneously")
- Operational timing - when a procedure must run relative to a deployment step, say so explicitly (e.g., "Redis FLUSHALL must run after the new image is deployed but before traffic is routed back")
- Connection strings and service endpoints when IPs, ports, or hostnames change
- Decisions and their rationale
- User-visible feature additions, removals, and caveats in the doc where readers expect them
- Release-facing deltas: upgraded versions, upgrade notes, breaking changes, migration pointers, and rollback notes
- API behavior changes in `API.md`, endpoint docs, or the repo's canonical API surface; use the project's API or schema doc generator where it has one

Replace stale instructions instead of appending contradictory notes. Keep examples minimal but runnable, and changelog entries user-facing.

#### What NOT to add:
- Implementation defaults that the intended reader does not need for setup or correct use
- Standard framework/platform detail unrelated to the reader's task
- Information already in upstream docs
- Temporary state (in-progress work, one-time migration steps already completed)
- Verbose explanations - one line per gotcha, expand only if the fix is non-obvious

### 5. Verify Internal Links

After editing docs, check that internal references still resolve:

Prefer the repository's Markdown/link checker for affected documents. If none exists, this limited inline-link check resolves paths relative to each source document; it does not validate heading anchors, reference-style links, or nested Markdown syntax. Pass the reviewed document paths explicitly.

```bash
python3 - README.md docs/guide.md <<'PYLINK'
from pathlib import Path
from urllib.parse import unquote, urlsplit
import re, sys
failed = False
for name in sys.argv[1:]:
    source = Path(name)
    for raw in re.findall(r'\[[^\]]*\]\(([^()]+)\)', source.read_text()):
        destination = raw.strip().split(' "', 1)[0].strip('<>')
        url = urlsplit(destination)
        if url.scheme or url.netloc or not url.path:
            continue
        if url.path.startswith('/'):
            print(f"SITE-ROOT LINK: {source}: {raw}; validate against site configuration")
            continue
        target = source.parent / unquote(url.path)
        if not target.exists():
            print(f"BROKEN LINK: {source}: {raw}")
            failed = True
sys.exit(1 if failed else 0)
PYLINK
```

Fix each `BROKEN LINK` and rerun until the check exits 0. If files moved, search incoming references as well. Report unsupported link forms as unchecked, not passed.

### 6. Audit Project Instruction Files for Bloat

After updates, review the project's shared instruction file critically:

**Remove or condense if:**
- A gotcha was fixed and no longer applies (mark as resolved, then delete next session)
- Information is now in a runbook (replace with pointer)
- A section restates what's in the source (e.g., listing every container image tag)
- Multiple bullet points say the same thing differently
- A migration or one-time procedure is fully complete, verified, and won't recur (keep a one-liner)
- Version numbers that Renovate/CI keeps current automatically

**Keep if:**
- You'd waste 15+ minutes rediscovering it without the doc
- It's a cross-component interaction not visible in any single file
- It contradicts what you'd expect from reading the code
- It's a "don't do X" warning born from actual breakage

**Size targets:**
- Shared instruction files: aim for **under 40,000 characters** and under 500 lines even if the tool allows more. If over, move detailed sections to `docs/` and link.
- Individual sections: if a section exceeds 30 lines, consider splitting into a dedicated doc.
- Check size after edits: `wc -c CLAUDE.md AGENTS.md 2>/dev/null`

### 7. Sync Companion Instruction Files

If the project keeps multiple instruction files (`AGENTS.md` plus tool-specific variants, for example), keep them aligned after updates.

Inspect whether companions are symlinks, import stubs, generated files, or independent documents before editing. For a symlink to the canonical file, edit that source once; copying onto the same file is unnecessary. Preserve import stubs. For generated companions, edit their source fragments and run the repository generator. For independent files, update only the corresponding shared guidance and retain target-specific sections. Review the resulting diff; never overwrite an entire distinct companion as a synchronization shortcut.

**Default: instruction files are usually gitignored unless the project intentionally tracks them.** Check `.gitignore` and existing history before committing them.

### 8. Commit Documentation Changes

Record the initial staged and dirty state before editing. Keep a list of task-owned paths and hunks, including intended new public docs. Leave ignored/private files local. Stage only reviewed task changes with explicit paths or patch staging.

Before committing, inspect the complete staged diff and compare it with the initial index. If unrelated work was already staged, preserve it and leave the task's edits uncommitted unless the user has authorized an isolation method. Do not reset another person's index, stage every dirty Markdown file, or commit the whole index merely because some documentation changed. Follow the repository's commit workflow only when committing is within the request's scope.

## Handling Deprecated Features

When a feature, service, or API is deprecated during a session:
- **Keep the doc entry** with a `[DEPRECATED]` prefix and the date - don't delete immediately
- **Add the replacement** in the same section so readers find both
- **Follow repository and explicit user retirement policy first.** Verify its release, publication-date, and elapsed-time conditions before removing entries; lack of incoming references cannot shorten a promised grace period.
- **Only when no policy exists**, keep entries for two completed release cycles after the deprecation is published, then remove them only after checking incoming references and preserving any still-needed migration guidance. If release or publication evidence is unavailable, retain the entry and report what remains unverified.
- **Breaking changes** deserve their own bullet: what broke, what replaces it, any migration steps

## Output Contract

Follow `references/output-contract.md` on every invocation. Path: `docs/local/audits/update-docs/<YYYY-MM-DD>-<slug>.md`.

## Reference Files

- `references/roadmap-freshness.md` - the roadmap drift script and side-channel date check; run it in Step 1.5
- `references/agent-hygiene.md` - cross-cutting checks applied before returning (generated)
- `references/output-contract.md` - report format for every invocation (generated)
- `references/doc-targets.md` - change-type to doc-target table, gotcha placement heuristic, file locations; read in Step 2

---

## Rules

- **Treat merged PRs and releases as doc-drift signals, not guarantees.** Check for actual drift before editing.
- **Prefer the right existing doc over the nearest convenient one.** Put API changes in API docs, release deltas in changelogs, and planning changes in roadmap/status docs.
- **Do not rewrite healthy docs for style alone.** Keep edits tied to real operational value.
