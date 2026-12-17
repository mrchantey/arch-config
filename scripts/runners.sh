#!/usr/bin/env bash
# Runners on this machine's drives: `/runners/rN`, one btrfs subvolume each, mounted at boot.
#
#   runners.sh apply  <device>          idempotent: unlock, subvolumes, crypttab, fstab, mount, own
#   runners.sh format <device> <drive>  DESTRUCTIVE: wipe one drive and make it LUKS2 + btrfs, unless it is already
#
# `scripts/<device>/runners.conf` maps each runner to a drive, see rainbow-cat's for the format,
# and a path to a mapping may stand in for the device. Change a runner's drive there and `apply`
# moves it, by `btrfs send`, which keeps every mtime so its builds stay fresh at the same path.
# A runner sits at `/runners/rN` whichever drive holds it, so nothing inside it ever names the
# drive (design item 54 of the software-factory plan). Every drive, the root's included, keeps
# its runners at `/@runners/rN` from its btrfs top level, outside `@` so a root snapshot never
# takes them.
#
# A drive given to runners is encrypted as the root is (the cipher and key size `cryptsetup
# status root` reports) and unlocked at boot by `/etc/cryptsetup-keys.d/runners-<drive>.key`,
# which lives on the encrypted root, through a `/etc/crypttab` entry. It carries no passphrase:
# a reinstall loses the key, and the drive is formatted again, so `apply` skips a drive it
# cannot unlock and says so rather than failing the install around it. What a runner holds
# beyond its pushed commits is backed up from `repos/`, see `scripts/backup.sh`.
#
# `apply` owns one marked block in each of `/etc/crypttab` and `/etc/fstab`, rewritten only
# when it changes, and every mount is `nofail` so a missing drive never blocks boot.
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
	exec sudo bash "$0" "$@"
fi

repo=$(cd "$(dirname "$0")/.." && pwd)
owner=${SUDO_USER:-$(stat -c %U "$repo")}
keys=/etc/cryptsetup-keys.d
begin="# BEGIN runners, written by arch-config scripts/runners.sh"
end="# END runners"
# the root's own btrfs options, see /etc/fstab
mount_opts="rw,noatime,compress=zstd:1,ssd,space_cache=v2"

usage() {
	sed -n '4,5p' "$0" | sed 's/^# //' >&2
	exit 2
}

# prints a command, then runs it
run() {
	echo "+ $*"
	"$@"
}

# reads the device's mapping into `drives` (name -> by-id) and `runners` (rN -> drive name)
declare -A drives=()
declare -A runners=()
load_conf() {
	local conf="$repo/scripts/$1/runners.conf"
	# a path in place of a device, for a mapping under test
	if [[ -f $1 ]]; then conf=$(readlink -f "$1"); fi
	[[ -f $conf ]] || { echo "no mapping at $conf" >&2; exit 1; }
	local kind name target
	while read -r kind name target; do
		case $kind in
			'' | '#'*) ;;
			drive) drives[$name]=$target ;;
			runner) runners[$name]=$target ;;
			*) echo "unknown line in $conf: $kind" >&2; exit 1 ;;
		esac
	done < "$conf"
	for name in "${!runners[@]}"; do
		target=${runners[$name]}
		[[ $target == root || -v drives[$target] ]] || { echo "$name names unknown drive $target" >&2; exit 1; }
	done
}

# whether a drive is formatted for runners and our key opens it
opens() {
	local part key=$keys/runners-$1.key
	part=$(part_of "$1")
	[[ -b $part && -f $key ]] && cryptsetup isLuks "$part" \
		&& cryptsetup open --test-passphrase --key-file "$key" "$part" 2>/dev/null
}

disk_of() { echo "/dev/disk/by-id/${drives[$1]}"; }
part_of() { echo "/dev/disk/by-id/${drives[$1]}-part1"; }

