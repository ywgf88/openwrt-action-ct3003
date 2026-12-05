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
#echo "src-git nikki https://github.com/nikkinikki-org/OpenWrt-nikki.git;main" >> "feeds.conf.default"

# 已按需求移除 openclash 源
# echo "src-git openclash https://github.com/vernesong/OpenClash.git;master" >> "feeds.conf.default"

# passwall2 应用已移除（改用 honk）；保留 passwall_packages 源，
# 只用它提供 v2ray-geoip / v2ray-geosite 两份 Geo 数据，honk 复用同一份 /usr/share/v2ray
echo "src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git" >> "feeds.conf.default"

# honk：基于 eBPF 的透明代理（核心 + luci-app-honk + Doona 界面）
# 25.12 内核 6.12 对应稳定版，官方发 .apk，与 CONFIG_USE_APK=y 一致
echo "src-git honk https://github.com/kenzok8/openwrt-honk.git" >> "feeds.conf.default"

# 主题
echo "src-git Argon https://github.com/jerrykuku/luci-theme-argon.git;master" >> "feeds.conf.default"
echo "src-git Argonconfig https://github.com/jerrykuku/luci-app-argon-config.git;master" >> "feeds.conf.default"
