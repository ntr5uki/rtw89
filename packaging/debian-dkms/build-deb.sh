#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)

module=$(awk -F= '/^PACKAGE_NAME=/{gsub(/"/, "", $2); print $2}' "$REPO_ROOT/dkms.conf")
version=$(awk -F= '/^PACKAGE_VERSION=/{gsub(/"/, "", $2); print $2}' "$REPO_ROOT/dkms.conf")
revision=${DEBIAN_REVISION:-1}
package="${module}-dkms"
deb_version="${version}-${revision}"

build_dir="$REPO_ROOT/build/debian-dkms"
pkg_dir="$build_dir/${package}_${deb_version}_all"
out_dir="$REPO_ROOT/artifacts"
src_dir="$pkg_dir/usr/src/${module}-${version}"

rm -rf "$build_dir"
mkdir -p "$src_dir" "$pkg_dir/DEBIAN" "$out_dir"

cd "$REPO_ROOT"
tar \
	--exclude='.git' \
	--exclude='.github' \
	--exclude='artifacts' \
	--exclude='build' \
	--exclude='*.deb' \
	-cf - . | tar -xf - -C "$src_dir"

install -Dm644 "$REPO_ROOT/rtw89.conf" "$pkg_dir/etc/modprobe.d/rtw89.conf"
mkdir -p "$pkg_dir/lib/firmware/rtw89"
cp -a "$REPO_ROOT"/firmware/*.bin "$pkg_dir/lib/firmware/rtw89/"

cat > "$pkg_dir/DEBIAN/control" <<EOF
Package: $package
Version: $deb_version
Section: kernel
Priority: optional
Architecture: all
Maintainer: ntr5uki <tom3036@163.com>
Depends: dkms (>= 2.8), build-essential
Recommends: linux-headers-amd64 | linux-headers-generic, mokutil
Homepage: https://github.com/morrownr/rtw89
Description: Realtek RTW89 wireless driver source for DKMS
 This package installs the RTW89 driver source for use with DKMS.
 DKMS rebuilds the kernel modules for installed kernels when supported
 kernels are installed or upgraded.
 .
 Firmware files are installed under /lib/firmware/rtw89 and the upstream
 modprobe configuration is installed under /etc/modprobe.d.
EOF

cat > "$pkg_dir/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e

case "\$1" in
	configure)
		if command -v dkms >/dev/null 2>&1; then
			dkms remove -m "$module" -v "$version" --all >/dev/null 2>&1 || true
			dkms add -m "$module" -v "$version"
			dkms autoinstall -m "$module" -v "$version"
		fi
		;;
esac

exit 0
EOF

cat > "$pkg_dir/DEBIAN/prerm" <<EOF
#!/bin/sh
set -e

case "\$1" in
	remove|deconfigure)
		if command -v dkms >/dev/null 2>&1; then
			dkms remove -m "$module" -v "$version" --all >/dev/null 2>&1 || true
		fi
		;;
esac

exit 0
EOF

chmod 0755 "$pkg_dir/DEBIAN/postinst" "$pkg_dir/DEBIAN/prerm"
find "$pkg_dir" -type d -exec chmod 0755 {} +
find "$pkg_dir" -type f ! -path "$pkg_dir/DEBIAN/postinst" ! -path "$pkg_dir/DEBIAN/prerm" -exec chmod 0644 {} +

dpkg-deb --root-owner-group --build "$pkg_dir" "$out_dir/${package}_${deb_version}_all.deb"
