#!/bin/bash
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part1.sh
# Description: OpenWrt DIY script part 1 (Before Update feeds)
#
# Copyright (c) 2019-2024 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#

# Uncomment a feed source
#sed -i 's/^#\(.*helloworld\)/\1/' feeds.conf.default

# Add a feed source
#echo 'src-git helloworld https://github.com/fw876/helloworld' >>feeds.conf.default

# ===== 代理方案：Nikki RS（clash-rs Rust 内核的 OpenWrt 透明代理，nftables TPROXY/TUN）=====
# 取代此前的 Nikki（mihomo Go 内核）。feed 提供 nikki-rs（守护/防火墙编排）、
# luci-app-nikki-rs（LuCI 界面）、luci-i18n-nikki-rs-zh-cn（中文）与 clash-rs（Rust 预编译内核）。
# 要求：OpenWrt >= 24.10、内核 >= 5.13（本分支 6.12 满足）、firewall4（fw4 默认）。
# 注意：本 feed 与旧 nikki feed 不能共存，否则两套壳的包名/init/菜单冲突。
echo "src-git nikki_rs https://github.com/CHKayanami/OpenWrt-nikki-rs.git;main" >> "feeds.conf.default"

# 说明：原 passwall_packages 源只用于给 honk 提供 v2ray-geoip/geosite，
# 四份 config 里这两个包从未启用（均为 not set），换 Nikki 后不再需要，已移除该源。
# openclash / passwall(v1) 源同样不再引入。

# 主题
echo "src-git Argon https://github.com/jerrykuku/luci-theme-argon.git;master" >> "feeds.conf.default"
echo "src-git Argonconfig https://github.com/jerrykuku/luci-app-argon-config.git;master" >> "feeds.conf.default"
