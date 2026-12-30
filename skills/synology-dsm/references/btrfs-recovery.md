# Synology btrfs: Divergences and Recovery

Most of this was observed on one DS415+ during a real recovery (DSM 7.1.1-42962, avoton platform,
btrfs on mdraid5), or read from the kernel source of that build. Statements about other builds name
the build. General remarks about DSM or USB disks that name no source are background knowledge: check
them on the unit. Parts that were never run are marked **untested**.
Kernel line references are to Synology's published GPL source for that build.

Read this when a Synology volume will not mount, has gone read-only, or when stock btrfs tools
report corruption on a volume that otherwise behaves.

**Build sensitivity.** The mechanisms here (the usrquota walk, private trees being derived data,
mainline's tree-checker rejecting private flags) were read from one build. Other builds probably share
them, but that was not checked. The exact numbers are even less portable: flag bit positions, tree objectids, the set of accepted mount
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

Mainline's tree-checker (Linux 5.4+ and matching btrfs-progs) accepts bits 0 and 48. It does not know
bits 32 to 35, so on this build those can trigger an invalid-root-flags error on a healthy volume.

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

`no_quota_tree` is what made the source NAS mountable again. That is one case; see section 5 for the
failure it gets past.

## 5. The usrquota mount trap

When user quota accounting is enabled, `usrquota_subtree_load_one()` in `fs/btrfs/usrquota.c` walks the
subvolumes it can reach at `open_ctree` time, unless a skip flag stops it. For each subvolume it enumerates `ROOT_REF` children and calls
`btrfs_read_fs_root_no_name()` on each.

If **one of those subvolume root nodes is unreadable**, that call fails, the error propagates, and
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

`dmesg` shows `failed to load usrquota subtree <id>`, followed by `open_ctree failed`. The ID is the
subtree being processed, not the damaged child. The message says the walk failed, not why: a failed
memory allocation or damage in the parent's own quota records gives the same line, and may need a
different answer. The line ends in `ret=<errno>`. Do not read `ret=-12` as out of memory: this build
returns -12 for an unreadable subvolume root block too, and that is what the source NAS logged.

The mount option and the flag are not interchangeable. `no_quota_tree` skips both quota trees. The flag
acts later, after the parent's own accounting is loaded, and only skips the parent's children.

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

Everything in this section runs in a root shell (`sudo -i`). The scripts below were tested against
mock commands only, **never on a NAS**. The recovery ran the underlying `truncate`, `losetup` and
`dmsetup` commands by hand. Read them before you run them. Save all of them in one directory on the
system disk or in `/root`, and run them from there.

Confirm the device first - `cachedev_0` is volume 1 on a single-volume unit, not a universal
name. Check `lvs` and `btrfs filesystem show` before substituting it into anything.

**First, see what is mounted.** The filesystem may be mounted somewhere other than `/volumeN`, under
another device name, or on a rescue mount point from an earlier attempt:

```sh
grep btrfs /proc/mounts                 # every btrfs mount: device, mount point, ro or rw
grep volume /etc/fstab                  # what DSM intends, not what is mounted
```

If a readable mount exists and there is no backup, evacuate before you disturb it. If the origin is
not mounted at all, skip the unmount. Otherwise stop what uses it, then unmount every mount point the
first command listed for it:

```sh
cd /                                    # your shell sits in /volume1/homes/<user>
synopkg list --name                     # then `synopkg status` to see which ones run
pkg=SynologyDrive                       # one verified package name at a time
synopkg stop "$pkg"                     # check the result; no syno_poweroff_task on DSM 7
systemctl stop nfs-server nfs-mountd synoindexd synoelasticd   # then services holding it
ls -l /proc/[0-9]*/cwd /proc/[0-9]*/root /proc/[0-9]*/fd 2>/dev/null | grep volume1   # no lsof
umount /volume1                         # if this fails, stop here
grep btrfs /proc/mounts                 # the origin must be gone from this list
```

**Then pick the scratch disk for the COW file.** It must not be the volume being recovered or the
system disk. It needs a filesystem with sparse and large files: ext4 or btrfs, not FAT32 or exFAT,
which USB disks often come with. A USB volume (usually `/volumeUSB1/usbshare`) is the usual choice, and
a second internal volume works. NFS or iSCSI adds a failure mode mid-repair. There is no valid option
that stores the COW file on the origin.

`df` on a missing mount point silently reports the system disk, so the script checks the exact mount
point. It takes the origin, that mount point and a COW size in GiB. It stops on any failed check and removes
nothing: if it got far enough to create something, it says what is left, and you decide:

```sh
#!/bin/sh
# overlay-up.sh ORIGIN SCRATCH_MOUNT COW_GB
set -eu
umask 077
ORIGIN=$1 SCRATCH=$2 COW_GB=$3
RUN= LOOP= NAME=
die() { echo "STOP: $*" >&2; exit 1; }
devno() {
  numbers=$(stat -Lc '%t %T' "$1") || return 1
  set -- $numbers
  [ $# -eq 2 ] || return 1
  echo "$((0x$1)):$((0x$2))"
}
report() {                                 # never removes anything
  rc=$?
  [ "$rc" -ne 0 ] && [ -n "$RUN" ] || return 0
  echo "left behind: run directory $RUN, loop ${LOOP:-none}, mapping name $NAME" >&2
  echo "check each one before you remove it; the loop may not be yours" >&2
}
trap report EXIT

[ "$(id -u)" -eq 0 ] || die "run as root"
[ -b "$ORIGIN" ] || die "$ORIGIN is not a block device"
origin_no=$(devno "$ORIGIN") || die "cannot read the device number of $ORIGIN"

# the origin must not be mounted anywhere, under any name
while read -r src mnt type rest; do
  [ "$type" = btrfs ] || continue
  [ -b "$src" ] || die "cannot identify $src, mounted on $mnt"
  case "$src" in /dev/mapper/ovl-*) die "an older overlay is still mounted on $mnt" ;; esac
  no=$(devno "$src") || die "cannot read the device number of $src"
  [ "$no" != "$origin_no" ] || die "the origin is mounted on $mnt"
done < /proc/mounts

# the scratch disk must be exactly this mount point, and a different filesystem
set -- $(awk -v m="$SCRATCH" '$2 == m { print $1, $3 }' /proc/mounts)
[ $# -eq 2 ] || die "$SCRATCH is not exactly one mount point"
case "$2" in ext4|btrfs) ;; *) die "$SCRATCH is $2, need ext4 or btrfs" ;; esac
[ -b "$1" ] || die "$SCRATCH is not on a local block device"
scratch_fs=$(stat -c %d "$SCRATCH") || die "cannot identify the filesystem of $SCRATCH"
root_fs=$(stat -c %d /) || die "cannot identify the system filesystem"
[ -n "$scratch_fs" ] && [ -n "$root_fs" ] || die "cannot identify the scratch or system filesystem"
[ "$scratch_fs" != "$root_fs" ] || die "$SCRATCH is the system filesystem"
no=$(devno "$1") || die "cannot read the device number of $1"
[ "$no" != "$origin_no" ] || die "$SCRATCH is on the origin"
df_out=$(df -Pk "$SCRATCH") || die "df failed on $SCRATCH"
free_kb=$(echo "$df_out" | awk 'NR == 2 { print $4 }')
[ -n "$free_kb" ] || die "cannot read free space on $SCRATCH"
[ "$free_kb" -ge $((COW_GB * 1024 * 1024)) ] || die "less than $COW_GB GiB free on $SCRATCH"

RUN=$(mktemp -d "$SCRATCH/ovl-XXXXXX")
NAME=${RUN##*/}
[ ! -e "/dev/mapper/$NAME" ] || die "$NAME already exists"
COW=$RUN/cow.img
truncate -s "${COW_GB}G" "$COW"
du_out=$(du -k "$COW") || die "du failed on $COW"
used_kb=$(echo "$du_out" | awk '{ print $1 }')
[ -n "$used_kb" ] && [ "$used_kb" -lt 1024 ] || die "$SCRATCH does not make sparse files"

SIZE=$(blockdev --getsz "$ORIGIN") || die "cannot read the size of $ORIGIN"
LOOP=$(losetup -f --show "$COW") || die "losetup failed"
back=$(cat "/sys/block/${LOOP##*/}/loop/backing_file")
[ "$back" = "$COW" ] || die "$LOOP is backed by $back"
loop_no=$(devno "$LOOP") || die "cannot read the device number of $LOOP"
dmsetup create "$NAME" --table "0 $SIZE snapshot $ORIGIN $LOOP P 8" \
  || die "dmsetup create failed"
echo "$NAME $ORIGIN $origin_no $LOOP $loop_no $SIZE" > "$RUN/state"
echo "$RUN"
```

```sh
sh ./overlay-up.sh /dev/mapper/cachedev_0 /volumeUSB1/usbshare 300
```

It prints the run directory. The next script checks that the mapping, the origin, the loop device and
the COW file still belong together. Use its output as the overlay device, and never type that name by
hand:

```sh
#!/bin/sh
# overlay-check.sh RUN_DIR      prints the overlay device, or stops
set -eu
RUN=$1
die() { echo "STOP: $*" >&2; exit 1; }
devno() {
  numbers=$(stat -Lc '%t %T' "$1") || return 1
  set -- $numbers
  [ $# -eq 2 ] || return 1
  echo "$((0x$1)):$((0x$2))"
}
NAME= ORIGIN= origin_no= LOOP= loop_no= SIZE=
[ -f "$RUN/state" ] || die "no state file in $RUN"
read -r NAME ORIGIN origin_no LOOP loop_no SIZE < "$RUN/state"
[ -n "$SIZE" ] && [ "$NAME" = "${RUN##*/}" ] || die "$RUN/state does not belong to this run"
now=$(devno "$ORIGIN") || die "cannot read the device number of $ORIGIN"
[ "$now" = "$origin_no" ] || die "$ORIGIN is now $now, was $origin_no"
now=$(devno "$LOOP") || die "cannot read the device number of $LOOP"
[ "$now" = "$loop_no" ] || die "$LOOP is now $now, was $loop_no"
back=$(cat "/sys/block/${LOOP##*/}/loop/backing_file")
[ "$back" = "$RUN/cow.img" ] || die "$LOOP is backed by $back"
table=$(dmsetup table "$NAME") || die "no mapping called $NAME"
[ "$table" = "0 $SIZE snapshot $origin_no $loop_no P 8" ] || die "unexpected table: $table"
target=/dev/mapper/$NAME                   # the node must really lead to that mapping
[ -b "$target" ] || die "$target is not a block device"
target_no=$(devno "$target") || die "cannot read the device number of $target"
actual=$(cat "/sys/dev/block/$target_no/dm/name") || die "$target is not a device-mapper device"
[ "$actual" = "$NAME" ] || die "$target leads to $actual"
echo "$target"
```

```sh
RUN=/volumeUSB1/usbshare/ovl-XXXXXX                 # what overlay-up.sh printed
OVL=$(sh ./overlay-check.sh "$RUN") && echo "$OVL"   # no output: stop
```

**Every experiment gets its own run.** The snapshot is persistent (`P`): attaching a used COW file
restores every write in it, including the repair that failed. Never reuse one.

The script asks for the full COW size to be free, but sparse means that space is not reserved. If
something else fills the scratch disk, the overlay fails while `dmsetup status` still shows room, so
watch both.

Unmount the overlay, then tear it down with this script. It refuses if anything does not match the run,
stops at the first failure, and deletes the COW file only once the mapping and the loop are gone:

```sh
#!/bin/sh
# overlay-down.sh RUN_DIR       unmount the overlay first
set -eu
RUN=$1
die() { echo "STOP: $*" >&2; exit 1; }
target=$(sh ./overlay-check.sh "$RUN")
read -r NAME ORIGIN origin_no LOOP rest < "$RUN/state"
want=$(stat -Lc '%t %T' "$target")
while read -r src mnt type rest; do
  [ "$type" = btrfs ] || continue
  no=$(stat -Lc '%t %T' "$src") || die "cannot identify $src, mounted on $mnt"
  [ "$no" != "$want" ] || die "still mounted on $mnt"
done < /proc/mounts
dmsetup remove "$NAME" || die "could not remove $NAME"
[ ! -e "$target" ] || die "$target is still there"
losetup -d "$LOOP" || die "could not detach $LOOP"
[ ! -e "/sys/block/${LOOP##*/}/loop/backing_file" ] || die "$LOOP is still attached"
rm "$RUN/cow.img"
echo "removed $NAME; logs and fingerprints are still in $RUN"
```

If it stops after the mapping is gone, it cannot run again, because the check needs the mapping. Finish
by hand: read the loop name from `$RUN/state`, confirm that `/sys/block/<loop>/loop/backing_file` names
this run's `cow.img`, detach it with `losetup -d`, and check that `backing_file` is gone before you delete
`cow.img`. If `backing_file` is already gone, only `cow.img` is left.

Keep the origin unmounted. There is no tested way here to stop DSM from mounting it again, so do not
reboot or start packages while an overlay exists, and repeat `grep btrfs /proc/mounts` before every
step. Every
command that writes names `$OVL`, never the origin: that, not the snapshot, is what keeps the
origin unchanged. Pair it with a sampled fingerprint of the origin, taken right after the overlay
exists and again at the end. A failed read, short read or missing checksum stops the script, so a
failed check cannot pass for a baseline:

```sh
#!/bin/sh
# fingerprint.sh ORIGIN RUN_DIR LABEL      LABEL is "before" or "after"
set -eu
umask 077
ORIGIN=$1 RUN=$2 LABEL=$3
OUT=$RUN/fingerprint.$LABEL
LEN=8388608
n=0
die() { echo "STOP: $*" >&2; exit 1; }
[ ! -e "$OUT" ] || die "$OUT already exists"
SAMPLE=$(mktemp "$RUN/sample.XXXXXX")
trap 'rm -f "$SAMPLE"' EXIT
size=$(blockdev --getsize64 "$ORIGIN")
: > "$OUT.part"
for off in 0 67108864 1073741824 274877906944; do      # bytes: 0, 64 MiB, 1 GiB, 256 GiB
  if [ $((off + LEN)) -gt "$size" ]; then
    echo "$off past end of device" >> "$OUT.part"
    continue
  fi
  dd if="$ORIGIN" of="$SAMPLE" iflag=skip_bytes,count_bytes bs=1M skip="$off" count="$LEN" \
    || die "read failed at $off"
  [ "$(wc -c < "$SAMPLE")" -eq "$LEN" ] || die "short read at $off"
  sum=$(md5sum < "$SAMPLE")
  [ -n "$sum" ] || die "no checksum at $off"
  echo "$off $sum" >> "$OUT.part"
  n=$((n + 1))
done
[ "$n" -gt 0 ] || die "no sample was read"
mv "$OUT.part" "$OUT"
echo "$n samples in $OUT"
```

```sh
sh ./fingerprint.sh /dev/mapper/cachedev_0 "$RUN" before   # before the first mount of the overlay
sh ./fingerprint.sh /dev/mapper/cachedev_0 "$RUN" after    # when the experiment is over
cmp "$RUN/fingerprint.before" "$RUN/fingerprint.after"
```

Stop if they differ or if `cmp` fails. An error from `cmp` means you have no result. A difference means
that something wrote to the origin, that the reads are not consistent, or that it is not the same device:
find out which before you continue. Matching samples only cover the sampled windows.

Use byte offsets with `skip_bytes`, not plain `skip=N`: with a 1 MiB block size `skip=10485760` means
10 TiB, and on any smaller device `dd` reads nothing and still exits 0. Do not pipe `dd` straight
into `md5sum` either. The pipe hides a failed read and prints the md5 of empty input.

Constraints:

- The origin must not be mounted; dm-snapshot needs to open it. The overlay and a mounted
  `/volume1` are mutually exclusive
- The overlay carries the same fsid as the array, so never mount both at once - btrfs identifies
  filesystems by UUID
- COW usage shows in `dmsetup status "${RUN##*/}"` as `used/total`. Growth means a tool is
  writing. No growth proves nothing, because rewriting a chunk that was already copied does not add to it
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

- On this kernel an unknown option aborts the mount before log replay, though the device has already been
  read by then. `dmesg` says `unrecognized mount option` and which one. If it is this one, try the next
  spelling. Do not drop it on the only copy
- Files fsynced shortly before the crash can be missing from such a mount, because they exist only
  in the log that was skipped
- `recovery` means *use a backup root* (later `usebackuproot`). It does not skip log replay
- Do not use Synology's `drop_log_tree` for this. It discards the log on disk instead of skipping it

`nologreplay` together with `no_quota_tree` is **untested**: the source NAS accepted each of them, in
separate attempts.

`$DEV` below is for read-only attempts. Set it once: to the device `overlay-check.sh` printed, or to the
verified origin under the named exception in hard refusal 3. Stop if it is empty or not a block device.
Before each attempt, make sure that the filesystem is mounted nowhere: if it already is,
btrfs can reuse that mount and ignore the new options. Mount somewhere neutral so DSM does not act on
the result:

```sh
grep btrfs /proc/mounts         # neither the origin nor an overlay may be listed
mkdir -p /mnt/vol1              # not /volume1
[ -b "${DEV:-}" ] || { echo "STOP: DEV is empty or not a block device" >&2; false; }
```

Run **one attempt at a time**, not the whole block. Stop at the first one that mounts, then check
`awk '$2 == "/mnt/vol1"' /proc/mounts`: exactly one line, with `$DEV` as the source, type `btrfs` and
`ro` in the options. Then evacuate. After a failure read `dmesg` and confirm that nothing is mounted before the next.

```sh
mount -t btrfs -o ro,nologreplay                                    "$DEV" /mnt/vol1   # rung 1
mount -t btrfs -o ro,nologreplay,no_quota_tree                      "$DEV" /mnt/vol1   # rung 2
mount -t btrfs -o ro,nologreplay,no_quota_tree,no_block_group_hint  "$DEV" /mnt/vol1   # rung 3, untested
```

If `dmesg` already shows `failed to load usrquota subtree`, start at rung 2; rung 1 runs into the same walk.

The read-only ladder ends here. If you were on the bare origin, stop and build an overlay (section 9)
before anything else.

Rung 4 is a write experiment, not a rescue mount. **Overlay only, no exemption, untested.** The
command checks the snapshot table and the device node right before the writable mount, and does not mount
if either check fails:

```sh
OVL=$(sh ./overlay-check.sh "$RUN") \
  && mount -t btrfs -o rw,no_quota_tree,clear_block_group_cache_tree "$OVL" /mnt/vol1   # rung 4
```

It frees tree 203 in a transaction, so it can fail through the damage the same way `clear_cache`
does (see the circularity note in `gotchas.md`).

Rung 2 gets past the usrquota trap in section 5. `ro,no_quota_tree` is what mounted the source volume.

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
target is the unmounted dm-snapshot overlay (`$OVL`, from `overlay-check.sh`), that the origin is unmounted, and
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
use is to let a volume that `no_quota_tree` got mounted come up later without the option, by making
the walk skip the damaged child. It repairs nothing. Do not set it on a healthy volume.

The kernel handler is a **read-modify-write across all the private flags**, so always GET, OR in
the desired bit, then SET. A blind SET clears `HIDE`, `CMPR_RATIO`, and `DISABLE_QUOTA`.

This only reads the flags. Python is enough and DSM ships python3, so no compiled helper is needed:

```python
import fcntl, os, struct, sys
GET = 0x80089419
fd = os.open(sys.argv[1], os.O_RDONLY | os.O_NOFOLLOW)      # a subvolume's root directory
if os.fstat(fd).st_ino != 256:
    sys.exit("not a subvolume root")                        # says nothing about WHICH subvolume
flags = struct.unpack("=Q", fcntl.ioctl(fd, GET, struct.pack("=Q", 0)))[0]
print(sys.argv[1], hex(flags), "NOLOAD_USRQUOTA", bool(flags & (1 << 33)))
```

There is no copyable example for the write on purpose, because inode 256 is true for every subvolume
root and the wrong one takes the flag just as well. Before writing one, establish all of these:

1. The directory is on `$OVL` (check `/proc/mounts`), not on the origin
2. Its subvolume ID, from `btrfs subvolume show <dir>`, is the parent you mean
3. `btrfs subvolume list -p` shows the damaged subvolume directly under that ID

Then GET, OR in bit 33, SET on the overlay, read it back, unmount, mount again without
`no_quota_tree` and read it back again. Opening the directory `O_RDONLY` does not make the SET
harmless; the ioctl writes metadata.

Doing the same on the origin is a separate operation under hard refusal 3: only after the data is
evacuated and the copies are checked, and only with the user's explicit approval for that write.

## 14. Damage surveying

Survey only a read-only mount, of the origin or of the overlay, after urgent data is copied. DSM mounts volumes with
`relatime`, so on a read-write mount a walk writes, and that can abort a damaged volume. Everything
read after an abort is unreliable.

```sh
find <dir> -size +0          # needs the size, so it reads each inode and surfaces EIO
find <dir> -printf '%s\n'    # same, and prints the size (GNU find)
find <dir> -type f           # may answer from readdir's d_type without a stat
find <dir>                   # may list files without reading their inodes
```

**A survey without a predicate that needs inode data can report a corrupt filesystem as clean.** That
mistake produced a false "0.00% damaged" result across 44 TB. How much bare `find` reads depends on the
implementation and the filesystem: GNU `find` can skip the `stat`, BusyBox stats entries anyway. Both
open every directory, so unreadable *directories* show up either way; the blind spot is unreadable
*files*. In the source recovery `-type f` did surface the errors, but do not rely on it.

Keep every error line, and report three numbers separately: entries examined, entries whose metadata
failed, and directories that could not be listed. Do not turn them into a damage percentage. What is
inside an unreadable directory is unknown, so there is no total to divide by.

A clean survey still only covers metadata. Six files in the source recovery had readable inodes and
unreadable contents, and only a full read during the copy found them.

A full survey takes hours, so detach it and record that it finished. Without the last line an empty
log means nothing. Write to the run directory from section 9. Without an overlay, check that the
scratch disk is mounted exactly where you think (`awk '$2 == "/volumeUSB1/usbshare"' /proc/mounts`
prints one line) and create one there with `RUN=$(mktemp -d /volumeUSB1/usbshare/survey-XXXXXX)`:

```sh
# survey.sh, run as root: setsid nohup sh survey.sh /mnt/vol1/SHARE "$RUN" < /dev/null > /dev/null 2>&1 &
set -eu
umask 077
OUT=$(mktemp "$2/survey.XXXXXX")
rc=0
find "$1" -size +0 > /dev/null 2> "$OUT" || rc=$?
echo "finished rc=$rc $(date)" >> "$OUT"
exit "$rc"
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
