# TR3600 官方固件与本项目固件审计

记录日期：2026-12-09
官方镜像：`TR3600-R126-2.5.19-20260708-144409-sysupgrade.bin`（35.2 MiB）
当前设备：ImmortalWrt 25.12-SNAPSHOT `r0-7c4ece17`，内核 6.12.120

## 1. 结论摘要

- 官方固件是 **Cudy OEM 镜像**（带 Cudy 头、FIT/UBI），不是标准 OpenWrt sysupgrade tar。
- 官方系统为 **OpenWrt 21.02-SNAPSHOT 2.5.19**，target `mediatek/mt7987`，带大量 Cudy/ISP 定制服务。
- 官方风扇参数：`low_speed_temp=70`、`high_speed_temp=95`、`hysteresis=15`、`user_space`、5 秒轮询；`cooling-levels=<0 128 255>`；风扇 PWM 为 **PWM0**；GPIO6 `fan_switch` 默认 0。
- 我们的风扇问题不是阈值没写入，而是 **DTS 把 pwm-fan 绑到了 PWM1**，风扇实际 PWM0 悬空，PWM1 的 0 占空比没有送到风扇；同时 `fan_3p3v` 常开。结果是 idle 时 `pwm1=0` 但风扇全速。
- 我们的 Wi-Fi 默认是 **开放网络**；官方是 WPA2/WPA3，SSID/密码来自 `bdinfo`。
- 官方 Wi-Fi 固件是 **MT7993/MT7976**（含 `MT7993_MT7976_EEPROM_BE3600_iPAiLNA.bin`）；我们当前使用 `mt7996e` + `kmod-mt7990-firmware`。实机 Wi-Fi 可用，但驱动/固件/EEPROM 的匹配需要单独验证。
- 官方 MT7987B 只保留 2 个 CPU 核；我们文档里的“4x Cortex-A53”错误。
- 官方升级走 Cudy OEM 镜像解包（`oem-check`、`image_demux`、U-Boot/FIT/UBI），我们的 `cudy_tr3600.sh` 是 OpenWrt sysupgrade tar 路径，两者镜像格式不互通。

## 2. 当前问题、证据与解决方案

