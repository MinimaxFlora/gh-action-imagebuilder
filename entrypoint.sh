#!/usr/bin/env bash
set -euo pipefail

C_RESET='\033[0m'
C_BOLD='\033[1m'
C_DIM='\033[2m'
C_GREEN='\033[32m'
C_CYAN='\033[36m'
C_YELLOW='\033[33m'
C_MAGENTA='\033[35m'
C_RED='\033[31m'
if [[ -n "${NO_COLOR:-}" ]]; then
  C_RESET='' C_BOLD='' C_DIM='' C_GREEN='' C_CYAN='' C_YELLOW='' C_MAGENTA='' C_RED=''
fi

START_TS="$(date +%s)"

log_section() {
  echo ""
  echo -e "${C_CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
  echo -e "  ${C_BOLD}$1${C_RESET}"
  echo -e "${C_CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
}
log_step() { echo -e "  ${C_CYAN}▸${C_RESET} $*"; }
log_ok()   { echo -e "  ${C_GREEN}✓${C_RESET} $*"; }
log_warn() { echo -e "  ${C_YELLOW}⚠${C_RESET} $*"; }
log_kv()   { printf "  ${C_YELLOW}%s${C_RESET} %s\n" "$1" "$2"; }
human_size() {
  local b="$1"
  if (( b >= 1073741824 )); then awk -v b="$b" 'BEGIN{printf "%.2f GB", b/1073741824}'
  elif (( b >= 1048576 )); then awk -v b="$b" 'BEGIN{printf "%.1f MB", b/1048576}'
  elif (( b >= 1024 )); then awk -v b="$b" 'BEGIN{printf "%.1f KB", b/1024}'
  else printf '%s B' "$b"; fi
}

ACTION_NAME="gh-action-imagebuilder"
ACTION_AUTHOR="MinimaxFlora"
ACTION_REF="${GITHUB_ACTION_REF:-refs/heads/main}"
ACTION_VERSION="${ACTION_REF##*/}"
[[ "${ACTION_VERSION}" == "main" ]] && ACTION_VERSION="dev"

ARCH_RAW="${INPUT_ARCH:-x86-64}"
VERSION="${INPUT_VERSION:-25}"
PROFILE="${INPUT_PROFILE:-generic}"
ROOTFS_PARTSIZE="${INPUT_ROOTFS_PARTSIZE:-1024}"
LAN_IP="${INPUT_LAN_IP:-192.168.1.1}"
PPPOE_ACCOUNT="${INPUT_PPPOE_ACCOUNT:-}"
PPPOE_PASSWORD="${INPUT_PPPOE_PASSWORD:-}"
ROOT_PASSWORD="${INPUT_ROOT_PASSWORD:-}"
USER_PACKAGES="${INPUT_PACKAGES:-}"
WEB_SERVER="${INPUT_WEB_SERVER:-uhttpd}"
THEME="${INPUT_THEME:-argon}"
# All feeds share one signing key (pre-installed from key/); feed domains are written into the firmware
FEED_REPOS=(
  "openwrt_helloworld|https://github.com/MinimaxFlora/openwrt_helloworld.git|https://opkg.tatalvpai.vip"
  "openwrt_package|https://github.com/MinimaxFlora/openwrt_package.git|https://package.tatalvpai.vip"
  "openwrt_docker|https://github.com/MinimaxFlora/openwrt_docker.git|https://docker.tatalvpai.vip"
)

WORKSPACE="${GITHUB_WORKSPACE:?GITHUB_WORKSPACE is required}"
ACTION_PATH="${GITHUB_ACTION_PATH:?GITHUB_ACTION_PATH is required}"
: "${GITHUB_OUTPUT:=/dev/stdout}"

# QuickFile depends on nginx, so its presence forces the switch
if grep -qi "quickfile" <<<"${USER_PACKAGES}"; then
  if [[ "${WEB_SERVER}" != "nginx" ]]; then
    log_warn "检测到 packages 含 quickfile（依赖 nginx），web_server 由 ${WEB_SERVER} 自动切换为 nginx"
    WEB_SERVER="nginx"
  fi
fi

