# honk-core 自编（WSL 交叉编译，aarch64）

本仓库不再使用 `kenzok8/openwrt-honk` 包里那份预编译核心，而是用自己编的 aarch64 `honk-core`，通过 feed 包自带的 `generated-stage.mk` 覆盖下载地址与校验值实现——不改上游包、不碰上游仓库。

## 产物

- 文件：`honk-core/honk-core-f7415d0ac505e330cf22bda562719d396e6b9a26-aarch64.tar.gz`
- sha256：`9798887fec41017ff7968a174f24ee49eaab5b076c67d118b5ac9d5b20709169`
- 内容：`honk-core`（0755，静态链接 aarch64）、`LICENSE`、`README.md`
- 版本字符串：`honk-core v0.1.0-beta.7`

## 构建口径（对齐 kenzok8 ci/build-core.sh）

| 项目 | 值 |
| --- | --- |
| 源码 commit | `f7415d0ac505e330cf22bda562719d396e6b9a26`（上游 main 的 pinned 版本） |
| Rust | `1.100.0`（根 `rust-toolchain.toml`） |
| eBPF 工具链 | `nightly-2026-10-20` + `rust-src`/`llvm-tools`，目标 `bpfel-unknown-none` |
| bpf-linker | `0.11.0`（用官方 x86_64-musl 预编译包） |
| 交叉工具链 | `aarch64-linux-musl-cross`（musl.cc），配 `bindgen`/`cmake` 的 sysroot |
| features | `clash-api,ebpf,rprx,native-api`（`--no-default-features`） |
| 补丁 | `ci/patches/honk-core-config-validate.patch`（补 `config validate` 子命令、`-c` 全局参数、启动 ready 标记） |

`native-ui` 不开：Doona 由 `luci-app-honk` 装到 `/usr/share/doona`，核心只需要 `native-api` 后端。

## 复现步骤（WSL Ubuntu，x86_64）

关键点：

1. 拉 `rustup`，装 `1.100.0` 与 `nightly-2026-10-20`，加 `aarch64-unknown-linux-musl` target。
2. 下载 musl.cc 的 `aarch64-linux-musl-cross.tgz`，解压到 `~/honkbuild`。
3. 下载 `bpf-linker-x86_64-unknown-linux-musl.tar.zst`（v0.11.0）并解压到 `~/honkbuild/tools`，PATH 里要含 `tools`。
4. `git clone` honk 后 `git fetch --depth 1 origin <commit> && git checkout FETCH_HEAD`，再 `git apply` 上面的补丁。
5. 先编 eBPF：`cd crates/honk-ebpf && cargo +nightly-2026-10-20 build --release -Zbuild-std=core --target bpfel-unknown-none`，用 `readelf -S ... | grep .BTF` 确认。
6. 编核心：

```sh
export CC_aarch64_unknown_linux_musl=aarch64-linux-musl-gcc
export CXX_aarch64_unknown_linux_musl=aarch64-linux-musl-g++
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER=aarch64-linux-musl-gcc
export BINDGEN_EXTRA_CLANG_ARGS_aarch64_unknown_linux_musl="--target=aarch64-linux-musl --sysroot=<sysroot> -isystem <sysroot>/include"
export CMAKE_TOOLCHAIN_FILE=<自写的 aarch64 musl toolchain 文件>
cargo +1.100.0 build --release -p honk-core \
  --no-default-features --features "clash-api,ebpf,rprx,native-api" \
  --target aarch64-unknown-linux-musl
```

两个坑：

- `boring-sys` 的 bindgen 会拿宿主机 glibc 头文件，报 `__float128 is not supported on this target`；必须给 `BINDGEN_EXTRA_CLANG_ARGS_aarch64_unknown_linux_musl` 传 musl sysroot。
- 不打 `config-validate` 补丁的话，编出来的核心没有 `config validate` 子命令、也没有全局 `-c`，LuCI 的校验与启动脚本会失败。

## 接入方式

`sh/diy-part21.sh` 在 feeds 安装后写入 `feeds/honk/honk/generated-stage.mk`：

```
HONK_SOURCE_TAG:=honk-core-f7415d0-aarch64
HONK_SOURCE_URL:=https://raw.githubusercontent.com/ywgf88/openwrt-action-ct3003/main/honk-core
HONK_ASSET_AARCH64:=honk-core-f7415d0ac505e330cf22bda562719d396e6b9a26-aarch64.tar.gz
HONK_HASH_AARCH64:=9798887fec41017ff7968a174f24ee49eaab5b076c67d118b5ac9d5b20709169
```

feed 的 Makefile 里 `HONK_ASSET_AARCH64`/`HONK_HASH_AARCH64` 都是 `?=`，`generated-stage.mk` 在其后被 include，因此会覆盖；下载时仍按 make 的 `PKG_HASH` 校验。

三个机型（CT3003 / 360T7 / RAX3000M）都是 aarch64，共用这一份核心。

## 验证记录（CT3003 实机）

- `honk-core --version` → `honk-core v0.1.0-beta.7`
- `honk-core -c /etc/honk/config.dae --data-dir /etc/honk config validate` → `configuration_valid`，rc=0
- 换核后服务 running，分组 30/15/15/6/13，18 条路由，chatgpt/youtube/tiktok 均 200

