# honk 接入与三机型构建记录

> 记录时间：2026-12-05（本地 CST）。仓库：`ywgf88/openwrt-action-ct3003`（MT7981 三机型，源 `chasey-dev/immortalwrt-mt798x-rebase` 25.12）。

## 1. 目标与决策

需求是"去掉 passwall2，改成加 kenzok8/openwrt-honk（eBPF 透明代理）"，并且体积、空间要能撑住。

决策链：

1. 先做可行性分析（体积、内核前置条件、feeds 冲突）→ 结论：空间够，增量约 +14 MB，但必须打开内核 BTF。
2. 只保留一份 Geo 数据源：passwall_packages 继续提供 `v2ray-geoip` / `v2ray-geosite`，honk 复用同一份 `/usr/share/v2ray`，增量按 0 计。
3. 不加官方要求的 `kenzok8/small` feed，因为它和 passwall_packages 提供同名包，两份源会冲突。
4. 三个机型（RAX3000M / CT3003 / 360T7）都推，共用一套脚本，只换 config 文件。

## 2. 关键体积数据

| 项目 | 数值 |
| --- | --- |
| honk 核心 apk（aarch64_cortex-a53） | 12.17 MB（`v2026.12.04.3`，2026-12-04 16:42 发布） |
| luci-app-honk apk | 1.45 MB |
| 核心归档解压后 | 28,129,280 B（26.8 MiB），7-Zip LZMA2 `-mx=9` 后 8.17 MB |
| 依赖（ip-full / sqlite3-cli / coreutils-stat / jshn / usign / ca-bundle） | ≈ 1.2 MB |
| kmods（sched-core / sched-bpf / veth / nft-queue） | ≈ 0.3 MB |
| BTF 内核增量 | ≈ 2.5~4 MB |
| 估算合计 | ≈ +14 MB |

分区余量（MT7981 三机型 ubi 均 114~127 MiB）与实际产物体积见第 5 节。

## 3. 代码改动

### 3.1 `sh/diy-part1.sh`（commit `b475465`）

- 删除 `passwall2` 应用 feed。
- 保留 `passwall_packages` feed，注释写明"只用它提供 geo 数据"。
- 新增 `honk` feed：`https://github.com/kenzok8/openwrt-honk.git`。

### 3.2 `sh/diy-part21.sh`（commit `b475465`）

把原来的"启用 passwall2 + xray-core + sing-box"整块替换为：

```sh
# CONFIG_PACKAGE_luci-app-passwall2 is not set
# CONFIG_PACKAGE_luci-i18n-passwall2-zh-cn is not set
# CONFIG_PACKAGE_xray-core is not set
# CONFIG_PACKAGE_sing-box is not set
CONFIG_PACKAGE_honk=y
CONFIG_PACKAGE_luci-app-honk=y
CONFIG_PACKAGE_v2ray-geoip=y
CONFIG_PACKAGE_v2ray-geosite=y
CONFIG_KERNEL_DEBUG_INFO_BTF=y
```

并加断言：

```sh
if ! grep -q '^CONFIG_PACKAGE_honk=y' .config; then
  echo "ERROR: honk 未进入 .config，检查 honk feed 是否添加成功" >&2
  exit 1
fi
```

同时把 v1 段的标题/注释/echo 文案从"仅保留 passwall2"改成"统一移除 passwall(v1)"。

### 3.3 AdGuardHome 清理（commit `820b587`）

检查发现四份 config 里 `luci-app-adguardhome` 与 `adguardhome` 全是 `is not set`，插件从未进过固件；唯一残留是 `diy-part21.sh` 里一行无条件 `git clone sirpdboy/luci-app-adguardhome`，纯空转。已删除该行并同步 README 定制点表格。

## 4. 内核前置条件核查（源码侧）

| 项 | 结论 |
| --- | --- |
| 内核版本 | `target/linux/mediatek/Makefile` 为 `KERNEL_PATCHVER:=6.12`，满足 honk 稳定版要求 |
| `KERNEL_DEBUG_INFO_BTF` / `_MODULES` / `MODULE_ALLOW_BTF_MISMATCH` | `config/Config-kernel.in` 中均存在 |
| `BPF` / `BPF_JIT` / `BPF_JIT_DEFAULT_ON` / `BPF_SYSCALL` | `target/linux/generic/config-6.12` 默认已 y |
| `NF_TABLES_*` / `NET_SCHED` | generic config 默认已 y |
| `NET_CLS_ACT` / `NET_SCH_INGRESS` | 由 `KernelPackage/sched-core` 带出 |
| `NET_CLS_BPF` | 由 `KernelPackage/sched-bpf` 带出 |
| `NET_XGRESS` | 源码中未查到显式项，需上机 `grep CONFIG_NET_XGRESS /proc/config.gz` 确认 |
| pahole | `tools/dwarves` 在树内，BTF 可编 |

## 5. 构建结果

