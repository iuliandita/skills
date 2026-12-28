#!/usr/bin/env bash

# Stock macOS bash is 3.2 and stops on syntax further down, so this check runs
# first and stays in syntax that bash 3.2 parses.
require_bash() {
  if [ "$1" -gt 4 ] || { [ "$1" -eq 4 ] && [ "$2" -ge 4 ]; }; then
    return 0
  fi
  printf 'error: bash %s.%s found, 4.4 or newer is required; on macOS install it with "brew install bash" or "sudo port install bash", then rerun with that bash first on PATH\n' "$1" "$2" >&2
  return 1
}
require_bash "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}" || exit 1

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./scripts/skill-lib.sh
source "$SCRIPT_DIR/scripts/skill-lib.sh"

# Git traces print remote URLs, which can carry a token, and can go to any open
# file descriptor. 0 also overrides a trace2 target in gitconfig.
unset "${!GIT_TRACE@}" GIT_CURL_VERBOSE
export GIT_TRACE2=0 GIT_TRACE2_EVENT=0 GIT_TRACE2_PERF=0

# Only git config reads this file; a fetch would use other remotes than the ones checked.
unset GIT_CONFIG

SKILLS_SRC="$SCRIPT_DIR/skills"
CANONICAL_DIR="${SKILLS_CANONICAL_DIR:-$HOME/.agents/skills}"
MIGRATIONS_FILE="${SKILLS_MIGRATIONS_FILE:-$SCRIPT_DIR/migrations.json}"
MIGRATOR="${SKILLS_MIGRATOR:-$SCRIPT_DIR/scripts/migrate-skills.py}"

