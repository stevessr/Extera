#!/usr/bin/env bash
# Installs the apt packages required to build the Flutter Linux desktop bundle.
# Set INSTALL_APPIMAGE_DEPS=true to also pull in the FUSE runtime appimagetool
# needs.
#
# Downloads land in APT_CACHE_DIR so CI can cache them: apt reuses a .deb that
# is already in its archive directory rather than fetching it again.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  sudo=""
else
  sudo="sudo"
fi

packages=(
  git wget curl clang cmake ninja-build pkg-config
  libgtk-3-dev libblkid-dev liblzma-dev libjsoncpp-dev
  cmake-data libsecret-1-dev libsecret-1-0
  libssl-dev libwebkit2gtk-4.1-dev
  libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev
  libkeybinder-3.0-dev
  libpulse-dev libasound2-dev
  libx11-dev libxcb1-dev libxcb-randr0-dev
  libxrandr-dev libxcomposite-dev libxdamage-dev
  libxrender-dev libxtst-dev libxi-dev
  libegl1-mesa-dev libgl1-mesa-dev
)

if [ "${INSTALL_APPIMAGE_DEPS:-false}" = "true" ]; then
  packages+=(libfuse2 file desktop-file-utils)
fi

archives="${APT_CACHE_DIR:-$HOME/.apt-cache}"
mkdir -p "$archives/partial"

export DEBIAN_FRONTEND=noninteractive
cache_opts=(-o "Dir::Cache::archives=$archives")

$sudo apt-get update
$sudo apt-get "${cache_opts[@]}" install -y --no-install-recommends "${packages[@]}"

# Packages whose names changed across Ubuntu releases. They are only used for
# packaging, not for linking the desktop bundle, so a missing one must not fail
# the job (Ubuntu 26.04 dropped both names used before).
install_optional() {
  for pkg in "$@"; do
    if $sudo apt-get "${cache_opts[@]}" install -y --no-install-recommends "$pkg" >/dev/null 2>&1; then
      echo "installed optional package: $pkg"
      return 0
    fi
  done
  echo "warning: no install candidate for: $*" >&2
}

install_optional librhash0 librhash0t64 librhash-dev
install_optional libgstreamer-plugins-good1.0-dev libgstreamer-plugins-extra1.0-dev

echo "apt archives cached: $(du -sh "$archives" 2>/dev/null | cut -f1)"