| 严重度 | 问题 | 证据 | 解决方案 |
| --- | --- | --- | --- |
| 高 | 风扇 idle 全速 | 实机 `cur_state=0`、`pwm1=0`，但风扇转；`/sys/kernel/debug/pwm` 显示 `pwm-0 (null)`、`pwm-1 (pwm-fan)` | 已修复源码：PWM0 + `pwm0_pins`；`cooling-levels=<0 128 255>`；`fan`/`fand` 70/95/15。旧镜像仍 PWM1，待构建 |
| 高 | `tr3600-fan` 未被 rc.common 调用 | `sh -x /etc/rc.common /etc/init.d/tr3600-fan start` 只执行默认 `start` 后 `return 0`；`start_service` 未执行 | 已替换为 procd `fan` + `/usr/bin/fand`；旧 `tr3600-fan` 删除 |
| 高 | 风扇曲线与官方不一致 | 我们：step_wise + trips 70/80/90 + 4 档 0/128/192/255；官方：user_space + `fand` 70/95/15 + 3 档 0/128/255 | 已修复源码：user_space + `fand` 70/95/15 + 3 档 |
| 高 | Wi-Fi 默认开放 | 实机 `/etc/config/wireless`：`encryption none`，SSID `ImmortalWrt-2G/5G` | 配置项，非固件缺陷（按用户要求放一边） |
| 中 | Wi-Fi 固件/EEPROM 型号待确认 | 官方 `lib/firmware` 是 MT7993/MT7976 和 `MT7993_MT7976_EEPROM_BE3600_iPAiLNA.bin`；我们是 `mt7996e` + `mt7990` | 已核对：live `0x14c3:0x7993` / `mt7996e` / `mt7990` firmware / Factory EEPROM；stock MT7993/MT7976；RF/吞吐待测 |
| 中 | CPU 核数文档错误 | `mt7987b.dtsi` 删除 cpu@2/3；实机 `nproc=2` | 已核对：硬件/README 已为 2 核；本审计更新 |
| 中 | LAN/WAN 与 2.5G 映射未核对 | 官方 R126：`ucidef_set_interfaces_lan_wan "eth1" eth0`；`wan_phy=1`、`lan_phy=15`、`ports=2`；MAC 取自 Factory 0xFFFEE/0xFFFF4/0xFFFFA | 已核对：02_network LAN eth1/WAN eth0；live eth1 2500/full、eth0 down；WAN 线待测 |
| 中 | LED 映射未核对 | 官方 `01_leds` 没有 R126 分支，默认 `oem:green:wifi`；我们是 `blue:status`/`white:status` | 已核对：01_leds blue:status；live blue/white |
| 中 | 官方镜像与我们的 sysupgrade 不互通 | 官方 `platform.sh`：`oem-check`、`image_demux`、2MB U-Boot + FIT/UBI、`ubi_do_upgrade`；我们是 OpenWrt tar | 刷官方固件走官方 Web/TFTP；不要把官方 OEM bin 直接交给我们的 `sysupgrade` |
| 中 | USB 存储开箱不可用 | 镜像未包含 `kmod-usb-storage`、vfat/exfat/ntfs | 已加入 configs：`kmod-usb-storage`、`kmod-usb-storage-uas`、vfat/exfat/ntfs3、`block-mount`；待构建 |
| 中 | Release `sha256sums` 含未上传文件 | 下载后 `sha256sum -c` 会报缺失 profile/initramfs/bl2 | 只发布已上传文件的校验和，或把列出的文件全部上传 |
| 低 | 双槽掉电回退未测 | 已实测 slot 0→1；未在写目标槽时断电 | 串口/U-Boot 观察下做受控掉电测试 |
| 低 | 5G 客户端关联未测 | 5G AP 已广播且被 PC 扫到；2.4G 已用客户端验证 | 用手机连 `ImmortalWrt-5G`（不再切本机 Wi-Fi） |
| 低 | WSL 不可用 | `wsl --shutdown` 后 `E_UNEXPECTED`；`/mnt/f` 不可见 | 重启 Windows 修复 WSL；本地构建/测试恢复后再做 |
| 低 | 父仓/子仓引用落后 | 父仓 `main` behind origin 1；子仓 detached `b1bf04d0` + 两份与 `7c4ece17` 一致的本地改动 | 先同步父仓 main，再整理子仓提交，避免重复提交 |

## 3. 官方固件结构

- 文件：36,886,295 字节，Cudy 头 `01 00 64 aa 78 56 34 12 ...`
- 关键偏移：
  - `0x129768`：FIT
  - `0x200800` / `0x2010a4`：第二组 FIT/DTB
  - `0x583114`：恢复 FIT
  - `0x5890a4`：SquashFS 4.0（XZ，30 MiB，创建时间 2026-07-08 14:14:36）
- rootfs 解包：`.stock-root/`（NanaZip/7z 提取）
- 官方版本：`OpenWrt 21.02-SNAPSHOT 2.5.19`，target `mediatek/mt7987`，`aarch64_cortex-a53`

## 4. 官方风扇/温控

`/etc/config/fan`：

```
config info 'info'
    option enabled '1'
    option hysteresis '15'
    option low_speed_temp '70'
    option high_speed_temp '95'
```

`/usr/bin/fand`（shell 脚本）：

- 将 `thermal_zone0/policy` 设为 `user_space`
- 每 5 秒读 `thermal_zone0/temp`
- 升档：≥70 °C → state 1；≥95 °C → state 2
- 降档：state 1 → 0 当温度 ≤ 55 °C；state 2 → 1 当温度 ≤ 80 °C
- 只写 `cooling_device0/cur_state`，不直接操作 GPIO/PWM

厂商 DTS：

- `fan: pwm-fan`，`cooling-levels = <0 128 255>`（关/50%/100%，3 档）
- `mt7987a.dtsi`：`pwms = <&pwm 0 50000 0>`，PWM0（PIN13）
- `R126.dts`：`&fan { status = "okay"; }`
- `fan_switch`：`gpio-export`，GPIO6，active high，默认输出 0
- `mt7987b.dtsi`：删除 cpu@2/cpu@3，2 核

