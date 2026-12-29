#!/usr/bin/env bash
# Tests for install.sh --update against fixture checkouts and a fixture HOME.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# macOS hands out temp dirs behind a symlink (/var is /private/var), so every
# temp dir is resolved here: paths built from one then match the resolved
# paths the installer prints and records.
mktemp() {
  local dir
  dir="$(command mktemp "$@")" || return 1
  (cd "$dir" && pwd -P)
}
# macOS has shasum where Linux has sha256sum; both print the same format.
HASH_TOOL=sha256sum
command -v sha256sum >/dev/null 2>&1 || { HASH_TOOL=shasum; sha256sum() { shasum -a 256; }; }

# Git hooks export GIT_DIR and friends; fixture repos must not inherit them.
while IFS= read -r var; do unset "$var"; done < <(git rev-parse --local-env-vars)

# A listed tool that is missing stops the run: dirname of an empty path is ".",
# which would put the current directory on PATH.
safe_path() {
  local cmd path dirs=""
  for cmd in "$@"; do
    path="$(command -v "$cmd")" || {
      printf 'FAIL: %s is required to run these tests and is not on PATH\n' "$cmd" >&2
      return 1
    }
    [[ ":$dirs:" == *":${path%/*}:"* ]] || dirs+="${dirs:+:}${path%/*}"
  done
  printf '%s:/usr/bin:/bin\n' "$dirs"
}
# MacPorts coreutils installs timeout only as gtimeout.
TIMEOUT_TOOL=timeout
command -v timeout >/dev/null 2>&1 || TIMEOUT_TOOL=gtimeout
SAFE_PATH="$(safe_path bash python3 git "$HASH_TOOL" flock "$TIMEOUT_TOOL")"
REAL_GIT="$(command -v git)"
HAVE_GPG=true
command -v gpg >/dev/null 2>&1 || HAVE_GPG=false
GIT_ID=(-c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false)
F=""
H=""
RC=0
OUT=""
ERR=""

cleanup() {
  local dir
  [[ -n "$F" ]] || return 0
  if [[ "$HAVE_GPG" == true ]]; then
    for dir in "$H/.gnupg" "$F/signer" "$F/stranger"; do
      [[ -d "$dir" ]] || continue
      gpgconf --homedir "$dir" --kill all 2>/dev/null || true
      gpgconf --homedir "$dir" --remove-socketdir 2>/dev/null || true
    done
  fi
  rm -rf "$F"
}
trap cleanup EXIT

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

isolated() {
  local home="$1"
  shift
  env -i HOME="$home" PATH="$SAFE_PATH" LANG=C "$@"
}

g() {
  isolated "$H" git "$@"
}

# Names, types, modes, link targets, and contents under $1, skipping a
# top-level .git.
tree_hash() {
  python3 - "$1" <<'PY'
import hashlib
import os
import sys

root = sys.argv[1]
digest = hashlib.sha256()
for directory, dirs, files in os.walk(root, followlinks=False):
    if directory == root and ".git" in dirs:
        dirs.remove(".git")
    dirs.sort()
    for name in sorted(dirs + files):
        path = os.path.join(directory, name)
        info = os.lstat(path)
        digest.update(f"{os.path.relpath(path, root)}\0{info.st_mode:o}\0".encode())
        if os.path.islink(path):
            digest.update(os.readlink(path).encode())
        elif os.path.isfile(path):
            with open(path, "rb") as handle:
                digest.update(handle.read())
print(digest.hexdigest())
PY
}

# A publisher clone ($F/dev), its bare origin, and the user's clone ($F/repo)
# with two skills; the user installs and saves with the given options.
new_fixture() {
  cleanup
  # Under /tmp, not TMPDIR: without /run/user, gpg-agent puts its sockets in
  # the keyring dir, and macOS's per-user temp dir alone nearly fills the
  # 104-byte limit on a socket path.
  F="$(mktemp -d /tmp/skills-update-test.XXXXXX)"
  H="$F/home"
  mkdir -p "$H" "$F/dev/scripts" "$F/dev/skills"
  cp "$ROOT/install.sh" "$ROOT/migrations.json" "$F/dev/"
  cp "$ROOT/scripts/skill-lib.sh" "$ROOT/scripts/skill-frontmatter.py" "$ROOT/scripts/migrate-skills.py" "$F/dev/scripts/"
  cp -R "$ROOT/skills/docker" "$ROOT/skills/git" "$F/dev/skills/"
  printf 'notes\n' > "$F/dev/skills/git/notes-a.md"
  ln -s SKILL.md "$F/dev/skills/git/alias.md"
  g init -q -b main "$F/dev"
  g -C "$F/dev" add -A
  g -C "$F/dev" "${GIT_ID[@]}" commit -q -m fixture
  g init -q --bare -b main "$F/origin.git"
  g -C "$F/dev" remote add origin "$F/origin.git"
  g -C "$F/dev" push -q -u origin main
  g clone -q "$F/origin.git" "$F/repo"
  isolated "$H" "$F/repo/install.sh" --save "$@" >/dev/null || fail "fixture install --save $* failed"
}

publish() {
  g -C "$F/dev" add -A
  g -C "$F/dev" "${GIT_ID[@]}" commit -q -m "${1:-change}"
  g -C "$F/dev" push -q origin main
}

# Every override variable install.sh refuses, as its own override_env_names
# reports them: each upper-case name in the script is offered to the function.
override_names() {
  local body
  local -a names=()
  body="$(sed -n '/^override_env_names() {$/,/^}$/p' "$ROOT/install.sh")"
  [[ -n "$body" ]] || fail "override_env_names not found in install.sh"
  mapfile -t names < <(grep -oE '[A-Z][A-Z0-9_]+' "$ROOT/install.sh" | grep -v '^LC_' | sort -u)
  env -i "${names[@]/%/=x}" "$BASH" -c "$body"$'\n''override_env_names' | sort
}

# run_update [VAR=value...]: sets RC, OUT, ERR.
run_update() {
  RC=0
  isolated "$H" "$@" "$F/repo/install.sh" --update >"$F/out" 2>"$F/err" || RC=$?
  OUT="$(cat "$F/out")"
  ERR="$(cat "$F/err")"
}

expect_rc() {
  (( RC == $1 )) || fail "$2: exit $RC, want $1
--- stdout
$OUT
--- stderr
$ERR"
}

last_line() {
  tail -n 1 <<< "$OUT"
}

repo_head() {
  g -C "$F/repo" rev-parse HEAD
}

dev_head() {
  g -C "$F/dev" rev-parse HEAD
}

conf_set() {
  python3 - "$H/.config/iuliandita-skills/install.conf" "$1" "$2" <<'PY'
import sys

path, key, value = sys.argv[1:]
lines = open(path, encoding="utf-8").read().splitlines()
lines = [f"{key}={value}" if line.startswith(f"{key}=") else line for line in lines]
open(path, "w", encoding="utf-8").write("\n".join(lines) + "\n")
PY
}

