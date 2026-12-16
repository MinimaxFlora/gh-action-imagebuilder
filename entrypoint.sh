#!/usr/bin/env bash
# =============================================================================
#  Build OpenWrt firmware with a downloaded ImageBuilder tarball
# -----------------------------------------------------------------------------
#  No Docker involved: the official openwrt-imagebuilder tarball is downloaded
#  from downloads.openwrt.org and built directly on the runner.
#
#  Steps:
#    1.  Validate inputs (single arch table / version series / package format)
#    2.  Resolve the OpenWrt release version (.versions.json, HTML fallback)
#    3.  Download + sha256 verify + extract the ImageBuilder tarball
#    4.  Prepare files/ (build manifest, uci-defaults, banner, signing key)
#    5.  Import third-party packages (.ipk / .apk) from the helloworld +
#        package feeds (opkg branch) into packages/
#    6.  Assemble the package list (version-conditional defaults)
#    7.  make image (with readable failure diagnostics)
#    8.  Expose outputs (firmware_dir / firmware_files / manifest / sha256)
# =============================================================================
set -euo pipefail

# -----------------------------------------------------------------------------
# 0. ANSI colors + action info
# -----------------------------------------------------------------------------
C_RESET='\033[0m'
C_BOLD='\033[1m'
C_DIM='\033[2m'
C_GREEN='\033[32m'
C_CYAN='\033[36m'
C_YELLOW='\033[33m'

ACTION_NAME="gh-action-imagebuilder"
ACTION_AUTHOR="MinimaxFlora"
ACTION_REF="${GITHUB_ACTION_REF:-refs/heads/main}"
ACTION_VERSION="${ACTION_REF##*/}"          # refs/tags/v8.0 -> v8.0
[[ "${ACTION_VERSION}" == "main" ]] && ACTION_VERSION="dev"

# -----------------------------------------------------------------------------
# 1. Inputs (injected as environment variables by action.yml)
# -----------------------------------------------------------------------------
ARCH_RAW="${INPUT_ARCH:-x86-64}"
VERSION="${INPUT_VERSION:-25}"                  # 25 / 24 (series) or exact X.Y.Z
PROFILE="${INPUT_PROFILE:-generic}"
ROOTFS_PARTSIZE="${INPUT_ROOTFS_PARTSIZE:-1024}"
LAN_IP="${INPUT_LAN_IP:-192.168.1.1}"
PPPOE_ACCOUNT="${INPUT_PPPOE_ACCOUNT:-}"
PPPOE_PASSWORD="${INPUT_PPPOE_PASSWORD:-}"
ROOT_PASSWORD="${INPUT_ROOT_PASSWORD:-}"
USER_PACKAGES="${INPUT_PACKAGES:-}"
WEB_SERVER="${INPUT_WEB_SERVER:-uhttpd}"        # uhttpd / nginx
THEME="${INPUT_THEME:-argon}"                   # argon/vantage/aurora/design/shadcn/fluent
# 第三方源：openwrt_helloworld + openwrt_package 两仓 opkg 分支直接克隆；
# 固件内写入两源已上线域名（两源同一把签名公钥，key/ 预置）
FEED_REPOS=(
  "openwrt_helloworld|https://github.com/MinimaxFlora/openwrt_helloworld.git|https://opkg.tatalvpai.vip"
  "openwrt_package|https://github.com/MinimaxFlora/openwrt_package.git|https://package.tatalvpai.vip"
)

WORKSPACE="${GITHUB_WORKSPACE:?GITHUB_WORKSPACE is required}"
ACTION_PATH="${GITHUB_ACTION_PATH:?GITHUB_ACTION_PATH is required}"
: "${GITHUB_OUTPUT:=/dev/stdout}"

# QuickFile 依赖 nginx：packages 里出现 quickfile 时强制 nginx
if grep -qi "quickfile" <<<"${USER_PACKAGES}"; then
  if [[ "${WEB_SERVER}" != "nginx" ]]; then
    echo -e "${C_YELLOW}>>${C_RESET} 检测到 packages 含 quickfile（依赖 nginx），web_server 由 ${WEB_SERVER} 自动切换为 nginx"
    WEB_SERVER="nginx"
  fi
fi

OPENWRT_DL="https://downloads.openwrt.org/releases"
VERSIONS_JSON="https://downloads.openwrt.org/.versions.json"

# -----------------------------------------------------------------------------
# 1b. 架构表：一张表 = 目标目录 / 插件源目录 / 平台族 / IB 主机后缀
#     新增架构只需加一行，不再分别维护三张 map 和多处 case。
# -----------------------------------------------------------------------------
# arch|target/subtarget|feed 架构目录|平台族|IB 主机后缀
ARCH_ROWS=$(
  cat <<'EOF'
x86-64|x86/64|x86_64|x86|Linux-x86_64
x86-generic|x86/generic|x86_64|x86|Linux-x86_64
x86-geode|x86/geode|x86_64|x86|Linux-x86_64
x86-legacy|x86/legacy|x86_64|x86|Linux-x86_64
rockchip-armv8|rockchip/armv8|aarch64_generic|rockchip|Linux-x86_64
EOF
)

