# openwrt-action-ct3003 · ImmortalWrt mt798x 自用固件

自用的 ImmortalWrt（mt798x 分支）GitHub Actions 编译仓库，主设备为 **Cetron CT3003**，同时附带 360T7、RAX3000M 的编译流水线。固件默认只有 IPv4、默认主题 Argon、代理统一用 **Nikki**（Mihomo 内核 + LuCI，nftables TPROXY/TUN），成品发布在本仓库 [Releases](../../releases)。

> 已移除 24.10 支线（`padavanonly/immortalwrt-mt798x-24.10`，含原 ASR3000 流水线），本仓库现在只编译 **25.12**（`chasey-dev/immortalwrt-mt798x-rebase`，Linux 6.12 · GCC 14.3 · apk）。

## CT3003 固件概览

| 项目 | 说明 |
| --- | --- |
| 设备名称 | **Cetron CT3003**（MT7981 平台），编译目标 `CONFIG_TARGET_mediatek_filogic_DEVICE_cetron_ct3003-ubootmod` |
| 固件分支 | `chasey-dev/immortalwrt-mt798x-rebase` @ `25.12`，Linux 6.12 · GCC 14.3 · **apk** |
| 配置文件 | `config/ct3003-25.12.config` |
| 默认管理地址 | **192.168.10.1**，用户名 `root`，默认**空密码**（首次登录请立即设置） |
| 默认主题 | **Argon**（`jerrykuku/luci-theme-argon` + `luci-app-argon-config`）；`luci-theme-bootstrap` 也在固件内，可后台切换 |
| 默认网络 | 仅 IPv4：删 `wan6`、关 RA/DHCPv6、DNS 过滤 A/AAAA、`odhcpd` 不自启 |
| 主机名 | `ImmortalWrt`（改 hostname 的 sed 已注释） |
| 镜像 | 仅 squashfs（`CONFIG_TARGET_ROOTFS_SQUASHFS=y`，rootfs 分区 160 MB），`sysupgrade` 升级 |

> 产物是 `-ubootmod` 目标，走 U-Boot mod 分区布局，**与原厂 stock 分区固件不通用**；刷机前请先确认设备已处于 ubootmod 布局。

## 编译流水线

| Workflow | 源码 | 分支 | 配置文件 | 设备 target | 包管理 |
| --- | --- | --- | --- | --- | --- |
| `ct3003 25.12` | chasey-dev/immortalwrt-mt798x-rebase | `25.12` | `config/ct3003-25.12.config` | `cetron_ct3003-ubootmod` | apk |
| `360t7 25.12` | chasey-dev/immortalwrt-mt798x-rebase | `25.12` | `config/360t7-25.12.config` | `qihoo_360t7` | apk |
| `rax3000m 25.12` | chasey-dev/immortalwrt-mt798x-rebase | `25.12` | `config/rax3000m-25.12.config` | `cmcc_rax3000m` | apk |
| `Update Checker` | chasey-dev/immortalwrt-mt798x-rebase | `25.12` | — | 比对上游 commit 后 `repository_dispatch`（定时任务已注释，需手动运行） | — |

三条编译流水线共用 `sh/diy-part1.sh` 添加插件源、`sh/diy-part21.sh` 做定制。

> RAX3000M 的刷机 / CPU 超频 BL2 实操（含 md5 校验、分区校验、频率验证与回滚）见
> [`docs/RAX3000M-BL2超频刷写记录.md`](docs/RAX3000M-BL2超频刷写记录.md)。
>
> 历史记录（honk 时代，替换为 Nikki 后仅作留档）：honk 内核调优（ftrace / `sch_fq` + BBR）刷机验证与 TikTok 分流 `domain++` 修复见
> [`docs/honk内核调优刷机与TikTok分流修复.md`](docs/honk内核调优刷机与TikTok分流修复.md)；
> 接入与自编核心分别见 `docs/honk接入与三机型构建记录.md`、`docs/honk自编核心构建.md`。

**内置跑分工具**：固件已带 `/usr/bin/coremark`（静态 aarch64 二进制，三个机型通用），
开机后直接 `coremark` 即可跑 CoreMark 1.0（默认 110000 次迭代约 20 秒）。
超频到 1.6GHz 的 RAX3000M 实测单核 5377~5383 分、双核合计约 10759 分；1.3GHz 参考值 4300~4400。

## 已集成插件

**代理 / 分流**

