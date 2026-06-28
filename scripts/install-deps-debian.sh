#!/usr/bin/env bash
# Install build and adb deps on Debian/Ubuntu (tested on Debian 12 / Ubuntu 22.04).
set -euo pipefail

echo "This script installs packages required to build the kernel and use adb on Debian/Ubuntu."
echo "You may need to run this with a user that has sudo."

sudo apt update
sudo apt install -y \
  build-essential bc bison flex libssl-dev libelf-dev \
  python3 python3-pip python-is-python3 perl git unzip zip tar lz4 xz-utils zstd \
  clang-14 lld-14 llvm-14 rsync cpio kmod dwarves patch file curl \
  openssl \
  gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu \
  gcc-arm-linux-gnueabi binutils-arm-linux-gnueabi \
  android-tools-adb android-tools-fastboot \
  gh

echo "Done. Please confirm clang-14 is installed:"
/usr/lib/llvm-14/bin/clang --version || true
