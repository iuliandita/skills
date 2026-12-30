---
name: anti-slop
description: >
  Deprecated name, kept as a pointer. For code use code-simplification, for prose use anti-ai-prose. Load only when anti-slop is asked for by name.
license: MIT
metadata:
  source: iuliandita/skills
  date_added: "2026-12-30"
  effort: low
  deprecated: "true"
  internal: "true"
---

# anti-slop has moved

Looking for a skill that removes AI slop? There are two now, and you can install either one on its own:

| You want to clean up | Use | What it does |
|---|---|---|
| Code | [code-simplification](https://github.com/iuliandita/skills/blob/main/skills/code-simplification/SKILL.md) | Finds dead code, duplication, overengineering, invented APIs and weak tests, and reports what is safe to remove |
| Text | [anti-ai-prose](https://github.com/iuliandita/skills/blob/main/skills/anti-ai-prose/SKILL.md) | Removes filler, hedging and canned phrasing from docs, READMEs, emails and PR text |

```bash
npx skills add iuliandita/skills#main --skill code-simplification
npx skills add iuliandita/skills#main --skill anti-ai-prose
```

## When to use

Only when the user asks for **anti-slop** by name.

## When NOT to use

Any other task. This page is a pointer and holds no workflow.

## Workflow

1. Say that anti-slop was split: **code-simplification** covers code and **anti-ai-prose** covers text.
2. If the matching skill is installed, offer it by name and follow its instructions when the request authorizes the work.
3. If it is missing, show the install command above. Do not install anything without being asked.

## Rules

- Never remove an installed copy of the old skill without a backup of local edits.
- [MIGRATION.md](https://github.com/iuliandita/skills/blob/main/MIGRATION.md) has the full list of old names.