这解释了原厂 idle 安静：`fand` 保持 state 0 → PWM0 duty 0；风扇电源由 GPIO6 维持，转速由 PWM0 决定。

我们的源码已修复：

- `&fan`：`pwms = <&pwm 0 50000>`，PWM0；`pwm0_pins` 复用
- `cooling-levels = <0 128 255>`（3 档）
- `fan-supply = <&fan_3p3v>`（GPIO6 供电）
- 新 `fan`/`fand`：user_space + 70/95/15 + 5 秒轮询
- 旧 `tr3600-fan` 及 `&cpu_thermal` fan trips 已删除
- 旧镜像仍为 PWM1/4 档；需要构建刷新后才能验证 idle 停转

## 5. 官方 rootfs / 板级 / 网络 / Wi-Fi

### 5.1 `/etc/config`

官方没有标准的 `network`、`wireless`、`system` 配置；首次启动由 `/etc/uci-defaults` 生成。存在大量 Cudy/ISP 定制配置：

- Cudy 管理/TR-069：`cmsd`、`cmagent`、`cwmp`、`chilli`
- 网络/硬件：`mtkhnat`、`vlan`、`gpio`、`wifi_schedule`
- 服务：`openvpn`、`ipsec`、`pptpd`、`l2tpd`、`zerotier`、`samba4`、`minidlna`、`upnpd`、`mosquitto`、`umdns`、`stubby`、`https-dns-proxy`、`ddns`、`igmpproxy`、`nft-qos`、`pingcheck`
- 无线：`wpad`、`wifi_schedule`
- 其他：`fan`、`gpio`、`usb`、`vpn`、`filter`、`luci`、`uhttpd`、`dropbear`、`dhcp`、`firewall`

### 5.2 Wi-Fi

`/etc/uci-defaults/30_wlan` 生成：

- 2.4G：`Cudy-<MAC 后缀>`；5G：`Cudy-<MAC 后缀>-5G`
- `encryption = psk2psk3`；key = `bdinfo pin`（默认 12345678）
- Guest：`Cudy-Guest-2.4G` / `Cudy-Guest-5G`
- MLO：`Cudy-<MAC 后缀>-MLO`（psk3，测试）
- 存在 `wlan01/wlan11`（WAN/WISP）、`wlan03/wlan13`（LAN）、MAC filter、WDS
- 接口名 `ra0`/`rax0`，来自 Cudy 的 MT7993 驱动栈

我们的固件是标准 OpenWrt `default_radio0/default_radio1`，SSID `ImmortalWrt-2G/5G`，当前 `encryption none`。

### 5.3 网络/LED

- `02_network`：R126/R142 → LAN `eth1`，WAN `eth0`
- MAC 来自 Factory：LAN2 `0xFFFEE`、LAN `0xFFFF4`、WAN `0xFFFFA`
- `99_oem`：`system.board.wan_phy=1`、`lan_phy=15`、`ports=2`
- `01_leds`：没有 R126 分支，默认 `oem:green:wifi`

已对照实机：`02_network` 对 `cudy,tr3600-v1` 使用 LAN `eth1`/WAN `eth0`；live `eth1` 2500 Mb/s full duplex，`eth0` down（无 WAN 线）；LED live 为 `blue:status`/`white:status`，与 `01_leds` 一致。

### 5.4 启动/overlay

- `/etc/init.d/recovery_overlay`：开机检查 `/overlay/.fs_state`；若不是 2，则卸载 overlay、删除并重建 `rootfs_data`、强制重启。官方会在 overlay 异常时清空数据。
- `/lib/preinit` 是标准 OpenWrt 21.02 钩子，没有我们新增的 79/81 overlay 归属逻辑。
- `/lib/preinit/80_mount_root` 负责挂载根和恢复 `sysupgrade.tgz`。
- `/etc/uci-defaults/30_uboot-envtools` 在 UBI 中查找 `u-boot-env`，生成 `/etc/fw_env.config`。

## 6. 官方升级链路

`/lib/upgrade/platform.sh`：

