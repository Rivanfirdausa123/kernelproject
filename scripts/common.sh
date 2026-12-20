# Settings and helpers shared by run.sh and the other scripts.
# Every setting below can be overridden from the environment.

LAB_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

KERNEL_VERSION=${KERNEL_VERSION:-6.12}
BUSYBOX_VERSION=${BUSYBOX_VERSION:-1.36.1}

DL_DIR=${DL_DIR:-$LAB_ROOT/downloads}
SRC_DIR=$LAB_ROOT/src
OUT_DIR=$LAB_ROOT/out

KERNEL_SRC=$SRC_DIR/linux-$KERNEL_VERSION
BUSYBOX_SRC=$SRC_DIR/busybox-$BUSYBOX_VERSION

JOBS=${JOBS:-$(nproc)}
MEMORY=${MEMORY:-256M}
CPUS=${CPUS:-1}
GDB_PORT=${GDB_PORT:-1234}
APPEND=${APPEND:-}

if [ -t 1 ]; then
	c_info=$'\e[1;34m' c_warn=$'\e[1;33m' c_err=$'\e[1;31m' c_off=$'\e[0m'
else
	c_info='' c_warn='' c_err='' c_off=''
fi

log()  { printf '%s==>%s %s\n' "$c_info" "$c_off" "$*"; }
warn() { printf '%swarning:%s %s\n' "$c_warn" "$c_off" "$*" >&2; }
die()  { printf '%serror:%s %s\n' "$c_err" "$c_off" "$*" >&2; exit 1; }

# set_arch <name>
#
# Select the target architecture. Accepts the usual aliases and fills in
# everything the build and boot steps need to know about it.
set_arch() {
	case $1 in
	x86_64 | x86 | amd64)
		ARCH=x86_64
		KARCH=x86
		MACHINE=x86_64
		KTARGET=bzImage
		KIMAGE=arch/x86/boot/bzImage
		QEMU=qemu-system-x86_64
		QEMU_ARGS=(-machine q35)
		CONSOLE=ttyS0
		GDB_ARCH=i386:x86-64
		;;
	arm64 | aarch64)
		ARCH=arm64
		KARCH=arm64
		MACHINE=aarch64
		KTARGET=Image
		KIMAGE=arch/arm64/boot/Image
		QEMU=qemu-system-aarch64
		QEMU_ARGS=(-machine virt -cpu cortex-a57)
		CONSOLE=ttyAMA0
		GDB_ARCH=aarch64
		;;
	riscv | riscv64)
		ARCH=riscv
		KARCH=riscv
		MACHINE=riscv64
		KTARGET=Image
		KIMAGE=arch/riscv/boot/Image
		QEMU=qemu-system-riscv64
		QEMU_ARGS=(-machine virt -bios default)
		CONSOLE=ttyS0
		GDB_ARCH=riscv:rv64
		;;
	*)
		return 1
		;;
	esac

	# No cross compiler is needed when the target matches the host.
	if [ -z "${CROSS_COMPILE+set}" ]; then
		if [ "$(uname -m)" = "$MACHINE" ]; then
			CROSS_COMPILE=
		else
			CROSS_COMPILE=$MACHINE-linux-gnu-
		fi
	fi

	BUILD=$OUT_DIR/$ARCH
	KBUILD=$BUILD/linux
}

# Run make in the kernel tree, building into out/<arch>/linux.
kmake() {
	make -C "$KERNEL_SRC" O="$KBUILD" ARCH="$KARCH" \
		CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" "$@"
}

# Run make in the BusyBox tree, building into out/<arch>/busybox.
bbmake() {
	make -C "$BUSYBOX_SRC" O="$BUILD/busybox" \
		CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" "$@"
}
