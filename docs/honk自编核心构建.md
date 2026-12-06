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
