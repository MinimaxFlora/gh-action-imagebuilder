<p align="center">
  <img src="assets/banner-zh.jpg" alt="gh-action-imagebuilder" width="100%">
</p>

<p align="center">
  <strong>OpenWrt 24.10 / 25.12 · 官方 ImageBuilder · GitHub Actions 自动构建</strong>
</p>

<p align="center">
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/actions/workflows/selftest.yml"><img alt="Self-test" src="https://github.com/MinimaxFlora/gh-action-imagebuilder/actions/workflows/selftest.yml/badge.svg"></a>
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/releases"><img alt="Release" src="https://img.shields.io/github/v/release/MinimaxFlora/gh-action-imagebuilder?label=release&color=blue"></a>
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/MinimaxFlora/gh-action-imagebuilder?label=stars&color=yellow"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-MIT-green"></a>
  <img alt="OpenWrt" src="https://img.shields.io/badge/OpenWrt-24.10%20%7C%2025.12-00A98F?logo=openwrt&logoColor=white">
  <img alt="Targets" src="https://img.shields.io/badge/targets-x86--64%20%7C%20ARM-informational">
</p>

<p align="center">
  简体中文 · <a href="README_zh_TW.md">繁體中文</a> · <a href="README.md">English</a> · <a href="README_ja.md">日本語</a> · <a href="README_ko.md">한국어</a>
</p>

<p align="center">
  <a href="#-使用"><strong>快速开始</strong></a> ·
  <a href="#-输入参数"><strong>输入参数</strong></a> ·
  <a href="#-第三方插件helloworld--package--docker-三源"><strong>软件源</strong></a> ·
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/releases"><strong>Releases</strong></a>
</p>

---

GitHub Composite Action：**从 OpenWrt 官方直接下载 ImageBuilder**（无需 Docker）构建定制化
OpenWrt 固件。自动检测 24.x / 25.x 最新稳定版，支持 Web 服务器选择、LuCI 主题定制、
预设默认管理 IP、root 密码、rootfs 空间、PPPoE 拨号、ZeroWrt 系统标识、
彩色 SSH 登录横幅以及第三方插件。

## ✨ 功能特性

