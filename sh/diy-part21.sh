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

git clone -b main --single-branch --filter=blob:none https://github.com/sirpdboy/luci-app-adguardhome package/luci-app-adguardhome

# ===== 定制：移除 openclash =====
sed -i 's/^CONFIG_PACKAGE_luci-app-openclash=y/# CONFIG_PACKAGE_luci-app-openclash is not set/' .config

# ===== 定制：启用 passwall2 及常用内核组件 =====
cat >> .config <<'CFGEOF'
CONFIG_PACKAGE_luci-app-passwall2=y
CONFIG_PACKAGE_luci-i18n-passwall2-zh-cn=y
CONFIG_PACKAGE_xray-core=y
CONFIG_PACKAGE_sing-box=y
CONFIG_PACKAGE_v2ray-geoip=y
CONFIG_PACKAGE_v2ray-geosite=y
CFGEOF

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
    sed -i 's|^\([[:space:]]*\)--release-channel=stable \\\\|\1--release-channel=stable \\\\n\1--set=llvm.download-ci-llvm=false \\\\|' "$RUST_MK"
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

# ===== 定制：移除 bl2 分区的 read-only，让系统里能直接 mtd write bl2 =====
# 上游 DTS（target/linux/mediatek/dts/mt7981b-cmcc-rax3000m-nand.dtso）把 bl2 声明为
# read-only，内核据此不给 /dev/mtd4 打 MTD_WRITEABLE 标记，于是
#   mtd write preloader.bin bl2   ->  Could not open mtd device: bl2
#   dd of=/dev/mtd4               ->  Permission denied
# 超频只能靠改写 BL2，所以这里去掉该属性（fip / factory 仍保持只读，不动）。
# 只删 bl2 那一个节点里的 read-only，其它分区属性原样保留；只在 MT7981_OC=1 时生效。
if [ "${MT7981_OC:-0}" = "1" ]; then
  BL2_DTSO=target/linux/mediatek/dts/mt7981b-cmcc-rax3000m-nand.dtso
  if [ -f "$BL2_DTSO" ]; then
    python3 - "$BL2_DTSO" <<'PYEOF'
import re, sys

path = sys.argv[1]
src = open(path).read()
m = re.search(r'partition@0\s*\{[^{}]*label\s*=\s*"bl2";[^{}]*\}', src, re.S)
if not m:
    sys.exit('bl2 分区节点未找到，中止构建')
block = m.group(0)
if 'read-only;' not in block:
    print('bl2 分区已是可写状态，跳过')
else:
    fixed = re.sub(r'\s*read-only;', '', block, count=1)
    open(path, 'w').write(src[:m.start()] + fixed + src[m.end():])
    print('已移除 bl2 分区的 read-only，内核将允许 mtd write bl2')
PYEOF
    echo "--- $BL2_DTSO 的 bl2 分区（printenv 校验）---"
    sed -n '/label = "bl2"/,/};/p' "$BL2_DTSO" | head -6
  else
    echo "MT7981 OC: DTS overlay 未找到: $BL2_DTSO" >&2
    exit 1
  fi
fi
# ===== 定制结束 =====
