# DSM Footguns and Diagnostic Hygiene

Read before any repair attempt or any change to a production unit. Most entries here come from a
real recovery; the rest are DSM behaviors that reliably mislead.

## Contents

- Never do these on a damaged Synology btrfs volume
- The circularity, stated once
- Diagnostic hygiene
- Shell traps on DSM
- Behavior of a damaged volume
- DSM behaviors that mislead
- Remote work discipline
- Environment facts

## Never do these on a damaged Synology btrfs volume

- **`btrfs check --repair --init-extent-tree`.** Observed twice on an overlay, with a locally patched
  btrfs-progs 6.15: it completed a full scan, reported a zero-entry **chunk tree** node, aborted
  (`BUG_ON` in `btrfs_try_chunk_alloc`), and the overlay no longer mounted (`open_ctree failed`). Salvage from that state was not attempted, so plan as if there is none.
- **`mount -o clear_cache`, unconditionally.** Establishing that the free space tree is not the
  damaged structure is exactly what a damaged filesystem prevents. Clearing the tree
  frees its own blocks, which can require the damaged metadata. In the source recovery the transaction
  aborted *during mount*, after which that overlay failed `open_ctree` entirely.
- **Any repair that did not run on a dm-snapshot overlay first.** Hard refusal 3 in `SKILL.md` has the
  full rule and what is allowed on the origin.
- **`mdadm --assemble --force` or `--create` as an opening move.** Event counts diverge on a
  broken array; force-assembly picks a generation silently, and `--create` overwrites superblocks.

## The circularity, stated once

Every "remove the damaged derived tree" operation must **free the blocks that tree occupies**,
and freeing extents requires reading extent-tree and free-space metadata. If the damage sits in
that path, every removal route fails through the damage.

Approaches that *ignore* the damaged structure - feature bits, mount options, skip flags - can
succeed where approaches that *remove* it cannot. Reach for the ignoring lever first.

## Diagnostic hygiene

- **When a diagnostic returns nothing, suspect the diagnostic first.** Empty output on a system
  you know is broken is a broken check far more often than a clean result.
- **`dmesg` ring buffers wrap.** A flood of one message hides everything else. Diff full
  snapshots rather than tracking line offsets.
- **Grepping one error pattern that has stopped does not mean the problem stopped.** Grep the
  actual failing message, not the one you first noticed.
- **A cascade of identical errors is usually one root cause plus N consequences.** Find the first
  occurrence and read what preceded it.
- **A survey without an inode-reading predicate can report a corrupt filesystem as clean.**
  Bare `find <dir>` may list files without reading their inodes, and `find <dir> -type f` is not a
  reliable fix - `-type` may be answered from `readdir`'s `d_type` with no `stat`. Use `-size +0` or
  `-printf '%s\n'`. That mistake produced a false "0.00% damaged" result across 44 TB.
- **DSM's health banners are derived state.** Verify the mount, the array, and the filesystem
  directly rather than trusting the UI's summary.
- **Distinguish "unreachable" from "not present".** A permission error, a stopped service, and a
  missing resource all look alike if stderr is discarded. Never `2>/dev/null` a diagnostic whose
  failure reason matters.

## Shell traps on DSM

- `/bin/sh` is ash. No process substitution `<(...)`, no bash arrays, no `[[ ]]` in scripts DSM
  invokes.
- `sh -euxc '...'` is terminated by any apostrophe inside it, including one in an English
  comment. Match text with a regex (`Shouldn.t`) or avoid the word.
- Redirections in `sudo cmd 2>file` are performed by the *calling* shell, so a root-owned
  leftover file makes the whole command fail before `sudo` even runs. Wrap it: `sudo sh -c '...'`.
- `grep -c pattern file || echo 0` emits `0` twice when there are no matches.
- `/tmp` is `noexec`. A copied binary fails with "Permission denied" that looks like an
  ownership problem.
- `scp` without `-O` fails with `subsystem request failed` because the sftp subsystem is disabled.
- Never `pkill -f <pattern>` where the pattern appears in your own command line. Put the logic in
  a script file so the pattern is not in a live cmdline.
- SSH sessions land in `/volume1/homes/<user>`, so `umount /volume1` reports "target is busy"
  against your own shell. `cd /` first.

## Behavior of a damaged volume

- **`remount,rw` is refused once btrfs has forced read-only.** A full unmount and fresh mount is
  required, which means stopping packages and services.