## 注意

- 二进制文件 12 MB 随仓库分发，升级核心时记得同步更新 `diy-part21.sh` 里的文件名与 sha256。
- 上游升版时不要直接覆盖：先确认 `CORE_COMMIT`、rust 版本、补丁上下文是否变化，再重编并测试 `config validate` 与启动。

## CI 产物验证（2026-12-06，commit 2e5f366）

- 触发 `ct3003 25.12` 工作流，run `47602499065`，head `2e5f366`，03:17Z → 06:58Z，约 3 小时 40 分，全部步骤 success。
- Release `ct3003-25.12-2026.12.06` 的四个资产被本次产物覆盖：`squashfs-sysupgrade.itb` 38.2 MB；系统为 ImmortalWrt 25.12-SNAPSHOT `r38614-458d2f7e92`，内核 6.12.116。
- 从 sysupgrade 镜像里抽出 `/usr/bin/honk-core` 核对：
  - `strings` 里有 177 处 `/home/yang/honkbuild/...` 编译路径，CI 上游编译不会出现，说明固件里就是本机 WSL 编译的核心；
  - 同时存在 `configuration_valid`、`/var/run/honk/core-ready-` 等补丁特征；
  - 镜像内文件 27,894,500 字节、`no section header`，是 `RSTRIP` 完整 strip 的结果，与 tar.gz 中 27,895,904 字节的 sha256 不同属正常。
- 同镜像内 `lib/modules/6.12.116/` 含 `sch_fq.ko`、`tcp_bbr.ko`、`sch_htb.ko`，fq/bbr 能力随固件一起发。

## 刷机与恢复（CT3003，2026-12-06）

设备不在 192.168.10.1 时先上电，PC 连 `ImmortalWrt-2.4G`；Windows 的 `netsh wlan show networks` 结果会缓存，看不到新 SSID 时断线重连一次强制扫描即可。

1. 备份：设备上 `tar -czf /tmp/c3-bk.tar.gz -C / etc/honk etc/config/honk etc/sysctl.conf etc/rc.local usr/share/v2ray/geoip.dat usr/share/v2ray/geosite.dat`，pscp 拉回本地（4.99 MB，sha256 `1a8641c1…c516`）。
2. 上传新镜像到 `/tmp/fw.itb`（40,026,697 字节，sha256 `35448515…7763f`），设备上 `sha256sum` 复核一致。
3. 刷机：`sysupgrade -F -n /tmp/fw.itb`。报 `upgrade: Commencing upgrade. Closing all shell sessions.`，随后 ubus 调用因断连报 `Connection failed`，属正常现象。
4. 重启后 `-n` 清掉了 `/etc`，SSH host key 换成 `SHA256:lxZEhpQCkPX+h/Lt5Fb2kJcd9liiure3qLIyIg+D0LQ`，脚本里要同步改。
5. 恢复：pscp 回传备份包 → `tar -xzf bk.tar.gz -C /` → `chmod 600 /etc/honk/system.dae secrets.dae`、`chmod 700 /etc/honk/state` → `uci set honk.main.enabled=1 && uci commit honk`（`-n` 后该值会变 0，必须重设） → `sysctl -p` → `/etc/init.d/honk restart`。

恢复后实测：

- `honk-core v0.1.0-beta.7`，`/usr/bin/honk-core` 27,894,500 字节（固件自带，无需再传）
- 服务 running，日志 `Router ready with 18 compiled routes`、`Registered 30/32 nodes`、native API `0.0.0.0:9527`
- `net.core.default_qdisc=fq`、`net.ipv4.tcp_congestion_control=bbr`，`UDP receive trace unavailable` 计数 0，无 ERROR
- PC 经路由器实测：chatgpt 200、youtube 302、tiktok 200、google 200、baidu 200
- MetaCubeX geodata 已随备份恢复（geoip 16.7 MB、geosite 4.4 MB）

## 已知坑

- `-F -n` 之后默认 LAN 密码仍是 `Yangyawen@520`（由镜像 `files/` 覆盖层决定），但 SSH host key 一定会变。
- 备份打包必须用 `tar -C /` 加根相对路径；在 `/tmp` 下直接 `tar czf ... etc/honk` 会打出 29 字节的空包。
## 管理面端口收敛（2026-12-06）

刷完 `-n` 后 uhttpd 与 honk native API 都是 `0.0.0.0` 监听，虽然 wan 区 `input=REJECT` 兜住了，但没必要暴露到所有网卡。

```sh
uci delete uhttpd.main.listen_http
uci add_list uhttpd.main.listen_http=192.168.10.1:80
uci commit uhttpd && /etc/init.d/uhttpd restart

sed -i "s|0.0.0.0:9527|192.168.10.1:9527|" /etc/honk/config.dae
/etc/init.d/honk restart
```

结果：`netstat -lntp` 只剩 `192.168.10.1:80/uhttpd`、`192.168.10.1:9527/honk-core`、`192.168.10.1:7681/ttyd`（ttyd 本来就是 `@lan`）；LuCI 200，chatgpt/tiktok/baidu 仍 200。

注意：`honk.main.system_managed=1`，如果之后用 LuCI 的 Honk 页面重写配置，`listen` 可能被生成回默认值，改完要复查 `grep -n listen /etc/honk/config.dae`。