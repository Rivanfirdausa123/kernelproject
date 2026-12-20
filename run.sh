#!/usr/bin/env bash
#
# Build and boot Linux for x86_64, arm64 or riscv in QEMU, and debug it with
# gdb. Run without arguments for help.

set -euo pipefail

source "$(dirname "$0")/scripts/common.sh"
source "$LAB_ROOT/scripts/fetch.sh"
source "$LAB_ROOT/scripts/build.sh"
source "$LAB_ROOT/scripts/qemu.sh"
source "$LAB_ROOT/scripts/gdb.sh"

usage() {
	cat <<EOF
usage: ./run.sh <arch> [options]      build what is needed, then boot
       ./run.sh <command> [args]

architectures:
  x86_64, arm64, riscv

boot options:
  -d, --debug       halt at the first instruction and wait for gdb
  -n, --no-build    boot what is already built

commands:
  gdb <arch> [gdb args]     attach gdb to a guest started with --debug
  build <arch> [step]       build everything, or one step: kernel, busybox,
                            module, rootfs
  menuconfig <arch>         change the kernel config interactively
  clean <arch|all>          remove build output
  distclean                 remove build output and sources
  size                      show disk usage
  check [arch]              check that the host tools are installed

environment:
  KERNEL_VERSION=$KERNEL_VERSION  BUSYBOX_VERSION=$BUSYBOX_VERSION  JOBS=$JOBS
  MEMORY=$MEMORY  CPUS=$CPUS  GDB_PORT=$GDB_PORT  APPEND="extra kernel arguments"
EOF
}

need_arch() {
	[ $# -gt 0 ] || die "missing architecture (x86_64, arm64 or riscv)"
	set_arch "$1" || die "unknown architecture '$1' (x86_64, arm64 or riscv)"
}

cmd_boot() {
	local debug= build=1

	need_arch "$1"
	shift
	while [ $# -gt 0 ]; do
		case $1 in
		-d | --debug) debug=1 ;;
		-n | --no-build) build= ;;
		*) die "unknown option '$1'" ;;
		esac
		shift
	done

	[ -n "$build" ] && build_all
	qemu_boot "$debug"
}

cmd_build() {
	need_arch "${1:-}"

	case ${2:-all} in
	all) build_all force ;;
	kernel) fetch_kernel && kernel_build ;;
	busybox) fetch_busybox && busybox_build ;;
	module) module_build ;;
	rootfs) rootfs_build ;;
	*) die "unknown build step '$2'" ;;
	esac
}

cmd_menuconfig() {
	need_arch "${1:-}"
	fetch_kernel
	kernel_config
	kmake menuconfig
	log "run './run.sh build $ARCH kernel' to build with the new config"
}

cmd_clean() {
	case ${1:-} in
	all) rm -rf "$OUT_DIR" ;;
	"") die "clean what? an architecture or 'all'" ;;
	*) need_arch "$1" && rm -rf "$BUILD" ;;
	esac
}

cmd_size() {
	local dir

	for dir in "$SRC_DIR"/* "$OUT_DIR"/* "$DL_DIR"; do
		[ -e "$dir" ] && du -sh "$dir"
	done
	du -sh "$LAB_ROOT" | sed 's/\t.*/\ttotal/'
}

# Print the tools missing for one architecture. Runs in a subshell, so the
# settings made by set_arch do not leak into the next round.
check_arch() {
	set_arch "$1"
	command -v "${CROSS_COMPILE}gcc" >/dev/null || echo "${CROSS_COMPILE}gcc"
	command -v "$QEMU" >/dev/null || echo "$QEMU"
	find_gdb >/dev/null || echo "gdb for $GDB_ARCH"
}

cmd_check() {
	local arches=(x86_64 arm64 riscv) missing=() a tool

	[ $# -gt 0 ] && arches=("$1")

	for tool in make gcc flex bison bc perl cpio curl xz bzip2 tar gzip; do
		command -v "$tool" >/dev/null || missing+=("$tool")
	done
	[ -f /usr/include/libelf.h ] || missing+=("libelf headers")

	for a in "${arches[@]}"; do
		(set_arch "$a") || die "unknown architecture '$a'"
		mapfile -t -O "${#missing[@]}" missing < <(check_arch "$a")
	done

	if [ ${#missing[@]} -eq 0 ]; then
		log "all host tools found"
		return 0
	fi

	warn "missing: ${missing[*]}"
	cat <<EOF >&2

On Debian or Ubuntu everything can be installed with:

  sudo apt install build-essential flex bison bc perl cpio curl xz-utils bzip2 \\
      libelf-dev libncurses-dev gdb-multiarch \\
      gcc-aarch64-linux-gnu gcc-riscv64-linux-gnu \\
      qemu-system-x86 qemu-system-arm qemu-system-misc
EOF
	return 1
}

main() {
	[ $# -gt 0 ] || { usage; exit 0; }

	case $1 in
	-h | --help | help) usage ;;
	gdb) need_arch "${2:-}" && shift 2 && gdb_attach "$@" ;;
	build) shift && cmd_build "$@" ;;
	menuconfig) cmd_menuconfig "${2:-}" ;;
	clean) cmd_clean "${2:-}" ;;
	distclean) rm -rf "$OUT_DIR" "$SRC_DIR" "$LAB_ROOT/downloads" ;;
	size) cmd_size ;;
	check) shift && cmd_check "$@" ;;
	*) cmd_boot "$@" ;;
	esac
}

main "$@"
