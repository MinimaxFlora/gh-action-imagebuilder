<p align="center">
  <img src="assets/banner-ja.jpg" alt="gh-action-imagebuilder" width="100%">
</p>

<p align="center">
  <strong>OpenWrt 24.10 / 25.12 · 公式 ImageBuilder · GitHub Actions による自動ビルド</strong>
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
  <a href="README_zh.md">简体中文</a> · <a href="README_zh_TW.md">繁體中文</a> · <a href="README.md">English</a> · 日本語 · <a href="README_ko.md">한국어</a>
</p>

<p align="center">
  <a href="#-クイックスタート"><strong>クイックスタート</strong></a> ·
  <a href="#-入力パラメータ"><strong>入力パラメータ</strong></a> ·
  <a href="#-サードパーティパッケージ"><strong>パッケージフィード</strong></a> ·
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/releases"><strong>リリース</strong></a>
</p>

---

[downloads.openwrt.org](https://downloads.openwrt.org/releases/) から**公式 ImageBuilder** を
ダウンロードしてカスタマイズ済み OpenWrt ファームウェアをビルドする GitHub Composite Action です
— Docker 不要、ソースからのフルビルドも不要。24.x / 25.x 系の最新安定版を自動検出し、
LAN IP、root パスワード、PPPoE、LuCI テーマ、Web サーバー、サードパーティパッケージを組み込みます。

## ✨ 特長

|  |  |
| --- | --- |
| 📦 **Docker 不要** | 公式の `openwrt-imagebuilder` tarball をダウンロードし、公式 `sha256sums` で検証して、ランナー上で直接 `make image` を実行します |
| 🔄 **バージョン自動検出** | `version: 24` または `25` を指定するだけで、その系列の最新安定版を公式 `.versions.json` から読み取ります — バージョン番号のメンテナンスは不要です |
| ⚡ **キャッシュ対応** | `~/.cache/imagebuilder` にヒットすればダウンロードをスキップします（`actions/cache` で永続化してください） |
| 🖥️ **ターゲット** | `x86-64`、`x86-generic`、`x86-geode`、`x86-legacy`、`rockchip-armv8` |
| 🌐 **Web サーバー** | `uhttpd`（デフォルト、`luci` をインストール）または `nginx`（`luci-nginx` をインストールし、初回起動時の nginx 設定も同梱）；QuickFile を選択すると自動的に nginx に切り替わります |
| 🎨 **LuCI テーマ** | 7 種類のプリセット — `argon`（デフォルト）、`vantage`、`aurora`、`design`、`shadcn`、`fluent`、`carbon` — テーマ + 設定パッケージに対応付けられます |
| 🔑 **シークレットは秘匿** | root パスワードは SHA-512 ハッシュとしてのみ埋め込まれ、PPPoE 認証情報はリポジトリのシークレットから取得します |
| 📦 **サードパーティパッケージ** | 署名済みの [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) および [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) フィードからインポートされ、共通の署名鍵がファームウェアに事前インストールされます |
| 🧾 **追跡可能** | ファームウェア内の `/etc/openwrt_build.json` にリポジトリ、コミット、run id、アクションのバージョン、OpenWrt のバージョン、プロファイル、テーマ、ビルド時刻が記録されます |

## 🚀 クイックスタート

自分のワークフローからアクションを参照してください：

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
          arch: x86-64            # ターゲットアーキテクチャ
          version: 25             # 25 (apk) または 24 (opkg)、最新安定版を自動検出
          profile: generic        # デバイス PROFILE
          rootfs_partsize: 1024   # パッケージ用スペース（MB、デフォルト 1024）
          lan_ip: 192.168.1.1     # デフォルトの管理 IP
          web_server: uhttpd      # uhttpd（デフォルト）または nginx
          theme: argon            # LuCI テーマプリセット
          root_password: ${{ secrets.ROOT_PASSWORD }}   # 任意、ハッシュのみ
          packages: luci-app-openclash luci-app-passwall   # 追加パッケージ、スペース区切り

      - name: Upload firmware
        uses: MinimaxFlora/action-gh-release@v1.0
        with:
          # firmware_files には書き込み可能な combined イメージのみが含まれます
          files: ${{ steps.build.outputs.firmware_files }}
```

## 🧩 入力パラメータ

| 入力 | 必須 | デフォルト | 説明 |
| --- | --- | --- | --- |
| `arch` | ✅ | `x86-64` | ターゲットアーキテクチャ：`x86-64` / `x86-generic` / `x86-geode` / `x86-legacy` / `rockchip-armv8` |
| `version` | ❌ | `25` | `25`（apk）または `24`（opkg）；最新安定版を自動検出。`24.10.8` のような正確なバージョンも指定できます |
| `profile` | ❌ | `generic` | デバイス PROFILE（例：`friendlyarm_nanopi-r4s`） |
| `rootfs_partsize` | ❌ | `1024` | ルートファイルシステムのパーティションサイズ（MB）。デフォルトではイメージを小さく保ちます；パッケージ用スペースがもっと必要な場合は大きくしてください |
| `lan_ip` | ❌ | `192.168.1.1` | デフォルトの管理 IP。初回起動時に uci-defaults 経由で書き込まれます |
| `web_server` | ❌ | `uhttpd` | `uhttpd`（デフォルト、`luci` をインストール）または `nginx`（`luci-nginx` + 初回起動時の nginx 設定をインストール） |
| `theme` | ❌ | `argon` | LuCI テーマプリセット：`argon` / `vantage` / `aurora` / `design` / `shadcn` / `fluent` / `carbon`；未設定または無効な値の場合は argon にフォールバックします |
| `root_password` | ❌ | *(空)* | ファームウェアの root パスワード；SHA-512 ハッシュのみが埋め込まれます。空の場合はデフォルトの空パスワードのままです |
| `pppoe_account` | ❌ | *(空)* | ブロードバンドのアカウント；アカウントとパスワードの両方が設定された場合のみ PPPoE が有効になり、それ以外は WAN は DHCP のままです；`packages` に明示した `ppp` 関連パッケージは保持されます |
| `pppoe_password` | ❌ | *(空)* | ブロードバンドのパスワード；リポジトリのシークレットから渡してください |
| `packages` | ❌ | *(空)* | 追加パッケージ、**スペース区切り** |

## 📤 出力

| 出力 | 説明 |
| --- | --- |
| `firmware_dir` | ファームウェアの出力ディレクトリ（`<workspace>/.imagebuilder/.../bin/targets`） |
| `firmware_files` | 書き込み可能なイメージの**複数行**リスト（`*combined*.img.gz`、なければ `*img.gz` にフォールバック） |
| `main_image_path` | プライマリイメージの絶対パス |
| `main_image_sha256` | プライマリイメージの SHA256。書き込み前の検証用 |
| `manifest_path` | ファームウェア内の全パッケージを列挙する `.manifest` ファイルのパス |

## 🌐 Web サーバー（`web_server`）

| 値 | パッケージ | 初回起動時の設定 |
| --- | --- | --- |
| `uhttpd`（デフォルト） | `luci` | なし（システムのデフォルト） |
| `nginx` | `luci-nginx` | nginx の uci 設定が自動的に書き込まれます：80 / `[::]:80` でリッスン、`conf.d/*.locations` をインクルード、アクセスログ無効、その後 `service nginx restart` を実行 |

> 💡 **自動切り替え**：`packages` に QuickFile（`luci-app-quickfile` /
> `quickfile` / `luci-i18n-quickfile-zh-cn`）が含まれている場合、QuickFile が nginx に
> 依存しているため、ビルドは自動的に nginx に切り替わります — `web_server` を自分で
> 設定する必要はありません。

## 🎨 LuCI テーマ（`theme`）

大文字・小文字は区別されず、デフォルトは `argon` です；未設定または無効な値の場合は argon にフォールバックします。

| プリセット | インストールされるパッケージ |
| --- | --- |
| `argon`（デフォルト） | `luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn` |
| `vantage` | `luci-theme-vantage luci-app-vantage luci-i18n-vantage-zh-cn luci-i18n-vantage-theme-zh-cn` |
| `aurora` | `luci-theme-aurora luci-app-aurora-config luci-i18n-aurora-config-zh-cn` |
| `design` | `luci-theme-design` |
| `shadcn` | `luci-theme-shadcn` |
| `fluent` | `luci-theme-fluent luci-i18n-fluent-zh-cn` |
| `carbon` | `luci-theme-carbon luci-i18n-carbon-zh-cn` |

## 🔧 初回起動時の設定

リポジトリ内のテンプレート `files/etc/uci-defaults/99-custom.sh` からプレースホルダー置換により
生成され、初回起動時に一度だけ実行されます：

- デフォルトの管理 IP（`network.lan.ipaddr`）
- root パスワードのハッシュ（任意）
- PPPoE ダイヤルアップ（任意）
- nginx の設定（`web_server: nginx` の場合）
- ttyd / dropbear にすべてのインターフェースからアクセス可能。ttyd メニューはシステム配下（order 50）
- ZeroWrt のシステム識別情報（`openwrt_release` / `os-release`）、ホスト名 `ZeroWrt`
- LuCI 診断先 `www.qq.com`、タイムゾーン `Asia/Shanghai` と中国 NTP サーバー、
  コンソール/cron ログレベル、ファイアウォールのフローオフロード
- zram-swap がある場合、zram を RAM の 1/4・`lz4` に設定
- bash ログインシェル（bash-completion、GNU coreutils、nano を既定で同梱）、カラープロンプト、/opt の PATH 追加（sbwml/r4s_build_script 相当）
- 公式フィードを Tencent ミラー（`mirrors.cloud.tencent.com/openwrt`）に切り替え
- helloworld + package + docker フィードの URL を冪等に書き込み

## 📦 サードパーティパッケージ

パッケージは統一されたレイアウトを持つ 2 つの署名済みフィードから取得されます；各リポジトリの
`opkg` ブランチはバージョンとアーキテクチャごとに整理されています：

- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) → `https://opkg.tatalvpai.vip`
- [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) → `https://package.tatalvpai.vip`
- [openwrt_docker](https://github.com/MinimaxFlora/openwrt_docker) → `https://docker.tatalvpai.vip`

```
opkg branch
├── openwrt-24.10/<arch>/   # .ipk + Packages/Packages.gz/Packages.sig
└── openwrt-25.12/<arch>/   # .apk + packages.adb/index.json
    # arch = x86_64 / aarch64_generic / aarch64_cortex-a53
```

ビルド時には、対応する `openwrt-<version>/<arch>` ディレクトリが両方の `opkg` ブランチから
スパースクローンされ、`.ipk` / `.apk` ファイルが ImageBuilder の `packages/` ディレクトリに
フラットにインポートされます；重複するパッケージ（`v2ray-geoip` / `v2ray-geosite`）は
名前で重複排除され、helloworld が優先されます。

| `arch` 入力 | インポートされるディレクトリ |
| --- | --- |
| x86 ファミリー（`x86-64` など） | `openwrt-<version>/x86_64/` |
| `rockchip-armv8` | `openwrt-<version>/aarch64_generic/` |

ファームウェアにはフィード共通の**署名公開鍵**（24.x → `/etc/opkg/keys`、
25.x → `/etc/apk/keys`）と両フィードの URL も同梱されているため、
`opkg install` / `apk add` がそのまま使えます。

> 注意：どちらのフィードも現在 `autocore-x86` / `autocore-arm` を生成していません；
> これらはインポートされたパッケージに存在する場合のみデフォルトのパッケージリストに
> 追加され、存在しない場合はスキップされます（25.x の apk ではパッケージの欠落は致命的な失敗になります）。

## 🛠 仕組み

1. `downloads.openwrt.org/.versions.json` 経由で `version` を最新安定版に解決します
   （失敗時はディレクトリ一覧のスクレイピングにフォールバック）
2. `openwrt-imagebuilder-<version>-<arch>.Linux-x86_64.tar.zst` をダウンロードし、公式の
   `sha256sums` で検証します（キャッシュ対応、1 回リトライ）
3. ImageBuilder を展開します
4. `files/` を書き込みます：`/etc/banner`、`/etc/openwrt_build.json`、生成された
   `99-custom.sh`、フィードの署名公開鍵
5. 両フィードの `opkg` ブランチから `openwrt-<version>/<arch>` ディレクトリをスパースクローンします
6. `.ipk` / `.apk` パッケージを `packages/` にフラットにインポートし、名前で重複排除します
7. 25.x では `packages.adb` インデックスを手動で生成し、ビルド時の署名チェックを無効化します
   （上流 issue #23154）；失敗した場合はビルドを中止します
8. パッケージリストを組み立てます：共通パッケージ + バージョン固有セット（apk / opkg）+
   Web サーバー + テーマ + あなたのパッケージ、重複排除済み
9. `make image PROFILE=... PACKAGES=... FILES=... ROOTFS_PARTSIZE=...` を実行します；失敗時は
   `Unknown package` / `unable to select` の行が 1 つのエラーに集約されます
10. `firmware_dir` / `firmware_files` / `main_image_sha256` / `manifest_path` を出力します

## ✅ セルフテスト（CI）

`.github/workflows/selftest.yml` は push とプルリクエストのたびに **24.x（opkg）と
25.x（apk）の両方の実際のパス**をビルドし、次を検証します：

- アーティファクトが存在し、`firmware_files` 内のすべてのファイルが読み取り可能で、`main_image_sha256` が 64 文字の16進数であること
- マニフェストに `luci-theme-argon` / `luci-app-argon-config` / `dnsmasq-full` /
  `luci-app-ttyd` / `luci-app-quickfile` / `luci-nginx` が含まれ、`dnsmasq` が置き換えられていること
- rootfs に `/etc/banner`、`/etc/openwrt_build.json`、
  `/etc/uci-defaults/99-custom.sh` が含まれ、未置換の `__PLACEHOLDER__` が残っていないこと
- バージョン固有パッケージが正しいこと：24.x には `libustream-openssl` があり `apk` がなく；
  25.x には `apk-openssl` があること

## ❓ よくある質問

**24 と 25 — どちらの系列を選ぶべきですか？**
`25` がデフォルトで apk を使用し、`24` は opkg を使用します。どちらもその系列の最新安定版に
自動的に解決され、どちらもセルフテストでカバーされています。

**ビルドが "unable to select packages" で失敗しました — なぜですか？**
最終リスト内のパッケージ名が、そのバージョン/アーキテクチャには存在しません。
ログ末尾のエラーサマリーに疑わしい名前が列挙されます；2 つのフィードと、あなたの系列向けの
公式リポジトリで確認してください。

**実行間で ImageBuilder のダウンロードを保持できますか？**
はい — `actions/cache` で `~/.cache/imagebuilder` をキャッシュしてください；キャッシュヒット時は
約 40 MB のダウンロードをスキップします。

## 🙏 謝辞

- [OpenWrt](https://openwrt.org/) — 公式 ImageBuilder とリリース
- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) および
  [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) — 署名済みパッケージフィード

## 📄 ライセンス

[MIT](LICENSE)
