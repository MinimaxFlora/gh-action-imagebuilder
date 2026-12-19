<p align="center">
  <img src="assets/banner.jpg" alt="gh-action-imagebuilder" width="100%">
</p>

<p align="center">
  <strong>OpenWrt 24.10 / 25.12 · Official ImageBuilder · GitHub Actions automated builds</strong>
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
  <a href="README_zh.md">简体中文</a> · <a href="README_zh_TW.md">繁體中文</a> · English · <a href="README_ja.md">日本語</a> · <a href="README_ko.md">한국어</a>
</p>

<p align="center">
  <a href="#-quick-start"><strong>Quick start</strong></a> ·
  <a href="#-inputs"><strong>Inputs</strong></a> ·
  <a href="#-third-party-packages"><strong>Package feeds</strong></a> ·
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/releases"><strong>Releases</strong></a>
</p>

---

A GitHub Composite Action that builds customized OpenWrt firmware by downloading the
**official ImageBuilder** from [downloads.openwrt.org](https://downloads.openwrt.org/releases/)
— no Docker, no full source build. It auto-detects the latest stable release of the
24.x / 25.x series and bakes in your LAN IP, root password, PPPoE, LuCI theme,
web server and third-party packages.

## ✨ Highlights

|  |  |
| --- | --- |
| 📦 **No Docker** | Downloads the official `openwrt-imagebuilder` tarball, verifies it against the official `sha256sums`, and runs `make image` directly on the runner |
| 🔄 **Auto version detection** | Set `version: 24` or `25` and the latest stable release of that series is read from the official `.versions.json` — no version numbers to maintain |
| ⚡ **Cached** | A hit in `~/.cache/imagebuilder` skips the download (persist it with `actions/cache`) |
| 🖥️ **Targets** | `x86-64`, `x86-generic`, `x86-geode`, `x86-legacy`, `rockchip-armv8` |
| 🌐 **Web server** | `uhttpd` (default, installs `luci`) or `nginx` (installs `luci-nginx`, first-boot nginx config included); selecting QuickFile switches to nginx automatically |
| 🎨 **LuCI themes** | Seven presets — `argon` (default), `vantage`, `aurora`, `design`, `shadcn`, `fluent`, `carbon` — mapped to theme + config packages |
| 🔑 **Secrets stay secret** | The root password is embedded only as a SHA-512 hash; PPPoE credentials come from repository secrets |
| 📦 **Third-party packages** | Imported from the signed [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) and [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) feeds, with the shared signing key pre-installed in the firmware |
| 🧾 **Traceable** | `/etc/openwrt_build.json` in the firmware records repository, commit, run id, action version, OpenWrt version, profile, theme and build time |

## 🚀 Quick start

Reference the action from your own workflow:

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
          arch: x86-64            # target architecture
          version: 25             # 25 (apk) or 24 (opkg), latest stable auto-detected
          profile: generic        # device PROFILE
          rootfs_partsize: 1024   # package space in MB (default 1024)
          lan_ip: 192.168.1.1     # default management IP
          web_server: uhttpd      # uhttpd (default) or nginx
          theme: argon            # LuCI theme preset
          root_password: ${{ secrets.ROOT_PASSWORD }}   # optional, hash only
          packages: luci-app-openclash luci-app-passwall   # extra packages, space separated

      - name: Upload firmware
        uses: MinimaxFlora/action-gh-release@v1.0
        with:
          # firmware_files contains flashable combined images only
          files: ${{ steps.build.outputs.firmware_files }}
```

## 🧩 Inputs

| Input | Required | Default | Description |
| --- | --- | --- | --- |
| `arch` | ✅ | `x86-64` | Target architecture: `x86-64` / `x86-generic` / `x86-geode` / `x86-legacy` / `rockchip-armv8` |
| `version` | ❌ | `25` | `25` (apk) or `24` (opkg); latest stable auto-detected. An exact version such as `24.10.8` also works |
| `profile` | ❌ | `generic` | Device PROFILE (e.g. `friendlyarm_nanopi-r4s`) |
| `rootfs_partsize` | ❌ | `1024` | Root filesystem partition size in MB. The default keeps images small; raise it when you need more package space |
| `lan_ip` | ❌ | `192.168.1.1` | Default management IP, written via uci-defaults on first boot |
| `web_server` | ❌ | `uhttpd` | `uhttpd` (default, installs `luci`) or `nginx` (installs `luci-nginx` + first-boot nginx config) |
| `theme` | ❌ | `argon` | LuCI theme preset: `argon` / `vantage` / `aurora` / `design` / `shadcn` / `fluent` / `carbon`; unset or invalid values fall back to argon |
| `root_password` | ❌ | *(empty)* | Firmware root password; only a SHA-512 hash is embedded. Empty keeps the default empty password |
| `pppoe_account` | ❌ | *(empty)* | Broadband account; PPPoE is enabled only when both account and password are set, otherwise WAN stays DHCP; explicit `ppp` packages in `packages` are kept regardless |
| `pppoe_password` | ❌ | *(empty)* | Broadband password; pass it from repository secrets |
| `packages` | ❌ | *(empty)* | Extra packages, **space separated** |

## 📤 Outputs

| Output | Description |
| --- | --- |
| `firmware_dir` | Firmware output directory (`<workspace>/.imagebuilder/.../bin/targets`) |
| `firmware_files` | **Multi-line** list of flashable images (`*combined*.img.gz`, falling back to `*img.gz`) |
| `main_image_path` | Absolute path of the primary image |
| `main_image_sha256` | SHA256 of the primary image, for pre-flash verification |
| `manifest_path` | Path of the `.manifest` file listing every package in the firmware |

## 🌐 Web server (`web_server`)

| Value | Packages | First-boot config |
| --- | --- | --- |
| `uhttpd` (default) | `luci` | none (system default) |
| `nginx` | `luci-nginx` | nginx uci config written automatically: listens on 80 / `[::]:80`, includes `conf.d/*.locations`, access log off, then `service nginx restart` |

> 💡 **Automatic switch**: if `packages` contains QuickFile (`luci-app-quickfile` /
> `quickfile` / `luci-i18n-quickfile-zh-cn`), the build switches to nginx on its own,
> because QuickFile depends on it — no need to set `web_server` yourself.

## 🎨 LuCI themes (`theme`)

Case-insensitive, default `argon`; unset or invalid values fall back to argon.

| Preset | Packages installed |
| --- | --- |
| `argon` (default) | `luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn` |
| `vantage` | `luci-theme-vantage luci-app-vantage luci-i18n-vantage-zh-cn luci-i18n-vantage-theme-zh-cn` |
| `aurora` | `luci-theme-aurora luci-app-aurora-config luci-i18n-aurora-config-zh-cn` |
| `design` | `luci-theme-design` |
| `shadcn` | `luci-theme-shadcn` |
| `fluent` | `luci-theme-fluent luci-i18n-fluent-zh-cn` |
| `carbon` | `luci-theme-carbon luci-i18n-carbon-zh-cn` |

## 🔧 First-boot configuration

Generated from the in-repo template `files/etc/uci-defaults/99-custom.sh` with
placeholder substitution, executed once on first boot:

- Default management IP (`network.lan.ipaddr`)
- Root password hash (optional)
- PPPoE dial-up (optional)
- nginx configuration (when `web_server: nginx`)
- ttyd / dropbear reachable from every interface; ttyd menu moved under System (order 50)
- ZeroWrt system identity (`openwrt_release` / `os-release`), hostname `ZeroWrt`
- LuCI diagnostics target `www.qq.com`, timezone `Asia/Shanghai` with CN NTP
  servers, console/cron log levels, firewall flow offloading
- zram sized to a quarter of RAM with `lz4` when zram-swap is installed
- bash login shell with bash-completion, GNU coreutils and nano by default; colored prompt, /opt PATH entries (sbwml/r4s_build_script parity)
- Official feed switched to the Tencent mirror (`mirrors.cloud.tencent.com/openwrt`)
- helloworld + package + docker feed URLs, written idempotently

## 📦 Third-party packages

Packages come from two signed feeds with a unified layout; each repository's
`opkg` branch is organized by version and architecture:

- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) → `https://opkg.tatalvpai.vip`
- [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) → `https://package.tatalvpai.vip`
- [openwrt_docker](https://github.com/MinimaxFlora/openwrt_docker) → `https://docker.tatalvpai.vip`

```
opkg branch
├── openwrt-24.10/<arch>/   # .ipk + Packages/Packages.gz/Packages.sig
└── openwrt-25.12/<arch>/   # .apk + packages.adb/index.json
    # arch = x86_64 / aarch64_generic / aarch64_cortex-a53
```

At build time the matching `openwrt-<version>/<arch>` directories are sparse-cloned
from both `opkg` branches and the `.ipk` / `.apk` files are imported flat into the
ImageBuilder `packages/` directory; overlapping packages (`v2ray-geoip` /
`v2ray-geosite`) are deduplicated by name, helloworld first.

| `arch` input | Imported directory |
| --- | --- |
| x86 family (`x86-64`, …) | `openwrt-<version>/x86_64/` |
| `rockchip-armv8` | `openwrt-<version>/aarch64_generic/` |

The firmware also ships the feeds' shared **signing public key**
(24.x → `/etc/opkg/keys`, 25.x → `/etc/apk/keys`) and both feed URLs, so
`opkg install` / `apk add` works out of the box.

> Note: neither feed currently produces `autocore-x86` / `autocore-arm`; they are
> added to the default package list only when present in the imported packages,
> otherwise skipped (a missing package is a hard failure under apk on 25.x).

## 🛠 How it works

1. Resolve `version` to the latest stable release via `downloads.openwrt.org/.versions.json`
   (falls back to scraping the directory listing)
2. Download `openwrt-imagebuilder-<version>-<arch>.Linux-x86_64.tar.zst` and verify it
   against the official `sha256sums` (cached, one retry)
3. Extract the ImageBuilder
4. Write `files/`: `/etc/banner`, `/etc/openwrt_build.json`, the generated
   `99-custom.sh`, and the feed signing public key
5. Sparse-clone the `openwrt-<version>/<arch>` directories from all feeds' `opkg` branches
6. Import the `.ipk` / `.apk` packages flat into `packages/`, deduplicated by name
7. On 25.x, generate the `packages.adb` index manually and disable build-time signature
   checks (upstream issue #23154); failure aborts the build
8. Assemble the package list: common packages + version-specific set (apk / opkg) +
   web server + theme + your packages, deduplicated
9. `make image PROFILE=... PACKAGES=... FILES=... ROOTFS_PARTSIZE=...`; on failure the
   `Unknown package` / `unable to select` lines are distilled into one error
10. Emit `firmware_dir` / `firmware_files` / `main_image_sha256` / `manifest_path`

## ✅ Self-test (CI)

`.github/workflows/selftest.yml` builds **both real paths — 24.x (opkg) and
25.x (apk)** — on every push and pull request, and asserts:

- Artifacts exist, every file in `firmware_files` is readable, `main_image_sha256` is 64 hex chars
- The manifest contains `luci-theme-argon` / `luci-app-argon-config` / `dnsmasq-full` /
  `luci-app-ttyd` / `luci-app-quickfile` / `luci-nginx`, and `dnsmasq` was replaced
- The rootfs contains `/etc/banner`, `/etc/openwrt_build.json` and
  `/etc/uci-defaults/99-custom.sh` with no leftover `__PLACEHOLDER__`
- Version-specific packages are right: 24.x has `libustream-openssl` and no `apk`;
  25.x has `apk-openssl`

## ❓ FAQ

**24 or 25 — which series should I pick?**
`25` is the default and uses apk; `24` uses opkg. Both resolve to the latest stable
release of their series automatically, and both are covered by the self-test.

**The build failed with "unable to select packages" — why?**
A package name in the final list does not exist for that version/architecture. The
error summary at the end of the log lists the suspicious names; check them against
the three feeds and the official repository for your series.

**Can I keep the ImageBuilder download between runs?**
Yes — cache `~/.cache/imagebuilder` with `actions/cache`; a cache hit skips the
~40 MB download.

## 🙏 Acknowledgements

- [OpenWrt](https://openwrt.org/) — the official ImageBuilder and releases
- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) and
  [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) — the signed package feeds

## 📄 License

[MIT](LICENSE)
