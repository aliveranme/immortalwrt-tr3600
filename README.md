# ImmortalWrt for Cudy TR3600 v1 (BE3600)

Reproducible ImmortalWrt firmware for the Cudy TR3600 v1 (`R126`,
MediaTek MT7987B). The device support lives directly in a vendored
ImmortalWrt fork, pinned as the `source/` git submodule, and every image
is built from that source by GitHub Actions.

Cudy labels the supported hardware **TR3600 1.0**. BE3600 is its Wi-Fi
speed class. The R126 board uses a dual-core 2.0 GHz Cortex-A53 SoC,
512 MiB DDR4, 256 MiB SPI-NAND, two 2.5 GbE ports and dual-band Wi-Fi 7.
[Device specifications](docs/hardware.md)

## Documentation

- [docs/architecture.md](docs/architecture.md) — flash/UBI layout, boot
  chain, dual slots, shared overlay, fan, network.
- [docs/build.md](docs/build.md) — host setup, build internals, CI,
  configuration and troubleshooting.
- [docs/upgrade.md](docs/upgrade.md) — first installation, sysupgrade,
  power loss, recovery.
- [docs/faq.md](docs/faq.md) — 小分区/大分区, ImageBuilder, fan and other
  common questions.
- [docs/hardware.md](docs/hardware.md) gives the model identifiers, manufacturer
  specifications, GPIO assignments and sources.
- [docs/verification.md](docs/verification.md),
  [docs/local-validation.md](docs/local-validation.md).
- [vendor/README.md](vendor/README.md) — Cudy reference package, hashes
  and licensing.

## Source model

`source/` points at `https://github.com/aliveranme/immortalwrt.git`,
branch `tr3600`, which is based on ImmortalWrt `openwrt-25.12` commit
`4cf71fbc63611efdfb7f1bf78c2c2b741ea175ce`. The initial device commits
establish the board support, upgrade flow and fan service. Later commits
carry fixes on the same branch.

1. `mediatek: add Cudy TR3600 v1 board support` — board DTS, LED setup,
   UBI environment, image rule, RAM recovery FIT and the UBI rootfs
   volume / boot parameter kernel changes.
2. `mediatek: add TR3600 dual-slot upgrade and shared overlay handling` —
   write/verify/switch, slot ownership markers, failsafe on ambiguous
   overlay state.
3. `mediatek: add TR3600 fan control service` — three PWM levels,
   70/95 °C thresholds, 15 °C hysteresis, UCI configuration preserved by sysupgrade.

The parent repository records only the exact submodule commit. No device
patch is applied at build time; upstream updates are merged into the
`tr3600` branch and the parent commits the new pointer.

## Layout

```
.gitmodules                   source submodule
source/                       ImmortalWrt fork (branch tr3600)
upstream.conf                 upstream/fork references and base commit
feeds.conf                    pinned feed commits
configs/tr3600.config         defconfig fragment for the one device
scripts/build.sh              feeds, defconfig, download, build
scripts/verify.sh             inspect and verify the produced images
scripts/source-sync.sh        merge upstream into the tr3600 branch
scripts/export-patch.sh       export the device commits as mail patches
tests/                        preinit, fan, upgrade and recovery regressions
vendor/                       Cudy reference package (not built)
.github/workflows/build.yml   reproducible CI build and Release
docs/                         hardware, verification, local validation
PLAN.md                       phased plan and acceptance checklist
```

## Build on Linux

Use a case-sensitive filesystem. WSL is suitable for local validation;
Windows is the source-of-record working tree and must not receive build
outputs.

```sh
git clone --recurse-submodules --depth 1 \
  https://github.com/aliveranme/immortalwrt-tr3600.git
cd immortalwrt-tr3600

sudo apt-get install -y build-essential clang flex bison g++ gawk \
  gcc-multilib g++-multilib gettext git libncurses-dev libssl-dev \
  python3 python3-setuptools python3-pyelftools rsync unzip zlib1g-dev \
  file wget curl libelf-dev swig subversion time xsltproc patch perl \
  bzip2 xz-utils zstd cpio util-linux device-tree-compiler u-boot-tools

JOBS=4 bash scripts/build.sh source
bash scripts/verify.sh source
```

