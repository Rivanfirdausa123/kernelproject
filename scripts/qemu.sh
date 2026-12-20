# Booting the kernel in QEMU.

# qemu_boot [debug]
#
# With "debug" the CPU is held at the first instruction until a debugger
# connects on $GDB_PORT.
qemu_boot() {
	local debug=${1:-}
	local image=$KBUILD/$KIMAGE
	local initrd=$BUILD/rootfs.cpio.gz
	local args

	[ -f "$image" ] || die "no kernel image for $ARCH, run: ./run.sh build $ARCH"
	[ -f "$initrd" ] || die "no initramfs for $ARCH, run: ./run.sh build $ARCH"
	command -v "$QEMU" >/dev/null || die "$QEMU not found, see ./run.sh check"

	args=(
		"${QEMU_ARGS[@]}"
		-m "$MEMORY"
		-smp "$CPUS"
		-kernel "$image"
		-initrd "$initrd"
		-append "console=$CONSOLE nokaslr $APPEND"
		-nographic
		-nic none
		-no-reboot
	)

	# KVM makes x86_64 boot near native speed on an x86_64 host. It stays off
	# while debugging, single stepping is more predictable under TCG.
	if [ "$ARCH" = x86_64 ]; then
		if [ -z "$debug" ] && [ "$(uname -m)" = x86_64 ] && [ -w /dev/kvm ]; then
			args+=(-accel kvm -cpu host)
		else
			args+=(-accel tcg -cpu max)
		fi
	fi

	if [ -n "$debug" ]; then
		args+=(-S -gdb "tcp::$GDB_PORT")
		log "waiting for gdb on port $GDB_PORT, run './run.sh gdb $ARCH' in another terminal"
	fi

	log "booting $ARCH (type 'poweroff' to stop it, or press Ctrl-a x)"
	exec "$QEMU" "${args[@]}"
}
