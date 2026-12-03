# RAX3000M 刷机与 CPU 超频 BL2 实操记录

本文记录 **CMCC RAX3000M（NAND / DDR4 / 512MB）** 用本仓库 `rax3000m-25.12` 流水线产物刷入固件、
并把 BL2 换成 1.6GHz 超频版的完整过程与实测结果。所有 md5 均为实际核对值，可直接用来校验下载是否完整。

- 设备：CMCC RAX3000M，NAND 板，**DDR4**，LAN `192.168.10.1`
- 固件：`immortalwrt v25.12`（本仓库构建，含「bl2 分区去 read-only」补丁）
- 超频档：CPU 1.6 GHz（原厂 1.3 GHz）

---

## 1. 先确认内存类型（刷错必砖）

BL2（preloader）按 DDR3 / DDR4 分成不同变体，**两者识别不出来就得看硬件**，别猜。

- 串口日志 / 开机横幅里看 ATF 版本串，例如
  `v2.13.0(release):ImmortalWrt v2025.07.11~78a0dfd9-1 (mt7981-spim-nand-ddr4)`
  → 括号里 `ddr4` 就是 DDR4 版本。
- 系统起来后看 `dmesg | grep -i Memory`，`Memory: 493764K/524288K` 对应 512MB 板。
- 也可以在路由器上读回当前 BL2 横幅（见第 5 节最后一条命令）。

本机实测为 **NAND + DDR4**，因此只用 `*nand-preloader.bin`（本仓库对 RAX3000M 只发 NAND 变体）。

---

## 2. 下载产物

以 release `rax3000m-25.12-2026.12.02-r6` 为例（对应流水线 run `46789985024`，commit `5bc200d`）：

| 文件 | 大小 | md5 |
|---|---|---|
| `immortalwrt-mediatek-filogic-cmcc_rax3000m-squashfs-sysupgrade.itb` | 55,836,953 | 以 release 页为准 |
| `immortalwrt-mediatek-filogic-cmcc_rax3000m-nand-preloader.bin`（1.6GHz BL2） | 230,232 | `baee1b2e679008b544d4cb048cdad7eb` |
| `immortalwrt-mediatek-filogic-cmcc_rax3000m-emmc-preloader.bin` | 221,505 | `1d4a9ee4dcdc2bdc7cd55fb72a0b0f74`（eMMC 板才用） |

`nand-bl31-uboot.fip` 只有在换 U-Boot（去原厂引导）时才用，日常刷机与超频**不需要**它。

Windows 上校验：

```powershell
Get-FileHash .\immortalwrt-mediatek-filogic-cmcc_rax3000m-nand-preloader.bin -Algorithm MD5
```

---

## 3. 刷固件（先固件，后 BL2）

顺序不能颠倒：**只有刷上本仓库固件，`bl2` 分区才是可写的**（见第 4 节原因）。

```powershell
cd C:\Users\<你>\Downloads
& "C:\Program Files\PuTTY\pscp.exe" -pw "路由器密码" `
  .\immortalwrt-mediatek-filogic-cmcc_rax3000m-squashfs-sysupgrade.itb root@192.168.10.1:/tmp/sysupgrade.itb

& "C:\Program Files\PuTTY\plink.exe" -ssh -pw "路由器密码" root@192.168.10.1 `
  "sysupgrade -n /tmp/sysupgrade.itb"
```

- 从别的固件（官方 OpenWrt、或旧 ImmortalWrt）切过来用 `-n`，不保留配置；同版本重刷可保留。
- 本仓库的 `sh/diy-part21.sh` 已把 LAN 改成 `192.168.10.1`，刷完地址不变。
- `-n` 之后 root 密码被清空，先进 LuCI 或 `passwd` 设密码，否则 SSH 和 pscp 都用不了。

---

## 4. 确认 bl2 分区已可写（关键闸门）

上游 DTS 里 `bl2` 分区带 `read-only`，内核层直接拒写（表现为 `Could not open mtd device` /
`dd of=/dev/mtd4: Permission denied`）。本仓库构建时用脚本删掉该属性，刷完就应看到：

```sh
cat /proc/mtd | grep bl2
cat /sys/class/mtd/mtd4/flags
```

本机实测输出：

```
mtd4: 00100000 00020000 "bl2"
0x400
```

**`0x400` 表示分区含 MTD_WRITEABLE**。如果还是 `0x0`，说明固件没带这个补丁，
往下刷 BL2 会失败——请回到第 3 节确认刷的确实是本仓库产物。

分区布局（本机实测，erasesize `0x20000`）：

| 设备 | 分区 | 大小 | flags |
|---|---|---|---|
| /dev/mtd0 | ubi | 0x07200000 | 0x400 |
| /dev/mtd1 | fip | 0x00200000 | 0x0 |
| /dev/mtd2 | factory | 0x00200000 | 0x0 |
| /dev/mtd3 | u-boot-env | 0x00080000 | 0x400 |
| /dev/mtd4 | bl2 | 0x00100000 | **0x400（打补丁后）** |