# Wipes one drive and makes it LUKS2 + btrfs, after showing it and asking for its serial.
format() {
	local drive=$1
	[[ -v drives[$drive] ]] || { echo "unknown drive $drive" >&2; exit 1; }
	local disk mapper key
	disk=$(readlink -f "$(disk_of "$drive")")
	mapper=runners-$drive
	key=$keys/$mapper.key
	[[ -b $disk ]] || { echo "$(disk_of "$drive") is not present" >&2; exit 1; }

	# a drive our key already opens is done, so a rerun wipes nothing: a runner is emptied by
	# deleting its subvolume, and a reinstall, having lost the key, formats it again
	if opens "$drive"; then
		echo "$drive is already formatted for runners, nothing to do"
		return
	fi

	# refuse a drive anything is using: a mount, swap, or a mapping
	local users
	users=$(lsblk -nro NAME,TYPE,MOUNTPOINTS "$disk" | awk '$2 == "crypt" || $2 == "lvm" || $3 != ""')
	if [[ $users ]]; then
		lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS "$disk"
		echo "refusing: $disk is in use" >&2
		exit 1
	fi

	root_crypt
	lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MODEL,SERIAL "$disk"
	echo
	echo "This wipes $(disk_of "$drive") ($disk) and everything on it, then:"
	echo "  sfdisk: one GPT partition named $mapper"
	echo "  cryptsetup luksFormat --type luks2 --cipher $root_cipher --key-size $root_keysize, key $key"
	echo "  mkfs.btrfs -L $mapper"
	local serial answer
	serial=$(lsblk -dno SERIAL "$disk")
	read -r -p "Type the serial $serial to wipe it: " answer
	[[ $answer == "$serial" ]] || { echo "not wiped" >&2; exit 1; }

	# wipe: signatures on every partition then the disk, and discard every block
	local part
	for part in $(lsblk -nrpo NAME,TYPE "$disk" | awk '$2 == "part" { print $1 }'); do
		run wipefs --all "$part"
	done
	run wipefs --all "$disk"
	run blkdiscard --force "$disk"

	# one partition, so every tool sees the disk as taken
	echo "+ sfdisk $disk <<< label: gpt, type=linux, name=$mapper"
	printf 'label: gpt\ntype=linux, name="%s"\n' "$mapper" | sfdisk --quiet --wipe always "$disk"
	run udevadm settle
	part=$(part_of "$drive")
	[[ -b $part ]] || { echo "$part did not appear" >&2; exit 1; }

	# a fresh key, since the old one opens nothing now
	install -d -m 700 "$keys"
	echo "+ head -c 4096 /dev/urandom > $key"
	(umask 077 && head -c 4096 /dev/urandom > "$key")
	chmod 400 "$key"
	run cryptsetup luksFormat --batch-mode --type luks2 --cipher "$root_cipher" --key-size "$root_keysize" \
		--label "$mapper" --key-file "$key" "$part"
	run cryptsetup open --key-file "$key" "$part" "$mapper"
	run mkfs.btrfs --force --label "$mapper" "/dev/mapper/$mapper"
	run cryptsetup close "$mapper"
	echo "formatted $drive, now run: just runners $device"
}

# reads the root mapping's cipher, key size in bits, and whether it passes discards
root_crypt() {
	local status
	status=$(cryptsetup status root)
	root_cipher=$(awk '$1 == "cipher:" { print $2 }' <<< "$status")
	root_keysize=$(awk '$1 == "keysize:" { print $2 }' <<< "$status")
	root_discard=no
	if grep -q 'flags:.*discards' <<< "$status"; then root_discard=yes; fi
	[[ $root_cipher && $root_keysize ]] || { echo "cannot read the root's encryption" >&2; exit 1; }
}

# replaces the marked block in a file with stdin, writing only on a change, which sets `changed`
changed=false
write_block() {
	local file=$1 body next
	body=$(cat)
	next=$(awk -v b="$begin" -v e="$end" '$0 == b { skip = 1; next } $0 == e { skip = 0; next } !skip' "$file")
	next=$(printf '%s\n\n%s\n%s\n%s' "$next" "$begin" "$body" "$end")
	if [[ $next != "$(cat "$file")" ]]; then
		echo "+ rewrite the runners block in $file"
		cp -a "$file" "$file.runners-bak"
		printf '%s\n' "$next" > "$file"
		changed=true
	fi
}

