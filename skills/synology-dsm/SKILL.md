---
name: synology-dsm
description: >
  Synology DSM NAS over SSH: shares, packages, users, storage pools, RAID, crashed or read-only volumes, btrfs recovery, Container Manager.
license: MIT
compatibility: "Requires SSH access to a Synology NAS running DSM 7, with an admin account for sudo. DSM 6 differences are noted but not covered in depth"
metadata:
  source: iuliandita/skills
  date_added: "2026-07-27"
  effort: high
  argument_hint: "[task-or-host-or-volume]"
---

# Synology DSM: Administration and btrfs Recovery

Operate Synology NAS appliances over SSH: package and service control, storage stack
inspection, snapshots and backups, and recovery of btrfs volumes that will not mount.

DSM is a Linux appliance with a heavily modified btrfs and a userspace that regenerates its own
config. Two facts drive most of this skill: **DSM's btrfs on-disk format is newer than the
btrfs-progs DSM ships and diverges from mainline**, so stock tools report healthy volumes as
corrupt; and **DSM regenerates `/etc/fstab` and package state at boot**, so hand edits do not
survive.

**Target versions**: see `references/versions.md` (verified per the receipt date
in that file). Do not restate version numbers here.

- Userspace `btrfs` on the appliance is old (v4.0 on DSM 7.1 avoton). Check with `btrfs --version`
  before assuming a subcommand exists

DSM 7.1.x and earlier do not appear in current advisories' fixed-version lists; treat them as
unpatched. That is a reason to plan an upgrade, not to run one on a unit with a broken volume.

Verify the actual build before quoting any of this: `cat /etc.defaults/VERSION`.

## When to use

- Any task on a Synology NAS over SSH: shares, packages, services, users, storage pools
- A volume that will not mount, shows "Volume Crashed", or has gone read-only
- btrfs work on a Synology volume, including snapshots, subvolume flags, and offline recovery
- Deciding whether a DSM warning is real damage or a stock-tool false positive
- Planning disk replacement, RAID repair, or a migration between Synology units
- Hardening DSM: SSH, admin accounts, firewall, package exposure

## When NOT to use

- Generic Linux administration on a normal distro - use **debian-ubuntu**, **arch-linux**,
  **rhel-fedora**, **nixos**. DSM 7 is Debian-derived, but its package manager and config
  regeneration do not behave like apt
- Mainline btrfs on a normal Linux host - Synology's format divergences do not apply there
- Docker Compose authoring, image builds, registry work (Container Manager runs stock Docker) -
  use **docker** for the container content, this skill only for DSM-side paths, permissions, and
  package lifecycle
- Router, VLAN, DNS, VPN, or reverse proxy design around the NAS - use **networking**; the
  appliance's own interfaces stay here
- OPNsense/pfSense appliances - use **opnsense-pfsense**
- Kubernetes storage that happens to point at a Synology CSI target - use **kubernetes**
- Application security review or dependency scanning - use **security-audit**; appliance
  hardening and DSM-specific exposure stay here
- Localizing a live outage across an unknown stack - use **debug-triage** first, then come back here
- Proxmox, libvirt, or generic hypervisor work - use **virtualization**; the DSM
  Virtual Machine Manager package stays here

## AI Self-Check

Before returning any DSM command, verify. When no SSH session exists yet - the common case when
answering a question - the appliance-state items convert into the first commands the user runs,
in this order, rather than being skipped:

- [ ] DSM major version confirmed (`cat /etc.defaults/VERSION`) - DSM 6 and DSM 7 differ in
  service control, root login, and available tools
- [ ] No command from the hard-refusal list below
- [ ] Destructive storage operations run against a dm-snapshot overlay, not the live device
- [ ] Any `mount`, `mdadm`, `dmsetup`, or `btrfs` write path stated with its blast radius
- [ ] `cd /` before anything that unmounts `/volume1` (SSH sessions land in the home dir on it)
- [ ] Shell syntax is ash-compatible (`/bin/sh` is ash - no process substitution, no bashisms)
- [ ] Long-running jobs wrapped in `setsid nohup ... < /dev/null &`, not attached to the SSH session
- [ ] Binaries deployed to `/root/` or a package dir, never `/tmp` (`noexec`)
- [ ] Tool presence checked, not assumed - `lsof`, `fuser`, `mountpoint`, `modinfo` are absent
- [ ] Config edits target files DSM does not regenerate, or the regeneration is accounted for
- [ ] Backup or snapshot state verified before any repair, not after
- [ ] **Hidden state identified**: DSM version, model, package dependencies, mounted volumes, and prior repair attempts are made explicit before acting
- [ ] **Verification is real**: checks exercise the actual mount, service, or filesystem rather than reading a DSM banner
- [ ] **Spec claims verified**: claims about DSM behavior are checked against the appliance or Synology's GPL kernel source, not recalled
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

