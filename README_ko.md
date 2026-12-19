<p align="center">
  <img src="assets/banner-ko.jpg" alt="gh-action-imagebuilder" width="100%">
</p>

<p align="center">
  <strong>OpenWrt 24.10 / 25.12 · 공식 ImageBuilder · GitHub Actions 자동 빌드</strong>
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
  <a href="README_zh.md">简体中文</a> · <a href="README_zh_TW.md">繁體中文</a> · <a href="README.md">English</a> · <a href="README_ja.md">日本語</a> · 한국어
</p>

<p align="center">
  <a href="#-빠른-시작"><strong>빠른 시작</strong></a> ·
  <a href="#-입력"><strong>입력</strong></a> ·
  <a href="#-서드파티-패키지"><strong>패키지 피드</strong></a> ·
  <a href="https://github.com/MinimaxFlora/gh-action-imagebuilder/releases"><strong>릴리스</strong></a>
</p>

---

[downloads.openwrt.org](https://downloads.openwrt.org/releases/)에서 **공식 ImageBuilder**를
다운로드해 맞춤형 OpenWrt 펌웨어를 빌드하는 GitHub Composite Action입니다
— Docker도, 전체 소스 빌드도 필요 없습니다. 24.x / 25.x 계열의 최신 안정 릴리스를 자동 감지하고
LAN IP, root 비밀번호, PPPoE, LuCI 테마, 웹 서버, 서드파티 패키지를 함께 내장합니다.

## ✨ 주요 기능

|  |  |
| --- | --- |
| 📦 **Docker 불필요** | 공식 `openwrt-imagebuilder` tarball을 다운로드하고 공식 `sha256sums`로 검증한 뒤, 러너에서 직접 `make image`를 실행합니다 |
| 🔄 **버전 자동 감지** | `version: 24` 또는 `25`로 설정하면 해당 계열의 최신 안정 릴리스를 공식 `.versions.json`에서 읽어옵니다 — 유지 관리할 버전 번호가 없습니다 |
| ⚡ **캐시 지원** | `~/.cache/imagebuilder`에 캐시가 있으면 다운로드를 건너뜁니다(`actions/cache`로 유지하세요) |
| 🖥️ **타깃** | `x86-64`, `x86-generic`, `x86-geode`, `x86-legacy`, `rockchip-armv8` |
| 🌐 **웹 서버** | `uhttpd`(기본값, `luci` 설치) 또는 `nginx`(`luci-nginx` 설치, 첫 부팅 시 nginx 설정 포함); QuickFile을 선택하면 자동으로 nginx로 전환됩니다 |
| 🎨 **LuCI 테마** | 7가지 프리셋 — `argon`(기본값), `vantage`, `aurora`, `design`, `shadcn`, `fluent`, `carbon` — 테마 + 설정 패키지로 매핑됩니다 |
| 🔑 **시크릿 보호** | root 비밀번호는 SHA-512 해시로만 내장되며, PPPoE 자격 증명은 저장소 시크릿에서 가져옵니다 |
| 📦 **서드파티 패키지** | 서명된 [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) 및 [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) 피드에서 가져오며, 공유 서명 키가 펌웨어에 미리 설치됩니다 |
| 🧾 **추적 가능** | 펌웨어 내 `/etc/openwrt_build.json`에 저장소, 커밋, run id, 액션 버전, OpenWrt 버전, 프로필, 테마, 빌드 시각이 기록됩니다 |

## 🚀 빠른 시작

자신의 워크플로에서 액션을 참조하세요:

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
          arch: x86-64            # 타깃 아키텍처
          version: 25             # 25(apk) 또는 24(opkg), 최신 안정 릴리스 자동 감지
          profile: generic        # 장치 PROFILE
          rootfs_partsize: 1024   # 패키지 공간(MB, 기본값 1024)
          lan_ip: 192.168.1.1     # 기본 관리 IP
          web_server: uhttpd      # uhttpd(기본값) 또는 nginx
          theme: argon            # LuCI 테마 프리셋
          root_password: ${{ secrets.ROOT_PASSWORD }}   # 선택 사항, 해시만 저장
          packages: luci-app-openclash luci-app-passwall   # 추가 패키지, 공백으로 구분

      - name: Upload firmware
        uses: MinimaxFlora/action-gh-release@v1.0
        with:
          # firmware_files에는 플래싱 가능한 combined 이미지만 포함됩니다
          files: ${{ steps.build.outputs.firmware_files }}
```

## 🧩 입력

| 입력 | 필수 | 기본값 | 설명 |
| --- | --- | --- | --- |
| `arch` | ✅ | `x86-64` | 타깃 아키텍처: `x86-64` / `x86-generic` / `x86-geode` / `x86-legacy` / `rockchip-armv8` |
| `version` | ❌ | `25` | `25`(apk) 또는 `24`(opkg); 최신 안정 릴리스 자동 감지. `24.10.8` 같은 정확한 버전도 사용할 수 있습니다 |
| `profile` | ❌ | `generic` | 장치 PROFILE(예: `friendlyarm_nanopi-r4s`) |
| `rootfs_partsize` | ❌ | `1024` | 루트 파일 시스템 파티션 크기(MB). 기본값은 이미지를 작게 유지합니다; 패키지 공간이 더 필요하면 늘리세요 |
| `lan_ip` | ❌ | `192.168.1.1` | 기본 관리 IP, 첫 부팅 시 uci-defaults를 통해 기록됩니다 |
| `web_server` | ❌ | `uhttpd` | `uhttpd`(기본값, `luci` 설치) 또는 `nginx`(`luci-nginx` + 첫 부팅 시 nginx 설정 설치) |
| `theme` | ❌ | `argon` | LuCI 테마 프리셋: `argon` / `vantage` / `aurora` / `design` / `shadcn` / `fluent` / `carbon`; 설정하지 않거나 잘못된 값이면 argon으로 대체됩니다 |
| `root_password` | ❌ | *(비어 있음)* | 펌웨어 root 비밀번호; SHA-512 해시만 내장됩니다. 비워 두면 기본 빈 비밀번호가 유지됩니다 |
| `pppoe_account` | ❌ | *(비어 있음)* | 브로드밴드 계정; 계정과 비밀번호가 모두 설정된 경우에만 PPPoE가 활성화되며, 그렇지 않으면 WAN은 DHCP로 유지됩니다; `packages`에 명시한 `ppp` 관련 패키지는 유지됩니다 |
| `pppoe_password` | ❌ | *(비어 있음)* | 브로드밴드 비밀번호; 저장소 시크릿에서 전달하세요 |
| `packages` | ❌ | *(비어 있음)* | 추가 패키지, **공백으로 구분** |

## 📤 출력

| 출력 | 설명 |
| --- | --- |
| `firmware_dir` | 펌웨어 출력 디렉터리(`<workspace>/.imagebuilder/.../bin/targets`) |
| `firmware_files` | 플래싱 가능한 이미지의 **여러 줄** 목록(`*combined*.img.gz`, 없으면 `*img.gz`로 대체) |
| `main_image_path` | 기본 이미지의 절대 경로 |
| `main_image_sha256` | 기본 이미지의 SHA256, 플래싱 전 검증용 |
| `manifest_path` | 펌웨어 내 모든 패키지를 나열하는 `.manifest` 파일의 경로 |

## 🌐 웹 서버(`web_server`)

| 값 | 패키지 | 첫 부팅 설정 |
| --- | --- | --- |
| `uhttpd`(기본값) | `luci` | 없음(시스템 기본값) |
| `nginx` | `luci-nginx` | nginx uci 설정이 자동으로 기록됩니다: 80 / `[::]:80`에서 수신, `conf.d/*.locations` 포함, 액세스 로그 끄기, 이후 `service nginx restart` 실행 |

> 💡 **자동 전환**: `packages`에 QuickFile(`luci-app-quickfile` /
> `quickfile` / `luci-i18n-quickfile-zh-cn`)이 포함되어 있으면, QuickFile이 nginx에
> 의존하므로 빌드가 스스로 nginx로 전환됩니다 — `web_server`를 직접 설정할 필요가 없습니다.

## 🎨 LuCI 테마(`theme`)

대소문자를 구분하지 않으며 기본값은 `argon`입니다; 설정하지 않거나 잘못된 값이면 argon으로 대체됩니다.

| 프리셋 | 설치되는 패키지 |
| --- | --- |
| `argon`(기본값) | `luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn` |
| `vantage` | `luci-theme-vantage luci-app-vantage luci-i18n-vantage-zh-cn luci-i18n-vantage-theme-zh-cn` |
| `aurora` | `luci-theme-aurora luci-app-aurora-config luci-i18n-aurora-config-zh-cn` |
| `design` | `luci-theme-design` |
| `shadcn` | `luci-theme-shadcn` |
| `fluent` | `luci-theme-fluent luci-i18n-fluent-zh-cn` |
| `carbon` | `luci-theme-carbon luci-i18n-carbon-zh-cn` |

## 🔧 첫 부팅 설정

저장소 내 템플릿 `files/etc/uci-defaults/99-custom.sh`에서 플레이스홀더 치환으로
생성되며, 첫 부팅 시 한 번 실행됩니다:

- 기본 관리 IP(`network.lan.ipaddr`)
- root 비밀번호 해시(선택 사항)
- PPPoE 다이얼업(선택 사항)
- nginx 설정(`web_server: nginx`인 경우)
- ttyd / dropbear에 모든 인터페이스에서 접근 가능; ttyd 메뉴는 시스템 아래(order 50)
- ZeroWrt 시스템 식별 정보(`openwrt_release` / `os-release`), 호스트 이름 `ZeroWrt`
- LuCI 진단 대상 `www.qq.com`, 시간대 `Asia/Shanghai`와 중국 NTP 서버,
  콘솔/cron 로그 레벨, 방화벽 플로우 오프로딩
- zram-swap이 있으면 zram을 RAM의 1/4, `lz4`로 설정
- bash 로그인 셸(기본 bash-completion, GNU coreutils, nano 포함), 컬러 프롬프트, /opt PATH 추가(sbwml/r4s_build_script 동등)
- 공식 피드를 Tencent 미러(`mirrors.cloud.tencent.com/openwrt`)로 전환
- helloworld + package + docker 피드 URL을 멱등하게 기록

## 📦 서드파티 패키지

패키지는 통합된 레이아웃을 가진 두 개의 서명된 피드에서 가져옵니다; 각 저장소의
`opkg` 브랜치는 버전과 아키텍처별로 구성되어 있습니다:

- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) → `https://opkg.tatalvpai.vip`
- [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) → `https://package.tatalvpai.vip`
- [openwrt_docker](https://github.com/MinimaxFlora/openwrt_docker) → `https://docker.tatalvpai.vip`

```
opkg branch
├── openwrt-24.10/<arch>/   # .ipk + Packages/Packages.gz/Packages.sig
└── openwrt-25.12/<arch>/   # .apk + packages.adb/index.json
    # arch = x86_64 / aarch64_generic / aarch64_cortex-a53
```

빌드 시 일치하는 `openwrt-<version>/<arch>` 디렉터리를 두 `opkg` 브랜치에서
스파스 클론하고 `.ipk` / `.apk` 파일을 ImageBuilder `packages/` 디렉터리에
평탄하게 가져옵니다; 겹치는 패키지(`v2ray-geoip` /
`v2ray-geosite`)는 이름으로 중복 제거되며 helloworld가 우선합니다.

| `arch` 입력 | 가져오는 디렉터리 |
| --- | --- |
| x86 계열(`x86-64` 등) | `openwrt-<version>/x86_64/` |
| `rockchip-armv8` | `openwrt-<version>/aarch64_generic/` |

펌웨어에는 피드의 공유 **서명 공개 키**
(24.x → `/etc/opkg/keys`, 25.x → `/etc/apk/keys`)와 두 피드 URL도 포함되어 있어
`opkg install` / `apk add`를 바로 사용할 수 있습니다.

> 참고: 현재 두 피드 모두 `autocore-x86` / `autocore-arm`을 생성하지 않습니다;
> 가져온 패키지에 있을 때만 기본 패키지 목록에 추가되고, 없으면 건너뜁니다
> (25.x의 apk에서는 패키지가 없으면 치명적인 실패가 됩니다).

## 🛠 동작 방식

1. `downloads.openwrt.org/.versions.json`을 통해 `version`을 최신 안정 릴리스로 해석합니다
   (실패 시 디렉터리 목록 스크레이핑으로 대체)
2. `openwrt-imagebuilder-<version>-<arch>.Linux-x86_64.tar.zst`를 다운로드하고 공식
   `sha256sums`로 검증합니다(캐시 지원, 1회 재시도)
3. ImageBuilder를 압축 해제합니다
4. `files/`를 기록합니다: `/etc/banner`, `/etc/openwrt_build.json`, 생성된
   `99-custom.sh`, 피드 서명 공개 키
5. 두 피드의 `opkg` 브랜치에서 `openwrt-<version>/<arch>` 디렉터리를 스파스 클론합니다
6. `.ipk` / `.apk` 패키지를 `packages/`에 평탄하게 가져오고 이름으로 중복 제거합니다
7. 25.x에서는 `packages.adb` 인덱스를 수동으로 생성하고 빌드 시 서명 검사를 비활성화합니다
   (업스트림 이슈 #23154); 실패하면 빌드를 중단합니다
8. 패키지 목록을 조립합니다: 공통 패키지 + 버전별 세트(apk / opkg) +
   웹 서버 + 테마 + 사용자 패키지, 중복 제거 완료
9. `make image PROFILE=... PACKAGES=... FILES=... ROOTFS_PARTSIZE=...`를 실행합니다; 실패 시
   `Unknown package` / `unable to select` 줄을 하나의 오류로 요약합니다
10. `firmware_dir` / `firmware_files` / `main_image_sha256` / `manifest_path`를 출력합니다

## ✅ 자체 테스트(CI)

`.github/workflows/selftest.yml`은 푸시와 풀 리퀘스트마다 **24.x(opkg)와
25.x(apk) 두 가지 실제 경로를 모두** 빌드하고 다음을 검증합니다:

- 아티팩트가 존재하고, `firmware_files`의 모든 파일을 읽을 수 있으며, `main_image_sha256`가 64자리 16진수인지
- 매니페스트에 `luci-theme-argon` / `luci-app-argon-config` / `dnsmasq-full` /
  `luci-app-ttyd` / `luci-app-quickfile` / `luci-nginx`가 포함되고 `dnsmasq`가 교체되었는지
- rootfs에 `/etc/banner`, `/etc/openwrt_build.json`,
  `/etc/uci-defaults/99-custom.sh`가 포함되고 남은 `__PLACEHOLDER__`가 없는지
- 버전별 패키지가 올바른지: 24.x에는 `libustream-openssl`이 있고 `apk`가 없으며;
  25.x에는 `apk-openssl`이 있는지

## ❓ 자주 묻는 질문

**24와 25 중 어느 계열을 선택해야 하나요?**
`25`가 기본값이며 apk를 사용하고, `24`는 opkg를 사용합니다. 둘 다 해당 계열의 최신 안정
릴리스로 자동 해석되며, 둘 다 자체 테스트로 검증됩니다.

**빌드가 "unable to select packages"로 실패했습니다 — 왜인가요?**
최종 목록의 패키지 이름이 해당 버전/아키텍처에 존재하지 않는 경우입니다.
로그 끝의 오류 요약에 의심스러운 이름이 나열됩니다; 두 피드와 해당 계열의
공식 저장소에서 확인하세요.

**실행 간에 ImageBuilder 다운로드를 유지할 수 있나요?**
예 — `actions/cache`로 `~/.cache/imagebuilder`를 캐시하세요; 캐시가 있으면
약 40 MB 다운로드를 건너뜁니다.

## 🙏 감사의 말

- [OpenWrt](https://openwrt.org/) — 공식 ImageBuilder와 릴리스
- [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) 및
  [openwrt_package](https://github.com/MinimaxFlora/openwrt_package) — 서명된 패키지 피드

## 📄 라이선스

[MIT](LICENSE)
