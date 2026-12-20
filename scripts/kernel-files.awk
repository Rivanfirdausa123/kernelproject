# Pick the files to extract from the kernel tarball.
#
# Reads the output of "tar -t" and prints the paths worth keeping. Kconfig,
# Kbuild and Makefiles are always kept, even inside trees whose sources are
# dropped, because the build system reads them whatever the config says.
#
# Extra trees can be kept by passing a space separated list in "keep", for
# example: awk -v keep="drivers/virtio drivers/block" -f kernel-files.awk

BEGIN {
	keep_arch["x86"]
	keep_arch["arm64"]
	keep_arch["riscv"]

	# The only driver trees, and single files, the lab configs build.
	# Everything else under drivers/ is reduced to its build files.
	n = split("drivers/acpi drivers/amba drivers/base drivers/bus " \
		  "drivers/char drivers/clocksource drivers/firmware " \
		  "drivers/input drivers/irqchip drivers/of drivers/pci " \
		  "drivers/pnp drivers/power drivers/rtc drivers/tty " \
		  "drivers/video drivers/mfd/syscon.c " keep, list, " ")
	for (i = 1; i <= n; i++)
		keep_tree[list[i]]

	# Common clock code is selected by arm64 and riscv, the per-vendor
	# subdirectories never are.
	shallow_tree["drivers/clk"]

	# Trees outside drivers/ that no lab config builds.
	n = split("Documentation samples sound net " \
		  "fs/bcachefs fs/btrfs fs/xfs fs/ext4 fs/f2fs fs/ocfs2 " \
		  "fs/nfs fs/nfsd fs/smb fs/gfs2 fs/ntfs3 fs/ceph fs/jfs " \
		  "fs/ubifs fs/erofs fs/afs", list, " ")
	for (i = 1; i <= n; i++)
		drop_tree[list[i]]
}

function under(path, dirs,    d) {
	for (d in dirs)
		if (path == d || index(path, d "/") == 1)
			return 1
	return 0
}

function directly_under(path, dirs,    d) {
	for (d in dirs)
		if (index(path, d "/") == 1 && index(substr(path, length(d) + 2), "/") == 0)
			return 1
	return 0
}

{
	# Strip the leading "linux-x.y/" component.
	path = $0
	sub(/^[^\/]*\/?/, "", path)

	if (path == "") {
		print
		next
	}

	n = split(path, part, "/")
	name = part[n] == "" ? part[n - 1] : part[n]

	# Of the other architectures only the build files are needed. Generic
	# Kconfig files source a few of them inside "if ARM" style blocks, and
	# some generic Makefiles include rules from arch/um.
	if (part[1] == "arch" && n >= 3 && !(part[2] in keep_arch)) {
		if (name ~ /^(Kconfig|Makefile)/)
			print
		next
	}

	# Userspace tools the kernel build does not need. tools/objtool and
	# the libraries it uses are kept, x86 builds depend on them.
	if (path ~ /^tools\/(testing|perf|power|tracing|bpf|net|virtio|sched_ext)\//)
		next

	if (name ~ /^(Kconfig|Kbuild|Makefile)/ || path ~ /\/$/) {
		print
		next
	}

	# Device trees are only needed for "make dtbs"; QEMU supplies its own.
	if (path ~ /^arch\/[^\/]+\/boot\/dts\//)
		next

	if (under(path, drop_tree))
		next

	if (part[1] == "drivers" && n > 2 && !under(path, keep_tree) &&
	    !directly_under(path, shallow_tree))
		next

	print
}
