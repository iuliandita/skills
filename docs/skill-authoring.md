# Skill authoring: opening summaries

The first body paragraph of each `SKILL.md` gives readers a concise summary
of the skill. These are collection conventions, independent of how an
installer or directory renders the file. The YAML `description` supplies
activation hints and may also appear in skill listings.

## Constraints

The first paragraph after the `# Title: Subtitle` H1 must:

- be a single paragraph, 110-350 characters (the frontmatter `description`
  has its own 80-170 window, below)
- not start with a bold block (`**...**`) - version tables, warnings, and
  other bold-led content go below it, never above it
- not contain a version number (`\d+\.\d+\.\d+`)
- not end in a colon (a truncated preview of an unfinished sentence reads as
  broken copy, even when the colon correctly introduces a bullet list below)

`scripts/check-first-paragraph.sh` enforces these mechanically and runs in CI.

## Exemplar

`skills/code-review/SKILL.md`:

```markdown
# Code Review: Deep Correctness Audit

Find bugs that actually break things. Not style, not slop - correctness, reliability, and logic errors that will bite in production.
```

The paragraph names the task and its scope without repeating the title.

## Fixing a paragraph that fails the check

`scripts/check-first-paragraph.sh` is a proxy for the goal, not the goal
itself. Passing its character window by prepending a sentence that restates
the paragraph right below it makes the page worse, not better - a reader
hits the same claim twice. Apply these moves in order, and stop at the first
one that works:

1. **Split at a sentence boundary.** If the paragraph is too long but its
   existing first sentence already summarizes the skill, break the paragraph
   after that sentence: paragraph one is the existing sentence, the rest
   becomes paragraph two. Zero new words. If paragraph one then lands under
   110 characters, pull the next existing sentence up instead of writing new
   copy. This is the correct fix for most TOO-LONG cases -
   `debian-ubuntu`, `session-handoff`, `nixos`, `rhel-fedora`,
   and `observability` are all plain sentence-boundary splits.
2. **Reorder.** If a bold block (version pins, warnings) sits above the
   prose, move the prose above it without editing either block's content.
   `i18n-localization` (then named `localize`) was this case. A variant applies when no split lands inside the
   110-350 window: an existing skill moved a later sentence to open the
   paragraph instead, again with no words added or removed.
3. **Write new copy - last resort.** Only when the paragraph is genuinely
   too short or ends in a colon with nothing reusable above it. The new
   sentence must state something the paragraph below it does not, must name
   its subject rather than opening with an unbound pronoun like "it", and
   must avoid the `X rather than Y` / `instead of` contrast construction -
   a documented AI tell that `skills/anti-ai-prose/SKILL.md` audits for.
   Allow at most one contrast construction across the whole collection's
   leads; prefer none.

Rewriting existing prose outright is not one of these moves. If none of the
three apply, treat that as a judgment call worth flagging to a reviewer, not
something to default into.

## Not the same thing as the frontmatter `description`

The YAML `description` field supplies agent routing hints, governed by the
task-first description rule in `scripts/lint-skills.sh`. Its window differs from
the first paragraph's: a single paragraph of 80-170 characters that leads with
the task and domain, then the requests or symptoms a user would actually type.
Terse term lists are fine. Hosts may shorten or omit descriptions, so open with
distinctive words and give a new skill a name that works alone. Name the
nearest neighbor in a short exclusion when the two are easy to confuse.
`scripts/validate-spec.sh` warns outside 80-170 and fails only above the
1024-character spec limit.

```yaml
description: >
  Dockerfiles, Compose, Podman, BuildKit: build failures, networking, volumes, image size, multi-arch, signing, SBOMs, hardening. Not Kubernetes.
```

Keep trigger descriptions and human-facing summaries consistent, but edit each
according to its own purpose. A failing first-paragraph check does not itself
require a frontmatter change.

## Names and discovery

Use searchable domain names and natural task phrases. Put the distinguishing action and
subject first; include common synonyms only when the skill actually covers them. Keep
metadata plain, without decorative prefixes or keyword stuffing. Descriptions improve
selection evidence, but cannot guarantee a harness match or skills.sh search ranking.

Choose the narrowest installed skill that covers the request. Use repo-audit only for a
broad audit, plan-review for decisions, and the host's normal browsing or scheduling
capabilities for those tasks. When routing stays ambiguous, compare boundaries or ask
for the missing scope. Use skill-creator to repair recurring description conflicts.

## Body size and repeated version floors

`scripts/lint-skills.sh` prints two advisory warnings about a `SKILL.md` body. One fires when
the body is over about 5000 tokens: move catalogs (long tables, version lists, option lists)
into `references/` and leave a one-line pointer. The other fires when the same version floor
appears on more than one line of one `SKILL.md`, outside fenced blocks. It matches
`tool v1.2+`, `tool >= 1.2`, and `tool 1.2 or later` (or `or newer`), compares them without
case or the `v`, and reports `repeats the version floor 'tool 1.2+' on N lines`. State a
floor once and keep the other copies in a reference such as `references/versions.md`, so a
bump cannot leave one copy behind.