---

## Hard refusals

These are rules, not suggestions. Rules 1 and 2 were observed in one real recovery, on a dm-snapshot
overlay: each left the overlay unmountable. Rule 3 is why that cost nothing. Rules 4 to 6 are risks,
not observed losses.

1. **Never run `btrfs check --repair --init-extent-tree` on a Synology volume.** Observed twice on an
   overlay, with btrfs-progs 6.15 carrying a Synology root-flag patch and three local crash fixes:
   the scan completed, the tool reported a zero-entry chunk-tree node and aborted (`BUG_ON` in
   `btrfs_try_chunk_alloc`), and the overlay no longer mounted (`open_ctree failed`). Whether the
   option or the patches caused it is unknown. Salvage from that state (`btrfs restore`,
   `btrfs rescue chunk-recover`) was not attempted, so plan as if there is none.
2. **Never `mount -o clear_cache` on a damaged volume.** Unconditional, because proving the free
   space tree is *not* the damaged structure is exactly what a damaged filesystem prevents.
   Clearing the tree frees its own blocks, which can require the very metadata that is damaged. In the
   source recovery the transaction aborted during mount, and that overlay then failed `open_ctree`
   entirely - worse than before.
3. **No repair of any kind without a dm-snapshot overlay in place.** One named exception: when
   there is no usable backup, read-only mount attempts with `nologreplay` are permitted on the bare
   origin to reach evacuation. Without `nologreplay` even a read-only mount can replay the log
   tree, which is a write. Everything else goes through the overlay first. A change that worked there may
   be repeated on the origin only after the data is evacuated and the copies are checked, and only with
   the user's explicit approval for that one write. See `references/btrfs-recovery.md`.
4. **Never click "Repair" in DSM on a crashed volume before identifying which layer failed.**
   The banner does not distinguish mdadm degradation from btrfs read-only. Repair at the wrong
   layer writes to every disk in the pool.
5. **Never run `mdadm --assemble --force` or `--create` as a first move on a suspect array.**
   Force-assembly with stale event counts silently picks a wrong parity generation.
6. **Never enable Telnet, including as an SSH workaround.** CVE-2026-32746 is an unauthenticated
   RCE in DSM's telnetd (CVSS 9.8). If SSH is unusable, use the console or DSM's UI.

Confirm with the user before any RAID repair, volume delete, DSM update, disk removal,
package uninstall, or reboot of a production unit. All of these are outward-facing or
irreversible. When running unattended with no one to ask, stop and report what needs approval -
never proceed on a default.

---

## Environment facts

The fact and consequence table observed on a DS415+ running DSM 7.1.1 is in `references/gotchas.md`; re-check any row a decision rests on.

---

## Workflow

Copy this checklist and track progress (an unmountable volume follows "Recovery first moves"):

```markdown
- [ ] Step 1: DSM version, build, and platform recorded
- [ ] Step 2: Storage stack read bottom-up (disks, md, LVM, btrfs)
- [ ] Step 3: Symptom routed to the matching reference
- [ ] Step 4: Blast radius and rollback stated before any write
- [ ] Step 5: Result verified on the runtime (on failure, return to Step 2)
```

### Step 1: Identify the appliance before anything else

```sh
cat /etc.defaults/VERSION                  # productversion, buildnumber, majorversion
grep unique /etc.defaults/synoinfo.conf    # platform, e.g. synology_avoton_415+
uname -a                                   # kernel (3.10.x, 4.4.x, or 5.10.x depending on platform)
synopkg list --name                        # installed packages
```

Model and build determine which GPL kernel source to read, which btrfs features exist, and
whether DSM 6 or DSM 7 semantics apply. Do not skip this step to save a round trip - almost
every later decision depends on it.

### Step 2: Establish the storage picture

```sh
cat /proc/mdstat                           # all md arrays, degraded state, resync progress
sudo vgs; sudo lvs                         # LVM layer
sudo btrfs filesystem show                 # filesystems and devices
grep btrfs /proc/mounts                    # every btrfs mount, with device and options
```

Volumes are normally at `/volumeN`, but a rescue mount can be anywhere, so read the whole list. Only
once a mount point is in it, ask for its usage. On a missing mount `df` reports the system disk:

```sh
sudo btrfs filesystem usage /volume1       # data vs metadata allocation
df -h /volume1
```

The stack is `/dev/sdX3 -> mdN (RAID) -> vgN/volume_N -> cachedev_N (flashcache shim) -> btrfs`.
`md0` (system, ~8 GB) and `md1` (swap, ~2 GB) are RAID1 across **all** disks and are commonly
found degraded and ignored for months. Check them separately. Before re-adding a member, establish
which members are current (`mdadm --examine`), then watch the resync in `/proc/mdstat`.

