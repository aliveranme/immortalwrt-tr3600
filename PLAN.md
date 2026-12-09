# TR3600 项目计划

更新：2026-12-09

## 0. 目标

在 `F:\Projects\OpenWRT\immortalwrt-tr3600` 维护一套可复现的 Cudy TR3600 v1
（BE3600，板号 R126，MT7987B）ImmortalWrt 固件：

- 上游 ImmortalWrt `openwrt-25.12` 作为源码底座，固定到具体提交。
- 设备支持（DTS、双槽升级、掉电回退、风扇分级温控、镜像规则）直接提交在源码分支上，
  构建时不再 `git apply` 补丁。
- Windows 是项目源仓库；WSL/Linux 只做构建验证，不把产物写回 Windows。
- GitHub Actions 用同一份源码完整构建、验收并发布 Release。
- 最终验收必须覆盖实机：双频 Wi-Fi、双槽升级、掉电回退、风扇曲线。

## 1. 架构决策

### D1 源码以内置 git 子仓（submodule）形式存在

- 子仓：`source/`，指向 `https://github.com/aliveranme/immortalwrt.git`。
- 分支：`tr3600`，基于固定提交 `4cf71fbc63611efdfb7f1bf78c2c2b741ea175ce`
  （`openwrt-25.12`）。
- 设备支持按逻辑拆成三个提交：
  1. `mediatek: add Cudy TR3600 v1 board support`
  2. `mediatek: add TR3600 dual-slot upgrade and shared overlay handling`
  3. `mediatek: add TR3600 fan control service`
- 父仓库只记录子仓的 gitlink（精确提交）。构建、CI、Release 都只读 `source/`，
  不再保存或应用设备补丁。
- 上游更新：在子仓里 `git fetch upstream && git merge upstream/openwrt-25.12`，
  解决冲突后提交并推送，再在父仓库提交新的 gitlink。

### D2 构建顺序

`feeds update/install` → 复制 `configs/tr3600.config` → `make defconfig` →
`make download`（带重试）→ `make`。feeds 必须在 defconfig 之前，否则 luci 等
feed 包的选择会被丢弃。

### D3 可复现性

- 上游提交：子仓 gitlink + `upstream.conf` 记录。
- feeds：`feeds.conf` 用 `^<commit>` 固定每个 feed 的提交，而不是跟随分支。
- 配置：`configs/tr3600.config` 是唯一配置片段。
- 产物：`scripts/verify.sh` 校验 DTB、脚本、包清单和 `sha256sums`。
- CI 只缓存 `source/dl`（源码包），不缓存 `build_dir`。

### D4 源码拉取与镜像

- 默认全部走官方 GitHub / OpenWrt 源。
- 本地中国网络可用 `FEEDS_MIRROR=https://ghfast.top/` 前缀镜像 feeds。
- `DL_DIR` 可指向已有下载缓存；CI 用 `actions/cache` 恢复/保存 `source/dl`。
- 注意：WSL 里 `http_proxy=127.0.0.1:7890` 会让 GitHub 大文件传输极慢；
  实测直连 clone luci 约 9 秒，走代理 15 分钟仍未完成。构建前应清掉代理
  或给 `github.com` 设 `NO_PROXY`。

### D5 不使用的方式

- 不再用 ImageBuilder profile（上游没有 `cudy_tr3600-v1`）。
- 不再在构建脚本里 `git apply` 设备补丁。
- 不使用 `git subtree`：子仓能保留完整上游历史，合并上游冲突更直接，
  也不会把上游历史塞进父仓库。

## 2. 目录

```
immortalwrt-tr3600/
├── .gitmodules
├── source/                     ImmortalWrt fork，分支 tr3600（子仓）
├── upstream.conf               上游/派生仓引用与基线提交
├── feeds.conf                  固定提交的 feeds
├── configs/tr3600.config       设备 defconfig 片段
├── scripts/
│   ├── build.sh                feeds → 配置 → defconfig → download → build
│   ├── verify.sh               产物验收
│   ├── source-sync.sh          合并上游到 tr3600
│   └── export-patch.sh         导出三个设备提交为可上游化补丁
├── .github/workflows/build.yml 完整源码构建 + Release
├── docs/                       硬件、验收、本地验证
└── PLAN.md
```

## 3. 阶段计划

| 阶段 | 内容 | 验收 | 状态 |
| --- | --- | --- | --- |
| P0 | 清理 WSL 残留 feeds 进程，确认基线 | 无残留进程；`immortalwrt-25.12` 快照文件完整 | 完成 |
| P1 | 建立 fork 与 `tr3600` 分支 | 三个提交推送成功，12 文件/791 行 | 完成 |
| P2 | 父仓库切换到子仓布局 | `.gitmodules`、gitlink、脚本、CI、文档更新 | 完成 |
| P2b | 测试迁移、官方参考内容与二轮审查 | `tests/run-all.sh` 通过；`vendor/` 有来源/哈希/差异说明；补回 02_network 与 05_set_preinit_iface | 完成 |
| P3 | WSL 完整构建 | `build.sh` 完成，`verify.sh` 通过 | 进行中 |
| P4 | GitHub Actions | 工作流成功，artifact 与 Release 可下载 | 进行中 |
| P5 | 实机验证 | 双槽、掉电回退、双频 Wi-Fi、风扇曲线 | 阻塞：设备已回原厂固件 |
| P6 | 上游化（可选） | 三个提交整理为可提交补丁 | 未开始 |

## 4. 实机验证清单（P5）

1. 记录 U-Boot 版本、当前槽位、`ubinfo -a`。
2. 从原厂中间固件刷入，确认首次启动进入 OpenWrt。
3. 2.4 GHz / 5 GHz 分别关联客户端，记录驱动与固件版本。
4. 连续两次 A/B 升级，确认槽位切换与 `rootfs_data` 配置保留。
5. 升级写入过程中断电，确认 U-Boot 回退到旧槽且配置不被污染。
6. 满载升温，记录 55/70/85 °C 各档 PWM 与噪声；静置观察 `step_wise` 不回零。
7. 记录每一步的镜像 SHA-256 和串口日志。

## 5. 风险

- 子仓是完整上游 fork，首次 clone 体积大；Windows 侧用
  `git submodule update --init --depth 1`，上游合并放到 WSL 完整克隆里做。
- feeds 固定提交后需要手动升级；每次升级必须重跑 `verify.sh`。
- GitHub Actions 首次构建无 `dl` 缓存，时间最长；后续命中缓存会明显缩短。
- 原厂 U-Boot 的 RAM FIT 启动方式仍未实机验证。

## 6. 待确认

- Release 标签命名：当前计划 `tr3600-<run_number>`。
- 是否把设备支持提交到 ImmortalWrt 上游。
- 实机恢复 OpenWrt 的时间窗口。