# 旧别名兼容
case "${ARCH_RAW}" in
  x86)      ARCH="x86-64" ;;
  rockchip) ARCH="rockchip-armv8" ;;
  *)        ARCH="${ARCH_RAW}" ;;
esac

ARCH_ROW="$(grep -m1 "^${ARCH}|" <<<"${ARCH_ROWS}" || true)"
if [[ -z "${ARCH_ROW}" ]]; then
  echo "::error::不支持的 arch: ${ARCH_RAW}"
  echo "可用值: $(cut -d'|' -f1 <<<"${ARCH_ROWS}" | paste -sd, -)"
  exit 1
fi
IFS='|' read -r _ IB_SUBDIR FEED_FOLDER PLATFORM IB_HOSTSUFFIX <<<"${ARCH_ROW}"

echo ""
echo -e "  ${C_CYAN}${C_BOLD}◆ OpenWrt ImageBuilder${C_RESET}"
echo -e "  ${C_DIM}${ACTION_NAME} · ${ACTION_VERSION} · ${ACTION_AUTHOR}${C_RESET}"
echo ""
echo -e "  ${C_GREEN}${C_BOLD}构建参数${C_RESET}"
printf "  ${C_YELLOW}%-10s${C_RESET} %s\n" "架构" "${ARCH_RAW} → ${ARCH} (${IB_SUBDIR})"
printf "  ${C_YELLOW}%-10s${C_RESET} %s\n" "版本" "${VERSION}"
printf "  ${C_YELLOW}%-10s${C_RESET} %s\n" "profile" "${PROFILE}"
printf "  ${C_YELLOW}%-10s${C_RESET} %s MB\n" "rootfs" "${ROOTFS_PARTSIZE}"
printf "  ${C_YELLOW}%-10s${C_RESET} %s\n" "LAN IP" "${LAN_IP}"
printf "  ${C_YELLOW}%-10s${C_RESET} %s / %s\n" "Web/主题" "${WEB_SERVER}" "${THEME}"
printf "  ${C_YELLOW}%-10s${C_RESET} %s\n" "PPPoE" "$([[ -n "${PPPOE_ACCOUNT}" && -n "${PPPOE_PASSWORD}" ]] && echo yes || echo no)"
printf "  ${C_YELLOW}%-10s${C_RESET} %s\n" "root 密码" "$([[ -n "${ROOT_PASSWORD}" ]] && echo '已设置（只写入哈希）' || echo '保持空密码')"
echo ""

# -----------------------------------------------------------------------------
# 2. Resolve the OpenWrt release version
#    24 / 25 -> .versions.json 该系列最新稳定版（失败回退抓目录列表）
#    X.Y.Z   -> 固定版本
# -----------------------------------------------------------------------------
detect_latest_from_json() {
  local series="$1"
  curl -fsS --connect-timeout 15 --retry 3 --retry-delay 3 "${VERSIONS_JSON}" 2>/dev/null \
    | python3 -c 'import json,sys;d=json.load(sys.stdin);print("\n".join(d.get("versions_list") or []))' 2>/dev/null \
    | grep -E "^${series}\.[0-9]+\.[0-9]+$" | sort -V | tail -1 || true
}

detect_latest_from_html() {
  local series="$1"
  curl -fsS --connect-timeout 15 --retry 3 --retry-delay 3 "${OPENWRT_DL}/" 2>/dev/null \
    | grep -oE 'href="[0-9]+\.[0-9]+\.[0-9]+/"' \
    | grep -oE "${series}\.[0-9]+\.[0-9]+" | sort -V | tail -1 || true
}

if [[ "${VERSION}" =~ ^[0-9]+$ ]]; then
  echo -e "${C_CYAN}>>${C_RESET} 自动检测 OpenWrt v${VERSION}.* 系列最新稳定版..."
  LATEST="$(detect_latest_from_json "${VERSION}")"
  [[ -n "${LATEST}" ]] || LATEST="$(detect_latest_from_html "${VERSION}")"
  if [[ -n "${LATEST}" ]]; then
    VERSION="${LATEST}"
    echo -e "${C_CYAN}>>${C_RESET} 检测到最新版本: ${VERSION}"
  else
    echo "::error::未检测到 OpenWrt v${VERSION}.* 系列版本（已尝试 .versions.json 与目录列表）"
    exit 1
  fi