Read `references/storage-and-backup.md` for SHR, disk replacement, compatibility database,
snapshots, and backup verification.

### Step 3: Route on symptom

| Symptom | Route |
|---|---|
| Volume mounts, DSM is healthy, routine task | `references/dsm-cli.md` |
| Degraded array, disk replaced, pool repair | `references/storage-and-backup.md` |
| Volume read-only, "Volume Crashed", will not mount | `references/gotchas.md`, then `references/storage-and-backup.md` section 4 **first** - the banner does not say which layer failed. Only once the array and LV are confirmed healthy does it become `references/btrfs-recovery.md` |
| Stock `btrfs` reports corruption but the volume mounts and reads fine | Likely a Synology format divergence, not damage. `references/btrfs-recovery.md`, section on private trees |
| Package keeps restarting after being disabled | Dependency resurrection - `references/dsm-cli.md` |

### Step 4: Change with a stated blast radius

Before any write: state what is affected, whether it is reversible, and what the rollback is.
Discarding an overlay reverses only what was written through that overlay. Direct changes to the
origin, RAID, LVM or other devices need their own recovery plan and a verified backup. If an operation
has no reliable rollback, say so before running it.

### Step 5: Verify against the runtime, not the UI

DSM's banners lag reality and its health status is derived. Verify the thing itself:

```sh
awk '$2 == "/volume1"' /proc/mounts            # actually mounted, and rw or ro? no output: not mounted
sudo btrfs filesystem usage /volume1           # metadata headroom
sudo dmesg | tail -100                         # kernel truth about the mount
synopkg status <Pkg>                           # package state as JSON
```

Run a damage survey only on a read-only mount or on the overlay, and only after urgent data is
copied. On a read-write mount the walk updates atime, which is a write, and can abort a damaged
volume; everything read after an abort is unreliable. Commands and how to tell that a detached
survey finished are in `references/btrfs-recovery.md` section 14.

Bare `find <dir>` may list files without reading their inodes, so it can report a badly damaged
filesystem as clean. `-type f` is not a reliable fix, because `find` may answer it from `readdir`. Use a
predicate that needs inode data - `-size +0`, `-printf '%s\n'`, `-newer <ref>` - and keep stderr,
since the EIO lines are the finding. If verification fails, return to Step 2.

---

## Recovery first moves

**Establish the goal before the sequence.** With a verified backup, the goal is repair. Without
one, the goal is **evacuation**: get the data off a read-only mount first, and treat repair as a
later, optional problem. Buying destination disks is cheaper than a recovery lab. Ask which
situation the user is in; do not assume.

When a volume will not mount, do these in order. Details in `references/btrfs-recovery.md`;
read `references/gotchas.md` before the first write of any kind.

**The branch that decides the order:** with a verified backup, build the overlay first and run
every mount attempt against it. Without one, take the named exception in hard refusal 3 -
read-only attempts with `nologreplay` on the bare origin, because evacuation beats purity. If the
disks themselves are dropping out or logging I/O errors, stop: fix power and cabling first, and with
irreplaceable data get recovery or imaging advice before any more reads.

1. **Stop writing.** Do not repair, do not reboot repeatedly, do not let DSM auto-repair. Do not
   update DSM on a unit with a broken volume.
2. **Identify version and platform** (Step 1 above), and confirm the failure is above the RAID
   layer (`references/storage-and-backup.md` section 4).
3. **Try the cheap read-only mount options**, one at a time, reading `dmesg` after each failure and
   stopping at the first success. If `dmesg` shows `failed to load usrquota subtree`, go straight to
   `-o ro,nologreplay,no_quota_tree`; skipping the quota trees is what mounted the source volume. First
   check `grep btrfs /proc/mounts`: the filesystem must not be mounted anywhere already. Never drop
   `nologreplay` on the only copy just because a kernel rejects it.
4. **If a read-only mount succeeds and there is no backup, evacuate now.** Repair decisions get
   easier once the data is elsewhere.
5. **Build a dm-snapshot overlay and fingerprint the origin** before any write attempt. The
   overlay and a mounted origin are mutually exclusive, so this is a branch point, not a step
   that stacks on top of step 3.
6. **Read the GPL kernel source** for the nearest published release family when the cheap options
   fail (the archive carries families such as `7.4-90080`, `7.3-86009`, `7.2-72806`, `7.1.1-42962`,
   not every build; the full list is in `references/btrfs-recovery.md` section 8):
   `https://archive.synology.com/download/ToolChain/Synology%20NAS%20GPL%20Source/<VER>-<BUILD>/`
   Extract `fs/btrfs/` and read `ctree.h`, `disk-io.c`, `super.c`, `usrquota.c`. It converts a
   black box into a documented system, and twenty minutes there beats hours of probing.