- 镜像为 Cudy OEM 格式：2MB U-Boot + FIT/UBI + metadata
- `platform_check_image`：`oem-check -b "$board" -o 0x200000 -f "$1"`，然后 `image_demux`
- `image_demux`：`dd` 拆出 U-Boot 和 FIT，`dumpimage` 提取 UBI
- `platform_do_upgrade`：按需升级 U-Boot，然后 `ubi_do_upgrade`
- `PART_NAME=firmware`，`BOOT_NAME=FIP`

我们的 `cudy_tr3600.sh` 是 OpenWrt sysupgrade tar 路径（双槽 kernel/rootfs、读回校验、切槽），与官方 OEM 镜像不互通。

## 7. 官方固件/软件包

`/lib/firmware`：

- `MT7993_EEPROM.bin`
- `MT7993_MT7976_EEPROM_BE3600_iPAiLNA.bin`
- `WIFI_MT7993_PATCH_MCU_1_1_hdr.bin`
- `WIFI_RAM_CODE_MT7993_1_1.bin`
- `WIFI_RAM_CODE_MT7993_1_1_TESTMODE.bin`
- `EthMD32.dm.bin`、`EthMD32.DSP.bin`
- `mediatek/mt7987`、`mediatek/mt7988`、`inside-secure`、`regulatory.db`

这说明官方无线是 MT7993/MT7976 平台；我们当前的 `mt7996e` + `mt7990` 需要单独核对兼容性和 EEPROM 来源。

官方软件包（21.02/opkg）包含完整的 Cudy/ISP 功能；我们的 25.12 镜像更精简。这不是单纯的“问题”，但功能集差异很大。

## 8. 我们的固件审计

| 项目 | 官方 | 我们 | 结论 |
| --- | --- | --- | --- |
| OpenWrt | 21.02-SNAPSHOT 2.5.19 | 25.12-SNAPSHOT r0-7c4ece17 | 版本不同，非缺陷，但 Cudy 定制需移植 |
| 内核 | 官方 21.02 内核 | 6.12.120 | 版本不同 |
| CPU | 2 核 A53 | 2 核；文档已更新 | 已核对 |
| 风扇 PWM | PWM0 | PWM0（源码） | 已修复，待构建 |
| 风扇档位 | 0/128/255 | 0/128/255（源码） | 已修复，待构建 |
| 风扇策略 | user_space + fand 70/95/15 | user_space + fand 70/95/15（源码） | 已修复，待构建 |
| 风扇服务 | procd `fan` + `/usr/bin/fand` | procd `fan` + `/usr/bin/fand`（源码） | 已替换 |
| 风扇电源 | GPIO6 fan_switch，默认 0 | fan_3p3v 供电，PWM0 关闭 | 供电模型不同，风扇关闭由 PWM0 完成 |
| Wi-Fi 安全 | WPA2/WPA3，bdinfo PIN | 当前开放 | 配置项，非固件缺陷 |
| Wi-Fi 固件 | MT7993/MT7976 | `0x7993`/mt7996e/mt7990；Factory EEPROM | 已核对，RF/吞吐待测 |
| LAN/WAN | R126：LAN eth1，WAN eth0 | LAN eth1 2500/full；WAN eth0 down | 已核对；WAN 线待测 |
| LED | 默认 oem:green:wifi | blue/white status；01_leds | 已核对 |
| 升级格式 | Cudy OEM（oem-check/FIT/UBI） | OpenWrt sysupgrade tar | 不互通 |
| Overlay | `.fs_state != 2` 时清空 rootfs_data | preinit 79/81 归属检查 | 行为不同 |
| USB 存储 | 官方包含相关能力 | `usb-storage`/UAS/vfat/exfat/ntfs3/block-mount 已加入 configs | 已修复源码，待构建 |
| 双槽 | 官方 U-Boot/UBI | 已验证 0→1；掉电未测 | 部分完成 |
| Wi-Fi 关联 | 官方双频可用 | 2.4 已验证；5G AP 已广播，客户端未测 | 部分完成 |

## 9. 硬件验证状态

已完成：

