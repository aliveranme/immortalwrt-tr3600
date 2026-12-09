# Local validation

The Windows tree at `F:\Projects\OpenWRT\immortalwrt-tr3600` is the source of
record. WSL is only used for Linux validation; do not copy build artifacts back
into the repository.

## Requirement

Use a Linux filesystem inside WSL for the build tree. Windows drive access is
not required and may be unavailable for the build.

## Validate the repository itself

```sh
cd ~/immortalwrt-tr3600
bash -n scripts/build.sh
bash -n scripts/verify.sh
bash -n scripts/source-sync.sh
bash -n scripts/export-patch.sh

git submodule status
git -C source log -1 --oneline     # must be the tr3600 commit
git -C source status --short       # must be empty
```

## Run the regressions

```sh
bash tests/run-all.sh
```

This covers preinit/overlay, fan trip selection, dual-slot upgrade and the
recovery FIT checker. It needs `dtc`, `mkimage`, `fdtget`, `fdtput`,
`dumpimage`, `cpio` and `xz`; CI installs them before running the suite.

## Clone and build

```sh
git clone --recurse-submodules --depth 1 \
  https://github.com/aliveranme/immortalwrt-tr3600.git \
  ~/immortalwrt-tr3600
cd ~/immortalwrt-tr3600

JOBS=4 bash scripts/build.sh source
bash scripts/verify.sh source
```

`source/` is a shallow submodule; the build does not need upstream history.
`scripts/source-sync.sh` is the only operation that unshallows it, and it
downloads the upstream history on demand.

If WSL exports `http_proxy`/`https_proxy` pointing at a slow Windows proxy,
large GitHub clones can stall. Unset the proxy for the build or add
`github.com` to `NO_PROXY`.

## Expected checks

- `defconfig` contains `CONFIG_TARGET_mediatek_filogic_DEVICE_cudy_tr3600-v1=y`
  and the LuCI packages are present after `feeds install`.
- The image metadata board is `cudy_tr3600-v1`.
- The embedded DTB mentions `cudy,tr3600-v1`.
- PWM fan levels are `0 128 192 255`.
- `tr3600-fan` and the dual-slot scripts are present in the rootfs.

Do not publish a build as hardware-validated until `docs/verification.md` has
been completed on a real TR3600 v1.
