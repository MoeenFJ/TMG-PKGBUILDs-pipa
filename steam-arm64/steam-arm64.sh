#!/bin/bash
# Steam launcher wrapper for Arch Linux ARM (aarch64)
# Supports native 4K page-size kernels and 16K kernels via muvm

set -eo pipefail

STEAMROOT="${XDG_DATA_HOME:-$HOME/.local/share}/Steam"
STEAMLINK="$HOME/.steam"

# 1. Initialize user Steam root if missing
if [ ! -f "${STEAMROOT}/steamrtarm64/steam" ]; then
    echo "==> Setting up Steam ARM64 environment in ${STEAMROOT}..."
    mkdir -p "${STEAMROOT}"
    if [ -d "/usr/lib/steam-arm64/steamrtarm64" ]; then
        cp -a /usr/lib/steam-arm64/steamrtarm64 "${STEAMROOT}/"
    fi
fi

# 2. Ensure publicbeta flag is enabled
mkdir -p "${STEAMROOT}/package"
if [ ! -f "${STEAMROOT}/package/beta" ] || [ "$(cat "${STEAMROOT}/package/beta" 2>/dev/null)" != "publicbeta" ]; then
    echo "publicbeta" > "${STEAMROOT}/package/beta"
fi

# 3. Create required runtime links
chmod -R u+rwx "${STEAMROOT}/steamrtarm64" 2>/dev/null || true
ln -sfn steamrtarm64 "${STEAMROOT}/steamrt64"
touch "${STEAMROOT}/.steam-enable-steamrt64-client"

mkdir -p "${STEAMLINK}"
ln -sfn "${STEAMROOT}" "${STEAMLINK}/steam"
ln -sfn "${STEAMROOT}" "${STEAMLINK}/root"
mkdir -p "${STEAMROOT}/linuxarm64"
ln -sfn "${STEAMROOT}/linuxarm64" "${STEAMLINK}/sdkarm64"

# 4. Handle libvpx.so.6 cleanly in user space (no sudo required)
if [ ! -e "/usr/lib/libvpx.so.6" ] && [ ! -e "${STEAMROOT}/steamrtarm64/libvpx.so.6" ]; then
    for vpx in /usr/lib/libvpx.so.12 /usr/lib/libvpx.so.11 /usr/lib/libvpx.so.10 /usr/lib/libvpx.so.9 /usr/lib/libvpx.so; do
        if [ -e "$vpx" ]; then
            ln -sf "$vpx" "${STEAMROOT}/steamrtarm64/libvpx.so.6"
            break
        fi
    done
fi

# 5. Helper option: --install-proton or --setup-ge-proton
if [ "$1" = "--install-proton" ] || [ "$1" = "--setup-ge-proton" ]; then
    shift
    PROTON_VER="GE-Proton11-11"
    COMPAT_DIR="${STEAMROOT}/compatibilitytools.d"
    mkdir -p "${COMPAT_DIR}"
    echo "==> Downloading and installing ${PROTON_VER}-aarch64..."
    curl -fL --progress-bar -o "/tmp/${PROTON_VER}-aarch64.tar.gz" "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/${PROTON_VER}/${PROTON_VER}-aarch64.tar.gz"
    tar -xzf "/tmp/${PROTON_VER}-aarch64.tar.gz" -C "${COMPAT_DIR}/"
    rm -f "/tmp/${PROTON_VER}-aarch64.tar.gz"
    if [ -f "${COMPAT_DIR}/${PROTON_VER}-aarch64/toolmanifest.vdf" ]; then
        sed -i 's#"4185400"#""#g' "${COMPAT_DIR}/${PROTON_VER}-aarch64/toolmanifest.vdf"
    fi
    echo "==> ${PROTON_VER}-aarch64 installed successfully to ${COMPAT_DIR}/${PROTON_VER}-aarch64!"
    if [ $# -eq 0 ]; then
        exit 0
    fi
fi

# 6. Execution environment
export LD_LIBRARY_PATH="${STEAMROOT}/steamrtarm64:${STEAMROOT}/steamrtarm64/libs:${LD_LIBRARY_PATH}"

PAGE_SIZE=$(getconf PAGESIZE 2>/dev/null || echo 4096)
STEAM_BIN="${STEAMROOT}/steamrtarm64/steam"

# Fallback if binary is only in /usr/lib/steam-arm64
if [ ! -x "${STEAM_BIN}" ] && [ -x "/usr/lib/steam-arm64/steamrtarm64/steam" ]; then
    STEAM_BIN="/usr/lib/steam-arm64/steamrtarm64/steam"
fi

# Ensure execution permissions on key binaries
for bin in steam steamwebhelper steamwebhelper.sh gldriverquery vulkandriverquery steamsysinfo; do
    if [ -f "${STEAMROOT}/steamrtarm64/${bin}" ]; then
        chmod +x "${STEAMROOT}/steamrtarm64/${bin}"
    fi
done

if [ "$PAGE_SIZE" -gt 4096 ] && command -v muvm >/dev/null 2>&1; then
    echo "==> Detected 16K kernel page size. Executing via muvm..."
    exec muvm --env=LD_LIBRARY_PATH="${LD_LIBRARY_PATH}" "${STEAM_BIN}" -noverifyfiles "$@"
else
    exec "${STEAM_BIN}" -noverifyfiles "$@"
fi
