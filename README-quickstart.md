# Quickstart — Debian (minimal, for local builds and ADB)

This quickstart shows the minimal steps to get a local Debian/Ubuntu machine ready to build and to connect to a watch via ADB.

1) Install dependencies (on Debian/Ubuntu):

```sh
./scripts/install-deps-debian.sh
```

2) Prepare release assets in this repo (use GitHub releases on your fork):

- Create a GitHub release named (example) `source-tarballs` and upload `Kernel.tar.gz` and the device-specific kernel tarball.
- Create a GitHub release named (example) `firmware-r960-czb6` and upload `boot.img(.lz4)`, `init_boot.img(.lz4)`, `vbmeta.img(.lz4)`.

3) Run the bootstrap (interactive):

```sh
./scripts/bootstrap-debian.sh
```

The bootstrap script will:
- Download the two releases using `gh release download` (make sure `gh` is authenticated or public releases are used)
- Extract sources, add ReSukiSU via the configured `RESUKISU_SETUP_URL`
- Run the Python manual-hook patcher (`tools/apply_resukisu_manual_hooks.py`)
- Build the kernel (`make O=out_resukisu ...`)
- Repack `boot/init_boot` using the built Image and `tools/repack_boot_v4.py`
- Attempt to add AVB footers if `tools/avbtool.py` is present (optional)

4) To open a ReSukiSU root shell on the device from your PC:

```sh
./scripts/adb-root.sh [device-spec]
```

Notes:
- The build is resource heavy. Use a beefy machine or let GitHub Actions run the full build.
- If you prefer CI, the existing `.github/workflows/build-r960-resukisu.yml` is already configured. Use this repo's Actions if you do not want to compile locally.
