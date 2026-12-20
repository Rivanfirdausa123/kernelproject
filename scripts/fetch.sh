# Downloading and unpacking the kernel and BusyBox sources.

# download <url> <file>
download() {
	local url=$1 file=$2

	[ -f "$file" ] && return 0
	mkdir -p "$(dirname "$file")"
	log "downloading $(basename "$file")"
	curl -fL --retry 3 -o "$file.part" "$url" || die "download failed: $url"
	mv "$file.part" "$file"
}

# unpack <tarball> <dest> [tar options...]
#
# Unpack into a temporary directory first, so an interrupted run never leaves
# a half extracted tree behind that looks complete.
unpack() {
	local tarball=$1 dest=$2 tmp
	shift 2

	tmp=$(mktemp -d "$SRC_DIR/.unpack.XXXXXX")
	tar -xf "$tarball" -C "$tmp" "$@" || { rm -rf "$tmp"; die "cannot unpack $tarball"; }
	mv "$tmp"/* "$dest"
	rmdir "$tmp"
}

# The kernel tarball is 1.5 GB once unpacked, most of it drivers and
# architectures the lab never builds. Only the files picked by
# scripts/kernel-files.awk are extracted.
fetch_kernel() {
	local major=${KERNEL_VERSION%%.*}
	local tarball=$DL_DIR/linux-$KERNEL_VERSION.tar.xz
	local list

	[ -f "$KERNEL_SRC/Makefile" ] && return 0

	download "https://cdn.kernel.org/pub/linux/kernel/v$major.x/linux-$KERNEL_VERSION.tar.xz" \
		"$tarball"

	log "unpacking linux-$KERNEL_VERSION (trimmed)"
	mkdir -p "$SRC_DIR"
	list=$(mktemp)
	tar -tf "$tarball" |
		awk -v keep="${KEEP_TREES:-}" -f "$LAB_ROOT/scripts/kernel-files.awk" >"$list"
	unpack "$tarball" "$KERNEL_SRC" --no-recursion --verbatim-files-from -T "$list"
	rm -f "$list"

	[ -n "${KEEP_DOWNLOADS:-}" ] || rm -f "$tarball"
}

fetch_busybox() {
	local tarball=$DL_DIR/busybox-$BUSYBOX_VERSION.tar.bz2

	[ -f "$BUSYBOX_SRC/Makefile" ] && return 0

	download "https://busybox.net/downloads/busybox-$BUSYBOX_VERSION.tar.bz2" "$tarball"

	log "unpacking busybox-$BUSYBOX_VERSION"
	mkdir -p "$SRC_DIR"
	unpack "$tarball" "$BUSYBOX_SRC"

	[ -n "${KEEP_DOWNLOADS:-}" ] || rm -f "$tarball"
}
