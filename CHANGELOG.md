# Changelog

All notable changes to this project are documented in this file.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [4.2.3] - 2026-12-30

### Bug Fixes

* **synology-dsm:** the btrfs recovery steps use `nologreplay`, so a read-only mount no longer writes to the only copy. The overlay and fingerprint steps are now scripts that check the scratch disk, the origin's mounts and the mapping, and stop on any failure. The flag example only reads, and wrong safety claims are gone ([#562](https://github.com/iuliandita/skills/issues/562), [#565](https://github.com/iuliandita/skills/issues/565), [#566](https://github.com/iuliandita/skills/pull/566)).

## [4.2.2] - 2026-12-30

### Bug Fixes

* **anti-slop:** the old skill page works again. It points to `code-simplification` for code and `anti-ai-prose` for text, and default installs skip it ([#560](https://github.com/iuliandita/skills/issues/560)).
* **install:** the command that `install.sh --update` suggests when the remote URL changed shows that checkout's URL from any directory, also with `GIT_CONFIG` set.

### Dependencies

* semgrep, katex and the docker example images updated ([#558](https://github.com/iuliandita/skills/pull/558)).

## [4.2.1] - 2026-12-29

### Bug Fixes

* **install:** `install.sh --update` no longer prints the address of a remote, which can hold a token, in its own messages, git's errors, git traces or shell tracing. It shows a remote only by its configured name, if that has just letters, digits, `.`, `_` and `-`; anything else appears as `<address>`. An upstream that is not a full ref name and the names of changed files are not printed either. The update names known causes of a failure and says how to see git's own message; after a failed fast-forward that message is in `skills-update.log` in the checkout's git directory, if it could be saved ([#544](https://github.com/iuliandita/skills/issues/544), [#550](https://github.com/iuliandita/skills/pull/550), [#551](https://github.com/iuliandita/skills/pull/551), [#556](https://github.com/iuliandita/skills/pull/556)).

## [4.2.0] - 2026-12-23

The skills are lighter: the 40 `SKILL.md` files went from 746 KB to 661 KB. Skill names, report paths and reference
paths are unchanged, so nothing needs to be migrated.

### Features

* **llm-app-development:** Claude Opus 5.6, Sonnet 5.6 and Fable 5.2, and GPT-6.3 Astra and GPT-6.1 Terra, with prices, limits and migration notes checked against the vendors' docs. Examples that Sonnet 5.6 rejects or cuts short are fixed, extraction examples accept missing values, and the OpenAI fine-tuning steps are replaced by the shutdown notice ([#527](https://github.com/iuliandita/skills/issues/527), [#532](https://github.com/iuliandita/skills/issues/532)).

### Bug Fixes

* **security-audit:** raw scan reports stay in a private directory that is removed when the scans end, also after a failed or interrupted scan, and scanner findings are shown and saved without the secret's value. TruffleHog no longer sends the credentials it finds to their providers; hits are reported as unverified candidates ([#536](https://github.com/iuliandita/skills/issues/536), [#547](https://github.com/iuliandita/skills/issues/547)).
* **dev-cycle:** test logs and patches go to private directories instead of fixed paths in `/tmp`, and the test example keeps the runner's exit status ([#545](https://github.com/iuliandita/skills/issues/545)).
* **synology-dsm:** the btrfs repair guide no longer pipes `yes` into the repair; it asks you to check the target first ([#521](https://github.com/iuliandita/skills/issues/521)).
* **skills:** corrected release rollback, firewall reload, registry check, guest agent and restricted startup examples, and the MongoDB 8.0 upgrade floor ([#521](https://github.com/iuliandita/skills/issues/521)).
* **git, kubernetes, ui-build:** the PR flow picks the forge from the selected remote and only fast-forwards a clean checkout, container and Service port name limits are told apart, and forms no longer repeat headings as subtitles ([#522](https://github.com/iuliandita/skills/issues/522)).
* **repo-audit, kubernetes-health, debug-triage:** descriptions open with what sets the skill apart. [INSTALL.md](https://github.com/iuliandita/skills/blob/main/INSTALL.md) shows how to install a subset and how to make Codex list skill descriptions ([#520](https://github.com/iuliandita/skills/issues/520)).

### Refactoring

* **skills:** repeated routing and report text is gone from the default skills; report modes and paths are unchanged ([#535](https://github.com/iuliandita/skills/issues/535)).
* **code-review, git, update-docs, testing, skill-creator, ci-cd, security-audit, dev-cycle, docker, kubernetes:** 8 to 32% smaller `SKILL.md` files with the same checks and safeguards ([#519](https://github.com/iuliandita/skills/issues/519), [#533](https://github.com/iuliandita/skills/issues/533), [#534](https://github.com/iuliandita/skills/issues/534), [#537](https://github.com/iuliandita/skills/issues/537)).
* **privilege-escalation, vulnerability-research:** about 10% smaller, with the same safeguards ([#528](https://github.com/iuliandita/skills/issues/528)).
* **skill-creator:** a Related Skills section is optional, and new skills state each rule once ([#518](https://github.com/iuliandita/skills/issues/518)).

## [4.1.1] - 2026-11-18

### Bug Fixes

* **llm-app-development:** GPT-6.2 Astra and Sol are the current OpenAI apex and flagship models, with pricing, limits and migration notes checked against the 6.2 guide; GPT-6 Astra and GPT-6.1 Sol move to previous gen, and the examples use `gpt-6.2-sol` ([#509](https://github.com/iuliandita/skills/issues/509)).

### Dependencies

* **docker:** the Python image tag in the skill example is 3.15 and the Rust tag is 1.99 ([#505](https://github.com/iuliandita/skills/pull/505), [#506](https://github.com/iuliandita/skills/pull/506)).

## [4.1.0] - 2026-11-15

Most of this release comes from an independent review of the whole collection: skill content, the
installer, the gate scripts and the workflows.

### Features

* **install:** `--save --verify-signature` stores an opt-in signature check. With it, `--update` runs `git verify-commit` on the fetched branch head against your own keyring before it fast-forwards. A refusal exits 9 with `HEAD` unchanged and the fetched installer not run; a missing verifier exits 10. Every `--update` prints whether the check is on, and `--json` reports `verify_signature`. A later `--save` without the flag turns it off and says so. See "Update Trust Model" in [SECURITY.md](https://github.com/iuliandita/skills/blob/main/SECURITY.md) ([#463](https://github.com/iuliandita/skills/issues/463)).
* **install:** macOS is a supported platform. The installer needs bash 4.4 or newer and says so at startup instead of failing later on old bash; pruning and copying no longer rely on GNU-only options; CI runs the installer tests on macOS ([#458](https://github.com/iuliandita/skills/issues/458)).

### Bug Fixes

* **install:** `--migrate --apply` continues past a partial apply that the helper reported and exits 1 at the end, instead of stopping at the first one. Migration backups go under `<SKILLS_BACKUP_DIR>/<name>-<hash>/`, and the helper scripts run with `python3 -I` ([#457](https://github.com/iuliandita/skills/issues/457)).
* **install:** lock and link state is reported as it is. The lock records only what this run wrote, a skipped copy directory is not counted as linked, `--check` on a broken lock prints one error and exits 1, a relative `XDG_STATE_HOME` is ignored as it is at install time, and retirement backups go under `.retired/<skill>/` ([#343](https://github.com/iuliandita/skills/issues/343), [#459](https://github.com/iuliandita/skills/issues/459)).
* **install:** messages, help and JSON output match behavior. The lock-busy refusal starts with `error:`, `--update --json` leaves no temp log behind, the help documents `SKILLS_LOCK_WAIT` and `--force`, and more than one of `--list`, `--check`, `--migrate`, `--doctor` in one call is refused with exit 1 ([#380](https://github.com/iuliandita/skills/issues/380), [#460](https://github.com/iuliandita/skills/issues/460)).
* **install:** an OpenCode per-skill `"ask"` permission is kept, with a notice, instead of being replaced by an allow. `--update` exits 4 unless `install.sh` sits at the root of its checkout, `--save` exits 2 when run inside a different enclosing repository, and a failed selection rewrite during an update exits 1 ([#359](https://github.com/iuliandita/skills/issues/359), [#461](https://github.com/iuliandita/skills/issues/461)).
* **skills:** one Trivy floor (0.72.0) and one pin (0.76.2) across `security-audit`, `ci-cd`, `docker`, `terraform` and `kubernetes`; the 0.69.x fallback advice is gone. Every pin in the `security-audit` and `ci-cd` receipts was re-verified against its source on 2026-11-14 ([#322](https://github.com/iuliandita/skills/issues/322)).
* **skills:** instructions agree with their own rules in `opnsense-pfsense` (a state flush no longer flushes everything), `nixos`, `arch-linux`, `repo-audit`, `code-review`, `skill-creator`, `skill-refiner`, `roadmap` and others ([#470](https://github.com/iuliandita/skills/issues/470)).
* **testing:** quarantine is a tagged, non-blocking job with an owner, never a skip; coverage is gated on regression or patch coverage instead of a fixed number; repeated rules are stated once ([#283](https://github.com/iuliandita/skills/issues/283), [#284](https://github.com/iuliandita/skills/issues/284), [#286](https://github.com/iuliandita/skills/issues/286), [#287](https://github.com/iuliandita/skills/issues/287)).
* **debian-ubuntu, rhel-fedora:** four reference stubs are now full references: packages and repositories, security updates, graphics drivers, and storage rollback ([#333](https://github.com/iuliandita/skills/issues/333)).
* **skills:** broken snippets, stale pins and repeated text fixed in `llm-app-development`, `dev-cycle`, `git`, `update-docs`, `ansible` and others ([#318](https://github.com/iuliandita/skills/issues/318), [#361](https://github.com/iuliandita/skills/issues/361), [#474](https://github.com/iuliandita/skills/issues/474)).
* **terraform:** the `terraform test` example asserts what a module computes and rejects, not that an input reaches a resource ([#285](https://github.com/iuliandita/skills/issues/285)).
* **skills:** the shared output contract checks that a default report path is git-ignored before writing to it, and reports inline when it is not ([#471](https://github.com/iuliandita/skills/issues/471)).
* **skills:** catalogs, tables and long examples moved from 18 `SKILL.md` bodies into their references, unchanged. Lint warns when one `SKILL.md` repeats a version floor ([#309](https://github.com/iuliandita/skills/issues/309)).
* **privilege-escalation, vulnerability-research:** a contradiction, a missing confirmation gate and two repeats fixed ([#472](https://github.com/iuliandita/skills/issues/472)).
* **scripts:** gates that passed when they should fail now fail: docs-impact trailers count only from a commit that touches the triggering path, a receipt dated in the future fails, failed producers and listings are errors, and `README.md` and `INSTALL.md` are scanned for stale dates ([#465](https://github.com/iuliandita/skills/issues/465)).
* **scripts:** `check-freshness-dates.sh` and `check-version-receipts.sh` exit 10 for stale input and 1 for anything broken; CI and the pre-commit hook downgrade only 10 to a warning ([#495](https://github.com/iuliandita/skills/issues/495)).
* **scripts:** one implementation for each repeated gate helper, one skill-folder loop and one base resolver. No gate verdict changes; the skill-refiner rubric hash does, because its inputs moved ([#356](https://github.com/iuliandita/skills/issues/356), [#360](https://github.com/iuliandita/skills/issues/360)).
* **ci:** the tag job fails unless the tagged commit is on `main`'s first-parent line, and a PR into `main` must carry an untagged changelog section newer than the last release. The link check is advisory in the release run only ([#314](https://github.com/iuliandita/skills/issues/314), [#464](https://github.com/iuliandita/skills/issues/464)).
* **ci:** the private-marker scan runs in CI when the optional `SKILLS_PRIVATE_PATTERNS` secret is set and warns when nothing is scanned ([#456](https://github.com/iuliandita/skills/issues/456)).
* **ci:** Renovate tracks every pinned tool, regenerates the hashed semgrep lockfile with its manifest, and tracks the zizmor version; pre-commit runs more of the CI gates ([#468](https://github.com/iuliandita/skills/issues/468)).
* **ci:** gate and build scripts that had no test have one, 67 cases in total ([#467](https://github.com/iuliandita/skills/issues/467)).
* **ci:** the link check skips one download page that refuses automated requests ([#449](https://github.com/iuliandita/skills/issues/449)).
* **docs:** the migration example, the receipts doc and the release steps match what the tools do ([#469](https://github.com/iuliandita/skills/issues/469)).

### Dependencies

* **ci:** semgrep 1.184.0, markdownlint-cli2 0.24.0, zizmor-action 0.8.1 ([#454](https://github.com/iuliandita/skills/pull/454), [#453](https://github.com/iuliandita/skills/pull/453), [#455](https://github.com/iuliandita/skills/pull/455)).
* **docker:** the Rust image tag in the skill example is 1.98 ([#452](https://github.com/iuliandita/skills/pull/452)).

## [4.0.3] - 2026-11-13

### Bug Fixes

* **skills:** retire the v4.0.0 deprecated notices for `kali-linux`, `performance-debugging`, `message-queues` and `frontend-design` after their seven-day window. The old names no longer install; use `debian-ubuntu`, `debug-triage`, `ui-build`, and `backend-api` for broker delivery semantics. Updating the collection does not remove stale local copies of old names; migrate them with the steps in [MIGRATION.md](https://github.com/iuliandita/skills/blob/main/MIGRATION.md) ([#446](https://github.com/iuliandita/skills/pull/446), [#445](https://github.com/iuliandita/skills/issues/445)).
* **ci:** the link check passes the workflow token to lychee, so github.com links go through the authenticated API instead of failing on runner throttling ([#441](https://github.com/iuliandita/skills/issues/441)).

## [4.0.2] - 2026-11-05

### Bug Fixes

* **descriptions:** shorter skill descriptions bring the listing every session loads from ~9,900 to ~5,500 characters for the 38 default skills, back under Claude Code's listing budget; routing accuracy on a 172-prompt set is unchanged. The advisory description window is now 80-170 characters ([#427](https://github.com/iuliandita/skills/issues/427)).
* **install:** a zero `SKILLS_LOCK_WAIT`, the `--update` default, takes the lock with `flock -n`, so `--update` runs with the BSD-style `flock` on macOS instead of exiting 3 as if another run held the lock ([#439](https://github.com/iuliandita/skills/issues/439)).

## [4.0.1] - 2026-11-05

### Bug Fixes

* **install:** `--force` upgrades hash-only lock records with ownership provenance and a v2 tree digest for existing links and copies, so a later deselect and `--update` can prune them ([#423](https://github.com/iuliandita/skills/issues/423)).
* **install:** `--doctor` uses the same prune verdict as `--update`. Its `reason` for an unprunable installer-owned skill now names the cause (`pending recovery`, `not a link to the canonical skill`, `copy replaced by a symlink`, the `--force` remedy, and so on) instead of always saying `local changes or no verified v2 tree digest`. It also no longer calls a skill prunable when `--update` would refuse its destination for lacking a transaction root on the same filesystem ([#419](https://github.com/iuliandita/skills/issues/419)).
* **install:** `--update` falls back to `gtimeout` when `timeout` is missing, so it runs on macOS with MacPorts or Homebrew coreutils instead of exiting 10 ([#426](https://github.com/iuliandita/skills/issues/426)).
* **skills:** `privilege-escalation` and `vulnerability-research` mark `metadata.internal` with a YAML boolean, so `npx skills add` with `--all` or the interactive list leaves them out as `install.sh` does. The spec check allows that one boolean ([#431](https://github.com/iuliandita/skills/issues/431)).

## [4.0.0] - 2026-11-05

### Breaking Changes

* Merge `kali-linux` into `debian-ubuntu` and `performance-debugging` into `debug-triage`, remove `message-queues`, and rename `frontend-design` to `ui-build`. Each old name ships a deprecated notice for this release and at least seven days after it; the notices are removed in a later release. Mapping: `kali-linux` -> `debian-ubuntu`, `performance-debugging` -> `debug-triage`, `frontend-design` -> `ui-build`, `message-queues` -> none (delivery semantics now live in `backend-api`).
* Updating the checkout does not by itself remove stale local copies of the old names. Run `install.sh --update` for a saved selection, or `install.sh --migrate` to preview and `install.sh --migrate --apply` to migrate; see [MIGRATION.md](MIGRATION.md).
* **privilege-escalation** and **vulnerability-research** are opt-in (`metadata.internal`): a default install skips them and `install.sh --include-internal` installs them ([#412](https://github.com/iuliandita/skills/issues/412)).

### Features

* **descriptions:** one rule for skill descriptions, a single 150-300 character paragraph, and rewritten trigger-rich descriptions for the collection ([#413](https://github.com/iuliandita/skills/issues/413)).
* **scripts:** `list_public_skills` in `skill-lib.sh` is the one definition of a public skill, used by `lint-skills.sh` and `check-deep-audit-coverage.sh`. Opt-in skills count as public ([#416](https://github.com/iuliandita/skills/issues/416)).
* **lint:** the "Active skills (N)" inventory in `skill-creator/references/conventions.md` must match the active skills in count and names ([#416](https://github.com/iuliandita/skills/issues/416)).
* **docs:** CONTRIBUTING.md gains an add, merge, rename and remove checklist, and the ungated "nineteen old names" counts are gone from README.md and MIGRATION.md ([#416](https://github.com/iuliandita/skills/issues/416)).
* **lint:** report active skill size and description budgets.
* **versions:** move the inline "Target versions" blocks and `references/target-versions.md` snapshots of 22 skills into `references/versions.md` receipts. Versions and dates are unchanged; pins that had no source now link the project's release or advisory page.
* **ci-cd:** add dependency update PR triage guidance.
* **code-review:** expand TypeScript boundary and configuration review guidance.

### Bug Fixes

* **lint:** `gen-ref-toc.py` puts the contents list below a leading YAML frontmatter block instead of above it, so long version receipts keep a parseable frontmatter.
* **install:** make `--update` migrate saved skill names and prune deselected, internal, deprecated, and retired copies only when installer ownership and version 2 tree digests match. Back up removals, keep local changes with warnings and JSON details, keep shared copies that a tool link still points to, keep internal skills you saved by name, and report leftovers in `--doctor` ([#409](https://github.com/iuliandita/skills/issues/409)).
* **install:** record OpenCode permission provenance and remove installer-added allows when their skills disappear. Report legacy allows in `--doctor` and remove them only through an explicit migration apply with a config backup; preserve other user allows and every deny ([#410](https://github.com/iuliandita/skills/issues/410)).

## [3.1.0] - 2026-11-03

### Removed

* **install:** the `gemini` (Gemini CLI) target and its `gemini-cli` alias are gone, with no alias to another tool. `--tool gemini` now fails with `unknown tool`, a saved config that lists `gemini` makes `--update` exit 2, and `--detect --json` no longer has a `gemini` key. Antigravity (`antigravity`, `agy`) is unchanged. Use `--tool codex` for the same `~/.agents/skills`, or `--tool portable --dest <dir>`, and rerun `install.sh --save` if a saved selection lists `gemini` ([#399](https://github.com/iuliandita/skills/pull/399)).

## [3.0.0] - 2026-10-29

### Breaking Changes

* `install.sh` and the gate scripts print errors to stderr as one line with a lower-case prefix: `error:`, `warning:`, or `note:`. Upper-case `ERROR:`, `WARN`, and unprefixed messages are gone, and findings from `check-docs-impact.sh` moved from stdout to stderr. Match on the new prefixes and read stderr instead of stdout. Exit codes are unchanged ([#371](https://github.com/iuliandita/skills/pull/371)).
* `install.sh --check` with no lock file now prints an `error:` line on stderr instead of two lines on stdout, and still exits 1. Test for the exit code or the `error:` prefix on stderr ([#371](https://github.com/iuliandita/skills/pull/371)).
* Some installer messages changed wording: `flock not found` is now a `warning:`, and `--detect` notices about a relative `PATH` entry or `HOME` start with `warning:`. Do not match on the old text ([#371](https://github.com/iuliandita/skills/pull/371)).
* `CHANGELOG.md` uses `## [X.Y.Z] - date` headings with reference compare links at the bottom. Parse it with `scripts/changelog-notes.sh X.Y.Z` instead of the old heading format ([#367](https://github.com/iuliandita/skills/pull/367)).
* `develop` is now the default and integration branch, and `main` is the stable channel. Pin installs to `main` (`git clone -b main`, `--ref main`) for stable releases; a plain clone gets the nightly `develop`. The CI jobs are now named `lint`, `test`, `secrets`, and `zizmor`, so required checks must use those names ([#365](https://github.com/iuliandita/skills/pull/365), [#369](https://github.com/iuliandita/skills/pull/369)).

### Features

* **install:** `--json` prints one object with `ok`, `errors`, `command`, and per-command keys on stdout and sends human output to stderr, for installs, `--list`, `--check`, `--detect`, `--doctor`, `--migrate`, and `--update`. `--help` gains Environment and Exit codes sections. Keys are listed in INSTALL.md ([#375](https://github.com/iuliandita/skills/pull/375)).
* **install:** `--harness` is an alias of `--tool` ([#373](https://github.com/iuliandita/skills/pull/373)).
* **lint:** flag literal pipes in ERE search patterns such as `grep -E 'a\|b'` ([#312](https://github.com/iuliandita/skills/pull/312)).
* **ci:** the shared stack canon and checker are vendored and run in lint; a weekly stack-sync workflow opens an issue on drift ([#379](https://github.com/iuliandita/skills/pull/379)).
* **ci:** add `scripts/changelog-notes.sh` with tests; the release workflow uses it to publish notes without the trailing links ([#367](https://github.com/iuliandita/skills/pull/367)).

### Bug Fixes

* **security skills:** fix commands that matched a literal pipe, the PIE check, and the SQL injection fix example; refresh stale version pins and the OPNsense/pfSense details ([#311](https://github.com/iuliandita/skills/pull/311)).
* **ci:** the diff-based gate scripts fall back to `develop` before `main` when no base ref is given ([#369](https://github.com/iuliandita/skills/pull/369)).
* **ci:** every quality job runs on every PR and push instead of only on listed paths ([#377](https://github.com/iuliandita/skills/pull/377)).

### Documentation

* **readme:** follow the shared layout with the wordmark, status line, agent setup prompt, and Part of the stack section; install commands pin `main` ([#363](https://github.com/iuliandita/skills/pull/363)).
* Describe the `develop` to `main` branch model and release flow in CONTRIBUTING.md and INSTALL.md ([#365](https://github.com/iuliandita/skills/pull/365)).

### Dependencies

* **ci:** bump semgrep to 1.179.0 ([#288](https://github.com/iuliandita/skills/pull/288)).

## [2.7.1] - 2026-10-28

### Bug Fixes

* **install:** a fifth backup taken in the same second no longer reuses a pruned counter and prunes itself ([#357](https://github.com/iuliandita/skills/pull/357), [#308](https://github.com/iuliandita/skills/issues/308)).

### Performance

* lint, contract checks and the installer start far fewer subprocesses: `lint-skills.sh` 20.5 s to 10.9 s, `install.sh --check` 1.41 s to 0.27 s, with identical output ([#357](https://github.com/iuliandita/skills/pull/357), [#308](https://github.com/iuliandita/skills/issues/308)).

## [2.7.0] - 2026-10-28

### Features

* **lint:** warn when a SKILL.md body exceeds the ~5000-token activation guidance; databases and skill-refiner move detail into references to fit (databases ~4670 tokens, skill-refiner ~5430, with the rest planned in #309) ([#321](https://github.com/iuliandita/skills/pull/321), [#309](https://github.com/iuliandita/skills/issues/309)).
* **repo-audit:** `detect.sh` matches exact dependency names per manifest format and covers Go, Rust, Ruby and PHP manifests; keywords, substrings and `.github`/vendored manifests no longer activate lanes ([#316](https://github.com/iuliandita/skills/pull/316), [#300](https://github.com/iuliandita/skills/issues/300)).

### Bug Fixes

* **ci:** shell syntax checks parse every script instead of only `install.sh` ([#316](https://github.com/iuliandita/skills/pull/316), [#300](https://github.com/iuliandita/skills/issues/300)).
* **skills:** update-docs resolves roadmap versions to existing tags with or without `v`; repo-audit exhaustive runs write dated DEEP-AUDIT files and stay read-only; skill-refiner, skill-creator and prompt-generator instructions run as written and match the output contract ([#317](https://github.com/iuliandita/skills/pull/317), [#301](https://github.com/iuliandita/skills/issues/301)).
* **ci:** docs-impact, deep-audit coverage and version-receipt checks no longer pass on wrong matches; audit coverage is derived from `detect.sh` ([#324](https://github.com/iuliandita/skills/pull/324)).

## [2.6.4] - 2026-10-28

### Bug Fixes

* **frontend-design:** raise the Next.js floors to 16.4.1 and 15.5.28 for the October 14 security release ([#325](https://github.com/iuliandita/skills/pull/325), [#302](https://github.com/iuliandita/skills/issues/302)).
* **testing:** raise the Vitest floors to 5.0.5 and 4.1.12 for the October 21 advisories ([#326](https://github.com/iuliandita/skills/pull/326), [#302](https://github.com/iuliandita/skills/issues/302)).
* **testing:** axe examples include the WCAG 2.1 level A rules, and tool pins are current ([#347](https://github.com/iuliandita/skills/pull/347), [#307](https://github.com/iuliandita/skills/issues/307)).
* **mcp:** raise the TypeScript SDK floors for the October 20 advisories ([#327](https://github.com/iuliandita/skills/pull/327), [#302](https://github.com/iuliandita/skills/issues/302)).
* **mcp:** align the skill with the 2026-07-28 spec and Python SDK 2.x ([#345](https://github.com/iuliandita/skills/pull/345), [#305](https://github.com/iuliandita/skills/issues/305)).
* **backend-api:** raise the Multer floor to 2.5.0 ([#328](https://github.com/iuliandita/skills/pull/328), [#302](https://github.com/iuliandita/skills/issues/302)).
* **llm-app-development:** raise the vLLM floor to 0.32.0 ([#329](https://github.com/iuliandita/skills/pull/329), [#302](https://github.com/iuliandita/skills/issues/302)), and update the Anthropic SDK pins, the NDJSON stream label and the retry example ([#335](https://github.com/iuliandita/skills/pull/335), [#307](https://github.com/iuliandita/skills/issues/307)).
* **synology-dsm:** raise the DSM 7.2.x floors for SA-26:13 ([#330](https://github.com/iuliandita/skills/pull/330), [#302](https://github.com/iuliandita/skills/issues/302)).
* **databases:** note PostgreSQL 14 EOL and 19 RC 1, and give the full MongoBleed floors ([#331](https://github.com/iuliandita/skills/pull/331), [#302](https://github.com/iuliandita/skills/issues/302)); CloudNativePG backups use the Barman Cloud plugin instead of the removed in-tree store ([#348](https://github.com/iuliandita/skills/pull/348), [#307](https://github.com/iuliandita/skills/issues/307)).
* **skills:** copy-paste configs in docker, ansible, kubernetes, virtualization, networking, terraform and ci-cd run as written ([#332](https://github.com/iuliandita/skills/pull/332), [#303](https://github.com/iuliandita/skills/issues/303)).
* **networking, git:** destructive commands get guardrails; history rewrites record remote refs and a recovery bundle first, then push with a lease on each recorded ref ([#346](https://github.com/iuliandita/skills/pull/346), [#304](https://github.com/iuliandita/skills/issues/304)).
* **skills:** correct stale platform facts in the OS and tool skills ([#334](https://github.com/iuliandita/skills/pull/334), [#306](https://github.com/iuliandita/skills/issues/306)).
* **docker:** SBOM attestation uses current cosign commands, and runtime versions are current ([#349](https://github.com/iuliandita/skills/pull/349), [#307](https://github.com/iuliandita/skills/issues/307)).
* **i18n-localization:** vue-i18n examples use composition mode, interpolation uses the library instead of `.replace()`, and plurals follow CLDR ([#336](https://github.com/iuliandita/skills/pull/336), [#307](https://github.com/iuliandita/skills/issues/307)).
* **debug-triage:** live auth failures no longer route to security-audit, which only covers repository review ([#337](https://github.com/iuliandita/skills/pull/337), [#307](https://github.com/iuliandita/skills/issues/307)).
* **dev-cycle:** use the Jest 30 test path flag, and mode detection sets the base branch ([#338](https://github.com/iuliandita/skills/pull/338), [#307](https://github.com/iuliandita/skills/issues/307)).
* **performance-debugging:** correct the py-spy and dotnet-trace duration flags ([#339](https://github.com/iuliandita/skills/pull/339), [#307](https://github.com/iuliandita/skills/issues/307)).
* **ci-cd:** pin the current actions/checkout, Docker image tags and runner version, and note the runner auto-update caveat ([#340](https://github.com/iuliandita/skills/pull/340), [#307](https://github.com/iuliandita/skills/issues/307)).

## [2.6.3] - 2026-10-28

### Bug Fixes

* **install:** keep earlier backups when several tools or runs back up the same skill: each destination gets its own backup folder, including under `SKILLS_BACKUP_DIR`, each backup gets a unique folder, and tools sharing one directory are installed into it once per run ([#341](https://github.com/iuliandita/skills/pull/341), [#292](https://github.com/iuliandita/skills/issues/292)).
* **install:** link mode no longer links the canonical directory onto itself through a trailing slash or symlinked path, and keeps a symlink it did not create unless `--force` is given, backing it up first ([#342](https://github.com/iuliandita/skills/pull/342), [#293](https://github.com/iuliandita/skills/issues/293)).
* **install:** preserve string-form OpenCode `permission` and `permission.skill` values when syncing skills ([#344](https://github.com/iuliandita/skills/pull/344)).
* **install:** run the installer's embedded Python helpers in isolated mode ([#350](https://github.com/iuliandita/skills/pull/350)).
* **install:** `--update` counts untracked files even with `status.showUntrackedFiles=no`, exits 8 when the updated installer is missing or does not parse, ignores a relative `XDG_STATE_HOME`, and treats `SKILLS_MIGRATOR` and `SKILLS_MIGRATIONS_FILE` as overrides ([#352](https://github.com/iuliandita/skills/pull/352), [#295](https://github.com/iuliandita/skills/issues/295)).
* **test:** the install tests no longer inherit the developer's installer override variables ([#351](https://github.com/iuliandita/skills/pull/351), [#294](https://github.com/iuliandita/skills/issues/294)).
* **lint:** the frontmatter parser rejects YAML it would misread, and `deprecated`/`internal` flags use one trim-and-case-fold rule everywhere ([#319](https://github.com/iuliandita/skills/pull/319)).
* **lint:** reject out-of-spec frontmatter keys and metadata values ([#320](https://github.com/iuliandita/skills/pull/320), [#298](https://github.com/iuliandita/skills/issues/298)).
* **lint:** reference checks fail on generator crashes and substring-only link matches, and reference prose is checked for non-ASCII ([#323](https://github.com/iuliandita/skills/pull/323)).
* **ci:** run the quality gates on every gated change and before release ([#315](https://github.com/iuliandita/skills/pull/315), [#297](https://github.com/iuliandita/skills/issues/297)).
* **ci:** guard the helper scripts the gates run ([#313](https://github.com/iuliandita/skills/pull/313), [#296](https://github.com/iuliandita/skills/issues/296)).
* **docs:** add contributor, reporting and documentation entry points, and check cumulative documentation impact at release ([#291](https://github.com/iuliandita/skills/pull/291), [#289](https://github.com/iuliandita/skills/issues/289), [#290](https://github.com/iuliandita/skills/issues/290)).

## [2.6.2] - 2026-10-12

### Bug Fixes

* **testing:** keep suites proportional to the change: the testing skill now sizes tests to the change (one per behavior, parametrized variants, none for glue, config, or framework-guaranteed behavior), treats coverage gates as guidance rather than a reason to add tests, and makes TDD optional; code-simplification reports test bloat as a safe reduction without proposing new tests; dev-cycle, ci-cd, ansible, terraform, and repo-audit wording follows ([#281](https://github.com/iuliandita/skills/pull/281), [#280](https://github.com/iuliandita/skills/issues/280)).

## [2.6.1] - 2026-10-09

### Bug Fixes

* **ci:** close the Tool Pins tracking issue once every checksum-pinned binary is current again ([#276](https://github.com/iuliandita/skills/pull/276), [#275](https://github.com/iuliandita/skills/issues/275)).

### Dependencies

* **ci:** bump semgrep from 1.161.0 to 1.178.0 ([#270](https://github.com/iuliandita/skills/pull/270)).
* **ci:** bump markdownlint-cli2 from 0.22.0 to 0.23.3 ([#274](https://github.com/iuliandita/skills/pull/274)).
* **ci:** bump lychee from 0.23.0 to 0.24.2 and follow its new release archive layout ([#278](https://github.com/iuliandita/skills/pull/278), [#277](https://github.com/iuliandita/skills/issues/277)).

## [2.6.0] - 2026-10-08

### Features

* **scripts:** check catalog docs against the skill tree and installer: lint fails when README or MIGRATION.md skill counts, README skill links, README or INSTALL.md target counts, or the INSTALL.md target table drift from the skills and `install.sh`, or when an active skill names a retired skill; `check-migrations.py` requires every old name in MIGRATION.md's table ([#266](https://github.com/iuliandita/skills/pull/266), [#258](https://github.com/iuliandita/skills/issues/258)).
* **scripts:** require docs for skill removals and installer changes with `check-docs-impact.sh`, an offline PR-range check wired into CI, a pre-push hook, and the release steps; other installer or gate-script changes need a docs change or a `Docs-Impact: none - <reason>` commit trailer ([#267](https://github.com/iuliandita/skills/pull/267), [#258](https://github.com/iuliandita/skills/issues/258)).

### Bug Fixes

* **skills:** retire the 19 v2 old-name migration notices after the transition window. Updating the collection does not remove stale local copies of old names; migrate them with the steps in [MIGRATION.md](https://github.com/iuliandita/skills/blob/main/MIGRATION.md) ([#265](https://github.com/iuliandita/skills/pull/265), [#203](https://github.com/iuliandita/skills/issues/203)).
* **vulnerability-research:** bump the Semgrep pin to 1.180.0 ([#264](https://github.com/iuliandita/skills/pull/264), [#241](https://github.com/iuliandita/skills/issues/241)).

## [2.5.2] - 2026-10-08

### Bug Fixes

* **llm-app-development:** add Haiku 5.5 (`claude-haiku-5-5`) as the current fast Anthropic tier with its pricing, limits, effort levels, and breaking changes from Haiku 4.5; mark Haiku 4.5 superseded and retiring; move the low-cost classifier example to Haiku 5.5; add Haiku 5.5 prompting caveats to prompt-generator and a migration test case to skill-refiner ([#260](https://github.com/iuliandita/skills/pull/260), [#259](https://github.com/iuliandita/skills/issues/259)).
* **scripts:** skip gitignored local skills in the contract-sync check and generator, so private skills no longer fail the commit hooks or receive generated files ([#262](https://github.com/iuliandita/skills/pull/262), [#261](https://github.com/iuliandita/skills/issues/261)).

## [2.5.1] - 2026-10-03

### Refactoring

* **skills:** apply the current authoring rules to the 39 active non-meta skills: progress checklists with explicit loop-back for order-dependent workflows, one default instead of tool menus, detect-before-run checks for optional tools, Rules sections limited to real constraints, and verbatim moves into references so every SKILL.md stays under 450 lines ([#255](https://github.com/iuliandita/skills/pull/255), [#254](https://github.com/iuliandita/skills/issues/254)).

### Bug Fixes

* **skills:** fix issues found by independent review: restore dev-cycle release-authorization and first-release rules, the repo-audit tracked-artifact stop, and the databases bulk-write atomicity rule; correct the rhel rescue-chroot dracut target, the debian third-party source step, the pg_restore rehearsal claim, and the Proxmox PCI mapping command (missing required `id`); fix synology-dsm stating DSM 7.4 had no fix release ([#255](https://github.com/iuliandita/skills/pull/255)).
* **skills:** align reference facts with verified sources: Kali deb822 sources since 2026.2, dnf5 system-upgrade with the DNF4 path kept, Harden-Runner v2.21.1, Nix 2.35.2, docker runc 1.4.0 and BuildKit 0.33.1 floors, and the CachyOS mirror tool; bind the llama-server example to loopback ([#255](https://github.com/iuliandita/skills/pull/255)).

## [2.5.0] - 2026-10-03

### Features

* **skills:** adopt the updated skill-authoring best practices: SKILL.md bodies capped at 500 lines, references linked one level deep, generated contents lists on references over 100 lines (`scripts/gen-ref-toc.py`), with lint enforcement and updated meta skills ([#249](https://github.com/iuliandita/skills/pull/249), [#248](https://github.com/iuliandita/skills/issues/248)).

### Bug Fixes

* **skills:** refresh version markers to October 2026 after re-verifying pins, support windows, model IDs, and advisory floors; correct drifted facts (mkinitcpio 42.2, bpg/proxmox 0.115.0, Python `mcp` 2.3.0, Claude Agent SDK 0.3.288, Transformers PyTorch 2.5+ floor, Docker Desktop 4.62.0 floor for CVE-2026-28400, BuildKit 0.33.1 action floor, go-archive and ProxySQL advisory ranges, Caddy advisory fix version) and mark unconfirmable claims as unverified ([#249](https://github.com/iuliandita/skills/pull/249)).

## [2.4.0] - 2026-09-30

### Features

* **llm:** update active examples to Sonnet 5.5 and GPT-6.1 Sol; add conversation-state, native Responses delegation, cache accounting, model comparison, and actual fallback identity guidance ([#246](https://github.com/iuliandita/skills/pull/246), [#245](https://github.com/iuliandita/skills/issues/245)).

### Bug Fixes

* **llm:** send supported raw Anthropic schemas and validate domain constraints in application code; handle refusals, incomplete responses, invalid labels, and missing or unexpected tool calls; add executable checks for the Markdown examples ([#246](https://github.com/iuliandita/skills/pull/246), [#244](https://github.com/iuliandita/skills/issues/244)).

## [2.3.0] - 2026-09-25

### Features

* **skills:** add a per-runtime profiler reference to performance-debugging, a Target versions block to message-queues, and read-only Gateway API checks to kubernetes-health; add reciprocal routing between backend-api, performance-debugging, message-queues, llm-app-development, testing, terraform, and virtualization ([#240](https://github.com/iuliandita/skills/pull/240), [#236](https://github.com/iuliandita/skills/issues/236)).

### Bug Fixes

* **skills:** raise security floors below published fixes (Next.js 16.3.6, GitLab 19.4.1 / 19.3.3 / 19.2.7, Unbound 1.26.1, strongSwan 6.1.0, DSM 7.3.2-86009-4, MongoDB 8.0.32, Grafana 13.2.2, Loki 3.7.8, MCP SDKs), correct advisory ranges and severities, and refresh stale version pins across the collection ([#237](https://github.com/iuliandita/skills/pull/237), [#233](https://github.com/iuliandita/skills/issues/233)).
* **skills:** resolve contradictory instructions in nixos, debug-triage, terraform, kubernetes, ci-cd (Gitea Runner rename), and dev-cycle ([#238](https://github.com/iuliandita/skills/pull/238), [#234](https://github.com/iuliandita/skills/issues/234)).
* **skills:** skill-refiner resolves helper scripts from `SKILL_REFINER_GATE_DIR` and records them unavailable when absent; fix severity markers, MCP detection for split SDK packages and Python `mcp`, and ownership conflicts in skill-creator, roadmap, update-docs, repo-audit, anti-ai-prose, and plan-review ([#239](https://github.com/iuliandita/skills/pull/239), [#235](https://github.com/iuliandita/skills/issues/235)).

## [2.2.1] - 2026-09-24

### Bug Fixes

* **install:** report up-to-date skills as `[=] <skill> current` instead of asking for `--force`; copies that differ or cannot be verified are reported as such and never published to the lock file ([#230](https://github.com/iuliandita/skills/pull/230), [#229](https://github.com/iuliandita/skills/issues/229)).
* **migrate:** atomically publish each replacement skill and lock-file update, back up and retire legacy entries, and resume interrupted migration runs. `install.sh --migrate --apply` now requires `flock` and holds the installer lock through recovery ([#231](https://github.com/iuliandita/skills/pull/231), [#224](https://github.com/iuliandita/skills/issues/224)).

## [2.2.0] - 2026-09-24

### Features

* **install:** add `--detect`, which lists harness candidates from binaries on PATH and harness-owned config files without running anything, and `--save`, which stores the install selection and the checkout's source identity for later runs ([#226](https://github.com/iuliandita/skills/pull/226), [#204](https://github.com/iuliandita/skills/issues/204)).
* **install:** add a cron-safe `--update` that fast-forwards the saved source to a pinned commit, hands off to the updated installer under the same lock, and replaces only skills whose content changed; local edits are kept and reported, and every outcome has a documented exit code ([#227](https://github.com/iuliandita/skills/pull/227), [#204](https://github.com/iuliandita/skills/issues/204)).

### Bug Fixes

* **install:** stage, record, and roll back skill replacements under a shared lock when `flock` is available, recover interrupted runs, write the lock file and OpenCode config atomically, and exit non-zero whenever a step fails ([#225](https://github.com/iuliandita/skills/pull/225), [#223](https://github.com/iuliandita/skills/issues/223)).
* **install:** make `--doctor` lead with blocking findings and collapse overlaps the harness resolves itself into counts, with `--verbose` for the full list ([#222](https://github.com/iuliandita/skills/pull/222), [#221](https://github.com/iuliandita/skills/issues/221)).

## [2.1.1] - 2026-09-24

### Bug Fixes

* **install:** install codex, commandcode, and opencode once into `~/.agents/skills`, which they already read, instead of a second copy that harnesses reported as duplicates. `--migrate` previews and `--migrate --apply` removes the old links after a backup, only when the lock records them and a verified replacement exists. New read-only `--doctor` reports skill names a harness can reach through more than one directory ([#215](https://github.com/iuliandita/skills/pull/215), [#212](https://github.com/iuliandita/skills/issues/212)).
* **ci:** stop the whitespace check from shallowing full clones, which made the refiner phase-1 guard flag old commits once main moved; the guard now fails loudly when it cannot compute a merge base ([#214](https://github.com/iuliandita/skills/pull/214), [#211](https://github.com/iuliandita/skills/issues/211)).
* **scripts:** keep fixture tests from acting on the caller's repository when git exports `GIT_DIR` ([#219](https://github.com/iuliandita/skills/pull/219), [#218](https://github.com/iuliandita/skills/issues/218)).

### Performance Improvements

* **install, lint:** parse skill frontmatter once per run and skip per-line forks in lint; a docs-only pre-push went from about 6 minutes to 25 seconds, and the installer tests run on pre-push only when installer files change ([#217](https://github.com/iuliandita/skills/pull/217), [#209](https://github.com/iuliandita/skills/issues/209), [#216](https://github.com/iuliandita/skills/issues/216)).

## [2.1.0] - 2026-09-24

### Features

* **install:** add the `omp` (Oh My Pi) target, installed to `~/.agents/skills` with an installer-only `OMP_SKILLS_DIR` override, and mark `gemini` as a legacy target ([#207](https://github.com/iuliandita/skills/pull/207), [#200](https://github.com/iuliandita/skills/issues/200)).
* **scripts:** accept user-supplied private leak markers from a gitignored `private-patterns.txt` or `SKILLS_PRIVATE_PATTERNS`, and fail on scanner errors ([#210](https://github.com/iuliandita/skills/pull/210), [#202](https://github.com/iuliandita/skills/issues/202)).

### Bug Fixes

* **llm-app-development:** refresh model facts for Opus 5.5, Sonnet 5, GPT-6 Sol/Luna, and DeepSeek V4.1 Flash; fix examples for thinking-on-by-default responses, sampling-parameter rejections, and incomplete stops ([#205](https://github.com/iuliandita/skills/pull/205), [#198](https://github.com/iuliandita/skills/issues/198)).
* **skill-refiner:** refresh harness detection for Antigravity, Command Code, Oh My Pi, Hermes, and OpenCode, with updated headless forms, recorded probe results, and exact process-name matching ([#206](https://github.com/iuliandita/skills/pull/206), [#199](https://github.com/iuliandita/skills/issues/199)).
* **dev-cycle:** pass explicit conventional squash subjects and bodies per forge, and allow start through finish in one session on explicit request ([#208](https://github.com/iuliandita/skills/pull/208), [#201](https://github.com/iuliandita/skills/issues/201)).

## [2.0.1] - 2026-09-20

### Bug Fixes

* **skills:** resolve the 36 confirmed v2 audit findings: preserve target identity and diagnostic errors, verify TLS and recipient keys, protect deployment authorization and credentials, and require evidence before claiming security impact ([#196](https://github.com/iuliandita/skills/pull/196), [#195](https://github.com/iuliandita/skills/issues/195)).
* **skills:** correct platform recipes and active routing; align workload probes, package operations, backup policy, locale loading, and workflow deliverables ([#196](https://github.com/iuliandita/skills/pull/196)).
* **skill-refiner:** correct the active Kali routing test, require complete-read provenance and valid per-case grades, clarify review checkpoints, and record the v2 collection sweep ([#196](https://github.com/iuliandita/skills/pull/196)).

## [2.0.0] - 2026-09-20

### Breaking Changes

* Replace 19 old skill names with temporary migration notices. Merge review pairs into `code-simplification`, `repo-audit`, and `plan-review`; rename ten skills; retire `browse`, `routine-writer`, and `skill-router`. The notices no longer provide the former workflows. See [the complete mapping and migration instructions](MIGRATION.md).
* Keep notices for one transition release and at least seven full days after actual publication. Existing copied installations require an update or explicit migration; upstream changes do not automatically remove them.

### Features

* Publish 43 active skills with clearer names, task-focused descriptions, preserved specialist references, and shorter reporting instructions ([#191](https://github.com/iuliandita/skills/pull/191)).
* Add `message-queues` and `performance-debugging`; expand Redis/Valkey, GraphQL/gRPC, secrets lifecycle, restore drills, and accessibility coverage ([#191](https://github.com/iuliandita/skills/pull/191)).
* Add preview-first migration with backups and conservative ownership checks for bundled installs. Keep modified, protected, and ambiguous entries for manual migration ([#191](https://github.com/iuliandita/skills/pull/191)).

### Bug Fixes

* Separate deprecated notices from active skill routing and refinement scores while preserving migration tests; correct merged-mode behavioral expectations and honor repository retirement policies ([#192](https://github.com/iuliandita/skills/issues/192)).
* Harden migration hashing, moved-checkout updates, shared link preservation, backup destinations, and replacement permission synchronization ([#191](https://github.com/iuliandita/skills/pull/191)).


## [1.46.0] - 2026-09-17

### Features

* **install:** support the Command Code target (`~/.commandcode/skills`) and the `agy` alias for Antigravity, add the `command-code` and `cmdc` aliases, and fix the Antigravity skills path to `~/.gemini/config/skills` based on the `agy` CLI's documented global discovery ([#188](https://github.com/iuliandita/skills/pull/188)).

## [1.45.8] - 2026-09-17

### Bug Fixes

* **skills:** correct defects across the collection found by a skill-refiner run under the new penalty-only scoring model - Gitea/Forgejo `tea` CI-watch commands, an OpenAI fine-tuning CLI example, an akmods probe flag that mutated state, a BinDiff/Ghidra claim, a subscription connection pointer, credential hygiene in examples, reciprocal routing boundaries, and CIDR/DNS tables moved out of always-loaded context ([#186](https://github.com/iuliandita/skills/pull/186)).
* **skill-creator, skill-refiner, skill-router:** fix meta-skill defects found in review - the plateau boundary against the 2-point noise floor, the structural-gate re-score wording, a self-contradictory audit example, and the `allowed-tools` separator ([#186](https://github.com/iuliandita/skills/pull/186)).
* **dev-cycle:** tolerate suffixless remotes in the Gitea run-lister and record the 2026-09-17 skill-refiner run in the ledger ([#186](https://github.com/iuliandita/skills/pull/186)).

## [1.45.7] - 2026-09-17

### Bug Fixes

* **skills:** correct reference defects across the collection - Forgejo/Gitea CLI routing, Uvicorn shutdown default, snapshot review rule, Java virtual-thread flag, Terraform and Checkov examples, nginx advisories, Kubernetes minors, CI Trivy pins, Docker image pins, and reciprocal routing boundaries ([#170](https://github.com/iuliandita/skills/pull/170), [#171](https://github.com/iuliandita/skills/pull/171)).
* **skills:** relax overrestrictive defaults - skill-refiner meta-improvement is opt-in for a single-skill run, Rules sections hold only genuine constraints, and prompt frontmatter applies only to saved files ([#172](https://github.com/iuliandita/skills/pull/172)).
* **skill-refiner:** make the composite a penalty-only, versioned measurement and enforce the gate from outside the run ([#178](https://github.com/iuliandita/skills/pull/178), [#179](https://github.com/iuliandita/skills/pull/179)).
* **skill-refiner:** make peer review independent and attested, freeze the test oracle, and treat candidate content as data ([#180](https://github.com/iuliandita/skills/pull/180), [#181](https://github.com/iuliandita/skills/pull/181)).
* **skill-refiner:** portability, focus-mode regression sweep, run-history retention, and a zero-skill validation guard ([#182](https://github.com/iuliandita/skills/pull/182), [#184](https://github.com/iuliandita/skills/pull/184)).

## [1.45.6] - 2026-09-10

### Bug Fixes

* **skills:** correct reference inaccuracies and behavioral gaps found by a third fresh-context refinement pass - Helm nil-value and QoS guidance, Terraform cross-variable validation and Checkov policy IDs, LVM thin-pool and Proxmox disk-resize semantics, ansible Galaxy token handling, NixOS systemd-initrd impermanence, and the deep-audit wave-3 list ([#153](https://github.com/iuliandita/skills/pull/153)).
* **skill-creator, skill-refiner:** complete the deferred meta-improvement - correct LVM interpretation, scope reserved words to the platform, realistic routing-overlap and audience-led compliance, qualitative effort tiers, a hardened harness probe, and reconciled requested-round and simplicity rules ([#153](https://github.com/iuliandita/skills/pull/153)).

## [1.45.5] - 2026-09-10

### Bug Fixes

* **skills:** shorten descriptions, scope verification to the change, refresh September references, and correct shell, API, backup, infrastructure, prose, and audit guidance ([#151](https://github.com/iuliandita/skills/pull/151)).
* **skill-refiner:** record two collection refinement rounds and retain remaining deductions; iteration 3 and meta-skill changes are deferred in [#150](https://github.com/iuliandita/skills/issues/150).

## [1.45.4] - 2026-09-09

### Bug Fixes

* **frontend-design:** ground visual direction in the brief, preserve brand choices, keep concise opinionated critiques, and correct theme and gesture examples ([#138](https://github.com/iuliandita/skills/pull/138)).

## [1.45.3] - 2026-09-08

### Bug Fixes

* **skills:** honor authorized local edits, keep reviews read-only, and scale reporting and verification to the task ([#132](https://github.com/iuliandita/skills/issues/132)).
* **ai-ml:** document model migration constraints and provide a Responses API example.
* **skill-refiner:** verify reviewer model identity, apply review deductions before keeping changes, and expand behavioral coverage.

## [1.45.2] - 2026-09-04


### Bug Fixes

* **skills:** refresh September guidance and quality gates ([#131](https://github.com/iuliandita/skills/issues/131)) ([ccfce41](https://github.com/iuliandita/skills/commit/ccfce41274122bd06f27708bf73bdb89ecb44dd0))

## [1.45.1] - 2026-08-19


### Bug Fixes

* **skill-refiner:** consolidate split run history, harden CI ([#127](https://github.com/iuliandita/skills/issues/127)) ([aae1ce6](https://github.com/iuliandita/skills/commit/aae1ce6335d11829bc696043e9e28a6484057791))

## [1.45.0] - 2026-08-19


### Features

* **anti-ai-prose:** add inline mode and fold in unslop rules ([#126](https://github.com/iuliandita/skills/issues/126)) ([d3b3be3](https://github.com/iuliandita/skills/commit/d3b3be36fe64f594beb186495ab671f1cdf5c7f0))

## [1.44.0] - 2026-07-29


### Features

* **freshness:** verify version pins by receipt age, not month label ([#119](https://github.com/iuliandita/skills/issues/119)) ([f49c1da](https://github.com/iuliandita/skills/commit/f49c1daf29aa4eaff4d9f91902a2a855e939610b))
* **skills:** add shared agent-hygiene reference ([#120](https://github.com/iuliandita/skills/issues/120)) ([11b64f0](https://github.com/iuliandita/skills/commit/11b64f07dca140feb583331ac63721bdfdeb16fe))
* **lint:** cap generic self-check ratio ([6410b38](https://github.com/iuliandita/skills/commit/6410b386908507c1c388d32cf4f0b4a1374f3cc0))


### Bug Fixes

* **skills:** restore hand-written self-check items removed by label match ([8454716](https://github.com/iuliandita/skills/commit/845471674cfd4585278cdb39f200ba2f844efc7a))


### Documentation

* **skills:** fix first body paragraph as marketplace storefront copy ([#122](https://github.com/iuliandita/skills/issues/122)) ([3bd7d08](https://github.com/iuliandita/skills/commit/3bd7d0835a62fc71a30d8f79290290834a31730e))
* **skills:** use neutral example subnet in networking examples ([2419d79](https://github.com/iuliandita/skills/commit/2419d7974de562f0e418b860bc8276bb88676d22))


### Refactoring

* **skills:** drop injected generic self-check items ([4786b50](https://github.com/iuliandita/skills/commit/4786b50f74724e1cb31be86343f88723838e475b))
* **scripts:** drop unused output-contract back-compat wrappers ([286529b](https://github.com/iuliandita/skills/commit/286529b332e715748a1f1d5a3e2c5d553978acea))

## [1.43.0] - 2026-07-27


### Features

* **synology-dsm:** add Synology DSM administration and btrfs recovery skill ([#118](https://github.com/iuliandita/skills/issues/118)) ([8857174](https://github.com/iuliandita/skills/commit/8857174))

## [1.42.2] - 2026-07-22


### Bug Fixes

* **virtualization:** validate Packer examples ([#116](https://github.com/iuliandita/skills/issues/116)) ([6d2eabc](https://github.com/iuliandita/skills/commit/6d2eabca54c9a8581c4ba0fd1d5297dde6aaf454))

## [1.42.1] - 2026-07-22


### Bug Fixes

* **skills:** refresh July versions and advisories ([#107](https://github.com/iuliandita/skills/issues/107)) ([99f7e84](https://github.com/iuliandita/skills/commit/99f7e84))
* **skills:** resolve collection-wide safety and behavioral gaps ([#112](https://github.com/iuliandita/skills/issues/112)) ([d313b9e](https://github.com/iuliandita/skills/commit/d313b9e))

## [1.42.0] - 2026-07-13


### Features

* **deep-grill:** four-outcome model, fog test, fuzzy-term and prototype moves ([#104](https://github.com/iuliandita/skills/issues/104)) ([248322d](https://github.com/iuliandita/skills/commit/248322d))

## [1.41.0] - 2026-07-12


### Features

* **code-slimming:** superseded code, leftover files, and AI-bloat shapes ([#102](https://github.com/iuliandita/skills/issues/102)) ([c5fbd94](https://github.com/iuliandita/skills/commit/c5fbd94))

## [1.40.0] - 2026-06-25


### Features

* **anti-ai-prose:** add confident-filler, rhetorical-setup, and faux-profundity buckets ([#101](https://github.com/iuliandita/skills/issues/101)) ([cffb928](https://github.com/iuliandita/skills/commit/cffb928))
* **code-slimming:** add dead-code and comment-wall slimming axes ([#98](https://github.com/iuliandita/skills/issues/98)) ([876d7af](https://github.com/iuliandita/skills/commit/876d7af705a0645496be60acddc9da6f05f539f6))


### Bug Fixes

* **code-slimming:** reconcile review inconsistencies + refiner polish ([#100](https://github.com/iuliandita/skills/issues/100)) ([57a61ae](https://github.com/iuliandita/skills/commit/57a61aec67facbfb98b4086d1ff55fa087dacef1))

## [1.39.0] - 2026-06-14


### Features

* **debug-triage:** add live-incident layer-localization skill ([#96](https://github.com/iuliandita/skills/issues/96)) ([e08b95d](https://github.com/iuliandita/skills/commit/e08b95d102200305012eeda6583f3a012b667b9e))
* **observability:** add observability/SRE skill as deep-audit Wave 3 lens ([#93](https://github.com/iuliandita/skills/issues/93)) ([839928d](https://github.com/iuliandita/skills/commit/839928d7ea6eeebb46ca2ff4081574fbc7a6dbda))

## [1.38.1] - 2026-06-14


### Bug Fixes

* **scripts:** verify cross-skill references instead of trusting bold text ([6c6e8a1](https://github.com/iuliandita/skills/commit/6c6e8a11ce10bd94126488154af705c24a2af436))


### Refactoring

* **scripts:** share name and length checks via skill-lib ([d370ab9](https://github.com/iuliandita/skills/commit/d370ab9acd99a8617d58951ff9bb7ea2d4cf3636))

## [1.38.0] - 2026-06-14


### Features

* **skills:** add handoff session-handoff skill ([#82](https://github.com/iuliandita/skills/issues/82)) ([a295e55](https://github.com/iuliandita/skills/commit/a295e5595401046045a1e9811eaccaae27898120))


### Bug Fixes

* **skills:** make output contract self-contained per skill ([#85](https://github.com/iuliandita/skills/issues/85)) ([4a94e9c](https://github.com/iuliandita/skills/commit/4a94e9ce34db1ab66d4884987815199099d0b6cf))
* **skills:** refine handoff after review (commit path, deferred slot, secrets) ([#84](https://github.com/iuliandita/skills/issues/84)) ([4306da3](https://github.com/iuliandita/skills/commit/4306da3ca67457b6ec45073cd94a6425048ecc49))
* **skills:** sharpen full-review vs deep-audit routing separation ([#86](https://github.com/iuliandita/skills/issues/86)) ([9602e91](https://github.com/iuliandita/skills/commit/9602e91d6fa35544d4d4052d19f6ae06a0664abb))

## [1.37.0] - 2026-06-13


### Features

* **skills:** add deep-grill plan interrogator skill ([#79](https://github.com/iuliandita/skills/issues/79)) ([bd5a9f7](https://github.com/iuliandita/skills/commit/bd5a9f7e1658292164d27aaa58216b75041278d0))

## [1.36.0] - 2026-05-29


### Features

* **skills:** skill-refiner sweep 2026-05-29 (bug fixes, routing, content, lint guard) ([#77](https://github.com/iuliandita/skills/issues/77)) ([a643ede](https://github.com/iuliandita/skills/commit/a643ede7780b80887705250bd1032ab93e40d7a9))


### Bug Fixes

* **skills:** correct technical errors found in full content review ([#75](https://github.com/iuliandita/skills/issues/75)) ([61a8bce](https://github.com/iuliandita/skills/commit/61a8bcec234a9097068428ff94cb26a1b7b22b7a))
* **skills:** refresh CVE/advisory references with recent 2026 incidents ([#76](https://github.com/iuliandita/skills/issues/76)) ([09a8254](https://github.com/iuliandita/skills/commit/09a82548bac517998ddd4de435a89a50435ad546))
* **skills:** refresh stale version pins in databases, ansible, git ([#73](https://github.com/iuliandita/skills/issues/73)) ([3add86a](https://github.com/iuliandita/skills/commit/3add86a5bcbcc598e3e310e5e08c48cedb3f7313))

## [1.35.0] - 2026-05-28


### Features

* **skills:** deep-audit remediation - model/version/CVE refresh and contract fixes ([#71](https://github.com/iuliandita/skills/issues/71)) ([3d87ef9](https://github.com/iuliandita/skills/commit/3d87ef9561e37dae62810261aff375da019d530b))

## [1.34.1] - 2026-05-28


### Refactoring

* **skills:** finish severity migration and harden self-checks ([9793e1c](https://github.com/iuliandita/skills/commit/9793e1cb0b4b4d8b508b1553aecaeb38408937a1))

## [1.34.0] - 2026-05-18


### Features

* **anti-ai-prose:** add adverb crutch, AI fallback names, plan-first rule ([3486ddf](https://github.com/iuliandita/skills/commit/3486ddf3aab5c569eba58a40b4d2478124b0266b))


### Bug Fixes

* **skills:** refresh audit and supply-chain guidance ([3e92070](https://github.com/iuliandita/skills/commit/3e92070bd330ed55692f799a91a47c4576d24ea5))

## [1.33.1] - 2026-05-03


### Bug Fixes

* **update-docs:** check stale evidence claims ([27f787b](https://github.com/iuliandita/skills/commit/27f787bd88b7c34e9af5e4b2e860aae92d8f78e4))


### Refactoring

* **skills:** polish audit quality gates ([62a6324](https://github.com/iuliandita/skills/commit/62a632479f35c3652f1222d52d211dd6db3d084f))

## [1.33.0] - 2026-05-03


### Features

* **skills:** standardize output contract across all 42 skills ([16aaf12](https://github.com/iuliandita/skills/commit/16aaf12030fc0b609a06a1461c3d0e5337f3a5e0))

## [1.32.2] - 2026-05-02


### Bug Fixes

* **installer:** harden skill audit workflow ([2c9ed53](https://github.com/iuliandita/skills/commit/2c9ed538229935483f47ed9c6ec24beaddfb1f3f))

## [1.32.1] - 2026-05-02


### Refactoring

* **skills:** consolidate narrow references ([b4745e8](https://github.com/iuliandita/skills/commit/b4745e86989567ee581d69d410c7fe06fc0853b1))

## [1.32.0] - 2026-05-02


### Features

* add code slimming skill ([65da7df](https://github.com/iuliandita/skills/commit/65da7dfa1344a0184d1547f5ff77d41b5f1e944a))

## [1.31.1] - 2026-05-01


### Documentation

* **skills:** salvage workflow guidance ([a57c933](https://github.com/iuliandita/skills/commit/a57c9333f69eb7d4b73ed1294b367989ac05cc03))

## [1.31.0] - 2026-05-01


### Features

* **skills:** grow discovery and publish cluster health ([ada8247](https://github.com/iuliandita/skills/commit/ada8247bd8312d73add0437784fa704fcbc36dd0))

## [1.30.1] - 2026-04-30


### Refactoring

* refresh collection quality checks ([275a775](https://github.com/iuliandita/skills/commit/275a775b564c581a5142465399ededc033214f88))

## [1.30.0] - 2026-04-30


### Features

* refresh skills for May 2026 ([6f524bc](https://github.com/iuliandita/skills/commit/6f524bc81bf44072309f306c30a2b95f02c348e5))

## [1.29.0] - 2026-04-28


### Features

* **frontend-design:** add opinionated UI/UX persona skill ([#41](https://github.com/iuliandita/skills/issues/41)) ([d00cd77](https://github.com/iuliandita/skills/commit/d00cd77877dc4083f8a473ffc4489bec126c9eab))
* **jekyll-hyde:** add dual-lens advisor skill ([#43](https://github.com/iuliandita/skills/issues/43)) ([8192e5f](https://github.com/iuliandita/skills/commit/8192e5f306569de5835f17fe5eae8632d93c7c65))

## [1.28.1] - 2026-04-25


### Bug Fixes

* drop find -L in skill_hash + README narrative refresh ([f932f79](https://github.com/iuliandita/skills/commit/f932f7974114f4ece13bfc5e41807bbcbf3670cf))

## [1.28.0] - 2026-04-25


### Features

* **ai-ml:** llama.cpp CPU inference + collection-wide quality sweep ([#37](https://github.com/iuliandita/skills/issues/37)) ([e8a2636](https://github.com/iuliandita/skills/commit/e8a263601254082df4a0e62ca9abae1a45f73d2d))

## [1.27.0] - 2026-04-23


### Features

* **installer:** add current agent targets ([8949eda](https://github.com/iuliandita/skills/commit/8949edabf4fcfba80a7e690b223235f5fa51b9ac))


### Bug Fixes

* **installer:** include internal skills in linked installs ([ac17dbf](https://github.com/iuliandita/skills/commit/ac17dbfaeefdce270daff7dae64b060537c50e72))

## [1.26.2] - 2026-04-23


### Bug Fixes

* **skills:** tighten startup descriptions for Codex budget ([#32](https://github.com/iuliandita/skills/issues/32)) ([3766fb5](https://github.com/iuliandita/skills/commit/3766fb59922e6882fd7e0e079e200126829e2618))

## [1.26.1] - 2026-04-23


### Bug Fixes

* **routing:** wire new distro and routine skills into reference matrix ([#30](https://github.com/iuliandita/skills/issues/30)) ([6739e1f](https://github.com/iuliandita/skills/commit/6739e1f1e770c7409bbd5326548095dec3d2e19d))

## [1.26.0] - 2026-04-23


### Features

* **debian-ubuntu:** emphasize Ubuntu 26.04 upgrade deltas ([#28](https://github.com/iuliandita/skills/issues/28)) ([f54c73e](https://github.com/iuliandita/skills/commit/f54c73ea7eb07948f319d25125098b4e22763b4f))

## [1.25.0] - 2026-04-23


### Features

* **nixos-btw:** add NixOS, Nix, flakes, and nix-darwin skill ([#26](https://github.com/iuliandita/skills/issues/26)) ([e6362c4](https://github.com/iuliandita/skills/commit/e6362c4afc2a23da4843bb371ffa02c98ffe85f1))

## [1.24.0] - 2026-04-22


### Features

* **kali-linux:** add Kali distro admin skill ([#24](https://github.com/iuliandita/skills/issues/24)) ([4a819eb](https://github.com/iuliandita/skills/commit/4a819eba6b20a4d23cbff9e8cc8a99cdd53dd6c8))

## [1.23.0] - 2026-04-22


### Features

* **deep-audit:** persist findings and generate phased task list ([#21](https://github.com/iuliandita/skills/issues/21)) ([155e0c0](https://github.com/iuliandita/skills/commit/155e0c0c9e25b72d39e84324121f6128ad4fd793))
* **skills:** add debian and rpm distro admin skills ([#23](https://github.com/iuliandita/skills/issues/23)) ([087994a](https://github.com/iuliandita/skills/commit/087994a01a787809f2e2bd8f368121699885912a))


### Refactoring

* **skill-refiner:** 2026-04-16 run - avg 97.1 &gt; 98.0 across 32 skills ([#19](https://github.com/iuliandita/skills/issues/19)) ([e256d3f](https://github.com/iuliandita/skills/commit/e256d3fe01e12350fe19ceb7b9d55d01634acf02))

## [1.22.0] - 2026-04-16


### Features

* **git, ci-cd:** add forgejo-cli, Gitea/Woodpecker CI, runners, best-practices ([#17](https://github.com/iuliandita/skills/issues/17)) ([4777d3b](https://github.com/iuliandita/skills/commit/4777d3b8d793fb636c5b29d7bc09850b68079c9b))

## [1.21.0] - 2026-04-14


### Features

* **release:** automate releases with release-please ([#15](https://github.com/iuliandita/skills/issues/15)) ([4a19864](https://github.com/iuliandita/skills/commit/4a1986475f0857b46ee10e7f13fe9e0419205fd4))
* **routine-writer:** add skill for Claude Code routines ([#14](https://github.com/iuliandita/skills/issues/14)) ([0e6736f](https://github.com/iuliandita/skills/commit/0e6736facf3bf5db8a8536e64d0365f28302374f))


### Refactoring

* **anti-slop:** surface structural duplication findings ([#13](https://github.com/iuliandita/skills/issues/13)) ([2252cc9](https://github.com/iuliandita/skills/commit/2252cc928a390bc675a02a40a59f97236a4ba2ae))
* **anti-slop:** tighten AI-specific smell detection ([#11](https://github.com/iuliandita/skills/issues/11)) ([ef3bbae](https://github.com/iuliandita/skills/commit/ef3bbae8b59b8c697f2072865e9637ce5718c712))

## [1.20.0] - 2026-04-14

### Miscellaneous

- Bootstrap baseline before release-please automation.

[Unreleased]: https://github.com/iuliandita/skills/compare/v4.2.3...HEAD
[4.2.3]: https://github.com/iuliandita/skills/compare/v4.2.2...v4.2.3
[4.2.2]: https://github.com/iuliandita/skills/compare/v4.2.1...v4.2.2
[4.2.1]: https://github.com/iuliandita/skills/compare/v4.2.0...v4.2.1
[4.2.0]: https://github.com/iuliandita/skills/compare/v4.1.1...v4.2.0
[4.1.1]: https://github.com/iuliandita/skills/compare/v4.1.0...v4.1.1
[4.1.0]: https://github.com/iuliandita/skills/compare/v4.0.3...v4.1.0
[4.0.3]: https://github.com/iuliandita/skills/compare/v4.0.2...v4.0.3
[4.0.2]: https://github.com/iuliandita/skills/compare/v4.0.1...v4.0.2
[4.0.1]: https://github.com/iuliandita/skills/compare/v4.0.0...v4.0.1
[4.0.0]: https://github.com/iuliandita/skills/compare/v3.1.0...v4.0.0
[3.1.0]: https://github.com/iuliandita/skills/compare/v3.0.0...v3.1.0
[3.0.0]: https://github.com/iuliandita/skills/compare/v2.7.1...v3.0.0
[2.7.1]: https://github.com/iuliandita/skills/compare/v2.7.0...v2.7.1
[2.7.0]: https://github.com/iuliandita/skills/compare/v2.6.4...v2.7.0
[2.6.4]: https://github.com/iuliandita/skills/compare/v2.6.3...v2.6.4
[2.6.3]: https://github.com/iuliandita/skills/compare/v2.6.2...v2.6.3
[2.6.2]: https://github.com/iuliandita/skills/compare/v2.6.1...v2.6.2
[2.6.1]: https://github.com/iuliandita/skills/compare/v2.6.0...v2.6.1
[2.6.0]: https://github.com/iuliandita/skills/compare/v2.5.2...v2.6.0
[2.5.2]: https://github.com/iuliandita/skills/compare/v2.5.1...v2.5.2
[2.5.1]: https://github.com/iuliandita/skills/compare/v2.5.0...v2.5.1
[2.5.0]: https://github.com/iuliandita/skills/compare/v2.4.0...v2.5.0
[2.4.0]: https://github.com/iuliandita/skills/compare/v2.3.0...v2.4.0
[2.3.0]: https://github.com/iuliandita/skills/compare/v2.2.1...v2.3.0
[2.2.1]: https://github.com/iuliandita/skills/compare/v2.2.0...v2.2.1
[2.2.0]: https://github.com/iuliandita/skills/compare/v2.1.1...v2.2.0
[2.1.1]: https://github.com/iuliandita/skills/compare/v2.1.0...v2.1.1
[2.1.0]: https://github.com/iuliandita/skills/compare/v2.0.1...v2.1.0
[2.0.1]: https://github.com/iuliandita/skills/compare/v2.0.0...v2.0.1
[2.0.0]: https://github.com/iuliandita/skills/compare/v1.46.0...v2.0.0
[1.46.0]: https://github.com/iuliandita/skills/compare/v1.45.8...v1.46.0
[1.45.8]: https://github.com/iuliandita/skills/compare/v1.45.7...v1.45.8
[1.45.7]: https://github.com/iuliandita/skills/compare/v1.45.6...v1.45.7
[1.45.6]: https://github.com/iuliandita/skills/compare/v1.45.5...v1.45.6
[1.45.5]: https://github.com/iuliandita/skills/compare/v1.45.4...v1.45.5
[1.45.4]: https://github.com/iuliandita/skills/compare/v1.45.3...v1.45.4
[1.45.3]: https://github.com/iuliandita/skills/compare/v1.45.2...v1.45.3
[1.45.2]: https://github.com/iuliandita/skills/compare/v1.45.1...v1.45.2
[1.45.1]: https://github.com/iuliandita/skills/compare/v1.45.0...v1.45.1
[1.45.0]: https://github.com/iuliandita/skills/compare/v1.44.0...v1.45.0
[1.44.0]: https://github.com/iuliandita/skills/compare/v1.43.0...v1.44.0
[1.43.0]: https://github.com/iuliandita/skills/compare/v1.42.2...v1.43.0
[1.42.2]: https://github.com/iuliandita/skills/compare/v1.42.1...v1.42.2
[1.42.1]: https://github.com/iuliandita/skills/compare/v1.42.0...v1.42.1
[1.42.0]: https://github.com/iuliandita/skills/compare/v1.41.0...v1.42.0
[1.41.0]: https://github.com/iuliandita/skills/compare/v1.40.0...v1.41.0
[1.40.0]: https://github.com/iuliandita/skills/compare/v1.39.0...v1.40.0
[1.39.0]: https://github.com/iuliandita/skills/compare/v1.38.1...v1.39.0
[1.38.1]: https://github.com/iuliandita/skills/compare/v1.38.0...v1.38.1
[1.38.0]: https://github.com/iuliandita/skills/compare/v1.37.0...v1.38.0
[1.37.0]: https://github.com/iuliandita/skills/compare/v1.36.0...v1.37.0
[1.36.0]: https://github.com/iuliandita/skills/compare/v1.35.0...v1.36.0
[1.35.0]: https://github.com/iuliandita/skills/compare/v1.34.1...v1.35.0
[1.34.1]: https://github.com/iuliandita/skills/compare/v1.34.0...v1.34.1
[1.34.0]: https://github.com/iuliandita/skills/compare/v1.33.1...v1.34.0
[1.33.1]: https://github.com/iuliandita/skills/compare/v1.33.0...v1.33.1
[1.33.0]: https://github.com/iuliandita/skills/compare/v1.32.2...v1.33.0
[1.32.2]: https://github.com/iuliandita/skills/compare/v1.32.1...v1.32.2
[1.32.1]: https://github.com/iuliandita/skills/compare/v1.32.0...v1.32.1
[1.32.0]: https://github.com/iuliandita/skills/compare/v1.31.1...v1.32.0
[1.31.1]: https://github.com/iuliandita/skills/compare/v1.31.0...v1.31.1
[1.31.0]: https://github.com/iuliandita/skills/compare/v1.30.1...v1.31.0
[1.30.1]: https://github.com/iuliandita/skills/compare/v1.30.0...v1.30.1
[1.30.0]: https://github.com/iuliandita/skills/compare/v1.29.0...v1.30.0
[1.29.0]: https://github.com/iuliandita/skills/compare/v1.28.1...v1.29.0
[1.28.1]: https://github.com/iuliandita/skills/compare/v1.28.0...v1.28.1
[1.28.0]: https://github.com/iuliandita/skills/compare/v1.27.0...v1.28.0
[1.27.0]: https://github.com/iuliandita/skills/compare/v1.26.2...v1.27.0
[1.26.2]: https://github.com/iuliandita/skills/compare/v1.26.1...v1.26.2
[1.26.1]: https://github.com/iuliandita/skills/compare/v1.26.0...v1.26.1
[1.26.0]: https://github.com/iuliandita/skills/compare/v1.25.0...v1.26.0
[1.25.0]: https://github.com/iuliandita/skills/compare/v1.24.0...v1.25.0
[1.24.0]: https://github.com/iuliandita/skills/compare/v1.23.0...v1.24.0
[1.23.0]: https://github.com/iuliandita/skills/compare/v1.22.0...v1.23.0
[1.22.0]: https://github.com/iuliandita/skills/compare/v1.21.0...v1.22.0
[1.21.0]: https://github.com/iuliandita/skills/compare/v1.20.0...v1.21.0
[1.20.0]: https://github.com/iuliandita/skills/releases/tag/v1.20.0
