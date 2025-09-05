#!/bin/bash

# Usage:
# make-kernel-image.sh --dtb your.dtb [--out kernel_dir] [--systemd system_boot_path] [--ramdisk ramdisk_path] [--images output_dir] [--cmdline cmdline]"

set -euo pipefail

# Default values
DTB_FILE="${1:-}"
KERNEL_BUILD_ARTIFACTS="../kobj"
SYSTEM_BOOT_PATH="../artifacts/systemd/usr/lib/systemd/boot/efi"
RAMDISK="../artifacts/ramdisk.gz"
IMAGES_OUT="../images"
CMDLINE="qcom_scm.download_mode=1 reboot=panic_warm"

# Parse long options
eval set -- "$(getopt -n "$0" -o "" \
    --long dtb:,out:,systemd:,ramdisk:,images:,cmdline: -- "$@")"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dtb) DTB_FILE="$2"; shift 2 ;;
        --out) KERNEL_BUILD_ARTIFACTS="$2"; shift 2 ;;
        --systemd) SYSTEM_BOOT_PATH="$2"; shift 2 ;;
        --ramdisk) RAMDISK="$2"; shift 2 ;;
        --images) IMAGES_OUT="$2"; shift 2 ;;
        --cmdline) CMDLINE="$2"; shift 2 ;;
        --) shift; break ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

# Check input dtb
if [[ -z "$DTB_FILE" ]]; then
    echo "Error: No DTB file provided."
    echo "Usage: $0 --dtb your.dtb [--out kernel_dir] [--systemd system_boot_path] [--ramdisk ramdisk_path] [--images output_dir] [--cmdline cmdline]"
    exit 1
fi

mkdir -p "$IMAGES_OUT"
KERNEL_IMAGE="$KERNEL_BUILD_ARTIFACTS/arch/arm64/boot/Image"

# Build the kernel using Docker
echo "Building kernel..."
kmake O="$KERNEL_BUILD_ARTIFACTS" defconfig
kmake O="$KERNEL_BUILD_ARTIFACTS" -j$(nproc)
kmake O="$KERNEL_BUILD_ARTIFACTS" -j$(nproc) dir-pkg INSTALL_MOD_STRIP=1

# Locate DTB in kernel build artifacts
DTB_PATH=$(find "$KERNEL_BUILD_ARTIFACTS" -name "$DTB_FILE" -print -quit)
if [ -z "DTB_PATH" ];  then
    echo "Error: DTB file '$DTB_FILE' not found."
    exit 1
fi

# Package DLKMs into ramdisk
(
    cd "$KERNEL_BUILD_ARTIFACTS/tar-install"
    find lib/modules | cpio -o -H newc -R +0:+0 | gzip -9 >> "$RAMDISK"
)

# Package kernel image into EFI binary
echo "Creating efi.bin..."
KERNEL_IMAGE="$KERNEL_BUILD_ARTIFACTS"/arch/arm64/boot/Image
kmake-image-run generate_boot_bins.sh efi \
    --ramdisk "$RAMDISK" \
    --systemd-boot "$SYSTEM_BOOT_PATH/systemd-bootaa64.efi" \
    --stub "$SYSTEM_BOOT_PATH/linuxaa64.efi.stub" \
    --linux "$KERNEL_IMAGE" \
    --cmdline "${CMDLINE:-}" \
    --output "$IMAGES_OUT"

# Generate dtb.bin
echo "Creating dtb.bin..."
kmake-image-run generate_boot_bins.sh dtb \
    --input "$DTB_PATH" \
    --output "$IMAGES_OUT"

# Package kernel image into boot binary
echo "Creating boot.img..."
kmake-image-run mkbootimg \
    --header_version 2 \
    --kernel "$KERNEL_IMAGE" \
    --dtb "$DTB_PATH" \
    --cmdline "${CMDLINE:-}" \
    --ramdisk "$RAMDISK" \
    --base 0x80000000 \
    --pagesize 2048 \
    --output "$IMAGES_OUT/boot.img"
