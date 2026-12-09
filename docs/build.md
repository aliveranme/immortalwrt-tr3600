# Building the firmware

## Host requirements

- Linux with a case-sensitive filesystem. WSL is fine; use the Linux
  filesystem, not `/mnt/c` or `/mnt/f`, and do not copy build outputs back
  into the Windows source tree.
- At least 4 CPU cores and 8 GiB RAM for `JOBS=4`; 30 GiB free disk for a
  first build.
- Packages: `build-essential clang flex bison g++ gawk gcc-multilib
  g++-multilib gettext git libncurses-dev libssl-dev python3
  python3-setuptools python3-pyelftools rsync unzip zlib1g-dev file wget
  curl libelf-dev swig subversion time xsltproc patch perl bzip2 xz-utils
  zstd cpio util-linux device-tree-compiler u-boot-tools`.
- `scripts/build.sh` also checks `fdtget`, `dumpimage`, `cpio` and `xz`.

## Source model

`source/` is a git submodule pointing at the ImmortalWrt fork
`https://github.com/aliveranme/immortalwrt.git`, branch `tr3600`. The
branch is based on the ImmortalWrt `openwrt-25.12` commit recorded in
`upstream.conf` and carries the TR3600 commits directly. No device patch
is applied at build time.

```sh
git clone --recurse-submodules --depth 1 \
  https://github.com/aliveranme/immortalwrt-tr3600.git
cd immortalwrt-tr3600
# or, after a normal clone:
git submodule update --init --depth 1
```

A submodule checkout is detached and shallow. That is enough to build.
To edit device files, create a branch at the pinned commit:

```sh
cd source
git switch -c tr3600
```

## Build

```sh
JOBS=4 bash scripts/build.sh source
bash scripts/verify.sh source
```

`build.sh` performs, in order:

1. Checks the host tools and refuses to build a dirty `source/` tree
   (override with `ALLOW_DIRTY=1`).
2. Copies `configs/tr3600.config` to `source/.config` and runs
   `make defconfig` once. This bootstrap config is needed before
   `make prereq`, because `prereq` requires a complete target selection
   (kernel version, board, subtarget).
3. Writes the feed definitions (optionally through `FEEDS_MIRROR`), runs
   `make prereq`, `scripts/feeds update -a` and `scripts/feeds install -a`.
4. Re-applies `configs/tr3600.config` and runs `make defconfig` again. This
   second pass is what resolves feed packages such as LuCI; running it
   before the feeds would silently drop them.
5. Checks that the required options survived `defconfig`.
6. Runs `make download` with a per-attempt timeout (default 3600 s) and
   three attempts. Downloads resume from `DL_DIR`, so a retry does not
   start over.
7. Runs the full `make`.

### Environment

| Variable | Default | Meaning |
| --- | --- | --- |
| `JOBS` | `nproc` | parallel make jobs |
| `DL_DIR` | `source/dl` | download cache; keep it between builds |
| `DOWNLOAD_TIMEOUT` | `3600` | seconds per `make download` attempt |
| `DOWNLOAD_MIRROR` | unset | additional source archive mirror, such as `https://sources.openwrt.org` |
| `FEEDS_MIRROR` | unset | prefix for `https://github.com/` in the local `source/feeds.conf`, e.g. `https://ghfast.top/` |
| `ALLOW_DIRTY` | `0` | `1` builds with uncommitted source changes |

`FEEDS_MIRROR` never changes the tracked `feeds.conf`; the generated
`source/feeds.conf` is ignored by the source tree.
`DOWNLOAD_MIRROR` is handled by OpenWrt's downloader. It checks each
archive against the hash pinned in the package recipe.

### First build and rebuilds

The first build downloads the toolchain and all package sources; this is
the long phase. `source/dl` then contains the archives, so a rebuild after
a device change only rebuilds the affected packages and the image. If you
have a `dl` directory from another ImmortalWrt build of the same release,
copy it into `source/dl` before the first build.

### Tests

```sh
bash tests/run-all.sh
```

Covers preinit/overlay ownership, fan trip selection, dual-slot upgrade
and the recovery FIT checker. It needs the same host tools as the build
and does not touch flash.

