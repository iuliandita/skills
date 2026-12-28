# Install & maintain

Full install, update, and structure docs for the skills repo. For a quick start, see the [README](README.md).

## Install

### Quick install via skills.sh

`main` is the stable channel and `develop` is the nightly. `npx skills add iuliandita/skills`
installs the default branch, which is `develop`; append `#main` to install the stable channel.
The interactive list and `--all` leave out the two opt-in security skills; see
[Local private overlays](#local-private-overlays).

```bash
# Select skills interactively (prefer active names; see MIGRATION.md)
npx skills add iuliandita/skills#main

# Pick specific ones
npx skills add iuliandita/skills#main --skill kubernetes --skill docker --skill terraform

# See what's available
npx skills add iuliandita/skills#main --list
```

### Bundled installer

The installer needs bash 4.4 or newer and `python3`. On an older bash it stops before doing
anything, prints the version it found and the one it needs, and exits 1. `flock` is required
for `--save`, `--update`, and `--migrate --apply`; other runs warn and proceed without it. GNU
`timeout` (coreutils) is needed only for `--update`. Linux distributions ship all of these
(`flock` is part of util-linux).

macOS ships bash 3.2 and neither `flock` nor `timeout`. Install them with Homebrew or MacPorts:

```bash
brew install bash flock coreutils
# or
sudo port install bash flock coreutils
```

Both give the GNU versions of tools macOS already has a `g` prefix, and `--update` accepts
`timeout` or `gtimeout`, so the GNU tools do not have to replace the system ones on `PATH`
(no `gnubin` directory needed). The new bash does have to come before
`/bin/bash` on `PATH`, because the script starts through `env bash`. CI runs the installer tests
on macOS with Homebrew bash and the system `cp` and `head`.

Clone, run, clean up. A plain `git clone` checks out `develop`, so pass `-b main` for stable:

```bash
git clone -b main https://github.com/iuliandita/skills.git /tmp/skills-install

# All active skills, Claude (default)
/tmp/skills-install/install.sh

# All active skills, a specific tool
/tmp/skills-install/install.sh --tool codex

# Selected skills
/tmp/skills-install/install.sh --tool claude kubernetes docker terraform ansible

# What's available
/tmp/skills-install/install.sh --list

rm -rf /tmp/skills-install
```

`--harness` is an alias of `--tool` with the same meaning: a comma-separated list, repeatable.
Both flags work everywhere the other does.

For OpenCode, the installer also updates `~/.config/opencode/opencode.json` so every installed
skill has `permission.skill.<name>: "allow"`. This keeps installs visible when the user's config
uses a deny-by-default policy such as `"permission": { "skill": { "*": "deny" } }`. Existing
explicit `deny` and `ask` entries are left alone; skills kept at `ask` are listed in a
`[i] OpenCode permission kept as "ask": <names>` line. Each named `allow` entry overrides a wildcard `deny`
for that skill, the same as adding it by hand; remove the entry or set it to `deny` to hide
the skill again. Only skills that installed successfully are added. The file is rewritten
through a temporary file and a rename, following a symlinked config to its target; if the
update fails, the file is left unchanged and the install exits non-zero.
A string `permission` or `permission.skill` (for example, `"permission": "ask"`) is first rewritten
to its object form with `"*"` first, preserving the original policy for everything else; any other
non-object value fails the sync and leaves the file unchanged.

The destination's `.skills-lock.json` records the named allows the installer adds in
`opencode_permissions`, an object keyed by resolved config path. Switching config files
preserves each config's ownership records. Pending additions are recorded before the atomic
config replacement, so an interrupted write can be retried. On installs, updates, and migration
applies, a recorded allow is removed only when its skill is absent from every OpenCode discovery
root and every known installer root whose lock is bound to that config. An update that fails
at the OpenCode destination keeps recorded allows. If a fresh lock cannot be published,
allows are still added with a warning, without recording ownership. Existing user-created
allows and every deny are preserved. Allows from older installers have no provenance and
are never removed by an install or `--update`. `--doctor` lists those matching old names in
`migrations.json`; `--migrate` previews the list, and `--migrate --apply --tool opencode`
prints it, backs up `opencode.json` beside the config as `opencode.json.*.bak`, then removes
those legacy allows. This explicit cleanup can include user-created allows for old names;
review the preview first. Config writes still use an atomic rename.
An unverifiable lock in any known root conservatively keeps recorded allows. The installer
warns once per lock per run. `--doctor --tool opencode` reports these locks with the exact
file to delete if its checkout is retired, or the command to rerun from that checkout to
refresh the lock. Restore a missing checkout before rerunning its installer.
A malformed OpenCode config produces one warning during `--migrate` preview, skips the
permission preview, and leaves the config unchanged.

### Multi-tool with symlinks

Install once to a canonical directory, symlink everywhere. Update the canonical copy and every tool sees the change.
An existing symlink that points elsewhere is left alone unless you use `--force`, which backs it up first.

```bash
git clone -b main https://github.com/iuliandita/skills.git /tmp/skills-install

# Install for Claude, Cursor, and Codex in one shot
/tmp/skills-install/install.sh --tool claude,cursor,codex --link

# Check for updates later
/tmp/skills-install/install.sh --check --link

# Or check one linked tool directory directly
/tmp/skills-install/install.sh --check --tool codex

rm -rf /tmp/skills-install
```

Override the canonical directory with `SKILLS_CANONICAL_DIR`:

```bash
SKILLS_CANONICAL_DIR=~/my-skills ./install.sh --tool claude,roo --link
```

### Local private overlays

Skills declaring `metadata.internal: true` and gitignored locally are skipped by default.
Pass `--include-internal` to include them in a whole-collection selection, or name them
explicitly. An explicitly saved name remains selected during `--update` even when internal
and `--include-internal` was not saved.

`privilege-escalation` and `vulnerability-research` are opt-in since v4.0.0
([#412](https://github.com/iuliandita/skills/issues/412)). They need explicit saved names or
`--include-internal` in a saved whole-collection setup to stay selected during `--update`.
`npx skills add` skips them too, because they mark `internal` with the YAML boolean skills.sh
reads. That is the pack's only non-string metadata value; the Agent Skills spec asks for strings
([#431](https://github.com/iuliandita/skills/issues/431)). Add one there with `--skill <name>`.

```bash
./install.sh --tool claude,codex,opencode --link --include-internal --force
```

The public `kubernetes-health` skill can also have a local protected overlay at `skills/kubernetes-health/protected/`. That directory is gitignored and must stay untracked. Use it for private lab, homelab, work, or customer cluster aliases, kube contexts, CWD mappings, namespaces, dashboards, runbooks, and local thresholds. You can ask an agent to create or update files there, typically `registry.md`, `private-patterns.txt`, and one `<cluster-or-env>.md` profile per environment.

When present in a local checkout, normal copy installs and `--link` installs copy the overlay into the installed `kubernetes-health` skill. In symlink mode, tool-specific skill directories point at the canonical copy, so Claude, Codex, OpenCode, and other linked tools all see the same protected overlay. Public GitHub installs do not include the overlay because it is not tracked.

Before using `--force`, copy any overlay that exists only in the installed skill back into
`skills/kubernetes-health/protected/` in the source checkout. Forced installs replace the whole
skill directory; they do not preserve or merge installed-only files into the new copy.

`kubernetes-health` is public, so it no longer needs `--include-internal`; that flag is only for separate gitignored skills with `metadata.internal: true`.

`scripts/check-private-skill-leaks.sh` scans public files for private markers, additively drawn from the `protected/private-patterns.txt` overlays above, a gitignored `private-patterns.txt` at the repo root (see `private-patterns.example.txt`), and a file path in `SKILLS_PRIVATE_PATTERNS`. A failed file listing is an error. When no source is configured, or the sources hold only comments and blank lines, the script scans nothing, prints a warning, and exits 0.

CI never sees your local overlay or root file. It reads markers from the optional `SKILLS_PRIVATE_PATTERNS` repository secret (one marker per line, the same format as the files), writes them to a file outside the checkout, and points the script at it; the release workflow forwards the same secret. Without the secret, which is also the case for pull requests from forks, the step stays green and shows a "Private leak check skipped" warning annotation instead of scanning.

Before committing local changes, install the repository hooks with either `prek` or `pre-commit`:

```bash
prek install --hook-type pre-commit --hook-type pre-push
# or:
pre-commit install --hook-type pre-commit --hook-type pre-push
```

The hooks enforce that `skills/kubernetes-health/protected/` remains ignored and untracked, and they scan public files for protected private patterns when the local overlay is present. On push they also run the offline checks of the CI lint job. They are a subset of CI: most test suites, shellcheck, markdownlint-cli2, lychee, actionlint, zizmor, the secret scan and semgrep run only in CI or by hand (the full list is in `AGENTS.md`).

They also check freshness markers in public skills. Lines that claim currentness, such as `Target versions`, `Reviewed`, `Updated for`, `verified <month year>`, `recheck`, `snapshot`, or `as of <month year>`, should use the current collection label. The check is advisory: CI and the hook report stale labels (exit 10) as warnings and do not block; any other failure, such as an unreadable file or a run outside a repository checkout, exits 1 and blocks. Override the expected label during a refresh with `SKILLS_FRESHNESS_LABEL="July 2026" ./scripts/check-freshness-dates.sh`.

### Manual

```bash
cp -r skills/kubernetes ~/.claude/skills/kubernetes
cp -r skills/kubernetes ~/.agents/skills/kubernetes
cp -r skills/kubernetes ~/.cursor/skills/kubernetes
```

## Supported targets

The installer ships paths for 26 targets. All paths are overridable via `--dest` (single-tool mode) or per-tool environment variables (e.g., `CLAUDE_SKILLS_DIR`).

Support in this table means **path support**: the installer knows where to copy or symlink the skill folders for that target. Runtime behavior is owned by the consuming tool. Activation rules, trigger matching, context limits, subagent support, and reference-file loading can differ between agents, even when they all read the same skill directory.

For important workflows, smoke-test the target tool after install:

```bash
# Example: install one skill, then ask the target agent to use it on a small task
./install.sh --tool codex kubernetes
```

| Tool | Flag | Default path |
|------|------|-------------|
| Claude Code | `claude` | `~/.claude/skills` |
| OpenAI Codex | `codex` | `~/.agents/skills` |
| Cursor | `cursor` | `~/.cursor/skills` |
| Windsurf | `windsurf` | `~/.codeium/windsurf/skills` |
| OpenCode | `opencode` | `~/.agents/skills` |
| Command Code | `commandcode` | `~/.agents/skills` |
| GitHub Copilot | `copilot` | `~/.copilot/skills` |
| Roo Code | `roo` | `~/.roo/skills` |
| Goose | `goose` | `~/.config/goose/skills` |
| Amp | `amp` | `~/.config/agents/skills` |
| Continue | `continue` | `~/.continue/skills` |
| Kiro CLI | `kiro` | `~/.kiro/skills` |
| Cline | `cline` | `~/.agents/skills` |
| Warp | `warp` | `~/.agents/skills` |
| OpenClaw | `openclaw` | `~/.openclaw/skills` |
| Hermes Agent | `hermes` | `~/.hermes/skills` |
| Qwen Code | `qwen` | `~/.qwen/skills` |
| Crush | `crush` | `~/.config/crush/skills` |
| Google Antigravity | `antigravity` (alias `agy`) | `~/.gemini/config/skills` |
| Augment | `augment` | `~/.augment/skills` |
| OpenHands | `openhands` | `~/.openhands/skills` |
| Trae | `trae` | `~/.trae/skills` |
| Qoder | `qoder` | `~/.qoder/skills` |
| Kimi Code CLI | `kimi` | `~/.agents/skills` |
| Oh My Pi | `omp` | `~/.agents/skills` |
| Portable | `portable` | `~/.skills` |

`OMP_SKILLS_DIR` only controls where the installer writes for `omp`; Oh My Pi itself
natively discovers `~/.agents/skills` (and also `~/.omp/agent/skills`) without reading
that variable.

`gemini` (Gemini CLI) and its `gemini-cli` alias were removed in 3.1.0; use `--tool codex` for the same `~/.agents/skills`, or `--tool portable --dest <dir>`, and rerun `install.sh --save` if a saved selection lists `gemini`.

### One copy per harness

Codex, Command Code, OpenCode, and Oh My Pi all read `~/.agents/skills` on their own, so the
installer puts their skills there and nowhere else. Installing into a second directory the
same harness also reads made every skill show up twice (Command Code reports each one as
shadowed). Older releases installed Codex into `~/.codex/skills`, Command Code into
`~/.commandcode/skills`, and OpenCode into `~/.config/opencode/skills`. Codex versions that
still read `~/.codex/skills` can keep that path with `CODEX_SKILLS_DIR=~/.codex/skills`.

OpenCode also reads `~/.claude/skills`, so a Claude install is visible to OpenCode as well.
OpenCode keeps one skill per name across `~/.claude/skills` and `~/.agents/skills`, so that
overlap is harmless.

To clean up after an older release, install first, then preview and apply the cleanup:

```bash
./install.sh --tool commandcode --link          # installs into ~/.agents/skills, hints at old links
./install.sh --tool commandcode --migrate        # preview only; changes nothing
./install.sh --tool commandcode --migrate --apply
```

The cleanup does not install anything. In the old directory it unlinks only entries that are
symlinks recorded in that directory's `.skills-lock.json` from this checkout, point at the
canonical copy of the same skill, and already have a replacement in `~/.agents/skills` that
resolves to that same copy. Real directories, broken or foreign links, and unrecorded names
stay and are reported. Before unlinking, it saves the links and the old lock under
`<old-dir-parent>/.skills-backups/<old-dir-name>/.legacy-dir-cleanup/` (with `SKILLS_BACKUP_DIR`,
under `<SKILLS_BACKUP_DIR>/<old-dir-name>-<hash>/.legacy-dir-cleanup/`);
if the backup fails, nothing is removed. The old lock is deleted once none of its entries remain.
The cleanup is skipped with `--dest` or when the tool's `*_SKILLS_DIR` override is set.

`--doctor` reports skill names a harness can reach through more than one directory. It checks
a static table of the global directories each harness reads, not the harness's own config
toggles, and changes nothing. It exits 1 on duplicates the harness does not resolve itself.

Blocking duplicates come first, one `[!]` line per skill. When a skill's directory name and
frontmatter name match across the same paths, it gets one line; otherwise the `dir` and `name`
findings stay separate and labeled. Overlaps the harness resolves itself are counted in one
`[i]` line per set of directories; add `--verbose` to list them.

When a saved selection exists, doctor also lists installed copies outside that selection
in its saved tool roots. It separates installer-owned copies from other copies and says
whether an owned copy is prunable by `--update`. A modified or unverifiable owned copy is
reported but kept. Other copies are left alone. Doctor also lists legacy OpenCode allows
without provenance that match old names in `migrations.json`. These findings are advisory;
only unresolved duplicates make doctor exit 1. An invalid saved setup produces a warning
and skips selection reporting while duplicate discovery continues.
Unverifiable OpenCode locks are advisory findings in `unverifiable_locks`, including each
lock's path, reason, and remedy. They are reported even when the OpenCode config is absent.

```bash
./install.sh --doctor                            # all tools in the table
./install.sh --doctor --tool commandcode,opencode
./install.sh --doctor --verbose --tool opencode  # also list harness-resolved overlaps
```

Common aliases also work: `claude-code`, `openai-codex`, `github-copilot`, `kiro-cli`, `qwen-code`, `kimi-cli`, `agy` (Antigravity CLI), `command-code`, `cmdc` (Command Code), and `oh-my-pi` (Oh My Pi).

For a target or project directory outside this table, use `--tool portable --dest /path/to/skills`.
Verify that the consuming tool discovers skills at that destination.

## Keep the skill list small

Install for the systems you manage, not only the one your agent runs on. A workstation that
administers Debian servers over SSH needs `debian-ubuntu` whatever its own OS is. For example,
for Debian servers running containers and Kubernetes:

```bash
./install.sh --tool codex debian-ubuntu networking shell-scripting ansible docker kubernetes kubernetes-health debug-triage git
```

Naming skills limits what this run installs; it does not remove skills installed earlier.

Some harnesses shorten skill descriptions when the list is crowded. Codex 0.180.0 omits them
by default, even on a short list, so it sees only names and paths. To restore them, set this in
`~/.codex/config.toml` (optional, checked against 0.180.0):

```toml
[features]
omit_skill_descriptions = false
```

Descriptions take prompt space in every session: with the 38 default skills, the rendered skill
list grew from about 2.7 KB to 9.9 KB, roughly 1,800 more tokens. Codex still caps the list (2%
of the context window by default), so a long list can be shortened anyway. Compare the
`<skills_instructions>` block in these two renders before changing the config:

```bash
codex debug prompt-input
codex debug prompt-input --disable omit_skill_descriptions
```

If the second one shows descriptions, set the option and confirm in a new session. Clients that
embed Codex may not apply it.

## Detect and save a setup

`--detect` lists harnesses that look installed. It is read-only, runs nothing it finds,
and ignores the saved config, skill metadata, and migrations:

```bash
./install.sh --detect
```

Output is one line per supported tool, tab-separated, then a suggestion:

```text
candidate	claude	binary:/path/to/bin/claude;config:/path/to/claude/settings.json
nomarker	cursor
suggested: claude
```

- `candidate<TAB><tool><TAB><evidence>`: at least one marker was found. Evidence items are
  `binary:<path>` (first executable regular file of that name on `PATH`) or
  `config:<path>`, joined by `;`. Backslash, tab, newline, `;`, other control characters,
  and undecodable bytes are written as `\\`, `\t`, `\n`, `\x3b`, and `\xNN`.
- `nomarker<TAB><tool>`: the installer knows no marker it trusts for this tool. Supported
  tools whose markers are all absent print nothing.
- `suggested: a,b` or `suggested: none`: the candidates, ready for `--tool`.

A candidate is a hint, not proof: check it before installing. Only harness-owned markers
count. Skill directories and shared roots such as `~/.agents/skills` never do, and bare
`cmd` is ignored because the name is too generic. Notes about skipped `PATH` entries go to
stderr. `--detect` exits 0 and rejects every other option and skill name.

| Tool | Binary on `PATH` | Config file under `~` |
|------|------------------|-----------------------|
| claude | `claude` | `.claude/settings.json` |
| codex | `codex` | `.codex/config.toml` |
| opencode | `opencode` | `.config/opencode/opencode.json` |
| commandcode | `commandcode` | `.commandcode/settings.json` |
| antigravity | `agy` | `.gemini/antigravity-cli/settings.json` |
| hermes | `hermes` | `.hermes/config.yaml` |
| kimi | `kimi` | none |
| omp | `omp` | `.omp/agent/config.yml` |

`--save` runs a normal install and, only if it succeeds, records the selection:

```bash
./install.sh --save --tool claude,codex --link
./install.sh            # later: repeats the saved selection
```

A saved selection must name every harness you want and the link mode. For example:

```bash
./install.sh kubernetes docker --tool claude,codex,opencode,commandcode --link --save
```

Every non-bare install starts a fresh selection and defaults to Claude only when no tool
is given. Saving a subset without the tool list or `--link` replaces those saved settings.

A bare `./install.sh` with no arguments at all uses the saved config and prints its path
first. Any argument, including `--force` alone, ignores the saved config completely; there is
no merging. `--doctor` reads it to report copies outside the selection; `--check`, `--list`,
`--migrate`, and `--detect` never use it.
Without a saved config, a bare run keeps its old default (all skills for `SKILLS_TOOL`, or
Claude).

`--save` covers default paths only. It is refused with `--dest` (exit 1) and when any of
`*_SKILLS_DIR`, `SKILLS_CANONICAL_DIR`, `SKILLS_BACKUP_DIR`, `OPENCODE_CONFIG_FILE`, or
`SKILLS_TOOL`, `SKILLS_MIGRATOR`, or `SKILLS_MIGRATIONS_FILE` is set (exit 2). A bare run that finds a saved config also exits 2 while any
of those variables is set. `--save` requires `flock` and takes the installer lock before it
touches the config, holding it through the install and the save.

`--save` is also refused (exit 2, nothing installed) when `install.sh` sits inside a git
repository other than its own checkout, for example a copy vendored into another project:
the saved source would be that outer repository. A copy outside any git repository can
still save; it records the installer directory and no upstream.

`--save --verify-signature` also records that `--update` must check the signature on a
fetched commit before it moves the checkout; see
[Signature verification](#signature-verification). The option is only accepted with `--save`
(exit 1 otherwise). Like the rest of the selection it is not merged: a later `--save` without
it turns the check off and says so. Every `--save` prints the resulting state.

The config is `${XDG_CONFIG_HOME:-~/.config}/iuliandita-skills/install.conf`, directory mode
700, file mode 600. The directory is opened without following a symlink and checked
through that descriptor; the temporary file, its permissions, and the rename into place all
go through the same descriptor. If the path is swapped for another directory meanwhile, the
save exits 2 and nothing is written outside the checked directory:

```text
# Written by install.sh --save. Plain key=value; see INSTALL.md.
version=1
tools=codex,claude
link=true
include_internal=false
skills=all
source_repo=/path/to/skills
source_branch=main
source_remote=origin
source_remote_url=git@github.com:iuliandita/skills.git
source_upstream=refs/heads/main
```

`tools` holds canonical tool names; `skills` is `all` or a comma list. The `source_*` keys
identify the checkout that ran `--save`. `--verify-signature` adds an eleventh line,
`verify_signature=true`; a file without it, including every file written before the key
existed, means the check is off. A checkout without an upstream branch saves the
upstream keys empty and prints a note; a later `--update` refuses to run from such a config.
A bare run from a different checkout prints a note and installs from the checkout it runs in.

The file is parsed, never sourced. Each line is `key=value`, split at the first `=`; lines
starting with `#` and blank lines are skipped. The ten keys above are required,
`verify_signature` is optional, unknown or repeated keys are errors, `link`,
`include_internal`, and `verify_signature` must be exactly `true` or `false`, tool names
must be supported tools or aliases, and control characters are rejected anywhere. The file
must be a regular file, not a symlink, and it and its directory must be owned by you and not
group- or world-writable.

| Exit | Meaning |
|------|---------|
| 0 | Success |
| 1 | Install failed (nothing saved), an invalid option combination, or an empty `--tool` or `--dest` value |
| 2 | Saved config invalid or unsafe, an override variable is set, or `install.sh` is inside another git repository |
| 3 | Another installer run holds the lock |
| 7 | The config directory or file cannot be created or opened |
| 10 | `flock` is missing (`--save` only) |

## Scheduled updates

`--update` keeps a saved setup current without supervision. Save once from a checkout whose
branch tracks a remote, then schedule the update:

```bash
./install.sh --save --tool claude,codex --link
./install.sh --update
```

`--update` takes no other options or skill names. It needs `git`, `flock` (util-linux, or the `flock` package on macOS), GNU `timeout` (or
`gtimeout`, the name MacPorts and Homebrew coreutils use), and `python3`. Each run:

1. Takes the installer lock without waiting, before it reads the saved config or touches
   the checkout. Another run holding it means exit 3; set `SKILLS_LOCK_WAIT` to wait that
   many seconds instead.
2. Loads the saved config under the same rules as a bare install. A missing or invalid
   config, or any override variable (`*_SKILLS_DIR`, `SKILLS_CANONICAL_DIR`,
   `SKILLS_BACKUP_DIR`, `OPENCODE_CONFIG_FILE`, `SKILLS_TOOL`, `SKILLS_MIGRATOR`, or
   `SKILLS_MIGRATIONS_FILE`), means exit 2. It then prints whether
   [signature verification](#signature-verification) is on or off, on every run.
3. Checks the source: `install.sh` is at the root of its git checkout, the checkout is the
   saved `source_repo`, it is on the saved branch,
   the branch's remote, that remote's URL, and the upstream ref match the saved values, and
   `git status --porcelain --untracked-files=all` is empty (untracked files count).
   Messages show a remote only by its configured name (letters, digits, `.`, `_`, `-`). Any
   other address can carry a token, so it appears as `<address>`, and an upstream that is not
   a full ref name is not shown. A dirty checkout is reported without its file names.
4. Fetches the saved upstream ref under `timeout -k 10 ${SKILLS_UPDATE_TIMEOUT:-300}`, with
   hooks disabled, and pins the result to a commit SHA. HEAD must be an ancestor of that
   commit; local commits or a rewritten upstream mean exit 4.
5. With signature verification on and a new commit fetched, runs `git verify-commit <sha>`
   under the same timeout. Anything but an accepted signature means exit 9 with HEAD where
   it was.
6. Fast-forwards with `git merge --ff-only <sha>` (hooks disabled) and checks HEAD is that
   SHA. If the fast-forward fails partway and leaves the working tree changed, the run exits
   1 instead of 5; clean the checkout before the next run, but keep any edits you made
   while it ran. The error names the file with git's own message,
   `skills-update.log` in the checkout's git directory, if it could be saved.
7. Replaces itself with the checkout's own, now updated `install.sh`, which inherits the
   lock and applies the saved selection. New installer code therefore runs in the same
   locked run that fetched it.

The apply step never overwrites something it cannot prove it installed. For each selected
skill in each destination it compares tree digests, which cover file names, types, the
owner exec bit, contents, and symlink targets:

- missing: installed.
- equal to the source: current; its lock entry is refreshed if needed.
- equal to the digest in its lock entry, or to the copy an earlier interrupted run was
  installing: replaced, with a backup and the same staged, recoverable replacement as a
  normal install.
- anything else: skipped and reported, and the run exits 6. That covers local edits
  (including edits made after an interrupted run, which are kept with that run's evidence),
  an entry with no lock record, and entries recorded before tree digests existed that differ
  from the source; the message names the `install.sh --force` command that reconciles one.
  An older entry that already matches the source is upgraded silently.

In `--link` mode the canonical copies are handled that way; tool directories only get
missing links created, and anything other than a link to the canonical copy is skipped.
Skills added upstream are installed when the saved selection is `all`. OpenCode permissions
are synced for the installed skills exactly as a manual install does, so a new skill gets a
named `allow` entry that overrides a wildcard `deny`. The
usual `--migrate` hint is printed when old tool-directory links remain.

Before installing, `--update` rewrites explicit saved names through `migrations.json`:
renames and merges select the replacement, including when a deprecated notice still ships
for the old name; removals drop the name. It saves the rewritten list after a successful
apply, so the next update uses the new names. A remove-only selection becomes an empty
explicit selection and stays empty on later updates and bare installs.

After installation, each saved tool root converges to the active selection. Unselected
names, deprecated notices, retired names, and skills in a whole-collection selection that
became internal without a saved `--include-internal` are prune candidates. Explicit saved
names remain selected even if internal. Pruning requires an installer-owned lock record
and a matching version 2 tree digest, including paths, entry types, executable bits, and
symlink targets. A content hash alone never authorizes deletion. Each removed copy is
backed up with the existing backup mechanism before deletion, and its lock entry is removed.
Unrecorded copies are left alone. Changed owned copies are kept with a warning, included
in JSON `prune_kept`, and make the run exit 6. Owned copies without a v2 digest and copies
with an unselected pending recovery record are advisory: they are kept and listed without
forcing a partial exit on every run. For a missing v2 digest, select the skill and run
`install.sh --tool <tools> --force <skill>` once to record it, then deselect it and rerun
`--update`. Include `--link` in that command if the saved setup uses links. Resolve pending
records using the recovery message before retrying pruning.
A saved name missing from upstream without a migration stays selected and installed; it
reports "no longer in the source; see MIGRATION.md" and exits 6. In link mode only links to
the canonical skill are removed; foreign links remain. Tool links are pruned before the
canonical copies. Canonical pruning is skipped if any saved tool destination failed, and
a canonical skill still targeted by a link in any known tool root is kept as advisory,
including when the saved setup uses copy mode. An unselected skill whose installed directory
is already gone has its stale ownership and tree records removed without a partial exit.
`--doctor` shows any remaining copies and why they cannot be pruned.

Progress goes to stdout as timestamped lines, errors to stderr. The last stdout line of a
completed run is one of:

```text
update: ok current
update: ok 1a2b3c4d5e6f..7a8b9c0d1e2f changed=3 skipped=0
update: partial 1a2b3c4d5e6f..7a8b9c0d1e2f changed=2 skipped=1
```

| Exit | Meaning |
|------|---------|
| 0 | Everything selected is current |
| 1 | HEAD moved but the install did not finish, or the saved selection could not be rewritten afterwards; a rerun completes it |
| 2 | No saved config, an invalid one, an override variable, a bad `SKILLS_UPDATE_TIMEOUT` or `SKILLS_LOCK_WAIT`, or extra options |
| 3 | Another installer run holds the lock |
| 4 | Source check failed: `install.sh` not at the checkout root; other checkout, branch, remote, URL, or upstream; detached HEAD; no saved upstream; uncommitted or untracked changes; local commits or divergence |
| 5 | Fetch failed or timed out, or the fast-forward failed |
| 6 | Finished, but some skills were skipped (see above) |
| 7 | The lock or config directory cannot be created or opened |
| 8 | The updated installer could not be started (missing or does not parse); HEAD is at the new commit, rerun |
| 9 | Signature verification is on and the fetched commit was refused: unsigned, no good signature from a key in your keyring, or the check timed out. The fetched installer was not run |
| 10 | `flock`, `timeout` (and `gtimeout`), `git`, or `python3` is missing, or signature verification is on and the program that checks the fetched commit's signature (`gpg` by default) is missing |
| 130, 143 | Interrupted by SIGINT or SIGTERM |

Exits 2, 3, 4, 5, 7, 9, and 10 leave HEAD, the index, and the working tree unchanged (a fetch may
still update remote-tracking refs). After HEAD moves there is no such guarantee; rerun
`--update` and it picks up where the last run stopped.

### Unattended authentication

Updates run with `GIT_TERMINAL_PROMPT=0`, `GIT_ASKPASS` and `SSH_ASKPASS` set to `false`,
and `SSH_ASKPASS_REQUIRE=never`, so a credential prompt fails the fetch (exit 5) instead of
hanging. Unless `GIT_SSH_COMMAND`, `GIT_SSH`, or `core.sshCommand` is set, ssh runs as
`ssh -o BatchMode=yes`; a command you set is used as is and must not prompt. Supported:

- SSH with a running agent (export `SSH_AUTH_SOCK` in the job) or a key without a
  passphrase.
- HTTPS with a credential helper that answers without prompting, such as `store`, or
  `libsecret` with an unlocked keyring. A public HTTPS remote needs no credentials.

### Threat model

The checkout, the saved config, and the state directory belong to your user; any process
running as you can already run code as you, so other same-user writers are trusted. The
update source is the remote URL and branch recorded by `--save`: enabling `--update`
authorizes running whatever future commits that branch receives, because each run executes
the fetched `install.sh`. By default nothing checks who made those commits: the run trusts
the remote, the account that can push to the branch, and the transport. Editing the checkout
while an update runs is unsupported.

Runs exclude each other only when every participating run has `flock`. `--update`,
`--save`, and `--migrate --apply` require it; ordinary installs warn and proceed without it.

### Signature verification

Off by default. Turn it on when you save the setup:

```bash
./install.sh --save --verify-signature --tool claude,codex --link
```

The choice lives in the saved config, not in the environment, so a scheduled run with an
empty environment still checks. When it is on and the fetch brought a new commit,
`--update` runs `git verify-commit` on that commit before the fast-forward. A refusal is
exit 9: HEAD, the index, and the working tree are unchanged and the fetched `install.sh` is
not run. An unsigned commit is refused without starting a verifier. If the program that
checks the signature is missing (`gpg` for OpenPGP signatures, or what `gpg.program` or
`gpg.<format>.program` names), the run exits 10 instead of passing.

What an accepted check proves, and what it does not:

- The fetched commit carries a good signature from a key in your keyring. Git accepts any
  key that is present, whatever trust level you gave it, unless you set `gpg.minTrustLevel`.
  The keyring is your own, so what you import decides what passes.
- Only the fetched branch head is checked, not the commits between it and your old HEAD.
  The head's tree is what gets installed.
- For this repository, commits reach `develop` and `main` through GitHub merges, which GitHub
  signs with its own web-flow key (<https://github.com/web-flow.gpg>). With that key
  imported, an accepted check means "merged through GitHub", not "signed by the
  maintainer": it does not protect against a compromised maintainer account or against
  GitHub itself.
- What it does stop is a branch head that no holder of an imported key signed: an unsigned
  direct push, or other commits served by a tampered mirror or transport.

SSH and X.509 signatures work when your git is configured to verify them
(`gpg.ssh.allowedSignersFile`, `gpgsm`). When the checkout is already current nothing is
fetched to verify and the run proceeds.

### Scheduling

Use absolute paths, an explicit `PATH`, and a log file. Cron and systemd do not read your
shell profile: if you set `XDG_CONFIG_HOME` or `XDG_STATE_HOME` there, set the same values
in the job, or it will not find the saved config (exit 2) and will lock a different file
than your manual installs. Crontab (`crontab -e`):

```cron
PATH=/usr/local/bin:/usr/bin:/bin
17 4 * * * /path/to/skills/install.sh --update >>/path/to/state/update.log 2>&1
```

systemd user units, `~/.config/systemd/user/skills-update.service`:

```ini
[Unit]
Description=Update agent skills

[Service]
Type=oneshot
Environment=PATH=/usr/local/bin:/usr/bin:/bin
ExecStart=/path/to/skills/install.sh --update
```

and `~/.config/systemd/user/skills-update.timer`:

```ini
[Unit]
Description=Update agent skills daily

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
```

Enable it with `systemctl --user enable --now skills-update.timer`; the journal keeps the
output (`journalctl --user -u skills-update`). For an SSH remote with an agent, also pass
the agent socket, for example `Environment=SSH_AUTH_SOCK=%t/ssh-agent.socket`.

## Updating

Pull the latest and re-run the installer with the same tool selection, skill selection,
destination overrides, and copy or `--link` mode used for the original install. The checkout
follows the branch it has checked out; keep it on `main` for stable, or run `git switch main`
if it was cloned without `-b main`:

```bash
cd /path/to/skills
git pull --ff-only
./install.sh --tool codex --force kubernetes docker
```

Or check what changed first:

```bash
./install.sh --check --link
./install.sh --tool claude,cursor,codex --link --force
```

The first example updates two copied skills for Codex; the second checks and updates all
skills in the canonical directory and maintains links for the selected tools. Omitting skill
names installs all active skills. Retired old names are no longer installable; see
[MIGRATION.md](MIGRATION.md). Omitting `--tool` uses `SKILLS_TOOL`, or Claude if unset.

The installer backs up existing skills before overwriting unless `--no-backup` is set.
Prune backups use the separate `.pruned/<skill>/` subdirectory under the backup base, so
pruning never rotates away the only overwrite backup of a user-modified copy. Each backup
series retains its last three copies. Overwrite backups are stored under
`<destination-parent>/.skills-backups/<destination-name>/`, outside the skill discovery root.
With `SKILLS_BACKUP_DIR`, backups go to `<SKILLS_BACKUP_DIR>/<destination-name>-<hash>/`,
and tools sharing one directory are installed into it once per run. `--migrate --apply` uses
the same per-destination folder and puts each retired entry under `.retired/<skill>/` there.
Nothing prunes `.retired/`, so retirement backups stay until you delete them. Backups support
manual recovery;
customizations are not merged into the replacement. Preserve edits in the source checkout
before reinstalling if they must remain active.

Each replacement is staged first and swapped in by rename, with a record under
`<destination-parent>/.skills-txn/<destination-name>/<skill>/`. If any step fails, the
installer puts the previous copy back, leaves that skill's lock entry unchanged, and exits
non-zero. If the run is interrupted, or a step after the swap fails, the record, the
previous copy, and the staged copy stay there. The next install run settles them before
doing anything else in that destination. A swapped-in copy that matches the digest recorded
before the swap is kept; one that matches the previous copy needs nothing undone. A copy
that matches neither was changed by someone after the interruption: it is never moved or
deleted. The installer keeps it, the previous copy, and the record, reports how to resolve
it (delete the record folder to keep your copy, or put the previous copy back), refuses
that skill, and exits non-zero; `--update` skips it and exits 6. When restoring or cleaning
up fails, the installer skips the rest of that destination, keeps the evidence, and
continues with other destinations. A record is removed once the skill's lock entry is written, so an
install that stopped before writing the lock is reconciled by the next run. A failed retry
keeps the earlier record.

Moves are renames only. A destination that is itself a mount point, so its `.skills-txn`
area would be on another filesystem, is refused with an error instead of being copied into.

These guarantees cover installs done by `install.sh`. `--migrate --apply` runs the same
recovery first and refuses a destination while recovery fails or a skill it would touch
still has an install record; reinstall that skill with `--force` to clear it. The migration
helper stages replacements in its own `.skills-migrate-staging` area and never overwrites an
existing entry; see [MIGRATION.md](MIGRATION.md#users-of-the-bundled-installer).

Runs that change files (installs, `--update`, and `--migrate --apply`) take an exclusive lock on
`${XDG_STATE_HOME:-~/.local/state}/iuliandita-skills/install.lock` (a relative value is ignored) with `flock`, waiting up
to `SKILLS_LOCK_WAIT` seconds (default 30, or 0 for `--update`) and exiting with status 3 and an `error:` line
if another run still holds it. Without `flock` an install prints a warning and proceeds; runs exclude each
other only when every one of them has `flock`. `--migrate --apply` requires `flock` and exits
10 without it, before recovery or migration touches anything (earlier releases warned and
proceeded). It holds the lock through recovery and the migration helper. A `--migrate`
preview takes no lock.

`--migrate --apply` handles each selected destination in turn. When the helper reports that it
left part of one destination unmigrated (its `SKIP` lines give the reason and it returns
status 6), the installer still syncs that destination's OpenCode permissions, goes on to the
remaining destinations, and exits 1 at the end. Fix the cause and run it again; entries that
are already migrated are skipped. Any other helper failure stops the run at that
destination with the helper's own status: 2 for a validation or filesystem error, 3 for a
busy lock, 1 for an unexpected failure.

If a source checkout moved or an existing lock is incompatible, a normal install saves
that lock under the backup base's `.unverified-locks/` directory and starts a fresh lock.
It records only selected entries whose content matches the new source; it does not adopt
unselected entries from the old lock. Review the saved lock for any remaining manual updates.

## Renamed and removed skills

See [MIGRATION.md](MIGRATION.md) for the complete mapping,
copy/link migration, npx instructions, and private-overlay preservation. Normal updates
do not prune old names. Preview `./install.sh --tool codex --migrate`, then use `--apply`
only after reviewing the proposed changes. The helper verifies installer ownership and
current file-content hashes; detected modifications and ambiguous entries stay untouched
for manual review. Current and historical hashes do not detect pure filename changes. Link migration
retains old canonical targets until remaining links have been reviewed and cleaned up.

## Checking for updates

Each install writes a `.skills-lock.json` with content hashes. In `--link` mode, the installer
writes the lock file to both the canonical directory and each selected tool directory, so either
canonical or tool-specific checks work after install. A tool-directory entry the run skipped
(an existing copy or a symlink to somewhere else, without `--force`) gets no record in that
tool's lock, and the closing summary counts only skills linked for every selected tool.
`--check` compares current source hashes
with the hashes recorded in that lock file. It does not hash the installed files again, so it
does not detect edits or deletions made there after installation. It checks all discoverable
active source skills, even when skill names are passed, and separately reports legacy
names recorded in the lock. It exits with status 1 if an active skill is outdated or absent, or a legacy
entry remains. A lock that cannot be read, is not JSON, or has no `skills` object is reported
once as an error, also with status 1, and no skill is checked. Deprecated notices are excluded
from active update checks. With `--link`,
only the canonical lock is checked; tool-directory
links are not verified. Check a tool's lock separately without `--link`, which checks only
the first selected tool.

Next to those content hashes, the lock keeps a `trees` map with a version 2 tree digest per
skill (`hash_version: 2`), which also covers file names, exec bits, and symlink targets.
`--update` uses it to tell its own installs from local edits; `--check` and `--migrate` keep
using the content hashes.

```bash
./install.sh --check                  # check default (Claude)
./install.sh --check --tool cursor    # check a specific tool
./install.sh --check --link           # check canonical dir
```

## Messages

Refusals and usage errors go to stderr as one line starting with `error:`, followed by what
failed and, when one exists, the next step. Degraded but non-fatal conditions start with
`warning:` and neutral information with `note:`. Inventory lines on stdout keep their
markers (`[+]`, `[=]`, `[?]`, `[!]`, `[~]`, `[<]`). The repository gate scripts use the same
prefixes. Exit codes are unchanged.

`--list`, `--check`, `--migrate`, and `--doctor` are separate commands. Passing more than one
of them is refused with an `error:` line and exit 1 before anything is read or changed.

## JSON output

`--json` works with installs, `--list`, `--check`, `--detect`, `--doctor`, `--migrate`, and
`--update`. It prints exactly one JSON object on stdout and sends all human output to stderr,
after the run ends. Exit codes are the same as without `--json`, and `ok` is true only when the
exit code is 0. The flag needs no dependency beyond what the command already uses, plus `mktemp`
and `rm`.

Every object has these keys:

| Key | Meaning |
|-----|---------|
| `ok` | `true` when the command exited 0 |
| `errors` | The `error:` messages printed during the run; a failed run with no message gets one generic entry |
| `command` | `install`, `list`, `check`, `detect`, `doctor`, `migrate`, `update`, or `help`; `null` for a failure before the command is known |

Command keys appear once the command gets far enough to know them, so a refusal carries only
the common keys.

| Command | Keys |
|---------|------|
| install | `tools`, `link`, `skills` (requested names), `failed` (error count), `destinations` (`tool` or `null`, `dest`, `kind` of `copy`, `link`, or `canonical`, `installed` names, `differing` count), and `saved`, `config`, and `verify_signature` (boolean) with `--save` |
| `--list` | `dest`, `skills` (`name`, `status` of `installed`, `linked`, or `available`, `deprecated`) |
| `--check` | `dest`, `lock`, `skills` (`name`, `state` of `current`, `outdated`, or `not-installed`), `legacy` (`name`, `action`, `replacement`), `summary` (`current`, `outdated`, `not_installed`, `legacy`) |
| `--detect` | `candidates` (`tool`, `evidence` of `kind` and `path`), `nomarker` tools, `suggested` tools |
| `--doctor` | `tools` (`tool`, `roots`, `note`, `blocking`, `advisory`), `blocking` count, `blocking_tools` count, `outside_selection` (`name`, `path`, `ownership` of `installer-owned` or `other`, `prunable`, `reason`), `legacy_permissions` (old names with unrecorded OpenCode allows), `unverifiable_locks` (`path`, `reason`, `remedy`) |
| `--migrate` | `apply`, `tools`, `records` (`dest`, `status` of `skip`, `dry-run`, `applied`, `backup`, or `noop`, `text`) |
| `--update` | `verify_signature` (boolean, once the saved config is loaded, so most refusals carry it), `status` of `current`, `updated`, or `partial`, `old` and `new` commit hashes, `changed` (installs, replacements, and pruned copies), `skipped`, `pruned` (`name`, `path`), `prune_kept` (`name`, `path`, `reason`) |

`--help` with `--json` prints the usage text to stderr and an object with `command` set to `help`.
`--update --json` is the only option combination `--update` accepts.
A `--doctor` or `--detect` run whose helper fails before printing its report has no `tools` or
`candidates` key, and its `errors` entry says the helper failed. A successful `--json` run leaves
no temporary file behind.

## Skill anatomy

Each skill follows the [Agent Skills specification](https://agentskills.io/specification):

- **`SKILL.md` with YAML frontmatter** - `name`, `description`, `license`, optional `compatibility` for environment requirements, and `metadata` for custom fields. The frontmatter is what agents read at startup to decide which skills to activate.
- **Compact body** - the core instructions loaded when the skill is activated. Prefer 150-250 lines where practical, 500 hard max. Kept lean so it doesn't eat the context window.
- **Reference files** in `references/` - detailed pattern libraries, compliance checklists, manifest templates. The agent reads these on-demand when the task requires depth. Expert-level detail without paying the token cost upfront. Every reference is linked directly from `SKILL.md`, and files over 100 lines open with a contents list so a partial read still sees their scope. `scripts/gen-ref-toc.py` writes those lists; `scripts/lint-skills.sh` fails when one is missing or stale.
- **Argument hints** (`metadata.argument_hint`) - tells agents what arguments a skill expects (e.g., `<file-or-pattern>`, `[iterations]`). Angle brackets for required, square brackets for optional.
- **Precise trigger descriptions** - usually 80-170 characters, with the task and distinctive terms first. The warning outside that window is advisory; hosts can still shorten entries to fit a shared catalog budget.
- **Cross-skill awareness** - skills know about each other. Routing hints (`Not for X (use Y)`) prevent collisions. The security-audit skill defers to privilege-escalation on offensive work; docker defers to kubernetes on cluster networking.

## Structure

```
skills/
  ansible/
    SKILL.md              # core skill instructions (Agent Skills spec)
    references/           # deep-dive reference files
      compliance.md
      playbook-patterns.md
      ...
  docker/
    SKILL.md
    references/
      dockerfile-patterns.md
      ...
  ...
install.sh                # installer (26 targets, symlink mode, lock file)
scripts/
  lint-skills.sh          # collection linter
  validate-spec.sh        # Agent Skills spec validator
  test-install.sh         # installer regression tests
  check-*.sh              # repository-specific safety and freshness checks
  gen-contract-refs.sh    # regenerates shipped output-contract and agent-hygiene copies
  gen-ref-toc.py          # generates reference contents lists
  skill-frontmatter.py    # frontmatter parser used by linters
  skill-lib.sh            # shared shell helpers
.refiner-runs.json        # skill-refiner run history (repo root, single file)
.refiner-ledger.md        # skill-refiner score ledger
```

`.refiner-runs.json` and `.refiner-ledger.md` live at the repository root and nowhere
else. `scripts/check-refiner-state.sh` fails the build if a second run-history file
appears under `skills/`, which is how the log silently split before.

## Releases

`develop` is the integration branch and the nightly channel; `main` is the stable channel.
Feature and fix PRs target `develop` and are squash-merged. Releases are cut manually: a release PR
from `develop` to `main` is merged with a merge commit, and the tag goes on the merge commit on
`main`. The version bump follows the squash-merge titles since the last tag:

- `feat:` - minor release
- `fix:` - patch release
- `deps:` - patch release
- Any releasable type marked with `!` or containing `BREAKING CHANGE:` - major release
- `docs:`, `chore:`, `ci:`, `test:`, `style:` - no release on their own

If a refactor or perf change should cut a release, use a squash-merge title that reflects the
user-facing impact, usually `fix:`.

For the catalog transition, follow the [publication and retirement checklist](MIGRATION.md#maintainer-retirement-checklist). Record the actual publication timestamp after publishing; notices cannot be retired before seven full days have elapsed.

Release steps (start with a clean checkout and update `develop` with `git pull --ff-only`):

1. Create a release preparation branch from `develop`, such as `release/X.Y.Z`. In
   `CHANGELOG.md`, move the `## [Unreleased]` entries under a new `## [X.Y.Z] - YYYY-MM-DD`
   heading, grouped under `### Features`, `### Bug Fixes`, `### Refactoring`,
   `### Performance Improvements`, and `### Dependencies` as applicable. Leave an empty
   `## [Unreleased]` above it and add the `[X.Y.Z]` compare link at the bottom.
2. Commit the changelog on that branch with `chore(release): X.Y.Z`, push the branch, and open
   a PR targeting `develop`. Require green CI and squash merge the PR.
3. Open a release PR from `develop` to `main`. Require green CI and merge it with a merge
   commit, never a squash, so every `develop` commit stays in `main`'s history and the next
   release PR carries only new work. A PR into `main` is a release by definition, so CI runs
   two extra checks on it: `scripts/check-release-changelog.sh` fails unless the first numbered
   `## [X.Y.Z]` section of `CHANGELOG.md` is newer than the newest version tag merged into
   `main`, is not tagged yet, and has notes; and `./scripts/check-docs-impact.sh --release vPREV`
   covers everything since that tag, including changes already on `main`.
4. Switch to `main`, run `git pull --ff-only`, and verify that `HEAD` is the merge commit and
   that its checks passed. Do not commit or push directly to `main`.
   Run `./scripts/check-docs-impact.sh --release vPREV` before tagging.
5. Review the changelog section against the commits since `vPREV`.
6. Tag the verified merge commit with `git tag -a vX.Y.Z -m "vX.Y.Z"`, then push only that tag
   with `git push origin vX.Y.Z`.
7. The tag push runs `.github/workflows/release.yml`. Its first job checks that the tagged
   commit is on `main`'s first-parent line, which a `develop` commit merged into `main` is not;
   the CI and Security gates run only after it passes. It then checks cumulative documentation
   impact and publishes the GitHub release from the `CHANGELOG.md` section. Follow it with
   `gh run watch <run-id> --exit-status` and confirm the release with `gh release view vX.Y.Z`.
   It fails when the changelog has no section for the version. The link check is advisory in
   this run only: a failing URL shows as a failed `links` job and does not block publishing. It
   stays blocking on pull requests and pushes.

The release documentation gate uses the highest strict `vX.Y.Z` version tag reachable from the
release commit's parent. Tags on the current commit and unrelated branches are excluded; full
history and tags are fetched by checkout. The check covers that baseline through the tagged
commit, so a later version/changelog commit cannot hide an earlier skill or tool removal.
When there is no prior version tag, the unique root commit is the explicit initial-state baseline:
all subsequent history is checked, and histories with multiple roots fail rather than skipping.
A single-commit first release has no changes beyond that initial state. For a manual first-release
check, pass that root commit to `./scripts/check-docs-impact.sh --release <root-commit>`.
The existing R1/R2 migration and target-path obligations remain blocking; R3/R4 documentation
obligations remain warnings in release mode. This gate checks obligations, not prose quality,
activation, or the completeness of release notes. Review those before tagging.

Renovate proposes updates on Mondays (00:00 to 12:00 UTC) for the pinned workflow actions, the
zizmor version in `security.yml`, and the semgrep and markdownlint-cli2 manifests under
`.github/tools/`, after a 7-day minimum release age. A semgrep update changes
`requirements.in` and regenerates the hashed `requirements.txt` with pip-compile, so the two
stay in step. The checksum-pinned binaries in `ci.yml` (lychee, actionlint) and `security.yml`
(gitleaks) are outside its reach; the weekly Tool Pins workflow runs
`scripts/report-tool-pins.sh` and keeps one issue open while any of them is behind. The report
fails without touching the issue when an upstream tag name is not a plain tag. CI and Security
also run weekly on a schedule.
Only pull request runs cancel an older run of the same PR; push, schedule, dispatch and release
runs never cancel each other, so every pushed range is checked.

## Requirements

Any AI coding tool that supports the [Agent Skills standard](https://agentskills.io). See [Supported targets](#supported-targets) for installer path targets. Treat new or less common agents as path-supported until you verify that the tool activates and applies the skills as expected.

## Contributions and documentation

See [CONTRIBUTING.md](CONTRIBUTING.md) for source/generated boundaries, required checks,
docs-impact exclusions and compatibility evidence, and the [documentation index](docs/README.md)
for authoring and version receipts. Report security problems through [SECURITY.md](SECURITY.md).