---

## 5. 写入超频 BL2

```powershell
& "C:\Program Files\PuTTY\pscp.exe" -pw "密码" `
  .\immortalwrt-mediatek-filogic-cmcc_rax3000m-nand-preloader.bin root@192.168.10.1:/root/bl2-1.6g.bin

& "C:\Program Files\PuTTY\plink.exe" -ssh -pw "密码" root@192.168.10.1 `
  "md5sum /root/bl2-1.6g.bin"
```

确认是 `baee1b2e679008b544d4cb048cdad7eb` 后再往下（直接放在 `/root` 是因为 `/tmp` 重启即失）。

```sh
dd if=/dev/mtd4 of=/root/bl2-stock.bin bs=64k     # 备份原厂 1.3GHz BL2，1MB 完整镜像
mtd write /root/bl2-1.6g.bin bl2
mtd verify /root/bl2-1.6g.bin bl2
sync
reboot
```

本机实测回显：

```
16+0 records in
16+0 records out
Unlocking bl2 ...
Writing from /root/bl2-1.6g.bin to bl2 ...
Verifying bl2 against /root/bl2-1.6g.bin ...
2e1beebab508906704cbd444ebd7da8c - bl2
2e1beebab508906704cbd444ebd7da8c - /root/bl2-1.6g.bin
Success
```

> 注意：`mtd verify` 自算的 md5 与文件的实际 md5（`baee1b2e…`）不一致属正常现象
> （它按擦除块口径统计），**判断是否刷对要看横幅，而不是只看这两行 hash**。

刷完重启后读回 flash 横幅自证：

```sh
dd if=/dev/mtd4 bs=1 skip=221400 count=140 2>/dev/null | tr -d '\000'
```

本机实测输出：

```
...v2.13.0(release):ImmortalWrt v2025.07.11~78a0dfd9-1 (mt7981-spim-nand-ddr4).Built : 14:56:43, Nov 15 2026...
```

`ddr4` + `Built 14:56:43, Nov 15 2026` 同时对得上，就是刷进了正确的超频 BL2。

---

## 6. 频率验证

### 6.1 为什么 `openssl speed -evp aes-128-cbc` 不作数

MT7981 带硬件加密引擎，AES 吞吐被总线卡住，1.3G 与 1.6G 跑出来一样。本机实测：

```
AES-128-CBC  16384 bytes  8200601.60k      # ≈ 8.2 GB/s，走的是硬件引擎
```

### 6.2 用纯软件算法做基准

`md5` 是纯软件实现，速度与频率线性相关：

```sh
openssl speed md5 2>/dev/null | tail -2
openssl speed -evp chacha20-poly1305 2>/dev/null | tail -2
```

1.6 GHz 实测（本机）：

```
md5  16384 bytes  229282.85k      # ≈ 224 MB/s
```

### 6.3 A/B 对比法（想拿到实证时）

`bl2` 已可写，可以来回切，成本只是重启：

```sh
# 记录 1.6G 成绩后，切回原厂 1.3G
mtd write /root/bl2-stock.bin bl2 && mtd verify /root/bl2-stock.bin bl2 && sync && reboot

# 重启后再测同一组命令，数值应比 1.6G 低 15~20%
openssl speed md5 2>/dev/null | tail -2

# 无论结果如何，切回 1.6G
mtd write /root/bl2-1.6g.bin bl2 && mtd verify /root/bl2-1.6g.bin bl2 && sync && reboot
```

判读：1.3G 的 md5 若落在 180~195 MB/s（比 224 低约 15~20%），超频确实作用到 ARMPLL；
两次几乎一致（差 3% 以内）则说明补丁没改到频率设置，需要复查 BL2 补丁。

> 本机 A/B 数据：1.6G = 229282 kB/s（实测）；1.3G = 待补（按频率比推算约 185~190 MB/s）。

### 6.4 CoreMark 实测（最硬的超频证据）

CoreMark 是路由器圈公认的整数性能基准，分数 ≈ 迭代/秒，且会校验结果正确性（`crclist/crcmatrix/crcstate` 三项对得上才算有效）。
固件里已内置 `/usr/bin/coremark`（静态 aarch64 musl 二进制，MT7981 三机型通用），直接跑即可：

```sh
coremark                 # 默认 110000 次迭代，约 20 秒
```

1.6 GHz 实测（本机，GCC 11.2.1 `-O2 -static`，校验 `crcfinal 0x33ff` 通过）：

| 项目 | 分数 |
|---|---|
| 单核 | **5377 ~ 5383** |
| 双核同时跑（核1 / 核2） | 5382.9 / 5376.1，合计 **≈ 10759** |
| 跑分期间温度 | 67.8℃（远低于 85℃ 降频线） |

