# CT3003 honk 分流配置与节点命名（2026-12-05）

本文记录在 CT3003（MT7981，immortalwrt-mt798x-rebase 25.12 + openwrt-honk）上，把 AnyTLS 订阅落进 honk 并做出 OpenAI / Claude / TikTok / YouTube 四条分流的过程与结论。

## 一、节点键命名规则

honk 的 `group filter` 只按节点名精确匹配，所以节点键必须带区域前缀，否则分组无法表达。30 个节点按订阅顺序重命名为：

| 键 | 区域 | 端口 |
|---|---|---|
| `hk01`–`hk06` | 香港 | 14981-14986 |
| `jp01`–`jp04` | 日本 | 14936-14939 |
| `sg01`–`sg03` | 狮城 | 14946-14948 |
| `us01`–`us06` | 美国 | 14991-14996 |
| `tw01` | 台湾 | 14956 |
| `kr01`–`kr02` | 韩国 | 14974 / 14978 |
| `in01` | 印度 | 14926 |
| `th01` | 泰国 | 14967 |
| `vn01` | 越南 | 14968 |
| `au01` | 悉尼 | 14975 |
| `ae01` | 迪拜 | 14977 |
| `uk01`–`uk02` | 伦敦 | 14969 / 14973 |
| `tr01` | 土耳其 | 14976 |

节点本体放在 `/etc/honk/nodes.dae`，主配置用 `include` 引入，避免动 `config.dae` 的 routing/dns 正文：

```dae
include {
    secrets.dae
    nodes.dae
}

node {
    us01: 'anytls://<password>@119.147.195.143:14991?sni=<sni>&insecure=1&udp=1#%F0%9F%87%BA%F0%9F%87%B8%20%E7%BE%8E%E5%9B%BD-01'
    ...
}
```

URI 参数约定：`sni` 取订阅里的 `sni`，`skip-cert-verify: true` 转 `insecure=1`，`udp: true` 转 `udp=1`，`#` 后面是 URL 编码后的原节点名（仅用于显示）。

## 二、订阅里的两个坑（必须先解决，否则节点全部连不上）

1. **伪装域名解析到 127.0.0.1。** 订阅 `proxies` 里的 `server` 是 `cfe48a32-e278-11f0x.334837632.xyz`，这个域名在公网 DNS（AliDNS DoH 实测）里就返回 `127.0.0.1`。直接写进 honk，核心会去连本机 127.0.0.1，报 `Connection refused`。
2. **真实地址藏在 yaml 的 `hosts:` 段。** 订阅顶部有：

```yaml
hosts:
  cfe48a32-e278-11f01.334837632.xyz: ec9773ec-6946-11f11.334837632.xyz
  cfe48a32-e278-11f02.334837632.xyz: ec9773ec-6946-11f12.334837632.xyz
  cfe48a32-e278-11f03.334837632.xyz: ec9773ec-6946-11f13.334837632.xyz
```

三个映射域名最终都解析到 **119.147.195.143**（同一台服务器，靠端口区分区域）。所以 honk 里把 `server` 直接写成这个 IP 最稳，既绕开伪装域名，也绕开 dnsmasq 的 rebind 保护（OpenWrt 默认 `rebind_protection=1`、`rebind_localhost=1`，会把这类解析结果改写或 SERVFAIL）。

## 三、分流组

```dae
group {
    proxy {
        policy: min_moving_avg
    }
    openai {
        policy: min_moving_avg
        filter: name('us01','us02','us03','us04','us05','us06')
    }
    claude {
        policy: min_moving_avg
        filter: name('us01','us02','us03','us04','us05','us06')
    }
    tiktok {
        policy: min_moving_avg
        filter: name('us01','us02','us03','us04','us05','us06')
    }
    youtube {
        policy: min_moving_avg
        filter: name('hk01','hk02','hk03','hk04','hk05','hk06','jp01','jp02','jp03','jp04','sg01','sg02','sg03')
    }
}
```

- OpenAI / Claude / TikTok 走美区（6 个节点同服务器不同端口）。
- YouTube 走港/日/新 13 个节点，延迟最低。
- 其余国外流量仍进 `proxy`（全 30 节点），国内流量按原有 geoip/geosite 规则直连。