- **btrfs forcing read-only is protective**, not additional damage. Treat it as the filesystem
  doing its job.
- **No write is safe on a damaged volume.** Any commit that frees an extent in the damaged region
  aborts the transaction. In the source recovery a create/fsync/delete test and ten idle minutes
  passed on an overlay, and the real volume still aborted 19 seconds after a later boot, with a
  package starting whose own subvolume was dead. A short test that passes proves nothing about the
  next service. Keep the source read-only until evacuation is done.
- **An abort poisons the mount.** After btrfs forces read-only, metadata can become progressively
  unreadable while the volume stays mounted, and copies made in that state can miss files without
  an error. Copy the irreplaceable first, then copy again from a fresh read-only mount and compare.
- **Stock-tool corruption reports are not evidence.** Mainline's tree-checker rejects Synology's
  private root flags, and mainline `check` complains about private trees 202/203/205/206, which
  hold reconstructible derived data. Both are expected noise on a healthy Synology volume. I/O and
  checksum errors in the same output are not noise.

## DSM behaviors that mislead

- **`/etc/fstab` is regenerated at boot.** Hand-edited mount options vanish silently.
- **`syno_poweroff_task` exists on DSM 6 but not DSM 7.1+.** Scripts and forum posts that use it
  fail confusingly on modern DSM.
- **Package dependencies resurrect disabled packages.** `grep -h install_dep_packages
  /var/packages/*/INFO` before assuming a `synopkg disable` held.
- **DSM 7 disallows direct root SSH.** Guides written for DSM 6 fail at the first step; use
  `sudo -i`.
- **Home directories live on the data volume.** When `/volume1` is down, key-based SSH auth
  breaks because `authorized_keys` is unreadable. Have a password-capable admin account and, on
  a unit you may need to recover, console or serial access.
- **DSM's firewall and network config are owned by DSM.** Direct iptables edits do not persist.
- **`btrfs check --repair` can wait for confirmation.** Follow the procedure in
  `btrfs-recovery.md` and verify that the target is the overlay and the origin is unmounted
  before running or confirming a repair.

## Remote work discipline

- Detach long-running commands that need no input: `setsid nohup <cmd> > log 2>&1 < /dev/null &`.
  For interactive repair, use a persistent console or terminal multiplexer so a lost SSH
  connection does not interrupt the repair or hide its prompt.
- Take the sampled origin fingerprint before starting and re-verify it after (see the overlay
  procedure in `btrfs-recovery.md`). It detects changes only in the sampled windows, not across
  the whole device. Verify the overlay mapping separately, and that the origin is unmounted.
- Log to a file on persistent storage, not to the terminal. The terminal is the least durable
  place the output can live.

## Environment facts

Observed on a DS415+ running DSM 7.1.1 (avoton). The mechanisms hold broadly, but re-check any
row that a decision rests on - `scp -O`, in particular, follows from DSM's SFTP service being
off, which is a toggle rather than a fixed property.

| Fact | Consequence |
|---|---|
| `/tmp` is `noexec` | Deploy binaries to `/root/` or a package dir |
| sftp subsystem disabled | `scp` needs `-O` (legacy protocol) or it fails with `subsystem request failed` |
| User homes live on the data volume (`/volume1/homes/<user>`) | If the volume is down, key auth breaks (`authorized_keys` unreadable) and login prints `Could not chdir to home directory` |
| Every SSH session lands in the home dir | `umount /volume1` fails with "target is busy". Always `cd /` first |
| `/bin/sh` is ash | No bashisms, no process substitution `<(...)` |
| Missing tools | `fuser`, `mountpoint`, `modinfo`, `lsof` absent - read `/proc` directly |
| Present tools | `python3`, `mdadm`, `dmsetup`, `losetup`, `truncate`, `blockdev`, `btrfs`, `systemctl`, `smartctl` |
| Root login | DSM 7 disables direct root SSH. Log in as an admin user and `sudo -i` |
| `/etc/fstab` is regenerated at boot | Hand-edited mount options do not persist |
| `syno_poweroff_task` | Exists on DSM 6, **not** on DSM 7.1+. Stop packages and services individually |
| Defaults live in `/etc.defaults/` | Edits there survive DSM updates better than `/etc/`; both can be overwritten by a major upgrade |

Read `references/dsm-cli.md` for the command reference (packages, services, shares, users,
indexing, logs, SMART, notifications).
