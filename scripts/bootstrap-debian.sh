#!/usr/bin/env bash
# Bootstrap a local Debian build for R960 ReSukiSU.
# This is a simplified local equivalent of the GitHub Actions workflow.
# Run from the repo root on Debian/Ubuntu after installing deps with scripts/install-deps-debian.sh

set -euo pipefail

: ${RESUKISU_SETUP_URL:=https://raw.githubusercontent.com/ReSukiSU/ReSukiSU/main/kernel/setup.sh}
: ${SOURCE_RELEASE_TAG:=source-tarballs}
: ${FIRMWARE_RELEASE_TAG:=firmware-r960-czb6}
: ${REPO:=${GITHUB_REPOSITORY:-rootedtesla/R960-ReSukiSU}}
: ${WORK_DIR:=work}
: ${DIST_DIR:=dist}

echo "Bootstrap local build"
echo "RESUKISU_SETUP_URL=$RESUKISU_SETUP_URL"
echo "SOURCE_RELEASE_TAG=$SOURCE_RELEASE_TAG"
echo "FIRMWARE_RELEASE_TAG=$FIRMWARE_RELEASE_TAG"
echo "REPO=$REPO"

mkdir -p source firmware "$WORK_DIR" "$DIST_DIR"

# Download kernel source tarballs
if ! gh release download "$SOURCE_RELEASE_TAG" --repo "$REPO" --dir source --pattern "*.tar.gz"; then
  echo "Failed to download kernel source tarballs from release '$SOURCE_RELEASE_TAG' in $REPO"
  exit 1
fi

echo "Source files:"
ls -lh source || true

# Basic filename checks (adjust if your files differ)
if [ ! -f source/Kernel.tar.gz ]; then
  echo "Warning: source/Kernel.tar.gz not found. Ensure your release contains a Kernel.tar.gz or edit the script to match your filenames."
fi

# Download firmware images
if ! gh release download "$FIRMWARE_RELEASE_TAG" --repo "$REPO" --dir firmware --pattern "boot.img*" --pattern "init_boot.img*" --pattern "vbmeta.img*"; then
  echo "Failed to download firmware images from release '$FIRMWARE_RELEASE_TAG' in $REPO"
  exit 1
fi

echo "Firmware files:"
ls -lh firmware || true

# Extract kernel sources
rm -rf "$WORK_DIR/kernel"
mkdir -p "$WORK_DIR/kernel"
if [ -f source/Kernel.tar.gz ]; then
  tar -xzf source/Kernel.tar.gz -C "$WORK_DIR/kernel"
fi
# Try to find any other kernel tarball and extract it on top (strip one component)
for f in source/*.tar.gz; do
  case "$f" in
    source/Kernel.tar.gz) continue ;;
    *)
      echo "Extracting $f into kernel tree"
      tar -xzf "$f" -C "$WORK_DIR/kernel" --strip-components=1 || true
      ;;
  esac
done

# Make writable
chmod -R u+rwX "$WORK_DIR/kernel" || true

# Add ReSukiSU via setup.sh
if command -v curl >/dev/null 2>&1; then
  echo "Adding ReSukiSU using setup script"
  (cd "$WORK_DIR/kernel" && curl -fsSL "$RESUKISU_SETUP_URL" | bash -s --) || true
else
  echo "curl not available. Please ensure ReSukiSU setup script is added to kernel tree."
fi

# Ensure tools exist
mkdir -p tools

# Run the manual hook patcher (tools/apply_resukisu_manual_hooks.py)
if [ -f tools/apply_resukisu_manual_hooks.py ]; then
  echo "Running manual hook patcher"
  (cd "$WORK_DIR/kernel" && python3 ../../tools/apply_resukisu_manual_hooks.py)
else
  echo "tools/apply_resukisu_manual_hooks.py not found. Skipping patcher."
fi

# Build the kernel (simple defaults, override env vars as needed)
cd "$WORK_DIR/kernel"
export PLATFORM_VERSION=${PLATFORM_VERSION:-16}
export TARGET_SOC=${TARGET_SOC:-s5e5515}
export ARCH=${ARCH:-arm64}
export LLVM=${LLVM:-1}
export LLVM_IAS=${LLVM_IAS:-1}
export CROSS_COMPILE=${CROSS_COMPILE:-aarch64-linux-gnu-}
export CROSS_COMPILE_COMPAT=${CROSS_COMPILE_COMPAT:-arm-linux-gnueabi-}
export PATH="/usr/lib/llvm-14/bin:$PATH"

DEFCONFIG=${DEFCONFIG:-s5e5515-wise6blue_defconfig}
LOCALVERSION=${LOCALVERSION:-"-33003255-abR960XXU2CZB6"}

echo "Using defconfig: $DEFCONFIG"
make O=out_resukisu $DEFCONFIG

# set localversion
./scripts/config --file out_resukisu/.config --set-str LOCALVERSION "$LOCALVERSION" || true
./scripts/config --file out_resukisu/.config -d LOCALVERSION_AUTO || true

# Enable KSU/RESUKISU options if scripts/config is available
./scripts/config --file out_resukisu/.config -e KSU || true
./scripts/config --file out_resukisu/.config -e KERNELSU || true
./scripts/config --file out_resukisu/.config -e RESUKISU || true
./scripts/config --file out_resukisu/.config -e KSU_MANUAL_HOOK || true

# Build
make O=out_resukisu -j"$(nproc)"

# Copy artifacts
mkdir -p "$GITHUB_WORKSPACE" 2>/dev/null || true
mkdir -p ../../$DIST_DIR
cp out_resukisu/arch/arm64/boot/Image ../../$DIST_DIR/Image-ReSukiSU-R960 || true
cp out_resukisu/.config ../../$DIST_DIR/resukisu.config || true

echo "Built artifacts in $DIST_DIR"
ls -lh ../../$DIST_DIR || true

# Prepare firmware
cd ../../
mkdir -p work/firmware

normalize_img() {
  name="$1"
  if [ -f "firmware/${name}.img" ]; then
    cp "firmware/${name}.img" "work/firmware/${name}.img"
    return 0
  fi
  if [ -f "firmware/${name}.img.lz4" ]; then
    echo "Decompressing firmware/${name}.img.lz4 -> work/firmware/${name}.img"
    lz4 -d -f "firmware/${name}.img.lz4" "work/firmware/${name}.img"
    return 0
  fi
  echo "Missing ${name}.img or ${name}.img.lz4"
  exit 1
}

normalize_img boot
normalize_img init_boot
normalize_img vbmeta

# Repack boot using built Image
if [ -f "$DIST_DIR/Image-ReSukiSU-R960" ]; then
  echo "Repacking boot with built Image"
  python3 tools/repack_boot_v4.py work/firmware/boot.img "$DIST_DIR/Image-ReSukiSU-R960" work/firmware/boot_resukisu_noavb.img 50331648 || true
  cp work/firmware/boot_resukisu_noavb.img work/firmware/boot.img
else
  echo "Kernel Image not found in $DIST_DIR. Skipping repack." 
fi

# AVB footer: attempt to use tools/avbtool.py if present; otherwise print instructions
if [ -f tools/avbtool.py ]; then
  echo "Using local tools/avbtool.py to add footers (local key)"
  python3 tools/avbtool.py erase_footer --image work/firmware/boot.img || true
  # Create a simple local key
  mkdir -p avb_keys
  openssl genrsa -out avb_keys/local_avb.pem 4096
  python3 tools/avbtool.py add_hash_footer --image work/firmware/boot.img --partition_name boot --partition_size 50331648 --algorithm SHA256_RSA4096 --key avb_keys/local_avb.pem --rollback_index 2
  python3 tools/avbtool.py erase_footer --image work/firmware/init_boot.img || true
  python3 tools/avbtool.py add_hash_footer --image work/firmware/init_boot.img --partition_name init_boot --partition_size 16777216 --algorithm SHA256_RSA4096 --key avb_keys/local_avb.pem --rollback_index 2
  python3 tools/avbtool.py make_vbmeta_image --output work/firmware/vbmeta.img --algorithm SHA256_RSA4096 --key avb_keys/local_avb.pem --rollback_index 2 --flags 3 --prop com.android.build.boot.os_version:16 --prop com.android.build.boot.security_patch:2026-02-05 --include_descriptors_from_image work/firmware/boot.img --include_descriptors_from_image work/firmware/init_boot.img || true
else
  echo "tools/avbtool.py not found. To add AVB footers locally either:"
  echo " - place avbtool.py in tools/ and rerun this script, or"
  echo " - run the equivalent avbtool commands from the workflow on a machine with avbtool available."
fi

# Package AP tar
mkdir -p final_ap
cp work/firmware/boot.img final_ap/boot.img
cp work/firmware/init_boot.img final_ap/init_boot.img
cp work/firmware/vbmeta.img final_ap/vbmeta.img || true

tar --format=posix -cf "$DIST_DIR/R960_ReSukiSU_Local_AP.tar" -C final_ap boot.img init_boot.img vbmeta.img || true

echo "Bootstrap finished. Check $DIST_DIR for artifacts."