# Discover skills dynamically: scan skills/ for dirs with SKILL.md.
# Gitignored skills are excluded unless --include-internal is active and the
# skill declares metadata.internal: true.
# This is the installer's own rule, not list_public_skills from skill-lib.sh
# (the set the repo gates check): a gitignored skill is admitted per skill
# when it opts in, deprecated notices are listed because they install with a
# warning, and a copy that is not a git clone lists every skill.
discover_skills() {
  local include_internal="${1:-false}"
  local skills=() names=() dir name
  local -A ignored=()
  for dir in "$SKILLS_SRC"/*/; do
    [[ -f "$dir/SKILL.md" ]] || continue
    name="${dir%/}"
    names+=("${name##*/}")
  done
  # Skip gitignored skills - if not in a git repo, include everything.
  # One check-ignore over all names instead of one git process per skill.
  if (( ${#names[@]} )) && git -C "$SKILLS_SRC" rev-parse --git-dir &>/dev/null; then
    while IFS= read -r -d '' name; do
      ignored[$name]=1
    done < <(printf '%s\0' "${names[@]}" | git -C "$SKILLS_SRC" check-ignore -z --stdin 2>/dev/null || true)
  fi
  for name in "${names[@]}"; do
    if [[ -n "${ignored[$name]:-}" ]]; then
      if [[ "$include_internal" != "true" ]] || ! is_internal "$SKILLS_SRC/$name/"; then
        continue
      fi
    fi
    skills+=("$name")
  done
  # Sort for stable ordering
  IFS=$'\n' read -r -d '' -a skills < <(printf '%s\n' "${skills[@]}" | sort; printf '\0') || true
  printf '%s\n' "${skills[@]}"
}

ALL_SKILLS=()

# The gates read this array as text (list_supported_tools in skill-lib.sh);
# keep it a plain list of names.
SUPPORTED_TOOLS=(
  claude codex cursor windsurf opencode commandcode
  copilot roo goose amp continue kiro cline warp
  openclaw hermes qwen crush antigravity augment openhands trae qoder kimi omp
  portable
)

declare -A TOOL_PATHS=(
  [claude]="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}"
  [codex]="${CODEX_SKILLS_DIR:-$HOME/.agents/skills}"
  [cursor]="${CURSOR_SKILLS_DIR:-$HOME/.cursor/skills}"
  [windsurf]="${WINDSURF_SKILLS_DIR:-$HOME/.codeium/windsurf/skills}"
  [opencode]="${OPENCODE_SKILLS_DIR:-$HOME/.agents/skills}"
  [copilot]="${COPILOT_SKILLS_DIR:-$HOME/.copilot/skills}"
  [roo]="${ROO_SKILLS_DIR:-$HOME/.roo/skills}"
  [goose]="${GOOSE_SKILLS_DIR:-$HOME/.config/goose/skills}"
  [amp]="${AMP_SKILLS_DIR:-$HOME/.config/agents/skills}"
  [continue]="${CONTINUE_SKILLS_DIR:-$HOME/.continue/skills}"
  [kiro]="${KIRO_SKILLS_DIR:-$HOME/.kiro/skills}"
  [cline]="${CLINE_SKILLS_DIR:-$HOME/.agents/skills}"
  [warp]="${WARP_SKILLS_DIR:-$HOME/.agents/skills}"
  [openclaw]="${OPENCLAW_SKILLS_DIR:-$HOME/.openclaw/skills}"
  [hermes]="${HERMES_SKILLS_DIR:-$HOME/.hermes/skills}"
  [qwen]="${QWEN_SKILLS_DIR:-$HOME/.qwen/skills}"
  [crush]="${CRUSH_SKILLS_DIR:-$HOME/.config/crush/skills}"
  [antigravity]="${ANTIGRAVITY_SKILLS_DIR:-$HOME/.gemini/config/skills}"
  [commandcode]="${COMMANDCODE_SKILLS_DIR:-$HOME/.agents/skills}"
  [augment]="${AUGMENT_SKILLS_DIR:-$HOME/.augment/skills}"
  [openhands]="${OPENHANDS_SKILLS_DIR:-$HOME/.openhands/skills}"
  [trae]="${TRAE_SKILLS_DIR:-$HOME/.trae/skills}"
  [qoder]="${QODER_SKILLS_DIR:-$HOME/.qoder/skills}"
  [kimi]="${KIMI_SKILLS_DIR:-$HOME/.agents/skills}"
  # OMP_SKILLS_DIR is installer-only; omp discovers ~/.agents/skills natively.
  [omp]="${OMP_SKILLS_DIR:-$HOME/.agents/skills}"
  [portable]="${PORTABLE_SKILLS_DIR:-$HOME/.skills}"
)

# Earlier default dirs for tools that now install into ~/.agents/skills, which
# they also read; --migrate cleans our old links there unless the override is set.
declare -A LEGACY_TOOL_PATHS=(
  [codex]="$HOME/.codex/skills"
  [commandcode]="$HOME/.commandcode/skills"
  [opencode]="$HOME/.config/opencode/skills"
)
declare -A LEGACY_TOOL_ENV=(
  [codex]=CODEX_SKILLS_DIR
  [commandcode]=COMMANDCODE_SKILLS_DIR
  [opencode]=OPENCODE_SKILLS_DIR
)

# Global dirs each harness reads, for --doctor. Static; harness config is not read.
# Row: tool|dir|dedupe group|evidence. Duplicates confined to roots of one group
# are resolved by the harness itself and reported as info.
DOCTOR_ROOTS=(
  "claude|$HOME/.claude/skills||verified: Claude Code docs"
  "codex|$HOME/.agents/skills||verified: Codex skills docs (0.156.1)"
  "commandcode|$HOME/.commandcode/skills||verified: Command Code dist/cli.mjs user root"
  "commandcode|$HOME/.agents/skills||verified: Command Code dist/cli.mjs compat root"
  "opencode|$HOME/.config/opencode/skills||verified: OpenCode 2.0.14 config skill plugin"
  "opencode|$HOME/.claude/skills|compat|verified: OpenCode 2.0.14 compatibility plugin, one skill per id"
  "opencode|$HOME/.agents/skills|compat|verified: OpenCode 2.0.14 compatibility plugin, one skill per id"
  "omp|$HOME/.agents/skills|omp|verified: Oh My Pi native discovery"
  "omp|$HOME/.claude/skills|omp|inferred: Oh My Pi claude compat provider"
  "omp|$HOME/.codex/skills|omp|inferred: Oh My Pi codex compat provider"
  "antigravity|$HOME/.gemini/config/skills||verified: single global dir"
  "hermes|$HOME/.hermes/skills||verified: single global dir"
)

OPENCODE_CONFIG_FILE="${OPENCODE_CONFIG_FILE:-$HOME/.config/opencode/opencode.json}"

declare -A TOOL_ALIASES=(
  [claude-code]=claude
  [openai-codex]=codex
  [github-copilot]=copilot
  [kiro-cli]=kiro
  [qwen-code]=qwen
  [kimi-cli]=kimi
  [agy]=antigravity
  [command-code]=commandcode
  [cmdc]=commandcode
  [oh-my-pi]=omp
)

supported_tools_text() {
  local tool
  local text=""
  for tool in "${SUPPORTED_TOOLS[@]}"; do
    if [[ -n "$text" ]]; then
      text+=", "
    fi
    text+="$tool"
  done
  printf '%s' "$text"
}

# ── Agent path resolution ─────────────────────────────────────────────
resolve_tool_path() {
  local tool="$1"
  tool="${TOOL_ALIASES[$tool]:-$tool}"
  local path="${TOOL_PATHS[$tool]:-}"

  if [[ -z "$path" ]]; then
    printf 'error: unknown tool: %s; supported tools: %s\n' "$tool" "$(supported_tools_text)" >&2
    exit 1
  fi

  printf '%s\n' "$path"
}

canonical_tool_name() {
  local tool="$1"
  printf '%s\n' "${TOOL_ALIASES[$tool]:-$tool}"
}

# ── Usage ─────────────────────────────────────────────────────────────
usage() {
  cat <<EOF
Usage: install.sh [OPTIONS] [SKILL...]

Install skills for AI coding agents.

Options:
  --tool TOOL         Target tool (repeatable, comma-separated)
                      Supported: $(supported_tools_text)
  --harness TOOL      Alias of --tool
  --dest PATH         Override destination directory (single-tool mode only)
  --link              Symlink mode: install once to canonical dir, symlink per tool
  --list              List available skills and install status
  --check             Compare installed skills against source via lock file
  --migrate           Preview recorded legacy-skill migrations and old tool-dir
                      link cleanup (use --apply to run)
  --apply             Apply a migration preview; requires --migrate
  --force             Replace existing skills that differ from the source
                      instead of skipping them
  --no-backup         Skip backup of existing skills
  --include-internal  Include skills marked metadata.internal: true
  --doctor            Report skill names a harness can reach through more than
                      one directory (read-only; all known tools unless --tool)
  --verbose           With --doctor, list each overlap the harness resolves
  --detect            List harnesses that look installed (read-only, runs nothing)
  --save              After a successful install, save the selection; a bare
                      install.sh with no arguments then repeats it
  --verify-signature  With --save: record that --update must run git
                      verify-commit on the fetched commit before it moves the
                      checkout (off unless given; see INSTALL.md)
  --update            Fast-forward this checkout from its saved upstream and
                      reinstall the saved selection (cron-safe; takes no other
                      options except --json; see INSTALL.md for exit codes)
  --json              Print one JSON object on stdout and send human output to
                      stderr (installs, --list, --check, --detect, --doctor,
                      --migrate, --update; keys are listed in INSTALL.md)
  --help              Show this help

Symlink mode (--link):
  Copies skills to a single canonical directory (~/.agents/skills/ by default)
  and creates symlinks from each tool's skill directory. Update once, all
  tools see the change. Override canonical path with SKILLS_CANONICAL_DIR.

Lock file:
  Each install writes .skills-lock.json with content hashes. Use --check
  to compare the source against the hashes recorded in the lock and detect
  updates; it does not read the installed copies.

Examples:
  install.sh                                    # All skills for Claude (default)
  install.sh --tool codex                       # All skills for Codex
  install.sh --tool cursor kubernetes docker    # Specific skills for Cursor
  install.sh --tool claude,codex,roo --link     # Canonical + symlinks
  install.sh --tool claude,codex,opencode --link --include-internal
  install.sh --check                            # Check Claude install for updates
  install.sh --check --tool cursor              # Check Cursor install
  install.sh --migrate                          # Preview legacy-skill migration
  install.sh --migrate --apply --tool codex     # Apply owned Codex migration
  install.sh --doctor --tool commandcode,opencode
  install.sh --tool portable --dest ~/.skills
  install.sh --list
  install.sh --check --json

Environment:
  <TOOL>_SKILLS_DIR       Skill directory for one tool, for example CLAUDE_SKILLS_DIR
  SKILLS_TOOL             Default tool when none is given (default: claude)
  SKILLS_CANONICAL_DIR    Canonical directory for --link (default: ~/.agents/skills)
  SKILLS_BACKUP_DIR       Backup directory (default: next to each destination)
  SKILLS_MIGRATIONS_FILE  Alternate migrations.json
  SKILLS_MIGRATOR         Alternate migration helper
  SKILLS_LOCK_WAIT        Seconds to wait for the installer lock (default: 30,
                          or 0 for --update)
  SKILLS_UPDATE_TIMEOUT   Seconds allowed for the --update fetch (default: 300)
  SKILLS_INSTALL_FAULT    Fault injection for tests; leave unset
  OPENCODE_CONFIG_FILE    OpenCode config that receives skill permissions
  XDG_CONFIG_HOME         Location of the saved install config
  XDG_STATE_HOME          Location of the installer lock

Exit codes:
  0    Done, or --check found everything current
  1    Failed, --check found something missing or outdated, or invalid usage
  2    --update: bad config, override variable set, or extra options; --save: invalid saved config
  3-10 --update and --save lock, source, fetch, signature, and tool failures;
       see INSTALL.md
EOF
}

# ── JSON output ───────────────────────────────────────────────────────
# --json keeps stdout for one object, {"ok", "errors", "command", ...keys}, and
# sends all human output to stderr once the run ends. Exit codes do not change.
# Built in bash so no mode gains a python3 requirement it did not have.
JSON_MODE=false
JSON_COMMAND=""
JSON_BODY=""
JSON_FALLBACK_ERROR=""
JSON_RECORDING=false
JSON_LOG=""
declare -A JSON_LISTS=()
JSON_LIST_ORDER=()

# json_q TEXT: sets REPLY to TEXT as a JSON string literal.
json_q() {
  local LC_ALL=C s="$1" out="" i ch code
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  if [[ "$s" == *[[:cntrl:]]* ]]; then
    for (( i = 0; i < ${#s}; i++ )); do
      ch="${s:i:1}"
      if [[ "$ch" == [[:cntrl:]] ]]; then
        printf -v code '\\u%04x' "'$ch"
        out+="$code"
      else
        out+="$ch"
      fi
    done
    s="$out"
  fi
  REPLY="\"$s\""
}

# json_strings ITEM...: sets REPLY to a JSON array of strings.
json_strings() {
  local out="" item
  for item in "$@"; do
    json_q "$item"
    out+="${out:+, }$REPLY"
  done
  REPLY="[$out]"
}

# json_add KEY VALUE_JSON: adds a top-level key to the report.
json_add() {
  [[ "$JSON_MODE" == true ]] || return 0
  local value="$2"
  json_q "$1"
  JSON_BODY+="${JSON_BODY:+, }$REPLY: $value"
}

json_add_str() {
  [[ "$JSON_MODE" == true ]] || return 0
  json_q "$2"
  json_add "$1" "$REPLY"
}

# json_list NAME starts an array key; json_push NAME ITEM_JSON appends to it.
json_list() {
  [[ "$JSON_MODE" == true ]] || return 0
  JSON_LISTS[$1]=""
  JSON_LIST_ORDER+=("$1")
}

json_push() {
  [[ "$JSON_MODE" == true ]] || return 0
  JSON_LISTS[$1]+="${JSON_LISTS[$1]:+, }$2"
}

# json_merge_object OBJECT_JSON: adds the keys of a helper's one-line JSON
# object to the report. Returns 1 and adds nothing when the helper printed no
# object, as a crashed one does.
json_merge_object() {
  local out="$1"
  [[ "$out" == "{"*"}" ]] || return 1
  out="${out#\{}"
  out="${out%\}}"
  [[ -z "$out" ]] || JSON_BODY+="${JSON_BODY:+, }$out"
}

# json_dest TOOL DEST KIND DIFFERING SKILL...: one install destination.
json_dest() {
  [[ "$JSON_MODE" == true ]] || return 0
  local tool="$1" dest="$2" kind="$3" differing="$4" t d k s
  shift 4
  if [[ -n "$tool" ]]; then json_q "$tool"; t="$REPLY"; else t=null; fi
  json_q "$dest"; d="$REPLY"
  json_q "$kind"; k="$REPLY"
  json_strings "$@"; s="$REPLY"
  json_push destinations "{\"tool\": $t, \"dest\": $d, \"kind\": $k, \"installed\": $s, \"differing\": $differing}"
}

json_begin() {
  JSON_LOG="$(mktemp)" || { printf 'error: cannot create a temporary file for --json output; check TMPDIR\n' >&2; exit 1; }
  JSON_MODE=true
  exec 3>&1 4>&2
  exec >>"$JSON_LOG" 2>&1
  trap json_emit EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
}

# Gives the real stdout and stderr back, for example before an exec.
json_pause() {
  [[ "$JSON_MODE" == true ]] || return 0
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    printf '%s\n' "$line" >&4
  done < "$JSON_LOG"
  rm -f "$JSON_LOG"
  exec 1>&3 2>&4
  trap - EXIT
}

json_resume() {
  [[ "$JSON_MODE" == true ]] || return 0
  JSON_LOG="$(mktemp)" || { printf 'error: cannot create a temporary file for --json output; check TMPDIR\n' >&2; exit 1; }
  exec >>"$JSON_LOG" 2>&1
  trap json_emit EXIT
}

# shellcheck disable=SC2317,SC2329  # runs as the EXIT trap
json_emit() {
  local rc=$? line msg errors="" ok=false name command body="$JSON_BODY"
  trap - EXIT
  exec 1>&3 2>&4 3>&- 4>&-
  if [[ -s "$JSON_LOG" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      printf '%s\n' "$line" >&2
      case "$line" in
        "error: "*) msg="${line#error: }" ;;
        *" update: error: "*) msg="${line#* update: error: }" ;;
        *) continue ;;
      esac
      json_q "$msg"
      errors+="${errors:+, }$REPLY"
    done < "$JSON_LOG"
  fi
  rm -f "$JSON_LOG"
  if (( rc == 0 )); then
    ok=true
  elif [[ -z "$errors" ]]; then
    json_q "${JSON_FALLBACK_ERROR:-install.sh exited with status $rc}"
    errors="$REPLY"
  fi
  for name in "${JSON_LIST_ORDER[@]}"; do
    json_q "$name"
    body+="${body:+, }$REPLY: [${JSON_LISTS[$name]}]"
  done
  if [[ -n "$JSON_COMMAND" ]]; then json_q "$JSON_COMMAND"; command="$REPLY"; else command=null; fi
  printf '{"ok": %s, "errors": [%s], "command": %s%s}\n' "$ok" "$errors" "$command" "${body:+, $body}"
  exit "$rc"
}

# ── Hashing ───────────────────────────────────────────────────────────
hash_tool() {
  if command -v sha256sum &>/dev/null; then
    sha256sum | cut -d' ' -f1
  elif command -v shasum &>/dev/null; then
    shasum -a 256 | cut -d' ' -f1
  else
    printf 'error: no SHA-256 tool found: install sha256sum or shasum and rerun\n' >&2
    return 1
  fi
}

skill_hash() {
  local dir="$1"
  # No -L: symlinks under skills/ are listed but not followed, so a malicious
  # symlink committed to a skill dir cannot leak external file contents into
  # the lock-file hash or into install reads.
  LC_ALL=C find "$dir" -type f -print0 | LC_ALL=C sort -z | xargs -0 cat 2>/dev/null | hash_tool
}

# Source digests are computed once per run and shared by staging checks and locks.
declare -A SOURCE_DIGESTS=()

cache_source_digest() {
  [[ -n "${SOURCE_DIGESTS[$1]:-}" ]] && return 0
  SOURCE_DIGESTS[$1]="$(skill_hash "$SKILLS_SRC/$1")" && [[ -n "${SOURCE_DIGESTS[$1]}" ]]
}

# Tree digest v2, one line per path: sorted relative paths with entry type,
# owner exec bit, content hash, and symlink target, so renames and link-target
# changes count (skill_hash misses both). A path that is itself a symlink
# prints link:<hash of target>; a missing path prints -, an unreadable one !.
tree_digests() {
  python3 -I - "$@" <<'PY'
import hashlib
import os
import stat
import sys


def raise_error(error):
    raise error


def file_hash(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest().encode()


def tree(root):
    info = os.lstat(root)
    if stat.S_ISLNK(info.st_mode):
        return "link:" + hashlib.sha256(os.fsencode(os.readlink(root))).hexdigest()
    if not stat.S_ISDIR(info.st_mode):
        return "other:" + oct(stat.S_IFMT(info.st_mode))
    rows = []
    for directory, dirs, files in os.walk(root, followlinks=False, onerror=raise_error):
        for name in dirs + files:
            path = os.path.join(directory, name)
            rel = os.fsencode(os.path.relpath(path, root))
            mode = os.lstat(path).st_mode
            if stat.S_ISLNK(mode):
                row = [b"l", rel, os.fsencode(os.readlink(path))]
            elif stat.S_ISDIR(mode):
                row = [b"d", rel]
            elif stat.S_ISREG(mode):
                row = [b"f", rel, b"x" if mode & 0o100 else b"-", file_hash(path)]
            else:
                row = [b"o", rel, oct(stat.S_IFMT(mode)).encode()]
            rows.append((rel, row))
    digest = hashlib.sha256(b"skills-tree-v2\n")
    for _, row in sorted(rows):
        for field in row:
            digest.update(b"%d:" % len(field) + field)
    return digest.hexdigest()


for path in sys.argv[1:]:
    try:
        os.lstat(path)
    except FileNotFoundError:
        print("-")
        continue
    except OSError:
        pass
    try:
        print(tree(path))
    except OSError as error:
        print(f"error: cannot hash {path}: {error.strerror}", file=sys.stderr)
        print("!")
PY
}

# ── Internal skill detection ──────────────────────────────────────────
# Frontmatter is parsed once per run; per-skill python forks made installs slow.
declare -A SKILL_INTERNAL=()
declare -A SKILL_DEPRECATED=()

load_skill_metadata() {
  local rows line dir
  rows="$(python3 -I "$FRONTMATTER_PY" batch "$SKILLS_SRC")" || return 1
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    dir="${line%%$'\t'*}"
    SKILL_DEPRECATED[$dir]="${line##*$'\t'}"
    line="${line%$'\t'*}"
    SKILL_INTERNAL[$dir]="${line##*$'\t'}"
  done <<< "$rows"
}

is_internal() {
  local skill_dir="${1%/}"
  [[ -f "$skill_dir/SKILL.md" ]] || return 1
  [[ "${SKILL_INTERNAL[${skill_dir##*/}]:-}" == "true" ]]
}

is_deprecated() {
  local skill_dir="${1%/}"
  [[ -f "$skill_dir/SKILL.md" ]] || return 1
  [[ "${SKILL_DEPRECATED[${skill_dir##*/}]:-}" == "true" ]]
}

declare -A MIGRATION_ACTIONS=()
declare -A MIGRATION_REPLACEMENTS=()

load_migrations() {
  [[ -f "$MIGRATIONS_FILE" ]] || return 0
  local rows old action replacement
  if ! rows="$(python3 -I - "$MIGRATIONS_FILE" <<'PY'
import json
import re
import sys

name = re.compile(r"^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$")
try:
    payload = json.load(open(sys.argv[1], encoding="utf-8"))
    skills = payload["skills"]
    transition = payload["transition"]
    expected_transition = {"release", "published_at", "minimum_days", "placeholder_releases"}
    if payload.get("version") != 1 or not isinstance(skills, dict) or not isinstance(transition, dict):
        raise ValueError("expected version 1, transition object, and skills object")
    if set(transition) != expected_transition:
        raise ValueError("unexpected transition fields")
    for old, entry in sorted(skills.items()):
        action = entry["action"]
        replacement = entry["replacement"]
        if not isinstance(old, str) or not name.fullmatch(old):
            raise ValueError(f"invalid skill name: {old!r}")
        if action not in {"rename", "merge", "remove"}:
            raise ValueError(f"invalid action for {old}")
        if action == "remove":
            if replacement is not None:
                raise ValueError(f"remove action has replacement for {old}")
            replacement = ""
        elif not isinstance(replacement, str) or not name.fullmatch(replacement):
            raise ValueError(f"invalid replacement for {old}")
        print(f"{old}\t{action}\t{replacement}")
except (OSError, ValueError, KeyError, TypeError, json.JSONDecodeError) as error:
    print(f"error: invalid migrations manifest: {error}", file=sys.stderr)
    sys.exit(1)
PY
  )"; then
    return 1
  fi
  while IFS=$'\t' read -r old action replacement; do
    [[ -n "$old" ]] || continue
    MIGRATION_ACTIONS["$old"]="$action"
    MIGRATION_REPLACEMENTS["$old"]="$replacement"
  done <<< "$rows"
}

# ── Backup ────────────────────────────────────────────────────────────
backup_base_for() {
  local dest_dir="$1"
  if [[ -n "${SKILLS_BACKUP_DIR:-}" ]]; then
    printf '%s/%s-%s\n' "$SKILLS_BACKUP_DIR" "$(basename "$dest_dir")" "$(readlink -f "$dest_dir" | hash_tool | cut -c1-12)"
  else
    printf '%s/.skills-backups/%s\n' "$(dirname "$dest_dir")" "$(basename "$dest_dir")"
  fi
}

backup_skill() {
  local skill="$1" dest_dir="$2" purpose="${3:-replace}"
  local backup_base
  backup_base="$(backup_base_for "$dest_dir")"
  [[ "$purpose" != prune ]] || backup_base+="/.pruned"
  fault_hit backup "$skill" && return 1
  local ts
  ts="$(date +%Y%m%d-%H%M%S)"
  local dest n=0 prev
  mkdir -p "$backup_base/$skill" || return 1
  # Number past the highest backup from this second: pruning frees low numbers,
  # and reusing one would sort the new backup first and prune it.
  for prev in "$backup_base/$skill/$ts-"[0-9][0-9]; do
    [[ -d "$prev" ]] || continue
    prev="${prev##*-}"
    (( 10#$prev < n )) || n=$(( 10#$prev + 1 ))
  done
  (( n < 100 )) || return 1
  until dest="$backup_base/$skill/$ts-$(printf %02d "$n")"; mkdir "$dest" 2>/dev/null; do
    (( ++n < 100 )) || return 1
  done

  if [[ -L "$dest_dir/$skill" ]]; then
    cp -P "$dest_dir/$skill" "$dest/" || return 1
  else
    # -R -P keeps a nested symlink a link; BSD cp follows it with -r.
    cp -R -P "$dest_dir/$skill/." "$dest/" || return 1
  fi

  # Prune old backups, keep last 3. The names are timestamps and a glob
  # expands sorted, so the oldest come first.
  local entry
  local -a backups=()
  for entry in "$backup_base/$skill"/*; do
    if [[ -d "$entry" && ! -L "$entry" ]]; then
      backups+=("$entry")
    fi
  done
  if (( ${#backups[@]} > 3 )); then
    rm -rf -- "${backups[@]:0:${#backups[@]}-3}"
  fi
}

migrate_legacy_backups() {
  local dest_dir="$1"
  local legacy_dir="$dest_dir/.backups"
  [[ -d "$legacy_dir" || -L "$legacy_dir" ]] || return 0

  local backup_base ts dest n=0
  backup_base="$(backup_base_for "$dest_dir")"
  ts="$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$backup_base/.legacy" || return 1
  until dest="$backup_base/.legacy/$ts-$(printf %02d "$n")"; mkdir "$dest" 2>/dev/null; do
    (( ++n < 100 )) || return 1
  done
  if [[ -L "$legacy_dir" ]]; then
    rmdir "$dest" && mv "$legacy_dir" "$dest" || return 1
    [[ -L "$dest" ]] || { printf '  [!] legacy .backups link landed inside %s\n' "$dest"; return 1; }
  else
    find "$legacy_dir" -mindepth 1 -maxdepth 1 -exec mv {} "$dest/" \;
    rmdir "$legacy_dir" || return 1
  fi
  printf '  [>] legacy .backups moved to %s\n' "$dest"
}

# ── Lock file ─────────────────────────────────────────────────────────
backup_unverified_lock() {
  local lock_dir="$1"
  local lock_file="$lock_dir/.skills-lock.json"
  local backup_base
  backup_base="$(backup_base_for "$lock_dir")"

  python3 -I - "$lock_file" "$lock_dir" "$backup_base" <<'PY'
from datetime import datetime, timezone
from pathlib import Path
import shutil
import sys

lock_file = Path(sys.argv[1])
destination = Path(sys.argv[2]).resolve(strict=True)
backup_base = Path(sys.argv[3]).resolve(strict=False)
try:
    backup_base.relative_to(destination)
except ValueError:
    pass
else:
    raise SystemExit("error: refusing to back up a lock inside the destination; move the lock out of the destination and rerun")
stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
backup = backup_base / ".unverified-locks" / f"{stamp}.skills-lock.json"
suffix = 1
while backup.exists():
    suffix += 1
    backup = backup_base / ".unverified-locks" / f"{stamp}-{suffix}.skills-lock.json"
backup.parent.mkdir(parents=True, exist_ok=True)
shutil.copy2(lock_file, backup)
lock_file.unlink()
print(backup)
PY
}

ensure_lock_source() {
  local lock_dir="$1"
  local lock_file="$lock_dir/.skills-lock.json"
  [[ -f "$lock_file" ]] || return 0
  if python3 -I - "$lock_file" "$SKILLS_SRC" <<'PY'
import json
from pathlib import Path
import sys

lock_path = Path(sys.argv[1])
source = Path(sys.argv[2]).resolve(strict=True)
try:
    lock = json.loads(lock_path.read_text(encoding="utf-8"))
    lock_source = Path(lock["source"]).resolve(strict=True)
    if lock.get("version") != 1 or not isinstance(lock.get("skills"), dict) or lock_source != source:
        raise ValueError("version, source, or skills is incompatible")
except (OSError, ValueError, KeyError, TypeError, json.JSONDecodeError) as error:
    sys.exit(1)
PY
  then
    return 0
  fi
  local backup
  backup="$(backup_unverified_lock "$lock_dir")" || return 1
  printf '  [>] unverified lock backed up to %s; creating a fresh lock\n' "$backup"
}

# Skills whose lock records the last successful write_lock published.
LOCK_PUBLISHED=()

write_lock() {
  local lock_dir="$1" force="$2"
  shift 2
  local skills=("$@")
  local lock_file="$lock_dir/.skills-lock.json"
  local now
  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  LOCK_PUBLISHED=()

  local candidates=() hashes=() paths=() trees=() updates=() out i
  for skill in "${skills[@]}"; do
    local target="$lock_dir/$skill"
    [[ -L "$target" ]] && target="$(readlink -f "$target" 2>/dev/null || true)"
    [[ -d "$target" ]] || continue
    local source_target="$SKILLS_SRC/$skill"
    [[ -d "$source_target" ]] || continue
    local target_hash
    target_hash="$(skill_hash "$target")"
    cache_source_digest "$skill" || continue
    [[ -n "$target_hash" && "$target_hash" == "${SOURCE_DIGESTS[$skill]}" ]] || continue
    candidates+=("$skill")
    hashes+=("$target_hash")
    paths+=("$target" "$source_target")
  done
  if (( ${#candidates[@]} > 0 )); then
    out="$(tree_digests "${paths[@]}")" || return 1
    mapfile -t trees <<< "$out"
  fi
  # A candidate is only published when the v2 tree digests agree too: a
  # v1-equal but v2-differing tree (a rename or a symlink-target-only change,
  # which the v1 content hash misses) is skipped entirely, not published
  # without a tree entry, so its existing lock record is never touched.
  for i in "${!candidates[@]}"; do
    if [[ "${trees[2*i]:-}" =~ ^[0-9a-f]{64}$ && "${trees[2*i]}" == "${trees[2*i+1]:-}" ]]; then
      updates+=("${candidates[i]}=${hashes[i]}=${trees[2*i]}")
    fi
  done

  # Records keep their v1 shape for --check and the migration helper. The v2
  # tree digest lives in `trees`, bound to the record's v1 hash so an entry a
  # v1-only writer left stale stops matching instead of vouching for it.
  out="$(python3 -I - "$lock_file" "$SKILLS_SRC" "$now" "$force" "${updates[@]}" <<'PY'
import json
import os
import pathlib
import re
import sys
import tempfile

lock_path = pathlib.Path(sys.argv[1])
source = pathlib.Path(sys.argv[2]).resolve(strict=True)
updated_at = sys.argv[3]
force = sys.argv[4] == "true"
name = re.compile(r"^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$")
skills = {}
trees = {}
existing = None
if lock_path.exists():
    try:
        existing = json.loads(lock_path.read_text(encoding="utf-8"))
        existing_source = pathlib.Path(existing["source"]).resolve(strict=True)
        if existing.get("version") != 1 or not isinstance(existing.get("skills"), dict) or existing_source != source:
            raise ValueError("version, source, or skills is incompatible")
        skills = dict(existing["skills"])
        if isinstance(existing.get("trees"), dict):
            trees = dict(existing["trees"])
    except (OSError, ValueError, KeyError, TypeError, json.JSONDecodeError) as error:
        raise SystemExit(f"error: refusing to update unverified lock {lock_path}: {error}; inspect it or rerun with --force")
published = []
for item in sys.argv[5:]:
    skill, digest, tree = item.split("=", 2)
    if not name.fullmatch(skill):
        continue
    previous = skills.get(skill)
    if previous is None or (isinstance(previous, dict) and previous.get("provenance") == "source-equal-v1") \
            or (force and isinstance(previous, str)):
        skills[skill] = {"hash": digest, "provenance": "source-equal-v1"}
    elif isinstance(previous, str):
        skills[skill] = digest
    else:
        continue
    # Only a record this run wrote is published: publish_lock drops the install
    # record of every published skill.
    published.append(skill)
    if tree == "-":
        trees.pop(skill, None)
    else:
        trees[skill] = {"hash_version": 2, "hash": digest, "digest": tree}
skills = dict(sorted(skills.items()))
trees = {skill: trees[skill] for skill in sorted(trees) if skill in skills}
if existing is not None and existing.get("source") == str(source) and existing["skills"] == skills \
        and existing.get("trees", {}) == trees:
    print("\n".join(published))
    sys.exit(0)
payload = {
    "version": 1,
    "updated_at": updated_at,
    "source": str(source),
    "skills": skills,
}
if trees:
    payload["trees"] = trees
if existing is not None and "opencode_permissions" in existing:
    payload["opencode_permissions"] = existing["opencode_permissions"]
# Unique temp name: concurrent runs must not share one.
fd, temp = tempfile.mkstemp(dir=lock_path.parent, prefix=f".{lock_path.name}.", suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(json.dumps(payload, indent=2) + "\n")
    mask = os.umask(0)
    os.umask(mask)
    os.chmod(temp, 0o666 & ~mask)
    if "lock" in os.environ.get("SKILLS_INSTALL_FAULT", "").split(","):
        raise OSError("injected fault: lock")
    os.replace(temp, lock_path)
except BaseException as error:
    try:
        os.unlink(temp)
    except OSError:
        pass
    raise SystemExit(f"error: could not write {lock_path}: {error}")
print("\n".join(published))
PY
  )" || return 1
  [[ -z "$out" ]] || mapfile -t LOCK_PUBLISHED <<< "$out"
}

# Print NUL-separated skill/hash pairs from a lock file in one python run, only
# for skills whose record carries a hash. The lock is loaded once; one that
# cannot be read, is not JSON, or has no "skills" object fails with one error.
read_lock_hashes() {
  local lock_file="$1"
  shift
  [[ -f "$lock_file" ]] || return 0
  python3 -I - "$lock_file" "$@" <<'PY'
import json
import sys

try:
    with open(sys.argv[1], encoding="utf-8") as handle:
        lock = json.load(handle)
except (OSError, ValueError) as error:
    sys.exit(f"error: cannot read lock file {sys.argv[1]}: {error}; fix or delete it and rerun install.sh")
skills = lock.get("skills") if isinstance(lock, dict) else None
if not isinstance(skills, dict):
    sys.exit(f'error: lock file {sys.argv[1]} has no "skills" object; fix or delete it and rerun install.sh')
out = sys.stdout.buffer
for skill in sys.argv[2:]:
    value = skills.get(skill)
    if isinstance(value, dict):
        value = value.get("hash")
    if isinstance(value, str) and value.rstrip("\n"):
        out.write(skill.encode() + b"\0" + value.rstrip("\n").encode("utf-8", "surrogateescape") + b"\0")
PY
}

# ── Install helpers ───────────────────────────────────────────────────
validate_skill_name() {
  [[ "$1" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]
}

# ── Installer lock ────────────────────────────────────────────────────
# Runs that change files hold an exclusive flock on fd 9 until the process
# exits; an exec'd child inherits the descriptor and with it the lock.
INSTALL_LOCK_FD=9
INSTALL_LOCK_HELD=false

install_lock_dir() {
  local base="${XDG_STATE_HOME:-}"
  [[ "$base" == /* ]] || base="$HOME/.local/state"
  printf '%s/iuliandita-skills\n' "$base"
}

# Pass "required" to exit 10 without flock and 7 when the lock cannot be opened;
# $2 overrides the wait in seconds. Taking the lock twice would reopen fd 9 and
# drop it, so a second call is a no-op.
acquire_install_lock() {
  local dir wait="${2:-${SKILLS_LOCK_WAIT:-30}}"
  local required="${1:-}"
  dir="$(install_lock_dir)"
  [[ "$INSTALL_LOCK_HELD" == "false" ]] || return 0
  if ! command -v flock >/dev/null 2>&1; then
    if [[ "$required" == "required" ]]; then
      printf 'error: flock (util-linux) is required for --save, --update, and --migrate --apply; install it and rerun\n' >&2
      exit 10
    fi
    printf 'warning: flock not found; concurrent installer runs are not excluded\n' >&2
    return 0
  fi
  if [[ ! "$wait" =~ ^[0-9]+$ ]]; then
    printf 'error: SKILLS_LOCK_WAIT must be a whole number of seconds: %s\n' "$wait" >&2
    exit 1
  fi
  if ! mkdir -p "$dir" || ! chmod 700 "$dir" || ! exec 9>>"$dir/install.lock"; then
    printf 'error: cannot open the installer lock in %s; check that the directory is writable\n' "$dir" >&2
    [[ "$required" == "required" ]] && exit 7
    exit 1
  fi
  # BSD-style flock (MacPorts, Homebrew) rejects -w 0; -n is the portable no-wait form.
  local -a flock_wait=(-w "$wait")
  (( wait > 0 )) || flock_wait=(-n)
  if ! flock "${flock_wait[@]}" "$INSTALL_LOCK_FD"; then
    printf 'error: another install.sh run holds %s; gave up after %ss (set SKILLS_LOCK_WAIT to wait longer)\n' \
      "$dir/install.lock" "$wait" >&2
    exit 3
  fi
  INSTALL_LOCK_HELD=true
}

# ── Replacement transactions ──────────────────────────────────────────
# Each replacement of <dest>/<skill> runs under
# <dest parent>/.skills-txn/<dest name>/<skill>/ holding `record`, `staging`
# (the new entry) and `prev` (the old entry moved aside). The area sits outside
# the discovery root and must be on the destination's filesystem: every move is
# a rename, never a copy. The record is key=value lines (phase, and before any
# move the staged digest); unknown keys survive updates. A record found when a
# new attempt starts is kept as `record.prior` and put back if the attempt does
# not land. Records are removed only after the skill's lock record is published,
# or when a rollback leaves nothing an earlier attempt wrote.
#
# Return codes of replace_entry and recover_dest: 0 ok, 1 failed and rolled
# back, 2 unresolved: evidence is kept and the caller stops using that
# destination for the rest of the run.

# Test-only fault injection. SKILLS_INSTALL_FAULT is a comma list of
# stage|backup|promote|record|cleanup|restore|rollback|lock|opencode|xdev|configswap|configswaplate, each
# optionally suffixed with :<skill>, that makes that step fail.
fault_hit() {
  local point="$1" skill="${2:-}" item
  local -a items=()
  [[ -n "${SKILLS_INSTALL_FAULT:-}" ]] || return 1
  IFS=',' read -ra items <<< "$SKILLS_INSTALL_FAULT"
  for item in "${items[@]}"; do
    if [[ "$item" == "$point" || ( -n "$skill" && "$item" == "$point:$skill" ) ]]; then
      printf '  [!] injected fault: %s\n' "$item" >&2
      return 0
    fi
  done
  return 1
}

present() {
  [[ -e "$1" || -L "$1" ]]
}

MV_NO_COPY=""

# Rename only: a move across filesystems must fail, not become copy and delete.
rename_path() {
  if [[ -z "$MV_NO_COPY" ]]; then
    MV_NO_COPY=no
    mv --help 2>/dev/null | grep -q -- '--no-copy' && MV_NO_COPY=yes
  fi
  if [[ "$MV_NO_COPY" == "yes" ]]; then
    mv --no-copy -T -- "$1" "$2"
  else
    python3 -I -c 'import os, sys; os.rename(sys.argv[1], sys.argv[2])' "$1" "$2"
  fi
}

declare -A TXN_ROOTS=()
TXN_ROOT=""

# Set TXN_ROOT for a destination; cached for the run. A destination whose
# transaction area would be on another filesystem (a mount point) is refused.
txn_root() {
  local dest_abs root
  if [[ -z "${TXN_ROOTS[$1]:-}" ]]; then
    dest_abs="$(cd "$1" && pwd -P)" || { printf '  [!] cannot resolve %s\n' "$1"; return 1; }
    root="${dest_abs%/*}/.skills-txn/${dest_abs##*/}"
    if fault_hit xdev || ! python3 -I - "$dest_abs" "$root" <<'PY'
import os
import sys

dest, path = sys.argv[1], sys.argv[2]
while not os.path.exists(path):
    path = os.path.dirname(path)
sys.exit(0 if os.stat(path).st_dev == os.stat(dest).st_dev else 1)
PY
    then
      printf '  [!] %s is on a different filesystem than %s; refusing to replace skills there\n' "$root" "$dest_abs"
      return 1
    fi
    TXN_ROOTS[$1]="$root"
  fi
  TXN_ROOT="${TXN_ROOTS[$1]}"
}

txn_write() {
  local record="$1" tmp="$1.$$"
  shift
  if printf '%s\n' "$@" > "$tmp" && mv -f "$tmp" "$record"; then
    return 0
  fi
  rm -f "$tmp"
  return 1
}

txn_field() {
  local key value
  while IFS='=' read -r key value; do
    if [[ "$key" == "$2" ]]; then
      printf '%s\n' "$value"
      return 0
    fi
  done < "$1"
  return 1
}

# Set key=value fields in a record, keeping every other line.
txn_set() {
  local record="$1" line pair done_keys=" "
  local -a lines=() out=()
  shift
  mapfile -t lines < "$record" || return 1
  for line in "${lines[@]}"; do
    for pair in "$@"; do
      if [[ "${line%%=*}" == "${pair%%=*}" ]]; then
        line="$pair"
        done_keys+="${pair%%=*} "
      fi
    done
    out+=("$line")
  done
  for pair in "$@"; do
    [[ "$done_keys" == *" ${pair%%=*} "* ]] || out+=("$pair")
  done
  txn_write "$record" "${out[@]}"
}

entry_digest() {
  if [[ -L "$1" ]]; then
    printf 'link:%s\n' "$(readlink "$1")"
  else
    skill_hash "$1"
  fi
}

txn_finalize() {
  local root txn
  txn_root "$1" || return 1
  root="$TXN_ROOT"
  txn="$root/$2"
  present "$txn" || return 0
  rm -rf "$txn/prev" "$txn/staging" && rm -f "$txn/record" "$txn/record.prior" && rm -rf "$txn" || return 1
  rmdir "$root" "${root%/*}" 2>/dev/null || true
}

STAGED_DIGEST=""

stage_entry() {
  local kind="$1" skill="$2" stage="$3"
  STAGED_DIGEST=""
  if [[ "$kind" == "link" ]]; then
    ln -s "$CANONICAL_DIR/$skill" "$stage" && ! fault_hit stage "$skill" \
      && [[ "$(readlink "$stage")" == "$CANONICAL_DIR/$skill" ]] || return 1
    STAGED_DIGEST="link:$CANONICAL_DIR/$skill"
    return 0
  fi
  mkdir "$stage" && ! fault_hit stage "$skill" && cp -R -P "$SKILLS_SRC/$skill/." "$stage/" || return 1
  STAGED_DIGEST="$(skill_hash "$stage")" || return 1
  cache_source_digest "$skill" || return 1
  [[ -n "$STAGED_DIGEST" && "$STAGED_DIGEST" == "${SOURCE_DIGESTS[$skill]}" ]]
}

# Put back what an attempt displaced: the previous entry, then an earlier record.
txn_rollback() {
  local skill="$1" work="$2" txn="$3"
  # Mark the rollback first: recovery must then treat the working copy as the old one.
  if [[ -f "$txn/record" ]] && ! txn_set "$txn/record" phase=rollingback; then
    printf '  [!] %s: could not mark record %s for rollback; left everything in place\n' "$skill" "$txn/record"
    return 2
  fi
  if present "$txn/prev"; then
    if present "$work"; then
      printf '  [!] %s: both %s and %s exist; kept both and the record\n' "$skill" "$work" "$txn/prev"
      return 2
    fi
    if fault_hit restore "$skill" || ! rename_path "$txn/prev" "$work"; then
      printf '  [!] %s: could not restore the previous copy; kept it at %s with record %s\n' \
        "$skill" "$txn/prev" "$txn/record"
      return 2
    fi
    printf '  [<] %s previous copy restored\n' "$skill"
  fi
  if present "$txn/staging" && ! rm -rf "$txn/staging"; then
    printf '  [!] %s: could not remove staging %s; kept record %s\n' "$skill" "$txn/staging" "$txn/record"
    return 2
  fi
  if fault_hit rollback "$skill"; then
    printf '  [!] %s: rollback interrupted; rerun the installer to finish it\n' "$skill"
    return 2
  fi
  if [[ -f "$txn/record.prior" ]]; then
    if ! rename_path "$txn/record.prior" "$txn/record"; then
      printf '  [!] %s: could not put back the earlier record %s\n' "$skill" "$txn/record.prior"
      return 2
    fi
    return 1
  fi
  rm -rf "$txn" || printf '  [!] %s: could not remove record %s\n' "$skill" "$txn/record"
  rmdir "${txn%/*}" "${txn%/*/*}" 2>/dev/null || true
  return 1
}

# --update sets TXN_PENDING to the source tree digest it is installing. The
# record keeps it until the lock is published, so a copy that landed before a
# failed lock write is still recognized as ours on the next run.
TXN_PENDING=""

# Stage the new entry, move the old one aside, rename the new one into place.
replace_entry() {
  local kind="$1" skill="$2" dest="$3" backup="$4"
  local work="$dest/$skill" txn
  txn_root "$dest" || return 2
  txn="$TXN_ROOT/$skill"

  if present "$txn/staging" || present "$txn/prev"; then
    printf '  [!] %s: %s holds an unfinished replacement; rerun the installer to recover it\n' "$skill" "$txn"
    return 2
  fi
  if ! mkdir -p "$txn"; then
    printf '  [!] %s: could not create %s\n' "$skill" "$txn"
    return 1
  fi
  if [[ -f "$txn/record" ]] && ! rename_path "$txn/record" "$txn/record.prior"; then
    printf '  [!] %s: could not set aside the earlier record in %s\n' "$skill" "$txn"
    return 1
  fi
  if ! txn_write "$txn/record" version=1 "skill=$skill" "target=$work" \
    "staging=$txn/staging" "backup=$txn/prev" phase=staging ${TXN_PENDING:+"pending=$TXN_PENDING"}; then
    printf '  [!] %s: could not write install record in %s\n' "$skill" "$txn"
    txn_rollback "$skill" "$work" "$txn"
    return
  fi

  if ! stage_entry "$kind" "$skill" "$txn/staging"; then
    printf '  [!] %s: staging failed; existing install left in place\n' "$skill"
    txn_rollback "$skill" "$work" "$txn"
    return
  fi
  if present "$work" && [[ "$backup" == "true" ]]; then
    if ! backup_skill "$skill" "$dest"; then
      printf '  [!] %s: backup failed; existing install left in place\n' "$skill"
      txn_rollback "$skill" "$work" "$txn"
      return
    fi
    printf '  [>] %s backed up\n' "$skill"
  fi
  local previous=""
  if present "$work" && ! previous="$(entry_digest "$work")"; then
    printf '  [!] %s: could not hash the existing install\n' "$skill"
    txn_rollback "$skill" "$work" "$txn"
    return
  fi
  if ! txn_set "$txn/record" phase=swapping "staged=$STAGED_DIGEST" "previous=$previous"; then
    printf '  [!] %s: could not update record %s\n' "$skill" "$txn/record"
    txn_rollback "$skill" "$work" "$txn"
    return
  fi
  if present "$work" && { fault_hit backup "$skill" || ! rename_path "$work" "$txn/prev"; }; then
    printf '  [!] %s: could not move the existing install aside\n' "$skill"
    txn_rollback "$skill" "$work" "$txn"
    return
  fi
  if present "$work" || fault_hit promote "$skill" || ! rename_path "$txn/staging" "$work"; then
    printf '  [!] %s: could not move the new copy into place\n' "$skill"
    txn_rollback "$skill" "$work" "$txn"
    return
  fi
  if fault_hit record "$skill" || ! txn_set "$txn/record" phase=promoted; then
    printf '  [!] %s: new copy is in place, but record %s could not be updated; rerun to reconcile\n' "$skill" "$txn/record"
    return 2
  fi
  if present "$txn/prev" && { fault_hit cleanup "$skill" || ! rm -rf "$txn/prev"; }; then
    printf '  [!] %s: new copy is in place, but %s could not be removed; rerun to reconcile\n' "$skill" "$txn/prev"
    return 2
  fi
  return 0
}

# Settle one transaction folder. Sets RECOVERY_NOTE; returns 0 or 2.
RECOVERY_NOTE=""

note() {
  RECOVERY_NOTE="${RECOVERY_NOTE:+$RECOVERY_NOTE, }$1"
}

prev_verified() {
  present "$1" && [[ -n "$2" && "$(entry_digest "$1")" == "$2" ]]
}

# Move a verified previous copy back to a missing working path.
recover_prev() {
  local skill="$1" work="$2" entry="$3" previous="$4"
  present "$entry/prev" || return 0
  if present "$work"; then
    printf '  [!] %s: both %s and %s exist; left in place\n' "$skill" "$work" "$entry/prev"
    return 1
  fi
  if ! prev_verified "$entry/prev" "$previous"; then
    printf '  [!] %s: %s does not match the digest recorded before it was moved; left in place\n' "$skill" "$entry/prev"
    return 1
  fi
  if fault_hit restore "$skill" || ! rename_path "$entry/prev" "$work"; then
    printf '  [!] %s: could not restore %s; kept it with record %s\n' "$skill" "$entry/prev" "$entry/record"
    return 1
  fi
  note "restored the previous copy"
}

# Returns 0 settled, 2 unresolved (stop the destination), or 3 when the
# working copy is someone's modification: the skill is held, evidence kept.
recover_entry() {
  local skill="$1" work="$2" entry="$3" phase staged previous current rolled_back=false verified=false
  local record="$entry/record"
  RECOVERY_NOTE=""

  if [[ ! -f "$record" ]]; then
    if [[ -f "$entry/record.prior" ]]; then
      rename_path "$entry/record.prior" "$record" || { printf '  [!] %s: could not put back %s\n' "$skill" "$entry/record.prior"; return 2; }
      note "put back the earlier record"
    elif present "$entry/prev"; then
      printf '  [!] %s: %s has no record; left in place\n' "$skill" "$entry/prev"
      return 2
    else
      rm -rf "$entry" || { printf '  [!] %s: could not remove %s\n' "$skill" "$entry"; return 2; }
      return 0
    fi
  fi
  if [[ "$(txn_field "$record" skill)" != "$skill" ]]; then
    printf '  [!] %s: record %s names another skill; left in place\n' "$skill" "$record"
    return 2
  fi
  phase="$(txn_field "$record" phase)" || phase=""
  staged="$(txn_field "$record" staged)" || staged=""
  previous="$(txn_field "$record" previous)" || previous=""

  case "$phase" in
    staging)
      # Nothing was moved yet; the working copy is the original.
      rolled_back=true
      ;;
    swapping)
      if present "$work" && ! present "$entry/staging"; then
        # The promotion rename ran. The working copy is the staged one (finish
        # the promotion), the previous one (nothing to undo), or something
        # someone changed since: that is theirs and is never moved or deleted.
        current="$(entry_digest "$work")" || current=""
        if [[ -n "$staged" && "$current" == "$staged" ]]; then
          verified=true
        elif [[ -n "$previous" && "$current" == "$previous" ]]; then
          rolled_back=true
          if present "$entry/prev"; then
            if ! prev_verified "$entry/prev" "$previous"; then
              printf '  [!] %s: %s matches the previous copy but %s does not; kept both and record %s\n' \
                "$skill" "$work" "$entry/prev" "$record"
              return 3
            fi
            rm -rf "$entry/prev" || { printf '  [!] %s: could not remove %s; kept record %s\n' "$skill" "$entry/prev" "$record"; return 2; }
          fi
          note "the previous copy is already in place"
        else
          printf '  [!] %s: %s changed after an interrupted install and matches neither the new nor the previous copy; kept it as a local modification. Evidence: record %s%s. To keep your copy, delete %s; to go back, replace %s with %s and delete %s\n' \
            "$skill" "$work" "$record" "$(present "$entry/prev" && printf ', previous copy %s' "$entry/prev")" \
            "$entry" "$work" "$entry/prev" "$entry"
          return 3
        fi
      fi
      if [[ "$verified" != "true" ]]; then
        rolled_back=true
        recover_prev "$skill" "$work" "$entry" "$previous" || return 2
      fi
      ;;
    rollingback)
      # The working copy, if present, is the restored previous copy: keep it.
      rolled_back=true
      recover_prev "$skill" "$work" "$entry" "$previous" || return 2
      note "finished an interrupted rollback"
      ;;
    promoted|recovered)
      ;;
    *)
      printf '  [!] %s: record %s has unknown phase %s; left in place\n' "$skill" "$record" "$phase"
      return 2
      ;;
  esac

  if present "$entry/staging"; then
    rm -rf "$entry/staging" || { printf '  [!] %s: could not remove %s; kept record %s\n' "$skill" "$entry/staging" "$record"; return 2; }
    note "removed leftover staging"
  fi
  if present "$entry/prev"; then
    # Only a finished promotion may drop the replaced copy.
    if [[ "$verified" != "true" && "$phase" != "promoted" ]] || ! present "$work"; then
      printf '  [!] %s: %s is still needed; left in place\n' "$skill" "$entry/prev"
      return 2
    fi
    if fault_hit cleanup "$skill" || ! rm -rf "$entry/prev"; then
      printf '  [!] %s: could not remove %s; kept record %s\n' "$skill" "$entry/prev" "$record"
      return 2
    fi
    note "removed the replaced copy"
  fi

  if [[ "$rolled_back" == "true" && -f "$entry/record.prior" ]]; then
    rename_path "$entry/record.prior" "$record" || { printf '  [!] %s: could not put back %s\n' "$skill" "$entry/record.prior"; return 2; }
    note "put back the earlier record"
  elif [[ "$rolled_back" == "true" ]]; then
    txn_set "$record" phase=recovered || { printf '  [!] %s: could not update %s\n' "$skill" "$record"; return 2; }
  elif [[ "$verified" == "true" ]]; then
    txn_set "$record" phase=promoted || { printf '  [!] %s: could not update %s\n' "$skill" "$record"; return 2; }
    note "confirmed the new copy"
  fi
  return 0
}

