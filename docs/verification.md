# Verification checklist

## Repository-level

- The `source/` submodule is at the `tr3600` commit recorded by the parent
  repository and the tree is clean.
- `upstream.conf` records the base ImmortalWrt commit and the fork branch.
- `feeds.conf` pins every feed to a commit, not a moving branch.
- `scripts/build.sh` updates and installs feeds before `make defconfig` and
  rejects a config missing any required option.
- `tests/run-all.sh` covers preinit/overlay ownership, fan trip selection,
  dual-slot upgrade and the recovery FIT checker.
- `scripts/verify.sh` checks:
  - sysupgrade metadata target/board/supported devices;
  - CONTROL board name;
  - embedded DTB compatible string;
  - fan levels `0 128 192 255`;
  - active fan trips;
  - packaged upgrade and fan scripts byte-for-byte;
  - checksums and required packages.

## Hardware-level (requires the router)

Record all of the following before calling a Release hardware-validated:

1. U-Boot version and whether the serial console is accessible.
2. RAM recovery FIT boot result.
3. Both Ethernet ports and link speeds.
4. 2.4 GHz and 5 GHz scanning plus client association.
5. Fan duty at room temperature, under load, and after cooling.
6. A/B upgrade in both directions.
7. Power-loss during the write phase, then bootloader rollback.