- 2.4G 客户端关联 + DHCP：`ImmortalWrt-2G`，ch1，BSSID `d4:0d:ab:9f:91:0d`，IP `192.168.1.193`
- 5G AP 广播：PC 扫到 ch36，802.11be，99%
- 双槽切换：`current_slot=1`、`slot_1_invalid=0`、`boot_image_slot=1`、`upgrade_image_slot=0`、overlay owner=1
- 源码已修复为 PWM0/三档/`fand` 70/95/15；新 `tests/test-fan.sh` 通过；旧镜像仍全速，待构建
- 源码审计：`pwm0_pins`/`cooling-levels=<0 128 255>`/`fan`+`fand`/`keep.d/fan`
- Wi-Fi：PCI `0x14c3:0x7993`（MT7993）、`mt7996e`、`mt7990` firmware、Factory EEPROM；双频已加载
- LAN/WAN：`eth1` 2500 Mb/s full duplex（LAN）、`eth0` down（WAN 未接线）；`02_network` LAN eth1/WAN eth0
- LED：`blue:status`/`white:status`，与 `01_leds` 一致
- USB：root hubs `usb1`/`usb2`；存储/UAS/文件系统包已加入 configs

未完成：

- 5G 客户端关联（用手机，不再切本机 Wi-Fi）
- WAN 口 2.5G 对接（当前无 WAN 线）
- USB 存储外设实测
- 按键事件
- 目标槽写入时掉电回退
- 风扇新镜像实测（PWM0 + fand 70/95/15）
- 开放 Wi-Fi 改为 WPA2/WPA3（配置项，非固件缺陷）
- 新镜像构建与刷机

## 10. 下一步

1. 风扇源码：已改 PWM0 + 3 档 + `fan`/`fand` 70/95/15；`tests/test-fan.sh` 通过；`verify.sh` 已同步；待构建验证。
2. Wi-Fi：驱动/固件/EEPROM 已核对；开放 AP 是配置项，按需设 WPA2/WPA3；5G 客户端用手机验证。
3. 网络/LED：LAN `eth1`/WAN `eth0`、PHY1/15、MAC 来源、LED 名称已核对；WAN 2.5G 对接待测。
4. USB：usb-storage/UAS/vfat/exfat/ntfs3/block-mount 已加入 configs；待构建和外设实测。
5. 发布：修正 `sha256sums`，只列已上传文件。
6. 双槽：串口/U-Boot 观察下做受控掉电回退测试。
7. 工程：修复 WSL（重启 Windows）；同步父仓 main；整理子仓提交；重新生成设备补丁。
8. 构建/刷机：完成以上源码修改后再构建；当前风扇问题在运行时无法通过 PWM0 pinmux 修复。

## 11. 证据与复现路径

- 官方镜像：`F:\Projects\OpenWRT\TR3600-R126-2.5.19-20260708-144409-sysupgrade.bin`
- 官方 rootfs：`F:\Projects\OpenWRT\.stock-root`（由 7z 从偏移 `0x5890a4` 的 SquashFS 解出）
- 官方风扇：`.stock-root/etc/config/fan`、`.stock-root/usr/bin/fand`、`.stock-root/etc/init.d/fan`
- 官方无线：`.stock-root/etc/uci-defaults/30_wlan`
- 官方网络/LED：`.stock-root/etc/board.d/02_network`、`.stock-root/etc/board.d/01_leds`、`.stock-root/etc/uci-defaults/99_oem`
- 官方升级：`.stock-root/lib/upgrade/platform.sh`
- 官方 overlay：`.stock-root/etc/init.d/recovery_overlay`
- 官方固件：`.stock-root/lib/firmware`
- 官方版本：`.stock-root/etc/openwrt_release`
- 我们的实时状态：SSH 到 `192.168.1.1` 读取 `/sys/class/thermal/thermal_zone0`、`/sys/class/thermal/cooling_device0`、`/sys/kernel/debug/pwm`、`/etc/config/fan`
- 我们的源码：`immortalwrt-tr3600/source/target/linux/mediatek/dts/mt7987b-cudy-tr3600-v1.dts`、`.../filogic/base-files/etc/init.d/fan`、`.../usr/bin/fand`