# PATH holding everything in SAFE_PATH except $2.
path_without() {
  local dir="$1" skip="$2" d file
  mkdir -p "$dir"
  for d in ${SAFE_PATH//:/ }; do
    for file in "$d"/*; do
      [[ "${file##*/}" == "$skip" || -e "$dir/${file##*/}" || -L "$dir/${file##*/}" ]] \
        || ln -s "$file" "$dir/${file##*/}"
    done
  done
}

lock_tree() {
  python3 - "$1" "$2" <<'PY'
import json
import sys

entry = json.load(open(sys.argv[1], encoding="utf-8")).get("trees", {}).get(sys.argv[2])
print(f"{entry['hash_version']} {entry['digest']}" if entry else "-")
PY
}

OK_RANGE='^update: ok [0-9a-f]{12}\.\.[0-9a-f]{12} changed=1 skipped=0$'

test_current_is_a_noop() {
  local before
  new_fixture --tool claude
  before="$(tree_hash "$H/.claude")"
  run_update
  expect_rc 0 "current checkout"
  [[ "$(last_line)" == "update: ok current" ]] || fail "current: last line: $OUT"
  [[ ! -e "$H/.claude/.skills-backups" ]] || fail "current: backups were made"
  [[ "$(tree_hash "$H/.claude")" == "$before" ]] || fail "current: destination changed"
  grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z update: fetching ' <<< "$OUT" \
    || fail "current: no timestamped phase line: $OUT"
  [[ -z "$ERR" ]] || fail "current: unexpected stderr: $ERR"
}

test_changed_skill_is_replaced_and_backed_up() {
  local git_before
  new_fixture --tool claude
  printf 'upstream change\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  git_before="$(tree_hash "$H/.claude/skills/git")"
  run_update
  expect_rc 0 "one changed skill"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "one changed skill: last line: $OUT"
  cmp -s "$F/dev/skills/docker/SKILL.md" "$H/.claude/skills/docker/SKILL.md" || fail "docker not updated"
  [[ -d "$H/.claude/.skills-backups/skills/docker" && ! -e "$H/.claude/.skills-backups/skills/git" ]] \
    || fail "backups not limited to docker: $(ls "$H/.claude/.skills-backups/skills" 2>&1)"
  [[ "$(tree_hash "$H/.claude/skills/git")" == "$git_before" ]] || fail "unchanged skill git was touched"
  [[ "$(repo_head)" == "$(dev_head)" ]] || fail "checkout not fast-forwarded"
  [[ ! -e "$H/.claude/.skills-txn" ]] || fail "install records left behind"
  [[ "$(lock_tree "$H/.claude/skills/.skills-lock.json" docker)" == 2\ * ]] || fail "lock has no v2 tree for docker"
}

test_rename_and_symlink_target_changes_are_detected() {
  new_fixture --tool claude
  g -C "$F/dev" mv skills/git/notes-a.md skills/git/notes-b.md
  publish rename
  run_update
  expect_rc 0 "rename-only change"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "rename-only: last line: $OUT"
  [[ -f "$H/.claude/skills/git/notes-b.md" && ! -e "$H/.claude/skills/git/notes-a.md" ]] || fail "rename not applied"

  ln -sfn notes-b.md "$F/dev/skills/git/alias.md"
  publish relink
  run_update
  expect_rc 0 "symlink-target-only change"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "symlink-only: last line: $OUT"
  [[ "$(readlink "$H/.claude/skills/git/alias.md")" == notes-b.md ]] || fail "symlink target not updated"
}

test_new_skill_is_installed() {
  new_fixture --tool claude
  cp -R "$F/dev/skills/docker" "$F/dev/skills/extra"
  sed -i.bak 's/^name: docker$/name: extra/' "$F/dev/skills/extra/SKILL.md"
  rm "$F/dev/skills/extra/SKILL.md.bak"
  publish
  run_update
  expect_rc 0 "new skill"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "new skill: last line: $OUT"
  [[ -f "$H/.claude/skills/extra/SKILL.md" ]] || fail "new skill not installed"
  [[ ! -e "$H/.claude/.skills-backups" ]] || fail "new skill made a backup"
}

test_saved_duplicates_and_kept_renames() {
  local lock output
  new_fixture --tool claude docker git
  lock="$H/.claude/skills/.skills-lock.json"
  conf_set skills docker,git,docker
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update
  expect_rc 0 "duplicate saved skill"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "duplicate saved skill processed twice: $OUT"

  # Same content under another name: the v2 tree digest differs (it encodes
  # paths), so a plain reinstall reports it as differing and leaves the
  # existing lock record byte-identical; --update will not claim the copy.
  local lock_before
  mv "$H/.claude/skills/git/notes-a.md" "$H/.claude/skills/git/notes-z.md"
  lock_before="$(cat "$lock")"
  output="$(isolated "$H" "$F/repo/install.sh" --tool claude git 2>&1)" || fail "plain reinstall failed"
  grep -q '\[~\] git differs from source (use --force to overwrite)' <<< "$output" \
    || fail "rename-only difference not reported: $output"
  grep -q '1 skill(s) differ; use --force to overwrite' <<< "$output" \
    || fail "differ count line missing: $output"
  [[ "$(cat "$lock")" == "$lock_before" ]] || fail "lock record changed for an unpublished differing copy"
  printf 'upstream\n' >> "$F/dev/skills/git/SKILL.md"
  publish
  run_update
  expect_rc 6 "renamed copy"
  [[ -f "$H/.claude/skills/git/notes-z.md" ]] || fail "renamed copy was replaced"
}

test_local_modification_is_kept() {
  local mine
  new_fixture --tool claude
  printf 'my edit\n' >> "$H/.claude/skills/docker/SKILL.md"
  mine="$(tree_hash "$H/.claude/skills/docker")"
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  printf 'upstream\n' >> "$F/dev/skills/git/SKILL.md"
  publish
  run_update
  expect_rc 6 "local modification"
  [[ "$(last_line)" =~ ^update:\ partial\ [0-9a-f]{12}\.\.[0-9a-f]{12}\ changed=1\ skipped=1$ ]] \
    || fail "local modification: last line: $OUT"
  grep -q 'docker skipped: local changes in' <<< "$OUT" || fail "skip not explained: $OUT"
  [[ "$(tree_hash "$H/.claude/skills/docker")" == "$mine" ]] || fail "local modification was overwritten"
  cmp -s "$F/dev/skills/git/SKILL.md" "$H/.claude/skills/git/SKILL.md" || fail "git not updated next to a skip"
  [[ "$(repo_head)" == "$(dev_head)" ]] || fail "checkout not fast-forwarded on partial"
}

# json_check JSON PYTHON_EXPRESSION LABEL: the expression sees the parsed object as d.
# The expressions are written in this file; nothing external reaches eval.
json_check() {
  python3 -I -c 'import json, sys; d = json.loads(sys.argv[1]); sys.exit(0 if eval(sys.argv[2]) else 1)' "$1" "$2" \
    || fail "$3: $1"
}

# run_update_json [VAR=value...]: like run_update, with --json.
run_update_json() {
  RC=0
  isolated "$H" "$@" "$F/repo/install.sh" --update --json >"$F/out" 2>"$F/err" || RC=$?
  OUT="$(cat "$F/out")"
  ERR="$(cat "$F/err")"
  [[ "$(wc -l < "$F/out")" -eq 1 ]] || fail "--update --json did not print exactly one line: $OUT"
}

test_json_output() {
  local mine
  new_fixture --tool claude
  run_update_json
  expect_rc 0 "json current"
  json_check "$OUT" 'd["ok"] is True and d["errors"] == [] and d["command"] == "update" and d["status"] == "current" and d["changed"] == 0 and d["skipped"] == 0' "current keys"
  grep -q 'update: ok current' <<< "$ERR" || fail "human update line not on stderr: $ERR"

  printf 'upstream\n' >> "$F/dev/skills/git/SKILL.md"
  publish
  run_update_json
  expect_rc 0 "json updated"
  json_check "$OUT" "d['status'] == 'updated' and d['changed'] == 1 and d['new'] == '$(dev_head)' and len(d['old']) == 40" "updated keys"

  mkdir "$F/tmpdir"
  isolated "$H" TMPDIR="$F/tmpdir" "$F/repo/install.sh" --update --json >"$F/out" 2>"$F/err" \
    || fail "--update --json with TMPDIR failed: $(cat "$F/err")"
  [[ -z "$(ls -A "$F/tmpdir")" ]] || fail "--update --json left a temp file: $(ls -A "$F/tmpdir")"

  mine="local edit"
  printf '%s\n' "$mine" >> "$H/.claude/skills/docker/SKILL.md"
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update_json
  expect_rc 6 "json partial"
  json_check "$OUT" 'd["ok"] is False and d["status"] == "partial" and d["skipped"] == 1 and d["errors"]' "partial keys"

  mv "$H/.config/iuliandita-skills/install.conf" "$F/saved.conf"
  run_update_json
  expect_rc 2 "json missing config"
  json_check "$OUT" 'd["ok"] is False and d["command"] == "update" and "no saved install config" in d["errors"][0]' "refusal keys"
}

test_legacy_v1_records() {
  local lock git_before
  new_fixture --tool claude
  lock="$H/.claude/skills/.skills-lock.json"
  python3 - "$lock" <<'PY'
import json
import sys

lock = json.load(open(sys.argv[1], encoding="utf-8"))
del lock["trees"]
json.dump(lock, open(sys.argv[1], "w", encoding="utf-8"))
PY
  printf 'upstream\n' >> "$F/dev/skills/git/SKILL.md"
  publish
  git_before="$(tree_hash "$H/.claude/skills/git")"
  run_update
  expect_rc 6 "legacy v1 records"
  grep -q 'git skipped: installed before tree digests.*install.sh --tool claude --force git' <<< "$OUT" \
    || fail "legacy-unresolved not explained: $OUT"
  [[ "$(tree_hash "$H/.claude/skills/git")" == "$git_before" ]] || fail "legacy-unresolved skill was replaced"
  [[ "$(lock_tree "$lock" docker)" == 2\ * ]] || fail "equal v1 record not upgraded"
  [[ "$(lock_tree "$lock" git)" == "-" ]] || fail "unequal v1 record upgraded"

  isolated "$H" "$F/repo/install.sh" --tool claude --force git >/dev/null || fail "force reinstall failed"
  run_update
  expect_rc 0 "after legacy reconcile"
  [[ "$(last_line)" == "update: ok current" ]] || fail "after legacy reconcile: $OUT"
}

# Each case must leave HEAD and the installed skills unchanged.
expect_refused() {
  local code="$1" label="$2" pattern="$3" head dest
  head="$(repo_head)"
  dest="$(tree_hash "$H/.claude")"
  shift 3
  run_update "$@"
  expect_rc "$code" "$label"
  grep -q -- "$pattern" <<< "$ERR" || fail "$label: stderr lacks '$pattern': $ERR"
  [[ "$(repo_head)" == "$head" ]] || fail "$label: HEAD moved"
  [[ "$(tree_hash "$H/.claude")" == "$dest" ]] || fail "$label: installed skills changed"
}

test_source_checks() {
  local cmd url
  new_fixture --tool claude
  printf 'x\n' >> "$F/repo/migrations.json"
  expect_refused 4 "dirty tracked file" "uncommitted or untracked changes"
  g -C "$F/repo" checkout -q -- migrations.json
  : > "$F/repo/stray"
  expect_refused 4 "untracked file" "uncommitted or untracked changes"
  [[ "$ERR$OUT" != *stray* ]] || fail "the dirty checkout message printed a path, which can be a remote: $OUT$ERR"
  run_update_json
  expect_rc 4 "json untracked file"
  [[ "$ERR$OUT" != *stray* ]] || fail "the dirty checkout message printed a path with --json: $OUT$ERR"
  rm "$F/repo/stray"
  g -C "$F/repo" config status.showUntrackedFiles no
  mkdir "$F/repo/skills/wip"
  : > "$F/repo/skills/wip/SKILL.md"
  expect_refused 4 "untracked with showUntrackedFiles=no" "uncommitted or untracked changes"
  rm -r "$F/repo/skills/wip"
  g -C "$F/repo" config --unset status.showUntrackedFiles
  g -C "$F/repo" checkout -q -b other
  expect_refused 4 "wrong branch" "on branch other"
  g -C "$F/repo" checkout -q main
  g -C "$F/repo" checkout -q --detach
  expect_refused 4 "detached HEAD" "HEAD is detached"
  g -C "$F/repo" checkout -q main
  g -C "$F/repo" remote set-url origin "https://user:fixture-token@example.com/elsewhere.git"
  expect_refused 4 "remote URL changed" "the remote URL (env .* remote.origin.url) differs"
  # The suggested command must work in any directory and with GIT_CONFIG set.
  cmd="$(sed -n 's/.*the remote URL (\(.*\)) differs from.*/\1/p' <<< "$ERR")"
  g config --file "$F/url-config" remote.origin.url other
  [[ "$(cd "$F/dev" && isolated "$H" GIT_CONFIG="$F/url-config" bash -c "$cmd")" == "https://user:fixture-token@example.com/elsewhere.git" ]] \
    || fail "the suggested command did not show the changed URL: $cmd"
  [[ "$ERR$(cat "$F/out")" != *fixture-token* ]] || fail "remote URL mismatch printed the URL's credentials"
  isolated "$H" "$F/repo/install.sh" --update --json >"$F/out" 2>"$F/err" || true
  ! grep -q -- fixture-token "$F/out" "$F/err" || fail "remote URL mismatch printed the URL's credentials with --json"
  g -C "$F/repo" remote set-url origin "$F/origin.git"
  # A file only git config reads must not make an address a remote's name.
  cp "$F/repo/.git/config" "$F/other-config"
  g config --file "$F/other-config" remote.fixture-token.url x
  g -C "$F/repo" config branch.main.remote fixture-token
  conf_set source_remote fixture-token
  expect_refused 4 "GIT_CONFIG names an address" "the remote URL differs from" GIT_CONFIG="$F/other-config"
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "GIT_CONFIG made the update print an address: $OUT$ERR"
  conf_set source_remote origin
  g -C "$F/repo" config branch.main.remote origin
  g -C "$F/repo" remote add upstream "$F/origin.git"
  g -C "$F/repo" config branch.main.remote upstream
  expect_refused 4 "upstream remote changed" "the upstream remote is 'upstream'"
  g -C "$F/repo" config remote.-team.url "$F/origin.git"
  g -C "$F/repo" config branch.main.remote -team
  expect_refused 4 "upstream remote starts with a hyphen" "the upstream remote is '-team'"
  for url in "https://user:fixture-token@example.com/elsewhere.git" "https://user:a fixture-token@example.com/x.git" \
    "fixture-token@example.com:elsewhere.git" "short/fixture-token"; do
    g -C "$F/repo" config branch.main.remote "$url"
    expect_refused 4 "upstream remote is $url" "the upstream remote is '<address>'" GIT_TRACE=1 GIT_TRACE2=1
    [[ "$ERR$OUT" != *fixture-token* ]] || fail "upstream remote mismatch printed the credentials in $url"
  done
  g -C "$F/repo" config branch.main.remote origin
  g -C "$F/repo" config branch.main.merge refs/heads/other
  expect_refused 4 "upstream ref changed" "the upstream branch is 'refs/heads/other'"
  g -C "$F/repo" config branch.main.merge "https://user:fixture-token@example.com/x.git"
  expect_refused 4 "upstream ref is a URL" "the upstream branch is '<not a full ref name>' but the saved config says 'refs/heads/main'"
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "upstream ref mismatch printed a URL: $OUT$ERR"
  run_update_json
  expect_rc 4 "json upstream ref is a URL"
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "upstream ref mismatch printed a URL with --json: $OUT$ERR"
  g -C "$F/repo" config branch.main.merge refs/heads/main
  conf_set source_repo /elsewhere
  expect_refused 4 "other checkout" "the config was saved from /elsewhere"
  conf_set source_repo "$F/repo"
  conf_set source_branch "https://user:fixture-token@example.com/x.git"
  expect_refused 4 "saved branch is a URL" "source_branch in the saved config is not a branch name"
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "a saved branch that is a URL was printed: $OUT$ERR"
  conf_set source_branch main
  conf_set source_upstream ""
  expect_refused 4 "no saved upstream" "has no upstream branch"
  conf_set source_upstream refs/heads/main
  cp "$F/repo/.git/index" "$F/index"
  printf 'XXXX' | dd of="$F/repo/.git/index" conv=notrunc 2>/dev/null
  expect_refused 4 "corrupt index" "git status failed in $F/repo: index file corrupt; run it there"
  : > "$F/repo/.git/index"
  expect_refused 4 "truncated index" "git status failed in $F/repo: index file smaller than expected; run it there"
  cp "$F/index" "$F/repo/.git/index"

  g -C "$F/repo" "${GIT_ID[@]}" commit -q --allow-empty -m local
  expect_refused 4 "ahead of upstream" "is not an ancestor of upstream"
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  expect_refused 4 "diverged" "is not an ancestor of upstream"
  g -C "$F/repo" reset -q --hard HEAD~1
  run_update
  expect_rc 0 "after the checks"
}

# A copy of the installer vendored in another repository, with a config an
# older --save wrote there: the outer checkout must not be fast-forwarded.
test_update_requires_the_checkout_root() {
  local pack head
  new_fixture --tool claude
  pack="$F/outer/vendor/pack"
  mkdir -p "$pack"
  cp -R "$F/dev/install.sh" "$F/dev/migrations.json" "$F/dev/scripts" "$F/dev/skills" "$pack/"
  g init -q -b main "$F/outer"
  g -C "$F/outer" add -A
  g -C "$F/outer" "${GIT_ID[@]}" commit -q -m outer
  g init -q --bare -b main "$F/outer.git"
  g -C "$F/outer" remote add origin "$F/outer.git"
  g -C "$F/outer" push -q -u origin main
  g clone -q "$F/outer.git" "$F/outer-dev"
  g -C "$F/outer-dev" "${GIT_ID[@]}" commit -q --allow-empty -m upstream
  g -C "$F/outer-dev" push -q origin main
  conf_set source_repo "$F/outer"
  conf_set source_remote_url "$F/outer.git"
  head="$(g -C "$F/outer" rev-parse HEAD)"
  RC=0
  OUT="$(isolated "$H" "$pack/install.sh" --update 2>&1)" || RC=$?
  ERR="$OUT"
  expect_rc 4 "--update from a vendored copy"
  grep -q "install.sh is in $pack, not at the root of the git checkout $F/outer" <<< "$OUT" \
    || fail "vendored --update refusal unclear: $OUT"
  [[ "$(g -C "$F/outer" rev-parse HEAD)" == "$head" ]] || fail "--update fast-forwarded the enclosing repository"
}

# The selection rewrite runs after the fast-forward, so a config failure
# there exits 1 like every other failure once HEAD has moved.
test_selection_rewrite_failure_exits_1() {
  new_fixture --tool claude docker git
  conf_set skills docker,git,docker
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update SKILLS_INSTALL_FAULT=configswap
  expect_rc 1 "selection rewrite failure after the fast-forward"
  grep -q 'was replaced during the save' <<< "$ERR" || fail "selection rewrite failure not reported: $ERR"
  [[ "$(repo_head)" == "$(dev_head)" ]] || fail "selection rewrite test did not move HEAD"
}

test_fast_forward_failure_changes_nothing() {
  local head index work
  new_fixture --tool claude
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  head="$(repo_head)"
  index="$(sha256sum < "$F/repo/.git/index")"
  work="$(tree_hash "$F/repo")"
  : > "$F/repo/.git/index.lock"
  expect_refused 5 "ff-only merge failure" "fast-forward to [0-9a-f]* failed: $F/repo/.git/index.lock exists, .* (git's own message is in $F/repo/.git/skills-update.log); HEAD is still"
  [[ "$(repo_head)" == "$head" ]] || fail "ff failure moved HEAD"
  [[ "$(sha256sum < "$F/repo/.git/index")" == "$index" ]] || fail "ff failure changed the index"
  [[ "$(tree_hash "$F/repo")" == "$work" ]] || fail "ff failure changed the working tree"
  rm "$F/repo/.git/index.lock"

  : > "$F/repo/.git/refs/heads/main.lock"
  run_update TMPDIR="$F/missing"
  expect_rc 1 "ff-only ref lock"
  grep -q 'failed: cannot lock ref (git.s own message is in .*); HEAD is' <<< "$ERR" || fail "ref lock not reported: $ERR"
  grep -q 'cannot lock ref' "$F/repo/.git/skills-update.log" || fail "the log lacks the ref lock"
  rm "$F/repo/.git/refs/heads/main.lock"
  g -C "$F/repo" reset -q --hard HEAD

  # An edit made during the fetch is the user's: the message must not say to
  # restore the checkout.
  cat > "$F/upload-pack" <<EOF
#!/bin/sh
echo mine >> "$F/repo/skills/docker/SKILL.md"
exec git-upload-pack "\$@"
EOF
  chmod +x "$F/upload-pack"
  g -C "$F/repo" config remote.origin.uploadpack "$F/upload-pack"
  run_update
  expect_rc 1 "edit during the fetch"
  grep -q 'failed: would be overwritten by merge (.*); HEAD is .*keep your own edits' <<< "$ERR" || fail "edit during the fetch not reported: $ERR"
  [[ "$(tail -n 1 "$F/repo/skills/docker/SKILL.md")" == mine ]] || fail "edit during the fetch was lost"
  g -C "$F/repo" config --unset remote.origin.uploadpack
  g -C "$F/repo" checkout -q -- .

  # A checkout filter can print anything, so only the log has its message.
  printf 'skills/docker/SKILL.md filter=x\n' > "$F/repo/.git/info/attributes"
  g -C "$F/repo" config filter.x.required true
  g -C "$F/repo" config filter.x.clean cat
  g -C "$F/repo" config filter.x.smudge 'echo "https://user:fixture-token@example.invalid" >&2; false'
  run_update SHELLOPTS=noclobber
  expect_rc 1 "failed checkout filter"
  grep -q 'failed: checkout filter failed (' <<< "$ERR" || fail "failed checkout filter not reported: $ERR"
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "a failed checkout filter printed a URL: $OUT$ERR"
  grep -q fixture-token "$F/repo/.git/skills-update.log" || fail "the log lacks git's own message"
  [[ "$(ls -l "$F/repo/.git/skills-update.log")" == -rw-------* ]] || fail "the log is not private"
  g -C "$F/repo" config --remove-section filter.x
  rm "$F/repo/.git/info/attributes"
  g -C "$F/repo" checkout -q -- .

  # A fast-forward that fails partway changes the tree: that is not exit 5.
  # Root writes into a read-only directory, so the case cannot be staged.
  if (( $(id -u) == 0 )); then
    printf 'SKIP: partial fast-forward case not run as root\n' >&2
    return 0
  fi
  printf 'new\n' > "$F/dev/skills/git/zz-new.md"
  publish
  chmod 555 "$F/repo/skills/git"
  run_update
  chmod 755 "$F/repo/skills/git"
  expect_rc 1 "partial fast-forward"
  grep -q 'failed: .*permission denied.*; HEAD is' <<< "$ERR" || fail "partial fast-forward not reported: $ERR"
  [[ "$(repo_head)" == "$head" ]] || fail "partial fast-forward moved HEAD"
  g -C "$F/repo" checkout -q -- .
  run_update
  expect_rc 0 "after restoring the checkout"
  [[ "$(last_line)" =~ ^update:\ ok\ [0-9a-f]{12}\.\.[0-9a-f]{12}\ changed=2\ skipped=0$ ]] \
    || fail "after restoring the checkout: $OUT"
}

test_config_and_invocation_errors() {
  local conf head
  new_fixture --tool claude
  conf="$H/.config/iuliandita-skills/install.conf"
  mv "$conf" "$F/saved.conf"
  expect_refused 2 "missing config" "no saved install config"
  mv "$F/saved.conf" "$conf"
  expect_refused 2 "override env" "CLAUDE_SKILLS_DIR is set" CLAUDE_SKILLS_DIR="$F/o"
  expect_refused 2 "canonical override" "SKILLS_CANONICAL_DIR is set" SKILLS_CANONICAL_DIR="$F/o"
  expect_refused 2 "bad timeout" "SKILLS_UPDATE_TIMEOUT must be" SKILLS_UPDATE_TIMEOUT=soon
  conf_set tools 'claude;touch pwned'
  expect_refused 2 "invalid config" "invalid tool name"
  conf_set tools claude
  [[ ! -e "$F/o" ]] || fail "an override path was created"

  head="$(repo_head)"
  RC=0
  OUT="$(isolated "$H" "$F/repo/install.sh" --update --tool claude 2>&1)" || RC=$?
  expect_rc 2 "--update with options"
  RC=0
  OUT="$(isolated "$H" "$F/repo/install.sh" --tool claude --update 2>&1)" || RC=$?
  expect_rc 2 "--update after options"
  RC=0
  OUT="$(isolated "$H" "$F/repo/install.sh" --apply-update "$head" "$head" 2>&1)" || RC=$?
  expect_rc 1 "direct --apply-update"
  grep -q 'lock was not handed over' <<< "$OUT" || fail "direct --apply-update refusal unclear: $OUT"
  ( exec 8>>"$H/.local/state/iuliandita-skills/install.lock"; flock 8; : > "$F/held"; exec sleep 30 ) &
  local holder=$!
  for _ in $(seq 100); do [[ -e "$F/held" ]] && break; sleep 0.1; done
  RC=0
  # shellcheck disable=SC2016
  OUT="$(isolated "$H" bash -c 'exec 9>>"$1"; exec "$2" --apply-update "$3" "$3"' _ \
    "$H/.local/state/iuliandita-skills/install.lock" "$F/repo/install.sh" "$head" 2>&1)" || RC=$?
  kill "$holder"
  wait "$holder" 2>/dev/null || true
  expect_rc 1 "--apply-update with an unheld lock descriptor"
  grep -q 'lock was not handed over' <<< "$OUT" || fail "unheld lock descriptor accepted: $OUT"
  [[ "$(repo_head)" == "$head" ]] || fail "invocation errors moved HEAD"
}

test_every_override_variable_is_refused() {
  local var
  local -a vars=()
  new_fixture --tool claude
  mapfile -t vars < <(override_names)
  (( ${#vars[@]} > 26 )) || fail "override matrix found only ${#vars[@]} variables: ${vars[*]}"
  vars+=(SOMETOOL_SKILLS_DIR)
  for var in "${vars[@]}"; do
    expect_refused 2 "$var" "$var is set" "$var=$F/o"
  done
  [[ ! -e "$F/o" ]] || fail "an override path was created"
}

test_held_lock_exits_3() {
  local holder
  new_fixture --tool claude
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  ( exec 8>>"$H/.local/state/iuliandita-skills/install.lock"; flock 8; : > "$F/held"; exec sleep 30 ) &
  holder=$!
  for _ in $(seq 100); do [[ -e "$F/held" ]] && break; sleep 0.1; done
  expect_refused 3 "held lock" "^error: another install.sh run holds"
  kill "$holder"
  wait "$holder" 2>/dev/null || true
  [[ ! -e "$F/repo/.git/FETCH_HEAD" ]] || fail "fetched without the lock"
}

test_concurrent_updates_one_proceeds() {
  local first
  new_fixture --tool claude
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  mkdir "$F/shim"
  printf '#!/bin/bash\nif [[ " $* " == *" fetch "* ]]; then : > "%s/fetching"; sleep 2; fi\nexec "%s" "$@"\n' \
    "$F" "$REAL_GIT" > "$F/shim/git"
  chmod +x "$F/shim/git"
  isolated "$H" PATH="$F/shim:$SAFE_PATH" "$F/repo/install.sh" --update >"$F/first.out" 2>&1 &
  first=$!
  for _ in $(seq 100); do [[ -e "$F/fetching" ]] && break; sleep 0.1; done
  [[ -e "$F/fetching" ]] || fail "first update never fetched: $(cat "$F/first.out")"
  run_update PATH="$F/shim:$SAFE_PATH"
  expect_rc 3 "second concurrent update"
  wait "$first" || fail "first concurrent update failed: $(cat "$F/first.out")"
  [[ "$(cat "$F/first.out" "$F/out" | grep -c '^update: ok')" == 1 ]] || fail "not exactly one update proceeded"
}

test_fetch_timeout_and_signal() {
  local start pid job sig rc
  new_fixture --tool claude
  mkdir "$F/helpers"
  printf '#!/bin/sh\nexec sleep 60\n' > "$F/helpers/git-remote-slow"
  chmod +x "$F/helpers/git-remote-slow"
  g -C "$F/repo" remote set-url origin slow::nowhere
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  start=$SECONDS
  expect_refused 5 "fetch timeout" "fetch timed out after 2s" PATH="$F/helpers:$SAFE_PATH" SKILLS_UPDATE_TIMEOUT=2
  (( SECONDS - start < 15 )) || fail "fetch timeout took $(( SECONDS - start ))s"

  for sig in INT:130 TERM:143; do
    rc=0
    # Background jobs start with SIGINT ignored, which bash cannot trap;
    # restore the default so the installer sees what a terminal would send.
    isolated "$H" PATH="$F/helpers:$SAFE_PATH" SKILLS_UPDATE_TIMEOUT=60 python3 -c \
      'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); open(sys.argv[1], "w").write(str(os.getpid())); os.execv(sys.argv[2], sys.argv[2:])' \
      "$F/sig.pid" "$F/repo/install.sh" --update >"$F/sig.out" 2>&1 &
    job=$!
    # Signal only once the fetch is running; earlier, SIGINT may still be ignored.
    for _ in $(seq 1 100); do
      grep -q 'update: fetching' "$F/sig.out" 2>/dev/null && break
      sleep 0.1
    done
    grep -q 'update: fetching' "$F/sig.out" || fail "update never reached the fetch: $(cat "$F/sig.out")"
    # Signal the installer itself: $! may be a subshell that ignores SIGINT.
    pid="$(cat "$F/sig.pid")"
    start=$SECONDS
    kill "-${sig%%:*}" "$pid"
    wait "$job" || rc=$?
    (( rc == ${sig##*:} )) || fail "SIG${sig%%:*} during fetch exited $rc, want ${sig##*:}: $(cat "$F/sig.out")"
    (( SECONDS - start < 5 )) || fail "SIG${sig%%:*} during fetch took $(( SECONDS - start ))s to take effect"
  done
}

test_prompts_fail_instead_of_hanging() {
  local start
  new_fixture --tool claude
  mkdir "$F/fake"
  cat > "$F/fake/ssh" <<EOF
#!/bin/sh
printf '%s\n' "args=\$*" "SSH_ASKPASS=\$SSH_ASKPASS" "SSH_ASKPASS_REQUIRE=\$SSH_ASKPASS_REQUIRE" \
  "GIT_TERMINAL_PROMPT=\$GIT_TERMINAL_PROMPT" >> "$F/ssh.log"
case "\$*" in *BatchMode=yes*) echo 'Permission denied (publickey).' >&2; exit 255 ;; esac
exec sleep 60
EOF
  cat > "$F/fake/git-remote-cred" <<EOF
#!/bin/sh
printf 'GIT_ASKPASS=%s GIT_TERMINAL_PROMPT=%s\n' "\$GIT_ASKPASS" "\$GIT_TERMINAL_PROMPT" > "$F/cred.log"
printf 'protocol=https\nhost=example.invalid\n\n' | git credential fill >/dev/null 2>&1 && : > "$F/got-credential"
exit 1
EOF
  chmod +x "$F/fake/ssh" "$F/fake/git-remote-cred"

  g -C "$F/repo" remote set-url origin ssh://git.example.invalid/skills.git
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  start=$SECONDS
  expect_refused 5 "ssh prompt" "fetch failed" PATH="$F/fake:$SAFE_PATH" SKILLS_UPDATE_TIMEOUT=30
  (( SECONDS - start < 10 )) || fail "ssh auth failure took $(( SECONDS - start ))s"
  grep -q 'BatchMode=yes' "$F/ssh.log" || fail "ssh ran without BatchMode: $(cat "$F/ssh.log")"
  grep -qx 'SSH_ASKPASS_REQUIRE=never' "$F/ssh.log" || fail "SSH_ASKPASS_REQUIRE not never: $(cat "$F/ssh.log")"

  g -C "$F/repo" remote set-url origin cred::https://example.invalid/skills.git
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  start=$SECONDS
  expect_refused 5 "credential prompt" "fetch failed" PATH="$F/fake:$SAFE_PATH" SKILLS_UPDATE_TIMEOUT=30
  (( SECONDS - start < 10 )) || fail "credential failure took $(( SECONDS - start ))s"
  grep -qx 'GIT_ASKPASS=false GIT_TERMINAL_PROMPT=0' "$F/cred.log" || fail "prompts not disabled: $(cat "$F/cred.log")"
  [[ ! -e "$F/got-credential" ]] || fail "a credential was obtained"
}

# suggested_fetch [VAR=value...]: output of the command a failed fetch suggests.
suggested_fetch() {
  local cmd
  cmd="$(sed -n "s/.*); run \\(.*\\) in .* to see git's own message.*/\\1/p" <<< "$ERR")"
  [[ -n "$cmd" ]] || fail "no command suggested: $ERR"
  (cd "$F/repo" && isolated "$H" "$@" bash -c "$cmd" 2>&1) || true
}

# Git's stderr can show the remote in many forms, so only known reasons of a
# failed fetch are printed. A saved remote may itself be an address.
test_fetch_output_hides_the_remote() {
  local remote trace url="leak::https://user:a fixture-token@example.invalid/skills.git"
  new_fixture --tool claude
  mkdir "$F/helpers"
  cat > "$F/helpers/git-remote-leak" <<'EOF'
#!/bin/sh
# Like a translated git, English only with translations off.
[ "${LANGUAGE:-}" = C ] || { echo "Zugriff verweigert" >&2; exit 1; }
echo "fatal: unable to access '$2/': Could not resolve host: fixture-token.invalid" >&2
printf "fatal: '/srv/x\nfixture-token' does not appear to be a git repository\n" >&2
echo "fixture-token@example.invalid: Permission denied (publickey)." >&2
echo "fatal: unable to access '$2/': The requested URL returned error: 403" >&2
echo "fatal: repository '$2/' not found" >&2
printf "fatal: couldn\222t find remote ref\n" >&2
exit 1
EOF
  printf '#!/bin/sh\necho "hook: fixture-token" >&2\nexit 1\n' > "$F/helpers/fsmonitor"
  chmod +x "$F/helpers/git-remote-leak" "$F/helpers/fsmonitor"
  g -C "$F/repo" config branch.main.remote "$url"
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  g -C "$F/repo" config core.fsmonitor "$F/helpers/fsmonitor"
  expect_refused 5 "fetch error" ": could not resolve host, does not appear to be a git repository, permission denied, repository not found, returned error: 403); run (unset GIT_CONFIG; git fetch .*) in $F/repo to see" \
    PATH="$F/helpers:$SAFE_PATH" GIT_TRACE=1
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "a failed fetch printed the remote: $OUT$ERR"
  for trace in 1 3 4; do
    run_update_json PATH="$F/helpers:$SAFE_PATH" GIT_TRACE=$trace
    expect_rc 5 "json fetch error with GIT_TRACE=$trace"
    [[ "$ERR$OUT" != *fixture-token* ]] || fail "a failed fetch printed the remote with --json, GIT_TRACE=$trace: $OUT$ERR"
    python3 -c 'import json, sys; json.loads(open(sys.argv[1], "rb").read().decode("utf-8"))' "$F/out" \
      || fail "a failed fetch gave invalid JSON with GIT_TRACE=$trace"
  done

  # An address without a colon can still become a URL with a token. Git takes
  # a configured remote as one when its URL is empty or its name starts with /.
  g -C "$F/repo" config "url.leak::https://user:.insteadOf" short
  g -C "$F/repo" config --add "url.leak::https://user:.insteadOf" /short
  g -C "$F/repo" config remote.short-fixture-token.url ""
  g -C "$F/repo" config remote./short/fixture-token.url "$F/origin.git"
  g config --file "$F/other-config" branch.main.remote origin
  g config --file "$F/other-config" branch.main.merge refs/heads/main
  for remote in short/fixture-token short-fixture-token /short/fixture-token; do
    g -C "$F/repo" config branch.main.remote "$remote"
    isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
    expect_refused 5 "fetch error with the address $remote" "run (unset GIT_CONFIG; git fetch .*) in $F/repo to see" \
      PATH="$F/helpers:$SAFE_PATH"
    [[ "$ERR$OUT" != *fixture-token* ]] || fail "a failed fetch printed the address $remote: $OUT$ERR"
    [[ "$(suggested_fetch PATH="$F/helpers:$SAFE_PATH" LANGUAGE=C GIT_CONFIG="$F/other-config")" == *fixture-token.invalid* ]] \
      || fail "the suggested command did not use the address $remote"
    run_update_json PATH="$F/helpers:$SAFE_PATH"
    expect_rc 5 "json fetch error with the address $remote"
    [[ "$ERR$OUT" != *fixture-token* ]] || fail "a failed fetch printed the address $remote with --json: $OUT$ERR"
  done

  # The upstream ref can hold a URL too, saved or not.
  g -C "$F/repo" config branch.main.merge "https://user:fixture-token@example.invalid/x.git"
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  expect_refused 5 "fetch error with a URL as the upstream ref" "run (unset GIT_CONFIG; git fetch .*) in $F/repo to see" PATH="$F/helpers:$SAFE_PATH"
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "a failed fetch printed a URL in the upstream ref: $OUT$ERR"
  # The suggested command must fail like the update did.
  g -C "$F/repo" config remote.team/upstream.url "$F/origin.git"
  g -C "$F/repo" config branch.main.remote team/upstream
  g -C "$F/repo" config branch.main.merge refs/heads/missing
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  expect_refused 5 "fetch of a missing ref" "couldn't find remote ref"
  [[ "$(suggested_fetch)" == *"couldn't find remote ref refs/heads/missing"* ]] || fail "the suggested command did not fetch the missing ref"
  g -C "$F/repo" config branch.main.merge refs/heads/main

  # Tracing must not reach a fetch or an apply that succeeds either.
  g -C "$F/repo" config --unset core.fsmonitor
  url="https://user:fixture-token@example.invalid/skills.git"
  g -C "$F/repo" config branch.main.remote "$url"
  g -C "$F/repo" config "url.$F/origin.git.insteadOf" "$url"
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  for trace in 1 3 4; do
    printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
    publish
    run_update_json GIT_TRACE=$trace GIT_TRACE2=$trace
    expect_rc 0 "json update with GIT_TRACE=$trace"
    [[ "$ERR$OUT" != *fixture-token* ]] || fail "an update printed the remote with GIT_TRACE=$trace: $OUT$ERR"
  done

  # The apply step also starts from a published change, so both steps run.
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update SHELLOPTS=xtrace
  expect_rc 0 "update with xtrace set"
  [[ "$ERR$OUT" != *fixture-token* ]] || fail "an update printed the remote with xtrace set"

  # The fetch must not depend on a temporary file for its messages.
  g -C "$F/repo" config branch.main.remote origin
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  run_update TMPDIR="$F/missing"
  expect_rc 0 "update without a usable TMPDIR"
  run_update SHELLOPTS=noclobber
  expect_rc 0 "update with noclobber set"
  g -C "$F/repo" remote set-url origin "$F/gone.git"
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  expect_refused 5 "fetch error without a usable TMPDIR" ": does not appear to be a git repository); run git fetch -- origin refs/heads/main in" TMPDIR="$F/missing"
  expect_refused 5 "fetch error from a missing repository" ": does not appear to be a git repository); run git fetch -- origin refs/heads/main in"
  g -C "$F/repo" remote set-url origin "$F/origin.git"

  # A process that a checkout filter leaves behind must not hold the update,
  # and bytes that are not UTF-8 must not fail it.
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  printf 'skills/docker/SKILL.md filter=x\n' > "$F/repo/.git/info/attributes"
  # shellcheck disable=SC2016
  printf '#!/bin/sh\nsleep 60 </dev/null >/dev/null &\necho $! > "$HOME/filter.pid"\nprintf "\\377\\n" >&2\ncat\n' > "$F/helpers/smudge"
  chmod +x "$F/helpers/smudge"
  g -C "$F/repo" config filter.x.smudge "$F/helpers/smudge"
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  run_update LC_ALL=en_US.UTF-8
  expect_rc 0 "update with a filter that leaves a process"
  kill "$(cat "$H/filter.pid")" 2>/dev/null || fail "the update waited for a process the filter left behind"
  g -C "$F/repo" config --remove-section filter.x
  rm "$F/repo/.git/info/attributes"

  # An ssh wrapper can read a credential from a descriptor the caller opened.
  cat > "$F/helpers/upload-pack" <<'EOF'
#!/bin/sh
[ "$(cat <&7)$(cat <&8)" = ab ] || exit 1
exec git-upload-pack "$@"
EOF
  chmod +x "$F/helpers/upload-pack"
  g -C "$F/repo" config remote.origin.uploadpack "$F/helpers/upload-pack"
  isolated "$H" "$F/repo/install.sh" --save --tool claude >/dev/null || fail "re-save failed"
  run_update 7< <(printf a) 8< <(printf b)
  expect_rc 0 "descriptors 7 and 8 reach the fetch"
}

test_updated_installer_runs_once_holding_the_lock() {
  local pid status=0 out
  new_fixture --tool claude
  python3 - "$F/dev/install.sh" <<'PY'
import sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
hook = ('if [[ "${1:-}" == --apply-update ]]; then printf \'ran\\n\' >> "$HOME/marker"; '
        ': > "$HOME/applying"; sleep 3; fi\n')
text = text.replace("set -euo pipefail\n", "set -euo pipefail\n" + hook, 1)
open(path, "w", encoding="utf-8").write(text)
PY
  publish installer
  isolated "$H" "$F/repo/install.sh" --update >"$F/first.out" 2>&1 &
  pid=$!
  for _ in $(seq 100); do [[ -e "$H/applying" ]] && break; sleep 0.1; done
  [[ -e "$H/applying" ]] || fail "new installer never ran: $(cat "$F/first.out")"
  out="$(isolated "$H" SKILLS_LOCK_WAIT=0 "$F/repo/install.sh" --tool portable --dest "$F/other" docker 2>&1)" || status=$?
  (( status == 3 )) || fail "contender during apply exited $status, want 3: $out"
  [[ ! -e "$F/other" ]] || fail "contender installed during apply"
  wait "$pid" || fail "update with a new installer failed: $(cat "$F/first.out")"
  [[ "$(wc -l < "$H/marker")" -eq 1 ]] || fail "new installer ran $(wc -l < "$H/marker") times"
}

test_broken_new_installer_exits_8() {
  local case_name
  for case_name in syntax missing; do
    new_fixture --tool claude
    if [[ "$case_name" == syntax ]]; then
      printf '\nif then\n' >> "$F/dev/install.sh"
    else
      g -C "$F/dev" rm -q install.sh
    fi
    publish
    run_update
    expect_rc 8 "broken installer $case_name"
    [[ "$(repo_head)" == "$(dev_head)" ]] || fail "broken installer $case_name: HEAD not at new commit"
    grep -q 'HEAD is at' <<< "$ERR" || fail "broken installer $case_name: $ERR"
  done
}

test_apply_faults_then_rerun() {
  local before
  new_fixture --tool claude
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  before="$(tree_hash "$H/.claude/skills/docker")"
  run_update SKILLS_INSTALL_FAULT=stage:docker
  expect_rc 1 "copy fault"
  grep -q "HEAD is at $(dev_head); rerun install.sh --update" <<< "$ERR" || fail "copy fault message: $ERR"
  [[ "$(repo_head)" == "$(dev_head)" ]] || fail "copy fault: HEAD not at the new commit"
  [[ "$(tree_hash "$H/.claude/skills/docker")" == "$before" ]] || fail "copy fault changed docker"
  run_update
  expect_rc 0 "rerun after copy fault"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "rerun after copy fault: $OUT"

  # Interrupted right after the new copy landed: the next run confirms it.
  printf 'again\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update SKILLS_INSTALL_FAULT=record:docker
  expect_rc 1 "interrupted apply"
  cmp -s "$F/dev/skills/docker/SKILL.md" "$H/.claude/skills/docker/SKILL.md" || fail "interrupted apply: new copy missing"
  run_update
  expect_rc 0 "rerun after interrupted apply"
  [[ "$(last_line)" == "update: ok current" ]] || fail "rerun after interrupted apply: $OUT"
  [[ ! -e "$H/.claude/.skills-txn" ]] || fail "interrupted apply: records left after rerun"
}

test_edit_after_interrupted_update_is_kept() {
  local txn edited evidence
  new_fixture --tool claude
  txn="$H/.claude/.skills-txn/skills/docker"
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update SKILLS_INSTALL_FAULT=record:docker
  expect_rc 1 "record fault during update"
  printf 'my edit\n' >> "$H/.claude/skills/docker/SKILL.md"
  edited="$(tree_hash "$H/.claude/skills/docker")"
  evidence="$(tree_hash "$txn")"
  [[ -e "$txn/prev" && -f "$txn/record" ]] || fail "record fault left no evidence"
  printf 'more\n' >> "$F/dev/skills/git/SKILL.md"
  publish
  for _ in 1 2; do
    run_update
    expect_rc 6 "edit after an interrupted update"
    [[ "$(last_line)" =~ ^update:\ partial\ .*skipped=1$ ]] || fail "edit after interruption: last line: $OUT"
    grep -q 'kept it as a local modification' <<< "$OUT" || fail "edit not reported: $OUT"
    grep -q 'docker skipped: local changes made after an interrupted install' <<< "$OUT" || fail "docker not skipped: $OUT"
    [[ "$(tree_hash "$H/.claude/skills/docker")" == "$edited" ]] || fail "the edit was not preserved"
    [[ "$(tree_hash "$txn")" == "$evidence" ]] || fail "the evidence was not kept"
  done
  cmp -s "$F/dev/skills/git/SKILL.md" "$H/.claude/skills/git/SKILL.md" || fail "other skills were not updated"
}

test_lock_publication_fault_keeps_ownership() {
  local record mine
  new_fixture --tool claude
  record="$H/.claude/.skills-txn/skills/docker/record"
  printf 'one\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update SKILLS_INSTALL_FAULT=lock
  expect_rc 1 "lock fault"
  cmp -s "$F/dev/skills/docker/SKILL.md" "$H/.claude/skills/docker/SKILL.md" || fail "lock fault: copy not in place"
  grep -q '^pending=[0-9a-f]\{64\}$' "$record" || fail "lock fault: no pending digest in the record"
  run_update
  expect_rc 0 "retry with the same upstream"
  [[ "$(last_line)" == "update: ok current" ]] || fail "retry with the same upstream: $OUT"
  [[ ! -e "$record" ]] || fail "record kept after the lock was published"

  printf 'two\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update SKILLS_INSTALL_FAULT=lock
  expect_rc 1 "second lock fault"
  printf 'three\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update
  expect_rc 0 "upstream moved after a lock fault"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "upstream moved after a lock fault: $OUT"
  grep -q 'docker: install record kept until its lock entry is published' <<< "$OUT" \
    || fail "record did not survive startup recovery: $OUT"
  cmp -s "$F/dev/skills/docker/SKILL.md" "$H/.claude/skills/docker/SKILL.md" || fail "docker not replaced"

  printf 'mine\n' >> "$H/.claude/skills/docker/SKILL.md"
  mine="$(tree_hash "$H/.claude/skills/docker")"
  printf 'four\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update
  expect_rc 6 "local edit after recovery"
  [[ "$(tree_hash "$H/.claude/skills/docker")" == "$mine" ]] || fail "local edit overwritten"
}

test_missing_dependencies_exit_10() {
  new_fixture --tool claude
  path_without "$F/no-flock" flock
  path_without "$F/no-timeout" timeout
  rm -f "$F/no-timeout/gtimeout"
  expect_refused 10 "missing flock" "flock (util-linux) is required" PATH="$F/no-flock"
  expect_refused 10 "missing timeout" "timeout (GNU coreutils, gtimeout on macOS) is required" PATH="$F/no-timeout"
  ln -s "$(command -v "$TIMEOUT_TOOL")" "$F/no-timeout/gtimeout"
  run_update PATH="$F/no-timeout"
  expect_rc 0 "gtimeout fallback"
}

test_missing_git_or_python3_exits_10() {
  local cmd
  new_fixture --tool claude
  for cmd in git python3; do
    path_without "$F/no-$cmd" "$cmd"
    expect_refused 10 "missing $cmd" "$cmd is required for --update" PATH="$F/no-$cmd"
  done
}

test_lock_wait_and_lock_dir_errors() {
  new_fixture --tool claude
  expect_refused 2 "bad lock wait" "SKILLS_LOCK_WAIT must be a whole number of seconds: soon" SKILLS_LOCK_WAIT=soon
  # A file where the state directory belongs: the lock cannot be opened, for root too.
  : > "$F/state"
  expect_refused 7 "lock directory cannot be created" "cannot open the installer lock in $F/state/iuliandita-skills" \
    XDG_STATE_HOME="$F/state"
}

# json_refusal CODE LABEL MESSAGE [VAR=value...]: one object, ok false, the message in errors.
json_refusal() {
  local code="$1" label="$2" message="$3"
  shift 3
  run_update_json "$@"
  expect_rc "$code" "json $label"
  json_check "$OUT" "d['ok'] is False and d['command'] == 'update' and any('$message' in e for e in d['errors'])" "json $label"
}

test_json_refusals() {
  local holder
  new_fixture --tool claude
  : > "$F/repo/stray"
  json_refusal 4 "source check" "uncommitted or untracked changes"
  json_check "$OUT" 'd["verify_signature"] is False' "json source check carries verify_signature"
  rm "$F/repo/stray"

  ( exec 8>>"$H/.local/state/iuliandita-skills/install.lock"; flock 8; : > "$F/held"; exec sleep 30 ) &
  holder=$!
  for _ in $(seq 100); do [[ -e "$F/held" ]] && break; sleep 0.1; done
  json_refusal 3 "held lock" "another install.sh run holds"
  kill "$holder"
  wait "$holder" 2>/dev/null || true

  mv "$F/origin.git" "$F/gone.git"
  json_refusal 5 "fetch failure" "fetch failed"
  mv "$F/gone.git" "$F/origin.git"

  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  json_refusal 1 "failure after the fast-forward" "rerun install.sh --update to complete the install" \
    SKILLS_INSTALL_FAULT=stage:docker
  [[ "$(repo_head)" == "$(dev_head)" ]] || fail "json exit 1 case did not move HEAD"

  printf '\nif then\n' >> "$F/dev/install.sh"
  publish
  json_refusal 8 "broken installer" "is missing or does not parse"
}

# ── Signature verification ────────────────────────────────────────────
# The user's keyring is $H/.gnupg, which gpg finds through HOME alone. The
# publisher signs from $F/signer, whose public key the user imported, or from
# $F/stranger, whose key the user never saw.
gpg_fixture() {
  local name
  mkdir -m 700 "$H/.gnupg"
  for name in signer stranger; do
    mkdir -m 700 "$F/$name"
    isolated "$H" GNUPGHOME="$F/$name" gpg --batch --quiet --pinentry-mode loopback --passphrase '' \
      --quick-generate-key "$name <$name@example.invalid>" ed25519 sign never 2>"$F/gpg.err" \
      || fail "could not generate the $name key: $(cat "$F/gpg.err")"
  done
  isolated "$H" GNUPGHOME="$F/signer" gpg --batch --quiet --export signer@example.invalid > "$F/signer.pub"
  isolated "$H" gpg --batch --quiet --import "$F/signer.pub" 2>"$F/gpg.err" \
    || fail "could not import the signer key: $(cat "$F/gpg.err")"
}

# publish_signed NAME: commit as NAME (signer or stranger) and push.
publish_signed() {
  g -C "$F/dev" add -A
  isolated "$H" GNUPGHOME="$F/$1" git -C "$F/dev" "${GIT_ID[@]}" -c "user.signingkey=$1@example.invalid" \
    commit -q -S -m "signed by $1" 2>"$F/gpg.err" || fail "could not sign as $1: $(cat "$F/gpg.err")"
  g -C "$F/dev" push -q origin main
}

# The published installer leaves $HOME/marker when --update hands off to it.
mark_fetched_installer() {
  python3 - "$F/dev/install.sh" <<'PY'
import sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
hook = 'if [[ "${1:-}" == --apply-update ]]; then printf \'ran\\n\' >> "$HOME/marker"; fi\n'
assert "set -euo pipefail\n" in text
text = text.replace("set -euo pipefail\n", "set -euo pipefail\n" + hook, 1)
open(path, "w", encoding="utf-8").write(text)
PY
}

test_verification_is_off_by_default() {
  new_fixture --tool claude
  ! grep -q '^verify_signature=' "$H/.config/iuliandita-skills/install.conf" \
    || fail "a default --save wrote verify_signature: $(cat "$H/.config/iuliandita-skills/install.conf")"
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish unsigned
  run_update
  expect_rc 0 "config without verify_signature"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "config without verify_signature: last line: $OUT"
  grep -q ' update: signature verification: off ' <<< "$OUT" || fail "verification state not printed as off: $OUT"

  # Turned on, an unsigned commit is refused before any verifier is needed.
  printf 'verify_signature=true\n' >> "$H/.config/iuliandita-skills/install.conf"
  printf 'again\n' >> "$F/dev/skills/docker/SKILL.md"
  publish unsigned
  expect_refused 9 "hand-set key, unsigned commit" "is not signed and the saved config requires a signature"
  grep -q ' update: signature verification: on ' <<< "$OUT" || fail "verification state not printed as on: $OUT"
  conf_set verify_signature maybe
  expect_refused 2 "bad verify_signature" "verify_signature must be true or false"
}

test_signature_verification() {
  local conf
  if [[ "$HAVE_GPG" != true ]]; then
    printf 'SKIP: gpg not found; signature verification tests not run\n' >&2
    return 0
  fi
  new_fixture --tool claude --verify-signature
  conf="$H/.config/iuliandita-skills/install.conf"
  grep -qx 'verify_signature=true' "$conf" || fail "--save --verify-signature not recorded: $(cat "$conf")"
  gpg_fixture
  mark_fetched_installer

  publish unsigned
  expect_refused 9 "unsigned commit" "is not signed and the saved config requires a signature"
  [[ ! -e "$H/marker" ]] || fail "unsigned commit: the fetched installer ran"

  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish_signed stranger
  expect_refused 9 "key not in the keyring" "git verify-commit did not accept upstream"
  [[ ! -e "$H/marker" ]] || fail "key not in the keyring: the fetched installer ran"
  json_refusal 9 "signature refusal" "git verify-commit did not accept upstream"
  json_check "$OUT" 'd["verify_signature"] is True' "json signature refusal carries verify_signature"
  [[ ! -e "$H/marker" ]] || fail "json signature refusal: the fetched installer ran"

  path_without "$F/no-gpg" gpg
  expect_refused 10 "gpg absent" "gpg is required to check the openpgp signature" PATH="$F/no-gpg"
  [[ ! -e "$H/marker" ]] || fail "gpg absent: the fetched installer ran"

  # The signer's key is in the keyring with no trust assigned: that is enough.
  printf 'more\n' >> "$F/dev/skills/docker/SKILL.md"
  publish_signed signer
  run_update
  expect_rc 0 "trusted signature"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "trusted signature: last line: $OUT"
  grep -q ' update: signature verification: on ' <<< "$OUT" || fail "verification state not printed as on: $OUT"
  grep -q ' update: signature accepted on ' <<< "$OUT" || fail "accepted signature not reported: $OUT"
  [[ "$(repo_head)" == "$(dev_head)" ]] || fail "trusted signature: checkout not fast-forwarded"
  [[ "$(wc -l < "$H/marker")" -eq 1 ]] || fail "trusted signature: the fetched installer did not run once"
  cmp -s "$F/dev/skills/docker/SKILL.md" "$H/.claude/skills/docker/SKILL.md" || fail "trusted signature: docker not updated"

  run_update
  expect_rc 0 "current with verification on"
  [[ "$(last_line)" == "update: ok current" ]] || fail "current with verification on: $OUT"

  # The selection rewrite after an update keeps the opt-in.
  new_fixture --tool claude --verify-signature docker git
  conf="$H/.config/iuliandita-skills/install.conf"
  gpg_fixture
  conf_set skills docker,git,docker
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish_signed signer
  run_update
  expect_rc 0 "selection rewrite with verification on"
  grep -qx 'skills=docker,git' "$conf" || fail "selection was not rewritten: $(cat "$conf")"
  grep -qx 'verify_signature=true' "$conf" || fail "selection rewrite dropped verify_signature: $(cat "$conf")"
}

test_link_mode() {
  new_fixture --tool claude,cursor --link
  printf 'upstream\n' >> "$F/dev/skills/docker/SKILL.md"
  publish
  run_update
  expect_rc 0 "link mode update"
  [[ "$(last_line)" =~ $OK_RANGE ]] || fail "link mode update: $OUT"
  cmp -s "$F/dev/skills/docker/SKILL.md" "$H/.agents/skills/docker/SKILL.md" || fail "canonical copy not updated"
  [[ "$(readlink "$H/.claude/skills/docker")" == "$H/.agents/skills/docker" ]] || fail "claude link changed"

  rm "$H/.claude/skills/git"
  run_update
  expect_rc 0 "missing link"
  [[ "$(readlink "$H/.claude/skills/git")" == "$H/.agents/skills/git" ]] || fail "missing link not recreated"

  rm "$H/.cursor/skills/git"
  cp -R "$H/.agents/skills/git" "$H/.cursor/skills/git"
  run_update
  expect_rc 6 "copy where a link belongs"
  grep -q "is not a link to $H/.agents/skills/git" <<< "$OUT" || fail "link skip not explained: $OUT"
  [[ -d "$H/.cursor/skills/git" && ! -L "$H/.cursor/skills/git" ]] || fail "user copy replaced"
}

test_opencode_new_skill_is_allowed() {
  new_fixture --tool opencode
  cp -R "$F/dev/skills/docker" "$F/dev/skills/extra"
  sed -i.bak 's/^name: docker$/name: extra/' "$F/dev/skills/extra/SKILL.md"
  rm "$F/dev/skills/extra/SKILL.md.bak"
  publish
  run_update
  expect_rc 0 "opencode update"
  python3 - "$H/.config/opencode/opencode.json" <<'PY' || fail "new skill not allowed in opencode.json"
import json
import sys

assert json.load(open(sys.argv[1], encoding="utf-8"))["permission"]["skill"]["extra"] == "allow"
PY
}

test_current_is_a_noop
test_json_output
test_changed_skill_is_replaced_and_backed_up
test_rename_and_symlink_target_changes_are_detected
test_new_skill_is_installed
test_saved_duplicates_and_kept_renames
test_local_modification_is_kept
test_legacy_v1_records
test_source_checks
test_update_requires_the_checkout_root
test_selection_rewrite_failure_exits_1
test_fast_forward_failure_changes_nothing
test_config_and_invocation_errors
test_every_override_variable_is_refused
test_held_lock_exits_3
test_concurrent_updates_one_proceeds
test_fetch_timeout_and_signal
test_prompts_fail_instead_of_hanging
test_fetch_output_hides_the_remote
test_updated_installer_runs_once_holding_the_lock
test_broken_new_installer_exits_8
test_apply_faults_then_rerun
test_edit_after_interrupted_update_is_kept
test_lock_publication_fault_keeps_ownership
test_missing_dependencies_exit_10
test_missing_git_or_python3_exits_10
test_lock_wait_and_lock_dir_errors
test_json_refusals
test_verification_is_off_by_default
test_signature_verification
test_link_mode
test_opencode_new_skill_is_allowed

printf 'update tests passed\n'