elif [[ ! "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::version 取值非法: ${VERSION}（应为 24 / 25 / 24.10.8 这类）"
  exit 1
fi

# 包格式：25.x 起 apk，24.x 仍是 opkg；两源 opkg 分支按 openwrt-<major.minor>/<arch> 组织
if [[ "${VERSION}" == 25* ]]; then
  PKG_FORMAT="apk"
else
  PKG_FORMAT="ipk"
fi
FEED_DIR="openwrt-${VERSION%.*}/${FEED_FOLDER}"
echo -e "${C_CYAN}>>${C_RESET} 第三方包格式 .${PKG_FORMAT} · 两源 opkg 分支目录 ${FEED_DIR}"

# -----------------------------------------------------------------------------
# 3. Download + verify + extract the ImageBuilder tarball
#    - 缓存到 $IMAGEBUILDER_CACHE（默认 ~/.cache/imagebuilder），CI 里配
#      actions/cache 命中后省掉整包下载
#    - 官方 sha256sums 校验；缓存损坏会自动重下一次
# -----------------------------------------------------------------------------
TARBALL="openwrt-imagebuilder-${VERSION}-${ARCH}.${IB_HOSTSUFFIX}.tar.zst"
BASE_URL="${OPENWRT_DL}/${VERSION}/targets/${IB_SUBDIR}"
URL="${BASE_URL}/${TARBALL}"

IB_DIR="${WORKSPACE}/.imagebuilder"
rm -rf "${IB_DIR}"
mkdir -p "${IB_DIR}/files/etc/uci-defaults"

SHA_URL="${BASE_URL}/sha256sums"
EXPECTED="$(curl -fsSL --retry 3 --connect-timeout 15 "${SHA_URL}" 2>/dev/null \
            | awk -v f="${TARBALL}" '$2==f || $2=="*"f {print $1}' | head -1 || true)"
[[ -n "${EXPECTED}" ]] || echo "::warning::没有拿到 ${TARBALL} 的官方校验和，退化为仅检查文件大小"

verify_tarball() {
  local f="$1"
  [[ -s "${f}" ]] || return 1
  if [[ -n "${EXPECTED}" ]]; then
    [[ "$(sha256sum "${f}" | awk '{print $1}')" == "${EXPECTED}" ]]
  else
    (( $(wc -c < "${f}") > 10485760 ))   # 没有校验和时至少挡掉半截文件
  fi
}

fetch_tarball() {
  local f="$1"
  curl -fL --retry 3 --retry-delay 5 --connect-timeout 20 -o "${f}.part" "${URL}" \
    && mv -f "${f}.part" "${f}"
}

IB_CACHE="${IMAGEBUILDER_CACHE:-${HOME:-/tmp}/.cache/imagebuilder}"
if mkdir -p "${IB_CACHE}" 2>/dev/null && [[ -w "${IB_CACHE}" ]]; then
  CACHED="${IB_CACHE}/${TARBALL}"
  if [[ -f "${CACHED}" ]] && verify_tarball "${CACHED}"; then
    echo -e "${C_CYAN}>>${C_RESET} 命中 ImageBuilder 缓存: ${CACHED}"
  else
    echo -e "${C_CYAN}>>${C_RESET} 下载 ImageBuilder: ${URL}"
    rm -f "${CACHED}"
    fetch_tarball "${CACHED}"
    if ! verify_tarball "${CACHED}"; then
      echo "::warning::缓存文件校验失败，重试下载一次"
      rm -f "${CACHED}"
      fetch_tarball "${CACHED}"
      verify_tarball "${CACHED}" || { echo "::error::ImageBuilder 下载校验失败: ${URL}"; exit 1; }
    fi
  fi
  ln -f "${CACHED}" "${IB_DIR}/imagebuilder.tar.zst" 2>/dev/null \
    || cp -f "${CACHED}" "${IB_DIR}/imagebuilder.tar.zst"
else
  echo -e "${C_CYAN}>>${C_RESET} 下载 ImageBuilder: ${URL}"
  fetch_tarball "${IB_DIR}/imagebuilder.tar.zst"
  verify_tarball "${IB_DIR}/imagebuilder.tar.zst" \
    || { echo "::error::ImageBuilder 下载校验失败: ${URL}"; exit 1; }
fi
echo -e "${C_CYAN}>>${C_RESET} sha256 校验通过 (${TARBALL})"

echo -e "${C_CYAN}>>${C_RESET} 解压 ImageBuilder..."
tar --no-same-owner --zstd -xf "${IB_DIR}/imagebuilder.tar.zst" -C "${IB_DIR}"
rm -f "${IB_DIR}/imagebuilder.tar.zst"

IB_ROOT="$(find "${IB_DIR}" -maxdepth 1 -type d -name 'openwrt-imagebuilder-*' | head -1)"
if [[ -z "${IB_ROOT}" ]]; then
  echo "::error::ImageBuilder 解压失败，未找到 openwrt-imagebuilder-* 目录"
  exit 1
fi
echo -e "${C_CYAN}>>${C_RESET} ImageBuilder 目录: ${IB_ROOT}"

# 25.12 ImageBuilder 的 GetABISuffix 用 awk -F= 取 $2，tags 同时含
# openwrt:abiversion=<v> 与 openwrt:section=<s> 时会拼出 "openwrt:section"
# 这个不存在的包名（如 libustream-openssl），apk 直接报 unable to select。
# 只提取 abiversion 的值，修掉该解析 bug（24.x 无此函数，替换不到也不报错）。
if [[ "${PKG_FORMAT}" == "apk" ]]; then
  python3 - "${IB_ROOT}/Makefile" <<'PYEOF'
import sys
path = sys.argv[1]
content = open(path, encoding='utf-8').read()
old = "grep openwrt:abiversion | awk -F= '{print $$2; exit}'"
new = "grep -o 'openwrt:abiversion=[^ ]*' | head -1 | cut -d= -f2"
if old in content:
    open(path, 'w', encoding='utf-8').write(content.replace(old, new))
    print('已修补 ImageBuilder GetABISuffix 解析')
else:
    print('::warning::未找到 GetABISuffix 旧解析，跳过修补（上游可能已修复）')
PYEOF
fi

# 第三方软件包目录必须 = ImageBuilder 的 PACKAGE_DIR（${IB_ROOT}/packages）；
# 放到 IB_ROOT 的兄弟目录时 make image 读不到，apk/opkg 会报 unable to select。
PKG_DIR_PATH="${IB_ROOT}/packages"
mkdir -p "${PKG_DIR_PATH}"

# runner 用户接管目录权限（tar 内 owner 为 1000）
if [[ "$(id -u)" != "0" ]]; then
  sudo chown -R "$(id -u):$(id -g)" "${IB_ROOT}" "${IB_DIR}/files" "${PKG_DIR_PATH}" 2>/dev/null || true
fi

# -----------------------------------------------------------------------------
# 4. files/ 内容：构建溯源、首启脚本、登录横幅、签名公钥
# -----------------------------------------------------------------------------
# 4a. 构建溯源：设备上 cat /etc/openwrt_build.json 就知道这版固件从哪来
python3 - "${IB_DIR}/files/etc/openwrt_build.json" <<PYEOF
import json, os, sys, datetime
data = {
    "repo": os.environ.get("GITHUB_REPOSITORY", "local"),
    "run_id": os.environ.get("GITHUB_RUN_ID", "0"),
    "sha": os.environ.get("GITHUB_SHA", "local"),
    "action": "${ACTION_NAME} ${ACTION_VERSION}",
    "openwrt": "${VERSION}",
    "arch": "${ARCH}",
    "profile": "${PROFILE}",
    "web_server": "${WEB_SERVER}",
    "theme": "${THEME}",
    "built_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
}
open(sys.argv[1], "w", encoding="utf-8").write(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
PYEOF

# 4b. 可选片段：默认管理地址
LAN_BLOCK=""
if [[ -n "${LAN_IP}" ]]; then
  LAN_BLOCK="uci set network.lan.ipaddr='${LAN_IP}'
uci set network.lan.netmask='255.255.255.0'"
fi

# 4c. 可选片段：PPPoE 拨号
PPPOE_BLOCK=""
if [[ -n "${PPPOE_ACCOUNT}" && -n "${PPPOE_PASSWORD}" ]]; then
  PPPOE_BLOCK="uci set network.wan.proto='pppoe'
uci set network.wan.username='${PPPOE_ACCOUNT}'
uci set network.wan.password='${PPPOE_PASSWORD}'"
fi

# 4d. 可选片段：root 密码 —— 构建期算哈希，镜像内不留明文
ROOT_PW_BLOCK="# root 密码：未设置，保持默认空密码"
if [[ -n "${ROOT_PASSWORD}" ]]; then
  if ! command -v openssl >/dev/null 2>&1; then
    echo "::error::设置 root_password 需要 openssl，当前 runner 缺少该命令"
    exit 1
  fi
  ROOT_HASH="$(openssl passwd -6 "${ROOT_PASSWORD}")"
  ROOT_PW_BLOCK="# root 密码：构建期生成的 SHA-512 哈希，镜像内不含明文
sed -i 's|^root:[^:]*:|root:${ROOT_HASH}:|' /etc/shadow"
  unset ROOT_HASH
fi

# 4e. 可选片段：nginx（WEB_SERVER=nginx 时启用）
NGINX_BLOCK="# nginx：未启用"
if [[ "${WEB_SERVER}" == "nginx" ]]; then
  NGINX_BLOCK="# nginx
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
service nginx restart"
fi

# 4f. 从模板生成 99-custom.sh（Python 做占位符替换，避免多行 sed 转义问题）
UCI_SCRIPT="${IB_DIR}/files/etc/uci-defaults/99-custom.sh"
python3 - "${ACTION_PATH}/files/etc/uci-defaults/99-custom.sh" "${UCI_SCRIPT}" \
  "${LAN_BLOCK}" "${PPPOE_BLOCK}" "${ROOT_PW_BLOCK}" "${NGINX_BLOCK}" \
  "${VERSION}" "${ROOTFS_PARTSIZE}" "${FEED_DIR}" <<'PYEOF'
import sys
tmpl, out, lan, pppoe, rootpw, nginx, ver, partsize, feeddir = sys.argv[1:10]
content = open(tmpl, encoding='utf-8').read()
pairs = (
    ('__LAN_BLOCK__', lan),
    ('__PPPOE_BLOCK__', pppoe),
    ('__ROOT_PW_BLOCK__', rootpw),
    ('__NGINX_BLOCK__', nginx),
    ('__OPENWRT_VERSION__', ver),
    ('__ROOTFS_PARTSIZE__', partsize),
    ('__FEED_DIR__', feeddir),
)
for key, val in pairs:
    if key not in content:
        raise SystemExit('模板缺少占位符 %s' % key)
    content = content.replace(key, val)
open(out, 'w', encoding='utf-8').write(content)
PYEOF
chmod +x "${UCI_SCRIPT}"

# 4g. SSH 登录横幅
cp -f "${ACTION_PATH}/files/etc/banner" "${IB_DIR}/files/etc/banner"

# 4h. 签名公钥：唯一来源是仓库 key/，按包格式各放一把
if [[ "${PKG_FORMAT}" == "apk" ]]; then
  mkdir -p "${IB_DIR}/files/etc/apk/keys"
  cp -f "${ACTION_PATH}/key/key-build.pem" "${IB_DIR}/files/etc/apk/keys/key-build.pem"
  echo -e "${C_CYAN}>>${C_RESET} 已预置 apk 签名公钥: /etc/apk/keys/key-build.pem"
else
  mkdir -p "${IB_DIR}/files/etc/opkg/keys"
  cp -f "${ACTION_PATH}/key/key-build.pub" "${IB_DIR}/files/etc/opkg/keys/key-build.pub"
  echo -e "${C_CYAN}>>${C_RESET} 已预置 opkg 签名公钥: /etc/opkg/keys/key-build.pub"
fi

echo -e "${C_CYAN}>>${C_RESET} 已写入构建信息 /etc/openwrt_build.json 与登录横幅 /etc/banner"
[[ -n "${LAN_IP}" ]] && echo -e "${C_CYAN}>>${C_RESET} 已写入默认管理地址 ${LAN_IP}"
[[ -n "${PPPOE_ACCOUNT}" && -n "${PPPOE_PASSWORD}" ]] && echo -e "${C_CYAN}>>${C_RESET} 已写入 PPPoE 拨号配置"
[[ -n "${ROOT_PASSWORD}" ]] && echo -e "${C_CYAN}>>${C_RESET} 已写入 root 密码哈希（首次启动生效）"
true

# -----------------------------------------------------------------------------
# 5. Import third-party packages into packages/
#    两源（helloworld + package）opkg 分支 sparse 克隆 openwrt-<版本>/<arch>
#    目录，.ipk/.apk 平铺导入；重叠包（v2ray-geoip/geosite）按包名去重，
#    先导入的 helloworld 优先。
# -----------------------------------------------------------------------------
clone_feed() {
  local url="$1" dest="$2" folder="$3"
  rm -rf "${dest}"
  if git clone -q --depth=1 --filter=blob:none --sparse --branch opkg "${url}" "${dest}" 2>/dev/null \
     && (cd "${dest}" && git sparse-checkout set "${folder}" >/dev/null 2>&1); then
    return 0
  fi
  rm -rf "${dest}"
  git clone -q --depth=1 --branch opkg "${url}" "${dest}" 2>/dev/null
}

# 包名提取：ipk 为 <name>_<version>_<arch>.ipk；apk 为 <name>-<version>.apk
pkg_name_of() {
  local base="${1##*/}"
  if [[ "${base}" == *.ipk ]]; then
    echo "${base%%_*}"
  else
    base="${base%.apk}"
    echo "${base}" | sed -E 's/-[0-9].*//' 
  fi
}

declare -A IMPORTED_PKGS=()
IMPORTED_COUNT=0
for feed in "${FEED_REPOS[@]}"; do
  IFS='|' read -r feed_name feed_url _feed_host <<<"${feed}"
  dest="${IB_DIR}/feed-${feed_name}"
  if ! clone_feed "${feed_url}" "${dest}" "${FEED_DIR}"; then
    echo "::warning::克隆 ${feed_name} opkg 分支失败，跳过该源"
    continue
  fi
  src_dir="${dest}/${FEED_DIR}"
  if [[ ! -d "${src_dir}" ]]; then
    echo "::warning::${feed_name} opkg 分支中未找到 ${FEED_DIR} 目录，跳过该源"
    continue
  fi
  count=0
  shopt -s nullglob
  for f in "${src_dir}"/*."${PKG_FORMAT}"; do
    name="$(pkg_name_of "${f}")"
    [[ -n "${IMPORTED_PKGS[${name}]:-}" ]] && continue
    cp -f "${f}" "${PKG_DIR_PATH}/"
    IMPORTED_PKGS["${name}"]=1
    count=$((count + 1))
  done
  shopt -u nullglob
  IMPORTED_COUNT=$((IMPORTED_COUNT + count))
  echo -e "${C_CYAN}>>${C_RESET} 已从 ${feed_name} 导入 ${count} 个 .${PKG_FORMAT} 包 (${FEED_DIR})"
done
echo -e "${C_CYAN}>>${C_RESET} 第三方包合计导入 ${IMPORTED_COUNT} 个（按包名去重）"

EXPECTED_EXT=".${PKG_FORMAT}"
shopt -s nullglob
PKG_FILES=( "${PKG_DIR_PATH}"/*"${EXPECTED_EXT}" )
shopt -u nullglob
echo -e "${C_CYAN}>>${C_RESET} packages/ 内容: ${#PKG_FILES[@]} 个 ${EXPECTED_EXT}"

# -----------------------------------------------------------------------------
# 6. Assemble the package list
#    共有包 + 版本专属包（apk / opkg 各一套），不把 25.x 的包名塞进 24.x
# -----------------------------------------------------------------------------
DEFAULT_PACKAGES=(
  "-dnsmasq"
  "dnsmasq-full"
  "luci-compat"
  "ip-full"
  "kmod-tun"
  "kmod-inet-diag"
  "kmod-nft-tproxy"
  "kmod-nft-socket"
  "luci-app-ttyd"
  "luci-i18n-ttyd-zh-cn"
  "luci-i18n-base-zh-cn"
  "luci-i18n-firewall-zh-cn"
  "openssh-sftp-server"
)

if [[ "${PKG_FORMAT}" == "apk" ]]; then
  # apk-tools 3：换 openssl 变体（apk-* 只存在于 25.x）
  DEFAULT_PACKAGES+=("-apk-mbedtls" "-libustream-mbedtls")
  DEFAULT_PACKAGES+=("apk-openssl" "libustream-openssl")
  DEFAULT_PACKAGES+=("luci-i18n-package-manager-zh-cn")
else
  # opkg：只换 libustream，不碰 apk-*
  DEFAULT_PACKAGES+=("-libustream-mbedtls" "libustream-openssl")
fi

# 不拨号时去掉 ppp，省镜像体积
if [[ -z "${PPPOE_ACCOUNT}" || -z "${PPPOE_PASSWORD}" ]]; then
  DEFAULT_PACKAGES+=("-ppp" "-ppp-mod-pppoe")
fi

if [[ "${WEB_SERVER}" == "nginx" ]]; then
  DEFAULT_PACKAGES+=( "luci-nginx" )
else
  DEFAULT_PACKAGES+=( "luci" )
fi

case "${THEME,,}" in
  "vantage") THEME_PACKAGES="luci-theme-vantage luci-app-vantage" ;;
  "aurora") THEME_PACKAGES="luci-theme-aurora luci-app-aurora-config luci-i18n-aurora-config-zh-cn" ;;
  "design") THEME_PACKAGES="luci-theme-design" ;;
  "shadcn") THEME_PACKAGES="luci-theme-shadcn" ;;
  "fluent") THEME_PACKAGES="luci-theme-fluent luci-i18n-fluent-zh-cn" ;;
  *)        THEME="argon"
            THEME_PACKAGES="luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn" ;;
esac
DEFAULT_PACKAGES+=( ${THEME_PACKAGES} )
echo -e "${C_CYAN}>>${C_RESET} 已选择主题: ${THEME} → ${THEME_PACKAGES}"

AUTOCORE_PACKAGE=""
case "${PLATFORM}" in
  x86)      AUTOCORE_PACKAGE="autocore-x86" ;;
  rockchip) AUTOCORE_PACKAGE="autocore-arm" ;;
esac
# 两源当前不产出 autocore（package 源码有但目标限定未进 feed），
# 导入包里存在才加入，避免 25.x apk 缺包硬失败 / 24.x 静默缺包
if [[ -n "${AUTOCORE_PACKAGE}" && -n "${IMPORTED_PKGS[${AUTOCORE_PACKAGE}]:-}" ]]; then
  DEFAULT_PACKAGES+=( "${AUTOCORE_PACKAGE}" )
  echo -e "${C_CYAN}>>${C_RESET} 已添加硬件信息包: ${AUTOCORE_PACKAGE}"
elif [[ -n "${AUTOCORE_PACKAGE}" ]]; then
  echo -e "${C_YELLOW}>>${C_RESET} 两源无 ${AUTOCORE_PACKAGE} 包，跳过硬件信息包"
fi

PACKAGES="${DEFAULT_PACKAGES[*]}"
[[ -n "${USER_PACKAGES}" ]] && PACKAGES="${PACKAGES} ${USER_PACKAGES}"

# 去重（保序），避免重复条目触发重复依赖告警
PACKAGES="$(printf '%s\n' ${PACKAGES} | awk '!seen[$0]++' | paste -sd' ' -)"
echo -e "${C_CYAN}>>${C_RESET} 最终软件包列表:"
echo "    ${PACKAGES}"

# -----------------------------------------------------------------------------
# 6.5 luci-app-openclash：内置 mihomo 内核 + GeoIP/GeoSite
# -----------------------------------------------------------------------------
if grep -q "luci-app-openclash" <<<"${PACKAGES}"; then
  echo -e "${C_CYAN}>>${C_RESET} 已选择 luci-app-openclash，内置 OpenClash 内核与规则数据"
  mkdir -p "${IB_DIR}/files/etc/openclash/core"

  META_URL=""
  case "${PLATFORM}" in
    x86)      META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz" ;;
    rockchip) META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-arm64.tar.gz" ;;
    *)        echo "::warning::不支持的平台 ${PLATFORM}，跳过 OpenClash 内核下载" ;;
  esac

  if [[ -n "${META_URL}" ]]; then
    echo -e "${C_CYAN}>>${C_RESET} 下载 mihomo 内核..."
    if curl -fsSL --retry 3 --connect-timeout 20 "${META_URL}" \
         | tar xOvz > "${IB_DIR}/files/etc/openclash/core/clash_meta" 2>/dev/null \
       && [[ -s "${IB_DIR}/files/etc/openclash/core/clash_meta" ]]; then
      chmod +x "${IB_DIR}/files/etc/openclash/core/clash_meta"
      echo -e "${C_CYAN}>>${C_RESET} 内核: $(wc -c < "${IB_DIR}/files/etc/openclash/core/clash_meta") 字节"
    else
      echo "::warning::OpenClash 内核下载失败"
      rm -f "${IB_DIR}/files/etc/openclash/core/clash_meta"
    fi
  fi

  echo -e "${C_CYAN}>>${C_RESET} 下载 GeoIP / GeoSite 规则数据..."
  if curl -fsSL --retry 3 --connect-timeout 20 \
       -o "${IB_DIR}/files/etc/openclash/GeoIP.dat" \
       "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"; then
    echo -e "${C_CYAN}>>${C_RESET} GeoIP.dat: $(wc -c < "${IB_DIR}/files/etc/openclash/GeoIP.dat") 字节"
  else
    echo "::warning::GeoIP.dat 下载失败"
  fi
  if curl -fsSL --retry 3 --connect-timeout 20 \
       -o "${IB_DIR}/files/etc/openclash/GeoSite.dat" \
       "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"; then
    echo -e "${C_CYAN}>>${C_RESET} GeoSite.dat: $(wc -c < "${IB_DIR}/files/etc/openclash/GeoSite.dat") 字节"
  else
    echo "::warning::GeoSite.dat 下载失败"
  fi
fi

# -----------------------------------------------------------------------------
# 7. 25.x (apk)：生成 packages.adb 索引并关闭构建期签名校验
#    25.12 ImageBuilder 内部 mkndx 静默失败（官方 issue #23154），必须手动生成
# -----------------------------------------------------------------------------
if [[ "${EXPECTED_EXT}" == ".apk" ]] && (( ${#PKG_FILES[@]} > 0 )); then
  echo -e "${C_CYAN}>>${C_RESET} 检测到 ${#PKG_FILES[@]} 个第三方 .apk 包，准备 apk 索引..."
  APK_BIN="${IB_ROOT}/staging_dir/host/bin/apk"
  if [[ ! -x "${APK_BIN}" ]]; then
    APK_BIN="$(command -v apk 2>/dev/null || true)"
  fi
  if [[ -z "${APK_BIN}" || ! -x "${APK_BIN}" ]]; then
    echo "::error::未找到 apk 工具，无法为第三方 .apk 生成索引"
    exit 1
  fi
  # 关闭构建期签名校验（本地 packages/ 是临时源；运行期仍按 /etc/apk/keys 校验）
  if [[ -f "${IB_ROOT}/.config" ]]; then
    sed -i 's/^CONFIG_SIGNATURE_CHECK=.*/CONFIG_SIGNATURE_CHECK=/' "${IB_ROOT}/.config" 2>/dev/null || true
    echo -e "${C_CYAN}>>${C_RESET} 已关闭构建期 CONFIG_SIGNATURE_CHECK"
  fi
  if (cd "${PKG_DIR_PATH}" && "${APK_BIN}" mkndx --allow-untrusted -o packages.adb ./*.apk) >/dev/null 2>&1; then
    echo -e "${C_CYAN}>>${C_RESET} 已生成 packages/packages.adb（未签名索引，${#PKG_FILES[@]} 包）"
  else
    echo "::error::apk 索引生成失败，第三方包无法安装（中断构建，避免产出半成品固件）"
    exit 1
  fi
fi

# -----------------------------------------------------------------------------
# 8. Build the firmware
# -----------------------------------------------------------------------------
cd "${IB_ROOT}"
BUILD_LOG="${WORKSPACE}/imagebuilder-build.log"
if ! make image \
      PROFILE="${PROFILE}" \
      PACKAGES="${PACKAGES}" \
      FILES="${IB_DIR}/files" \
      ROOTFS_PARTSIZE="${ROOTFS_PARTSIZE}" 2>&1 | tee "${BUILD_LOG}"; then
  echo ""
  echo "::error::构建失败。可疑包名/依赖如下（24.x 用 opkg，25.x 用 apk，包名不通用）："
  grep -E "Unknown package|Cannot install package|unable to select packages|no such package" \
    "${BUILD_LOG}" | sort -u | sed 's/^/   /' >&2 || true
  echo "   完整日志: ${BUILD_LOG}" >&2
  exit 1
fi

# opkg 只打一行 "Unknown package" 就继续，必须显式提示缺包
if grep -qE "Unknown package|unable to select packages" "${BUILD_LOG}"; then
  echo "::warning::构建中出现未知包（已跳过，固件里不会有它们）："
  grep -E "Unknown package|no such package" "${BUILD_LOG}" | sort -u | sed 's/^/   /' || true
fi

echo ""
echo -e "  ${C_GREEN}${C_BOLD}✅ Build completed successfully${C_RESET}"
echo -e "  ${C_DIM}${ACTION_NAME} · ${ACTION_VERSION} · ${ACTION_AUTHOR}${C_RESET}"
echo ""

# -----------------------------------------------------------------------------
# 9. Expose outputs
# -----------------------------------------------------------------------------
FIRMWARE_DIR="${IB_ROOT}/bin/targets"
if [[ ! -d "${FIRMWARE_DIR}" ]]; then
  echo "::error::构建结束但没有 ${FIRMWARE_DIR}"
  exit 1
fi

MANIFEST_PATH="$(find "${FIRMWARE_DIR}" -type f -name '*.manifest' | head -1 || true)"

# 可刷机镜像：优先 *combined*.img.gz，退化为任意 img.gz
mapfile -t MAIN_IMAGES < <(
  find "${FIRMWARE_DIR}" -type f -name '*combined*.img.gz' ! -name '*rootfs*' | sort
)
if (( ${#MAIN_IMAGES[@]} == 0 )); then
  mapfile -t MAIN_IMAGES < <(find "${FIRMWARE_DIR}" -type f -name '*.img.gz' ! -name '*rootfs*' | sort)
fi
if (( ${#MAIN_IMAGES[@]} == 0 )); then
  echo "::error::没有找到任何 .img.gz 产物"
  exit 1
fi

MAIN_SHA="$(sha256sum "${MAIN_IMAGES[0]}" | awk '{print $1}')"
TOTAL_SIZE="$(du -cb "${MAIN_IMAGES[@]}" 2>/dev/null | tail -1 | awk '{print $1}' || echo 0)"

{
  echo "firmware_dir=${FIRMWARE_DIR}"
  echo "manifest_path=${MANIFEST_PATH}"
  echo "main_image_path=${MAIN_IMAGES[0]}"
  echo "main_image_sha256=${MAIN_SHA}"
  echo "firmware_files<<__MULTILINE_EOF__"
  printf '%s\n' "${MAIN_IMAGES[@]}"
  echo "__MULTILINE_EOF__"
} >> "${GITHUB_OUTPUT}"

echo -e "${C_CYAN}>>${C_RESET} 固件输出目录: ${FIRMWARE_DIR}"
echo -e "${C_CYAN}>>${C_RESET} 可刷机镜像 ${#MAIN_IMAGES[@]} 个，合计 $(( ${TOTAL_SIZE:-0} / 1024 / 1024 )) MB:"
printf '     %s\n' "${MAIN_IMAGES[@]}"
echo -e "${C_CYAN}>>${C_RESET} 主镜像 sha256: ${MAIN_SHA}"