# unmounts the top levels apply mounted under /run
unmount_tops() {
	local top
	for top in /run/runners-top/*; do
		if mountpoint -q "$top"; then umount "$top"; fi
	done
}

# prints the unlocked drive, other than the runner's own, already holding its subvolume
held_by() {
	local runner=$1 drive
	for drive in "${!uuids[@]}"; do
		[[ $drive != "${runners[$runner]}" && -d /run/runners-top/$drive/@runners/$runner ]] || continue
		echo "$drive"
		return
	done
}

# Sends a runner's subvolume to another drive by `btrfs send`, which keeps every
# mtime, so its builds stay fresh at the same path, then deletes the original.
move_runner() {
	local runner=$1 from=/run/runners-top/$2/@runners to=/run/runners-top/$3/@runners
	echo "moving $runner from drive $2 to drive $3"
	if mountpoint -q "/runners/$runner"; then
		run umount "/runners/$runner" || { echo "refusing to move $runner: something is using it" >&2; exit 1; }
	fi
	# a move cut short leaves its read-only snapshots, which are redone
	local stale
	for stale in "$from/$runner.move" "$to/$runner.move"; do
		if [[ -d $stale ]]; then run btrfs subvolume delete "$stale"; fi
	done
	run btrfs subvolume snapshot -r "$from/$runner" "$from/$runner.move"
	echo "+ btrfs send $from/$runner.move | btrfs receive $to"
	btrfs send --quiet "$from/$runner.move" | btrfs receive "$to"
	run btrfs subvolume snapshot "$to/$runner.move" "$to/$runner"
	run btrfs subvolume delete "$to/$runner.move" "$from/$runner.move" "$from/$runner"
}

# Unlocks each drive, makes each runner's subvolume, writes crypttab and fstab, mounts and owns.
apply() {
	root_crypt
	local crypt_opts=luks,nofail
	if [[ $root_discard == yes ]]; then crypt_opts+=,discard; fi

	# drives: those that are ours and unlock with our key go in crypttab, others are skipped
	declare -A uuids=([root]=$(findmnt -no UUID /))
	local drive part mapper key unit crypttab=""
	for drive in $(printf '%s\n' "${!drives[@]}" | sort); do
		part=$(part_of "$drive")
		mapper=runners-$drive
		key=$keys/$mapper.key
		if ! opens "$drive"; then
			echo "SKIP drive $drive: not formatted for runners here, see: just runners-format $device $drive" >&2
			continue
		fi
		crypttab+="$mapper UUID=$(cryptsetup luksUUID "$part") $key $crypt_opts"$'\n'
	done
	write_block /etc/crypttab <<< "${crypttab%$'\n'}"
	if $changed; then run systemctl daemon-reload; fi

	# unlock through the units the crypttab above generates, proving it
	for drive in $(printf '%s\n' "${!drives[@]}" | sort); do
		mapper=runners-$drive
		grep -q "^$mapper " /etc/crypttab || continue
		unit="systemd-cryptsetup@$(systemd-escape "$mapper").service"
		if ! systemctl is-active -q "$unit"; then
			run systemctl start "$unit"
			run udevadm settle
		fi
		uuids[$drive]=$(blkid -s UUID -o value "/dev/mapper/$mapper")
	done

	# every unlocked drive's top level, where its runners' subvolumes are made or moved
	local top
	trap unmount_tops EXIT
	for drive in "${!uuids[@]}"; do
		top=/run/runners-top/$drive
		mkdir -p "$top"
		mountpoint -q "$top" || mount -o subvolid=5 "UUID=${uuids[$drive]}" "$top"
		mkdir -p "$top/@runners"
	done

	# each runner's subvolume on its drive: moved from the drive that holds it, or made
	local runner target from fstab=""
	for runner in $(printf '%s\n' "${!runners[@]}" | sort -V); do
		target=${runners[$runner]}
		[[ -v uuids[$target] ]] || { echo "SKIP $runner: drive $target is not unlocked" >&2; continue; }
		if [[ ! -d /run/runners-top/$target/@runners/$runner ]]; then
			from=$(held_by "$runner")
			if [[ $from ]]; then
				move_runner "$runner" "$from" "$target"
			else
				run btrfs subvolume create "/run/runners-top/$target/@runners/$runner"
			fi
		fi
		fstab+="UUID=${uuids[$target]} /runners/$runner btrfs $mount_opts,subvol=/@runners/$runner,nofail,x-systemd.device-timeout=30s 0 0"$'\n'
	done

	# a subvolume the mapping no longer puts where it sits is left alone, and named
	local held
	for held in /run/runners-top/*/@runners/*; do
		[[ -d $held ]] || continue
		drive=${held#/run/runners-top/}
		drive=${drive%%/*}
		runner=${held##*/}
		if [[ ${runners[$runner]:-} != "$drive" ]]; then
			echo "WARN: @runners/$runner on drive $drive is not mapped there, delete it once it holds nothing: btrfs subvolume delete on its top level" >&2
		fi
	done
	unmount_tops
	changed=false
	write_block /etc/fstab <<< "${fstab%$'\n'}"
	if $changed; then run systemctl daemon-reload; fi

	# mount through the units the fstab above generates, then hand each runner to the operator
	install -d -m 755 -o root -g root /runners
	while read -r runner; do
		mkdir -p "/runners/$runner"
		unit=$(systemd-escape -p --suffix=mount "/runners/$runner")
		mountpoint -q "/runners/$runner" || run systemctl start "$unit"
		[[ $(stat -c %U:%G "/runners/$runner") == "$owner:$owner" ]] || run chown "$owner:$owner" "/runners/$runner"
	done < <(grep -o ' /runners/r[0-9]* ' <<< "$fstab" | xargs -n1 basename)
	findmnt -t btrfs -o TARGET,SOURCE -l | grep '^/runners/' || true
	echo "PASS runners $device"
}

[[ $# -ge 2 ]] || usage
mode=$1
device=$2
load_conf "$device"
case $mode in
	apply) apply ;;
	format) [[ $# -eq 3 ]] || usage; format "$3" ;;
	*) usage ;;
esac
