# Local validation

The Windows tree at `F:\Projects\OpenWRT\immortalwrt-tr3600` is the source of
record. WSL is only used for Linux validation; do not copy build artifacts back
into the repository.

## Requirement

Use a Linux filesystem inside WSL for the build tree. Windows drive access is
not required and may be unavailable for the build.

## Validate the repository itself

```sh
cd ~/immortalwrt-tr3600-repo
bash -n scripts/build.sh
bash -n scripts/fetch-upstream.sh
bash -n scripts/verify.sh
git apply --check ../immortalwrt-25.12/patches/device/0001-tr3600-device-support.patch
```

## Validate against a pinned upstream tree

```sh
bash scripts/fetch-upstream.sh "$HOME/immortalwrt-tr3600-build"
cd "$HOME/immortalwrt-tr3600-build"
git log -1 --oneline          # must be IMMORTALWRT_COMMIT
git status --short            # only the applied patch
```

Then build:

```sh
JOBS=4 bash ../immortalwrt-tr3600-repo/scripts/build.sh "$HOME/immortalwrt-tr3600-build"
bash ../immortalwrt-tr3600-repo/scripts/verify.sh "$HOME/immortalwrt-tr3600-build"
```

## Expected checks

- `defconfig` contains `CONFIG_TARGET_mediatek_filogic_DEVICE_cudy_tr3600-v1=y`.
- The image metadata board is `cudy_tr3600-v1`.
- The embedded DTB mentions `cudy,tr3600-v1`.
- PWM fan levels are `0 128 192 255`.
- `tr3600-fan` and the dual-slot scripts are present in the rootfs.

Do not publish a build as hardware-validated until `docs/verification.md` has
been completed on a real TR3600 v1.
