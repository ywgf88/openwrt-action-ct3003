# honk 内核调优固件刷机与 TikTok 分流修复（2026-12-06）

本文记录用 commit `34ef23f` 编出的三机型固件给 CT3003 刷机、恢复 honk 配置、验证 `fq` + BBR + ftrace，以及修复 TikTok 分流不命中的全过程。

## 1. 本次构建内容

`sh/diy-part21.sh` 在上一版基础上加了两组内核开关（make defconfig 后逐项 grep 断言，缺项直接 exit 1）：

| 目的 | 开关 |
| --- | --- |
| 修复 honk UDP 探针 EINVAL（fentry 挂不上） | `CONFIG_KPROBES`、`CONFIG_BPF_EVENTS`、`CONFIG_FUNCTION_TRACER`、`CONFIG_DYNAMIC_FTRACE` |
| 让 BBR 能用 fq 队列（`sch_fq` 在 kmod-sched 包里） | `CONFIG_PACKAGE_kmod-sched=y` |

三个 workflow 全部 success，`Load custom configuration` 步骤通过：

| 机型 | run id | release |
| --- | --- | --- |
| CT3003 | `47532414067` | `ct3003-25.12-2026.12.06` |
| 360T7 | `47532416904` | `360t7-25.12-2026.12.06` |
| RAX3000M | `47532418885` | `rax3000m-25.12-2026.12.06-r14` |

CT3003 的 sysupgrade 包 38.3 MB（上一版 37.3 MB，多出的主要是 kmod-sched 与 ftrace 相关符号表）。固件 sha256 为
`007e040d28d20ff5308e3279efefb9d05930630920a35e67e11ccfc5c1f4feaf`，下载到路由器后与 release digest 一致，magic 为 FIT 的 `d00dfeed`。

## 2. 刷机：`Invalid image type` 的由来

直接 `sysupgrade -v /tmp/fw.itb` 报三连：

```
upgrade: Image metadata not present
Invalid image type.
Image check failed.
```

定位过程：

- `Image metadata not present` 来自 `fwtool`（镜像尾部的 sysupgrade 元数据段不存在）。
- `Invalid image type.` 两处来源：`/lib/upgrade/fit.sh:68`（`fit_check_image` 校验 magic）、`/lib/upgrade/platform.sh:447`（某分支校验 tar 的 `ustar`）。
- `platform_check_image()` 里 `cetron,ct3003-ubootmod` 命中的是大列表分支，最终走 `fit_check_image`；magic 本身是对的，失败点是元数据缺失导致的前置检查。
- `-F` 只跳过 fwtool 元数据校验，不跳过后续 platform 检查，所以单加 `-F` 仍失败。

实际生效的写法是 **`sysupgrade -F -n /tmp/fw.itb`**：

```
Signature check OK
upgrade: Commencing upgrade. Closing all shell sessions.
```

`ubus call system sysupgrade` 随后报 `Connection failed` 属正常——那就是服务重启把连接切断了，不是失败。

> `-n` 不保留 `/etc`，等于清空配置升级。本次的 honk 配置、`sysctl.conf`、geodata 都是刷完后从备份恢复的，见下一节。

## 3. 刷后恢复

LAN 回到 `192.168.10.1`（`diy-part21.sh` 首启脚本写入），root 密码不变。备份在
`C:\Users\yang\DoubaoWork\chats\2026-12-02\new-chat-4\ct3003-honk-backup\`（`config.dae`、`nodes.dae`、`sysctl.conf`），恢复步骤：

1. `pscp` 把三个文件推到 `/tmp`。
2. `cp /tmp/config.dae /etc/honk/config.dae`、`cp /tmp/nodes.dae /etc/honk/nodes.dae`、`cp /tmp/sysctl.conf /etc/sysctl.conf`。
3. 把 MetaCubeX 的 `geosite.dat`（4.37 MB）/`geoip.dat`（16.75 MB）覆盖到 `/usr/share/v2ray/`（`/usr/share/honk/geo*.dat` 是指向它的软链）。
4. `modprobe sch_fq` → `sysctl -p /etc/sysctl.conf`。
5. `uci set honk.main.enabled=1; uci commit honk; /etc/init.d/honk restart`。

`sysctl.conf` 最终内容：

```
net.ipv4.tcp_congestion_control=bbr
net.core.default_qdisc = fq
```

`sch_fq` 由 `/etc/modules.d/73-sched` 开机自动加载；另外在 `/etc/rc.local` 加了一行
`sysctl -w net.core.default_qdisc=fq >/dev/null 2>&1` 兜底（防 sysctl 服务早于模块加载时静默失败）。

## 4. 验证结果

| 项目 | 结果 |
| --- | --- |
| 内核 | `6.12.116` aarch64，BTF 在位 |
| 拥塞控制 / 队列 | `bbr` / `fq`（`tc qdisc` 侧 br-lan 为 noqueue 属正常，队列在物理口） |
| ftrace | `cat /sys/kernel/debug/tracing/available_tracers` → `function nop` |
| honk UDP 探针告警 | `logread` 里 `UDP receive trace unavailable` 计数 **0**（原先是 EINVAL） |
| honk 服务 | `running`，18 compiled routes，30/32 节点注册健康检查 |
| 分组规模 | proxy 30、openai 15、claude 15、tiktok 6、youtube 13 |
| 出口实测 | chatgpt 200、YouTube 200、百度直连 200、TikTok 200 |

## 5. TikTok 分流不命中：根因与修复

刷完后 TikTok 一直 `000`，`curl -sv` 显示 TLS ClientHello 发出后对端直接 RST。开 `log_level: debug` 抓到关键两行：

```
Domain reality check failed: www.tiktok.com does not resolve to 184.30.148.197
  (got [23.32.91.4, 23.32.91.5, ...])