7. **Only then** consider offline tools, and only a patched btrfs-progs build, against the overlay.

---

## Packages and services

```sh
synopkg list --name                  # installed packages (no --started on 7.1)
synopkg status <Pkg>                 # JSON status
synopkg stop|start <Pkg>
synopkg enable|disable <Pkg>         # autostart marker in /var/packages/<Pkg>/enabled
systemctl stop pkgctl-<Pkg>.service  # the underlying unit
```

**Package dependencies resurrect packages.** `synopkg disable` is not enough if another
installed package declares the target in `install_dep_packages`:

```sh
grep -h install_dep_packages /var/packages/*/INFO
```

Synology Drive declares SynoFinder, so SynoFinder restarts within a minute of being disabled.
When the goal is "stop indexing this share", use the indexer's own control tool rather than
fighting the package manager - see `references/dsm-cli.md`.

---

## Security

- Keep Telnet disabled (CVE-2026-32746, CVSS 9.8, unauthenticated RCE in DSM's telnetd)
- Disable the default `admin` account; use a named admin with 2FA
- Move SSH off 22 only as noise reduction, not as a control; restrict by firewall rule instead
- Do not expose DSM's web UI directly to the internet. QuickConnect and DDNS both widen exposure;
  prefer a VPN into the LAN
- Patch level matters more than version line: 7.3 LTS with current patches is a supported
  posture, 7.2.1 without them is not
- Snapshots are not backups until they are replicated off the unit. Immutable (WORM) snapshots,
  introduced in DSM 7.2, resist an admin-account compromise; ordinary snapshots do not
- Package exposure is the real attack surface: MailPlus, Photos, and Drive carry most advisories.
  Uninstall what is unused

## Restore drills

Restore representative files and application data to a separate destination, never over live data for a drill. Verify contents, permissions, encryption-key access, and application readability; measure recovery time and data loss against the required RTO/RPO. Record the backup selected, checks, and cleanup. A healthy backup task alone does not prove recovery.

## Performance

- Check `btrfs filesystem usage` metadata headroom before blaming disks. A metadata-full btrfs
  behaves like a failing filesystem while every disk is healthy
- Indexing (`synoindexd`, `synoelasticd`) and Photos face-recognition dominate CPU on small units;
  pause per share rather than disabling packages
- `synoindexd` and snapshot deletion both spike I/O; do not benchmark during either
- SHR/RAID5 resync and btrfs balance are both throughput killers - check `/proc/mdstat` before
  investigating "slow NAS" complaints

---

## Reference Files

- `references/dsm-cli.md` - DSM command surface: packages, services, shares, users, network,
  indexing, logs, notifications, SMART, DSM API. Read for any routine administration task.
- `references/storage-and-backup.md` - SHR and the RAID/LVM/btrfs stack, disk replacement,
  drive compatibility database, snapshots, Hyper Backup, restore verification. Read when the
  task touches disks, pools, snapshots, or backups.
- `references/btrfs-recovery.md` - Synology's btrfs divergences (private root flags, private
  trees, private mount options, the usrquota mount trap), dm-snapshot overlay procedure, mount
  escalation ladder, tool matrix, btrfs-progs bugs, subvolume flag ioctls. Read when a volume
  will not mount or when stock tools report corruption.
- `references/gotchas.md` - footguns, diagnostic hygiene, ash shell traps, behavior of a
  damaged volume. Read before any repair attempt.

## Output Contract

Follow `references/output-contract.md` when asked to analyze, review, audit, or improve an
existing system (health review, recovery post-mortem, hardening audit); answer questions, run
routine commands, and explain behavior without it. Bucket: `audits`.

## Rules

The hard refusals above are rules too; this list adds the constraints they do not cover.

1. **Read Synology's GPL kernel source for the exact build before deep recovery work when it is
   published.** If no exact drop exists, the closest lower published release family may guide
   read-only investigation only; treat every constant and behavior as provisional, do not use it
   to justify a write or repair, and stop for the exact source or recovery-lab advice when it
   disagrees with observed DSM behavior.
2. **Treat mainline-tool corruption reports as unverified.** Synology's private root flags and
   trees are rejected by mainline's tree-checker. Confirm damage against the DSM kernel's own
   behavior before acting on a stock-tool verdict.
3. **Suspect the diagnostic first when it returns nothing.** Empty output on a damaged system is
   usually a broken check, not a clean result.
4. **Snapshots are not backups.** Verify a restore path off the unit before touching storage.
5. **Detach long jobs from a script file, not an inline command,** so `pkill -f` cannot match
   your own shell (`references/dsm-cli.md`).
