#!/bin/bash
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part21.sh
# Description: OpenWrt DIY script part 2 (After Update feeds) —— 25.12 分支使用
#
# Copyright (c) 2019-2024 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#

# Modify default IP
sed -i 's/192.168.1.1/192.168.10.1/g' package/base-files/files/bin/config_generate

# Modify default theme
#sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile

# Modify hostname
#sed -i 's/OpenWrt/P3TERX-Router/g' package/base-files/files/bin/config_generate

# ===== 定制：移除 openclash =====
sed -i 's/^CONFIG_PACKAGE_luci-app-openclash=y/# CONFIG_PACKAGE_luci-app-openclash is not set/' .config

# ===== 定制：移除 passwall(v1) =====
sed -i 's/^CONFIG_PACKAGE_luci-app-passwall=y/# CONFIG_PACKAGE_luci-app-passwall is not set/' .config
sed -i 's/^CONFIG_PACKAGE_luci-app-passwall_INCLUDE_\([A-Za-z0-9_]*\)=y/# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_\1 is not set/' .config
sed -i 's/^CONFIG_PACKAGE_luci-i18n-passwall-zh-cn=y/# CONFIG_PACKAGE_luci-i18n-passwall-zh-cn is not set/' .config
if grep -q '^CONFIG_PACKAGE_luci-app-passwall=y' .config; then
  echo "ERROR: luci-app-passwall 未能关闭，可能出现两个 PassWall 菜单" >&2
  exit 1
fi
echo "已移除 passwall(v1)"

# ===== 定制：用 Nikki RS（clash-rs Rust 内核）取代旧 Nikki(mihomo)，作为唯一透明代理 =====
# Nikki RS 走 nftables TPROXY + TUN，不需要 honk 那套 eBPF / BTF / ftrace 内核改造；
# 内核依赖（kmod-nft-tproxy、kmod-nft-socket、kmod-tun、kmod-dummy、kmod-inet-diag、ip-full）
# 由 nikki-rs 的 DEPENDS 自动带入，这里只需挑明选型：
#   内核 clash-rs（Rust 预编译 aarch64-musl 二进制，不在源码树跑 cargo 编译）。
# 旧 mihomo-meta / nikki / luci-app-nikki 整体排掉，避免与 nikki-rs 抢 tproxy 与 nft 规则；
# 同时继续关掉 passwall2 / xray / sing-box。
cat >> .config <<'CFGEOF'
# CONFIG_PACKAGE_luci-app-passwall2 is not set
# CONFIG_PACKAGE_luci-i18n-passwall2-zh-cn is not set
# CONFIG_PACKAGE_xray-core is not set
# CONFIG_PACKAGE_sing-box is not set
# CONFIG_PACKAGE_mihomo-meta is not set
# CONFIG_PACKAGE_mihomo-alpha is not set
# CONFIG_PACKAGE_nikki is not set
# CONFIG_PACKAGE_luci-app-nikki is not set
# CONFIG_PACKAGE_luci-i18n-nikki-zh-cn is not set
CONFIG_PACKAGE_clash-rs=y
CONFIG_PACKAGE_nikki-rs=y
CONFIG_PACKAGE_luci-app-nikki-rs=y
CONFIG_PACKAGE_luci-i18n-nikki-rs-zh-cn=y
# nikki-rs 依赖 yq（旧固件未带）
CONFIG_PACKAGE_yq=y
CFGEOF

if ! grep -q '^CONFIG_PACKAGE_luci-app-nikki-rs=y' .config; then
  echo "ERROR: luci-app-nikki-rs 未进入 .config，检查 nikki_rs feed 是否添加成功" >&2
  exit 1
fi
echo "已移除 passwall2 / xray-core / sing-box / 旧 nikki(mihomo)，改为 nikki-rs + clash-rs"

# ===== 定制：补齐 sch_fq（BBR 的 pacing qdisc）=====
# 固件默认只有 sch_fq_codel，没有 sch_fq 模块，net.core.default_qdisc=fq 会写失败
# （sysctl: write error: No such file or directory）。sch_fq 在 kmod-sched 包里
# （KernelPackage/sched 的 CONFIG_NET_SCH_FQ），而 kmod-sched 默认不打进固件。
cat >> .config <<'CFGEOF'
CONFIG_PACKAGE_kmod-sched=y
CFGEOF

if ! grep -q '^CONFIG_PACKAGE_kmod-sched=y' .config; then
  echo "ERROR: kmod-sched 未进入 .config，sch_fq 仍然缺失" >&2
  exit 1
fi
echo "已加入 kmod-sched（提供 sch_fq，配合 BBR 使用 fq qdisc）"

# ===== 定制：避免拉入 Rust 工具链 =====
# geoview / shadowsocks-rust 会触发 rust host 编译，而 rust 1.96 的 ci-llvm 预编译包
# 在 ci-artifacts.rust-lang.org 上返回 404，直接导致 Compile 阶段失败
cat >> .config <<'CFGEOF'
# CONFIG_PACKAGE_geoview is not set
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_V2ray_Geoview is not set
# CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_V2ray_Geoview is not set
# CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_Shadowsocks_Rust_Client is not set
# CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_Shadowsocks_Rust_Server is not set
# CONFIG_PACKAGE_shadowsocks-rust-sslocal is not set
# CONFIG_PACKAGE_shadowsocks-rust-ssserver is not set
CFGEOF