- 📦 **免 Docker** — 直接从 [downloads.openwrt.org](https://downloads.openwrt.org/releases/)
  官方下载 `openwrt-imagebuilder` 压缩包，解压后直接在 runner 上 `make image`
- 🔄 **自动检测版本** — 设置 `24` 或 `25`，从官方 `.versions.json` 读取该系列最新稳定版
  （如 v24.10.8 / v25.12.6），**无需手动维护版本号**
- ✅ **下载即校验** — ImageBuilder 压缩包对官方 `sha256sums` 校验，失败自动重试一次
- ⚡ **缓存** — 命中 `~/.cache/imagebuilder` 时不再重复下载（可用 `actions/cache` 持久化）
- 🖥️ **支持的架构**：`x86-64`、`x86-generic`、`x86-geode`、`x86-legacy`、`rockchip-armv8`
- 🌐 **Web 服务器可选** — `uhttpd`（默认，装 `luci`）或 `nginx`（装 `luci-nginx`
  并首启自动写入 nginx uci 配置）
- 🎨 **LuCI 主题可选** — 7 个预设（`argon` / `vantage` / `aurora` / `design` / `shadcn` / `fluent` / `carbon`），
  默认 `argon`，自动映射主题包 + 对应的 config 应用
- 🌐 **默认管理 IP** — 通过 `uci-defaults` 在首次启动自动写入
- 🔑 **root 密码** — 构建时算成 SHA-512 哈希，**镜像内不留明文**（首启写入 `/etc/shadow`）
- 🔌 **PPPoE** — 从 secrets 读取账号密码自动配置拨号；不填则 WAN 保持 DHCP（并自动去掉 `ppp`，`packages` 显式包含 `ppp` 相关包时保留）
- 🖥️ **ZeroWrt 系统标识** — `DISTRIB_DESCRIPTION=ZeroWrt-<OpenWrt 版本>`、
  `DISTRIB_REVISION=By MinimaxFlora`，主机名设为 `ZeroWrt`
- 🧾 **可追溯** — 固件内 `/etc/openwrt_build.json` 记录仓库、commit、run id、action 版本、
  OpenWrt 版本、profile、主题与构建时间
- 🎨 **彩色 SSH 登录横幅** — 内置 SSRIP 彩色 banner（`files/etc/banner`，
  参考 immortalwrt-mt798x 原版），SSH 登录即显示
- 📦 **第三方插件** — 从 [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld)
  、[openwrt_package](https://github.com/MinimaxFlora/openwrt_package) 与 [openwrt_docker](https://github.com/MinimaxFlora/openwrt_docker) 三源自动导入：
  直接 sparse 克隆三仓 `opkg` 分支的 `openwrt-<版本>/<架构>` 目录（24.x → `.ipk`，
  25.x → `.apk`），重叠包按包名去重
- 🎨 **美化构建输出** — 彩色 ANSI banner + 构建参数面板 + 失败时的可疑包名汇总

## 🚀 使用

在你的仓库 workflow 中引用：

```yaml
name: Build OpenWrt Firmware

on:
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Build firmware
        id: build
        uses: MinimaxFlora/gh-action-imagebuilder@v8.0
        with:
          arch: x86-64            # 设备架构
          version: 25             # 25（apk）或 24（opkg），自动检测该系列最新版
          profile: generic        # 设备 PROFILE
          rootfs_partsize: 1024   # 软件包空间（MB），默认 1024
          lan_ip: 192.168.1.1     # 默认管理 IP
          web_server: uhttpd      # uhttpd（默认）或 nginx
          theme: argon            # LuCI 主题预设
          root_password: ${{ secrets.ROOT_PASSWORD }}   # 可选：只把哈希写进镜像
          packages: luci-app-openclash luci-app-passwall   # 额外插件（空格分隔）

      - name: Upload firmware
        uses: MinimaxFlora/action-gh-release@v1.0
        with:
          # firmware_files 只含可刷机镜像（combined），不会把 rootfs/kernel 一起上传
          files: ${{ steps.build.outputs.firmware_files }}
```

## 🧩 输入参数

| 参数 | 必填 | 默认值 | 说明 |
| ---- | ---- | ------ | ---- |
| `arch` | ✅ | `x86-64` | 目标设备架构：`x86-64` / `x86-generic` / `x86-geode` / `x86-legacy` / `rockchip-armv8` |
| `version` | ❌ | `25` | `25`（apk）或 `24`（opkg），自动检测官方最新稳定版；也支持精确版本如 `24.10.8` |
| `profile` | ❌ | `generic` | 设备 PROFILE（如 `friendlyarm_nanopi-r4s`） |
| `rootfs_partsize` | ❌ | `1024` | 软件包分区大小（MB）。默认 1024 让镜像保持小巧，需要更多空间再调大 |
| `lan_ip` | ❌ | `192.168.1.1` | 默认管理 IP（写入 uci-defaults） |
| `web_server` | ❌ | `uhttpd` | Web 服务器：`uhttpd`（默认，装 luci）或 `nginx`（装 luci-nginx + 首启 nginx 配置） |
| `theme` | ❌ | `argon` | LuCI 主题预设：`argon`（默认）/ `vantage` / `aurora` / `design` / `shadcn` / `fluent` / `carbon`，不设置或无效值默认 argon |
| `root_password` | ❌ | *(空)* | 固件 root 密码；只嵌入 SHA-512 哈希，留空保持默认空密码 |
| `packages` | ❌ | *(空)* | 额外插件，**空格分隔** |

## 🔐 Secrets（密钥）

| Secret | 必填 | 说明 |
| ------ | ---- | ---- |
| `PPPOE_ACCOUNT` | ❌ | 宽带账号；**与 `PPPOE_PASSWORD` 同时设置才启用 PPPoE 拨号**，否则 WAN 保持 DHCP |
| `PPPOE_PASSWORD` | ❌ | 宽带密码 |

## 📤 输出

| 输出 | 说明 |
| ---- | ---- |
| `firmware_dir` | 固件输出目录（`<workspace>/.imagebuilder/.../bin/targets`） |
| `firmware_files` | **多行**可刷机镜像列表（`*combined*.img.gz`，没有则退化为 `*img.gz`） |
| `main_image_path` | 主镜像绝对路径 |
| `main_image_sha256` | 主镜像 sha256（刷机前校验用） |
| `manifest_path` | `.manifest` 路径（核对固件里装了哪些包） |

## 🌐 Web 服务器选择（web_server）

| 值 | 安装包 | 首启配置 |
| -- | ------ | ------- |
| `uhttpd`（默认） | `luci` | 无（系统默认 uhttpd） |
| `nginx` | `luci-nginx` | 自动写入 nginx uci 配置：监听 80 / `[::]:80`，`conf.d/*.locations` 包含，关闭 access_log，`service nginx restart` |

> 💡 **自动切换**：`packages` 中包含 `quickfile`（如 `luci-app-quickfile` / `quickfile` /
> `luci-i18n-quickfile-zh-cn`）时，QuickFile 依赖 nginx，即使 `web_server` 选了 `uhttpd`
> 也会**自动切换为 nginx**，无需手动指定。

选 `nginx` 时，`99-custom.sh` 首启自动执行：

```sh
uci set nginx.global.uci_enable='true'
uci del nginx._lan
uci del nginx._redirect2ssl
uci add nginx server
uci rename nginx.@server[0]='_lan'
uci set nginx._lan.server_name='_lan'
uci add_list nginx._lan.listen='80 default_server'
uci add_list nginx._lan.listen='[::]:80 default_server'
uci add_list nginx._lan.include='conf.d/*.locations'
uci set nginx._lan.access_log='off; # logd openwrt'
uci commit nginx
service nginx restart
```

## 🎨 LuCI 主题选择（theme）

仅支持以下预设（大小写不敏感，默认 `argon`，不设置或无效值回退 argon）：

| 预设值 | 安装包 |
| ------ | ------ |
| `argon`（默认） | `luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn` |
| `vantage` | `luci-theme-vantage luci-app-vantage luci-i18n-vantage-zh-cn luci-i18n-vantage-theme-zh-cn` |
| `aurora` | `luci-theme-aurora luci-app-aurora-config luci-i18n-aurora-config-zh-cn` |
| `design` | `luci-theme-design` |
| `shadcn` | `luci-theme-shadcn` |
| `fluent` | `luci-theme-fluent luci-i18n-fluent-zh-cn` |
| `carbon` | `luci-theme-carbon luci-i18n-carbon-zh-cn` |

用法：`theme: argon` / `theme: vantage` / `theme: aurora` / `theme: design` / `theme: shadcn` / `theme: fluent`

## 🔧 首次启动自动配置（files/etc/uci-defaults/99-custom.sh）

构建时使用仓库内静态模板 + 占位符替换生成，设备**首次开机**自动执行：

- 默认管理 IP（`uci set network.lan.ipaddr`）
- root 密码（可选，写入构建期生成的 SHA-512 哈希）
- PPPoE 拨号（可选）
- nginx 配置（可选，web_server=nginx 时）
- 所有网口可访问网页终端 / SSH（`ttyd` / `dropbear`），ttyd 菜单移到系统下（order 50）
- ZeroWrt 系统标识（openwrt_release / os-release）
- 主机名 `ZeroWrt`
- LuCI 诊断目标 `www.qq.com`、时区 `Asia/Shanghai` 与国内 NTP、控制台/cron 日志级别、防火墙 flow offloading
- 安装 zram-swap 时，zram 设为内存的 1/4、算法 `lz4`
- bash 登录 shell（默认带 bash-completion、GNU coreutils、nano），彩色提示符、/opt PATH（对标 sbwml/r4s_build_script）
- 官方源换腾讯镜像（`mirrors.cloud.tencent.com/openwrt`）
- 写入 helloworld + package + docker 三源插件源（**幂等**，重复执行不会重复追加）

## 📦 第三方插件（helloworld + package + docker 三源）

插件来自两个签名软件源，两仓结构统一，`opkg` 分支按版本 + 架构组织：

- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) → `https://opkg.tatalvpai.vip`
- [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) → `https://package.tatalvpai.vip`
- [openwrt_docker](https://github.com/MinimaxFlora/openwrt_docker) → `https://docker.tatalvpai.vip`

```
opkg 分支
├── openwrt-24.10/<arch>/   # .ipk + Packages/Packages.gz/Packages.sig
└── openwrt-25.12/<arch>/   # .apk + packages.adb/index.json
    # arch = x86_64 / aarch64_generic / aarch64_cortex-a53
```

构建时 sparse 克隆两仓 `opkg` 分支中与目标版本/架构匹配的目录，`.ipk` / `.apk`
平铺导入 ImageBuilder `packages/`；三源重叠包（`v2ray-geoip` / `v2ray-geosite`）
按包名去重，helloworld 优先。

| 架构（arch 参数） | 导入目录 |
| ---------------- | ---------- |
| `x86-64` 等 x86 系 | `openwrt-<版本>/x86_64/` |
| `rockchip-armv8` | `openwrt-<版本>/aarch64_generic/` |

固件里同时预置三源共用的**签名公钥**（24.x → `/etc/opkg/keys`，25.x → `/etc/apk/keys`），
首启写入三个源地址，开箱即可直接 `opkg install` / `apk add` 源里的插件。

> 注：三源当前不产出 `autocore-x86` / `autocore-arm`，导入包里存在时才自动加入默认包列表，
> 不存在则跳过（避免 25.x apk 缺包硬失败）。

## 🛠 工作原理

1. 根据 `version` 从 `downloads.openwrt.org/.versions.json` 取该系列最新稳定版
   （失败回退抓目录列表）
2. 下载对应架构的 `openwrt-imagebuilder-<版本>-<架构>.Linux-x86_64.tar.zst`，
   对官方 `sha256sums` 校验（带缓存与重试）
3. 解压 ImageBuilder
4. 写入 `files/`：`/etc/banner`、`/etc/openwrt_build.json`、按包格式生成 `99-custom.sh`、
   预置签名公钥
5. sparse 克隆 helloworld + package + docker 三仓 `opkg` 分支的 `openwrt-<版本>/<架构>` 目录
6. 把三源 `.ipk` / `.apk` 包平铺导入 `packages/`，重叠包按包名去重
7. 25.x 手动生成 `packages.adb` 索引并关闭构建期签名校验（官方 issue #23154），失败即中断
8. 组装软件包列表：共有包 + 版本专属包（apk / opkg 各一套）+ Web 服务器 + 主题 + 用户包，去重后使用
9. `make image PROFILE=... PACKAGES=... FILES=... ROOTFS_PARTSIZE=...`，
   失败时把 `Unknown package` / `unable to select` 提炼成一行错误
10. 输出 `firmware_dir` / `firmware_files` / `main_image_sha256` / `manifest_path`

## ✅ 自测（CI）

仓库自带 `.github/workflows/selftest.yml`：每次 push / PR 都用 **24.x（opkg）与 25.x（apk）
两条真实链路各构建一次**，并断言：

- 产物存在、`firmware_files` 里的文件真实可读、`main_image_sha256` 为 64 位
- manifest 里有 `luci-theme-argon` / `luci-app-argon-config` / `dnsmasq-full` /
  `luci-app-ttyd` / `luci-app-quickfile` / `luci-nginx`，且 `dnsmasq` 已被替换
- rootfs 里有 `/etc/banner`、`/etc/openwrt_build.json`、`/etc/uci-defaults/99-custom.sh`，
  且首启脚本没有残留 `__PLACEHOLDER__`
- 版本专属包正确：24.x 装了 `libustream-openssl` 且没有 `apk`；25.x 装了 `apk-openssl`

## ❓ 常见问题

**选 24 还是 25？**
默认 `25`（apk），`24` 用 opkg。两者都会自动解析到该系列最新稳定版，
且都被自测覆盖。

**构建报 "unable to select packages" 是为什么？**
最终包列表里有该版本/架构不存在的包名。日志末尾的错误汇总会列出可疑包名，
对照三源与官方仓库核对即可。

**ImageBuilder 下载能缓存吗？**
可以，用 `actions/cache` 缓存 `~/.cache/imagebuilder`，命中后跳过约 40MB 下载。

## 🙏 致谢

- [OpenWrt](https://openwrt.org/) — 官方 ImageBuilder 与发行版
- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) 与
  [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) — 签名软件源

## 📄 License

[MIT](LICENSE)