sniffed domain failed reality check; falling back to IP domain=www.tiktok.com
TCP connection: ... <-> 184.30.148.197:443 outbound=proxy dialer=hk06
```

链路是这样的：

1. `dial_mode: domain` 会对"嗅探到的域名"做一次目的 IP 校验——自己再解析一遍该域名，看结果里有没有客户端实际连的那个 IP。
2. TikTok 走 Akamai，多 IP、按解析来源分发：客户端这条连接的 184.30.148.197 来自代理侧 DNS（`dns.upstream.remote` 经节点查 8.8.8.8），而 reality check 自己解析得到的是 23.32.91.x（另一套边缘）。
3. 两边对不上 → honk 丢弃嗅探到的域名，退回纯 IP 路由 → `domain(suffix: tiktok.com) -> tiktok` 这条规则根本没机会命中 → 落到 `fallback: proxy`，组内选了 hk06。
4. TikTok 对香港出口的 SNI 直接 RST（`TCP relay complete: ... (7 bytes in 5029ms)`，只发出 ClientHello 就断了）。

补充佐证：本机 53 端口被 dnsmasq 占着，dnsmasq 的上游还是 WAN 的 `192.168.8.1`，即客户端 DNS 压根没经过 honk，两边解析结果天然不一致——这是 reality check 失败的直接土壤。

修复：把全局拨号模式从 `domain` 改成 **`domain++`**。

```
global {
    dial_mode: domain++
}
```

- `domain`：嗅探域名 + 校验目的 IP，只有校验通过才重新路由。
- `domain+`：嗅探但不校验，保留初始路由，只把域名当作拨号目标（域名规则仍然不会重新命中）。
- `domain++`：嗅探但不校验，并**强制按 SNI/HTTP Host 重算非保留决策**——这正是让 `domain(suffix: ...)` 规则生效需要的行为。

改完实测 TikTok 连续 3 次 200，chatgpt/youtube/百度仍 200。

安全权衡：`domain++` 信任客户端声明的 SNI，不做目的 IP 校验，理论上可被恶意客户端伪造域名来"骗路由"。家庭内网单用户场景可接受；若将来有不可信客户端接入，应改回 `domain` 并接受 CDN 类域名偶发不命中，或让客户端 DNS 统一走 honk（本机 53 被 dnsmasq 占用，需要先挪 dnsmasq 端口或让 honk 独占 53）。

## 6. 附带发现

- 启动时内核有两条 `nf_conntrack_pernet_init` 的 `WARN`（`register_net_sysctl_sz` 重复注册），由 honk 创建 netns 触发，属 6.12 上的已知噪声，不影响转发。
- `honk.main.enabled` 在 `-n` 刷机后是 `0`，服务会以 "refusing to start while service is disabled" 拒绝启动，必须 `uci set honk.main.enabled=1` 才会跑；`boot_enabled` 默认就是 1，不用另设。
- honk 面板 `http://192.168.10.1:9527/ui/` 依赖 `experimental.native_api.listen` 为 `0.0.0.0:9527`（不是回环），这份 `config.dae` 已经是该值。

## 7. 相关文件

- 固件定制：`sh/diy-part21.sh`
- 分流与节点命名：`docs/honk分流配置与节点命名.md`
- honk 接入与构建记录：`docs/honk接入与三机型构建记录.md`
- 设备侧配置备份（PC 项目目录）：`ct3003-honk-backup/{config.dae, nodes.dae, sysctl.conf}`