`build.sh` refuses to build with uncommitted source changes unless
`ALLOW_DIRTY=1` is set. It updates and installs feeds **before**
`make defconfig`, so feed packages such as LuCI resolve correctly.

### Mirrors, proxies and the download cache

- `FEEDS_MIRROR=https://ghfast.top/` prefixes every GitHub feed URL. It
  affects only the local `source/feeds.conf`, which is ignored by git.
- `DL_DIR=/path/to/dl` reuses downloaded source archives; the default is
  `source/dl`.
- GitHub Actions restores and saves `source/dl` with `actions/cache`.
- If WSL exports `http_proxy`/`https_proxy` pointing at a slow Windows
  proxy, large GitHub clones can stall. Unset the proxy for the build or
  add `github.com` to `NO_PROXY`.

## Editing device support

Windows and Linux edit the same tracked files inside `source/`:

```sh
cd source
git switch -c tr3600      # first time: create the branch at the pinned commit
# edit files
git add <paths>
git commit -m "mediatek: ..."
git push -u origin tr3600
cd ..
git add source
git commit -m "source: ..."
git push
```

A fresh submodule checkout is detached and shallow. `git switch -c tr3600`
creates the working branch at the pinned commit; without it, commit and push
with `git push origin HEAD:tr3600`.

Use `git add <paths>` rather than `git add -A` when the source checkout
was created with `core.autocrlf=false`; keeping the queue explicit avoids
touching unrelated files.

## Updating the upstream base

```sh
bash scripts/source-sync.sh
# resolve conflicts inside source/, commit the merge
bash scripts/build.sh source
bash scripts/verify.sh source
git add source
git commit -m "source: merge ImmortalWrt openwrt-25.12"
git push
```

`source-sync.sh` adds the ImmortalWrt remote, unshallows the submodule if
needed, merges `upstream/openwrt-25.12` into `tr3600`, and checks that the
recorded base commit is still an ancestor. The device tree and UBI layout
must be revalidated against the new kernel and U-Boot behavior.

## Tests

```sh
bash tests/run-all.sh
```

Runs the preinit, fan, sysupgrade and recovery regressions against the
`source/` tree. They need the host tools listed above and do not touch flash.
CI runs the same suite before every build.

## GitHub Actions

`Build TR3600 firmware` runs on pushes touching project files and by
manual dispatch. It:

1. checks out the project with the `source/` submodule;
2. installs build dependencies;
3. restores `source/dl` from the actions cache;
4. builds and verifies the image;
5. saves the download cache and uploads an artifact;
6. creates a Release on `main`.

The artifact contains the sysupgrade image, RAM recovery FIT, manifest and
checksums. A workflow run does not flash your router.

## Flashing

Start with Cudy's TR3600 1.0 intermediate image in the stock web interface.
Use this project's sysupgrade image after the intermediate OpenWrt system
boots. Keep the matching stock recovery image available. [First installation and recovery](docs/upgrade.md)

## Fan control

The stock-like `fand` daemon owns the fan state and keeps it off until
70 °C (low speed), switching to 100% at 95 °C. It drops back at 55 °C and
80 °C with 15 °C hysteresis.

```sh
uci set fan.info.low_speed_temp='70'
uci set fan.info.high_speed_temp='95'
uci set fan.info.hysteresis='15'
uci commit fan
service fan restart
```

`low_speed_temp` and `high_speed_temp` must be ascending and within
30–110 °C. `enabled=0` forces cooling state 0. [Fan curve](docs/hardware.md#fan-curve-and-thermal-limits)

## Current status

Implemented in source:

- MT7987B board DTS, dual-slot UBI layout and image rule.
- Dual-slot upgrade with read-back verification, capacity checks and
  invalidation before switching slots.
- Shared overlay ownership checks and failsafe on ambiguous boot state.
- Fan service with the stock PWM0 three-level `fand` model
  (70/95 °C, 15 °C hysteresis), persistent UCI settings and
  sysupgrade preservation.
- Full-source GitHub Actions workflow with regression tests and image verification.

Hardware acceptance tracks cold boot, both Wi-Fi bands, Ethernet and USB,
fan response, first installation, A/B upgrades and recovery after power
loss. [Verification checklist](docs/verification.md#hardware-level-requires-the-router)

## License

The device support and build scripts are provided under GPL-2.0.
ImmortalWrt components keep their own licenses.
