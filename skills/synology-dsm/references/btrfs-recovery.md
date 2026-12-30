# Synology btrfs: Divergences and Recovery

Observed on one DS415+ during a real recovery (DSM 7.1.1-42962, avoton platform, btrfs on
mdraid5), or read from the kernel source of that build. Parts that were never run are marked
**untested**.
Kernel line references are to Synology's published GPL source for that build.

Read this when a Synology volume will not mount, has gone read-only, or when stock btrfs tools
report corruption on a volume that otherwise behaves.

**Build sensitivity.** The mechanisms here (usrquota walking every subvolume, private trees being
derived data, mainline's tree-checker rejecting private flags) hold across Synology builds. The
exact numbers do not necessarily: flag bit positions, tree objectids, the set of accepted mount
options, and the userspace `btrfs` version were read from one build's GPL source
(DSM 7.1.1-42962, avoton, 3.10 kernel). Most DSM 7.x platforms ship a 4.4 kernel; newer ones (e.g. epyc7002/7003, geminilakenk, r1000nk, v1000nk, rtd1619b) ship 5.10. Before acting on
a specific constant, confirm it in the GPL source for the target build (section 8) - that is
cheap and it is the whole reason to download the source.

## Contents

1. Why stock tools lie
2. Private root flags
3. Private trees
4. Mount options
5. The usrquota mount trap
6. Free space tree
7. Superblock
8. GPL source: the highest-value move
9. The dm-snapshot overlay
10. Mount escalation ladder
11. Tool matrix and patched builds
12. btrfs-progs bugs on damaged filesystems
13. Setting Synology subvolume flags from userspace
14. Damage surveying

---

## 1. Why stock tools lie

Synology's on-disk format is **newer than their own userspace tools** and diverges from
mainline's version of the same features. That single sentence explains nearly every tool failure:

- DSM's `/sbin/btrfs` (v4.0 on DSM 7.1) refuses to open the filesystem read-write:
  `unsupported option features (3)`
- Mainline btrfs-progs opens it read-write but its tree-checker rejects Synology's private root
  flags as corruption, so a healthy volume is reported as damaged

Neither verdict is trustworthy on its own. Confirm against the DSM kernel's own behavior.

## 2. Private root flags (`btrfs_root_item.flags`)

```
BTRFS_ROOT_SUBVOL_RDONLY            (1ULL << 0)
BTRFS_ROOT_SUBVOL_HIDE              (1ULL << 32)   0x100000000
BTRFS_ROOT_SUBVOL_NOLOAD_USRQUOTA   (1ULL << 33)   0x200000000
BTRFS_ROOT_SUBVOL_CMPR_RATIO        (1ULL << 34)   0x400000000
BTRFS_ROOT_SUBVOL_DISABLE_QUOTA     (1ULL << 35)   0x800000000
BTRFS_ROOT_SUBVOL_DEAD              (1ULL << 48)
```

Mainline's tree-checker (Linux 5.4+ and matching btrfs-progs) rejects these as corruption. A
volume carrying them is reported as damaged by stock tools even when perfectly healthy.

An offline tool needs these bits allowed in `kernel-shared/tree-checker.c`. Allow only the bits
confirmed in the matching kernel source, and keep the check for everything else:

```c
/* bits 32-35 and 48, from ctree.h of the 7.1.1-42962 avoton kernel */
const u64 valid_root_flags = ... | BTRFS_ROOT_SUBVOL_DEAD | 0xF00000000ULL;
```

The build used in the source recovery allowed every bit from 32 to 59, which weakens a corruption
check in a tool pointed at a damaged filesystem. Do not copy that. Recognizing the flags does not
make mainline repair code Synology-aware.

Userspace-visible equivalents live in `include/uapi/linux/btrfs.h` at the same bit positions:
`BTRFS_SUBVOL_HIDE`, `BTRFS_SUBVOL_NOLOAD_USRQUOTA`, `BTRFS_SUBVOL_CMPR_RATIO`,
`BTRFS_SUBVOL_DISABLE_QUOTA`.

## 3. Private trees

```
 200  BTRFS_USRQUOTA_TREE_OBJECTID
 201  BTRFS_QUOTA_TREE_OBJECTID
 202  BTRFS_BLOCK_GROUP_HINT_TREE_OBJECTID
 203  BTRFS_BLOCK_GROUP_CACHE_TREE_OBJECTID
 205  BTRFS_SYNO_USAGE_TREE_OBJECTID
 206  BTRFS_SYNO_EXTENT_USAGE_TREE_OBJECTID
-206  BTRFS_SYNO_SUBVOL_USAGE_OBJECTID
key type 165 = SYNO_BTRFS_EXTENT_USAGE_KEY
```

**202, 203, 205, and 206 hold derived data** - caches and usage accounting, all reconstructible in
principle. Damage there is not data loss by itself. Mainline tools emit
`Invalid key type(BLOCK_GROUP_ITEM) found in root(203)` and `ignoring invalid key` because they do
not know these trees; that message alone is not evidence of damage. I/O and checksum errors in the
same output are, so read them separately.

Derived does not mean harmless at mount. On this build (`disk-io.c`):

- the root of tree 203 cannot be read: the mount fails or falls back to tree-root recovery
- the root loads but the consistency check fails: `block_group_cache_tree_broken = 1`, a warning,
  and the mount continues
- on a read-write mount the kernel then tries to clean the broken tree, and a failure there fails
  the mount

## 4. Mount options (`fs/btrfs/super.c`)

```
nologreplay                      skips log replay; only with ro (not private, but easy to miss)
no_quota_tree                    forces quota_root/usrquota_root to -ENOENT
block_group_cache_tree
clear_block_group_cache_tree
no_block_group_hint
syno_allocator / clear_syno_allocator
synoacl, synoumounthang=%d
```

`no_quota_tree` cannot be applied on remount, only on a fresh mount.

**`no_quota_tree` is the single most useful recovery option on Synology btrfs.** See section 5
for why.

## 5. The usrquota mount trap

`usrquota_subtree_load_one()` in `fs/btrfs/usrquota.c` walks **every** subvolume at `open_ctree`
time to build accounting. For each subvolume it enumerates `ROOT_REF` children and calls
`btrfs_read_fs_root_no_name()` on each.

If **any single subvolume root node is unreadable**, that call fails, the error propagates, and
`open_ctree` fails. **The entire filesystem becomes unmountable because of one damaged
subvolume.** The kernel tries to degrade (`usrquota disabled due to faield to load tree` - the
typo is Synology's) but still fails the mount.

The control flow detail that matters: the per-subvolume skip flag is checked when a subvolume is
*dequeued*:

```c
update_queue:
    if (btrfs_root_noload_usrquota(subvol_root))
        goto out;
```

but a child's root is read inside the **parent's** enumeration loop, before anything checks the
child's flags. Therefore:

- Setting `NOLOAD_USRQUOTA` on the damaged subvolume does **not** help
- Setting it on the **parent** does, because the parent returns before enumerating children

On the source NAS DSM mounted subvolume **256** (`@syno`) as the volume root, and it was the parent of
the shared folders. The btrfs top level itself is ID 5, where the walk starts. Confirm the ID and the
parent relationship with `btrfs subvolume list -p` before using the ioctl in section 13.

`dmesg` names this failure: `failed to load usrquota subtree <id>`, followed by `open_ctree failed`.

Cost: usrquota accounting is not loaded for anything beneath, so do not trust per-share quota or DSM
usage figures afterwards. The flag can be cleared again.

## 6. Free space tree

`compat_ro_flags` bit 0 = `FREE_SPACE_TREE`, bit 1 = `FREE_SPACE_TREE_VALID`, so a normal
Synology volume shows `0x3`.

Mount-time behavior:

```c
if (CLEAR_CACHE && compat_ro(FREE_SPACE_TREE))        clear_free_space_tree = 1;
else if (compat_ro(FREE_SPACE_TREE) && !compat_ro(FREE_SPACE_TREE_VALID)) {
    btrfs_warn("free space tree is invalid");         clear_free_space_tree = 1;
}
```

Note the second branch: on a read-write mount the kernel tries to clear an *invalid* free space tree
with no mount option at all. That only happens if the tree root loads, it can fail or abort, and a
read-only mount returns before it. If `FREE_SPACE_TREE_VALID` is set, the kernel trusts the tree.

**Clearing the valid bit is not a safe alternative to `clear_cache`.** Both branches set the same
`clear_free_space_tree = 1` and converge on one call to `btrfs_clear_free_space_tree()`, so
clearing the bit reaches the exact code path that hard refusal 2 bans, with the same failure mode
(freeing the tree's own blocks through the damage). Treat it as covered by that refusal. The
useful part of this section is diagnostic: `compat_ro_flags` tells you whether the kernel already
considers the tree invalid and is trying to rebuild it on its own.

## 7. Superblock

Standard btrfs layout. Field offsets used in practice:

```
0    csum[32]        (crc32c, little-endian, in the first 4 bytes)
64   magic  "_BHRfS_M" (0x4D5F53665248425F)
180  compat_ro_flags
188  incompat_flags
196  csum_type
```

Primary at 0x10000 (64 KiB); mirrors at 0x4000000 (64 MiB) and 0x4000000000 (256 GiB), and only
those that fall within the device - btrfs keeps at most three copies (`BTRFS_SUPER_MIRROR_MAX`).
Checksum is CRC32C (Castagnoli, poly 0x82F63B78, init 0xFFFFFFFF, final xor 0xFFFFFFFF) over
bytes `[32:4096]`.

Any tool that rewrites a superblock should first **recompute the existing checksum and confirm it
matches on-disk** before trusting itself to write a new one. Cheap, and it catches an incorrect
implementation immediately.

## 8. GPL source: the highest-value move

Synology publishes occasional `<version>-<build>` source drops, not one per build. The whole
archive is ten entries: `7.4-90080`, `7.3-86009`, `7.2-72806`, `7.2-64570`, `7.1.1-42962`, `7.0-41890`,
`6.2-25556`, `6.1-15284`, `6.1-15152`, `1.3-9346` - as of October 2026 the only 7.4 drop is `7.4-90080`. If the target build has no matching entry, read the closest
lower family and treat every constant taken from it as provisional (see the build-sensitivity
note at the top of this file).

```
https://archive.synology.com/download/ToolChain/Synology%20NAS%20GPL%20Source/<VER>-<BUILD>/
https://global.synologydownload.com/download/ToolChain/Synology%20NAS%20GPL%20Source/<VER>-<BUILD>/<platform>/linux-<KVER>.x.txz
```

Find version and platform:

```sh
cat /etc.defaults/VERSION                       # productversion, buildnumber
grep unique /etc.defaults/synoinfo.conf         # e.g. synology_avoton_415+
```

The kernel driver is the authoritative documentation of the on-disk format. `btrfs-progs` source
is absent from the older drops (7.1.1-42962, 7.2-72806); newer drops may carry a
`btrfs-progs-*.txz` alongside the kernel, which would be a better base for a format-aware build
than patched mainline. List the platform directory before assuming you have to patch. Extract
only what is needed:

```sh
tar xf linux-<KVER>.x.txz --wildcards '*/fs/btrfs/*'
tar xf linux-<KVER>.x.txz --wildcards '*/include/uapi/linux/btrfs.h'
```

Reading `fs/btrfs/{ctree.h,disk-io.c,super.c,usrquota.c}` for twenty minutes produced more than
hours of black-box probing. **Do this early, not late.**

DSM platforms ship 3.10.x, 4.4.x or 5.10.x; the archive path lists what exists for
that build. Verify the kernel line with `uname -r` before guessing the filename.

## 9. The dm-snapshot overlay

Always work on an overlay. Unchanged blocks are read from the origin; changed blocks are written to,
and read back from, a COW file.

It protects only what goes through its own mapping. It does not undo direct writes to the origin, to
the RAID or LVM below it, or to other members of a multi-device filesystem. This recipe assumes one
btrfs block device on an assembled, stable array.

Confirm the device first - `cachedev_0` is volume 1 on a single-volume unit, not a universal
name. Check `lvs` and `btrfs filesystem show` before substituting it into anything.

Unmounting the origin is a prerequisite and it is not a one-liner:

```sh
cd /                                    # your shell sits in /volume1/homes/<user>
synopkg list --name                     # stop every running package first
sudo synopkg stop <Pkg>                 # one by one; no syno_poweroff_task on DSM 7
sudo systemctl stop nfs-server nfs-mountd synoindexd synoelasticd   # then services holding it
sudo sh -c 'ls -l /proc/[0-9]*/cwd /proc/[0-9]*/root /proc/[0-9]*/fd 2>/dev/null' | grep volume1   # no lsof
sudo umount /volume1                    # if this fails, stop here
grep volume1 /proc/mounts               # must print nothing
```

The COW file must live somewhere that is not the volume being recovered, on a filesystem that
supports sparse files and large files. A USB volume (`/volumeUSB1/usbshare`) is the usual choice
but DSM commonly mounts those as exFAT or FAT32, where FAT32 caps a file at 4 GiB and neither
gives you sparseness - `truncate -s 300G` then fails or preallocates. Check first:

```sh
grep volumeUSB1 /proc/mounts                   # must be listed, or you are filling the system disk
df -T /volumeUSB1/usbshare                     # ext4 or btrfs, not vfat/exfat; check free space too
COW=/volumeUSB1/usbshare/overlay-$(date +%Y%m%d-%H%M%S).img
[ -e "$COW" ] && echo "exists, pick another name" || truncate -s 300G "$COW"
du -h --apparent-size "$COW"                   # 300G apparent
du -h "$COW"                                   # ~0 if truly sparse
```

**Use a new, empty file for every experiment.** The snapshot below is persistent (`P`): attaching a
used file restores every write in it, including the repair that failed. `truncate` on an existing
file keeps its contents.

Sparse means the space is not reserved. The USB filesystem can fill up while `dmsetup status` still
shows room, so watch both.

A second internal volume works. An NFS or iSCSI target is possible but adds a failure mode
mid-repair. There is no valid option that stores the COW file on the origin.

```sh
ORIGIN=/dev/mapper/cachedev_0           # verify this name first
SIZE=$(sudo blockdev --getsz "$ORIGIN")
LOOP=$(sudo losetup -f --show "$COW")
echo "origin=$ORIGIN size=$SIZE loop=$LOOP cow=$COW"   # any empty value: stop
sudo dmsetup create ovl --table "0 $SIZE snapshot $ORIGIN $LOOP P 8"
sudo dmsetup table ovl; ls -lL "$ORIGIN" "$LOOP"       # major:minor numbers must match
```

Tear down with `umount`, then `dmsetup remove ovl`, then `losetup -d "$LOOP"`, then delete the COW
file. Start the next attempt with a new one.

Keep the origin unmounted, and make sure no DSM service can mount it again while you work. Every
command from here on names `/dev/mapper/ovl`, never `$ORIGIN`: that, not the snapshot, is what keeps
the origin unchanged. Pair it with a sampled fingerprint of the origin taken before any work and
repeated after. Unchanged samples cannot prove that nothing was written elsewhere on the device:

```sh
SAMPLE=/volumeUSB1/usbshare/sample.bin
sz=$(sudo blockdev --getsize64 "$ORIGIN")
for off in 0 67108864 1073741824 274877906944; do          # bytes: 0, 64 MiB, 1 GiB, 256 GiB
  [ $((off + 8388608)) -le "$sz" ] || { echo "skip $off: past end of device"; continue; }
  sudo dd if="$ORIGIN" iflag=skip_bytes,count_bytes bs=1M skip=$off count=8388608 > "$SAMPLE" \
    || { echo "FAILED read at $off"; continue; }
  [ "$(wc -c < "$SAMPLE")" -eq 8388608 ] || { echo "SHORT read at $off"; continue; }
  echo "$off $(md5sum < "$SAMPLE")"
done
rm -f "$SAMPLE"
```

Use byte offsets with `skip_bytes`, not plain `skip=N`: with a 1 MiB block size `skip=10485760` means
10 TiB, and on any smaller device `dd` reads nothing and still exits 0. Do not pipe `dd` straight
into `md5sum` either. The pipe hides a failed read and prints the md5 of empty input. Never send
that `dd` to `2>/dev/null`: a short read is exactly the failure this check exists to catch.

Constraints:

- The origin must not be mounted; dm-snapshot needs to open it. The overlay and a mounted
  `/volume1` are mutually exclusive
- The overlay carries the same fsid as the array, so never mount both at once - btrfs identifies
  filesystems by UUID
- COW usage shows in `dmsetup status ovl` as `used/total`. Growth means a tool is writing. No growth
  proves nothing, because rewriting a chunk that was already copied does not add to it
- Size the COW file for the worst case, not the expected case. A repair that rewrites metadata
  can consume far more than intuition suggests, and a full COW device fails the overlay

In the recovery this document comes from, the overlay absorbed three separate outcomes that left
the filesystem unmountable. It is not optional.

## 10. Mount escalation ladder

**A read-only mount is not a write-free mount.** btrfs replays the log tree even with `-o ro`, and
that is a write. Add `nologreplay` to every read-only attempt. It is in the option table of the
kernels Synology published for 7.1.1-42962 avoton (3.10), 7.2-72806 geminilake (4.4) and 7.2-72806
epyc7002 (5.10), and the source DS415+ accepted it. Newer kernels also spell it `norecovery` or
`rescue=nologreplay`.

- An unknown option fails the mount before anything is touched, and `dmesg` says
  `unrecognized mount option`. Try the next spelling. Do not drop it on the only copy
- Files fsynced shortly before the crash can be missing from such a mount, because they exist only
  in the log that was skipped
- `recovery` means *use a backup root* (later `usebackuproot`). It does not skip log replay
- Do not use Synology's `drop_log_tree` for this. It discards the log on disk instead of skipping it

`nologreplay` together with `no_quota_tree` is **untested**: the source NAS accepted each of them, in
separate attempts.

Set the target once, and mount somewhere neutral so DSM does not act on the result:

```sh
TARGET=/dev/mapper/ovl          # the overlay. Only ever the origin under the named exception
mkdir -p /mnt/vol1              # not /volume1
```

Run **one attempt at a time**, not the whole block. Stop at the first one that mounts, confirm with
`grep vol1 /proc/mounts`, and evacuate. After a failure read `dmesg` and confirm that nothing is
mounted before the next.

```sh
mount -t btrfs -o ro,nologreplay                                    $TARGET /mnt/vol1   # rung 1
mount -t btrfs -o ro,nologreplay,no_quota_tree                      $TARGET /mnt/vol1   # rung 2
mount -t btrfs -o ro,nologreplay,no_quota_tree,no_block_group_hint  $TARGET /mnt/vol1   # rung 3, untested
```

If `dmesg` already shows `failed to load usrquota subtree`, start at rung 2; rung 1 cannot work.

Rung 4 is a write experiment, not a rescue mount. **Overlay only, no exemption, untested:**

```sh
mount -t btrfs -o rw,no_quota_tree,clear_block_group_cache_tree  /dev/mapper/ovl /mnt/vol1   # rung 4
```

It frees tree 203 in a transaction, so it can fail through the damage the same way `clear_cache`
does (see the circularity note in `gotchas.md`).

Rung 2 gets past the usrquota trap in section 5 and is the one that recovers a common class of
Synology mount failure.

Rung 5 does not exist. `clear_cache` is on the hard-refusal list unconditionally, because
establishing that the free space tree is *not* the damaged structure is exactly what a damaged
filesystem prevents you from doing. If the ladder ends at rung 4, the next step is offline tools
against the overlay, not a fifth mount option.

Always read `dmesg` after a failed mount. Capture it by diffing full snapshots rather than
tracking line offsets, because the ring buffer wraps.

Stopping DSM services is a prerequisite for unmounting `/volume1`. `syno_poweroff_task` does not
exist on DSM 7.1+, so stop packages and services individually, and `cd /` first.

## 11. Tool matrix and patched builds

| Tool | Opens RW? | Synology-aware? | Verdict |
|---|---|---|---|
| DSM `/sbin/btrfs` v4.0 | No (`unsupported option features (3)`) | Yes | read-only inspection, `restore`, `subvolume list` |
| mainline btrfs-progs | Yes | No, rejects root flags | unusable unpatched |
| mainline + root-flag patch | Yes | Partially | best available offline tool |

Build guidance for the patched binary:

- Static, `--disable-backtrace`, `--with-crypto=builtin`
- Build on a glibc-based image (Debian stable). Alpine's static libblkid pulls libeconf, which
  has no static package
- Build **unstripped with `-g`** so a fault address resolves via `addr2line`. A stripped binary
  turns every crash into a dead end
- Deploy to `/root/`, not `/tmp` (`noexec`)

## 12. btrfs-progs bugs on damaged filesystems

Observed on v6.15 (June 2025; current is v7.x, so line numbers have drifted - grep the function
name, not the line). All are only reachable on a damaged filesystem, and all are worth guarding
in any recovery build:

1. `kernel-shared/extent-tree.c:2062` - `btrfs_print_leaf(path->nodes[0])` on a path that was
   never populated. NULL dereference **while reporting an error**.
2. `check/main.c:6394` - `calc_extent_flag()` dereferences `ri`, but `run_next_block()` is called
   with `ri = NULL` (line 8781). Only unconditional under `--init-extent-tree`. The naive fix
   (`if (!ri) return -ENOENT;`) is **harmful**: the caller responds to an error by setting
   `BTRFS_BLOCK_FLAG_FULL_BACKREF`, silently poisoning the rebuilt tree. The correct fix skips
   only the `ri`-dependent shortcuts.
3. `check/main.c:7527` - `delete_duplicate_records()` calls `abort()` on overlapping **metadata**
   extents. It cannot simply proceed, because the key it built is wrong: with `SKINNY_METADATA`
   the item is keyed `(start, METADATA_ITEM_KEY, info_level)`, not `(start, EXTENT_ITEM_KEY, nr)`.

`btrfs check --repair` can pause for confirmation. Before starting it, verify that the
target is the unmounted dm-snapshot overlay (`/dev/mapper/ovl`), that the origin is unmounted, and
that the mapping matches, as described in Section 9. Keep the prompt interactive and confirm only after
checking the target and requested operation.

## 13. Setting Synology subvolume flags from userspace

```
BTRFS_IOCTL_MAGIC          0x94
BTRFS_IOC_SUBVOL_GETFLAGS  _IOR(0x94, 25, __u64)   = 0x80089419
BTRFS_IOC_SUBVOL_SETFLAGS  _IOW(0x94, 26, __u64)   = 0x4008941A
```

The fd must be a subvolume root (`btrfs_ino == BTRFS_FIRST_FREE_OBJECTID`), otherwise the ioctl
returns `-EINVAL`.

**This needs a writable mount, so it is not the thing that gets you mounted.** `SETFLAGS` takes
write access and returns `-EROFS` on a read-only mount. Its one
use is as the permanent replacement for the mount option once `-o rw,no_quota_tree` has the volume
up. Do not set it on a healthy volume. The mount option is what recovers a volume; the flag is
what keeps it mounting without the option afterwards.

The kernel handler is a **read-modify-write across all the private flags**, so always GET, OR in
the desired bit, then SET. A blind SET clears `HIDE`, `CMPR_RATIO`, and `DISABLE_QUOTA`.

Rehearse it on the overlay: set the flag, unmount, mount again with no options, read it back. Only
then decide about the real volume, as a separate step with the user's explicit approval.

`O_RDONLY` on the directory does not make this read-only; the ioctl writes metadata. Python is
enough and DSM ships python3, so no compiled helper is needed. The path is a required argument on
purpose:

```python
import fcntl, os, struct, sys
GET, SET = 0x80089419, 0x4008941A
NOLOAD_USRQUOTA = 1 << 33
path = sys.argv[1]                                # mounted overlay; the parent subvolume's root
fd = os.open(path, os.O_RDONLY)
assert os.fstat(fd).st_ino == 256, "not a subvolume root"   # true for every subvolume root, not proof of the ID
cur = struct.unpack("=Q", fcntl.ioctl(fd, GET, struct.pack("=Q", 0)))[0]
print(path, "current flags", hex(cur))
fcntl.ioctl(fd, SET, struct.pack("=Q", cur | NOLOAD_USRQUOTA))
```

Read the flags back and confirm before relying on the change.

## 14. Damage surveying

Survey only a read-only mount or the overlay, after urgent data is copied. DSM mounts volumes with
`relatime`, so on a read-write mount a walk writes, and that can abort a damaged volume. Everything
read after an abort is unreliable.

```sh
find <dir> -size +0         # stats every entry, surfaces EIO
find <dir> -printf '%s\n'   # same effect, prints the size it had to stat for
find <dir> -type f          # may skip the stat and answer from readdir's d_type
find <dir>                  # readdir only, reads NO inodes
```

**A survey without an inode-reading predicate reports a corrupt filesystem as clean.** That
mistake produced a false "0.00% damaged" result across 44 TB. Precisely: bare `find` still has to
`opendir` each directory, so it does surface unreadable *directories*; the blind spot is
unreadable *file* inodes. Note also that `-size +0` stats every file but does not print zero-byte
ones, so do not compute a damage percentage from its stdout - use `-printf '%s\n'` for that.

Do not rely on `-type f`. GNU `find` can answer it from the `d_type` that `readdir` already returned
and skip the `stat`; other implementations stat anyway. In the source recovery `-type f` did surface
the errors. Predicates that need inode data (`-size`, `-printf '%s'`, `-newer`, `-perm`) work either
way.

A clean survey still only covers metadata. Six files in the source recovery had readable inodes and
unreadable contents, and only a full read during the copy found them.

A full survey takes hours, so detach it and record that it finished. Without the last line an empty
log means nothing:

```sh
# survey.sh, run as root: setsid nohup sh survey.sh < /dev/null > /dev/null 2>&1 &
OUT=/volumeUSB1/usbshare/survey.log
find /mnt/vol1/SHARE -size +0 > /dev/null 2> "$OUT"
echo "finished rc=$? $(date)" >> "$OUT"
```

Distinguish two classes of damage:

- unreadable **files**: the inode is unreadable, the name is still listed
- unreadable **directories**: contents cannot be enumerated at all, so what is inside is unknown
  and uncountable

Prefer re-detecting damage in-process (`os.lstat`, catch `EIO`) over replaying a recorded path
list. `find` stderr contains shell-escaped names, and media trees are full of spaces, quotes,
and unicode.

For extracting data off a filesystem that will not mount read-write, DSM's own `btrfs restore`
works read-only and understands the Synology format, which mainline `restore` may not.