- `sh/diy-part1.sh` 加入 `nikkinikki-org/OpenWrt-nikki` 源；`sh/diy-part21.sh` 选装 `mihomo-meta`（Mihomo 稳定内核，排掉 `mihomo-alpha`）+ `nikki` + `luci-app-nikki` + `luci-i18n-nikki-zh-cn`，另加 `kmod-sched`（提供 `sch_fq`，配合 BBR）；Passwall2 / xray-core / sing-box 已移除，OpenClash 显式关闭
- Nikki 走 nftables TPROXY + TUN，内核依赖（`kmod-nft-tproxy`、`kmod-nft-socket`、`kmod-tun`、`kmod-dummy`、`kmod-inet-diag`）全部由包依赖自动带入，**不再需要 honk 时代的 BTF / ftrace 内核改造**，也就去掉了 `KERNEL_DEBUG_INFO_BTF`、`FUNCTION_TRACER`、`DYNAMIC_FTRACE`、`KPROBES`、`BPF_EVENTS` 这几个开关

**主题**

- `luci-theme-argon` + `luci-app-argon-config`（默认）、`luci-theme-bootstrap`

**网络 / 路由增强**

- `luci-app-turboacc-mtk`（MTK 硬件加速）、`luci-app-eqos-mtk`（MTK 限速）、`luci-app-mtwifi-cfg`（MTK WiFi 配置）
- `luci-app-upnp` + `miniupnpd-nftables`
- `knot-resolver`（dnstap）DNS 组件

**无线漫游与 Mesh**

- `dawn` + `luci-app-dawn` + 中文语言包：提供 802.11k/v/r 多 AP 漫游，配置通过 `umdns` 发现同网段节点
- `wpad-mesh-openssl`：提供 802.11s Mesh 所需的 hostapd/wpa_supplicant 功能
- `mesh11sd`：自动维护 802.11s Mesh 配置与节点连接

> Dawn 负责多个 AP 之间的终端漫游，802.11s Mesh 负责无线回程，二者是不同功能。CT3003 使用 MTK `mt_wifi` 驱动；如果刷入后 LuCI 里仍不显示 Mesh 模式，说明该闭源驱动没有提供对应的 cfg80211 Mesh 接口，此时可使用网线回程配合 Dawn 漫游，或改用支持 `mt76` 的构建。

**家庭场景工具（三套 config 统一启用）**

| 插件 | 作用 | 说明 |
| --- | --- | --- |
| `luci-app-ddns` + `ddns-scripts` | 动态域名 | 宽带无固定公网 IP 时远程回家的前提 |
| `luci-app-wol` + `etherwake` | 网络唤醒 | 远程开启 NAS 或台式机 |
| `luci-proto-wireguard` + `kmod-wireguard` + `wireguard-tools` | WireGuard 远程接入 | |
| `luci-app-commands` | 网页执行命令 | 调试与脚本入口 |
| `luci-app-nlbwmon` + `nlbwmon` | 按设备统计流量 | |
| `luci-app-upnp` + `miniupnpd-nftables` | UPnP / NAT-PMP 端口映射 | |

以上插件均带 `luci-i18n-*-zh-cn` 中文语言包（i18n 符号依赖父包可见，故以显式 `CONFIG_PACKAGE_luci-i18n-*-zh-cn=y` 写入）。

> 未加 `luci-app-sqm`：本仓库用 MTK 的 `luci-app-eqos-mtk` 做限速，SQM 与它都改写 `tc` 规则，两套同时启用会互相覆盖、效果不稳定。确实需要 cake 算法压制缓冲膨胀时，先关 eQoS 再单独启用 SQM。

**运维 / 调试**

- `zram-swap`、`ethtool`、`tcpdump`、`iw`、`ubi-utils`、`uboot-envtools`
- 三套均带 `bash`、`nano`、`htop`、`unzip`、`curl`

**引导 / 固件工具**

- `u-boot-mt7981_cetron_ct3003`、`trusted-firmware-a-mt7981-*`、`fitblk`、`fit-check-sign`

> 配置里 `luci-app-passwall_INCLUDE_*` 这几项是上游模板残留，`luci-app-passwall` 主体包并未启用，不必按它判断固件里有 Passwall（实际装的是 Nikki）。

## 定制点

均由 `sh/diy-part21.sh` 完成：

| 项目 | 内容 |
| --- | --- |
| 默认 IP | `192.168.1.1` → `192.168.10.1` |
| 代理 | 关闭 `luci-app-openclash`；移除 Passwall2 / xray-core / sing-box，改用 Nikki（Mihomo 内核，nftables TPROXY/TUN） |
| 附加 | 不装 AdGuardHome（clone 已去掉，config 里两个包都是 not set） |

