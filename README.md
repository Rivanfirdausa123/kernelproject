# Kernel Lab

[![build](https://github.com/Rivanfirdausa123/kernelproject/actions/workflows/build.yml/badge.svg)](https://github.com/Rivanfirdausa123/kernelproject/actions/workflows/build.yml)

A small environment for building Linux for x86_64, arm64 and riscv64,
booting it in QEMU on a BusyBox initramfs, and stepping through it line by
line with gdb. Everything goes through one script:

```sh
./run.sh riscv            # build whatever is missing, then boot
./run.sh riscv --debug    # same, but halt and wait for gdb
./run.sh gdb riscv        # attach gdb, from a second terminal
```

It is meant as a base for other kernel projects: the configs are minimal,
builds take a minute or two, and the whole thing with all three
architectures built fits in about 430 MB of disk.

## What is inside

- **Linux 6.12**, configured from `allnoconfig` plus a few short fragments in
  `configs/`, with debug info and the kernel's gdb scripts enabled.
- **BusyBox 1.36.1**, linked statically, as the entire userspace.
- **lab.ko**, a tiny module in `module/` that gives you something of your
  own to put breakpoints on.
- **gdb helpers** in `gdb/lab.gdb`, on top of the kernel's own `lx-*`
  commands.

## Requirements

On Debian or Ubuntu:

```sh
sudo apt install build-essential flex bison bc perl cpio curl xz-utils bzip2 \
    libelf-dev libncurses-dev gdb-multiarch \
    gcc-aarch64-linux-gnu gcc-riscv64-linux-gnu \
    qemu-system-x86 qemu-system-arm qemu-system-misc
```

`./run.sh check` tells you what is still missing. If you only care about one
architecture, `./run.sh check arm64` checks just that one.

Tested on Ubuntu 22.04 with GCC 11.4, QEMU 6.2 and gdb 12.1.

## Usage

```
./run.sh <arch> [options]       build what is needed, then boot
./run.sh gdb <arch> [gdb args]  attach gdb to a guest started with --debug
./run.sh build <arch> [step]    build everything, or one step: kernel,
                                busybox, module, rootfs
./run.sh menuconfig <arch>      change the kernel config interactively
./run.sh clean <arch|all>       remove build output
./run.sh distclean              remove build output and sources
./run.sh size                   show disk usage
./run.sh check [arch]           check the host tools
```

`<arch>` is `x86_64`, `arm64` or `riscv`. The aliases `x86`, `amd64`,
`aarch64` and `riscv64` work too.

Boot options:

| Option            | Effect                                           |
|-------------------|--------------------------------------------------|
| `-d`, `--debug`   | halt at the first instruction, wait for gdb      |
| `-n`, `--no-build`| boot what is already built, skip the build step  |

The first run downloads the sources (about 150 MB), builds everything and
boots. You end up in a shell:

```
  Kernel Lab: Linux 6.12.0 on riscv64
  Try 'insmod /lib/modules/lab.ko'. Type 'poweroff' to leave.

lab:~#
```

Leave with `poweroff` (or `reboot`, which also ends QEMU). If the guest
hangs, `Ctrl-a x` always gets you out. Typing `exit` only starts a new
shell, since the shell is all the guest runs.

### Settings

All of these are environment variables:

| Variable          | Default   | Meaning                                       |
|-------------------|-----------|-----------------------------------------------|
| `KERNEL_VERSION`  | `6.12`    | kernel release to download                    |
| `BUSYBOX_VERSION` | `1.36.1`  | BusyBox release to download                   |
| `JOBS`            | `nproc`   | parallel make jobs                            |
| `MEMORY`          | `256M`    | guest RAM                                     |
| `CPUS`            | `1`       | guest CPUs                                    |
| `GDB_PORT`        | `1234`    | port of QEMU's gdb server                     |
| `APPEND`          |           | extra kernel command line, e.g. `earlycon`    |
| `CROSS_COMPILE`   | per arch  | toolchain prefix, e.g. `riscv64-unknown-linux-gnu-` |
| `KEEP_OBJECTS`    |           | keep object files, see below                  |
| `KEEP_DOWNLOADS`  |           | keep the tarballs after unpacking             |
| `KEEP_TREES`      |           | extra kernel source trees to unpack           |

## Debugging with gdb

Start the guest halted in one terminal:

```sh
./run.sh x86_64 --debug
```

and attach from another:

```sh
./run.sh gdb x86_64
```

gdb loads `vmlinux`, the kernel's Python helpers and `gdb/lab.gdb`, then
connects to QEMU. The CPU is still sitting at the reset vector. `lab-boot`
runs it to `start_kernel()`:

```
(gdb) lab-boot
Breakpoint 1, start_kernel () at init/main.c:908
908		set_task_stack_end_magic(&init_task);
(gdb) next
909		smp_setup_processor_id();
(gdb) bt
#0  start_kernel () at init/main.c:909
#1  x86_64_start_reservations (...) at arch/x86/kernel/head64.c:507
#2  x86_64_start_kernel (...) at arch/x86/kernel/head64.c:488
#3  secondary_startup_64 () at arch/x86/kernel/head_64.S:413
```

`lab-boot` uses a hardware breakpoint. At reset the kernel is not mapped at
its virtual addresses yet, so a normal `break` cannot write its trap
instruction there. Once you are in `start_kernel()`, plain `break` works.

Useful commands from the kernel's scripts:

| Command       | Shows                                   |
|---------------|-----------------------------------------|
| `lx-dmesg`    | the kernel log buffer                   |
| `lx-ps`       | all tasks                               |
| `lx-lsmod`    | loaded modules                          |
| `lx-version`  | the running kernel's version string     |
| `lx-symbols`  | loads symbols of modules                |

Run `apropos lx-` in gdb for the full list.

On x86_64 the guest runs under KVM when it can, but `--debug` always uses
plain emulation, which makes single stepping predictable.

### Debugging the lab module

`module/lab.c` creates `/proc/lab`. Writing a number to it counts the steps
of the Collatz sequence for that number, reading it shows the result. The
counting happens in `collatz_steps()`, which is easy to step through.

In gdb, after `lab-boot`:

```
(gdb) lab-module
(gdb) break collatz_steps
Function "collatz_steps" not defined.
Breakpoint 2 (collatz_steps) pending.
(gdb) continue
```

`lab-module` runs `lx-symbols` for the module directory, which also makes
gdb pick up module symbols automatically whenever a module gets loaded.
Now, in the guest:

```
lab:~# insmod /lib/modules/lab.ko
lab:~# echo 27 > /proc/lab
```

and gdb stops:

```
Breakpoint 2, collatz_steps (n=27) at lab.c:38
38		while (n > 1) {
(gdb) next
39			if (n & 1)
(gdb) next
40				n = 3 * n + 1;
(gdb) finish
Run till exit from #0  collatz_steps (n=27) at lab.c:38
lab_write (...) at lab.c:81
Value returned is $1 = 111
```

Extra arguments to `./run.sh gdb` go straight to gdb, so a session can also
be scripted:

```sh
./run.sh gdb arm64 -batch -ex lab-boot -ex bt -ex kill
```

## Disk usage

Measured after building all three architectures:

| What                    | Size   |
|-------------------------|--------|
| kernel source (trimmed) | 232 MB |
| BusyBox source          | 20 MB  |
| x86_64 build            | 68 MB  |
| arm64 build             | 55 MB  |
| riscv build             | 55 MB  |
| **total**               | **433 MB** |

`./run.sh size` prints the current numbers. Three things keep it this small:

1. **The kernel source is trimmed while unpacking.** The full 6.12 tree is
   about 1.5 GB. `scripts/kernel-files.awk` drops the other architectures,
   the documentation and every driver tree the lab never builds. Kconfig
   files and Makefiles are always kept, so the build system still sees a
   complete tree.
2. **Object files are deleted after each build.** What remains is enough to
   boot, to debug with gdb and to build modules against.
3. **Debug info is compressed**, which gdb reads without any extra steps.
   The tarballs are deleted once they are unpacked.

While a kernel build runs, its object files take another 300 MB or so,
until the build is done.

### Working on kernel code

Deleting object files means every kernel build starts from scratch, which
takes one to two minutes. That is fine for booting and debugging, but slow
when you are editing kernel code. In that case keep the objects:

```sh
KEEP_OBJECTS=1 ./run.sh x86_64
```

With `KEEP_OBJECTS=1` the kernel build runs on every boot and only rebuilds
what changed. Expect about 400 MB per architecture in this mode.

Without it, `./run.sh <arch>` only builds the kernel when there is no image
yet or a config fragment changed. After editing kernel sources, rebuild it
explicitly with `./run.sh build <arch> kernel`.

## Changing the kernel config

The config of each architecture is `allnoconfig` plus:

- `configs/common.config`, shared by all architectures,
- `configs/<arch>.config`,
- `configs/local.config`, if it exists. It is ignored by git, so it is the
  place for your own experiments.

The config is regenerated as soon as one of these files changes. If Kconfig
drops an option because its dependencies are missing, the build says so:

```
warning: config: wanted CONFIG_FOO=y, got ''
```

`./run.sh menuconfig <arch>` works as usual. Its changes last until the
next time a fragment changes, so anything you want to keep belongs in a
fragment.

Enabling a driver whose sources were trimmed away needs those sources
unpacked again. Name the trees in `KEEP_TREES` and fetch the kernel anew:

```sh
rm -rf src/linux-6.12
KEEP_TREES="drivers/virtio drivers/block" ./run.sh build x86_64
```

## Layout

```
run.sh                  entry point
scripts/
  common.sh             settings, architecture table, helpers
  fetch.sh              downloading and unpacking
  kernel-files.awk      which kernel files get unpacked
  build.sh              kernel, BusyBox, module and initramfs builds
  qemu.sh               booting
  gdb.sh                attaching gdb
configs/                kernel config fragments
rootfs/
  overlay/              files copied into the initramfs
  devices.list          device nodes added to the initramfs
module/                 the lab module
gdb/lab.gdb             gdb settings and helpers

downloads/  src/  out/  created by the build, ignored by git
```

Each architecture builds into `out/<arch>/`: the kernel in `linux/`,
BusyBox in `busybox/`, the module in `module/`, and the initramfs in
`rootfs/` and `rootfs.cpio.gz`.

## Notes

- **riscv** needs `CONFIG_RISCV_ISA_FALLBACK`, because QEMU before 8.2
  describes the CPU only with the old `riscv,isa` device tree property.
  Reboot goes through the syscon driver for the same reason, older OpenSBI
  builds lack the SBI reset extension.
- **`__init` and `__exit`** are left out of `lab.c` on purpose. `lx-symbols`
  only tells gdb where `.text` and the data sections of a module are, so
  functions in `.init.text` or `.exit.text` would show up under the wrong
  names.
- **x86_64** needs the libelf headers to build `objtool`. Its config
  includes ACPI, which is how `poweroff` reaches QEMU, and PCI, which the
  ACPI tables of the q35 machine depend on.

## License

MIT, see [LICENSE](LICENSE). The one exception is `module/lab.c`, which is
GPL-2.0 like the kernel it is built against, as its SPDX header says.