## 四、路由规则

插在 `direct(must)` 系列之后、`geoip: cn` 直连规则之前，避免被国内直连规则吞掉；全部用显式 `suffix` 列表，不依赖精简版 geosite 里有无对应条目：

```dae
# OpenAI
domain(suffix: openai.com, chatgpt.com, oaistatic.com, oaiusercontent.com, chatgpt.livekit.cloud) -> openai
# Claude / Anthropic
domain(suffix: claude.ai, claude.com, anthropic.com, claudeusercontent.com) -> claude
# TikTok
domain(suffix: tiktok.com, tiktokv.com, tiktokv.us, tiktokcdn.com, tiktokcdn-us.com, byteoversea.com, ibytedtos.com, musical.ly) -> tiktok
# YouTube
domain(suffix: youtube.com, youtu.be, googlevideo.com, ytimg.com, ggpht.com, youtubei.googleapis.com) -> youtube
```

## 五、honk 配置语法笔记（实测）

| 写法 | 结果 |
|---|---|
| `openai { policy: min_moving_avg; filter: name('us') }`（单行分号） | 解析失败，报 `policy is not recognised ... value=`，且 filter 不生效 |
| 块式 + `filter: name('us')` | 合法但 **0 个节点**，说明不支持前缀/通配匹配 |
| 块式 + `filter: name('us01')` | 命中 1 个（精确名匹配） |
| 块式 + `filter: name('us01','us02')` | 命中 2 个，多参数可用 |
| `filter: name('us0*')` / `name('us.*')` / `name(us)` | 全部 0 个 |

结论：**group 必须写成块式多行；filter 只接受精确节点名，多成员靠逐个列名**。节点名改区域前缀就是为了这一步。

## 六、部署与验证

```bash
# 1. 上传节点块与新配置
pscp nodes.dae root@<ip>:/etc/honk/nodes.dae
pscp config.dae root@<ip>:/etc/honk/config.dae

# 2. 先校验再重启
/usr/bin/honk-core -c /etc/honk/config.dae --data-dir /etc/honk config validate
/etc/init.d/honk restart

# 3. 看分组解析与规则条数
logread | grep honk-core | grep -E "Group|compiled|Loaded"
```

预期日志（本次实测）：

```
Group 'proxy' resolved 30 node(s)
Group 'openai' resolved 6 node(s)
Group 'claude' resolved 6 node(s)
Group 'tiktok' resolved 6 node(s)
Group 'youtube' resolved 13 node(s)
Loaded 32 nodes, 5 groups, 18 routing rules
Router ready with 18 compiled routes
```

节点连通性（`honk-core delay <key>`）：us01 35ms、hk01 31ms。

客户端实测（PC 经 CT3003 转发）：

| 目标 | 结果 |
|---|---|
| `chatgpt.com` | 200 |
| `api.openai.com/v1/models` | 401（无 key，说明地区放行） |
| `claude.ai` | 302（带浏览器 UA；裸 curl 的 403 是 Cloudflare 挡 UA，不是线路问题） |
| `www.tiktok.com` | 200 |
| `www.youtube.com` | 200 |
| `www.google.com` | 200 |
| `www.baidu.com` | 200 / 0.26s（直连未受影响） |

## 七、已知限制

- **UDP 探针加载失败**：内核 6.12.116 上 `honk_udp_receive_candidate`（`__skb_recv_udp`）被 verifier 拒（`Invalid argument (os error 22)`），日志表现为 `UDP receive trace unavailable`。TCP 代理完全正常，QUIC/UDP 类应用可能退化为 TCP 或不通。
- **geosite 是精简版**：`/usr/share/v2ray/geosite.dat` 仅 2.3 MB，缺 `apple-cn` 等条目，启动时会告警 `geosite code expanded to zero matchers`。需要苹果服务直连时，换完整版 geodata 或手写 `domain(suffix: ...)`。
- **LAN 自保护提示**：日志有 `LAN self-protection coverage could not be confirmed` 警告，属提示性质，管理口 192.168.10.1 访问正常。
