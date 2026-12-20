# Attaching gdb to a guest started with "./run.sh <arch> --debug".
# Extra arguments are passed on to gdb, after the lab's own setup.

# Print a gdb that understands the target architecture.
find_gdb() {
	local gdb

	for gdb in ${GDB:-} gdb-multiarch gdb; do
		command -v "$gdb" >/dev/null || continue
		if "$gdb" -nx -batch -ex "set architecture $GDB_ARCH" >/dev/null 2>&1; then
			echo "$gdb"
			return 0
		fi
	done
	return 1
}

gdb_attach() {
	local gdb vmlinux=$KBUILD/vmlinux

	[ -f "$vmlinux" ] || die "no vmlinux for $ARCH, run: ./run.sh build $ARCH"
	gdb=$(find_gdb) || die "no gdb with $GDB_ARCH support, install gdb-multiarch"

	# vmlinux-gdb.py, the kernel's lx-* commands, sits next to vmlinux and
	# is only loaded from directories marked as safe.
	exec "$gdb" -q \
		-iex "add-auto-load-safe-path $KBUILD" \
		-ex "file $vmlinux" \
		-ex "set \$lab_module_dir = \"$BUILD/module\"" \
		-x "$LAB_ROOT/gdb/lab.gdb" \
		-ex "target remote :$GDB_PORT" \
		"$@"
}