默认主题的两处 `sed`（替换 `feeds/luci/collections/luci/Makefile` 里的 bootstrap）都是注释状态，Argon 实际由主题包自带的 `root/etc/uci-defaults/30_luci-theme-argon` 在首启写入 `luci.main.mediaurlbase=/luci-static/argon` 生效。

`diy-part21.sh` 还会注入一份首启脚本，把固件锁成纯 IPv4：

```sh
#!/bin/sh
uci -q delete network.wan6
uci -q commit network
uci -q set dhcp.lan.ra='disabled'
uci -q set dhcp.lan.dhcpv6='disabled'
uci -q set dhcp.lan.dnsmasq.filter_aaaa='1'
uci -q set dhcp.lan.dnsmasq.filter_a='1'
uci -q commit dhcp
/etc/init.d/odhcpd disable 2>/dev/null
exit 0
```

改默认 IP 时注意上游基线：25.12 上游 LAN 是 `192.168.1.1`，sed 目标写错会静默失效。

## MT7981 CPU 超频 1.6GHz（BL2）

> ⚠️ **刷 BL2 有变砖风险，刷之前必须备好 TTL 串口线并确认 `mtk_uartboot` 能救砖。超频会增加功耗与发热，稳定性因机而异，自行承担风险。**

MT7981 在 OpenWrt 下没有 `cpufreq`/DVFS，CPU 频率由 BL2（preloader）在启动时一次性写入 ARMPLL，内核只是跟着跑。所以要超频**必须改 TF-A 的 `pll.c`**，改设备树或内核都无效。

本仓库三台设备（CT3003 / 360T7 / RAX3000M）的流水线都已集成该补丁（`sh/patches/9999-mt7981-armpll-1600mhz.patch`），各由自己 workflow 的 `MT7981_OC: "1"` 开关控制；`mt798x` 流水线未开，不受影响。选 1.6GHz 是因为它是社区验证最稳的档位（1.7GHz 可用但 1.76GHz 无线高负载会重启，1.8GHz 开机死机）。

### 三设备速查（**BL2 绝对不能混刷**）

| 设备 | 内存/BL2 变体 | Release preloader | Release FIP | 救砖 payload |
| --- | --- | --- | --- | --- |
| **CT3003** | DDR3 `spim-nand-ddr3-1866` | `...-preloader.bin` | `...-bl31-uboot.fip` | `mt7981-ddr3-bl2.bin` |
| **360T7** | DDR3 `spim-nand-ddr3-1866` | `...-preloader.bin` | `...-bl31-uboot.fip` | `mt7981-ddr3-bl2.bin` |
| **RAX3000M** | DDR4，NAND `spim-nand-ddr4` / eMMC `emmc-ddr4` | `...-nand-preloader.bin` / `...-emmc-preloader.bin` | `...-nand-bl31-uboot.fip` / `...-emmc-bl31-uboot.fip` | `mt7981-ddr4-bl2.bin` |

> ⚠️ **CT3003 和 360T7 虽然同为 DDR3、preloader 变体相同，FIP 仍是与各自机型绑定的（`mt7981-bl31-uboot cetron_ct3003` / `qihoo_360t7`），不可互换。** RAX3000M 是 DDR4，且 NAND/eMMC 两套布局完全不同——刷错变体必砖。

**频率计算**（40MHz 参考时钟）：

```
f_cpu = 40MHz × PCW / 2^POSDIV ,  PCW = f_MHz × 2^25 / 40
原厂 1.3GHz : PCW = 0x82000000 , POSDIV = /2
超频 1.6GHz : PCW = 0x50000000 , POSDIV = /1   (1600 × 2^25 / 40 = 1342177280 = 0x50000000)
```

`ARMPLL_CON0` 的 POSDIV 字段（bit 4~6）**必须先清零再置 /1**（`mmio_clrsetbits_32(..., 0x70, 0x104)`）：它的复位值是 /2，只 OR `0x104` 会让 CPU 跑在半频，这就是社区早期版本"v1 半速"bug 的原因。

**编译产物**：Release 中与固件一起提供引导相关文件——`*-preloader.bin`（超频 BL2，刷到 `BL2` 分区）和 `*-bl31-uboot.fip`（原厂 FIP，救砖时启动临时 U-Boot 用）。`sysupgrade.itb` 只更新固件分区，**不会**动 BL2/FIP，所以超频必须单独刷 preloader。