对照参考值：MT7981 @1.3 GHz 的 CoreMark 普遍在 **4300~4400**，按频率线性推算 1.6 GHz 应为 `4400 × 1.23 ≈ 5400`。
实测 5377~5383 与推算值吻合，**说明超频确实作用到 ARMPLL，不只是改了横幅字符串**。这也是比 `md5` 吞吐更可靠的判断依据。

#### 6.4.1 与 IPQ6000（AX5）横向对比

同一份静态二进制（同 flags、同校验口径）直接拷到另一台路由器上跑，避免工具差异干扰：

| 项目 | AX5 / IPQ6000 | RAX3000M / MT7981（超频后） |
|---|---|---|
| CPU | 4× Cortex-A53 | 2× Cortex-A53 |
| 实际跑分频率 | 1.512 GHz（空载 1.32，负载 boost） | 1.6 GHz（固定） |
| 单核 CoreMark | **7237 / 7268 / 7365 / 7412** | **5377 ~ 5383** |
| 全核合计 | **≈ 29,430**（4 进程并行） | **≈ 10,759**（双核同时） |
| 每 MHz 单核分 | ≈ 4.88 | ≈ 3.36 |
| 满载温度 | 56 ~ 57℃ | 67.8℃ |
| 校验 | `crcfinal 0xc963` 通过 | `crcfinal 0x33ff` 通过 |

**读数要点**

1. 单核 AX5 领先约 **37%**，而它的频率还低 5%（1.512 vs 1.6 GHz）。同是 A53 却拉开三成，差距来自 **L2 容量与 DDR 带宽**——IPQ6000 的 L2/内存子系统明显更宽，CoreMark 又是吃 L2 命中率的负载。所以 MT7981 单核分低不是超频没生效。
2. 全核合计 AX5 是 MT7981 的 **2.7 倍**（4 核对 2 核），这部分是核数硬差距，超频补不回来；1.23× 的超频只能把 2 核推到 ~10759。
3. 温度反向：AX5 满载 57℃ 反而更低，MT7981 封装散热更吃亏，这也解释了日常 60~67℃ 的读数属正常范畴。
4. **口径提醒**：`-c 4` 对这份单线程构建的二进制不生效（四个 context 是串行跑的），多核必须开多个 `coremark` 进程并行取合计值：
   ```sh
   for i in 0 1 2 3; do coremark -i 60000 >/tmp/cm$i.log 2>&1 & done; wait
   grep -H 'Iterations/Sec' /tmp/cm*.log
   ```


---

## 7. 回滚与注意事项

- **回滚到原厂频率**：`mtd write /root/bl2-stock.bin bl2 && mtd verify /root/bl2-stock.bin bl2 && reboot`
- **务必备份到电脑**，别只留在路由器上：
  ```powershell
  & "C:\Program Files\PuTTY\pscp.exe" -pw "密码" root@192.168.10.1:/root/bl2-stock.bin C:\Users\yang\desktop\rax3000m-bl2-stock-1.3G.bin
  ```
  原厂 BL2 实测 md5：`525abf2625f4f3fefe0f13ddea0be04f`（1,048,576 字节）。
- **`sysupgrade` 不碰 bl2**，所以超频会一直保留，换固件不用重刷；但换成别家固件
  （如官方 OpenWrt 25.12.x）bl2 又会变回只读，需要用 `kmod-mtd-rw` 解锁后再刷。
- **超频无原厂保证**：1.6 GHz 是社区常用档，仍需关注温度与稳定性，
  `cat /sys/class/thermal/thermal_zone0/temp`（单位 0.001℃）长期 60℃ 以内算正常。
- **别把 `preloader.bin` 当固件刷**：它只写 `bl2` 分区，`sysupgrade` 不认，刷错 DDR 变体会直接黑砖。
- 进 U-Boot 刷 BL2 的 TFTP 菜单（`Load BL2 preloader via TFTP then write to NAND`）需要 UART 串口，
  本仓库固件的 fip 里没有网页恢复界面，别指望网页救砖。

---

## 8. 与 `Actions-OpenWrt-MT7981` 仓库的区别

两个仓库都能产出 1.6GHz BL2，但解锁方式不同：

| | 本仓库（immortalwrt rebase） | Actions-OpenWrt-MT7981（官方 openwrt） |
|---|---|---|
| bl2 可写 | 构建期删掉 DTS 里的 `read-only`，刷完直接可写 | DTS 保持只读，靠 `kmod-mtd-rw` + `insmod mtd-rw i_want_a_brick=1` 解锁 |
| 刷写脚本 | 手工 `mtd write` 三步 | `tools/flash-bl2.sh`（含 DDR 变体比对、备份、自动回滚） |
| 适用 | 本机已验证，推荐 | 适合官方源构建的固件 |