### Artifacts

| Path under `source/bin/targets/mediatek/filogic/` | Use |
| --- | --- |
| `*cudy_tr3600-v1-squashfs-sysupgrade.bin` | sysupgrade |
| `*cudy_tr3600-v1-ram-recovery.itb` | RAM boot from a compatible U-Boot |
| `*cudy_tr3600-v1-initramfs-kernel.bin` | same contents as the RAM FIT |
| `*.manifest` | installed package list |
| `sha256sums` | checksums |
| `config.buildinfo`, `feeds.buildinfo` | reproduce the configuration |

`verify.sh` checks the sysupgrade metadata, board identification and
hardware configuration in the DTB, the recovery FIT and its initramfs,
packaged scripts, the enabled fan service, the manifest and checksums.

## Configuration

`configs/tr3600.config` is the only configuration input after
`defconfig`. It selects the device, squashfs/initramfs, LuCI, the MT7996E
driver and MT7990 firmware, the 2.5G PHY firmware, the PWM fan driver and
USB3. Feed packages are resolved only after `feeds install`; the second
`defconfig` in `build.sh` is what makes `CONFIG_PACKAGE_luci=y` stick.

To add a package, add its `CONFIG_PACKAGE_...=y` to the fragment and
rebuild. Do not rely on an interactive `menuconfig` result: the fragment
is the reviewable, reproducible input. `feeds.conf` pins every feed to a
commit; bumping a feed means changing that commit and rebuilding.

## GitHub Actions

`.github/workflows/build.yml` runs on pushes that touch `configs/`,
`feeds.conf`, `scripts/`, `tests/`, `.github/`, `upstream.conf`,
`.gitmodules` or the `source` pointer, and by manual dispatch.

The job checks out the project, initializes `source/` shallow, installs
the build and test dependencies, runs `tests/run-all.sh`, restores
`source/dl` from the Actions cache, builds, verifies, saves the cache,
uploads an artifact and creates a Release on `main` with tag
`tr3600-<run_number>`.

The workflow does not flash anything and does not prove hardware
behavior. A green run means the source compiled and the image passed the
static checks in `verify.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Error opening terminal: unknown` during `menuconfig` | a make target ran before a `.config` existed | use the current `build.sh`; it bootstraps `.config` first |
| `Missing kernel version/hash file` | `make prereq` ran with an incomplete target config | the first `defconfig` in `build.sh` creates a complete config |
| `Missing CONFIG_PACKAGE_luci` after `defconfig` | feeds were not installed before the final `defconfig` | do not reorder the feed and defconfig steps |
| feed clone takes minutes | HTTP proxy in WSL, or slow GitHub access | unset `http_proxy`/`https_proxy` for the build or set `FEEDS_MIRROR` |
| `make download` looks stuck | one mirror is slow; the log only shows the last parallel job | wait for `DOWNLOAD_TIMEOUT`, or copy a populated `dl` directory |
| `Source tree has uncommitted changes` | local edits in `source/` | commit them or use `ALLOW_DIRTY=1` |
| `Source tree 'source' not found` | submodule not initialized | `git submodule update --init --depth 1` |
| `source-sync.sh` needs full history | submodule is shallow | the script runs `git fetch --unshallow`; this is the only heavy fetch |
| build is OOM-killed | too many parallel jobs | lower `JOBS`, e.g. `JOBS=2` on 8 GiB |
| `verify.sh` fails on a trip temperature | DTS or fan service changed | check the four trips in the board DTB against `docs/architecture.md` |
| `verify.sh` fails on `/etc/rc.d/S95tr3600-fan` | the fan service is not executable or not enabled | check the file mode and `START=95` in the source tree |

## Updating the base

1. Run `scripts/source-sync.sh` to merge `upstream/openwrt-25.12` into
   `tr3600`; resolve conflicts in `source/`.
2. Re-run `tests/run-all.sh` and a full build; `verify.sh` must pass.
3. Commit the merge and the new submodule pointer in the parent.
4. Update `upstream.conf` only if the pinned base commit changes.