### 刷入步骤（系统能正常进）

通用前提：能进系统、有 root shell。**先备份，再刷入**：

```sh
# 1. 备份原厂 BL2 和关键分区（救砖要用，务必在刷之前做）
cat /proc/mtd                          # 先看分区表，确认 BL2/FIP/Factory 的实际 mtd 号
dd if=/dev/mtd0 of=/tmp/bl2-backup.bin
sha256sum /tmp/bl2-backup.bin
# 存好校验值。别只留在路由器 /tmp（重启会丢），要传到电脑上。
# 在电脑上另开一个终端执行（把 IP 换成路由器地址）：
#   scp -O root@192.168.10.1:/tmp/bl2-backup.bin ~/bl2-backup.bin
# 注意 -O（大写 O）必须加：macOS 自带 OpenSSH 9+ 的 scp 默认走 SFTP，
# 而 OpenWrt 的 busybox 没有 sftp-server，不加会报
# "ash: /usr/libexec/sftp-server: not found / scp: Connection closed"。

# 2. 刷入超频 BL2（文件名/分区名按机型选，见下方各节）
apk add kmod-mtd-rw && insmod mtd-rw i_want_a_brick=1
mtd write /tmp/<对应机型的-preloader.bin> BL2
mtd verify /tmp/<对应机型的-preloader.bin> BL2

# 3. verify 无报错后重启
reboot
```

#### CT3003（ubootmod 布局，DDR3）

Release 文件：`openwrt-mediatek-filogic-cetron_ct3003-ubootmod-preloader.bin`

| 偏移 | 大小 | 分区 | 说明 |
| --- | --- | --- | --- |
| `0x000000` | 0x100000 | `BL2` | preloader（超频版刷这里） |
| `0x100000` | 0x080000 | `u-boot-env` | U-Boot 环境变量 |
| `0x180000` | 0x100000 | `art` | 无线校准数据，只读 |
| `0x280000` | 0x100000 | `Factory` | 出厂信息（含 MAC），**别动** |
| `0x380000` | 0x200000 | `FIP` | BL31 + U-Boot |
| `0x580000` | 0x7a80000 | `ubi` | 固件 sysupgrade 刷这里 |

```sh
dd if=/dev/mtd3 of=/tmp/factory-backup.bin   # Factory 含 MAC，一起存
mtd write /tmp/openwrt-mediatek-filogic-cetron_ct3003-ubootmod-preloader.bin BL2
mtd verify /tmp/openwrt-mediatek-filogic-cetron_ct3003-ubootmod-preloader.bin BL2
```

#### 360T7（stock 布局，DDR3）

Release 文件：`openwrt-mediatek-filogic-qihoo_360t7-preloader.bin`

| 偏移 | 大小 | 分区 | 说明 |
| --- | --- | --- | --- |
| `0x000000` | 0x100000 | `BL2` | preloader（超频版刷这里） |
| `0x100000` | 0x080000 | `u-boot-env` | U-Boot 环境变量 |
| `0x180000` | 0x100000 | `Factory` | 出厂信息（含 MAC），**别动** |
| `0x380000` | 0x200000 | `fip` | BL31 + U-Boot（小写，与 CT3003 不同） |
| `0x580000` | — | `ubi` | 固件分区 |
| `0x7180000` | — | `config` / `factory` / `log` | 尾部 NMBM 区，**别动** |

```sh
dd if=/dev/mtd2 of=/tmp/factory-backup.bin   # Factory 含 MAC，一起存
mtd write /tmp/openwrt-mediatek-filogic-qihoo_360t7-preloader.bin BL2
mtd verify /tmp/openwrt-mediatek-filogic-qihoo_360t7-preloader.bin BL2
```

#### RAX3000M（DDR4，NAND / eMMC 二选一）

Release 有**两套** preloader/FIP，按你的机型选，**绝不能混用**：

| 机型 | preloader | FIP | 变体 |
| --- | --- | --- | --- |
| NAND 版 | `...-nand-preloader.bin` | `...-nand-bl31-uboot.fip` | `spim-nand-ddr4` |
| eMMC 版 | `...-emmc-preloader.bin` | `...-emmc-bl31-uboot.fip` | `emmc-ddr4` |

**NAND 版**：BL2 在 `BL2` 分区（`/proc/mtd` 确认 mtd 号），用 `mtd write ... BL2` 刷 `*-nand-preloader.bin`，步骤同上。

