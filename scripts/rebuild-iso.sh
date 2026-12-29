#!/usr/bin/env bash
set -Eeuo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BUILD=${BUILD_DIR:-$REPO/.build/toubkalos}
ROOTFS="$BUILD/rootfs"
ISO="$BUILD/iso"
OUT=${OUTPUT:-$REPO/ToubkalOS-1.0-Atlas.iso}
BASE_ISO=${BASE_ISO:-https://github.com/angre/toubkal-os/releases/download/v1.0/Toubkal-OS-V3-Fixed.iso}
VOLUME=TOUBKALOS

for tool in xorriso unsquashfs mksquashfs chroot grub-mkimage grub-file zstd mkfs.vfat mmd mcopy curl; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Missing required tool: $tool" >&2; exit 1; }
done
# Fail fast if the host lacks the BIOS boot modules: without /usr/lib/grub/i386-pc
# the ISO builds "successfully" but cannot boot in legacy BIOS mode from a USB key.
[ -d /usr/lib/grub/i386-pc ] || { echo "Missing /usr/lib/grub/i386-pc (install grub-pc-bin)." >&2; exit 1; }
[ -f /usr/lib/grub/i386-pc/cdboot.img ] || { echo "Missing cdboot.img (install grub-pc-bin)." >&2; exit 1; }
[ -f /usr/lib/ISOLINUX/isolinux.bin ] || { echo "Missing isolinux.bin (install isolinux)." >&2; exit 1; }
[ -f /usr/lib/syslinux/modules/bios/ldlinux.c32 ] || { echo "Missing ldlinux.c32 (install syslinux-common)." >&2; exit 1; }
# Stop before any download or extraction if the Toubkal-Light/Toubkal-Dark themes, icons,
# wallpapers or any referenced file is missing.
if [ "${SKIP_THEME_VALIDATION:-0}" != 1 ]; then
  "$REPO/scripts/validate-theme.sh" || { echo "Theme validation failed: ISO build aborted." >&2; exit 1; }
fi
mkdir -p "$BUILD"

# Use a local ISO path or download the base ISO once.
if [ -f "$BASE_ISO" ]; then
  cp -f "$BASE_ISO" "$BUILD/original.iso"
elif [ ! -s "$BUILD/original.iso" ]; then
  curl -fL --retry 3 --continue-at - -o "$BUILD/original.iso" "$BASE_ISO"
fi

# Extract only on the first run; subsequent builds reuse the working tree.
if [ ! -d "$ROOTFS" ] || [ ! -d "$ISO/casper" ]; then
  rm -rf "$ROOTFS" "$ISO"
  mkdir -p "$ISO"
  xorriso -osirrox on -indev "$BUILD/original.iso" -extract / "$ISO"
  unsquashfs -d "$ROOTFS" -processors 4 "$ISO/casper/filesystem.squashfs"
fi

cleanup_mounts() {
  for path in dev/pts dev proc sys run; do
    mountpoint -q "$ROOTFS/$path" && umount -lf "$ROOTFS/$path" || true
  done
}
trap cleanup_mounts EXIT

[ -d "$ROOTFS" ] || { echo "Missing $ROOTFS" >&2; exit 1; }
[ -d "$ISO/casper" ] || { echo "Missing $ISO/casper" >&2; exit 1; }

KERNEL_VERSION=$(find "$ROOTFS/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -V | tail -n 1)
[ -n "$KERNEL_VERSION" ] || { echo "No installed kernel module tree" >&2; exit 1; }
[ -f "$ROOTFS/boot/vmlinuz-$KERNEL_VERSION" ] || { echo "Missing matching kernel" >&2; exit 1; }
[ -f "$ROOTFS/boot/initrd.img-$KERNEL_VERSION" ] || { echo "Missing matching initramfs" >&2; exit 1; }
echo "Using kernel $KERNEL_VERSION"

# Install the repository's ToubkalOS configuration and official artwork.
cp -a "$REPO/config/includes.chroot/." "$ROOTFS/"
cp "$REPO/config/packages.chroot/toubkal-artwork_1.0.0_all.deb" "$ROOTFS/tmp/"
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin dpkg -i /tmp/toubkal-artwork_1.0.0_all.deb
rm -f "$ROOTFS/tmp/toubkal-artwork_1.0.0_all.deb"
# Toubkal-Light (default) and Toubkal-Dark themes shipped in config/includes.chroot.
chmod 0755 "$ROOTFS/usr/bin/toubkal-apply-light-theme" "$ROOTFS/usr/bin/toubkal-apply-dark-theme" "$ROOTFS/usr/bin/toubkal-theme-chooser"
# Older builds shipped gtk-3.0/settings.ini in the themes, which freezes GTK 3 apps.
rm -f "$ROOTFS"/usr/share/themes/Toubkal-{Light,Dark}/gtk-3.0/settings.ini
for icons in Toubkal-Light Toubkal-Dark hicolor; do
  chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin gtk-update-icon-cache -q -f -t "/usr/share/icons/$icons" || true
done

# Use the lightweight GTK greeter instead of Unity Greeter, which can remain
# black on machines without usable OpenGL acceleration.
cp --remove-destination /etc/resolv.conf "$ROOTFS/etc/resolv.conf"
for path in dev dev/pts proc sys run; do
  mkdir -p "$ROOTFS/$path"
  mountpoint -q "$ROOTFS/$path" || mount --bind "/$path" "$ROOTFS/$path"
done
chroot "$ROOTFS" env DEBIAN_FRONTEND=noninteractive PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin apt-get install -y -qq lightdm-gtk-greeter python3-gi gir1.2-gtk-3.0
cleanup_mounts

# User-visible operating-system identity. The GNU/Linux package base remains intact.
cat > "$ROOTFS/usr/lib/os-release" <<'EOF'
NAME="ToubkalOS"
VERSION="1.0 (Atlas Edition)"
ID=toubkalos
ID_LIKE=debian
VERSION_ID="1.0"
VERSION_CODENAME=atlas
PRETTY_NAME="ToubkalOS 1.0 (Atlas Edition)"
ANSI_COLOR="1;31"
HOME_URL="https://github.com/angre/toubkal-os"
SUPPORT_URL="https://github.com/angre/toubkal-os"
BUG_REPORT_URL="https://github.com/angre/toubkal-os/issues"
LOGO=distributor-logo-toubkal
EOF
ln -sfn ../usr/lib/os-release "$ROOTFS/etc/os-release"
cat > "$ROOTFS/etc/lsb-release" <<'EOF'
DISTRIB_ID=ToubkalOS
DISTRIB_RELEASE=1.0
DISTRIB_CODENAME=atlas
DISTRIB_DESCRIPTION="ToubkalOS 1.0 (Atlas Edition)"
EOF
cat > "$ROOTFS/etc/issue" <<'EOF'
ToubkalOS 1.0 (Atlas Edition) \n \l

EOF
cat > "$ROOTFS/etc/issue.net" <<'EOF'
ToubkalOS 1.0 (Atlas Edition)
EOF
echo toubkalos > "$ROOTFS/etc/hostname"
cat > "$ROOTFS/etc/casper.conf" <<'EOF'
export USERNAME="toubkal"
export USERFULLNAME="ToubkalOS Live"
export HOST="toubkalos"
export BUILD_SYSTEM="ToubkalOS"
export FLAVOUR="ToubkalOS"
EOF

# Apply the Toubkal-Light theme automatically in the live desktop session.
mkdir -p "$ROOTFS/etc/xdg/autostart"
cat > "$ROOTFS/etc/xdg/autostart/toubkal-atlas.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ToubkalOS Light Theme
Comment=Apply the ToubkalOS Toubkal-Light desktop identity
Exec=/usr/bin/toubkal-apply-light-theme
NoDisplay=true
X-XFCE-Autostart-Enabled=true
EOF

# Give Calamares a ToubkalOS identity instead of its generic branding.
mkdir -p "$ROOTFS/usr/share/calamares/branding/toubkalos"
cp "$REPO/config/includes.chroot/usr/share/calamares/branding/toubkalos/logo.png" "$ROOTFS/usr/share/calamares/branding/toubkalos/logo.png"
cat > "$ROOTFS/usr/share/calamares/branding/toubkalos/branding.desc" <<'EOF'
---
componentName: toubkalos
welcomeStyleCalamares: false
welcomeExpandingLogo: true
windowExpanding: normal
windowSize: 800px,520px
windowPlacement: center
sidebar: widget
navigation: widget
strings:
    productName: ToubkalOS
    shortProductName: ToubkalOS
    version: "1.0"
    shortVersion: "1.0"
    versionedName: "ToubkalOS 1.0 (Atlas Edition)"
    shortVersionedName: "ToubkalOS 1.0"
    bootloaderEntryName: ToubkalOS
    productUrl: https://github.com/angre/toubkal-os
    supportUrl: https://github.com/angre/toubkal-os/issues
    knownIssuesUrl: https://github.com/angre/toubkal-os/issues
    releaseNotesUrl: https://github.com/angre/toubkal-os/releases
images:
    productIcon: logo.png
    productLogo: logo.png
    productWelcome: logo.png
style:
    SidebarBackground: "#FFFFFF"
    SidebarText: "#1F2328"
    SidebarTextCurrent: "#FFFFFF"
    SidebarBackgroundCurrent: "#C1272D"
slideshow: [ "logo.png" ]
slideshowAPI: 2
EOF
# Add branding without discarding any existing installer settings.
if [ -f "$ROOTFS/etc/calamares/settings.conf" ]; then
  sed -i '/^branding:/d' "$ROOTFS/etc/calamares/settings.conf"
  sed -i '1i branding: toubkalos' "$ROOTFS/etc/calamares/settings.conf"
fi

# Select the ToubkalOS boot animation and regenerate the matching initramfs.
mkdir -p "$ROOTFS/etc/plymouth"
cat >> "$ROOTFS/etc/initramfs-tools/modules" <<'EOF'
overlay
EOF
# Fix casper's quoted empty MP_QUIET which breaks modprobe when BUILD_SYSTEM
# is not Debian/Ubuntu (e.g. ToubkalOS). Use unquoted like casper-helpers.
CASPER_SCRIPT="$ROOTFS/usr/share/initramfs-tools/scripts/casper"
if [ -f "$CASPER_SCRIPT" ]; then
  sed -i 's|modprobe "${MP_QUIET}" -b overlay|modprobe ${MP_QUIET} -b overlay|' "$CASPER_SCRIPT"
fi
# Decompress overlay.ko so the initramfs modprobe can always load it.
OVERLAY_ZST=$(find "$ROOTFS/lib/modules/$KERNEL_VERSION" -name 'overlay.ko.zst' | head -n 1 || true)
if [ -n "$OVERLAY_ZST" ]; then
  zstd -d -f --rm "$OVERLAY_ZST"
  chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin depmod -a "$KERNEL_VERSION"
fi
cat > "$ROOTFS/etc/plymouth/plymouthd.conf" <<'EOF'
[Daemon]
Theme=toubkal-light
ShowDelay=0
EOF
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth /usr/share/plymouth/themes/toubkal-light/toubkal-light.plymouth 100
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --set default.plymouth /usr/share/plymouth/themes/toubkal-light/toubkal-light.plymouth
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --install /usr/share/plymouth/themes/text.plymouth text.plymouth /usr/share/plymouth/themes/text/text.plymouth 100
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --set text.plymouth /usr/share/plymouth/themes/text/text.plymouth
for path in dev dev/pts proc sys run; do
  mkdir -p "$ROOTFS/$path"
  mount --bind "/$path" "$ROOTFS/$path"
done
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-initramfs -u -k "$KERNEL_VERSION"
cleanup_mounts

# The kernel, initramfs and module tree must always have the same version.
install -m 0644 "$ROOTFS/boot/vmlinuz-$KERNEL_VERSION" "$ISO/casper/vmlinuz"
install -m 0644 "$ROOTFS/boot/initrd.img-$KERNEL_VERSION" "$ISO/casper/initrd.img"
grub-file --is-x86-linux "$ISO/casper/vmlinuz"
file "$ISO/casper/vmlinuz" | grep -F "$KERNEL_VERSION"
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin dpkg-query -W -f='${Package} ${Version}\n' > "$ISO/casper/filesystem.manifest"
du -sx --block-size=1 "$ROOTFS" | cut -f1 > "$ISO/casper/filesystem.size"

# Remove the former incomplete SYSLINUX/standalone-GRUB boot layout.
rm -f "$ISO/isolinux.bin" "$ISO/isolinux.cfg" "$ISO/ldlinux.c32" "$ISO/boot.cat"
rm -rf "$ISO/isolinux"
mkdir -p "$ISO/isolinux" "$ISO/boot/grub/i386-pc" "$ISO/boot/grub/x86_64-efi" "$ISO/EFI/BOOT" "$ISO/EFI/ubuntu"
# Complete ISOLINUX tree: required by Ubuntu "Startup Disk Creator"
# (usb-creator file-copy mode) which boots the stick via isolinux, not GRUB.
cp /usr/lib/ISOLINUX/isolinux.bin "$ISO/isolinux/isolinux.bin"
cp /usr/lib/syslinux/modules/bios/ldlinux.c32 "$ISO/isolinux/ldlinux.c32"
cat > "$ISO/isolinux/isolinux.cfg" <<'ISOEOF'
DEFAULT live
PROMPT 0
TIMEOUT 50

LABEL live
  MENU LABEL Try ToubkalOS without installing
  KERNEL /casper/vmlinuz
  APPEND boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS quiet splash ---

LABEL live-safe
  MENU LABEL ToubkalOS safe graphics mode
  KERNEL /casper/vmlinuz
  APPEND boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS nomodeset quiet splash ---
ISOEOF
# Identity markers read by usb-creator and other tools to recognize the live image.
mkdir -p "$ISO/.disk"
echo 'ToubkalOS 1.0 "Atlas" - Release amd64' > "$ISO/.disk/info"
touch "$ISO/.disk/base_installable"

cat > "$ISO/boot/grub/grub.cfg" <<'EOF'
insmod part_gpt
insmod part_msdos
insmod iso9660
insmod all_video
insmod gfxterm
insmod png
search --no-floppy --label TOUBKALOS --set root || search --no-floppy --file /casper/filesystem.squashfs --set root
set prefix=($root)/boot/grub
if loadfont ($root)/boot/grub/unicode.pf2; then
  set gfxmode=auto
  terminal_output gfxterm
fi
set timeout=5
set default=0

menuentry "ToubkalOS 1.0 (Atlas Edition)" {
    linux /casper/vmlinuz boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS quiet splash ---
    initrd /casper/initrd.img
}

menuentry "ToubkalOS 1.0 - Safe Graphics Mode" {
    linux /casper/vmlinuz boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS nomodeset quiet splash ---
    initrd /casper/initrd.img
}
EOF

# BIOS GRUB core and El Torito image.
cp -a /usr/lib/grub/i386-pc/. "$ISO/boot/grub/i386-pc/"
grub-mkimage \
  -O i386-pc \
  -d /usr/lib/grub/i386-pc \
  -p /boot/grub \
  -o "$BUILD/grub-core.img" \
  biosdisk iso9660 normal configfile linux search search_label part_msdos part_gpt fat ext2 gfxterm all_video png font
cat /usr/lib/grub/i386-pc/cdboot.img "$BUILD/grub-core.img" > "$ISO/boot/grub/i386-pc/eltorito.img"

# Guard: never emit an ISO whose BIOS boot image is missing or empty
# (the v1.0 Atlas asset shipped an empty i386-pc tree and failed to boot
# in BIOS mode from USB sticks).
if [ ! -s "$ISO/boot/grub/i386-pc/eltorito.img" ]; then
  echo "BIOS boot image missing or empty: $ISO/boot/grub/i386-pc/eltorito.img" >&2
  exit 1
fi
if ! compgen -G "$ISO/boot/grub/i386-pc/*.mod" >/dev/null; then
  echo "No GRUB i386-pc modules under $ISO/boot/grub/i386-pc/" >&2
  exit 1
fi

# Signed UEFI Shim + GRUB: standard Secure Boot chain where supported.
cp -a /usr/lib/grub/x86_64-efi/. "$ISO/boot/grub/x86_64-efi/"
cp /usr/lib/shim/shimx64.efi "$ISO/EFI/BOOT/BOOTX64.EFI"
cp /usr/lib/grub/x86_64-efi-signed/grubx64.efi.signed "$ISO/EFI/BOOT/grubx64.efi"
cp /usr/lib/shim/mmx64.efi "$ISO/EFI/BOOT/mmx64.efi"
cat > "$ISO/EFI/BOOT/grub.cfg" <<'EOF'
search --no-floppy --label TOUBKALOS --set root || search --no-floppy --file /casper/filesystem.squashfs --set root
set prefix=($root)/boot/grub
configfile /boot/grub/grub.cfg
EOF
cp "$ISO/EFI/BOOT/grub.cfg" "$ISO/EFI/ubuntu/grub.cfg"
cp /usr/share/grub/unicode.pf2 "$ISO/boot/grub/unicode.pf2"

# EFI System Partition image, also exposed as the UEFI El Torito image.
EFI_IMG="$ISO/boot/grub/efi.img"
rm -f "$EFI_IMG"
dd if=/dev/zero of="$EFI_IMG" bs=1M count=32 status=none
mkfs.vfat -n TOUBKALOS "$EFI_IMG" >/dev/null
mmd -i "$EFI_IMG" ::/EFI ::/EFI/BOOT ::/EFI/ubuntu
mcopy -i "$EFI_IMG" "$ISO/EFI/BOOT/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
mcopy -i "$EFI_IMG" "$ISO/EFI/BOOT/grubx64.efi" ::/EFI/BOOT/grubx64.efi
mcopy -i "$EFI_IMG" "$ISO/EFI/BOOT/mmx64.efi" ::/EFI/BOOT/mmx64.efi
mcopy -i "$EFI_IMG" "$ISO/EFI/BOOT/grub.cfg" ::/EFI/BOOT/grub.cfg
mcopy -i "$EFI_IMG" "$ISO/EFI/ubuntu/grub.cfg" ::/EFI/ubuntu/grub.cfg

# Compress the repaired live filesystem.
rm -f "$ISO/casper/filesystem.squashfs"
mksquashfs "$ROOTFS" "$ISO/casper/filesystem.squashfs" \
  -noappend -comp zstd -Xcompression-level 12 -b 1M -processors 4 -no-progress

# Provide the manifest used by casper-md5check for live-media verification.
(
  cd "$ISO"
  find . -type f ! -name md5sum.txt -print0 | sort -z | xargs -0 md5sum > md5sum.txt
)

# Produce a hybrid ISO suitable for CD, USB, legacy BIOS and UEFI firmware.
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
xorriso -as mkisofs \
  -iso-level 3 \
  -full-iso9660-filenames \
  -rational-rock \
  -joliet \
  -volid "$VOLUME" \
  -appid "ToubkalOS 1.0 Atlas Edition" \
  -publisher "ToubkalOS" \
  -preparer "ToubkalOS reproducible ISO build" \
  -partition_offset 16 \
  -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -c isolinux/boot.cat \
  -b isolinux/isolinux.bin \
  -no-emul-boot \
  -boot-load-size 4 \
  -boot-info-table \
  -eltorito-alt-boot \
  -e boot/grub/efi.img \
  -no-emul-boot \
  -isohybrid-gpt-basdat \
  -output "$OUT" \
  "$ISO"

sha256sum "$OUT" | tee "$OUT.sha256"
ls -lh "$OUT" "$OUT.sha256"
