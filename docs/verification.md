# Verification checklist

## Repository-level

- The `source/` submodule is at the `tr3600` commit recorded by the parent
  repository and the tree is clean.
- `upstream.conf` records the base ImmortalWrt commit and the fork branch.
- `feeds.conf` pins every feed to a commit, not a moving branch.
- `scripts/build.sh` installs the feeds before the final `make defconfig`
  and rejects a config missing a required option.
- `tests/run-all.sh` covers preinit/overlay ownership, `fand` threshold and
  hysteresis behavior, dual-slot upgrade and the recovery FIT checker.
- `scripts/verify.sh` checks the sysupgrade board metadata and CONTROL entry,
  the model and CPU count in the embedded DTB, the memory range, PHY and
  button configuration, PWM0/three-level fan, `fan`/`fand`, packaged
  scripts, required packages, and their published image checksums.
- It also validates the recovery FIT configuration, ARM64 kernel, DTB,
  initramfs and tools using `tests/check-recovery.sh`.

## Hardware-level (requires the router)

Record all of the following before calling a Release hardware-validated:

1. Confirm the Cudy TR3600 1.0 label, OpenWrt board name, two online cores,
   usable RAM, U-Boot version and correct flash layout.
2. Record the RAM recovery boot result and serial console availability.
3. Test 2.5 GbE on both ports, USB 3.0 storage, both button events and status LEDs.
4. Test scanning and client association on 2.4 GHz and 5 GHz.
   On 5 GHz, test 80 MHz and a permitted 160 MHz channel block, including
   the DFS wait when applicable. Create a WPA3 MLO AP in LuCI and use
   `iw dev` and an MLO-capable client to check both links. Compare the
   client's negotiated widths and rates with the LuCI AP link display.
   Record bidirectional throughput, latency under load and CPU use with
   the same traffic before and after enabling receive flow steering.
5. Record fan duty and cooling state at the 70/95 °C thresholds, the
   55/80 °C hysteresis points and after cooling.
6. Test A/B upgrade in both directions and configuration retention.
7. Record the result of loss of power during volume writes and each
   environment write. Check slot validity and overlay ownership after boot.