# rust Makefile 兜底：确保不尝试下载 ci-llvm 预编译包
RUST_MK=feeds/packages/lang/rust/Makefile
if [ -f "$RUST_MK" ]; then
  sed -i 's/llvm\.download-ci-llvm=true/llvm.download-ci-llvm=false/g' "$RUST_MK"
  grep -q 'llvm.download-ci-llvm=false' "$RUST_MK" || \
    sed -i 's|^\([[:space:]]*\)--release-channel=stable \\|\1--release-channel=stable \\\n\1--set=llvm.download-ci-llvm=false \\|' "$RUST_MK"
fi

# ===== 定制：固件默认仅 IPv4 =====
# 注入 uci-defaults 脚本，首次开机时删除 wan6、关闭 RA/DHCPv6、过滤 AAAA 记录、禁用 odhcpd 自启
mkdir -p package/base-files/files/etc/uci-defaults
cat > package/base-files/files/etc/uci-defaults/99-default-ipv4 <<'EOF'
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
EOF

# Nikki RS 内核层纯 IPv4：系统层 v6 兜底由 99-default-ipv4 处理，这里再关 clash-rs 内核自身的
# v6 监听 / DNS v6 / 代理 v6。配置文件不存在（如回退到旧内核）时直接跳过，不报错。
cat > package/base-files/files/etc/uci-defaults/99-nikki-rs-ipv4 <<'EOF'
#!/bin/sh
[ -f /etc/config/nikki-rs ] || exit 0
uci -q set nikki-rs.core.ipv6='0'
uci -q set nikki-rs.core.dns2_ipv6='0'
uci -q set nikki-rs.core.dns_ipv6='0'
uci -q set nikki-rs.proxy.ipv6_proxy='0'
uci -q set nikki-rs.proxy.ipv6_dns_hijack='0'
uci -q set nikki-rs.proxy.bypass_china_mainland_ip6='0'
uci -q commit nikki-rs
exit 0
EOF

# ===== 定制：MT7981 CPU 超频到 1.6GHz（改 BL2 的 ARMPLL 初始化） =====
# 由各 workflow 的 env MT7981_OC=1 打开，默认关闭
# CT3003 / 360T7（DDR3）与 RAX3000M（DDR4，nand+emmc 两变体）均已开启；mt798x 流水线未开，不受影响
#
# 原理：MT7981 在 OpenWrt 下没有 cpufreq/DVFS，BL2(preloader) 启动时一次性设置 ARMPLL，
# 内核只是跟着跑。所以要超频必须改 TF-A 的 pll.c，而不是设备树或内核。
#   f_cpu = 40MHz * PCW / 2^POSDIV, PCW = f_MHz * 2^25 / 40
#   1.6GHz  -> PCW = 1600 * 2^25 / 40 = 0x50000000, POSDIV=/1（社区验证最稳的档位）
#   原始 1.3GHz -> PCW = 0x82000000, POSDIV=/2
#
# 注意：这只会让编译出的 BL2 超频；sysupgrade 不会更新 BL2 分区，必须单独刷 preloader.bin。
if [ "${MT7981_OC:-0}" = "1" ]; then
  OC_PATCH="$GITHUB_WORKSPACE/sh/patches/9999-mt7981-armpll-1600mhz.patch"
  if [ -f "$OC_PATCH" ]; then
    mkdir -p package/boot/arm-trusted-firmware-mediatek/patches
    cp "$OC_PATCH" package/boot/arm-trusted-firmware-mediatek/patches/9999-mt7981-armpll-1600mhz.patch
    echo "MT7981 OC: applied 1.6GHz BL2 patch (ARMPLL_CON1=0x50000000, POSDIV=/1)"
  else
    echo "MT7981 OC: patch not found: $OC_PATCH" >&2
    exit 1
  fi
fi

# ===== 定制：移除 bl2 / BL2 分区的 read-only，让系统里能直接 mtd write bl2 =====
# 上游 DTS 把 BL2 分区声明为 read-only，内核据此不给 /dev/mtdN 打 MTD_WRITEABLE 标记，于是
#   mtd write preloader.bin bl2   ->  Could not open mtd device: bl2
#   dd of=/dev/mtd4               ->  Permission denied
# 超频只能靠改写 BL2，所以这里去掉该属性（factory/art/fip 仍保持只读，不动）。
# 各机型写法不同：cmcc(RAX3000M)、qihoo(360T7) 是 "bl2"，cetron(CT3003) 是 "BL2"，
# 所以按大小写不敏感匹配，扫全量 DTS 一次处理，避免绑死单个机型。
# 只删 label 为 bl2/BL2 的那个节点里的 read-only，其它分区属性原样保留；只在 MT7981_OC=1 时生效。
if [ "${MT7981_OC:-0}" = "1" ]; then
  python3 - target/linux/mediatek/dts <<'PYEOF'
import glob, re, sys

dts_dir = sys.argv[1]
hit = 0
for path in sorted(glob.glob(dts_dir + '/*.dts') +
                   glob.glob(dts_dir + '/*.dtsi') +
                   glob.glob(dts_dir + '/*.dtso')):
    src = open(path).read()
    m = re.search(r'partition@[0-9a-fA-F]+\s*\{[^{}]*label\s*=\s*"bl2";[^{}]*\}',
                  src, re.S | re.I)
    if not m:
        continue
    block = m.group(0)
    if 'read-only;' in block:
        fixed = re.sub(r'\s*read-only;', '', block, count=1)
        open(path, 'w').write(src[:m.start()] + fixed + src[m.end():])
        print('  read-only 已移除: ' + path)
    else:
        print('  已是可写状态，跳过: ' + path)
    hit += 1

if hit == 0:
    sys.exit('MT7981 OC: 没找到任何 bl2 分区节点，中止构建')
print('MT7981 OC: 共处理 %d 处 bl2 分区，内核将允许 mtd write bl2' % hit)
PYEOF
fi

# ===== 定制结束 =====
