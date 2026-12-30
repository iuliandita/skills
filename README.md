<h1><img src="assets/wordmark.png" alt="skills" width="360"></h1>

Agent skills for infrastructure, security, software engineering, and agent workflows, for people who use coding agents and want task instructions installed one skill at a time.

Each skill provides task instructions, routing hints, and supporting references. Skills are instructions your agent follows with your permissions, and the installer writes only to the skill directories of the harnesses you choose.

Status: stable since v2.0.0. `main` is the stable channel and `develop` the nightly.

## Install

Set up with an agent: paste this into your coding agent.

> Set up https://github.com/iuliandita/skills for the coding agents I use, following its INSTALL.md.

`npx skills add iuliandita/skills` installs the default branch, which is the nightly `develop`. Add `#main` to install the stable channel:

```bash
# Browse the collection
npx skills add iuliandita/skills#main --list

# Install selected skills
npx skills add iuliandita/skills#main --skill kubernetes --skill docker
```

The bundled installer also supports copying skills or sharing one canonical copy across tools with symlinks:

```bash
git clone -b main https://github.com/iuliandita/skills.git
cd skills
./install.sh --tool codex kubernetes docker
```

The installer needs bash 4.4 or newer, plus `flock` for `--save`, `--update`, and `--migrate --apply`. On macOS, `brew install bash flock coreutils` (or `sudo port install bash flock coreutils`) covers it; GNU coreutils is needed only for `timeout` (or `gtimeout`) on `--update` ([details](INSTALL.md#bundled-installer)).

See [installation and updates](INSTALL.md) for target paths, symlink mode, backups, and private overlays.
`./install.sh --detect` suggests which harnesses to target, and `--save` records a selection that a bare `./install.sh` repeats ([details](INSTALL.md#detect-and-save-a-setup)). `./install.sh --update` keeps a saved setup current from cron or a systemd timer ([details](INSTALL.md#scheduled-updates)).

## Collection

40 active skills, grouped by the work they cover:

| Area | Skills |
|------|--------|
| Infrastructure and operations | [ansible](skills/ansible/SKILL.md), [ci-cd](skills/ci-cd/SKILL.md), [kubernetes-health](skills/kubernetes-health/SKILL.md), [databases](skills/databases/SKILL.md), [debug-triage](skills/debug-triage/SKILL.md), [docker](skills/docker/SKILL.md), [opnsense-pfsense](skills/opnsense-pfsense/SKILL.md), [kubernetes](skills/kubernetes/SKILL.md), [networking](skills/networking/SKILL.md), [observability](skills/observability/SKILL.md), [synology-dsm](skills/synology-dsm/SKILL.md), [terraform](skills/terraform/SKILL.md), [virtualization](skills/virtualization/SKILL.md) |
| Linux systems | [arch-linux](skills/arch-linux/SKILL.md), [debian-ubuntu](skills/debian-ubuntu/SKILL.md), [nixos](skills/nixos/SKILL.md), [rhel-fedora](skills/rhel-fedora/SKILL.md) |
| Software development | [llm-app-development](skills/llm-app-development/SKILL.md), [backend-api](skills/backend-api/SKILL.md), [shell-scripting](skills/shell-scripting/SKILL.md), [ui-build](skills/ui-build/SKILL.md), [i18n-localization](skills/i18n-localization/SKILL.md), [mcp](skills/mcp/SKILL.md), [testing](skills/testing/SKILL.md) |
| Review and security | [anti-ai-prose](skills/anti-ai-prose/SKILL.md), [code-simplification](skills/code-simplification/SKILL.md), [code-review](skills/code-review/SKILL.md), [repo-audit](skills/repo-audit/SKILL.md), [privilege-escalation](skills/privilege-escalation/SKILL.md), [security-audit](skills/security-audit/SKILL.md), [vulnerability-research](skills/vulnerability-research/SKILL.md) |
| Development workflows | [plan-review](skills/plan-review/SKILL.md), [dev-cycle](skills/dev-cycle/SKILL.md), [git](skills/git/SKILL.md), [session-handoff](skills/session-handoff/SKILL.md), [prompt-generator](skills/prompt-generator/SKILL.md), [roadmap](skills/roadmap/SKILL.md), [update-docs](skills/update-docs/SKILL.md) |
| Skill maintenance | [skill-creator](skills/skill-creator/SKILL.md), [skill-refiner](skills/skill-refiner/SKILL.md) |

The v2 and v4 old-name notices have been retired, except a pointer at `anti-slop`. If you still have an old name installed,
see [the old-name mapping and migration steps](MIGRATION.md).

### Install a focused selection

Choose skills for your actual work; there is no need to install the whole collection.

```bash
# Application development
npx skills add iuliandita/skills#main --skill backend-api --skill ui-build --skill testing

# Infrastructure
npx skills add iuliandita/skills#main --skill terraform --skill kubernetes --skill observability

# Skill maintenance
npx skills add iuliandita/skills#main --skill skill-creator --skill skill-refiner
```

## Usage

### Using a skill

Ask your agent to use a skill by name, or describe a task that matches its trigger description. For example: "Use code-review to review this diff" or "Use kubernetes-health to check the current cluster."

Each `SKILL.md` defines when to use the skill, when to route elsewhere, and how to perform the work. Supporting references ship inside the same directory. Skills are instructions; they do not install the tools, credentials, or services a task requires.

Order-dependent workflows carry a progress checklist that sends the agent back to a named step when a check fails. In operational skills, consequential steps (deletions, upgrades, bootloader, firewall, or production changes) show the exact command and wait for confirmation. Optional tools are detected before use; a missing one is reported as a check that did not run, not as a pass.

Audit and review skills share a report format. Small reviews use compact chat output; larger audits include findings and evidence in a saved report. Reports default to `docs/local/`, with the user's requested output format and location taking precedence. Keep that directory ignored when reports contain private project details.

## How it works

```mermaid
flowchart LR
    skill["skills/*/SKILL.md<br>plus its references"] --> npx["npx skills add"]
    skill --> installer["install.sh --tool"]
    npx --> dirs["skill directory of each<br>harness you choose"]
    installer -->|"copy"| dirs
    installer -->|"symlink to one<br>canonical copy"| dirs
    dirs --> agent["your agent follows the skill<br>when you name it or the task matches"]
```

## Compatibility

Skills follow the [Agent Skills specification](https://agentskills.io/specification). The bundled installer provides paths for 26 targets, including Claude Code, Codex, Cursor, Copilot, OpenCode, Command Code, and Oh My Pi. See the [target table](INSTALL.md#supported-targets).

Path support does not establish equivalent runtime behavior. Activation, reference loading, tool access, and delegation depend on the consuming agent and model. Smoke-test important workflows after installing skills or changing models.

## Quality and maintenance

Repository checks cover frontmatter, routing conventions, reference links, size limits, generated-file consistency, and installer behavior. Run the collection's structural checks locally:

```bash
./scripts/lint-skills.sh
./scripts/validate-spec.sh
```

[skill-refiner](skills/skill-refiner/SKILL.md) adds iterative scoring, synthetic behavioral tasks, and peer review. Changes are kept only after the required checks and review pass and the composite score improves. Review weight depends on verified model identity; a fresh session alone does not establish cross-model review.

The [run history](.refiner-runs.json) and [score ledger](.refiner-ledger.md) record past evaluations. Scores describe those runs, not a guarantee of correctness or performance on another model or task. Tool-version checks also need source verification; see [version pin receipts](docs/version-pins.md).

## Contributing

Branch from `develop` and open a pull request; CI must be green before squash merge. See [skill authoring](docs/skill-authoring.md) for opening summaries and [INSTALL.md](INSTALL.md#releases) for the release workflow. Report vulnerabilities using [SECURITY.md](SECURITY.md).

Every skill must work when installed alone: runtime file references stay inside its own directory. Shared output and agent-hygiene instructions originate in `skills/_shared/`; edit those sources and regenerate the shipped copies:

```bash
./scripts/gen-contract-refs.sh
./scripts/check-contract-sync.sh
```

`SKILL.md` files stay at 500 lines or fewer (lint warns above 450), and every reference is linked directly from `SKILL.md`. After editing a reference over 100 lines, run `python3 scripts/gen-ref-toc.py` to refresh its generated contents list; the linter fails on a missing or stale one.

New skills must also be registered in the repository-audit coverage check or its [exclusions table](skills/repo-audit/references/exclusions.md). Run the repository's `scripts/check-*.sh` gates before pushing. `scripts/check-ere-pipe.py` is not a separate gate: `lint-skills.sh` runs it once over the collection to find `\|` inside an extended regular expression in a fenced command example, and `python3 scripts/check-ere-pipe.py <file>...` prints the same `file:line` findings on its own.

The gates and the installer list skills differently on purpose. Gates take the public set from `list_public_skills` in `scripts/skill-lib.sh`: a folder with a `SKILL.md` that is not gitignored, not a `_` or dot directory, and not a deprecated notice; `--include-deprecated`, `--include-gitignored`, and `--include-missing` each drop one of those filters for a gate that needs it. `install.sh` keeps its own rule: it also lists deprecated notices, admits a gitignored skill only with `--include-internal` and `metadata.internal: true`, and lists everything in a copy that is not a git clone.

`scripts/check-docs-impact.sh` compares the PR range against its base. Removing or renaming a skill needs a `migrations.json` entry and a `MIGRATION.md` change, and removing an installer target needs an `INSTALL.md` note. Other installer or gate-script changes need a doc change or a `Docs-Impact: none - <specific reason>` commit trailer. The trailer counts only on a commit that itself changes `install.sh` or one of the added or removed gate scripts; on a squash merge, put it in the squash commit message.

`scripts/check-release-changelog.sh` runs on pull requests into `main`, which are releases: the first numbered `CHANGELOG.md` section must be newer than the newest version tag merged into `main`, not tagged yet, and have notes. On any other base it skips.

## How the stack fits together

Each repo installs on its own. idstack calls skills by name and sits on pstack.

```mermaid
flowchart LR
    agents["agents<br>global rules, subagent roles"]
    skills["skills<br>task skills"]
    mods["mods<br>hooks and panels"]
    idstack["idstack<br>infra playbooks"]
    pstack["pstack"]
    harness["your coding agent<br>Claude Code, Codex, OpenCode, ..."]
    agents --> harness
    skills --> harness
    mods --> harness
    idstack --> harness
    idstack -->|"layered on"| pstack
    idstack -.->|"calls by name"| skills
    classDef self fill:#123A6B,stroke:#123A6B,color:#fff
    class skills self
```

## License

[MIT](LICENSE)

## Part of the stack

- [agents](https://github.com/iuliandita/agents): global prompts and subagent roles for every harness you use.
- skills: task skills, installed one at a time. idstack calls them by name.
- [mods](https://github.com/iuliandita/mods): hooks for Claude Code, Codex, and OpenCode, installed one at a time.
- [idstack](https://github.com/iuliandita/idstack): infra, DevOps, and SRE playbooks layered on pstack.

Installing one does not install the others.

## Project and support

Made by [iuliandita](https://iuliandita.com). [Other projects](https://iuliandita.com/projects/).

See [installation and recovery](INSTALL.md), [contributing](CONTRIBUTING.md),
[documentation](docs/README.md), and [private security reporting](SECURITY.md).
