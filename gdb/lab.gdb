# gdb settings and helpers, loaded by "./run.sh gdb <arch>".
# The lx-* commands (lx-dmesg, lx-ps, lx-symbols, ...) come from the kernel's
# own vmlinux-gdb.py and are loaded together with vmlinux.

set pagination off
set confirm off
set print pretty on

# Allow breakpoints on module functions before the module is loaded
set breakpoint pending on

define lab-boot
	hbreak start_kernel
	continue
end
document lab-boot
Continue until start_kernel(), the first C function of generic kernel code.
end

define lab-module
	eval "lx-symbols %s", $lab_module_dir
end
document lab-module
Load the symbols of lab.ko. Run it once, modules loaded afterwards get their
symbols loaded automatically when insmod runs.
end