OPENWRT_DL="https://downloads.openwrt.org/releases"
VERSIONS_JSON="https://downloads.openwrt.org/.versions.json"

# arch|target/subtarget|feed arch dir|platform family|ImageBuilder host suffix
ARCH_ROWS=$(
  cat <<'EOF'
x86-64|x86/64|x86_64|x86|Linux-x86_64
x86-generic|x86/generic|x86_64|x86|Linux-x86_64
x86-geode|x86/geode|x86_64|x86|Linux-x86_64
x86-legacy|x86/legacy|x86_64|x86|Linux-x86_64
rockchip-armv8|rockchip/armv8|aarch64_generic|rockchip|Linux-x86_64
EOF
)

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
echo -e "${C_CYAN}╭──────────────────────────────────────────────────────────╮${C_RESET}"
echo -e "${C_CYAN}│${C_RESET}  ${C_MAGENTA}${C_BOLD}◆ OpenWrt ImageBuilder${C_RESET}"
echo -e "${C_CYAN}│${C_RESET}  ${C_DIM}${ACTION_NAME} · ${ACTION_VERSION} · ${ACTION_AUTHOR}${C_RESET}"
echo -e "${C_CYAN}╰──────────────────────────────────────────────────────────╯${C_RESET}"
log_section "构建参数"
log_kv "架  构  " "${ARCH_RAW} → ${ARCH} (${IB_SUBDIR})"
log_kv "版  本  " "${VERSION}"
log_kv "profile " "${PROFILE}"
log_kv "rootfs  " "${ROOTFS_PARTSIZE} MB"
log_kv "LAN IP  " "${LAN_IP}"
log_kv "Web/主题" "${WEB_SERVER} / ${THEME}"
log_kv "PPPoE   " "$([[ -n "${PPPOE_ACCOUNT}" && -n "${PPPOE_PASSWORD}" ]] && echo yes || echo no)"
log_kv "root密码" "$([[ -n "${ROOT_PASSWORD}" ]] && echo '已设置（只写入哈希）' || echo '保持空密码')"

# Series resolves to the latest stable release: .versions.json first, directory listing as fallback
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

log_section "版本检测"
if [[ "${VERSION}" =~ ^[0-9]+$ ]]; then
  log_step "自动检测 OpenWrt v${VERSION}.* 系列最新稳定版..."
  LATEST="$(detect_latest_from_json "${VERSION}")"
  [[ -n "${LATEST}" ]] || LATEST="$(detect_latest_from_html "${VERSION}")"
  if [[ -n "${LATEST}" ]]; then
    VERSION="${LATEST}"
    log_step "检测到最新版本: ${VERSION}"
  else
    echo "::error::未检测到 OpenWrt v${VERSION}.* 系列版本（已尝试 .versions.json 与目录列表）"
    exit 1
  fi
