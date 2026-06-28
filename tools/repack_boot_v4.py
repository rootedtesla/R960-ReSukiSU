#!/usr/bin/env python3
# Repack boot.img header v4 with a new kernel Image file.
# Usage (run from repo root):
#   python3 tools/repack_boot_v4.py work/firmware/boot.img dist/Image-ReSukiSU-R960 work/firmware/boot_resukisu_noavb.img
import struct
from pathlib import Path
import sys

PAGE = 4096
SEANDROID = b"SEANDROIDENFORCE"

def pad(data: bytes, page=PAGE) -> bytes:
    rem = len(data) % page
    if rem:
        data += b"\x00" * (page - rem)
    return data

def repack(stock_path, kernel_path, out_path, expected_boot_partition_size=None):
    stock = Path(stock_path).read_bytes()
    kernel = Path(kernel_path).read_bytes()
    if stock[:8] != b"ANDROID!":
        raise SystemExit("stock boot.img is not an Android boot image")

    old_kernel_size = struct.unpack("<I", stock[8:12])[0]
    ramdisk_size = struct.unpack("<I", stock[12:16])[0]
    os_version = struct.unpack("<I", stock[16:20])[0]
    header_size = struct.unpack("<I", stock[20:24])[0]
    header_version = struct.unpack("<I", stock[40:44])[0]
    cmdline = stock[44:44 + 1536]

    if header_version != 4:
        raise SystemExit(f"Expected boot header v4, got {header_version}")
    if ramdisk_size != 0:
        raise SystemExit("Expected ramdisk_size 0 for this boot.img")

    hdr = bytearray()
    hdr += b"ANDROID!"
    hdr += struct.pack("<I", len(kernel))
    hdr += struct.pack("<I", 0)
    hdr += struct.pack("<I", os_version)
    hdr += struct.pack("<I", 1584)
    hdr += struct.pack("<4I", 0, 0, 0, 0)
    hdr += struct.pack("<I", 4)
    hdr += cmdline
    hdr += struct.pack("<I", 0)

    if len(hdr) != 1584:
        raise SystemExit(f"Bad header size: {len(hdr)}")

    img = bytes(hdr)
    img = pad(img)
    img += kernel
    img = pad(img)
    img += SEANDROID
    img = pad(img)

    if expected_boot_partition_size and len(img) >= expected_boot_partition_size:
        raise SystemExit(f"New boot image too large: {len(img)}")

    Path(out_path).write_bytes(img)
    print("Wrote:", out_path)
    print("Size:", Path(out_path).stat().st_size)
    if expected_boot_partition_size:
        print("Room left:", expected_boot_partition_size - Path(out_path).stat().st_size)

if __name__ == "__main__":
    if len(sys.argv) < 4:
        print("Usage: repack_boot_v4.py <stock_boot.img> <kernel_image> <out_img> [expected_partition_size]")
        sys.exit(2)
    stock, kernel, out = sys.argv[1:4]
    expected = int(sys.argv[4]) if len(sys.argv) > 4 else None
    repack(stock, kernel, out, expected)