# Settle interrupted or failed replacements left under a destination. Skills
# whose working copy was modified after the interruption land in
# RECOVERY_HELD; callers must leave them alone.
RECOVERY_HELD=()

recovery_held() {
  [[ " ${RECOVERY_HELD[*]} " == *" $1 "* ]]
}

recover_dest() {
  local dest="$1" root entry skill rc
  RECOVERY_HELD=()
  txn_root "$dest" || return 2
  root="$TXN_ROOT"
  [[ -d "$root" ]] || return 0
  for entry in "$root"/*; do
    [[ -d "$entry" && ! -L "$entry" ]] || continue
    skill="${entry##*/}"
    if ! validate_skill_name "$skill"; then
      printf '  [!] unexpected entry %s left in place\n' "$entry"
      continue
    fi
    rc=0
    recover_entry "$skill" "$dest/$skill" "$entry" || rc=$?
    case "$rc" in
      0) ;;
      3) RECOVERY_HELD+=("$skill"); continue ;;
      *) return 2 ;;
    esac
    present "$entry" || continue
    if [[ -n "$RECOVERY_NOTE" ]]; then
      printf '  [r] %s: %s\n' "$skill" "$RECOVERY_NOTE"
    else
      printf '  [r] %s: install record kept until its lock entry is published\n' "$skill"
    fi
  done
  return 0
}

# Before a migration changes a destination: recover it, and refuse while a
# skill the migration would touch still has an install record.
guard_migration_dest() {
  local dest="$1" entry skill old
  [[ -d "$dest" ]] || return 0
  if ! recover_dest "$dest"; then
    printf '  [!] refusing to migrate %s until its install records are recovered\n' "$dest"
    return 1
  fi
  for entry in "$TXN_ROOT"/*; do
    [[ -f "$entry/record" ]] || continue
    skill="${entry##*/}"
    for old in "${!MIGRATION_ACTIONS[@]}"; do
      if [[ "$skill" == "$old" || "$skill" == "${MIGRATION_REPLACEMENTS[$old]}" ]]; then
        printf '  [!] refusing to migrate %s: %s has an unpublished install record in %s; reinstall it with --force first\n' \
          "$dest" "$skill" "$entry"
        return 1
      fi
    done
  done
}

# Write the lock, then drop the records of skills it published.
publish_lock() {
  local dest="$1" force="$2" skill status=0
  shift 2
  if ! write_lock "$dest" "$force" "$@"; then
    printf '  [!] could not write %s/.skills-lock.json; install records kept for the next run\n' "$dest"
    return 1
  fi
  for skill in "${LOCK_PUBLISHED[@]}"; do
    if ! txn_finalize "$dest" "$skill"; then
      printf '  [!] %s: could not remove its install record\n' "$skill"
      status=1
    fi
  done
  return "$status"
}

# An existing copy without --force is compared against the source with the
# same v2 tree digest --update uses (tree_digests): equal is `current` and
# stays eligible for lock publication; anything else -- a real difference or
# a digest we could not compute -- is a successful skip. install_copy signals
# a skip with rc 3 so install_into leaves it out of INSTALLED entirely: it
# never reaches write_lock, so no v1 or v2 record is written or refreshed
# for it and any existing record is left byte-identical.
DIFFER_COUNT=0

# Tree digests prefetched for the current install_into pass, keyed by path.
# Only clean 64-hex digests are kept; anything else falls back to a per-skill
# call so its error output appears where it did before.
declare -A TREE_DIGESTS=()

