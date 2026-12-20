# Building the kernel, BusyBox, the lab module and the initramfs.
#
# By default the object files are deleted once a build has finished. That
# keeps each architecture around 60 MB instead of 400 MB, at the price of a
# full rebuild the next time the kernel is built. Set KEEP_OBJECTS=1 while
# working on kernel code to get fast incremental builds instead.

config_fragments() {
	echo "$LAB_ROOT/configs/common.config"
	echo "$LAB_ROOT/configs/$ARCH.config"
	[ -f "$LAB_ROOT/configs/local.config" ] && echo "$LAB_ROOT/configs/local.config"
	return 0
}

# True when there is no .config yet or a fragment changed after it was made.
kernel_config_stale() {
	local f

	[ -f "$KBUILD/.config" ] || return 0
	while IFS= read -r f; do
		[ "$f" -nt "$KBUILD/.config" ] && return 0
	done < <(config_fragments)
	return 1
}

# The .config is generated from allnoconfig plus the fragments in configs/,
# so only what the lab asks for gets built.
kernel_config() {
	local merged=$KBUILD/lab.config

	kernel_config_stale || return 0

	log "configuring linux for $ARCH"
	mkdir -p "$KBUILD"
	config_fragments | xargs cat >"$merged"
	kmake -s allnoconfig KCONFIG_ALLCONFIG="$merged"
	kernel_check_config "$merged"
}

# Kconfig silently drops options whose dependencies are not met. Point out
# every option from the fragments that did not end up in the final .config.
kernel_check_config() {
	local line sym

	while IFS= read -r line; do
		case $line in
		CONFIG_*=*)
			grep -qxF "$line" "$KBUILD/.config" ||
				warn "config: wanted $line, got '$(grep "^${line%%=*}=" "$KBUILD/.config")'"
			;;
		"# CONFIG_"*" is not set")
			sym=${line#\# }
			sym=${sym%% *}
			grep -q "^$sym=" "$KBUILD/.config" && warn "config: $sym is still enabled"
			;;
		esac
	done <"$1"
}

kernel_build() {
	kernel_config
	log "building linux $KERNEL_VERSION for $ARCH"
	kmake "$KTARGET" modules scripts_gdb

	[ -n "${KEEP_OBJECTS:-}" ] && return 0

	# What is left is enough to boot, to debug with gdb and to build
	# external modules against.
	find "$KBUILD" -type f \( -name '*.o' -o -name '*.a' -o -name '.*.cmd' \
		-o -name '.tmp_vmlinux*' -o -name 'vmlinux.bin*' \) -delete
}

busybox_build() {
	if [ ! -f "$BUILD/busybox/.config" ]; then
		log "configuring busybox for $ARCH"
		mkdir -p "$BUILD/busybox"
		bbmake -s defconfig >/dev/null
		# Link statically so the rootfs needs no shared libraries. "tc" does
		# not build against recent kernel headers and is not needed here.
		sed -i -e 's/^# CONFIG_STATIC is not set$/CONFIG_STATIC=y/' \
			-e 's/^CONFIG_TC=y$/# CONFIG_TC is not set/' \
			"$BUILD/busybox/.config"
		bbmake -s oldconfig </dev/null >/dev/null 2>&1
	fi

	log "building busybox $BUSYBOX_VERSION for $ARCH"
	bbmake -s busybox busybox.links

	[ -n "${KEEP_OBJECTS:-}" ] && return 0

	find "$BUILD/busybox" -type f \( -name '*.o' -o -name '*.a' -o -name '.*.cmd' \
		-o -name 'busybox_unstripped*' \) -delete
}

module_build() {
	local dir=$BUILD/module

	# Kbuild writes its output next to the sources, so build from a copy
	# per architecture. "cp -p" keeps timestamps so make stays incremental.
	mkdir -p "$dir"
	cp -p "$LAB_ROOT"/module/Kbuild "$LAB_ROOT"/module/*.c "$dir"/

	log "building lab module for $ARCH"
	make -C "$KBUILD" ARCH="$KARCH" CROSS_COMPILE="$CROSS_COMPILE" M="$dir" modules
}

# Assemble out/<arch>/rootfs and pack it into out/<arch>/rootfs.cpio.gz.
# The archive is written by the kernel's own gen_initramfs.sh, which can add
# device nodes and map file ownership to root without needing root rights.
rootfs_build() {
	local root=$BUILD/rootfs
	local cpio=$BUILD/rootfs.cpio
	local link

	log "packing initramfs for $ARCH"
	rm -rf "$root"
	mkdir -p "$root"/{bin,dev,proc,sys,tmp,root,lib/modules}

	install -m 0755 "$BUILD/busybox/busybox" "$root/bin/busybox"
	while IFS= read -r link; do
		[ "$link" = /bin/busybox ] && continue
		mkdir -p "$root${link%/*}"
		ln -s /bin/busybox "$root$link"
	done <"$BUILD/busybox/busybox.links"
	ln -s /bin/busybox "$root/init"

	cp -R "$LAB_ROOT/rootfs/overlay/." "$root/"
	cp "$BUILD/module/lab.ko" "$root/lib/modules/"

	(cd "$KBUILD" && sh "$KERNEL_SRC/usr/gen_initramfs.sh" -o "$cpio" \
		-u "$(id -u)" -g "$(id -g)" "$root" "$LAB_ROOT/rootfs/devices.list")
	gzip -9nf "$cpio"
}

# build_all [force]
#
# Without "force" only what is missing gets built. With KEEP_OBJECTS=1 the
# kernel build runs every time, make then only rebuilds what changed.
build_all() {
	local force=${1:-}

	fetch_kernel
	fetch_busybox

	if [ -n "$force" ] || [ -n "${KEEP_OBJECTS:-}" ] ||
	   [ ! -f "$KBUILD/$KIMAGE" ] || kernel_config_stale; then
		kernel_build
	fi

	if [ -n "$force" ] || [ ! -x "$BUILD/busybox/busybox" ]; then
		busybox_build
	fi

	module_build
	rootfs_build
}
