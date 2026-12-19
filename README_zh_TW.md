<p align="center">
  <img src="assets/banner-zh_TW.jpg" alt="gh-action-imagebuilder" width="100%">
</p>

<p align="center">
  <strong>OpenWrt 24.10 / 25.12 · 官方 ImageBuilder · GitHub Actions 自動建置</strong>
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
  <a href="README_zh.md">简体中文</a> · 繁體中文 · <a href="README.md">English</a> · <a href="README_ja.md">日本語</a> · <a href="README_ko.md">한국어</a>
</p>

<p align="center">
  <a href="#-快速開始"><strong>快速開始</strong></a> ·
  <a href="#-輸入參數"><strong>輸入參數</strong></a> ·
  <a href="#-第三方套件"><strong>套件來源</strong></a> ·
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/releases"><strong>發行版本</strong></a>
</p>

---

一個 GitHub Composite Action，從 [downloads.openwrt.org](https://downloads.openwrt.org/releases/)
下載**官方 ImageBuilder** 來建置客製化 OpenWrt 韌體
— 不需要 Docker，也不需要完整編譯原始碼。它會自動偵測 24.x / 25.x 系列的最新穩定版，
並將您的 LAN IP、root 密碼、PPPoE、LuCI 主題、網頁伺服器與第三方套件一併內建。

## ✨ 特色

|  |  |
| --- | --- |
| 📦 **不需要 Docker** | 下載官方 `openwrt-imagebuilder` 壓縮包，以官方 `sha256sums` 驗證，並直接在 runner 上執行 `make image` |
| 🔄 **自動偵測版本** | 設定 `version: 24` 或 `25`，即可從官方 `.versions.json` 讀取該系列的最新穩定版 — 無需維護版本號 |
| ⚡ **支援快取** | 命中 `~/.cache/imagebuilder` 時跳過下載（以 `actions/cache` 保存） |
| 🖥️ **目標平台** | `x86-64`、`x86-generic`、`x86-geode`、`x86-legacy`、`rockchip-armv8` |
| 🌐 **網頁伺服器** | `uhttpd`（預設，安裝 `luci`）或 `nginx`（安裝 `luci-nginx`，並附首次開機 nginx 設定）；選用 QuickFile 時會自動切換為 nginx |
| 🎨 **LuCI 主題** | 七種預設 — `argon`（預設）、`vantage`、`aurora`、`design`、`shadcn`、`fluent`、`carbon` — 對應至主題 + 設定套件 |
| 🔑 **密鑰不外洩** | root 密碼僅以 SHA-512 雜湊形式內嵌；PPPoE 憑證來自儲存庫 secrets |
| 📦 **第三方套件** | 從已簽署的 [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) 與 [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) 套件來源匯入，共用簽署金鑰已預先安裝於韌體中 |
| 🧾 **可追溯** | 韌體內的 `/etc/openwrt_build.json` 記錄儲存庫、commit、run id、action 版本、OpenWrt 版本、profile、主題與建置時間 |

## 🚀 快速開始

在您自己的 workflow 中引用此 action：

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
          arch: x86-64            # 目標架構
          version: 25             # 25 (apk) 或 24 (opkg)，自動偵測最新穩定版
          profile: generic        # 裝置 PROFILE
          rootfs_partsize: 1024   # 套件空間 MB（預設 1024）
          lan_ip: 192.168.1.1     # 預設管理 IP
          web_server: uhttpd      # uhttpd（預設）或 nginx
          theme: argon            # LuCI 主題預設
          root_password: ${{ secrets.ROOT_PASSWORD }}   # 選填，僅儲存雜湊
          packages: luci-app-openclash luci-app-passwall   # 額外套件，以空格分隔

      - name: Upload firmware
        uses: MinimaxFlora/action-gh-release@v1.0
        with:
          # firmware_files 僅包含可刷寫的 combined 映像檔
          files: ${{ steps.build.outputs.firmware_files }}
```

## 🧩 輸入參數

| 輸入 | 必填 | 預設值 | 說明 |
| --- | --- | --- | --- |
| `arch` | ✅ | `x86-64` | 目標架構：`x86-64` / `x86-generic` / `x86-geode` / `x86-legacy` / `rockchip-armv8` |
| `version` | ❌ | `25` | `25`（apk）或 `24`（opkg）；自動偵測最新穩定版。也可以指定確切版本，例如 `24.10.8` |
| `profile` | ❌ | `generic` | 裝置 PROFILE（例如 `friendlyarm_nanopi-r4s`） |
| `rootfs_partsize` | ❌ | `1024` | 根檔案系統分割區大小（MB）。預設值讓映像檔保持精簡；需要更多套件空間時請調高 |
| `lan_ip` | ❌ | `192.168.1.1` | 預設管理 IP，於首次開機時透過 uci-defaults 寫入 |
| `web_server` | ❌ | `uhttpd` | `uhttpd`（預設，安裝 `luci`）或 `nginx`（安裝 `luci-nginx` + 首次開機 nginx 設定） |
| `theme` | ❌ | `argon` | LuCI 主題預設：`argon` / `vantage` / `aurora` / `design` / `shadcn` / `fluent` / `carbon`；未設定或值無效時退回 argon |
| `root_password` | ❌ | *(空白)* | 韌體 root 密碼；僅內嵌 SHA-512 雜湊。留空則維持預設的空密碼 |
| `pppoe_account` | ❌ | *(空白)* | 寬頻帳號；僅在帳號與密碼都設定時才啟用 PPPoE，否則 WAN 維持 DHCP；`packages` 明確包含的 `ppp` 相關套件會保留 |
| `pppoe_password` | ❌ | *(空白)* | 寬頻密碼；請從儲存庫 secrets 傳入 |
| `packages` | ❌ | *(空白)* | 額外套件，**以空格分隔** |

## 📤 輸出

| 輸出 | 說明 |
| --- | --- |
| `firmware_dir` | 韌體輸出目錄（`<workspace>/.imagebuilder/.../bin/targets`） |
| `firmware_files` | 可刷寫映像檔的**多行**清單（`*combined*.img.gz`，若無則退回 `*img.gz`） |
| `main_image_path` | 主要映像檔的絕對路徑 |
| `main_image_sha256` | 主要映像檔的 SHA256，供刷寫前驗證 |
| `manifest_path` | 列出韌體內所有套件的 `.manifest` 檔案路徑 |

## 🌐 網頁伺服器（`web_server`）

| 值 | 套件 | 首次開機設定 |
| --- | --- | --- |
| `uhttpd`（預設） | `luci` | 無（系統預設） |
| `nginx` | `luci-nginx` | 自動寫入 nginx uci 設定：監聽 80 / `[::]:80`、包含 `conf.d/*.locations`、關閉存取記錄，然後執行 `service nginx restart` |

> 💡 **自動切換**：若 `packages` 包含 QuickFile（`luci-app-quickfile` /
> `quickfile` / `luci-i18n-quickfile-zh-cn`），由於 QuickFile 依賴 nginx，
> 建置會自行切換為 nginx — 無需自行設定 `web_server`。

## 🎨 LuCI 主題（`theme`）

不區分大小寫，預設為 `argon`；未設定或值無效時退回 argon。

| 預設 | 安裝的套件 |
| --- | --- |
| `argon`（預設） | `luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn` |
| `vantage` | `luci-theme-vantage luci-app-vantage luci-i18n-vantage-zh-cn luci-i18n-vantage-theme-zh-cn` |
| `aurora` | `luci-theme-aurora luci-app-aurora-config luci-i18n-aurora-config-zh-cn` |
| `design` | `luci-theme-design` |
| `shadcn` | `luci-theme-shadcn` |
| `fluent` | `luci-theme-fluent luci-i18n-fluent-zh-cn` |
| `carbon` | `luci-theme-carbon luci-i18n-carbon-zh-cn` |

## 🔧 首次開機設定

由儲存庫內的範本 `files/etc/uci-defaults/99-custom.sh` 經佔位符替換產生，
於首次開機時執行一次：

- 預設管理 IP（`network.lan.ipaddr`）
- root 密碼雜湊（選填）
- PPPoE 撥號（選填）
- nginx 設定（當 `web_server: nginx` 時）
- ttyd / dropbear 可從所有介面存取；ttyd 選單移至系統下（order 50）
- ZeroWrt 系統識別資訊（`openwrt_release` / `os-release`），主機名稱 `ZeroWrt`
- LuCI 診斷目標 `www.qq.com`、時區 `Asia/Shanghai` 與中國 NTP 伺服器、
  主控台/cron 日誌等級、防火牆 flow offloading
- 安裝 zram-swap 時，zram 設為記憶體的 1/4、演算法 `lz4`
- bash 登入 shell（預設帶 bash-completion、GNU coreutils、nano），彩色提示符、/opt PATH（對標 sbwml/r4s_build_script）
- 官方套件來源切換為騰訊鏡像（`mirrors.cloud.tencent.com/openwrt`）
- 以冪等方式寫入 helloworld + package + docker 套件來源 URL

## 📦 第三方套件

套件來自兩個已簽署、版面統一的套件來源；每個儲存庫的
`opkg` 分支依版本與架構組織：

- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) → `https://opkg.tatalvpai.vip`
- [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) → `https://package.tatalvpai.vip`
- [openwrt_docker](https://github.com/MinimaxFlora/openwrt_docker) → `https://docker.tatalvpai.vip`

```
opkg branch
├── openwrt-24.10/<arch>/   # .ipk + Packages/Packages.gz/Packages.sig
└── openwrt-25.12/<arch>/   # .apk + packages.adb/index.json
    # arch = x86_64 / aarch64_generic / aarch64_cortex-a53
```

建置時會從兩個 `opkg` 分支 sparse-clone 對應的 `openwrt-<version>/<arch>` 目錄，
並將 `.ipk` / `.apk` 檔案以扁平方式匯入 ImageBuilder 的 `packages/` 目錄；
重疊的套件（`v2ray-geoip` / `v2ray-geosite`）依名稱去重，helloworld 優先。

| `arch` 輸入 | 匯入目錄 |
| --- | --- |
| x86 系列（`x86-64` 等） | `openwrt-<version>/x86_64/` |
| `rockchip-armv8` | `openwrt-<version>/aarch64_generic/` |

韌體同時附帶套件來源的共用**簽署公鑰**
（24.x → `/etc/opkg/keys`，25.x → `/etc/apk/keys`）與兩個套件來源 URL，因此
`opkg install` / `apk add` 開箱即可使用。

> 注意：目前兩個套件來源都不產生 `autocore-x86` / `autocore-arm`；它們僅在
> 匯入的套件中存在時才會加入預設套件清單，否則略過（在 25.x 的 apk 下，缺少套件會導致建置失敗）。

## 🛠 運作方式

1. 透過 `downloads.openwrt.org/.versions.json` 將 `version` 解析為最新穩定版
   （失敗時退回解析目錄清單）
2. 下載 `openwrt-imagebuilder-<version>-<arch>.Linux-x86_64.tar.zst`，並以官方
   `sha256sums` 驗證（支援快取，重試一次）
3. 解壓縮 ImageBuilder
4. 寫入 `files/`：`/etc/banner`、`/etc/openwrt_build.json`、產生的
   `99-custom.sh`，以及套件來源簽署公鑰
5. 從兩個套件來源的 `opkg` 分支 sparse-clone `openwrt-<version>/<arch>` 目錄
6. 將 `.ipk` / `.apk` 套件以扁平方式匯入 `packages/`，依名稱去重
7. 在 25.x 上手動產生 `packages.adb` 索引並停用建置時的簽署檢查
   （上游 issue #23154）；失敗即中止建置
8. 組裝套件清單：共用套件 + 版本專屬套件組（apk / opkg）+
   網頁伺服器 + 主題 + 您的套件，並去重
9. 執行 `make image PROFILE=... PACKAGES=... FILES=... ROOTFS_PARTSIZE=...`；失敗時將
   `Unknown package` / `unable to select` 行彙整為單一錯誤訊息
10. 輸出 `firmware_dir` / `firmware_files` / `main_image_sha256` / `manifest_path`

## ✅ 自我測試（CI）

`.github/workflows/selftest.yml` 在每次 push 與 pull request 時建置**兩條真實路徑 — 24.x（opkg）與
25.x（apk）**，並驗證：

- 產出檔案存在，`firmware_files` 中每個檔案皆可讀取，`main_image_sha256` 為 64 個十六進位字元
- manifest 包含 `luci-theme-argon` / `luci-app-argon-config` / `dnsmasq-full` /
  `luci-app-ttyd` / `luci-app-quickfile` / `luci-nginx`，且 `dnsmasq` 已被取代
- rootfs 包含 `/etc/banner`、`/etc/openwrt_build.json` 與
  `/etc/uci-defaults/99-custom.sh`，且無殘留的 `__PLACEHOLDER__`
- 版本專屬套件正確：24.x 有 `libustream-openssl` 且無 `apk`；
  25.x 有 `apk-openssl`

## ❓ 常見問題

**24 還是 25 — 該選哪個系列？**
`25` 是預設值，使用 apk；`24` 使用 opkg。兩者都會自動解析為該系列的最新穩定版，
且都涵蓋在自我測試中。

**建置以 "unable to select packages" 失敗 — 為什麼？**
最終清單中的某個套件名稱在該版本/架構下不存在。記錄末尾的錯誤摘要會列出
可疑的名稱；請對照兩個套件來源與您所用系列的官方儲存庫確認。

**可以在多次執行之間保留 ImageBuilder 下載嗎？**
可以 — 以 `actions/cache` 快取 `~/.cache/imagebuilder`；命中快取時可跳過
約 40 MB 的下載。

## 🙏 致謝

- [OpenWrt](https://openwrt.org/) — 官方 ImageBuilder 與發行版本
- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) 與
  [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) — 已簽署的套件來源

## 📄 授權

[MIT](LICENSE)
