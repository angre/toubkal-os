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
mkdir -p "$BUILD"
BUILD_LOG="$BUILD/build.log"
: > "$BUILD_LOG"
exec > >(tee -a "$BUILD_LOG") 2>&1
SUMMARY_FILE=${GITHUB_STEP_SUMMARY:-}
if [ -z "$SUMMARY_FILE" ]; then
  for candidate in /home/runner/work/_temp/_runner_file_commands/step_summary_*; do
    [ -f "$candidate" ] || continue
    SUMMARY_FILE=$candidate
    break
  done
fi
CURRENT_STAGE=initialisation
stage() {
  CURRENT_STAGE="$*"
  echo "==> $CURRENT_STAGE"
  [ -z "${SUMMARY_FILE:-}" ] || echo "Étape : $CURRENT_STAGE" >> "$SUMMARY_FILE"
}
build_error() {
  local line=$1 rc=$2 command=$3
  echo "ÉCHEC : $CURRENT_STAGE (ligne $line, code $rc) : $command" >&2
  echo "::error title=Échec — $CURRENT_STAGE::Ligne $line, code $rc, commande : $command"
  local detail
  detail=$(tail -n 80 "$BUILD_LOG" 2>/dev/null | tr -d '\r' | sed 's/%/%25/g')
  detail=${detail//$'\n'/%0A}
  echo "::error title=Journal — $CURRENT_STAGE::$detail"
  local failures
  failures=$(grep -E -B 4 -A 4 'dpkg: error|update-alternatives:.*error|error processing package' "$BUILD_LOG" 2>/dev/null | tail -n 60 | tr -d '\r' | sed 's/%/%25/g' || true)
  failures=${failures//$'\n'/%0A}
  [ -z "$failures" ] || echo "::error title=Erreurs de paquets::$failures"
  if [ -n "${SUMMARY_FILE:-}" ]; then
    {
      echo "## Échec du build ToubkalOS"
      echo "- Étape : \`$CURRENT_STAGE\`"
      echo "- Ligne : \`$line\`"
      echo "- Code : \`$rc\`"
      echo "- Commande : \`$command\`"
    } >> "$SUMMARY_FILE"
  fi
  exit "$rc"
}
trap 'rc=$?; cmd=$BASH_COMMAND; build_error "$LINENO" "$rc" "$cmd"' ERR

for tool in xorriso unsquashfs mksquashfs chroot grub-mkimage grub-file zstd mkfs.vfat mmd mcopy curl; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Missing required tool: $tool" >&2; exit 1; }
done
# Fail fast if the host lacks the BIOS boot modules: without /usr/lib/grub/i386-pc
# the ISO builds "successfully" but cannot boot in legacy BIOS mode from a USB key.
[ -d /usr/lib/grub/i386-pc ] || { echo "Missing /usr/lib/grub/i386-pc (install grub-pc-bin)." >&2; exit 1; }
[ -f /usr/lib/grub/i386-pc/cdboot.img ] || { echo "Missing cdboot.img (install grub-pc-bin)." >&2; exit 1; }
[ -f /usr/lib/ISOLINUX/isolinux.bin ] || { echo "Missing isolinux.bin (install isolinux)." >&2; exit 1; }
[ -f /usr/lib/syslinux/modules/bios/ldlinux.c32 ] || { echo "Missing ldlinux.c32 (install syslinux-common)." >&2; exit 1; }
for module in menu.c32 libcom32.c32 libutil.c32; do
  [ -f "/usr/lib/syslinux/modules/bios/$module" ] || { echo "Missing SYSLINUX module: $module" >&2; exit 1; }
done
if [ -d /home/runner/work/_temp ]; then
  stage "libération de l’espace disque du runner"
  rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache
  df -h /
fi
# Some GitHub contents API writes preserve the text but not the executable bit.
# Restore it before validation; the same files are chmodded again in the rootfs.
chmod 0755 \
  "$REPO/config/includes.chroot/usr/bin/toubkal-theme-chooser" \
  "$REPO/config/hooks/live/0100-set-plymouth-theme.chroot"
# Stop before any download or extraction if the Toubkal-Light/Toubkal-Dark themes, icons,
# wallpapers or any referenced file is missing.
if [ "${SKIP_THEME_VALIDATION:-0}" != 1 ]; then
  stage "validation des thèmes et de la configuration"
  "$REPO/scripts/validate-theme.sh" || { echo "Theme validation failed: ISO build aborted." >&2; exit 1; }
fi
mkdir -p "$BUILD"

# Use a local ISO path or download the base ISO once.
stage "téléchargement de l’ISO de base"
if [ -f "$BASE_ISO" ]; then
  cp -f "$BASE_ISO" "$BUILD/original.iso"
elif [ ! -s "$BUILD/original.iso" ]; then
  curl -fL --retry 3 --continue-at - -o "$BUILD/original.iso" "$BASE_ISO"
fi

# Extract only on the first run; subsequent builds reuse the working tree.
stage "extraction du système live"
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
# Toubkal-Dark (default) and Toubkal-Light themes shipped in config/includes.chroot.
chmod 0755 "$ROOTFS/usr/bin/toubkal-apply-light-theme" "$ROOTFS/usr/bin/toubkal-apply-dark-theme" "$ROOTFS/usr/bin/toubkal-theme-chooser" "$ROOTFS/usr/bin/toubkal-installer" "$ROOTFS/usr/bin/toubkal-auto-installer"
chmod 0755 "$ROOTFS/etc/skel/Desktop/install-toubkalos.desktop"
# Older builds shipped gtk-3.0/settings.ini in the themes, which freezes GTK 3 apps.
rm -f "$ROOTFS"/usr/share/themes/Toubkal-{Light,Dark}/gtk-3.0/settings.ini
for icons in Toubkal-Light Toubkal-Dark hicolor; do
  chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin gtk-update-icon-cache -q -f -t "/usr/share/icons/$icons" || true
done

# Install native applications, complete Arabic/French locales and Calamares.
stage "installation des langues et des paquets système"
cp --remove-destination /etc/resolv.conf "$ROOTFS/etc/resolv.conf"
for path in dev dev/pts proc sys run; do
  mkdir -p "$ROOTFS/$path"
  mountpoint -q "$ROOTFS/$path" || mount --bind "/$path" "$ROOTFS/$path"
done
CHROOT_ENV=(env DEBIAN_FRONTEND=noninteractive PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin)
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get update -qq
# The base image can contain a stale lightdm-greeter alternative. The greeter
# postinst only registers this alternative, so clear the old state first.
chroot "$ROOTFS" "${CHROOT_ENV[@]}" update-alternatives --remove-all lightdm-greeter || true
rm -f "$ROOTFS/usr/share/xgreeters/lightdm-greeter.desktop"
mkdir -p "$ROOTFS/usr/share/xgreeters"
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get install -y \
  -o Dpkg::Options::=--force-confold \
  ca-certificates curl gnupg software-properties-common \
  lightdm-gtk-greeter python3-gi gir1.2-gtk-3.0 \
  locales language-pack-ar language-pack-ar-base \
  language-pack-gnome-ar language-pack-gnome-ar-base \
  language-pack-fr language-pack-fr-base \
  language-pack-gnome-fr language-pack-gnome-fr-base \
  libreoffice-l10n-ar libreoffice-l10n-fr hunspell-ar \
  fonts-noto-core fonts-noto-ui-core fonts-kacst-one fonts-hosny-amiri \
  xfce4-xkb-plugin policykit-1 policykit-1-gnome \
  network-manager network-manager-gnome wpasupplicant iw wireless-tools \
  alsa-ucm-conf alsa-utils pulseaudio pulseaudio-utils pavucontrol \
  firmware-sof-signed

# Ubuntu's firefox package is only a Snap transition. Use the maintained
# Mozilla Team native .deb and prevent APT from putting the Snap stub back.
mkdir -p "$ROOTFS/etc/apt/preferences.d"
cat > "$ROOTFS/etc/apt/preferences.d/mozillateam-firefox" <<'EOF'
Package: firefox*
Pin: release o=LP-PPA-mozillateam
Pin-Priority: 1001

Package: firefox*
Pin: release o=Ubuntu
Pin-Priority: -1
EOF
stage "installation de Firefox natif et de ses traductions"
# software-properties needs an Ubuntu distro template. Present the underlying
# Ubuntu Noble identity only while adding the PPA, then restore ToubkalOS.
cp -L "$ROOTFS/etc/os-release" "$BUILD/toubkal-os-release"
cp -L "$ROOTFS/etc/lsb-release" "$BUILD/toubkal-lsb-release"
rm -f "$ROOTFS/etc/os-release" "$ROOTFS/etc/lsb-release"
cat > "$ROOTFS/etc/os-release" <<'EOF'
PRETTY_NAME="Ubuntu 24.04 LTS"
NAME="Ubuntu"
VERSION_ID="24.04"
VERSION="24.04 LTS (Noble Numbat)"
VERSION_CODENAME=noble
ID=ubuntu
ID_LIKE=debian
UBUNTU_CODENAME=noble
EOF
cat > "$ROOTFS/etc/lsb-release" <<'EOF'
DISTRIB_ID=Ubuntu
DISTRIB_RELEASE=24.04
DISTRIB_CODENAME=noble
DISTRIB_DESCRIPTION="Ubuntu 24.04 LTS"
EOF
chroot "$ROOTFS" "${CHROOT_ENV[@]}" add-apt-repository -y -n ppa:mozillateam/ppa
cp --remove-destination "$BUILD/toubkal-os-release" "$ROOTFS/etc/os-release"
cp --remove-destination "$BUILD/toubkal-lsb-release" "$ROOTFS/etc/lsb-release"
find "$ROOTFS/etc/apt/sources.list.d" -maxdepth 1 -type f -iname '*mozillateam*' \
  -exec sed -i -E 's/\batlas\b/noble/g' {} +
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get update -qq
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get install -y -qq firefox firefox-locale-ar firefox-locale-fr
mkdir -p "$ROOTFS/usr/local/bin"
ln -sfn /usr/bin/firefox "$ROOTFS/usr/local/bin/firefox"
chroot "$ROOTFS" "${CHROOT_ENV[@]}" update-alternatives --set x-www-browser /usr/bin/firefox || true
chroot "$ROOTFS" "${CHROOT_ENV[@]}" update-alternatives --set gnome-www-browser /usr/bin/firefox || true

# Use Ubuntu's complete, maintained Calamares module sequence rather than the
# old generic "install" step. Branding is applied below without changing jobs.
stage "installation et contrôle de Calamares"
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get install -y -qq \
  -o Dpkg::Options::=--force-confnew \
  calamares calamares-settings-ubuntu-common calamares-settings-lubuntu \
  rsync squashfs-tools grub-pc-bin grub-efi-amd64-bin efibootmgr os-prober

chroot "$ROOTFS" "${CHROOT_ENV[@]}" locale-gen
chroot "$ROOTFS" "${CHROOT_ENV[@]}" fc-cache -f
cleanup_mounts

# User-visible operating-system identity. The GNU/Linux package base remains intact.
cat > "$ROOTFS/usr/lib/os-release" <<'EOF'
NAME="ToubkalOS"
VERSION="1.1 (Atlas Edition)"
ID=toubkalos
ID_LIKE=debian
VERSION_ID="1.1"
VERSION_CODENAME=atlas
PRETTY_NAME="ToubkalOS 1.1 (Atlas Edition)"
ANSI_COLOR="1;31"
HOME_URL="https://github.com/angre/toubkal-os"
SUPPORT_URL="https://github.com/angre/toubkal-os"
BUG_REPORT_URL="https://github.com/angre/toubkal-os/issues"
LOGO=distributor-logo-toubkal
EOF
ln -sfn ../usr/lib/os-release "$ROOTFS/etc/os-release"
cat > "$ROOTFS/etc/lsb-release" <<'EOF'
DISTRIB_ID=ToubkalOS
DISTRIB_RELEASE=1.1
DISTRIB_CODENAME=atlas
DISTRIB_DESCRIPTION="ToubkalOS 1.1 (Atlas Edition)"
EOF
cat > "$ROOTFS/etc/issue" <<'EOF'
ToubkalOS 1.1 (Atlas Edition) \n \l

EOF
cat > "$ROOTFS/etc/issue.net" <<'EOF'
ToubkalOS 1.1 (Atlas Edition)
EOF
echo toubkalos > "$ROOTFS/etc/hostname"
cat > "$ROOTFS/etc/casper.conf" <<'EOF'
export USERNAME="toubkal"
export USERFULLNAME="ToubkalOS Live"
export HOST="toubkalos"
export BUILD_SYSTEM="ToubkalOS"
export FLAVOUR="ToubkalOS"
EOF

# Apply Toubkal-Dark automatically in every live desktop session, including
# sessions whose previous user configuration still contains Toubkal-Light.
mkdir -p "$ROOTFS/etc/xdg/autostart"
cat > "$ROOTFS/etc/xdg/autostart/toubkal-atlas.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ToubkalOS Dark Theme
Comment=Apply the ToubkalOS Toubkal-Dark desktop identity
Exec=/usr/bin/toubkal-apply-dark-theme
NoDisplay=true
X-XFCE-Autostart-Enabled=true
EOF

# Hard acceptance checks: do not ship an ISO with a broken browser, missing
# Arabic support, a light default desktop or an incomplete installer sequence.
stage "contrôles bloquants Firefox, arabe, thème sombre et installateur"
# Firefox locates its application directory through /proc/self/exe.
mountpoint -q "$ROOTFS/proc" || mount --bind /proc "$ROOTFS/proc"
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin sh -c 'ls -l /usr/bin/firefox; readlink -f /usr/bin/firefox; ls -ld /usr/lib/firefox /usr/lib/firefox/firefox 2>/dev/null || true'
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /usr/bin/firefox --version
# Do not let SquashFS descend into the host's virtual /proc filesystem.
cleanup_mounts
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin dpkg-query -W \
  firefox firefox-locale-ar firefox-locale-fr calamares \
  language-pack-ar-base language-pack-gnome-ar-base >/dev/null
[ -x "$ROOTFS/usr/bin/calamares" ] || { echo "Calamares executable missing" >&2; exit 1; }
[ -f "$ROOTFS/usr/share/applications/firefox.desktop" ] || { echo "Firefox launcher missing" >&2; exit 1; }
[ -f "$ROOTFS/etc/skel/Desktop/install-toubkalos.desktop" ] || { echo "Installer desktop launcher missing" >&2; exit 1; }
[ -d "$ROOTFS/usr/share/locale/ar" ] || { echo "Arabic translations missing" >&2; exit 1; }
chroot "$ROOTFS" locale -a | grep -Ei '^ar_MA\.(utf8|UTF-8)$' >/dev/null || { echo "ar_MA.UTF-8 locale missing" >&2; exit 1; }
grep -q 'Toubkal-Dark' "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml" || { echo "Dark theme is not the default" >&2; exit 1; }
grep -q 'toubkal-apply-dark-theme' "$ROOTFS/etc/xdg/autostart/toubkal-atlas.desktop" || { echo "Dark autostart missing" >&2; exit 1; }
grep -q '^WebBrowser=firefox$' "$ROOTFS/etc/xdg/xfce4/helpers.rc" || { echo "Firefox is not the default web helper" >&2; exit 1; }
grep -q '^ *- unpackfs$' "$ROOTFS/etc/calamares/settings.conf" || { echo "Calamares unpackfs job missing" >&2; exit 1; }
grep -q '^ *- bootloader$' "$ROOTFS/etc/calamares/settings.conf" || { echo "Calamares bootloader job missing" >&2; exit 1; }
# Insyde : exécuter le fallback EFI juste après l'installation du bootloader.
if ! grep -q 'shellprocess@efi_fallback' "$ROOTFS/etc/calamares/settings.conf"; then
  sed -i '/^ *- bootloader$/a\    - shellprocess@efi_fallback' "$ROOTFS/etc/calamares/settings.conf"
fi
grep -q 'shellprocess@efi_fallback' "$ROOTFS/etc/calamares/settings.conf" || { echo "EFI fallback job not registered" >&2; exit 1; }
[ -f "$ROOTFS/etc/calamares/modules/shellprocess_efi_fallback.conf" ] || { echo "EFI fallback module missing" >&2; exit 1; }
[ -f "$ROOTFS/etc/calamares/modules/unpackfs.conf" ] || { echo "Calamares unpackfs.conf missing" >&2; exit 1; }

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
    version: "1.1"
    shortVersion: "1.1"
    versionedName: "ToubkalOS 1.1 (Atlas Edition)"
    shortVersionedName: "ToubkalOS 1.1"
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
    SidebarBackground: "#0E1218"
    SidebarText: "#E6EDF3"
    SidebarTextCurrent: "#0E1218"
    SidebarBackgroundCurrent: "#1FA35C"
slideshow: [ "logo.png" ]
slideshowAPI: 2
EOF
# Add branding without discarding any existing installer settings.
if [ -f "$ROOTFS/etc/calamares/settings.conf" ]; then
  sed -i '/^branding:/d' "$ROOTFS/etc/calamares/settings.conf"
  sed -i '1i branding: toubkalos' "$ROOTFS/etc/calamares/settings.conf"
fi

# Select the ToubkalOS boot animation and regenerate the matching initramfs.
stage "génération de l’initramfs et des fichiers de démarrage"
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
Theme=toubkal-dark
ShowDelay=0
EOF
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth /usr/share/plymouth/themes/toubkal-dark/toubkal-dark.plymouth 100
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --set default.plymouth /usr/share/plymouth/themes/toubkal-dark/toubkal-dark.plymouth
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --install /usr/share/plymouth/themes/text.plymouth text.plymouth /usr/share/plymouth/themes/text/text.plymouth 100
chroot "$ROOTFS" env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin update-alternatives --set text.plymouth /usr/share/plymouth/themes/text/text.plymouth
for path in dev dev/pts proc sys run; do
  mkdir -p "$ROOTFS/$path"
  mountpoint -q "$ROOTFS/$path" || mount --bind "/$path" "$ROOTFS/$path"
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
cp /usr/lib/syslinux/modules/bios/menu.c32 "$ISO/isolinux/menu.c32"
cp /usr/lib/syslinux/modules/bios/libcom32.c32 "$ISO/isolinux/libcom32.c32"
cp /usr/lib/syslinux/modules/bios/libutil.c32 "$ISO/isolinux/libutil.c32"
cat > "$ISO/isolinux/isolinux.cfg" <<'ISOEOF'
UI menu.c32
DEFAULT live
PROMPT 0
TIMEOUT 100
MENU TITLE ToubkalOS 1.1 Atlas - Boot Menu

LABEL live
  MENU LABEL Try ToubkalOS (Francais par defaut)
  KERNEL /casper/vmlinuz
  APPEND boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=fr_FR.UTF-8 console-setup/layoutcode=fr quiet splash ---

LABEL install
  MENU LABEL Install ToubkalOS on disk
  KERNEL /casper/vmlinuz
  APPEND boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=fr_FR.UTF-8 console-setup/layoutcode=fr toubkal-install quiet splash ---

LABEL arabic
  MENU LABEL ToubkalOS - Arabic (ar_MA)
  KERNEL /casper/vmlinuz
  APPEND boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=ar_MA.UTF-8 console-setup/layoutcode=ara quiet splash ---

LABEL english
  MENU LABEL ToubkalOS - English (en_US)
  KERNEL /casper/vmlinuz
  APPEND boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=en_US.UTF-8 console-setup/layoutcode=us quiet splash ---

LABEL live-safe
  MENU LABEL ToubkalOS safe graphics mode
  KERNEL /casper/vmlinuz
  APPEND boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=fr_FR.UTF-8 nomodeset quiet splash ---
ISOEOF
# Identity markers read by usb-creator and other tools to recognize the live image.
mkdir -p "$ISO/.disk"
echo 'ToubkalOS 1.1 "Atlas" - Release amd64' > "$ISO/.disk/info"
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
set timeout=10
set default=0

menuentry "Essayer ToubkalOS / Try ToubkalOS (Français)" {
    linux /casper/vmlinuz boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=fr_FR.UTF-8 console-setup/layoutcode=fr quiet splash ---
    initrd /casper/initrd.img
}

menuentry "Installer ToubkalOS / Install ToubkalOS" {
    linux /casper/vmlinuz boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=fr_FR.UTF-8 console-setup/layoutcode=fr toubkal-install quiet splash ---
    initrd /casper/initrd.img
}

menuentry "ToubkalOS - Arabe / Arabic / العربية" {
    linux /casper/vmlinuz boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=ar_MA.UTF-8 console-setup/layoutcode=ara quiet splash ---
    initrd /casper/initrd.img
}

menuentry "ToubkalOS - English" {
    linux /casper/vmlinuz boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=en_US.UTF-8 console-setup/layoutcode=us quiet splash ---
    initrd /casper/initrd.img
}

menuentry "ToubkalOS 1.1 - Safe Graphics Mode" {
    linux /casper/vmlinuz boot=casper hostname=toubkalos username=toubkal user-fullname=ToubkalOS locale=fr_FR.UTF-8 nomodeset quiet splash ---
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

# Compress the repaired live filesystem. Never include mounted host filesystems.
stage "audio et installation autonome sur disque interne"
chroot "$ROOTFS" "${CHROOT_ENV[@]}" dpkg-query -W \
  alsa-ucm-conf alsa-utils pulseaudio firmware-sof-signed policykit-1-gnome >/dev/null
[ -d "$ROOTFS/usr/share/alsa/ucm2" ] || { echo "ALSA UCM2 profiles missing" >&2; exit 1; }
[ -d "$ROOTFS/lib/firmware/intel/sof" ] || { echo "Intel SOF audio firmware missing" >&2; exit 1; }
# L'agent polkit graphique doit démarrer avec la session pour que pkexec
# (bouton Installer ToubkalOS) demande bien les droits administrateur.
mkdir -p "$ROOTFS/etc/xdg/autostart"
cat > "$ROOTFS/etc/xdg/autostart/polkit-gnome-authentication-agent-1.desktop" <<'POLKIT'
[Desktop Entry]
Type=Application
Name=PolicyKit Authentication Agent
Exec=/usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1
NoDisplay=true
X-XFCE-Autostart-Enabled=true
POLKIT

stage "LibreOffice et validation de toutes les applications"
for path in dev dev/pts proc sys run; do
  mkdir -p "$ROOTFS/$path"
  mountpoint -q "$ROOTFS/$path" || mount --bind "/$path" "$ROOTFS/$path"
done
# Suite bureautique complète et intégrée au thème (Writer, Calc, Impress).
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get install -y -qq \
  libreoffice-writer libreoffice-calc libreoffice-impress libreoffice-gtk3 vim
chroot "$ROOTFS" "${CHROOT_ENV[@]}" libreoffice --version

# Smoke test réel : LibreOffice convertit un document sans interface graphique.
mkdir -p "$ROOTFS/tmp/lo-test"
printf 'ToubkalOS Atlas - test bureautique\n' > "$ROOTFS/tmp/lo-test/test.txt"
chroot "$ROOTFS" "${CHROOT_ENV[@]}" HOME=/tmp libreoffice --headless \
  --convert-to pdf --outdir /tmp/lo-test /tmp/lo-test/test.txt
[ -s "$ROOTFS/tmp/lo-test/test.pdf" ] || { echo "LibreOffice headless conversion FAILED" >&2; exit 1; }
rm -rf "$ROOTFS/tmp/lo-test"

# Smoke test réel : Firefox rend une page et produit une capture (headless).
chroot "$ROOTFS" "${CHROOT_ENV[@]}" HOME=/tmp MOZ_HEADLESS=1 \
  firefox --headless --no-remote --screenshot /tmp/ff-smoke.png about:blank
[ -s "$ROOTFS/tmp/ff-smoke.png" ] || { echo "Firefox headless render FAILED" >&2; exit 1; }
rm -f "$ROOTFS/tmp/ff-smoke.png"

# Audit : aucun lanceur visible ne doit pointer vers un programme absent.
chroot "$ROOTFS" "${CHROOT_ENV[@]}" bash -c '
missing=0
for d in /usr/share/applications/*.desktop; do
  grep -q "^NoDisplay=true" "$d" && continue
  tryexec=$(sed -n "s/^TryExec=//p" "$d" | head -1)
  execline=$(sed -n "s/^Exec=//p" "$d" | head -1)
  bin=${tryexec:-$execline}
  [ -z "$bin" ] && continue
  set -- $bin
  b=$1
  [ "$b" = "env" ] && continue
  case "$b" in
    /*) [ -x "$b" ] || { echo "LANCEUR CASSÉ: $d -> $b"; missing=1; } ;;
    *) command -v "$b" >/dev/null 2>&1 || { echo "LANCEUR CASSÉ: $d -> $b"; missing=1; } ;;
  esac
done
exit $missing'
cleanup_mounts

stage "polissage final : branding ToubkalOS, thèmes, WiFi, installateur"
# Le menu GRUB du système INSTALLÉ ne doit jamais afficher Ubuntu.
if [ -f "$ROOTFS/etc/default/grub" ]; then
  sed -i 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="ToubkalOS"/' "$ROOTFS/etc/default/grub"
else
  printf 'GRUB_DISTRIBUTOR="ToubkalOS"\n' > "$ROOTFS/etc/default/grub"
fi
grep -q 'GRUB_DISTRIBUTOR="ToubkalOS"' "$ROOTFS/etc/default/grub" || { echo "GRUB_DISTRIBUTOR branding failed" >&2; exit 1; }

# Thème sombre garanti AVANT même l'autostart : valeurs par défaut système Xfce.
mkdir -p "$ROOTFS/etc/xdg/xfce4/xfconf/xfce-perchannel-xml"
for f in xfce4-desktop.xml xsettings.xml xfwm4.xml; do
  [ -f "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/$f" ] && \
    cp "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/$f" \
       "$ROOTFS/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/$f"
done
grep -q 'toubkal-dark-4k.png' "$ROOTFS/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" || { echo "System dark wallpaper default missing" >&2; exit 1; }

# Ne garder que les thèmes Toubkal (+ Adwaita/HighContrast, dépendances GTK).
find "$ROOTFS/usr/share/themes" -mindepth 1 -maxdepth 1 -type d \
  ! -name 'Toubkal-*' ! -name 'Adwaita*' ! -name 'HighContrast*' \
  ! -name 'Default' ! -name 'Emacs' ! -name 'Raleigh' -exec rm -rf {} +

# WiFi : NetworkManager + supplicant + firmwares doivent être présents.
for path in dev dev/pts proc sys run; do
  mkdir -p "$ROOTFS/$path"
  mountpoint -q "$ROOTFS/$path" || mount --bind "/$path" "$ROOTFS/$path"
done
chroot "$ROOTFS" "${CHROOT_ENV[@]}" dpkg-query -W \
  network-manager network-manager-gnome wpasupplicant iw linux-firmware >/dev/null
[ -x "$ROOTFS/usr/sbin/NetworkManager" ] || { echo "NetworkManager missing" >&2; exit 1; }
[ -x "$ROOTFS/sbin/wpa_supplicant" ] || [ -x "$ROOTFS/usr/sbin/wpa_supplicant" ] || { echo "wpa_supplicant missing" >&2; exit 1; }

# Installateur : tous les outils du bootloader doivent être dans l'image.
[ -x "$ROOTFS/usr/sbin/grub-install" ] || [ -x "$ROOTFS/usr/bin/grub-install" ] || { echo "grub-install missing" >&2; exit 1; }
chroot "$ROOTFS" "${CHROOT_ENV[@]}" dpkg-query -W grub-pc-bin grub-efi-amd64-bin efibootmgr os-prober rsync >/dev/null
[ -x "$ROOTFS/usr/bin/thunar" ] || { echo "Thunar missing" >&2; exit 1; }
[ -x "$ROOTFS/usr/bin/xfce4-terminal" ] || { echo "xfce4-terminal missing" >&2; exit 1; }
cleanup_mounts

stage "allègement de l’image (limite GitHub de 2 Go par asset)"
# snapd est inutile dans ToubkalOS : Firefox est un .deb natif. Le purger
# libère plusieurs centaines de Mo et supprime le stub snap cassé.
for path in dev dev/pts proc sys run; do
  mkdir -p "$ROOTFS/$path"
  mountpoint -q "$ROOTFS/$path" || mount --bind "/$path" "$ROOTFS/$path"
done
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get purge -y -qq snapd || true
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get autoremove -y -qq || true
chroot "$ROOTFS" "${CHROOT_ENV[@]}" apt-get clean
rm -rf "$ROOTFS/var/lib/apt/lists/"* "$ROOTFS/var/cache/apt/archives/"*.deb
rm -rf "$ROOTFS/snap" "$ROOTFS/var/snap" "$ROOTFS/var/lib/snapd"
rm -f "$ROOTFS/var/cache/debconf/"*-old
cleanup_mounts

stage "compression du système de fichiers SquashFS"
cleanup_mounts
for path in dev/pts dev proc sys run; do
  if mountpoint -q "$ROOTFS/$path"; then
    echo "Mount still present before SquashFS: $ROOTFS/$path" >&2
    exit 1
  fi
done
rm -f "$ISO/casper/filesystem.squashfs"
mksquashfs "$ROOTFS" "$ISO/casper/filesystem.squashfs" \
  -noappend -one-file-system -comp xz -b 1M -processors 4 -no-progress

# Provide the manifest used by casper-md5check for live-media verification.
(
  cd "$ISO"
  find . -type f ! -name md5sum.txt -print0 | sort -z | xargs -0 md5sum > md5sum.txt
)

# Produce a hybrid ISO suitable for CD, USB, legacy BIOS and UEFI firmware.
stage "génération de l’ISO hybride BIOS/UEFI"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
xorriso -as mkisofs \
  -iso-level 3 \
  -full-iso9660-filenames \
  -rational-rock \
  -joliet \
  -volid "$VOLUME" \
  -appid "ToubkalOS 1.1 Atlas Edition" \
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

# Build final v1.1 : inclut les animations Plymouth corrigées (SetPosition).