# Hash every existing copy in a destination and its source in one python run
# instead of one run per skill. Args: <dest_dir> <skill>...
prefetch_tree_digests() {
  local dest_dir="$1" skill out i
  shift
  local -a paths=() digests=()
  TREE_DIGESTS=()
  for skill in "$@"; do
    validate_skill_name "$skill" || continue
    [[ -d "$SKILLS_SRC/$skill" ]] || continue
    present "$dest_dir/$skill" || continue
    paths+=("$dest_dir/$skill" "$SKILLS_SRC/$skill")
  done
  (( ${#paths[@]} )) || return 0
  out="$(tree_digests "${paths[@]}" 2>/dev/null)" || return 0
  mapfile -t digests <<< "$out"
  (( ${#digests[@]} == ${#paths[@]} )) || return 0
  for i in "${!paths[@]}"; do
    [[ "${digests[i]}" =~ ^[0-9a-f]{64}$ ]] && TREE_DIGESTS[${paths[i]}]="${digests[i]}"
  done
  return 0
}

classify_installed_copy() {
  local skill="$1" work="$2" out dst_tree="" src_tree=""
  if [[ -n "${TREE_DIGESTS[$work]:-}" && -n "${TREE_DIGESTS[$SKILLS_SRC/$skill]:-}" ]]; then
    dst_tree="${TREE_DIGESTS[$work]}"
    src_tree="${TREE_DIGESTS[$SKILLS_SRC/$skill]}"
  elif out="$(tree_digests "$work" "$SKILLS_SRC/$skill")"; then
    mapfile -t out <<< "$out"
    dst_tree="${out[0]:-}"
    src_tree="${out[1]:-}"
  fi
  if [[ "$dst_tree" =~ ^[0-9a-f]{64}$ && "$dst_tree" == "$src_tree" ]]; then
    printf '  [=] %s current\n' "$skill"
    return 0
  fi
  if [[ "$dst_tree" =~ ^[0-9a-f]{64}$ && "$src_tree" =~ ^[0-9a-f]{64}$ ]]; then
    printf '  [~] %s differs from source (use --force to overwrite)\n' "$skill"
  else
    printf '  [~] %s already exists (use --force to overwrite)\n' "$skill"
  fi
  (( DIFFER_COUNT++ )) || true
  return 1
}

install_copy() {
  local skill="$1" dest_dir="$2" force="$3" no_backup="$4" backup=true

  if present "$dest_dir/$skill"; then
    if [[ "$force" != "true" ]]; then
      classify_installed_copy "$skill" "$dest_dir/$skill" && return 0
      return 3
    fi
  fi
  [[ "$no_backup" != "true" ]] || backup=false
  replace_entry copy "$skill" "$dest_dir" "$backup" || return
  printf '  [+] %s installed\n' "$skill"
}

create_link() {
  local skill="$1" tool_dir="$2" force="$3" no_backup="$4" backup=false
  local work="$tool_dir/$skill"

  if paths_match "$tool_dir" "$CANONICAL_DIR"; then
    printf '  [!] %s: %s is the canonical directory; refusing to link it onto itself\n' "$skill" "$tool_dir"
    return 1
  fi

  if [[ -L "$work" ]]; then
    if [[ "$(readlink "$work")" == "$CANONICAL_DIR/$skill" ]] || paths_match "$work" "$CANONICAL_DIR/$skill"; then
      printf '  [=] %s already linked\n' "$skill"
      return 0
    fi
    if [[ "$force" != "true" ]]; then
      printf '  [~] %s is a symlink to %s (use --force to replace it)\n' "$skill" "$(readlink "$work")"
      return 3
    fi
    [[ "$no_backup" == "true" ]] || backup=true
  fi
  if [[ -e "$work" ]]; then
    # Real directory from a previous copy install
    if [[ "$force" != "true" ]]; then
      printf '  [~] %s exists as copy (use --force to convert to symlink)\n' "$skill"
      return 3
    fi
    [[ "$no_backup" == "true" ]] || backup=true
  fi
  replace_entry link "$skill" "$tool_dir" "$backup" || return
  printf '  [+] %s linked\n' "$skill"
}

known_skill_roots() {
  local row
  printf '%s\n' "$CANONICAL_DIR" "${TOOL_PATHS[@]}" "${LEGACY_TOOL_PATHS[@]}"
  for row in "${DOCTOR_ROOTS[@]}"; do row="${row#*|}"; printf '%s\n' "${row%%|*}"; done
}

canonical_referenced() {
  local skill="$1" root link
  while IFS= read -r root; do
    paths_match "$root" "$CANONICAL_DIR" && continue
    for link in "$root"/*; do
      [[ -L "$link" ]] || continue
      if paths_match "$link" "$CANONICAL_DIR/$skill"; then return 0; fi
    done
  done < <(known_skill_roots)
  return 1
}

declare -A OPENCODE_CHECKED_LOCKS=()
sync_opencode_permissions() {
  local config_file="$1" dest_dir="$2" permission_mode="$3"
  shift 3
  local skills=("$@")
  local synced_skills=()
  local root known_roots checked_locks=""
  known_roots="$(known_skill_roots)"
  for root in "${!OPENCODE_CHECKED_LOCKS[@]}"; do checked_locks+="$root"$'\n'; done
  while IFS= read -r root; do OPENCODE_CHECKED_LOCKS[$root/.skills-lock.json]=true; done <<< "$known_roots"
  OPENCODE_CHECKED_LOCKS[$dest_dir/.skills-lock.json]=true

  for skill in "${skills[@]}"; do
    validate_skill_name "$skill" || continue
    [[ -d "$SKILLS_SRC/$skill" ]] || continue
    synced_skills+=("$skill")
  done

  if ! command -v python3 &>/dev/null; then
    printf '  [!] OpenCode permission sync failed: python3 not found\n'
    return 1
  fi

  if [[ "$permission_mode" != preview ]] && ! mkdir -p "$(dirname "$config_file")"; then
    printf '  [!] OpenCode permission sync failed: cannot create %s\n' "$(dirname "$config_file")"
    return 1
  fi

  local permission_status=0
  python3 -I - "$config_file" "$dest_dir" "$SKILLS_SRC" "$MIGRATIONS_FILE" "$permission_mode" "$known_roots" "$checked_locks" "${synced_skills[@]}" <<'PY' || permission_status=$?
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile

# Write through a symlinked config (dotfile managers) instead of replacing the link.
config_path = os.path.realpath(sys.argv[1])
destination = Path(sys.argv[2])
source = Path(sys.argv[3]).resolve(strict=True)
manifest_path, mode, root_list = sys.argv[4:7]
checked_locks = {Path(path).resolve() for path in sys.argv[7].splitlines()}
skills = sys.argv[8:]
roots = {Path(root).resolve() for root in root_list.splitlines()} | {destination.resolve()}
lock_path = destination / ".skills-lock.json"


def permission_records(lock):
    records = lock.get("opencode_permissions", {})
    if not isinstance(records, dict) or any(
        not isinstance(path, str) or not isinstance(names, list) or any(
            not isinstance(name, str) or not re.fullmatch(r"[a-z0-9](?:[a-z0-9-]*[a-z0-9])?", name)
            for name in names
        ) for path, names in records.items()
    ):
        raise ValueError("invalid OpenCode permission provenance")
    return records


lock = None
records = {}
try:
    if lock_path.exists():
        lock = json.loads(lock_path.read_text(encoding="utf-8"))
        if lock.get("version") != 1 or Path(lock["source"]).resolve(strict=True) != source:
            raise ValueError("unverified OpenCode skill lock")
        records = permission_records(lock)
except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
    if mode != "preview":
        raise
    print(f"  [!] ignoring unverifiable OpenCode skill lock in preview: {error}")
    lock, records = None, {}
owned = set(records.get(config_path, []))
if skills and lock is None:
    print("  [!] OpenCode allows added without provenance: skill lock was not published; inspect the config before retrying")

# A permission remains useful when any OpenCode discovery root contains it,
# or another installer lock bound to this config still has an installed copy.
read_roots = {Path.home() / ".agents/skills", Path.home() / ".claude/skills",
              Path.home() / ".config/opencode/skills", destination.resolve()}
installed_elsewhere = set()
all_owned = set(owned)
uncertain = False
for root in roots:
    other_path = root / ".skills-lock.json"
    if other_path == lock_path or not other_path.exists():
        continue
    try:
        other = json.loads(other_path.read_text(encoding="utf-8"))
        if other.get("version") != 1 or not isinstance(other.get("skills"), dict):
            raise ValueError("invalid skill lock")
        Path(other["source"]).resolve(strict=True)
        other_records = permission_records(other)
        if config_path in other_records:
            all_owned.update(other_records[config_path])
            installed_elsewhere.update(name for name in other["skills"] if (root / name / "SKILL.md").is_file())
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        if other_path.resolve() not in checked_locks:
            print(f"warning: cannot verify OpenCode lock {other_path}; keeping recorded OpenCode allows: {error}; "
                  f"delete {other_path} if its checkout is retired, otherwise rerun install.sh --tool opencode "
                  "from the recorded source checkout to refresh the lock", file=sys.stderr)
        uncertain = True


def still_installed(name):
    return uncertain or name in installed_elsewhere or any((root / name / "SKILL.md").is_file() for root in read_roots)


if not os.path.exists(config_path) and not skills and not owned:
    sys.exit(0)

try:
    if os.path.exists(config_path) and os.path.getsize(config_path) > 0:
        with open(config_path, encoding="utf-8") as f:
            config = json.load(f)
    else:
        config = {}

    if not isinstance(config, dict):
        raise ValueError("OpenCode config root must be a JSON object")

    # A bare allow/ask/deny is shorthand for {"*": action}.
    def as_rules(value, what):
        if value is None:
            return {}
        if isinstance(value, str) and value in {"allow", "ask", "deny"}:
            return {"*": value}
        if not isinstance(value, dict):
            raise ValueError(f"{what} must be an object or allow/ask/deny")
        return value

    permission = as_rules(config.get("permission"), "permission")
    if isinstance(config.get("permission"), str):
        permission["skill"] = dict(permission)
    config["permission"] = permission

    skill_permission = as_rules(permission.get("skill"), "permission.skill")
    permission["skill"] = skill_permission
except (OSError, ValueError) as error:
    if mode != "preview":
        raise
    print(f"warning: cannot read OpenCode config {config_path}; skipping permission preview: {error}", file=sys.stderr)
    sys.exit(2)

changed = False
recorded = set(owned)
for skill in sorted(owned):
    if mode != "add-only" and not still_installed(skill):
        if skill_permission.get(skill) == "allow":
            del skill_permission[skill]
            changed = True
        recorded.discard(skill)
    elif skill_permission.get(skill) != "allow":
        recorded.discard(skill)
legacy = []
if os.path.isfile(manifest_path):
    with open(manifest_path, encoding="utf-8") as handle:
        retired = json.load(handle)["skills"]
    legacy = sorted(name for name in retired if skill_permission.get(name) == "allow" and name not in all_owned)
if mode in {"preview", "migrate"} and legacy:
    print("Legacy OpenCode allows without installer provenance: " + ", ".join(legacy))
    if mode == "migrate":
        fd, backup = tempfile.mkstemp(dir=os.path.dirname(config_path), prefix="opencode.json.", suffix=".bak")
        os.close(fd)
        shutil.copy2(config_path, backup)
        print(f"  [>] OpenCode config backed up to {backup}")
        for name in legacy:
            del skill_permission[name]
        changed = True
if mode == "preview":
    sys.exit(0)
asking = []
for skill in skills:
    current = skill_permission.get(skill)
    if current == "ask":
        asking.append(skill)
    elif current not in {"allow", "deny"}:
        skill_permission[skill] = "allow"
        recorded.add(skill)
        changed = True
if asking:
    print('  [i] OpenCode permission kept as "ask": ' + ", ".join(asking))

def write_provenance(names):
    if lock is None:
        return
    updated = dict(records)
    updated[config_path] = sorted(names)
    if lock.get("opencode_permissions") == updated:
        return
    lock["opencode_permissions"] = updated
    fd, temp = tempfile.mkstemp(dir=lock_path.parent, prefix=".permissions.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(lock, handle, indent=2)
            handle.write("\n")
        os.chmod(temp, lock_path.stat().st_mode & 0o7777)
        os.replace(temp, lock_path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)


# Publish pending adds before the config, keeping prior ownership until the
# config replacement succeeds. A failed replacement can then be retried safely.
write_provenance(owned | recorded)
if changed or (skills and not os.path.exists(config_path)):
    if os.path.exists(config_path):
        file_mode = os.stat(config_path).st_mode & 0o7777
    else:
        mask = os.umask(0)
        os.umask(mask)
        file_mode = 0o666 & ~mask
    fd, temp = tempfile.mkstemp(dir=os.path.dirname(config_path), prefix=".opencode.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(config, f, indent=2)
            f.write("\n")
        os.chmod(temp, file_mode)
        if "opencode" in os.environ.get("SKILLS_INSTALL_FAULT", "").split(","):
            print("  [!] injected fault: opencode", file=sys.stderr)
            raise OSError("injected fault")
        os.replace(temp, config_path)
    except BaseException:
        try:
            os.unlink(temp)
        except OSError:
            pass
        raise
write_provenance(recorded)

PY
  if [[ "$permission_mode" == preview && "$permission_status" == 2 ]]; then return 0; fi
  if (( permission_status != 0 )); then
    printf '  [!] OpenCode permission sync failed: could not finish syncing %s; inspect the config and lock before retrying\n' "$config_file"
    return 1
  fi

  if [[ "$permission_mode" == preview ]]; then
    printf '  [=] OpenCode permission preview complete; no changes written\n'
  else
    printf '  [=] OpenCode permissions synced\n'
  fi
}

sync_migrated_opencode_permissions() {
  local dest_dir="$1" applied_file="$2"
  local lock_file="$dest_dir/.skills-lock.json"
  local replacements=() replacement target target_hash source_hash lock_hash
  declare -A seen=()
  while IFS= read -r replacement; do
    validate_skill_name "$replacement" || continue
    [[ -e "$dest_dir/$replacement" || -L "$dest_dir/$replacement" ]] || continue
    target="$dest_dir/$replacement"
    [[ -L "$target" ]] && target="$(readlink -f "$target")"
    [[ -d "$target" ]] || continue
    target_hash="$(skill_hash "$target")"
    source_hash="$(skill_hash "$SKILLS_SRC/$replacement")"
    [[ "$target_hash" == "$source_hash" ]] || continue
    lock_hash="$(python3 -I - "$lock_file" "$replacement" "$SKILLS_SRC" <<'PY'
import json
from pathlib import Path
import sys

try:
    lock = json.load(open(sys.argv[1], encoding="utf-8"))
    record = lock["skills"].get(sys.argv[2])
    if Path(lock["source"]).resolve(strict=True) != Path(sys.argv[3]).resolve(strict=True):
        raise ValueError("foreign lock source")
    if isinstance(record, dict) and record.get("provenance") == "source-equal-v1" and isinstance(record.get("hash"), str):
        print(record["hash"])
except (OSError, ValueError, TypeError, json.JSONDecodeError):
    pass
PY
)"
    [[ "$target_hash" == "$lock_hash" ]] || continue
    [[ -n "${seen[$replacement]:-}" ]] && continue
    seen["$replacement"]=true
    replacements+=("$replacement")
  done < "$applied_file"
  sync_opencode_permissions "$OPENCODE_CONFIG_FILE" "$dest_dir" sync "${replacements[@]}"
}

# Install skills into one destination after settling leftover records. Sets
# INSTALLED to the skills now in place (new or kept) and counts failures in
# INSTALL_FAILURES. A failed rollback or recovery stops that destination only.
INSTALLED=()
INSTALL_FAILURES=0

install_into() {
  local kind="$1" dest="$2" force="$3" no_backup="$4" skill replacement rc stopped=false
  shift 4
  INSTALLED=()
  DIFFER_COUNT=0
  if ! recover_dest "$dest"; then
    stopped=true
    (( INSTALL_FAILURES++ )) || true
  fi
  if [[ "$kind" == "copy" && "$force" != "true" && "$stopped" != "true" ]]; then
    prefetch_tree_digests "$dest" "$@"
  fi
  for skill in "$@"; do
    if ! validate_skill_name "$skill"; then
      printf '  [!] Invalid skill name: %s\n' "$skill"
      (( INSTALL_FAILURES++ )) || true
      continue
    fi
    if [[ ! -d "$SKILLS_SRC/$skill" ]]; then
      printf '  [!] Unknown skill: %s\n' "$skill"
      (( INSTALL_FAILURES++ )) || true
      continue
    fi
    if [[ "$stopped" == "true" ]]; then
      printf '  [!] %s not attempted: %s needs recovery first\n' "$skill" "$dest"
      (( INSTALL_FAILURES++ )) || true
      continue
    fi
    if recovery_held "$skill"; then
      printf '  [!] %s not installed: its copy was modified after an interrupted install; resolve it as described above\n' "$skill"
      (( INSTALL_FAILURES++ )) || true
      continue
    fi
    if [[ "$kind" == "copy" ]] && is_deprecated "$SKILLS_SRC/$skill"; then
      replacement="${MIGRATION_REPLACEMENTS[$skill]:-}"
      if [[ -n "$replacement" ]]; then
        printf '  [!] %s is deprecated; use %s\n' "$skill" "$replacement"
      else
        printf '  [!] %s is deprecated and scheduled for removal\n' "$skill"
      fi
    fi
    rc=0
    if [[ "$kind" == "link" ]]; then
      create_link "$skill" "$dest" "$force" "$no_backup" || rc=$?
    else
      install_copy "$skill" "$dest" "$force" "$no_backup" || rc=$?
    fi
    case "$rc" in
      0) INSTALLED+=("$skill") ;;
      2) stopped=true; (( INSTALL_FAILURES++ )) || true ;;
      3) : ;; # a differing or unverified copy, or a link over a copy or foreign symlink: successful skip, left unpublished
      *) (( INSTALL_FAILURES++ )) || true ;;
    esac
  done
}

paths_match() {
  [[ "$(readlink -f "$1")" == "$(readlink -f "$2")" ]]
}

# ── Legacy tool dirs ──────────────────────────────────────────────────
legacy_cleanup_dir() {
  local tool="$1"
  local legacy="${LEGACY_TOOL_PATHS[$tool]:-}"
  [[ -n "$legacy" && -d "$legacy" ]] || return 1
  local env_name="${LEGACY_TOOL_ENV[$tool]}"
  [[ -z "${!env_name:-}" ]] || return 1
  printf '%s\n' "$legacy"
}

# run_migrator RECORD_DEST ARGS...: runs the migration helper. During a --json
# --migrate it also turns each report line (SKIP, DRY-RUN, APPLIED, BACKUP,
# NOOP) into a record in the "records" list.
run_migrator() {
  local record_dest="$1" out rc=0 line status text dest_json status_json text_json
  shift
  if [[ "$JSON_MODE" != true || "$JSON_RECORDING" != true ]]; then
    python3 -I "$MIGRATOR" "$@"
    return
  fi
  out="$(python3 -I "$MIGRATOR" "$@")" || rc=$?
  [[ -z "$out" ]] || printf '%s\n' "$out"
  json_q "$record_dest"; dest_json="$REPLY"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    status="${line%% *}"
    status="${status%:}"
    text="${line#"$status"}"
    text="${text#:}"
    text="${text# }"
    json_q "${status,,}"; status_json="$REPLY"
    json_q "$text"; text_json="$REPLY"
    json_push records "{\"dest\": $dest_json, \"status\": $status_json, \"text\": $text_json}"
  done <<< "$out"
  return "$rc"
}

# migrator_result STATUS DEST APPLIED_FILE: 0 when the helper succeeded, 1 after
# a reported partial apply (the helper's status 6), so the caller goes on and
# the run exits 1 at the end. Any other status removes APPLIED_FILE and ends
# the run with that status: the helper did not report what it left behind.
migrator_result() {
  (( $1 != 0 )) || return 0
  if (( $1 == 6 )); then
    printf '  [!] migration of %s is incomplete; see the SKIP lines above, then rerun\n' "$2"
    return 1
  fi
  [[ -z "$3" ]] || rm -f "$3"
  exit "$1"
}

run_legacy_cleanup() {
  local tool="$1" legacy="$2"
  shift 2
  run_migrator "$legacy" --source "$SKILLS_SRC" --legacy-dir "$legacy" \
    --new-dir "$(resolve_tool_path "$tool")" --link-root "$CANONICAL_DIR" \
    --backup-dir "$(backup_base_for "$legacy")" "$@"
}

legacy_cleanup_hint() {
  local tool="$1" legacy output count
  legacy="$(legacy_cleanup_dir "$tool")" || return 0
  output="$(run_legacy_cleanup "$tool" "$legacy")" || return 0
  count="$(grep -c '^DRY-RUN unlink ' <<< "$output" || true)"
  (( count > 0 )) || return 0
  printf '  [i] %d old link(s) in %s duplicate this install; preview cleanup with: install.sh --migrate --tool %s\n' "$count" "$legacy" "$tool"
}

# ── Doctor ────────────────────────────────────────────────────────────
doctor_selection() {
  local tool dest skill owned kind classification reason item rows
  local -a saved_tools=() roots=()
  local -A seen=()
  json_list outside_selection
  json_list legacy_permissions
  json_list unverifiable_locks
  if load_saved_config doctor-read; then
    resolve_saved_selection || printf 'warning: cannot resolve saved selection; continuing doctor\n' >&2
    IFS=',' read -ra saved_tools <<< "$SAVED_TOOLS"
    for tool in "${saved_tools[@]}"; do
      [[ "${tool_given:-false}" == false || " $* " == *" $tool "* ]] || continue
      roots+=("$(resolve_tool_path "$tool")")
      [[ "$SAVED_LINK" != true ]] || roots+=("$CANONICAL_DIR")
    done
    for dest in "${roots[@]}"; do
      [[ -d "$dest" && -z "${seen[$dest]:-}" ]] || continue
      seen[$dest]=true
      if ! owned="$(owned_lock_names "$dest" 2>/dev/null)"; then
        if [[ " $* " != *' opencode '* ]]; then
          printf 'warning: cannot verify %s/.skills-lock.json; treating copies as other\n' "$dest" >&2
        fi
        owned=""
      fi
      for skill in "$dest"/*; do
        [[ -f "$skill/SKILL.md" ]] || continue
        skill="${skill##*/}"
        [[ " ${SAVED_SELECTION[*]} " != *" $skill "* ]] || continue
        classification=other
        reason='not recorded as installer-owned'
        local prunable=false
        if [[ $'\n'"$owned"$'\n' == *$'\n'"$skill"$'\n'* ]]; then
          classification=installer-owned
          kind=copy
          if [[ "$SAVED_LINK" == true ]] && ! paths_match "$dest" "$CANONICAL_DIR"; then kind="link"; fi
          if prune_verdict "$kind" "$dest" "$skill"; then prunable=true; fi
          reason="$PRUNE_REASON"
        fi
        printf '  [i] outside saved selection: %s (%s; %s)\n' "$dest/$skill" "$classification" "$reason"
        json_q "$skill"; item="{\"name\":$REPLY"
        json_q "$dest/$skill"; item+=",\"path\":$REPLY"
        json_q "$classification"; item+=",\"ownership\":$REPLY,\"prunable\":$prunable"
        json_q "$reason"; json_push outside_selection "$item,\"reason\":$REPLY}"
      done
    done
  fi
  [[ " $* " == *' opencode '* ]] || return 0
  dest="$(resolve_tool_path opencode)"
  rows="$(python3 -I - "$OPENCODE_CONFIG_FILE" "$dest/.skills-lock.json" "$SKILLS_SRC" "$MIGRATIONS_FILE" "$(known_skill_roots)" <<'PY'
import json
from pathlib import Path
import sys

config, lock_path, source, manifest = map(Path, sys.argv[1:5])
owned = set()
locks = {Path(root) / ".skills-lock.json" for root in sys.argv[5].splitlines()} | {lock_path}
for candidate in sorted(locks):
    if not candidate.exists():
        continue
    try:
        lock = json.loads(candidate.read_text(encoding="utf-8"))
        lock_source = Path(lock["source"]).resolve(strict=True)
        if lock.get("version") != 1 or (candidate == lock_path and lock_source != source.resolve(strict=True)):
            raise ValueError("unverified lock source")
        records = lock.get("opencode_permissions", {})
        owned.update(records.get(str(config.resolve()), []))
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        remedy = (f"delete {candidate} if its checkout is retired, otherwise rerun install.sh --tool opencode "
                  "from the recorded source checkout to refresh the lock")
        print(f"warning: cannot verify OpenCode lock {candidate}; keeping recorded OpenCode allows: {error}; {remedy}", file=sys.stderr)
        print("LOCK " + json.dumps({"path": str(candidate), "reason": str(error), "remedy": remedy}))
if not config.is_file() or not manifest.is_file():
    sys.exit(0)
try:
    config_data = json.loads(config.read_text(encoding="utf-8"))
    permission = config_data.get("permission", {})
    permission = permission.get("skill", {}) if isinstance(permission, dict) else {}
    if not isinstance(permission, dict):
        sys.exit(0)
except (OSError, ValueError, AttributeError) as error:
    print(f"warning: cannot read OpenCode config {config}: {error}", file=sys.stderr)
    sys.exit(0)
for name in sorted(json.loads(manifest.read_text(encoding="utf-8"))["skills"]):
    if permission.get(name) == "allow" and name not in owned:
        print(name)
PY
)" || return 1
  local -a legacy_names=()
  while IFS= read -r skill; do
    if [[ "$skill" == 'LOCK '* ]]; then
      json_push unverifiable_locks "${skill#LOCK }"
    elif [[ -n "$skill" ]]; then
      legacy_names+=("$skill")
    fi
  done <<< "$rows"
  if (( ${#legacy_names[@]} > 0 )); then
    printf 'Legacy OpenCode allows without installer provenance (use --migrate --apply to remove):\n'
    while IFS= read -r skill; do
      printf '  %s\n' "$skill"
      json_q "$skill"; json_push legacy_permissions "$REPLY"
    done < <(printf '%s\n' "${legacy_names[@]}")
  fi
}

run_doctor() {
  local verbose="$1" tool row rows=()
  shift
  doctor_selection "$@" || printf 'warning: saved-selection inspection failed; continuing duplicate discovery\n' >&2
  for tool in "$@"; do
    for row in "${DOCTOR_ROOTS[@]}"; do
      [[ "${row%%|*}" == "$tool" ]] && rows+=("$row")
    done
  done
  local out rc=0
  out="$(python3 -I - "$verbose" "$JSON_MODE" "$(IFS=,; printf '%s' "$*")" "${rows[@]}" <<'PY'
from pathlib import Path
import json
import os
import re
import sys

verbose = sys.argv[1] == "true"
json_mode = sys.argv[2] == "true"
tools = sys.argv[3].split(",")
table = [row.split("|", 3) for row in sys.argv[4:]]


def say(*args, **kwargs):
    print(*args, file=sys.stderr if json_mode else sys.stdout, **kwargs)


YAML_ESCAPES = {"0": "\0", "a": "\a", "b": "\b", "t": "\t", "\t": "\t", "n": "\n",
                "v": "\v", "f": "\f", "r": "\r", "e": "\x1b", " ": " ", '"': '"',
                "/": "/", "\\": "\\", "N": "\x85", "_": "\xa0", "L": "\u2028",
                "P": "\u2029"}
HEX_LEN = {"x": 2, "u": 4, "U": 8}


def yaml_unescape(body):
    out, i = [], 0
    while i < len(body):
        ch = body[i]
        if ch != "\\":
            out.append(ch)
            i += 1
            continue
        code = body[i + 1]
        if code in HEX_LEN:
            digits = body[i + 2:i + 2 + HEX_LEN[code]]
            if len(digits) != HEX_LEN[code] or not re.fullmatch(r"[0-9A-Fa-f]+", digits):
                return None
            point = int(digits, 16)
            if point > 0x10FFFF or 0xD800 <= point <= 0xDFFF:
                return None
            out.append(chr(point))
            i += 2 + HEX_LEN[code]
        elif code in YAML_ESCAPES:
            out.append(YAML_ESCAPES[code])
            i += 2
        else:
            return None
    return "".join(out)


def yaml_scalar(raw):
    raw = raw.strip()
    if raw[:1] == "'":
        match = re.match(r"'((?:[^']|'')*)'\s*(?:#.*)?$", raw)
        return match.group(1).replace("''", "'") if match else None
    if raw[:1] == '"':
        match = re.match(r'"((?:[^"\\]|\\.)*)"\s*(?:#.*)?$', raw)
        return yaml_unescape(match.group(1)) if match else None
    return re.split(r"(?:^|\s)#", raw, maxsplit=1)[0].strip() or None


def frontmatter_name(skill_md):
    try:
        lines = skill_md.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return None
    if not lines or lines[0].strip() != "---":
        return None
    for line in lines[1:]:
        if line.strip() == "---":
            return None
        if line.startswith("name:"):
            return yaml_scalar(line[len("name:"):])
    return None


HOME = os.environ.get("HOME", "")


def tilde(path):
    return "~" + path[len(HOME):] if HOME and path.startswith(HOME + "/") else path


def merge(findings):
    # A dir and a name finding describe one skill only when both the identifier
    # and the full set of paths match; anything else keeps its label.
    by_key = {}
    for kind, ident, where in findings:
        by_key.setdefault((ident, tuple(sorted(where.items()))), []).append((kind, ident, where))
    merged = []
    for group in by_key.values():
        if len(group) == 2:
            merged.append((group[0][1], group[0][2]))
        else:
            merged.extend((f"{kind} {ident}", where) for kind, ident, where in group)
    return sorted(merged, key=lambda item: (item[0], sorted(item[1].values())))


say("Checking the static root table; harness config toggles are not read.")
blocking = 0
blocking_tools = 0
report = []
for tool in tools:
    say(f"\n[{tool}]")
    entry_report = {"tool": tool, "roots": [], "note": None, "blocking": [], "advisory": []}
    report.append(entry_report)
    roots = []
    seen = {}
    for _, path, group, evidence in (row for row in table if row[0] == tool):
        real = Path(path).resolve(strict=False)
        if real in seen:
            say(f"  {path}  (same directory as {seen[real]})")
            entry_report["roots"].append({"path": path, "evidence": None, "same_as": seen[real]})
            continue
        seen[real] = path
        roots.append((path, group))
        say(f"  {path}  ({evidence})")
        entry_report["roots"].append({"path": path, "evidence": evidence, "same_as": None})
    if not roots:
        say("  not in the static root table; nothing to compare")
        entry_report["note"] = "not in the static root table; nothing to compare"
        continue
    if len(roots) < 2:
        say("  single root; nothing to compare")
        entry_report["note"] = "single root; nothing to compare"
        continue
    found = {}
    for index, (path, _) in enumerate(roots):
        root = Path(path)
        if not root.is_dir():
            continue
        for entry in sorted(root.iterdir()):
            if entry.name.startswith(".") or not (entry / "SKILL.md").is_file():
                continue
            identities = [("dir", entry.name), ("name", frontmatter_name(entry / "SKILL.md"))]
            for key in identities:
                if key[1] is not None:
                    found.setdefault(key, {}).setdefault(index, str(entry))
    hard, soft = [], {}
    for key in sorted(found):
        where = found[key]
        if len(where) < 2:
            continue
        groups = {roots[index][1] for index in where}
        if len(groups) == 1 and "" not in groups:
            soft.setdefault(tuple(sorted(where)), []).append((*key, where))
        else:
            hard.append((*key, where))
    if not hard and not soft:
        say("  no duplicates")
        entry_report["note"] = "no duplicates"
        continue
    hard = merge(hard)
    if hard:
        blocking += len(hard)
        blocking_tools += 1
    for label, where in hard:
        say(f"  [!] {label}: {', '.join(where[index] for index in sorted(where))}")
        entry_report["blocking"].append({"label": label, "paths": [where[index] for index in sorted(where)]})
    for indexes in sorted(soft):
        items = merge(soft[indexes])
        where = ", ".join(tilde(roots[index][0]) for index in indexes)
        say(f"  [i] {len(items)} finding(s) across {where}; {tool} resolves these")
        entry_report["advisory"].append({
            "roots": [roots[index][0] for index in indexes],
            "labels": [label for label, _ in items],
        })
        if verbose:
            line = ""
            for label, _ in items:
                if line and len(line) + len(label) > 90:
                    say(f"      {line},")
                    line = ""
                line += f", {label}" if line else label
            say(f"      {line}")

say()
if json_mode:
    print(json.dumps({"tools": report, "blocking": blocking, "blocking_tools": blocking_tools}))
if blocking:
    say(f"{blocking} blocking finding(s) across {blocking_tools} tool(s).")
    sys.exit(1)
say("No blocking duplicates.")
PY
)" || rc=$?
  if [[ "$JSON_MODE" == true ]]; then
    if json_merge_object "$out"; then
      JSON_FALLBACK_ERROR="doctor found blocking duplicate skills; see tools[].blocking"
    else
      JSON_FALLBACK_ERROR="the doctor helper failed without a report; see the human output on stderr"
    fi
  else
    printf '%s\n' "$out"
  fi
  return "$rc"
}

# ── Detect ────────────────────────────────────────────────────────────
# Harness-owned markers: tool|binary|<name on PATH> or tool|config|<file under
# $HOME>. Only markers checked against a real install or the harness docs are
# listed; skill dirs and shared roots never count. Tools absent here print
# `nomarker`. Nothing found is ever executed.
DETECT_MARKERS=(
  "claude|binary|claude"
  "claude|config|.claude/settings.json"
  "codex|binary|codex"
  "codex|config|.codex/config.toml"
  "opencode|binary|opencode"
  "opencode|config|.config/opencode/opencode.json"
  "commandcode|binary|commandcode"
  "commandcode|config|.commandcode/settings.json"
  "hermes|binary|hermes"
  "hermes|config|.hermes/config.yaml"
  "antigravity|binary|agy"
  "antigravity|config|.gemini/antigravity-cli/settings.json"
  "kimi|binary|kimi"
  "omp|binary|omp"
  "omp|config|.omp/agent/config.yml"
)

run_detect() {
  local out rc=0
  out="$(python3 -I - "$JSON_MODE" "$HOME" "${PATH-}" "$(IFS=,; printf '%s' "${SUPPORTED_TOOLS[*]}")" "${DETECT_MARKERS[@]}" <<'PY'
import json
import os
import sys

json_mode = sys.argv[1] == "true"
home, path_env, tools = sys.argv[2], sys.argv[3], sys.argv[4].split(",")
markers = [row.split("|", 2) for row in sys.argv[5:]]


def esc(text):
    out = []
    for ch in text:
        code = ord(ch)
        if ch == "\\":
            out.append("\\\\")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\n":
            out.append("\\n")
        elif ch == ";":
            out.append("\\x3b")
        elif 0xDC80 <= code <= 0xDCFF:
            out.append(f"\\x{code - 0xDC00:02x}")
        elif code < 32 or 127 <= code < 160:
            out.append(f"\\x{code:02x}")
        else:
            out.append(ch)
    return "".join(out)


dirs = []
for entry in path_env.split(":"):
    if not os.path.isabs(entry):
        print(f"warning: detect skipped a PATH entry that is not absolute: {esc(entry) or '(empty)'}", file=sys.stderr)
    elif entry not in dirs:
        dirs.append(entry)
if not os.path.isabs(home):
    print("warning: detect skipped config markers because HOME is not absolute", file=sys.stderr)


def found(kind, value):
    if kind == "binary":
        for directory in dirs:
            path = os.path.join(directory, value)
            if os.path.isfile(path) and os.access(path, os.X_OK):
                return path
    elif kind == "config" and os.path.isabs(home):
        path = os.path.join(home, value)
        if os.path.isfile(path):
            return path
    return None


suggested = []
candidates = []
nomarker = []
for tool in tools:
    rows = [(kind, value) for name, kind, value in markers if name == tool]
    if not rows:
        nomarker.append(tool)
        if not json_mode:
            print(f"nomarker\t{tool}")
        continue
    evidence = []
    found_markers = []
    for kind, value in rows:
        path = found(kind, value)
        if path is not None:
            evidence.append(f"{kind}:{esc(path)}")
            found_markers.append({"kind": kind, "path": path})
    if evidence:
        candidates.append({"tool": tool, "evidence": found_markers})
        suggested.append(tool)
        if not json_mode:
            print(f"candidate\t{tool}\t{';'.join(evidence)}")
if json_mode:
    print(json.dumps({"candidates": candidates, "nomarker": nomarker, "suggested": suggested}))
else:
    print(f"suggested: {','.join(suggested) or 'none'}")
PY
)" || rc=$?
  if [[ "$JSON_MODE" == true ]]; then
    json_merge_object "$out" \
      || JSON_FALLBACK_ERROR="the detect helper failed without a report; see the human output on stderr"
  else
    printf '%s\n' "$out"
  fi
  return "$rc"
}

# ── Saved install config ──────────────────────────────────────────────
# install.conf holds one plain install selection plus the checkout it came
# from. It is parsed by python from a checked descriptor and handed to bash
# as NUL-separated key/value pairs; it is never sourced or evaluated.
# Exit codes: 2 invalid content or unsafe file, 7 cannot create or open.
SAVED_CONFIG_KEYS=(version tools link include_internal skills
  source_repo source_branch source_remote source_remote_url source_upstream verify_signature)

saved_config_dir() {
  local base="${XDG_CONFIG_HOME:-}"
  [[ "$base" == /* ]] || base="$HOME/.config"
  printf '%s/iuliandita-skills\n' "$base"
}

# Variables that redirect where or what a saved selection installs.
override_env_names() {
  local name
  while IFS= read -r name; do
    case "$name" in
      *_SKILLS_DIR|SKILLS_CANONICAL_DIR|SKILLS_BACKUP_DIR|OPENCODE_CONFIG_FILE|SKILLS_TOOL|SKILLS_MIGRATOR|SKILLS_MIGRATIONS_FILE) printf '%s\n' "$name" ;;
    esac
  done < <(compgen -e)
}

reject_override_env() {
  local names
  names="$(override_env_names | sort | paste -sd, -)"
  [[ -z "$names" ]] && return 0
  printf 'error: %s: %s is set; a saved install config covers only default paths; unset it or pass explicit options\n' \
    "$1" "${names//,/, }" >&2
  exit "${CONFIG_FAIL_EXIT:-2}"
}

# Set by --apply-update: once HEAD has moved, config errors exit 1 like any
# other failure after the fast-forward.
CONFIG_FAIL_EXIT=""

saved_config_py() {
  python3 -I - "$@" <<'PY'
import errno
import os
import re
import secrets
import stat
import sys

KEYS = ("version", "tools", "link", "include_internal", "skills",
        "source_repo", "source_branch", "source_remote", "source_remote_url", "source_upstream",
        "verify_signature")
# Absent in configs written before the key existed, which means off.
OPTIONAL = {"verify_signature": "false"}
TOOL = re.compile(r"[a-z][a-z0-9-]{0,31}")
REMOVED = {"gemini": "3.1.0", "gemini-cli": "3.1.0"}
SKILL = re.compile(r"[a-z0-9](?:[a-z0-9-]*[a-z0-9])?")
LIMIT = 65536
ABSENT = 20

mode, directory = sys.argv[1], sys.argv[2]
path = os.path.join(directory, "install.conf")
uid = os.getuid()


def fail(code, message):
    label = "warning: saved selection" if mode == "doctor-read" else "error: saved install config"
    print(f"{label} {path}: {message}", file=sys.stderr)
    sys.exit(code)


def controls(text):
    return any(ord(ch) < 32 or 127 <= ord(ch) < 160 for ch in text)


def check_owner(info, what):
    if info.st_uid != uid:
        fail(2, f"{what} is not owned by uid {uid}")
    if info.st_mode & 0o022:
        fail(2, f"{what} is group- or world-writable")


def faults():
    return os.environ.get("SKILLS_INSTALL_FAULT", "").split(",")


# Open the config dir relative to its parent's descriptor, refusing a symlink,
# and verify it through the descriptor that every later step uses. The parent
# may itself be a symlink (dotfile managers link ~/.config).
def open_dir(create):
    parent, name = os.path.split(directory)
    try:
        if create:
            os.makedirs(parent, exist_ok=True)
        pfd = os.open(parent, os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
    except FileNotFoundError:
        if not create:
            return None
        fail(7, f"cannot create {directory}: parent is missing")
    except OSError as error:
        fail(7, f"cannot {'create' if create else 'open'} {directory}: {error.strerror}")
    try:
        if create:
            try:
                os.mkdir(name, 0o700, dir_fd=pfd)
            except FileExistsError:
                pass
            except OSError as error:
                fail(7, f"cannot create {directory}: {error.strerror}")
        try:
            fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=pfd)
        except FileNotFoundError:
            if not create:
                return None
            fail(7, f"{directory} disappeared")
        except OSError as error:
            if error.errno in (errno.ELOOP, errno.ENOTDIR):
                fail(2, f"{directory} is a symlink or not a directory")
            fail(7, f"cannot open {directory}: {error.strerror}")
    finally:
        os.close(pfd)
    info = os.fstat(fd)
    if info.st_uid != uid:
        fail(2, f"{directory} is not owned by uid {uid}")
    if create:
        try:
            os.fchmod(fd, 0o700)
        except OSError as error:
            fail(7, f"cannot set permissions on {directory}: {error.strerror}")
    check_owner(os.fstat(fd), directory)
    return fd


def read_config(supported, aliases):
    dfd = open_dir(False)
    if dfd is None:
        sys.exit(ABSENT)
    try:
        fd = os.open("install.conf", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=dfd)
    except FileNotFoundError:
        sys.exit(ABSENT)
    except OSError as error:
        if error.errno == errno.ELOOP:
            fail(2, "is a symlink")
        fail(7, f"cannot open: {error.strerror}")
    info = os.fstat(fd)
    if not stat.S_ISREG(info.st_mode):
        fail(2, "is not a regular file")
    check_owner(info, "the file")
    chunks, size = [], 0
    while size <= LIMIT:
        chunk = os.read(fd, LIMIT + 1 - size)
        if not chunk:
            break
        chunks.append(chunk)
        size += len(chunk)
    if size > LIMIT:
        fail(2, f"is larger than {LIMIT} bytes")
    try:
        text = b"".join(chunks).decode("utf-8")
    except UnicodeDecodeError:
        fail(2, "is not valid UTF-8")
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    values = {}
    for number, line in enumerate(lines, 1):
        if controls(line):
            fail(2, f"line {number} contains a control character")
        if line == "" or line.startswith("#"):
            continue
        if "=" not in line:
            fail(2, f"line {number} is not key=value")
        key, value = line.split("=", 1)
        if key not in KEYS:
            fail(2, f"line {number} has unknown key {key!r}")
        if key in values:
            fail(2, f"line {number} repeats key {key!r}")
        values[key] = value
    missing = [key for key in KEYS if key not in values and key not in OPTIONAL]
    if missing:
        fail(2, f"missing key(s): {', '.join(missing)}")
    for key, default in OPTIONAL.items():
        values.setdefault(key, default)
    if values["version"] != "1":
        fail(2, f"unsupported version {values['version']!r}")
    for key in ("link", "include_internal", "verify_signature"):
        if values[key] not in ("true", "false"):
            fail(2, f"{key} must be true or false, not {values[key]!r}")
    tools = []
    for tool in values["tools"].split(","):
        if not TOOL.fullmatch(tool):
            fail(2, f"invalid tool name {tool!r}")
        tool = aliases.get(tool, tool)
        if tool in REMOVED:
            fail(2, f"tool {tool!r} was removed in {REMOVED[tool]}; "
                    "rerun install.sh --save with supported tools (codex uses the same ~/.agents/skills)")
        if tool not in supported:
            fail(2, f"unknown tool {tool!r}")
        if tool not in tools:
            tools.append(tool)
    values["tools"] = ",".join(tools)
    if values["skills"] not in ("all", ""):
        for skill in values["skills"].split(","):
            if not SKILL.fullmatch(skill):
                fail(2, f"invalid skill name {skill!r}")
    if not values["source_repo"].startswith("/"):
        fail(2, "source_repo must be an absolute path")
    out = sys.stdout.buffer
    for key in KEYS:
        out.write(key.encode() + b"\0" + values[key].encode() + b"\0")


def prepare():
    os.close(open_dir(True))


def swap(point):
    # Test-only: replace the validated dir with a symlink to <dir>.elsewhere.
    if point in faults():
        print(f"  [!] injected fault: {point}", file=sys.stderr)
        os.rename(directory, directory + ".moved")
        os.symlink(directory + ".elsewhere", directory)


def same_dir(dfd):
    try:
        current = os.stat(directory, follow_symlinks=False)
    except OSError:
        return False
    held = os.fstat(dfd)
    return (current.st_dev, current.st_ino) == (held.st_dev, held.st_ino)


# Every step after validation goes through dfd; the pathname is only compared
# against it so a directory swapped in meanwhile fails the save.
def write(pairs):
    body = ["# Written by install.sh --save. Plain key=value; see INSTALL.md."]
    for pair, key in zip(pairs, KEYS):
        name, value = pair.split("=", 1)
        if name != key or controls(value):
            fail(2, f"refusing to save {name}: unexpected key or control character")
        # A default is left out, so the file stays readable by an installer
        # from before the key existed.
        if OPTIONAL.get(key) != value:
            body.append(pair)
    dfd = open_dir(True)
    swap("configswap")
    temp = f".install.conf.{os.getpid()}.{secrets.token_hex(8)}.tmp"
    try:
        fd = os.open(temp, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600, dir_fd=dfd)
    except OSError as error:
        fail(7, f"cannot create a temporary file: {error.strerror}")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            os.fchmod(handle.fileno(), 0o600)
            handle.write("\n".join(body) + "\n")
            handle.flush()
            os.fsync(handle.fileno())
        if not same_dir(dfd):
            raise LookupError
        swap("configswaplate")
        os.rename(temp, "install.conf", src_dir_fd=dfd, dst_dir_fd=dfd)
        os.fsync(dfd)
    except (OSError, LookupError) as error:
        try:
            os.unlink(temp, dir_fd=dfd)
        except OSError:
            pass
        if isinstance(error, LookupError):
            fail(2, f"{directory} was replaced during the save; nothing was written")
        fail(7, f"cannot write: {error.strerror}")
    if not same_dir(dfd):
        fail(2, f"{directory} was replaced during the save; the config stayed in the directory that was checked")


if mode in {"read", "doctor-read"}:
    read_config(set(sys.argv[3].split(",")), dict(item.split("=", 1) for item in sys.argv[4].split(",")))
elif mode == "prepare":
    prepare()
elif mode == "write":
    write(sys.argv[3:])
else:
    sys.exit(f"unknown mode {mode}")
PY
}

# Load the saved config into SAVED_<KEY> variables. Returns 1 when there is
# none; exits 2 or 7 on an unsafe or invalid file.
load_saved_config() {
  local dir alias aliases="" status key i mode="${1:-read}"
  local -a fields=()
  dir="$(saved_config_dir)"
  for alias in "${!TOOL_ALIASES[@]}"; do
    aliases+="${aliases:+,}$alias=${TOOL_ALIASES[$alias]}"
  done
  # The parser's status travels as the last record.
  mapfile -d '' -t fields < <(
    rc=0
    saved_config_py "$mode" "$dir" "$(IFS=,; printf '%s' "${SUPPORTED_TOOLS[*]}")" "$aliases" || rc=$?
    printf '%s\0' "$rc"
  )
  status="${fields[-1]:-1}"
  unset 'fields[-1]'
  case "$status" in
    0) ;;
    20) return 1 ;;
    2|7) [[ "$mode" != doctor-read ]] || return 1; exit "${CONFIG_FAIL_EXIT:-$status}" ;;
    *) printf 'error: could not read the saved install config in %s\n' "$dir" >&2; exit "${CONFIG_FAIL_EXIT:-7}" ;;
  esac
  if (( ${#fields[@]} != 2 * ${#SAVED_CONFIG_KEYS[@]} )); then
    printf 'error: saved install config parser returned malformed output\n' >&2
    exit "${CONFIG_FAIL_EXIT:-2}"
  fi
  for (( i = 0; i < ${#fields[@]}; i += 2 )); do
    key="${fields[i]}"
    case "$key" in
      tools) SAVED_TOOLS="${fields[i+1]}" ;;
      link) SAVED_LINK="${fields[i+1]}" ;;
      include_internal) SAVED_INCLUDE_INTERNAL="${fields[i+1]}" ;;
      skills) SAVED_SKILLS="${fields[i+1]}" ;;
      source_repo) SAVED_SOURCE_REPO="${fields[i+1]}" ;;
      source_branch) SAVED_SOURCE_BRANCH="${fields[i+1]}" ;;
      source_remote) SAVED_SOURCE_REMOTE="${fields[i+1]}" ;;
      source_remote_url) SAVED_SOURCE_REMOTE_URL="${fields[i+1]}" ;;
      source_upstream) SAVED_SOURCE_UPSTREAM="${fields[i+1]}" ;;
      verify_signature) SAVED_VERIFY_SIGNATURE="${fields[i+1]}" ;;
      version) ;;
      *) printf 'error: saved install config parser returned unknown key %s\n' "$key" >&2; exit "${CONFIG_FAIL_EXIT:-2}" ;;
    esac
  done
  SAVED_CONFIG_PATH="$dir/install.conf"
}

git_value() {
  git -C "$SCRIPT_DIR" "$@" 2>/dev/null || true
}

# The saved source is the git checkout that holds install.sh. Vendored inside
# another repository that would be the outer one, which --update must never
# fast-forward. Outside git there is no checkout to mistake, so that passes.
reject_enclosing_repo() {
  local repo here
  command -v git >/dev/null 2>&1 || return 0
  repo="$(git_value rev-parse --show-toplevel)"
  here="$(cd "$SCRIPT_DIR" && pwd -P)"
  [[ -z "$repo" || "$repo" == "$here" ]] && return 0
  printf 'error: --save: install.sh is in %s, inside the git repository %s; a saved install config needs install.sh at the root of its own checkout or outside git\n' \
    "$here" "$repo" >&2
  exit 2
}

# Record the selection and the checkout it came from. Called under the lock
# after a successful install.
save_install_config() {
  local tools_csv="$1" link="$2" include_internal="$3" skills_csv="$4" verify="$5"
  local dir repo="" branch="" remote="" remote_url="" upstream=""
  dir="$(saved_config_dir)"
  if command -v git >/dev/null 2>&1; then
    repo="$(git_value rev-parse --show-toplevel)"
    branch="$(git_value symbolic-ref --quiet --short HEAD)"
    if [[ -n "$branch" ]]; then
      remote="$(git_value config --get "branch.$branch.remote")"
      upstream="$(git_value config --get "branch.$branch.merge")"
      [[ -z "$remote" || "$remote" == "." ]] || remote_url="$(git_value config --get "remote.$remote.url")"
    fi
  fi
  [[ -n "$repo" ]] || repo="$(cd "$SCRIPT_DIR" && pwd -P)"
  saved_config_py write "$dir" version=1 "tools=$tools_csv" "link=$link" \
    "include_internal=$include_internal" "skills=$skills_csv" "source_repo=$repo" \
    "source_branch=$branch" "source_remote=$remote" "source_remote_url=$remote_url" \
    "source_upstream=$upstream" "verify_signature=$verify" || exit "${CONFIG_FAIL_EXIT:-$?}"
  printf 'Saved install config: %s\n' "$dir/install.conf"
  json_add_str config "$dir/install.conf"
  json_add verify_signature "$verify"
  if [[ -z "$remote" || -z "$upstream" ]]; then
    printf '[i] %s has no upstream branch; upstream is saved empty, so a later --update will refuse to run\n' "$repo"
  fi
}

# ── Check mode ────────────────────────────────────────────────────────
check_updates() {
  local dest_dir="$1" include_internal="${2:-false}"
  local lock_file="$dest_dir/.skills-lock.json"

  if [[ ! -f "$lock_file" ]]; then
    printf 'error: no lock file found at %s; run install.sh first to generate one\n' "$lock_file" >&2
    exit 1
  fi

  printf 'Checking for updates...\n\n'
  json_add_str dest "$dest_dir"
  json_add_str lock "$lock_file"
  json_list skills
  json_list legacy
  JSON_FALLBACK_ERROR="some skills are outdated, not installed, or installed under a legacy name; see skills and legacy"

  local outdated=0 current=0 missing=0 legacy=0 tmp i state jname
  local -a checked=() pairs=()
  local -A lock_hashes=()
  for skill in "${ALL_SKILLS[@]}"; do
    [[ -d "$SKILLS_SRC/$skill" ]] || continue
    is_deprecated "$SKILLS_SRC/$skill" && continue
    checked+=("$skill")
  done
  # One python run reads every lock hash instead of one per skill.
  tmp="$(mktemp)"
  if ! read_lock_hashes "$lock_file" "${checked[@]}" > "$tmp"; then
    rm -f "$tmp"
    exit 1
  fi
  mapfile -d '' -t pairs < "$tmp"
  rm -f "$tmp"
  for (( i = 0; i + 1 < ${#pairs[@]}; i += 2 )); do
    lock_hashes[${pairs[i]}]="${pairs[i+1]}"
  done

  for skill in "${checked[@]}"; do
    local src_hash installed_hash
    src_hash="$(skill_hash "$SKILLS_SRC/$skill")"
    installed_hash="${lock_hashes[$skill]:-}"

    # Opt-in skills are only expected when requested; a default install leaves them out.
    if [[ -z "$installed_hash" && "$include_internal" != true ]] && is_internal "$SKILLS_SRC/$skill"; then
      continue
    fi
    if [[ -z "$installed_hash" ]]; then
      printf '  [?] %-24s not installed\n' "$skill"
      (( missing++ )) || true
      state="not-installed"
    elif [[ "$src_hash" != "$installed_hash" ]]; then
      printf '  [!] %-24s outdated\n' "$skill"
      (( outdated++ )) || true
      state="outdated"
    else
      printf '  [=] %-24s current\n' "$skill"
      (( current++ )) || true
      state="current"
    fi
    if [[ "$JSON_MODE" == true ]]; then
      json_q "$skill"; jname="$REPLY"
      json_q "$state"
      json_push skills "{\"name\": $jname, \"state\": $REPLY}"
    fi
  done

  local old
  for old in "${!MIGRATION_ACTIONS[@]}"; do
    if [[ -d "$dest_dir/$old" || -L "$dest_dir/$old" ]]; then
      local replacement="${MIGRATION_REPLACEMENTS[$old]}"
      if [[ -n "$replacement" ]]; then
        printf '  [!] %-24s legacy installed (%s -> %s)\n' "$old" "${MIGRATION_ACTIONS[$old]}" "$replacement"
      else
        printf '  [!] %-24s legacy installed (%s)\n' "$old" "${MIGRATION_ACTIONS[$old]}"
      fi
      (( legacy++ )) || true
      if [[ "$JSON_MODE" == true ]]; then
        json_q "$old"; jname="$REPLY"
        json_q "${MIGRATION_ACTIONS[$old]}"; state="$REPLY"
        json_q "${MIGRATION_REPLACEMENTS[$old]:-}"
        json_push legacy "{\"name\": $jname, \"action\": $state, \"replacement\": $REPLY}"
      fi
    fi
  done

  json_add summary "{\"current\": $current, \"outdated\": $outdated, \"not_installed\": $missing, \"legacy\": $legacy}"
  printf '\n%d current, %d outdated, %d not installed, %d legacy\n' "$current" "$outdated" "$missing" "$legacy"
  if (( outdated > 0 || missing > 0 || legacy > 0 )); then
    exit 1
  fi
}

# ── List mode ─────────────────────────────────────────────────────────
list_skills() {
  local dest_dir="$1"
  printf '\nAvailable skills (%d):\n\n' "${#ALL_SKILLS[@]}"
  json_add_str dest "$dest_dir"
  json_list skills
  for skill in "${ALL_SKILLS[@]}"; do
    local status=""
    if [[ -L "$dest_dir/$skill" ]]; then
      status="linked"
    elif [[ -d "$dest_dir/$skill" ]]; then
      status="installed"
    fi
    if [[ "$JSON_MODE" == true ]]; then
      local deprecated=false
      is_deprecated "$SKILLS_SRC/$skill" && deprecated=true
      json_q "$skill"; local jname="$REPLY"
      json_q "${status:-available}"
      json_push skills "{\"name\": $jname, \"status\": $REPLY, \"deprecated\": $deprecated}"
    fi
    if is_deprecated "$SKILLS_SRC/$skill"; then
      if [[ -n "$status" ]]; then
        printf '  %-24s [deprecated, %s]\n' "$skill" "$status"
      else
        printf '  %-24s [deprecated]\n' "$skill"
      fi
    elif [[ -n "$status" ]]; then
      printf '  %-24s [%s]\n' "$skill" "$status"
    else
      printf '  %-24s\n' "$skill"
    fi
  done
  printf '\n'
}

# ── Update ────────────────────────────────────────────────────────────
# --update checks the saved checkout, fast-forwards it to its saved upstream
# pinned by SHA, and execs the updated install.sh with the internal
# --apply-update, which inherits the lock on fd 9 and reconciles the saved
# selection. Exit codes (INSTALL.md, "Scheduled updates"): before HEAD moves
# 2 config, 3 lock, 4 source check, 5 fetch or fast-forward, 7 local state,
# 9 signature check, 10 missing tool; after it 1 failure, 6 skipped skills,
# 8 exec failure.

# True when $2 is the name of a remote with a URL in checkout $1. Anything else
# is an address, and git config can rewrite even a short one to a URL with a
# token. Git also takes a name as an address when its URL is empty.
named_remote() {
  [[ "$2" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ && -n "$(ugit -C "$1" config --get "remote.$2.url" || true)" ]]
}

# A remote's name as is, an address only as a placeholder.
remote_label() {
  if [[ -z "$2" ]] || named_remote "$1" "$2"; then
    printf '%s' "$2"
  else
    printf '<address>'
  fi
}

# True when $1 is a full ref name, which cannot hold a URL.
full_ref() {
  [[ "$1" == refs/* ]] && ugit check-ref-format "$1"
}

ref_label() {
  if [[ -z "$1" ]] || full_ref "$1"; then
    printf '%s' "$1"
  else
    printf '<not a full ref name>'
  fi
}

ulog() {
  printf '%s update: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"
}

update_fail() {
  local code="$1"
  shift
  printf '%s update: error: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2
  exit "$code"
}

# Prompts must fail instead of waiting for a terminal no one is watching. A
# user-set ssh command is kept and must itself be non-interactive.
harden_git() {
  export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=false SSH_ASKPASS=false SSH_ASKPASS_REQUIRE=never GCM_INTERACTIVE=never
  if [[ -z "${GIT_SSH_COMMAND:-}" && -z "${GIT_SSH:-}" ]] \
    && ! ugit -C "$1" config --get core.sshCommand >/dev/null 2>&1; then
    export GIT_SSH_COMMAND="ssh -o BatchMode=yes"
  fi
}

# Git for the update paths, without fd 9: a daemon git starts (fsmonitor, auto
# gc or maintenance) must not keep holding the installer lock. Its stderr can
# show the remote URL, and a URL can carry a token, so it is dropped.
ugit() {
  git "$@" 2>/dev/null 9>&-
}

# Known reasons for the git messages on stdin. Only the labels below are
# printed, never text from the messages: they can show the remote URL, its user
# or its path in any form. The labels are in English, so git runs with
# LANGUAGE=C where this reads its messages; LC_ALL=C would also change the
# character set of the user's checkout filters.
git_reasons() {
  local -x LC_ALL=C
  local text label found=""
  text="$(tr -d '\000')"
  text="${text,,}"
  # Git puts the URL or the filter's name inside these messages.
  [[ "$text" != *"repository '"*"' not found"* ]] || text+=" repository not found"
  [[ "$text" != *"smudge filter "*" failed"* ]] || text+=" checkout filter failed"
  for label in "authentication failed" "bad index version" "cannot lock ref" "certificate" \
    "checkout filter failed" "connection closed" "connection refused" "connection reset" \
    "connection timed out" "could not connect to" "could not read password" "could not read username" \
    "could not resolve host" "couldn't find remote ref" "disk quota exceeded" \
    "does not appear to be a git repository" "early eof" "failed to connect to" \
    "host key verification failed" "hung up unexpectedly" "index file corrupt" "index file open failed" \
    "index file smaller than expected" "network is unreachable" "no route to host" \
    "no space left on device" "operation timed out" "permission denied" "read-only file system" \
    "repository not found" "unable to write new index file" "would be overwritten by merge"; do
    [[ "$text" != *"$label"* ]] || found+=", $label"
  done
  [[ ! "$text" =~ returned\ error:\ ([0-9]{3}) ]] || found+=", returned error: ${BASH_REMATCH[1]}"
  printf '%s' "${found:+: ${found#, }}"
}

# Opens a file for git's messages as $MSG_W and $MSG_R, in TMPDIR or else in
# the git directory $1. A file, because a pipe
# would wait for every process git leaves behind; unlinked, so nothing stays on
# a signal; free descriptors, because an ssh wrapper may read one the caller
# opened; >| because mktemp made the file and noclobber may be set. If it
# cannot be opened, git still runs and its messages are lost.
MSG_W=""
MSG_R=""
open_messages() {
  local dir file
  for dir in "${TMPDIR:-/tmp}" "$1"; do
    [[ -n "$dir" ]] || continue
    file="$(mktemp "$dir/skills-update.XXXXXX" 2>/dev/null)" || continue
    if { exec {MSG_W}>|"$file"; } 2>/dev/null; then
      if { exec {MSG_R}<"$file"; } 2>/dev/null; then
        rm -f "$file"
        return 0
      fi
      exec {MSG_W}>&-
    fi
    rm -f "$file"
  done
  exec {MSG_W}>/dev/null
  exec {MSG_R}</dev/null
}

close_messages() {
  exec {MSG_W}>&-
  exec {MSG_R}<&-
}

# Why git status fails in $1; ugit dropped the message.
status_reasons() {
  open_messages "$(ugit -C "$1" rev-parse --absolute-git-dir || true)"
  LANGUAGE=C git -C "$1" status --porcelain >/dev/null 2>&"$MSG_W" {MSG_W}>&- {MSG_R}<&- 9>&- || true
  git_reasons <&"$MSG_R"
  close_messages
}

UPDATE_FETCH_PID=""

update_expect_config() {
  local repo="$1" key="$2" want="$3" what="$4" value
  value="$(ugit -C "$repo" config --get "$key")" || value=""
  [[ "$value" != "$want" ]] || return 0
  if [[ "$key" == *.remote ]]; then
    value="$(remote_label "$repo" "$value")"
    want="$(remote_label "$repo" "$want")"
  else
    value="$(ref_label "$value")"
    want="$(ref_label "$want")"
  fi
  update_fail 4 "$what is '$value' but the saved config says '$want'; checkout unchanged"
}

# The saved config asked for a signature check: SHA must pass git verify-commit
# before HEAD moves. Git accepts a good signature from any key in the user's
# keyring, whatever its trust level, unless gpg.minTrustLevel asks for more.
update_verify_commit() {
  local repo="$1" sha="$2" old="$3" timeout_cmd="$4" timeout_s="$5"
  local line header="" format program default pattern rc=0
  while IFS= read -r line && [[ -n "$line" ]]; do
    case "$line" in
      "gpgsig "*|"gpgsig-sha256 "*) header="${line#* }"; break ;;
    esac
  done < <(ugit -C "$repo" cat-file commit "$sha")
  case "$header" in
    "") update_fail 9 "upstream ${sha:0:12} is not signed and the saved config requires a signature; HEAD is still ${old:0:12}; checkout unchanged" ;;
    *"BEGIN SSH SIGNATURE"*) format=ssh default=ssh-keygen ;;
    *"BEGIN SIGNED MESSAGE"*) format=x509 default=gpgsm ;;
    *) format=openpgp default=gpg ;;
  esac
  # Git fails without the verifier too, with an error that reads like a bad
  # signature; a missing tool is exit 10 like the others.
  pattern="^gpg\\.$format\\.program\$"
  [[ "$format" != openpgp ]] || pattern='^gpg\.(openpgp\.)?program$'
  program="$(ugit -C "$repo" config --type=path --get-regexp "$pattern" 2>/dev/null | tail -n 1)" || program=""
  program="${program#* }"
  [[ -n "$program" ]] || program="$default"
  command -v "$program" >/dev/null 2>&1 \
    || update_fail 10 "$program is required to check the $format signature on upstream ${sha:0:12} (the saved config requires a signature); install it and rerun; HEAD is still ${old:0:12}; checkout unchanged"
  ulog "verifying the $format signature on ${sha:0:12} (timeout ${timeout_s}s)"
  "$timeout_cmd" -k 10 "$timeout_s" git -C "$repo" verify-commit "$sha" </dev/null 9>&- || rc=$?
  case "$rc" in
    0) ulog "signature accepted on ${sha:0:12}" ;;
    124|137) update_fail 9 "the signature check on upstream ${sha:0:12} timed out after ${timeout_s}s; HEAD is still ${old:0:12}; checkout unchanged" ;;
    *) update_fail 9 "git verify-commit did not accept upstream ${sha:0:12}: no good signature from a key in your keyring (its output is above); HEAD is still ${old:0:12}; checkout unchanged" ;;
  esac
}

run_update() {
  local timeout_s="${SKILLS_UPDATE_TIMEOUT:-300}" wait="${SKILLS_LOCK_WAIT:-0}"
  local cmd repo branch status old sha head rc timeout_cmd url_key fetch_cmd reasons merge_err git_dir log
  # An inherited xtrace would print the saved remote URL.
  { set +x; } 2>/dev/null
  trap 'exit 130' INT
  trap 'exit 143' TERM
  # macOS package managers install GNU coreutils with a g prefix.
  if command -v timeout >/dev/null 2>&1; then
    timeout_cmd=timeout
  elif command -v gtimeout >/dev/null 2>&1; then
    timeout_cmd=gtimeout
  else
    update_fail 10 "timeout (GNU coreutils, gtimeout on macOS) is required for --update; install it and rerun"
  fi
  for cmd in git python3; do
    command -v "$cmd" >/dev/null 2>&1 || update_fail 10 "$cmd is required for --update; install it and rerun"
  done
  [[ "$timeout_s" =~ ^[1-9][0-9]*$ ]] || update_fail 2 "SKILLS_UPDATE_TIMEOUT must be a positive whole number of seconds: $timeout_s"
  [[ "$wait" =~ ^[0-9]+$ ]] || update_fail 2 "SKILLS_LOCK_WAIT must be a whole number of seconds: $wait"
  acquire_install_lock required "$wait"
  ulog "holding $(install_lock_dir)/install.lock"
  reject_override_env "--update"
  load_saved_config || update_fail 2 "no saved install config in $(saved_config_dir); run install.sh --save first"
  ulog "config $SAVED_CONFIG_PATH"
  json_add verify_signature "$SAVED_VERIFY_SIGNATURE"
  if [[ "$SAVED_VERIFY_SIGNATURE" == true ]]; then
    ulog "signature verification: on (git verify-commit on a fetched commit before the checkout moves)"
  else
    ulog "signature verification: off (the fetched branch head is installed as is; see INSTALL.md)"
  fi

  repo="$(ugit -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)" \
    || update_fail 4 "$SCRIPT_DIR is not a git checkout"
  [[ "$repo" == "$(cd "$SCRIPT_DIR" && pwd -P)" ]] \
    || update_fail 4 "install.sh is in $SCRIPT_DIR, not at the root of the git checkout $repo; run --update from a checkout of this repository"
  [[ "$repo" == "$SAVED_SOURCE_REPO" ]] \
    || update_fail 4 "the config was saved from $SAVED_SOURCE_REPO, not $repo; run --update from that checkout or --save again"
  if [[ -z "$SAVED_SOURCE_BRANCH" || -z "$SAVED_SOURCE_REMOTE" || "$SAVED_SOURCE_REMOTE" == "." \
    || -z "$SAVED_SOURCE_UPSTREAM" ]]; then
    update_fail 4 "the saved config has no upstream branch; run install.sh --save on a branch that tracks a remote"
  fi
  ugit check-ref-format "refs/heads/$SAVED_SOURCE_BRANCH" \
    || update_fail 4 "source_branch in the saved config is not a branch name; run install.sh --save again"
  harden_git "$repo"
  branch="$(ugit -C "$repo" symbolic-ref --quiet --short HEAD)" \
    || update_fail 4 "HEAD is detached; check out $SAVED_SOURCE_BRANCH"
  [[ "$branch" == "$SAVED_SOURCE_BRANCH" ]] \
    || update_fail 4 "on branch $branch but the saved config says $SAVED_SOURCE_BRANCH"
  update_expect_config "$repo" "branch.$branch.remote" "$SAVED_SOURCE_REMOTE" "the upstream remote"
  # Never print either URL: it can carry a token.
  url_key=""
  ! named_remote "$repo" "$SAVED_SOURCE_REMOTE" || url_key=" (git config remote.$SAVED_SOURCE_REMOTE.url)"
  [[ "$(ugit -C "$repo" config --get "remote.$SAVED_SOURCE_REMOTE.url" || true)" == "$SAVED_SOURCE_REMOTE_URL" ]] \
    || update_fail 4 "the remote URL$url_key differs from source_remote_url in the saved config; checkout unchanged"
  update_expect_config "$repo" "branch.$branch.merge" "$SAVED_SOURCE_UPSTREAM" "the upstream branch"
  status="$(ugit -C "$repo" status --porcelain --untracked-files=all)" || update_fail 4 "git status failed in $repo$(status_reasons "$repo"); run it there to see git's own message; checkout unchanged"
  [[ -z "$status" ]] || update_fail 4 "$repo has uncommitted or untracked changes; run git status -uall there to list them; checkout unchanged"
  old="$(ugit -C "$repo" rev-parse --verify HEAD)" || update_fail 4 "cannot resolve HEAD in $repo"
  ulog "source checks passed: $repo on $branch at ${old:0:12}"

  ulog "fetching $(ref_label "$SAVED_SOURCE_UPSTREAM") from $(remote_label "$repo" "$SAVED_SOURCE_REMOTE") (timeout ${timeout_s}s)"
  git_dir="$(ugit -C "$repo" rev-parse --absolute-git-dir)" || git_dir="$repo/.git"
  open_messages "$git_dir"
  # timeout puts git in its own process group, out of reach of a signal sent
  # to this shell, and a trap would only run once it exits. Waiting on it as a
  # job lets a signal end the wait and be forwarded.
  LANGUAGE=C "$timeout_cmd" -k 10 "$timeout_s" git -C "$repo" -c core.hooksPath=/dev/null fetch --quiet --no-tags \
    --no-recurse-submodules -- "$SAVED_SOURCE_REMOTE" "$SAVED_SOURCE_UPSTREAM" </dev/null 2>&"$MSG_W" {MSG_W}>&- {MSG_R}<&- 9>&- &
  UPDATE_FETCH_PID=$!
  trap 'kill -TERM "$UPDATE_FETCH_PID" 2>/dev/null || true; wait "$UPDATE_FETCH_PID" 2>/dev/null || true; exit 130' INT
  trap 'kill -TERM "$UPDATE_FETCH_PID" 2>/dev/null || true; wait "$UPDATE_FETCH_PID" 2>/dev/null || true; exit 143' TERM
  # A signal the shell ignores can still end the wait early; keep waiting
  # while the fetch runs so its exit status is the one mapped below.
  while :; do
    rc=0
    wait "$UPDATE_FETCH_PID" || rc=$?
    if (( rc <= 128 )) || ! kill -0 "$UPDATE_FETCH_PID" 2>/dev/null; then
      break
    fi
  done
  trap 'exit 130' INT
  trap 'exit 143' TERM
  reasons="$(git_reasons <&"$MSG_R")"
  close_messages
  # What is not printed, the command reads from the git config.
  # shellcheck disable=SC2016
  if named_remote "$repo" "$SAVED_SOURCE_REMOTE"; then
    printf -v fetch_cmd 'git fetch -- %q' "$SAVED_SOURCE_REMOTE"
  else
    printf -v fetch_cmd 'git fetch -- "$(git config branch.%q.remote)"' "$branch"
  fi
  # shellcheck disable=SC2016
  if full_ref "$SAVED_SOURCE_UPSTREAM"; then
    printf -v fetch_cmd '%s %q' "$fetch_cmd" "$SAVED_SOURCE_UPSTREAM"
  else
    printf -v fetch_cmd '%s "$(git config branch.%q.merge)"' "$fetch_cmd" "$branch"
  fi
  case "$rc" in
    0) ;;
    124|137) update_fail 5 "fetch timed out after ${timeout_s}s; checkout unchanged" ;;
    *) update_fail 5 "fetch failed (exit $rc$reasons); run $fetch_cmd in $repo to see git's own message; checkout unchanged" ;;
  esac
  sha="$(ugit -C "$repo" rev-parse --verify --quiet 'FETCH_HEAD^{commit}')" \
    || update_fail 5 "the fetch returned no commit for $(ref_label "$SAVED_SOURCE_UPSTREAM"); checkout unchanged"
  rc=0
  ugit -C "$repo" merge-base --is-ancestor "$old" "$sha" || rc=$?
  case "$rc" in
    0) ;;
    1) update_fail 4 "HEAD ${old:0:12} is not an ancestor of upstream ${sha:0:12} (local commits or a rewritten upstream); checkout unchanged" ;;
    *) update_fail 5 "cannot compare HEAD with upstream (exit $rc); run git fsck in $repo to check for damage; checkout unchanged" ;;
  esac

  if [[ "$old" == "$sha" ]]; then
    ulog "checkout is current at ${sha:0:12}"
  else
    [[ "$SAVED_VERIFY_SIGNATURE" != true ]] \
      || update_verify_commit "$repo" "$sha" "$old" "$timeout_cmd" "$timeout_s"
    ulog "fast-forwarding ${old:0:12}..${sha:0:12}"
    open_messages "$git_dir"
    rc=0
    LANGUAGE=C git -C "$repo" -c core.hooksPath=/dev/null merge --ff-only --quiet "$sha" \
      </dev/null >&"$MSG_W" 2>&1 {MSG_W}>&- {MSG_R}<&- 9>&- || rc=$?
    # Filters can print any bytes, and a UTF-8 tr may refuse them.
    merge_err=""
    (( rc == 0 )) || merge_err="$(LC_ALL=C tr -d '\000' <&"$MSG_R")" || merge_err=""
    close_messages
    if (( rc != 0 )); then
      reasons="$(printf '%s' "$merge_err" | git_reasons)"
      head="$(ugit -C "$repo" rev-parse --verify HEAD 2>/dev/null)" || head=""
      status="$(ugit -C "$repo" status --porcelain --untracked-files=all 2>/dev/null)" || status="unknown"
      [[ ! -e "$git_dir/index.lock" ]] \
        || reasons=": $git_dir/index.lock exists, so another git process is running or one crashed"
      # The full message can hold a URL, so it goes to a private file next to
      # the config that has the same URL. mktemp keeps it private even where a
      # default ACL overrides the umask; macOS can also add an inherited ACL.
      if [[ -z "$merge_err" || -d "$git_dir/skills-update.log" ]]; then
        log=""
      elif log="$(mktemp "$git_dir/skills-update.log.XXXXXX" 2>/dev/null)" \
        && ! { { [[ "$OSTYPE" != darwin* ]] || /bin/chmod -N "$log"; } && printf '%s\n' "$merge_err" >| "$log" && mv -f "$log" "$git_dir/skills-update.log"; } 2>/dev/null; then
        rm -f "$log"
        log=""
      fi
      if [[ -n "$log" ]]; then
        reasons+=" (git's own message is in $git_dir/skills-update.log)"
      fi
      if [[ "$head" == "$old" && -z "$status" ]]; then
        update_fail 5 "fast-forward to ${sha:0:12} failed$reasons; HEAD is still ${old:0:12} and the working tree is unchanged"
      fi
      update_fail 1 "fast-forward to ${sha:0:12} failed$reasons; HEAD is ${head:-unknown} and the working tree may hold part of the update or edits made while it ran; check git status and git diff in $repo and keep your own edits before you clean it, then rerun install.sh --update"
    fi
  fi
  head="$(ugit -C "$repo" rev-parse --verify HEAD)" || head=""
  [[ "$head" == "$sha" ]] \
    || update_fail 1 "HEAD is ${head:-unknown} after the fast-forward, not $sha; rerun install.sh --update"

  ulog "handing off to $repo/install.sh at ${sha:0:12}"
  if [[ ! -r "$repo/install.sh" ]] || ! "$BASH" -n "$repo/install.sh" 2>/dev/null; then
    update_fail 8 "$repo/install.sh at ${sha:0:12} is missing or does not parse; HEAD is at $sha; rerun install.sh --update once upstream is fixed"
  fi
  shopt -s execfail
  local -a handoff_args=()
  [[ "$JSON_MODE" != true ]] || handoff_args=(--json)
  json_pause
  exec "$BASH" "$repo/install.sh" --apply-update "$sha" "$old" "${handoff_args[@]}" || true
  json_resume
  update_fail 8 "could not start $repo/install.sh; HEAD is at $sha; rerun install.sh --update to complete the install"
}

# Per-skill lock state for one destination: "none -", "v1 -", or "v2 <digest>".
lock_tree_records() {
  python3 -I - "$@" <<'PY'
import json
import re
import sys

path, names = sys.argv[1], sys.argv[2:]
digest_re = re.compile(r"[0-9a-f]{64}")
try:
    with open(path, encoding="utf-8") as handle:
        lock = json.load(handle)
except FileNotFoundError:
    lock = {"skills": {}}
except (OSError, ValueError) as error:
    sys.exit(f"cannot read {path}: {error}")
skills = lock.get("skills")
if not isinstance(skills, dict):
    sys.exit(f"cannot read {path}: skills is not an object")
trees = lock.get("trees") if isinstance(lock.get("trees"), dict) else {}
for name in names:
    record = skills.get(name)
    if record is None:
        print("none -")
        continue
    v1 = record if isinstance(record, str) else record.get("hash") if isinstance(record, dict) else None
    entry = trees.get(name)
    if isinstance(v1, str) and isinstance(entry, dict) and entry.get("hash_version") == 2 \
            and entry.get("hash") == v1 and isinstance(entry.get("digest"), str) \
            and digest_re.fullmatch(entry["digest"]):
        print("v2", entry["digest"])
    else:
        print("v1 -")
PY
}

# Counters for one --apply-update run; UPD_INPLACE lists the skills now
# current in the destination update_dest last handled.
UPD_CHANGED=0
UPD_SKIPPED=0
UPD_FAILED=0
UPD_INPLACE=()
declare -A UPD_DEST_FAILED=()

# Resolve explicit saved names even while the source still ships old notices.
# An empty explicit selection stays empty rather than expanding back to all.
SAVED_SELECTION=()
REWRITTEN_SKILLS=""
resolve_saved_selection() {
  local skill
  local -a listed=() rewritten=()
  local -A seen=()
  SAVED_SELECTION=()
  REWRITTEN_SKILLS="$SAVED_SKILLS"
  if [[ "$SAVED_SKILLS" == all ]]; then
    mapfile -t listed < <(discover_skills "$SAVED_INCLUDE_INTERNAL")
  elif [[ -n "$SAVED_SKILLS" ]]; then
    IFS=',' read -ra listed <<< "$SAVED_SKILLS"
  fi
  for skill in "${listed[@]}"; do
    seen=()
    while [[ -n "${MIGRATION_ACTIONS[$skill]:-}" ]]; do
      [[ -z "${seen[$skill]:-}" ]] || { printf 'error: migration cycle at %s\n' "$skill" >&2; return 1; }
      seen[$skill]=true
      skill="${MIGRATION_REPLACEMENTS[$skill]:-}"
      [[ -n "$skill" ]] || break
    done
    [[ -n "$skill" ]] || continue
    [[ " ${rewritten[*]} " == *" $skill "* ]] || rewritten+=("$skill")
    if [[ ! -d "$SKILLS_SRC/$skill" ]]; then
      SAVED_SELECTION+=("$skill")
      continue
    fi
    if [[ "$SAVED_SKILLS" == all && "$SAVED_INCLUDE_INTERNAL" != true ]] && is_internal "$SKILLS_SRC/$skill"; then continue; fi
    is_deprecated "$SKILLS_SRC/$skill" && continue
    [[ " ${SAVED_SELECTION[*]} " == *" $skill "* ]] || SAVED_SELECTION+=("$skill")
  done
  if [[ "$SAVED_SKILLS" != all ]]; then
    REWRITTEN_SKILLS="$(IFS=,; printf '%s' "${rewritten[*]}")"
  fi
}

# Only this source's provenance-bearing lock records can authorize pruning.
owned_lock_names() {
  python3 -I - "$1/.skills-lock.json" "$SKILLS_SRC" <<'PY'
import json
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
if not path.exists():
    sys.exit(0)
lock = json.loads(path.read_text(encoding="utf-8"))
if lock.get("version") != 1 or Path(lock["source"]).resolve(strict=True) != Path(sys.argv[2]).resolve(strict=True):
    sys.exit(0)
for name, record in sorted(lock["skills"].items()):
    if re.fullmatch(r"[a-z0-9](?:[a-z0-9-]*[a-z0-9])?", name) and isinstance(record, dict) \
            and record.get("provenance") == "source-equal-v1":
        print(name)
PY
}

forget_lock_skills() {
  python3 -I - "$1/.skills-lock.json" "${@:2}" <<'PY'
import json
import os
from pathlib import Path
import sys
import tempfile

path = Path(sys.argv[1])
lock = json.loads(path.read_text(encoding="utf-8"))
for name in sys.argv[2:]:
    lock["skills"].pop(name, None)
    lock.get("trees", {}).pop(name, None)
fd, temp = tempfile.mkstemp(dir=path.parent, prefix=".prune.", suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        json.dump(lock, handle, indent=2)
        handle.write("\n")
    os.chmod(temp, path.stat().st_mode & 0o7777)
    os.replace(temp, path)
finally:
    if os.path.exists(temp):
        os.unlink(temp)
PY
}

# Verdict for an owned, unselected entry. Return 0 to prune, 1 to keep,
# or 2 on inspection failure; both doctor and update use the same reason.
PRUNE_REASON=""
PRUNE_ADVISORY=false
prune_verdict() {
  local kind="$1" dest="$2" skill="$3" state digest actual hint
  PRUNE_REASON=""
  PRUNE_ADVISORY=false
  state="$(lock_tree_records "$dest/.skills-lock.json" "$skill")" \
    || { PRUNE_REASON='cannot read tree record'; return 2; }
  digest="${state#* }"
  # --update refuses a destination without a usable transaction root; doctor must agree.
  if ! txn_root "$dest" >/dev/null; then
    PRUNE_REASON='cannot prepare prune transaction root'
    return 2
  fi
  if [[ -e "$TXN_ROOT/$skill/record" ]]; then
    PRUNE_REASON='pending recovery'
    PRUNE_ADVISORY=true
  elif [[ "$state" != v2\ * ]]; then
    hint="--tool ${SAVED_TOOLS:-<tools>}"
    [[ "$SAVED_LINK" != true ]] || hint+=" --link"
    PRUNE_REASON="no verified v2 tree digest; select this skill and run install.sh $hint --force $skill once to record it, then deselect it and rerun --update"
    PRUNE_ADVISORY=true
  elif [[ "$kind" == link ]] && { [[ ! -L "$dest/$skill" ]] || [[ "$(readlink "$dest/$skill")" != "$CANONICAL_DIR/$skill" ]]; }; then
    PRUNE_REASON='not a link to the canonical skill'
  elif [[ "$kind" == copy && -L "$dest/$skill" ]]; then
    PRUNE_REASON='copy replaced by a symlink'
  elif paths_match "$dest" "$CANONICAL_DIR" && canonical_referenced "$skill"; then
    PRUNE_REASON='still referenced by a tool link'
    PRUNE_ADVISORY=true
  else
    actual="$(tree_digests "$(if [[ "$kind" == link ]]; then printf '%s' "$CANONICAL_DIR/$skill"; else printf '%s' "$dest/$skill"; fi)")" \
      || { PRUNE_REASON='cannot hash prune candidate'; return 2; }
    if [[ "$actual" == "$digest" ]]; then
      PRUNE_REASON='prunable by --update'
      return 0
    fi
    PRUNE_REASON='local changes'
  fi
  return 1
}

prune_updated_dest() {
  local kind="$1" dest="$2" skill names backup rc
  names="$(owned_lock_names "$dest")" || { update_failed "$dest" 'cannot read prune ownership'; return; }
  [[ -n "$names" ]] || return 0
  backup="$(backup_base_for "$dest")/.pruned"
  if ! python3 -I -c 'from pathlib import Path; import sys
root, backup = (Path(p).resolve() for p in sys.argv[1:])
sys.exit(root == backup or root in backup.parents)' "$dest" "$backup"; then
    update_failed "$dest" 'backup directory is inside the install root; refusing to prune'
    return
  fi
  while IFS= read -r skill; do
    [[ " ${SAVED_SELECTION[*]} " != *" $skill "* ]] || continue
    if ! present "$dest/$skill"; then
      forget_lock_skills "$dest" "$skill" || update_failed "$skill" 'cannot remove stale lock record'
      continue
    fi
    rc=0
    prune_verdict "$kind" "$dest" "$skill" || rc=$?
    if (( rc == 2 )); then
      update_failed "$skill" "$PRUNE_REASON"
      continue
    elif (( rc == 0 )); then
      if ! backup_skill "$skill" "$dest" prune; then update_failed "$skill" 'prune backup failed; kept installed copy'; continue; fi
      if [[ -L "$dest/$skill" ]]; then
        rm -- "$dest/$skill" || { update_failed "$skill" 'cannot unlink prune candidate'; continue; }
      else
        rm -rf -- "${dest:?}/${skill:?}" || { update_failed "$skill" 'cannot remove prune candidate'; continue; }
      fi
      forget_lock_skills "$dest" "$skill" || { update_failed "$skill" 'cannot remove pruned lock entry'; continue; }
      printf '  [-] %s pruned from %s (backed up)\n' "$skill" "$dest"
      json_q "$skill"; local item="{\"name\":$REPLY"
      json_q "$dest/$skill"; json_push pruned "$item,\"path\":$REPLY}"
      (( UPD_CHANGED++ )) || true
      continue
    fi
    printf 'warning: kept unselected %s: %s\n' "$dest/$skill" "$PRUNE_REASON" >&2
    json_q "$skill"; local kept="{\"name\":$REPLY"
    json_q "$dest/$skill"; kept+=",\"path\":$REPLY"
    json_q "$PRUNE_REASON"; json_push prune_kept "$kept,\"reason\":$REPLY}"
    if [[ "$PRUNE_ADVISORY" != true ]]; then
      (( UPD_SKIPPED++ )) || true
    fi
  done <<< "$names"
}

update_skip() {
  printf '  [~] %s skipped: %s\n' "$1" "$2"
  (( UPD_SKIPPED++ )) || true
}

update_failed() {
  printf '  [!] %s: %s\n' "$1" "$2" >&2
  (( UPD_FAILED++ )) || true
}

# Reconcile one destination. kind=copy classifies each skill by tree digest:
# missing -> install; equal to source -> current; equal to the digest a
# pending install record or the v2 lock entry vouches for -> replace; anything
# else is kept (local change, v1-only entry, or not installed by us).
# kind=link keeps links to the canonical copy and creates missing ones.
update_dest() {
  local kind="$1" dest="$2" force_hint="$3" skill i rc root pending state recorded src dst stopped=false
  local failed_before="$UPD_FAILED"
  UPD_DEST_FAILED[$dest]=true
  shift 3
  local -a names=("$@") valid=() paths=() digests=() records=()
  local out
  UPD_INPLACE=()
  if ! mkdir -p "$dest" || ! ensure_lock_source "$dest" || ! migrate_legacy_backups "$dest"; then
    update_failed "$dest" "not attempted: cannot prepare destination"
    return 0
  fi
  if ! recover_dest "$dest"; then
    update_failed "$dest" "not attempted: destination needs recovery first"
    return 0
  fi
  root="$TXN_ROOT"

  for skill in "${names[@]}"; do
    if ! validate_skill_name "$skill" || [[ ! -d "$SKILLS_SRC/$skill" ]]; then
      update_skip "$skill" "no longer in the source; see MIGRATION.md"
      continue
    fi
    valid+=("$skill")
    paths+=("$SKILLS_SRC/$skill" "$dest/$skill")
  done
  if [[ "$kind" == "copy" && ${#valid[@]} -gt 0 ]]; then
    if ! out="$(tree_digests "${paths[@]}")" || ! mapfile -t digests <<< "$out" \
      || ! out="$(lock_tree_records "$dest/.skills-lock.json" "${valid[@]}")" || ! mapfile -t records <<< "$out"; then
      for skill in "${valid[@]}"; do update_failed "$skill" "not attempted: cannot read $dest"; done
      return 0
    fi
  fi

  for i in "${!valid[@]}"; do
    skill="${valid[i]}"
    if [[ "$stopped" == "true" ]]; then
      update_failed "$skill" "not attempted: $dest needs recovery first"
      continue
    fi
    if recovery_held "$skill"; then
      update_skip "$skill" "local changes made after an interrupted install; kept with its evidence (see above)"
      continue
    fi
    if [[ "$kind" == "link" ]]; then
      if [[ -L "$dest/$skill" && "$(readlink "$dest/$skill")" == "$CANONICAL_DIR/$skill" ]]; then
        UPD_INPLACE+=("$skill")
        continue
      fi
      if present "$dest/$skill"; then
        update_skip "$skill" "$dest/$skill is not a link to $CANONICAL_DIR/$skill; replace it with install.sh $force_hint --force $skill"
        continue
      fi
      rc=0
      replace_entry link "$skill" "$dest" false || rc=$?
    else
      src="${digests[2*i]:-}"
      dst="${digests[2*i+1]:-}"
      state="${records[i]%% *}"
      recorded="${records[i]#* }"
      pending=""
      if [[ -f "$root/$skill/record" ]]; then
        pending="$(txn_field "$root/$skill/record" pending)" || pending=""
      fi
      if [[ ! "$src" =~ ^[0-9a-f]{64}$ ]]; then
        update_failed "$skill" "cannot hash the source"
        continue
      elif [[ "$dst" == "!" ]]; then
        update_failed "$skill" "cannot hash $dest/$skill"
        continue
      elif [[ "$dst" == "$src" ]]; then
        UPD_INPLACE+=("$skill")
        continue
      elif [[ "$dst" != "-" ]] && ! [[ ( -n "$pending" && "$dst" == "$pending" ) || ( "$state" == "v2" && "$dst" == "$recorded" ) ]]; then
        case "$state" in
          v1) update_skip "$skill" "installed before tree digests and differs from the source; run install.sh $force_hint --force $skill once to reconcile" ;;
          none) update_skip "$skill" "$dest/$skill has no lock entry, so it was not installed by this installer" ;;
          *) update_skip "$skill" "local changes in $dest/$skill; keep them, or discard them with install.sh $force_hint --force $skill" ;;
        esac
        continue
      fi
      rc=0
      TXN_PENDING="$src"
      if [[ "$dst" == "-" ]]; then
        replace_entry copy "$skill" "$dest" false || rc=$?
      else
        replace_entry copy "$skill" "$dest" true || rc=$?
      fi
      TXN_PENDING=""
    fi
    case "$rc" in
      0)
        if [[ "$kind" == "link" ]]; then
          printf '  [+] %s linked\n' "$skill"
        elif [[ "$dst" == "-" ]]; then
          printf '  [+] %s installed\n' "$skill"
        else
          printf '  [^] %s updated\n' "$skill"
        fi
        UPD_INPLACE+=("$skill")
        (( UPD_CHANGED++ )) || true
        ;;
      2) stopped=true; update_failed "$skill" "replacement left unresolved; the next run recovers it" ;;
      *) update_failed "$skill" "replacement failed and was rolled back" ;;
    esac
  done
  if ! publish_lock "$dest" false "${UPD_INPLACE[@]}"; then
    printf '  [!] %s: lock not published\n' "$dest" >&2
    (( UPD_FAILED++ )) || true
  fi
  if (( UPD_FAILED == failed_before )); then unset 'UPD_DEST_FAILED[$dest]'; fi
}

run_apply_update() {
  local new="$1" old="$2" repo head status tool dest skill hint
  local -a tools=() skills=() canonical_ok=() opencode_ready=()
  local -A dest_done=()
  { set +x; } 2>/dev/null
  trap 'exit 130' INT
  trap 'exit 143' TERM
  CONFIG_FAIL_EXIT=1
  [[ "$new" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ && "$old" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] \
    || update_fail 1 "--apply-update is internal to --update"
  # The lock arrives as fd 9 from the coordinator; reopening the path would
  # take a new, unheld description, so only the inherited one is checked.
  if ! python3 -I -c 'import os, sys
a, b = os.fstat(9), os.stat(sys.argv[1])
sys.exit((a.st_dev, a.st_ino) != (b.st_dev, b.st_ino))' "$(install_lock_dir)/install.lock" 2>/dev/null \
    || ! flock -n "$INSTALL_LOCK_FD" 2>/dev/null; then
    update_fail 1 "the installer lock was not handed over on fd 9; --apply-update is internal to --update"
  fi
  INSTALL_LOCK_HELD=true
  reject_override_env "--apply-update"
  load_saved_config || update_fail 1 "the saved install config disappeared; HEAD is at $new; restore it and rerun install.sh --update"
  repo="$(ugit -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)" || repo=""
  [[ -n "$repo" && "$repo" == "$SAVED_SOURCE_REPO" ]] \
    || update_fail 1 "$SCRIPT_DIR is not the saved checkout $SAVED_SOURCE_REPO"
  head="$(ugit -C "$repo" rev-parse --verify HEAD 2>/dev/null)" || head=""
  [[ "$head" == "$new" ]] || update_fail 1 "HEAD is ${head:-unknown}, not $new; rerun install.sh --update"
  status="$(ugit -C "$repo" status --porcelain --untracked-files=all)" || update_fail 1 "git status failed in $repo$(status_reasons "$repo"); HEAD is at $new"
  [[ -z "$status" ]] || update_fail 1 "$repo changed during the update; HEAD is at $new; clean it and rerun install.sh --update"

  ulog "applying ${new:0:12} with $SAVED_CONFIG_PATH"
  load_skill_metadata || update_fail 1 "invalid skill frontmatter at $new; rerun install.sh --update after it is fixed upstream"
  mapfile -t ALL_SKILLS < <(discover_skills "$SAVED_INCLUDE_INTERNAL")
  load_migrations || update_fail 1 "invalid migrations.json at $new; rerun install.sh --update after it is fixed upstream"
  IFS=',' read -ra tools <<< "$SAVED_TOOLS"
  resolve_saved_selection || update_fail 1 'cannot resolve saved selection'
  skills=("${SAVED_SELECTION[@]}")
  json_add verify_signature "$SAVED_VERIFY_SIGNATURE"
  json_list pruned
  json_list prune_kept

  if [[ "$SAVED_LINK" == "true" ]]; then
    hint="--tool $SAVED_TOOLS --link"
    printf '[canonical] -> %s\n' "$CANONICAL_DIR"
    update_dest copy "$CANONICAL_DIR" "$hint" "${skills[@]}"
    canonical_ok=("${UPD_INPLACE[@]}")
    for tool in "${tools[@]}"; do
      dest="$(resolve_tool_path "$tool")"
      printf '[%s] -> %s\n' "$tool" "$dest"
      if paths_match "$dest" "$CANONICAL_DIR"; then
        UPD_INPLACE=("${canonical_ok[@]}")
      elif [[ -n "${dest_done[$dest]+set}" ]]; then
        read -ra UPD_INPLACE <<< "${dest_done[$dest]}"
      else
        update_dest link "$dest" "$hint" "${canonical_ok[@]}"
        dest_done[$dest]="${UPD_INPLACE[*]}"
      fi
      [[ "$tool" != opencode ]] || opencode_ready=("${UPD_INPLACE[@]}")
      legacy_cleanup_hint "$tool"
    done
  else
    for tool in "${tools[@]}"; do
      dest="$(resolve_tool_path "$tool")"
      printf '[%s] -> %s\n' "$tool" "$dest"
      if [[ -n "${dest_done[$dest]+set}" ]]; then
        read -ra UPD_INPLACE <<< "${dest_done[$dest]}"
      else
        update_dest copy "$dest" "--tool $tool" "${skills[@]}"
        dest_done[$dest]="${UPD_INPLACE[*]}"
      fi
      [[ "$tool" != opencode ]] || opencode_ready=("${UPD_INPLACE[@]}")
      legacy_cleanup_hint "$tool"
    done
  fi

  # Prune tool links before canonical copies so their recorded trees remain
  # verifiable. Leave failed destinations and their recovery evidence alone.
  local -A pruned_dest=()
  local tool_failed=false prune_failed_before
  for tool in "${tools[@]}"; do
    dest="$(resolve_tool_path "$tool")"
    [[ -z "${UPD_DEST_FAILED[$dest]:-}" ]] || tool_failed=true
  done
  for tool in "${tools[@]}"; do
    dest="$(resolve_tool_path "$tool")"
    [[ -z "${pruned_dest[$dest]:-}" ]] || continue
    pruned_dest[$dest]=true
    if [[ "$SAVED_LINK" == true ]] && paths_match "$dest" "$CANONICAL_DIR"; then continue; fi
    [[ -z "${UPD_DEST_FAILED[$dest]:-}" ]] || continue
    prune_failed_before="$UPD_FAILED"
    if txn_root "$dest"; then
      if [[ "$SAVED_LINK" == true ]]; then prune_updated_dest link "$dest"; else prune_updated_dest copy "$dest"; fi
    else
      update_failed "$dest" 'cannot prepare prune transaction root'
    fi
    if (( UPD_FAILED > prune_failed_before )); then
      UPD_DEST_FAILED[$dest]=true
      tool_failed=true
    fi
  done
  if [[ "$SAVED_LINK" == true && "$tool_failed" == false && -z "${UPD_DEST_FAILED[$CANONICAL_DIR]:-}" ]]; then
    prune_failed_before="$UPD_FAILED"
    if txn_root "$CANONICAL_DIR"; then prune_updated_dest copy "$CANONICAL_DIR"; else update_failed "$CANONICAL_DIR" 'cannot prepare prune transaction root'; fi
    if (( UPD_FAILED > prune_failed_before )); then UPD_DEST_FAILED[$CANONICAL_DIR]=true; fi
  fi
  if [[ " ${tools[*]} " == *' opencode '* ]]; then
    dest="$(resolve_tool_path opencode)"
    sync_opencode_permissions "$OPENCODE_CONFIG_FILE" "$dest" "$(if [[ -n "${UPD_DEST_FAILED[$dest]:-}" ]]; then printf add-only; else printf sync; fi)" "${opencode_ready[@]}" || (( UPD_FAILED++ )) || true
  fi

  if (( UPD_FAILED > 0 )); then
    update_fail 1 "incomplete: changed=$UPD_CHANGED skipped=$UPD_SKIPPED failed=$UPD_FAILED; HEAD is at $new; rerun install.sh --update to complete the install"
  fi
  if [[ "$REWRITTEN_SKILLS" != "$SAVED_SKILLS" ]]; then
    save_install_config "$SAVED_TOOLS" "$SAVED_LINK" "$SAVED_INCLUDE_INTERNAL" "$REWRITTEN_SKILLS" "$SAVED_VERIFY_SIGNATURE"
  fi
  json_add_str old "$old"
  json_add_str new "$new"
  json_add changed "$UPD_CHANGED"
  json_add skipped "$UPD_SKIPPED"
  if (( UPD_SKIPPED > 0 )); then
    json_add_str status partial
    JSON_FALLBACK_ERROR="the update finished but $UPD_SKIPPED skill(s) were skipped; see the human output on stderr"
    printf 'update: partial %s..%s changed=%d skipped=%d\n' "${old:0:12}" "${new:0:12}" "$UPD_CHANGED" "$UPD_SKIPPED"
    exit 6
  fi
  if [[ "$old" == "$new" && "$UPD_CHANGED" -eq 0 ]]; then
    json_add_str status current
    printf 'update: ok current\n'
  else
    json_add_str status updated
    printf 'update: ok %s..%s changed=%d skipped=0\n' "${old:0:12}" "${new:0:12}" "$UPD_CHANGED"
  fi
  exit 0
}

# ── Main ──────────────────────────────────────────────────────────────
main() {
  local json_arg json_requested=false json_rest=()
  for json_arg in "$@"; do
    if [[ "$json_arg" == "--json" ]]; then
      json_requested=true
    else
      json_rest+=("$json_arg")
    fi
  done
  if [[ "$json_requested" == "true" ]]; then
    set -- "${json_rest[@]}"
    json_begin
  fi

  local force=false no_backup=false link_mode=false
  local check_mode=false show_list=false include_internal=false migrate_mode=false apply_migration=false
  local doctor_mode=false doctor_verbose=false detect_mode=false save_mode=false verify_signature=false
  local dest_override="" tool_given=false dest_given=false saved_empty=false verify_was=false
  local tools=() skills=()
  local argc=$#

  case "${1:-}" in
    --update)
      JSON_COMMAND=update
      (( $# == 1 )) || { printf '%s\n' "error: --update accepts only --json; it takes no other options or skill names" >&2; exit 2; }
      run_update
      ;;
    --apply-update)
      JSON_COMMAND=update
      (( $# == 3 )) || { printf '%s\n' "error: --apply-update is internal to --update; run --update instead" >&2; exit 2; }
      run_apply_update "$2" "$3"
      ;;
  esac

  while (( $# > 0 )); do
    case "$1" in
      --tool|--harness)
        [[ $# -ge 2 ]] || { printf '%s\n' "error: $1 requires a value" >&2; exit 1; }
        IFS=',' read -ra _parsed <<< "$2"
        if [[ -z "$2" || "$2" == ,* || "$2" == *, || "$2" == *,,* ]]; then
          printf '%s\n' "error: $1 requires non-empty tool names" >&2; exit 1
        fi
        tools+=("${_parsed[@]}")
        tool_given=true
        shift
        ;;
      --dest)
        [[ $# -ge 2 && -n "$2" ]] || { printf '%s\n' "error: --dest requires a non-empty value" >&2; exit 1; }
        dest_override="$2"
        dest_given=true
        shift
        ;;
      --link)             link_mode=true ;;
      --list)             show_list=true ;;
      --check)            check_mode=true ;;
      --migrate)          migrate_mode=true ;;
      --apply)            apply_migration=true ;;
      --force)            force=true ;;
      --no-backup)        no_backup=true ;;
      --include-internal) include_internal=true ;;
      --doctor)           doctor_mode=true ;;
      --verbose)          doctor_verbose=true ;;
      --detect)           detect_mode=true ;;
      --save)             save_mode=true ;;
      --verify-signature) verify_signature=true ;;
      --update|--apply-update)
        printf '%s\n' "error: $1 accepts no other options or skill names" >&2; exit 2 ;;
      --help|-h)          JSON_COMMAND=help; usage; exit 0 ;;
      -*)                 printf 'error: unknown option: %s; run --help for usage\n' "$1" >&2; usage; exit 1 ;;
      *)                  skills+=("$1") ;;
    esac
    shift
  done

  if [[ "$detect_mode" == "true" ]]; then JSON_COMMAND=detect
  elif [[ "$doctor_mode" == "true" ]]; then JSON_COMMAND=doctor
  elif [[ "$show_list" == "true" ]]; then JSON_COMMAND=list
  elif [[ "$check_mode" == "true" ]]; then JSON_COMMAND=check
  elif [[ "$migrate_mode" == "true" ]]; then JSON_COMMAND=migrate
  else JSON_COMMAND=install
  fi

  if [[ "$detect_mode" == "true" ]]; then
    if [[ "$link_mode$show_list$check_mode$migrate_mode$apply_migration$force$no_backup$include_internal$doctor_mode$doctor_verbose$save_mode$verify_signature" == *true* \
      || "$dest_given$tool_given" == *true* || ${#skills[@]} -gt 0 ]]; then
      printf '%s\n' "error: --detect is read-only and accepts no other options or skill names" >&2; exit 1
    fi
    run_detect
    exit 0
  fi

  local modes=0
  [[ "$show_list" != "true" ]] || (( ++modes ))
  [[ "$check_mode" != "true" ]] || (( ++modes ))
  [[ "$migrate_mode" != "true" ]] || (( ++modes ))
  [[ "$doctor_mode" != "true" ]] || (( ++modes ))
  if (( modes > 1 )); then
    printf '%s\n' "error: --list, --check, --migrate, and --doctor cannot be combined; pass only one of them" >&2; exit 1
  fi

  if [[ "$verify_signature" == "true" && "$save_mode" != "true" ]]; then
    printf '%s\n' "error: --verify-signature is recorded by --save; pass both" >&2; exit 1
  fi

  # A saved config is used only by a bare `install.sh`; any argument ignores it.
  if [[ "$save_mode" == "true" ]]; then
    if [[ "$show_list$check_mode$migrate_mode$apply_migration$doctor_mode$doctor_verbose" == *true* ]]; then
      printf '%s\n' "error: --save applies only to installs, not to --list, --check, --migrate, or --doctor" >&2; exit 1
    fi
    if [[ "$dest_given" == "true" ]]; then
      printf '%s\n' "error: --save cannot be used with --dest; saved configs cover default paths only" >&2; exit 1
    fi
    reject_override_env "--save"
    reject_enclosing_repo
    acquire_install_lock required
    saved_config_py prepare "$(saved_config_dir)" || exit "$?"
    # Only to say so when this save turns the check off; an unreadable old
    # config is replaced as before.
    verify_was="$( (load_saved_config doctor-read 2>/dev/null && printf '%s' "$SAVED_VERIFY_SIGNATURE") || true)"
  elif (( argc == 0 )); then
    acquire_install_lock
    if load_saved_config; then
      reject_override_env "Saved install config $SAVED_CONFIG_PATH"
      printf 'Using saved install config: %s\n' "$SAVED_CONFIG_PATH"
      local checkout
      checkout="$(git_value rev-parse --show-toplevel)"
      [[ -n "$checkout" ]] || checkout="$(cd "$SCRIPT_DIR" && pwd -P)"
      if [[ "$checkout" != "$SAVED_SOURCE_REPO" ]]; then
        printf 'note: the config was saved from %s; installing from %s\n' "$SAVED_SOURCE_REPO" "$checkout" >&2
      fi
      IFS=',' read -ra tools <<< "$SAVED_TOOLS"
      link_mode="$SAVED_LINK"
      include_internal="$SAVED_INCLUDE_INTERNAL"
      [[ "$SAVED_SKILLS" == "all" ]] || IFS=',' read -ra skills <<< "$SAVED_SKILLS"
      [[ -n "$SAVED_SKILLS" ]] || saved_empty=true
    fi
  fi

  local tools_given="${#tools[@]}"
  if [[ "$doctor_mode" == "true" && "$tools_given" -eq 0 ]]; then
    local row
    for row in "${DOCTOR_ROOTS[@]}"; do
      [[ " ${tools[*]} " == *" ${row%%|*} "* ]] || tools+=("${row%%|*}")
    done
  fi

  # Default tool
  if (( ${#tools[@]} == 0 )); then
    tools=("${SKILLS_TOOL:-claude}")
  fi

  load_skill_metadata || { printf '%s\n' "error: cannot continue with invalid skill frontmatter; run scripts/lint-skills.sh" >&2; exit 1; }
  mapfile -t ALL_SKILLS < <(discover_skills "$include_internal")
  load_migrations || { printf '%s\n' "error: cannot continue with an invalid migrations.json; run scripts/check-migrations.sh" >&2; exit 1; }

  # Validate tool names
  for i in "${!tools[@]}"; do
    tools[i]="$(canonical_tool_name "${tools[i]}")"
    resolve_tool_path "${tools[i]}" > /dev/null
  done

  # Build skill list (filter internal unless --include-internal)
  local requested_skill_count="${#skills[@]}"
  if (( ${#skills[@]} == 0 )) && [[ "$saved_empty" != true ]]; then
    for skill in "${ALL_SKILLS[@]}"; do
      if [[ "$include_internal" != "true" ]] && is_internal "$SKILLS_SRC/$skill"; then
        continue
      fi
      if is_deprecated "$SKILLS_SRC/$skill"; then
        continue
      fi
      skills+=("$skill")
    done
  fi

  # Validate flag combinations
  if [[ -n "$dest_override" && ${#tools[@]} -gt 1 ]]; then
    printf '%s\n' "error: --dest cannot be used with multiple tools" >&2; exit 1
  fi
  if [[ "$link_mode" == "true" && -n "$dest_override" ]]; then
    printf '%s\n' "error: --link and --dest cannot be used together" >&2; exit 1
  fi
  if [[ "$apply_migration" == "true" && "$migrate_mode" != "true" ]]; then
    printf '%s\n' "error: --apply requires --migrate" >&2; exit 1
  fi
  if [[ "$migrate_mode" == "true" && "$requested_skill_count" -gt 0 ]]; then
    printf '%s\n' "error: --migrate does not accept skill names; it uses migrations.json" >&2; exit 1
  fi
  if [[ "$migrate_mode" == "true" && ( "$force" == "true" || "$no_backup" == "true" ) ]]; then
    printf '%s\n' "error: --force and --no-backup cannot be used with --migrate" >&2; exit 1
  fi
  if [[ "$doctor_verbose" == "true" && "$doctor_mode" != "true" ]]; then
    printf '%s\n' "error: --verbose requires --doctor" >&2; exit 1
  fi
  if [[ "$doctor_mode" == "true" ]]; then
    if [[ "$link_mode$show_list$check_mode$migrate_mode$apply_migration$force$no_backup$include_internal" == *true* \
      || -n "$dest_override" || "$requested_skill_count" -gt 0 ]]; then
      printf '%s\n' "error: --doctor is read-only and accepts only --tool and --verbose" >&2; exit 1
    fi
    run_doctor "$doctor_verbose" "${tools[@]}"
    exit 0
  fi

  # Resolve primary destination (for --list, --check)
  local primary_dest
  if [[ -n "$dest_override" ]]; then
    primary_dest="$dest_override"
  elif [[ "$link_mode" == "true" ]]; then
    primary_dest="$CANONICAL_DIR"
  else
    primary_dest="$(resolve_tool_path "${tools[0]}")"
  fi

  # ── List ────────────────────────────────────────────────────────────
  if [[ "$show_list" == "true" ]]; then
    list_skills "$primary_dest"
    exit 0
  fi

  # ── Check ───────────────────────────────────────────────────────────
  if [[ "$check_mode" == "true" ]]; then
    check_updates "$primary_dest" "$include_internal"
    exit 0
  fi

  # Migration recovery rewrites install records, so apply never runs unlocked.
  if [[ "$migrate_mode" == "true" && "$apply_migration" == "true" ]]; then
    acquire_install_lock required
  elif [[ "$migrate_mode" != "true" ]]; then
    acquire_install_lock
  fi

  # ── Migration ──────────────────────────────────────────────────────
  if [[ "$migrate_mode" == "true" ]]; then
    command -v python3 >/dev/null || { printf '%s\n' "error: migration requires python3; install it and rerun" >&2; exit 1; }
    [[ -f "$MIGRATOR" ]] || { printf 'error: migration helper is unavailable: %s\n' "$MIGRATOR" >&2; exit 1; }
    local migration_args=(--manifest "$MIGRATIONS_FILE" --source "$SKILLS_SRC") sync_failed=0 refused=0 partial=0 helper_rc
    if [[ "$apply_migration" == "true" ]]; then
      migration_args+=(--apply)
      printf 'Applying recorded legacy-skill migration. Backups are always retained.\n\n'
    else
      printf 'Previewing recorded legacy-skill migration. Re-run with --apply to change files.\n\n'
    fi
    if [[ "$JSON_MODE" == true ]]; then
      JSON_RECORDING=true
      json_add apply "$apply_migration"
      json_strings "${tools[@]}"; json_add tools "$REPLY"
      json_list records
      JSON_FALLBACK_ERROR="the migration did not finish cleanly; see records and the human output on stderr"
    fi
    if [[ "$link_mode" == "true" ]]; then
      local canonical_applied="" canonical_args=()
      if [[ "$apply_migration" == "true" && " ${tools[*]} " == *" opencode "* ]] \
        && paths_match "$(resolve_tool_path opencode)" "$CANONICAL_DIR"; then
        canonical_applied="$(mktemp)"
        canonical_args=(--applied-file "$canonical_applied")
      fi
      if [[ "$apply_migration" == "true" ]] && ! guard_migration_dest "$CANONICAL_DIR"; then
        refused=1
      else
        helper_rc=0
        run_migrator "$CANONICAL_DIR" "${migration_args[@]}" --dest "$CANONICAL_DIR" --backup-dir "$(backup_base_for "$CANONICAL_DIR")" --protected-root "$CANONICAL_DIR" --preserve-shared-canonical "${canonical_args[@]}" || helper_rc=$?
        migrator_result "$helper_rc" "$CANONICAL_DIR" "$canonical_applied" || partial=1
      fi
      if [[ -n "$canonical_applied" && "$refused" == 0 ]]; then
        sync_migrated_opencode_permissions "$CANONICAL_DIR" "$canonical_applied" || sync_failed=1
      fi
      [[ -z "$canonical_applied" ]] || rm -f "$canonical_applied"
      local -A migrated_destinations=()
      for tool in "${tools[@]}"; do
        local tool_dir
        tool_dir="$(resolve_tool_path "$tool")"
        paths_match "$tool_dir" "$CANONICAL_DIR" && continue
        [[ -n "${migrated_destinations[$tool_dir]:-}" ]] && continue
        migrated_destinations["$tool_dir"]=true
        if [[ "$apply_migration" == "true" ]] && ! guard_migration_dest "$tool_dir"; then
          refused=1
          continue
        fi
        local applied_file=""
        local applied_args=()
        if [[ "$apply_migration" == "true" && "$tool" == "opencode" ]]; then
          applied_file="$(mktemp)"
          applied_args=(--applied-file "$applied_file")
        fi
        helper_rc=0
        run_migrator "$tool_dir" "${migration_args[@]}" --dest "$tool_dir" --backup-dir "$(backup_base_for "$tool_dir")" --protected-root "$CANONICAL_DIR" --link-root "$CANONICAL_DIR" "${applied_args[@]}" || helper_rc=$?
        migrator_result "$helper_rc" "$tool_dir" "$applied_file" || partial=1
        if [[ "$apply_migration" == "true" && "$tool" == "opencode" ]]; then
          sync_migrated_opencode_permissions "$tool_dir" "$applied_file" || sync_failed=1
          rm -f "$applied_file"
        fi
      done
    else
      local -A migrated_destinations=()
      for tool in "${tools[@]}"; do
        local tool_dir
        if [[ -n "$dest_override" ]]; then
          tool_dir="$dest_override"
        else
          tool_dir="$(resolve_tool_path "$tool")"
        fi
        [[ -n "${migrated_destinations[$tool_dir]:-}" ]] && continue
        migrated_destinations["$tool_dir"]=true
        if [[ "$apply_migration" == "true" ]] && ! guard_migration_dest "$tool_dir"; then
          refused=1
          continue
        fi
        local applied_file=""
        local applied_args=()
        if [[ "$apply_migration" == "true" && "$tool" == "opencode" ]]; then
          applied_file="$(mktemp)"
          applied_args=(--applied-file "$applied_file")
        fi
        helper_rc=0
        if paths_match "$tool_dir" "$CANONICAL_DIR"; then
          run_migrator "$tool_dir" "${migration_args[@]}" --dest "$tool_dir" --backup-dir "$(backup_base_for "$tool_dir")" --protected-root "$CANONICAL_DIR" --preserve-shared-canonical "${applied_args[@]}" || helper_rc=$?
        else
          run_migrator "$tool_dir" "${migration_args[@]}" --dest "$tool_dir" --backup-dir "$(backup_base_for "$tool_dir")" --protected-root "$CANONICAL_DIR" "${applied_args[@]}" || helper_rc=$?
        fi
        migrator_result "$helper_rc" "$tool_dir" "$applied_file" || partial=1
        if [[ "$apply_migration" == "true" && "$tool" == "opencode" ]]; then
          sync_migrated_opencode_permissions "$tool_dir" "$applied_file" || sync_failed=1
          rm -f "$applied_file"
        fi
      done
    fi
    if [[ -z "$dest_override" ]]; then
      local cleanup_failed=0 legacy cleanup_args=()
      local -A cleaned_dirs=()
      [[ "$apply_migration" == "true" ]] && cleanup_args=(--apply)
      for tool in "${tools[@]}"; do
        legacy="$(legacy_cleanup_dir "$tool")" || continue
        [[ -n "${cleaned_dirs[$legacy]:-}" ]] && continue
        cleaned_dirs["$legacy"]=true
        printf '\n[%s] old directory %s\n' "$tool" "$legacy"
        if ! run_legacy_cleanup "$tool" "$legacy" "${cleanup_args[@]}"; then
          printf '  [!] cleanup of %s failed\n' "$legacy" >&2
          cleanup_failed=1
        fi
      done
      (( cleanup_failed == 0 )) || exit 1
    fi
    (( sync_failed == 0 && refused == 0 )) || exit 1
    if [[ " ${tools[*]} " == *' opencode '* ]]; then
      local permission_dest
      permission_dest="${dest_override:-$(resolve_tool_path opencode)}"
      if [[ "$apply_migration" == true ]]; then
        sync_opencode_permissions "$OPENCODE_CONFIG_FILE" "$permission_dest" migrate || exit 1
      else
        sync_opencode_permissions "$OPENCODE_CONFIG_FILE" "$permission_dest" preview || exit 1
      fi
    fi
    (( partial == 0 )) || exit 1
    exit 0
  fi

  # ── Install: link mode ──────────────────────────────────────────────
  local failed=0
  if [[ "$JSON_MODE" == true ]]; then
    json_strings "${tools[@]}"; json_add tools "$REPLY"
    json_add link "$link_mode"
    json_strings "${skills[@]}"; json_add skills "$REPLY"
    json_list destinations
    JSON_FALLBACK_ERROR="the install finished with errors; see the human output on stderr"
  fi
  if [[ "$link_mode" == "true" ]]; then
    printf 'Installing %d skill(s) via symlink\n' "${#skills[@]}"
    printf 'Canonical: %s\n\n' "$CANONICAL_DIR"
    mkdir -p "$CANONICAL_DIR"
    ensure_lock_source "$CANONICAL_DIR"
    migrate_legacy_backups "$CANONICAL_DIR"

    # Copy all skills to canonical dir first
    install_into copy "$CANONICAL_DIR" "$force" "$no_backup" "${skills[@]}"
    (( DIFFER_COUNT == 0 )) || printf '  %d skill(s) differ; use --force to overwrite\n' "$DIFFER_COUNT"
    local canonical_ok=("${INSTALLED[@]}")
    json_dest "" "$CANONICAL_DIR" canonical "$DIFFER_COUNT" "${INSTALLED[@]}"
    publish_lock "$CANONICAL_DIR" "$force" "${canonical_ok[@]}" || (( failed++ )) || true

    # Create symlinks per tool
    local -A link_counts=()
    for tool in "${tools[@]}"; do
      local tool_dir linked=() skill
      tool_dir="$(resolve_tool_path "$tool")"
      if paths_match "$tool_dir" "$CANONICAL_DIR"; then
        printf '[%s] -> %s (matches canonical, skipping links)\n' "$tool" "$tool_dir"
        linked=("${canonical_ok[@]}")
        json_dest "$tool" "$tool_dir" canonical 0 "${canonical_ok[@]}"
      else
        mkdir -p "$tool_dir"
        ensure_lock_source "$tool_dir"
        migrate_legacy_backups "$tool_dir"
        printf '[%s] -> %s\n' "$tool" "$tool_dir"
        install_into link "$tool_dir" "$force" "$no_backup" "${canonical_ok[@]}"
        linked=("${INSTALLED[@]}")
        json_dest "$tool" "$tool_dir" link "$DIFFER_COUNT" "${INSTALLED[@]}"
        publish_lock "$tool_dir" "$force" "${linked[@]}" || (( failed++ )) || true
      fi
      if [[ "$tool" == "opencode" ]]; then
        sync_opencode_permissions "$OPENCODE_CONFIG_FILE" "$tool_dir" sync "${linked[@]}" || (( failed++ )) || true
      fi
      for skill in "${linked[@]}"; do
        link_counts[$skill]=$(( ${link_counts[$skill]:-0} + 1 ))
      done
      legacy_cleanup_hint "$tool"
      printf '\n'
    done

    (( failed += INSTALL_FAILURES )) || true
    json_add failed "$failed"

    if (( failed > 0 )); then
      printf 'Done with %d error(s).\n' "$failed"
      exit 1
    fi
    # Count a skill only when every selected tool ended up with it.
    local linked_total=0 not_linked=0
    local -A counted=()
    for skill in "${skills[@]}"; do
      [[ -z "${counted[$skill]:-}" ]] || continue
      counted[$skill]=1
      if (( ${link_counts[$skill]:-0} >= ${#tools[@]} )); then
        (( linked_total++ )) || true
      else
        (( not_linked++ )) || true
      fi
    done
    printf 'Done. %d skills linked for %s.' "$linked_total" "${tools[*]}"
    (( not_linked == 0 )) || printf ' %d not linked; see above.' "$not_linked"
    printf '\n'

  # ── Install: copy mode ──────────────────────────────────────────────
  else
    local -A copy_done=()
    for tool in "${tools[@]}"; do
      local dest key
      if [[ -n "$dest_override" ]]; then
        dest="$dest_override"
      else
        dest="$(resolve_tool_path "$tool")"
      fi
      mkdir -p "$dest"
      key="$(readlink -f "$dest")"
      if [[ -v 'copy_done[$key]' ]]; then
        printf '[%s] -> %s (same directory as an earlier tool; already installed)\n' "$tool" "$dest"
        read -r -a INSTALLED <<< "${copy_done[$key]}"
        json_dest "$tool" "$dest" copy 0 "${INSTALLED[@]}"
        if [[ "$tool" == "opencode" ]]; then
          sync_opencode_permissions "$OPENCODE_CONFIG_FILE" "$dest" sync "${INSTALLED[@]}" || (( failed++ )) || true
        fi
        continue
      fi
      ensure_lock_source "$dest"
      migrate_legacy_backups "$dest"

      printf '[%s] -> %s\n' "$tool" "$dest"
      install_into copy "$dest" "$force" "$no_backup" "${skills[@]}"
      copy_done[$key]="${INSTALLED[*]}"
      json_dest "$tool" "$dest" copy "$DIFFER_COUNT" "${INSTALLED[@]}"
      (( DIFFER_COUNT == 0 )) || printf '  %d skill(s) differ; use --force to overwrite\n' "$DIFFER_COUNT"

      publish_lock "$dest" "$force" "${INSTALLED[@]}" || (( failed++ )) || true
      if [[ "$tool" == "opencode" ]]; then
        sync_opencode_permissions "$OPENCODE_CONFIG_FILE" "$dest" sync "${INSTALLED[@]}" || (( failed++ )) || true
      fi
      [[ -n "$dest_override" ]] || legacy_cleanup_hint "$tool"
      printf '\n'
    done
    (( failed += INSTALL_FAILURES )) || true
    json_add failed "$failed"

    if (( failed > 0 )); then
      printf 'Done with %d error(s).\n' "$failed"
      exit 1
    else
      printf 'Done. Skills installed for %s.\n' "${tools[*]}"
    fi
  fi

  if [[ "$save_mode" == "true" ]]; then
    local saved_tools=() skills_csv=all
    for tool in "${tools[@]}"; do
      [[ " ${saved_tools[*]} " == *" $tool "* ]] || saved_tools+=("$tool")
    done
    (( requested_skill_count == 0 )) || skills_csv="$(IFS=,; printf '%s' "${skills[*]}")"
    save_install_config "$(IFS=,; printf '%s' "${saved_tools[*]}")" "$link_mode" "$include_internal" "$skills_csv" "$verify_signature"
    json_add saved true
    if [[ "$verify_signature" == true ]]; then
      printf 'Signature verification for --update: on\n'
    else
      printf 'Signature verification for --update: off\n'
      [[ "$verify_was" != true ]] \
        || printf '[i] the previous saved config had it on; add --verify-signature to --save to keep it\n'
    fi
  fi
}

# One line: bash has read all of it before main runs, so a fast-forward that
# rewrites this file cannot splice new text into this run.
main "$@"; exit $?