**eMMC 版**：BL2 存在 eMMC 的 **boot 硬件分区**（`/dev/mmcblk0boot0`，不是 mtd）。只刷 BL2 换超频版时按 OpenWrt 官方流程，**先清零再写**（boot 区默认只读，要关 `force_ro`）：

```sh
# eMMC 版：只刷超频 BL2，不动 GPT/FIP
echo 0 > /sys/block/mmcblk0boot0/force_ro
dd if=/dev/zero of=/dev/mmcblk0boot0 bs=512 count=8192 conv=fsync
dd if=/tmp/openwrt-mediatek-filogic-cmcc_rax3000m-emmc-preloader.bin of=/dev/mmcblk0boot0 bs=512 conv=fsync
echo 1 > /sys/block/mmcblk0boot0/force_ro
reboot
```

备份 eMMC 原厂 BL2 用 `dd if=/dev/mmcblk0boot0 of=/tmp/bl2-backup.bin bs=512 count=8192`（关 `force_ro` 后）。完整重装 GPT/FIP 的流程见 [OpenWrt RAX3000M Wiki](https://openwrt.org/toh/cmcc/rax3000m)。

> ⚠️ eMMC 的 `mmcblk0boot0` 写错会直接砖且**无法用 NAND 的 `mtd write` 救**，务必确认设备是 eMMC 版再操作。区分方法：机身标签 `CH EC CMIIT ID: xxxx` 是 eMMC 版，`CH CMIIT ID: xxxx` 是 NAND 版；或进系统看有没有 `/dev/mmcblk0boot0`。

### 救砖说明（刷坏 BL2 / 无法开机）

BL2 坏掉时 CPU 连 U-Boot 都起不来，网口/TFTP 全部无效，**只能靠 BootROM 的 UART 下载模式**。准备：USB-TTL 串口线（3.3V）、`mtk_uartboot` 工具、Release 里**对应机型**的 `*-bl31-uboot.fip`、以及你备份的 `bl2-backup.bin`。

**RAM payload 按内存类型选**：CT3003 / 360T7（DDR3）用 `mt7981-ddr3-bl2.bin`，RAX3000M（DDR4）用 `mt7981-ddr4-bl2.bin`。下面命令以 CT3003 为例，另两台只需替换 `-p` 的 payload 和 `-f` 的 FIP 文件名。

**1. 接线**（路由器断电操作）：

| USB-TTL | 路由器 TTL |
| --- | --- |
| TX | RX |
| RX | TX |
| GND | GND |
| VCC | **不接**（路由器自己供电） |

**2. 用 `mtk_uartboot` 临时启动 U-Boot**（不写 flash，只是让 CPU 先跑起来）：

> **下面两段二选一**：看 USB-TTL 线插在哪台电脑上，就在那台执行对应那段（与路由器无关，救砖时它还没起来）。工具下载：https://github.com/981213/mtk_uartboot/releases —— Mac 选 `aarch64-apple-darwin`（Apple Silicon）或 `x86_64-apple-darwin`（Intel），Windows 选 `x86_64-pc-windows`，Linux 选 `x86_64-unknown-linux`。`-p` 的 `mt7981-ddr3-bl2.bin` 是工具包/教程附带的 RAM 运行版 BL2（不是本仓库编译的超频 preloader）。

**Linux / macOS**（Mac 把串口名换成自己的，见下方说明）：

```sh
# CT3003（DDR3）：-p 用 mt7981-ddr3-bl2.bin，-f 用 CT3003 的 FIP
sudo ./mtk_uartboot -s /dev/ttyUSB0 \
  -p ./mt7981/mt7981-ddr3-bl2.bin \
  -a -f ./openwrt-mediatek-filogic-cetron_ct3003-ubootmod-bl31-uboot.fip \
  --brom-load-baudrate 115200 --bl2-load-baudrate 115200

# 360T7（DDR3）：只换 FIP 文件名
#   -f ./openwrt-mediatek-filogic-qihoo_360t7-bl31-uboot.fip
# RAX3000M（DDR4）：payload 与 FIP 都换，且按 NAND/eMMC 选
#   -p ./mt7981/mt7981-ddr4-bl2.bin
#   -f ./openwrt-mediatek-filogic-cmcc_rax3000m-nand-bl31-uboot.fip   # 或 -emmc-bl31-uboot.fip
```

- Linux 串口一般是 `/dev/ttyUSB0`；**macOS 是 `/dev/cu.usbserial-xxxx` 或 `/dev/cu.usbmodemxxxx`**——插上 TTL 线后执行 `ls /dev/cu.*`，新出现的那个就是。Mac 上 `sudo` 照常保留。

**Windows**（`COM4` 换成设备管理器里看到的实际串口号，先确认无其他程序占用）：

```powershell
.\mtk_uartboot.exe -s COM4 -p .\mt7981\mt7981-ddr3-bl2.bin -a `
  -f .\openwrt-mediatek-filogic-cetron_ct3003-ubootmod-bl31-uboot.fip `
  --brom-load-baudrate 115200 --bl2-load-baudrate 115200
# 另两台同样替换 -p 的 payload（DDR3/DDR4）和 -f 的 FIP 文件名
```

出现 `Handshake...` 后**再给路由器通电**；看到 `Received FIP` 说明临时 U-Boot 已加载。

> ⚠️ **波特率**：上面 `115200` 是通用保守值。但 **macOS + 某些 USB-TTL 芯片（如 CP2102）在 115200 下有已知 bug**——payload 传完等校验时会超时（项目 issue #25）。Mac 上若卡在 `TimedOut`，把两个 baudrate 都提到 `460800` / `921600` 再试；Windows/Linux 通常 115200 没问题。

**3. 进 U-Boot 菜单刷回 BL2**：

立刻打开串口工具（115200 8N1），按 `Ctrl+C` 打断自动启动，进入 Boot Menu；选 **Upgrade ATF BL2**，通过 TFTP 传入 `bl2-backup.bin` 写回 `BL2` 分区。或在 U-Boot 命令行直接写：

```
# 电脑网卡设 192.168.1.2，开 TFTP 服务，把 bl2-backup.bin 放进 TFTP 目录
MT7981> tftpboot 0x46000000 bl2-backup.bin
MT7981> nand erase 0x0 0x100000
MT7981> nand write 0x46000000 0x0 0x100000
```

断电重启，串口应能正常输出 BL2 → U-Boot → 内核的完整启动日志，即救砖成功。若连 `mtk_uartboot` 都握不上手，检查 TX/RX 是否接反、串口号是否正确、通电时机是否晚于 `Handshake...`。

### 验证与回退

- 开机看串口日志应出现 BL2 初始化信息；进系统后用 `coremark` 跑分，1.3GHz 原厂约 4400 分，1.6GHz 约 5400 分。
- 若不稳定（死机/无线高负载重启），把对应 workflow（如 `ct3003-25.12.yml`）里 `MT7981_OC` 改为 `0` 重新编译，用同样的写入方式刷回原厂 BL2；或直接用事先备份的 `/tmp/bl2-backup.bin` 恢复。
- 想再向上试可改 patch 里的 `ARMPLL_CON1`：`0x52800000` = 1.65GHz、`0x55000000` = 1.7GHz（POSDIV 同为 /1）。超过 1.7GHz 需动 CPU 供电电阻，不建议。

## 目录结构

```
.github/workflows/   ct3003-25.12.yml / 360t7-25.12.yml / rax3000m-25.12.yml / update-checker.yml
config/              三套 25.12 .config（设备 target 与插件清单都在这里）
sh/                  diy-part1.sh（插件源）/ diy-part21.sh（25.12 定制）
sh/patches/          9999-mt7981-armpll-1600mhz.patch（三台 MT7981 设备共用的 1.6GHz BL2 补丁）
```

## 使用方法

1. Fork 仓库（或直接在本仓库操作，workflow 带 owner/sender 校验，只有仓库所有者能触发）。
2. 进入 **Actions**，选对应 workflow → **Run workflow**。
3. 编译完成后在 **Releases** 下载 `*squashfs-sysupgrade.bin`（或对应 `.itb`），按设备 U-Boot 刷入，勿跨分区布局刷。
4. **（可选超频）** 如需 1.6GHz 超频，再下载 Release 里**对应机型**的 `*-preloader.bin` 单独刷入——`sysupgrade` 不含 BL2，不刷这一步 CPU 仍是原厂 1.3GHz。**三台设备的 BL2 不可混刷**（RAX3000M 是 DDR4 且分 NAND/eMMC）。完整步骤、备份、分区表与救砖见 [MT7981 CPU 超频 1.6GHz（BL2）](#mt7981-cpu-超频-16ghzbl2)。

> 自用固件，配置与插件组合按本人设备定制；换设备或换上游分支前，请同步核对 `config/*.config` 里的 `CONFIG_TARGET_*DEVICE_*` 与 DIY 脚本里的 IP/主题/插件段。