| 机型 | run | 结论 | sysupgrade 体积 | 对照（r8/上版） |
| --- | --- | --- | --- | --- |
| RAX3000M | 47452505243 | success | **35.8 MB** | 52.3 MB（-16.5 MB） |
| CT3003 | 47467288512 | success | **35.7 MB** | 52.2 MB |
| 360T7 | 47475777330 | 编译中 | — | 52.2 MB |

RAX3000M 的 `initramfs-recovery.itb` 也从 41.1 MB 降到 30.9 MB。release tag：`rax3000m-25.12-2026.12.05-r9`、`ct3003-25.12-2026.12.05`。

日志证据（RAX3000M）：

```
Updating feed 'honk' from 'https://github.com/kenzok8/openwrt-honk.git'
Collecting package info: feeds/honk/honk
Collecting package info: feeds/honk/luci-app-honk
Installing package 'honk' from honk
Installing package 'luci-app-honk' from honk
已移除 passwall2 / xray-core / sing-box，改为 honk + BTF 内核
 make[3] -C feeds/honk/honk compile        (01:32 → 01:42 UTC)
 make[3] -C feeds/honk/luci-app-honk compile
```

无 `unmet` / `kernel_requirements` / `No space left`。编译从 00:20 UTC 到 03:03 UTC，约 2 小时 43 分（BTF 让内核带调试信息重编 + 自编 pahole，比 40~60 分钟的常规耗时明显变长）。

## 6. 超频决策

- 仓库里 `MT7981_OC: "1"` 对 rax3000m / ct3003 / 360t7 三条流水线均开启，补丁 `sh/patches/9999-mt7981-armpll-1600mhz.patch` 只改 BL2 的 ARMPLL（`0x50000000`，POSDIV=/1），同时把 DTS 里 bl2 分区的 `read-only` 去掉，使系统内可 `mtd write`。
- sysupgrade 不更新 BL2，所以"超频"和"刷系统"是两件独立的事；release 里的 `preloader.bin` 才是 1.6 GHz 的 BL2。
- 结论（用户确认）：**先不超频**。CT3003 只刷 35.7 MB 的 sysupgrade，`preloader.bin` 不写。理由：写 BL2 是唯一可能变砖的操作，收益只在 CPU 密集型代理路径；先用 1.3 GHz 跑 CoreMark 和 honk 实测，若单核打满再补写。

## 7. CT3003 现场调试进展

已确认：

- `192.168.10.1` 可达，ICMP 正常（1~3 ms），22 与 80 端口均开放。
- 本机同网段地址：`192.168.10.100`、`192.168.10.213`。
- SSH 首次连接报 **host key 变更**（`SHA256:LGkJd1uyb/M17L4Ero1aHEj5n5/SbZD6jKnikqMhR0o`），属新刷固件重生成密钥的正常现象，原缓存的是 RAX3000M 的键。

未完成（被中断，需重跑）：

- 接受新 hostkey 后取回 `uname -r` / `/sys/kernel/btf/vmlinux` / `lsmod` / `honk --version` / `uci show honk` / `nft list ruleset | grep -c honk`。

## 8. 关键风险：订阅协议与 honk 的兼容性

用户订阅（`clash-verge.yaml`，182 KB，4873 行）结构：

- `proxies`：**30 个节点，全部 `type: anytls`**（香港 ×6、日本 ×4、新加坡 ×3、美国 ×6、台湾 ×1、韩国 ×2、印度/泰国/越南/悉尼/迪拜/伦敦 ×2/土耳其 各 1）。
- `proxy-groups`：22 个组，含 select。
- `rules` 若干；`mixed-port: 7897`、`redir-port: 7892`、`tun` 段、`dns` 段均为 Clash/Mihomo 格式。

风险点：honk 是 dae 风格的 Rust 核心，出站协议支持面窄于 xray/sing-box；**AnyTLS 是 mihomo 系较新的协议，dae/honk 是否支持需实机验证**。若不支持，这套订阅无法直接喂给 honk，届时只有两条路：

1. honk 仅做分流/直连，代理交给旁路（不现实，等于没代理）；
2. 回退到支持 AnyTLS 的内核（sing-box 1.11+ 有 anytls 出站；xray 不支持）。

验证方法（刷完 CT3003 后）：

```
honk --version
honk --help | grep -i -E "anytls|protocol|outbound"
ls /etc/config/honk; uci show honk
```

若 honk 侧无 anytls，考虑改回 sing-box 方案，或让 honk 只处理直连分流、代理仍用 sing-box（两者会在 tproxy 层冲突，需二选一）。

## 9. 待办清单

- [ ] CT3003 刷机后取回 BTF/模块/honk 状态，确认 `CONFIG_KERNEL_DEBUG_INFO_BTF` 真生效
- [ ] 验证 honk 是否支持 anytls；不支持则改方案
- [ ] 三机型实测 CoreMark（1.3 GHz 基线 ~4300，1.6 GHz ~5377）
- [ ] 360T7 构建收尾并核对体积
- [ ] README 体积/结论表更新
## 相关文档

- [honk 分流配置与节点命名](./honk分流配置与节点命名.md) —— 订阅落地、节点键命名、OpenAI/Claude/TikTok/YouTube 四条分流的最终配置与验证结果。