elif [[ ! "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::version 取值非法: ${VERSION}（应为 24 / 25 / 24.10.8 这类）"
  exit 1
fi

# apk from 25.x, opkg on 24.x; feeds are laid out as openwrt-<major.minor>/<arch>
if [[ "${VERSION}" == 25* ]]; then
  PKG_FORMAT="apk"
else
  PKG_FORMAT="ipk"
fi
FEED_DIR="openwrt-${VERSION%.*}/${FEED_FOLDER}"
log_step "第三方包格式 .${PKG_FORMAT} · 三源 opkg 分支目录 ${FEED_DIR}"

log_section "下载 ImageBuilder"
# Cache hits skip the download; official sha256 is verified and a corrupt cache is re-downloaded once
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
    (( $(wc -c < "${f}") > 10485760 ))   # without a checksum, at least reject truncated files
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
    log_step "命中 ImageBuilder 缓存: ${CACHED}"
  else
    log_step "下载 ImageBuilder: ${URL}"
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
  log_step "下载 ImageBuilder: ${URL}"
  fetch_tarball "${IB_DIR}/imagebuilder.tar.zst"
  verify_tarball "${IB_DIR}/imagebuilder.tar.zst" \
    || { echo "::error::ImageBuilder 下载校验失败: ${URL}"; exit 1; }
fi
log_ok "sha256 校验通过 (${TARBALL})"

log_step "解压 ImageBuilder..."
tar --no-same-owner --zstd -xf "${IB_DIR}/imagebuilder.tar.zst" -C "${IB_DIR}"
rm -f "${IB_DIR}/imagebuilder.tar.zst"

IB_ROOT="$(find "${IB_DIR}" -maxdepth 1 -type d -name 'openwrt-imagebuilder-*' | head -1)"
if [[ -z "${IB_ROOT}" ]]; then
  echo "::error::ImageBuilder 解压失败，未找到 openwrt-imagebuilder-* 目录"
  exit 1
fi
log_step "ImageBuilder 目录: ${IB_ROOT}"

# 25.12 GetABISuffix misparses abiversion+section tags into a nonexistent package name.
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

content = open(path, encoding='utf-8').read()
# FormatPackages never resets pkg_ver; a =version constraint would leak to later packages.
old = "$(eval pkg_name:=$(firstword $(subst =, ,$(pkg))))"
if old in content and "pkg_ver:=)" not in content:
    content = content.replace(old, old + "\n  $(eval pkg_ver:=)", 1)
    open(path, 'w', encoding='utf-8').write(content)
    print('已修补 ImageBuilder FormatPackages 版本约束泄漏')
PYEOF
fi


# Packages outside PACKAGE_DIR are invisible to make image.
PKG_DIR_PATH="${IB_ROOT}/packages"
mkdir -p "${PKG_DIR_PATH}"

if [[ "$(id -u)" != "0" ]]; then
  sudo chown -R "$(id -u):$(id -g)" "${IB_ROOT}" "${IB_DIR}/files" "${PKG_DIR_PATH}" 2>/dev/null || true
fi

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

LAN_BLOCK=""
if [[ -n "${LAN_IP}" ]]; then
  LAN_BLOCK="uci set network.lan.ipaddr='${LAN_IP}'
uci set network.lan.netmask='255.255.255.0'"
fi

PPPOE_BLOCK=""
if [[ -n "${PPPOE_ACCOUNT}" && -n "${PPPOE_PASSWORD}" ]]; then
  PPPOE_BLOCK="uci set network.wan.proto='pppoe'
uci set network.wan.username='${PPPOE_ACCOUNT}'
uci set network.wan.password='${PPPOE_PASSWORD}'"
fi

# Hash at build time so no plaintext password enters the image
ROOT_PW_BLOCK="# root password: not set, keep the default empty password"
if [[ -n "${ROOT_PASSWORD}" ]]; then
  if ! command -v openssl >/dev/null 2>&1; then
    echo "::error::设置 root_password 需要 openssl，当前 runner 缺少该命令"
    exit 1
  fi
  ROOT_HASH="$(openssl passwd -6 "${ROOT_PASSWORD}")"
  ROOT_PW_BLOCK="# root password: SHA-512 hash generated at build time, no plaintext in the image
sed -i 's|^root:[^:]*:|root:${ROOT_HASH}:|' /etc/shadow"
  unset ROOT_HASH
fi

NGINX_BLOCK="# nginx: not enabled"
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

# Placeholder substitution in Python avoids multi-line sed escaping issues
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

cp -f "${ACTION_PATH}/files/etc/banner" "${IB_DIR}/files/etc/banner"
mkdir -p "${IB_DIR}/files/root"
cp -f "${ACTION_PATH}/files/root/.bashrc" "${ACTION_PATH}/files/root/.bash_profile" "${IB_DIR}/files/root/"

log_section "固件定制"
# key/ is the single source of signing public keys, one per package format
if [[ "${PKG_FORMAT}" == "apk" ]]; then
  mkdir -p "${IB_DIR}/files/etc/apk/keys"
  cp -f "${ACTION_PATH}/key/key-build.pem" "${IB_DIR}/files/etc/apk/keys/key-build.pem"
  log_ok "已预置 apk 签名公钥: /etc/apk/keys/key-build.pem"
else
  mkdir -p "${IB_DIR}/files/etc/opkg/keys"
  cp -f "${ACTION_PATH}/key/key-build.pub" "${IB_DIR}/files/etc/opkg/keys/key-build.pub"
  log_ok "已预置 opkg 签名公钥: /etc/opkg/keys/key-build.pub"
fi

log_ok "已写入构建信息 /etc/openwrt_build.json 与登录横幅 /etc/banner"
[[ -n "${LAN_IP}" ]] && log_ok "已写入默认管理地址 ${LAN_IP}"
[[ -n "${PPPOE_ACCOUNT}" && -n "${PPPOE_PASSWORD}" ]] && log_ok "已写入 PPPoE 拨号配置"
[[ -n "${ROOT_PASSWORD}" ]] && log_ok "已写入 root 密码哈希（首次启动生效）"
true

log_section "第三方软件包（helloworld + package + docker 三源）"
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

pkg_name_of() {
  local base="${1##*/}"
  if [[ "${base}" == *.ipk ]]; then
    echo "${base%%_*}"
  else
    base="${base%.apk}"
    echo "${base}" | sed -E 's/-[0-9].*//' 
  fi
}

pkg_version_of() {
  local base="${1##*/}" name
  name="$(pkg_name_of "${1}")"
  if [[ "${base}" == *.ipk ]]; then
    base="${base#*_}"
    echo "${base%%_*}"
  else
    base="${base%.apk}"
    echo "${base#"${name}"-}"
  fi
}

declare -A IMPORTED_PKGS=()
declare -A IMPORTED_VERSIONS=()
declare -A IMPORTED_FILES=()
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
    IMPORTED_VERSIONS["${name}"]="$(pkg_version_of "${f}")"
    IMPORTED_FILES["${name}"]="${f##*/}"
    count=$((count + 1))
  done
  shopt -u nullglob
  IMPORTED_COUNT=$((IMPORTED_COUNT + count))
  log_ok "已从 ${feed_name} 导入 ${count} 个 .${PKG_FORMAT} 包 (${FEED_DIR})"
done
log_ok "第三方包合计导入 ${IMPORTED_COUNT} 个（按包名去重）"

EXPECTED_EXT=".${PKG_FORMAT}"
shopt -s nullglob
PKG_FILES=( "${PKG_DIR_PATH}"/*"${EXPECTED_EXT}" )
shopt -u nullglob
log_step "packages/ 内容: ${#PKG_FILES[@]} 个 ${EXPECTED_EXT}"

DEFAULT_PACKAGES=(
  "-dnsmasq"
  "-luci-app-attendedsysupgrade"
  "-attendedsysupgrade-common"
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
  # bash login shell with GNU coreutils, mirroring sbwml/r4s_build_script
  "bash"
  "bash-completion"
  "nano"
  "coreutils"
  "coreutils-cat"
  "coreutils-chmod"
  "coreutils-chown"
  "coreutils-chroot"
  "coreutils-cp"
  "coreutils-date"
  "coreutils-dd"
  "coreutils-dircolors"
  "coreutils-ls"
  "coreutils-mkdir"
  "coreutils-mv"
  "coreutils-nproc"
  "coreutils-rm"
  "coreutils-sleep"
  "coreutils-timeout"
  "coreutils-truncate"
)

if [[ "${PKG_FORMAT}" == "apk" ]]; then
  # apk-* packages exist only on 25.x
  DEFAULT_PACKAGES+=("-apk-mbedtls" "-libustream-mbedtls")
  DEFAULT_PACKAGES+=("apk-openssl" "libustream-openssl")
  DEFAULT_PACKAGES+=("luci-i18n-package-manager-zh-cn")
else
  DEFAULT_PACKAGES+=("-libustream-mbedtls" "libustream-openssl")
fi

# Removal entries win over explicit packages, so only drop ppp when unrequested.
if [[ -z "${PPPOE_ACCOUNT}" || -z "${PPPOE_PASSWORD}" ]] &&
  [[ ! " ${USER_PACKAGES} " =~ [[:space:]](ppp|ppp-mod-pppoe|luci-proto-ppp)(=[^[:space:]]*)?[[:space:]] ]]; then
  DEFAULT_PACKAGES+=("-ppp" "-ppp-mod-pppoe")
fi

if [[ "${WEB_SERVER}" == "nginx" ]]; then
  DEFAULT_PACKAGES+=( "luci-nginx" )
else
  DEFAULT_PACKAGES+=( "luci" )
fi

case "${THEME,,}" in
  "vantage") THEME_PACKAGES="luci-theme-vantage luci-app-vantage luci-i18n-vantage-zh-cn luci-i18n-vantage-theme-zh-cn" ;;
  "aurora") THEME_PACKAGES="luci-theme-aurora luci-app-aurora-config luci-i18n-aurora-config-zh-cn" ;;
  "design") THEME_PACKAGES="luci-theme-design" ;;
  "shadcn") THEME_PACKAGES="luci-theme-shadcn" ;;
  "fluent") THEME_PACKAGES="luci-theme-fluent luci-i18n-fluent-zh-cn" ;;
  "carbon") THEME_PACKAGES="luci-theme-carbon luci-i18n-carbon-zh-cn" ;;
  *)        THEME="argon"
            THEME_PACKAGES="luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn" ;;
esac
DEFAULT_PACKAGES+=( ${THEME_PACKAGES} )
log_section "软件包列表"
log_ok "已选择主题: ${THEME} → ${THEME_PACKAGES}"

AUTOCORE_PACKAGE=""
case "${PLATFORM}" in
  x86)      AUTOCORE_PACKAGE="autocore-x86" ;;
  rockchip) AUTOCORE_PACKAGE="autocore-arm" ;;
esac
# autocore is target-limited; 25.x apk hard-fails on missing packages.
if [[ -n "${AUTOCORE_PACKAGE}" && -n "${IMPORTED_PKGS[${AUTOCORE_PACKAGE}]:-}" ]]; then
  DEFAULT_PACKAGES+=( "${AUTOCORE_PACKAGE}" )
  log_ok "已添加硬件信息包: ${AUTOCORE_PACKAGE}"
elif [[ -n "${AUTOCORE_PACKAGE}" ]]; then
  log_warn "三源无 ${AUTOCORE_PACKAGE} 包，跳过硬件信息包"
fi

PACKAGES="${DEFAULT_PACKAGES[*]}"
[[ -n "${USER_PACKAGES}" ]] && PACKAGES="${PACKAGES} ${USER_PACKAGES}"

PACKAGES="$(printf '%s\n' ${PACKAGES} | awk '!seen[$0]++' | paste -sd' ' -)"

# A newer official package would shadow the feed copy; pin to the feed version.
PREFER_FEED_PACKAGES=(luci-app-adguardhome luci-i18n-adguardhome-zh-cn docker dockerd containerd runc luci-app-dockerman luci-i18n-dockerman-zh-cn luci-app-sqm luci-i18n-sqm-zh-cn sqm-scripts zerotier)
# Pins last: pkg_ver is not reset, later packages would inherit the constraint.
PINNED_OPKG=()
for prefer in "${PREFER_FEED_PACKAGES[@]}"; do
  if [[ -n "${IMPORTED_VERSIONS[${prefer}]:-}" ]]; then
    PACKAGES=" ${PACKAGES} "
    if [[ "${PACKAGES}" == *" ${prefer} "* ]]; then
      PACKAGES="${PACKAGES// ${prefer} / }"
      PACKAGES="$(echo "${PACKAGES}" | xargs)"
      if [[ "${PKG_FORMAT}" == "apk" ]]; then
        PACKAGES="${PACKAGES} ${prefer}=${IMPORTED_VERSIONS[${prefer}]}"
      else
        # opkg has no name=version syntax, install the imported ipk file directly
        PACKAGES="${PACKAGES} packages/${IMPORTED_FILES[${prefer}]}"
        PINNED_OPKG+=("${prefer}")
      fi
      log_ok "已锁定 ${prefer}=${IMPORTED_VERSIONS[${prefer}]}（优先自有源版本）"
    else
      PACKAGES="$(echo "${PACKAGES}" | xargs)"
    fi
  fi
done
# opkg picks the highest version across feeds, so hide pinned names from official lists.
if [[ "${PKG_FORMAT}" == "ipk" && ${#PINNED_OPKG[@]} -gt 0 ]]; then
  cat > "${IB_ROOT}/strip-pinned.py" <<'PYEOF'
import gzip, pathlib, sys
lists, pinned = pathlib.Path(sys.argv[1]), set(sys.argv[2:])
for f in lists.iterdir():
    if f.name == "imagebuilder" or not f.is_file() or f.suffix == ".sig":
        continue
    raw = f.read_bytes()
    text = gzip.decompress(raw).decode(errors="replace") if raw[:2] == b"\x1f\x8b" else raw.decode(errors="replace")
    stanzas = text.split("\n\n")
    kept = [s for s in stanzas if not any(s.startswith(f"Package: {p}\n") or s == f"Package: {p}" for p in pinned)]
    if len(kept) != len(stanzas):
        out = "\n\n".join(kept).encode()
        f.write_bytes(gzip.compress(out) if raw[:2] == b"\x1f\x8b" else out)
PYEOF
  python3 - "${IB_ROOT}/Makefile" "${PINNED_OPKG[*]}" <<'PYEOF'
import sys
path, pinned = sys.argv[1], sys.argv[2]
content = open(path, encoding="utf-8").read()
old = "\t$(OPKG) install $(firstword $(wildcard $(LINUX_DIR)/libc_*.ipk"
new = f"\tpython3 $(TOPDIR)/strip-pinned.py $(TARGET_DIR)/$(LISTS_DIR) {pinned}\n" + old
assert old in content
open(path, "w", encoding="utf-8").write(content.replace(old, new, 1))
PYEOF
  # Edited lists no longer match their signatures; build-time check only.
  sed -i '/^option check_signature/d' "${IB_ROOT}/repositories.conf"
  log_ok "已隐藏官方源中的锁定包条目: ${PINNED_OPKG[*]}"
fi

log_step "最终软件包列表（$(wc -w <<<"${PACKAGES}") 个）:"
echo "${PACKAGES}" | fold -s -w 96 | sed 's/^/    /' 

if grep -q "luci-app-openclash" <<<"${PACKAGES}"; then
  log_section "OpenClash 内核与规则数据"
  log_step "已选择 luci-app-openclash，内置 OpenClash 内核与规则数据"
  mkdir -p "${IB_DIR}/files/etc/openclash/core"

  META_URL=""
  case "${PLATFORM}" in
    x86)      META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz" ;;
    rockchip) META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-arm64.tar.gz" ;;
    *)        echo "::warning::不支持的平台 ${PLATFORM}，跳过 OpenClash 内核下载" ;;
  esac

  if [[ -n "${META_URL}" ]]; then
    log_step "下载 mihomo 内核..."
    if curl -fsSL --retry 3 --connect-timeout 20 "${META_URL}" \
         | tar xOvz > "${IB_DIR}/files/etc/openclash/core/clash_meta" 2>/dev/null \
       && [[ -s "${IB_DIR}/files/etc/openclash/core/clash_meta" ]]; then
      chmod +x "${IB_DIR}/files/etc/openclash/core/clash_meta"
      log_ok "内核: $(human_size "$(wc -c < "${IB_DIR}/files/etc/openclash/core/clash_meta")")"
    else
      echo "::warning::OpenClash 内核下载失败"
      rm -f "${IB_DIR}/files/etc/openclash/core/clash_meta"
    fi
  fi

  log_step "下载 GeoIP / GeoSite 规则数据..."
  if curl -fsSL --retry 3 --connect-timeout 20 \
       -o "${IB_DIR}/files/etc/openclash/GeoIP.dat" \
       "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"; then
    log_ok "GeoIP.dat: $(human_size "$(wc -c < "${IB_DIR}/files/etc/openclash/GeoIP.dat")")"
  else
    echo "::warning::GeoIP.dat 下载失败"
  fi
  if curl -fsSL --retry 3 --connect-timeout 20 \
       -o "${IB_DIR}/files/etc/openclash/GeoSite.dat" \
       "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"; then
    log_ok "GeoSite.dat: $(human_size "$(wc -c < "${IB_DIR}/files/etc/openclash/GeoSite.dat")")"
  else
    echo "::warning::GeoSite.dat 下载失败"
  fi
fi

# The 25.12 ImageBuilder mkndx fails silently (upstream issue #23154); generate the index manually
if [[ "${EXPECTED_EXT}" == ".apk" ]] && (( ${#PKG_FILES[@]} > 0 )); then
  log_section "apk 索引"
  log_step "检测到 ${#PKG_FILES[@]} 个第三方 .apk 包，准备 apk 索引..."
  APK_BIN="${IB_ROOT}/staging_dir/host/bin/apk"
  if [[ ! -x "${APK_BIN}" ]]; then
    APK_BIN="$(command -v apk 2>/dev/null || true)"
  fi
  if [[ -z "${APK_BIN}" || ! -x "${APK_BIN}" ]]; then
    echo "::error::未找到 apk 工具，无法为第三方 .apk 生成索引"
    exit 1
  fi
  # Disable build-time signature checks (local packages/ is temporary; runtime still verifies via /etc/apk/keys)
  if [[ -f "${IB_ROOT}/.config" ]]; then
    sed -i 's/^CONFIG_SIGNATURE_CHECK=.*/CONFIG_SIGNATURE_CHECK=/' "${IB_ROOT}/.config" 2>/dev/null || true
    log_ok "已关闭构建期 CONFIG_SIGNATURE_CHECK"
  fi
  if (cd "${PKG_DIR_PATH}" && "${APK_BIN}" mkndx --allow-untrusted -o packages.adb ./*.apk) >/dev/null 2>&1; then
    log_ok "已生成 packages/packages.adb（未签名索引，${#PKG_FILES[@]} 包）"
  else
    echo "::error::apk 索引生成失败，第三方包无法安装（中断构建，避免产出半成品固件）"
    exit 1
  fi
fi

log_section "开始构建固件"
log_kv "profile " "${PROFILE}"
log_kv "rootfs  " "${ROOTFS_PARTSIZE} MB"
cd "${IB_ROOT}"
# ImageBuilder exports TMPDIR before creating it; GNU make warns and falls back.
mkdir -p "${IB_ROOT}/tmp"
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

# opkg only prints one "Unknown package" line and continues, so surface missing packages explicitly
if grep -qE "Unknown package|unable to select packages" "${BUILD_LOG}"; then
  echo "::warning::构建中出现未知包（已跳过，固件里不会有它们）："
  grep -E "Unknown package|no such package" "${BUILD_LOG}" | sort -u | sed 's/^/   /' || true
fi


FIRMWARE_DIR="${IB_ROOT}/bin/targets"
if [[ ! -d "${FIRMWARE_DIR}" ]]; then
  echo "::error::构建结束但没有 ${FIRMWARE_DIR}"
  exit 1
fi

MANIFEST_PATH="$(find "${FIRMWARE_DIR}" -type f -name '*.manifest' | head -1 || true)"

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

ELAPSED=$(( $(date +%s) - START_TS ))
echo ""
echo -e "${C_GREEN}╭──────────────────────────────────────────────────────────╮${C_RESET}"
echo -e "${C_GREEN}│${C_RESET}  ${C_GREEN}${C_BOLD}✓ 构建完成${C_RESET}  ${C_DIM}${ACTION_NAME} · ${ACTION_VERSION} · ${ACTION_AUTHOR}${C_RESET}"
echo -e "${C_GREEN}╰──────────────────────────────────────────────────────────╯${C_RESET}"
log_kv "OpenWrt " "${VERSION} · ${ARCH} · ${PROFILE}"
log_kv "耗  时  " "$(( ELAPSED / 60 )) 分 $(( ELAPSED % 60 )) 秒"
log_kv "输出目录" "${FIRMWARE_DIR}"
log_kv "镜  像  " "${#MAIN_IMAGES[@]} 个，合计 $(human_size "${TOTAL_SIZE:-0}")"
for img in "${MAIN_IMAGES[@]}"; do
  printf "    ${C_DIM}•${C_RESET} %s ${C_DIM}(%s)${C_RESET}\n" "${img##*/}" "$(human_size "$(wc -c < "${img}")")"
done
log_kv "sha256  " "${MAIN_SHA}"
echo ""
