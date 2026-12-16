# AGENTS.md

本文件供 AI Agent、自动化工具和新贡献者快速理解 `gh-action-imagebuilder`。
它补充而不是替代 `README.md` 与 `CONTRIBUTING.md`：用户用法以 README 为准，
贡献流程以 CONTRIBUTING 为准，内部实现和修改约束以本文件与源码为准。

## 1. 项目定位

这是一个 GitHub Composite Action，用于下载官方 OpenWrt ImageBuilder，
在 GitHub Actions runner 上组装带 LuCI、主题、第三方软件包和首启配置的固件。

- 不使用 Docker。
- 不从 OpenWrt 源码完整编译，只调用官方 ImageBuilder 的 `make image`。
- 支持 OpenWrt 24.x（opkg / `.ipk`）和 25.x（apk / `.apk`）。
- 支持 x86 家族与 `rockchip-armv8`。
- 第三方包来自维护者的两个软件源：
  - `MinimaxFlora/openwrt_helloworld`，固件内域名 `https://opkg.tatalvpai.vip`
  - `MinimaxFlora/openwrt_package`，固件内域名 `https://package.tatalvpai.vip`
- 两个源共用同一把签名密钥；本仓库只保存公钥。

开始修改前，按顺序阅读：

1. `action.yml`：公开输入、输出和环境变量映射。
2. `entrypoint.sh`：全部构建逻辑。
3. `files/etc/uci-defaults/99-custom.sh`：首启配置模板。
4. `.github/workflows/selftest.yml`：真实构建与断言。
5. 与改动相关的 README；用户可见行为变化需要同步五份 README。

## 2. 仓库地图

| 路径 | 作用 | 修改注意事项 |
|---|---|---|
| `action.yml` | Composite Action 定义；把 inputs 映射为 `INPUT_*` 环境变量 | 输入、输出、默认值是下游契约，不要擅自改名或改默认值 |
| `entrypoint.sh` | 版本检测、下载、包导入、overlay 生成、固件构建、outputs 写入 | 核心文件；保持 Bash 风格和现有日志结构 |
| `files/etc/uci-defaults/99-custom.sh` | 首启脚本模板，占位符由 `entrypoint.sh` 替换 | 必须幂等；新增占位符时同步修改替换代码 |
| `files/etc/banner` | 固件登录横幅 | 会复制到 rootfs 的 `/etc/banner` |
| `key/key-build.pub` | 24.x opkg/usign 公钥 | 与两个软件源的签名私钥配对 |
| `key/key-build.pem` | 25.x apk 公钥 | 与两个软件源的签名私钥配对 |
| `assets/banner*.jpg` | 五种语言 README 的横幅图 | 除项目名和专有名词外，图中文字应与对应 README 语言一致 |
| `README*.md` | 英文、简中、繁中、日文、韩文用户文档 | 用户可见行为变化时五份一起更新 |
| `.github/workflows/selftest.yml` | 24.x、25.x 两条真实构建链路 | push 到 `master`、PR、手动触发都会运行 |
| `.github/workflows/cleanup-runs.yml` | 清理旧 workflow runs | 与固件构建无关；默认保留 30 天且每个 workflow 至少 10 条 |
| `.github/ISSUE_TEMPLATE/`、`.github/PULL_REQUEST_TEMPLATE.md` | Issue / PR 模板 | 安全问题应引导到私密报告渠道 |
| `.vscode/` | 编辑器与 YAML schema 设置 | 不要写入个人机器路径或凭据 |

构建时生成的 `.imagebuilder/` 和 `imagebuilder-build.log` 不是源码，不要提交。

## 3. 公开契约

### Inputs

| Input | 默认值 | 语义 |
|---|---|---|
| `arch` | `x86-64` | `x86-64`、`x86-generic`、`x86-geode`、`x86-legacy`、`rockchip-armv8`；另有别名 `x86`、`rockchip` |
| `version` | `25` | 系列号 `24` / `25` 会检测该系列最新稳定版；也可传精确版本如 `24.10.8` |
| `profile` | `generic` | 传给 ImageBuilder 的 `PROFILE`，例如 `friendlyarm_nanopi-r4s` |
| `rootfs_partsize` | `1024` | rootfs 分区大小，单位 MB |
| `lan_ip` | `192.168.1.1` | 首启写入的 LAN 地址；空字符串表示不改 |
| `packages` | 空 | 额外包名，空格分隔；负包名如 `-ppp` 也会原样参与组装 |
| `web_server` | `uhttpd` | `uhttpd` 或 `nginx`；`packages` 含 `quickfile` 时强制 `nginx` |
| `theme` | `argon` | `argon`、`vantage`、`aurora`、`design`、`shadcn`、`fluent`、`carbon`；无效值回退 `argon` |
| `pppoe_account` | 空 | 与密码同时非空时，首启把 WAN 配为 PPPoE |
| `pppoe_password` | 空 | 应从调用方 Secrets 传入 |
| `root_password` | 空 | 构建期转成 SHA-512 哈希，首启写入 `/etc/shadow` |

不要在没有明确需求和兼容性说明时新增、删除、重命名 input/output，
也不要悄悄改变默认值。`feed_host` 已在两源切换时移除，不要恢复旧语义。

### Outputs

| Output | 内容 |
|---|---|
| `firmware_dir` | ImageBuilder 的 `bin/targets` 目录 |
| `firmware_files` | 可刷写镜像路径列表，优先 `*combined*.img.gz`，排除 rootfs 镜像 |
| `main_image_path` | 排序后的第一个主镜像绝对路径 |
| `main_image_sha256` | 主镜像 SHA-256 |
| `manifest_path` | ImageBuilder 生成的 `.manifest` 路径 |

`entrypoint.sh` 通过 `GITHUB_OUTPUT` 写 outputs；本地直跑时若未设置，
它会回退到标准输出。

## 4. 构建流水线

`action.yml` 只做一件事：把 inputs 映射为 `INPUT_*`，然后执行
`bash "${{ github.action_path }}/entrypoint.sh"`。
真正的顺序都在 `entrypoint.sh`：

1. 读取 `INPUT_*`，处理 `quickfile -> nginx` 强制切换。
2. 校验并映射 `arch`：
   - x86 家族的 ImageBuilder 子目录分别为 `x86/64`、`x86/generic`、
     `x86/geode`、`x86/legacy`，第三方源架构目录均为 `x86_64`。
   - `rockchip-armv8` 对应 `rockchip/armv8`，第三方源架构目录为
     `aarch64_generic`。
3. 解析版本：
   - 系列号先查 `https://downloads.openwrt.org/.versions.json`。
   - 失败时回退到 releases 目录列表。
   - 精确版本必须形如 `X.Y.Z`。
4. 按版本选包格式和第三方源目录：
   - 25.x 使用 `.apk`，24.x 使用 `.ipk`。
   - 源目录为 `openwrt-<major.minor>/<feed-arch>`，
     例如 `openwrt-25.12/x86_64`。
5. 下载官方 ImageBuilder tarball：
   - 优先复用 `IMAGEBUILDER_CACHE` 或 `~/.cache/imagebuilder`。
   - 用官方 `sha256sums` 校验；拿不到校验和时只做文件大小下限检查并警告。
   - 解压到 `$GITHUB_WORKSPACE/.imagebuilder`；该目录每次运行都会先删除重建。
6. 25.x 时修补 ImageBuilder Makefile 的 `GetABISuffix` 解析问题（见第 7 节）。
7. 生成 rootfs overlay：
   - `/etc/openwrt_build.json`
   - `/etc/banner`
   - `/etc/uci-defaults/99-custom.sh`
   - 按包格式预置 `/etc/apk/keys/key-build.pem` 或
     `/etc/opkg/keys/key-build.pub`
8. sparse 克隆两个软件源仓库的 `opkg` 分支，只取当前版本和架构目录；
   sparse 克隆失败时回退为该分支的浅克隆。某个源克隆失败或目录不存在时
   只警告并跳过该源，不会立即中断构建。
9. 把第三方 `.ipk` / `.apk` 平铺导入 ImageBuilder 的 `packages/`，
   按提取出的包名去重；先导入的 `openwrt_helloworld` 优先。
10. 组装最终包列表：默认包、版本差异包、Web 服务器、主题、
    可选 autocore、用户 `packages`，最后保序去重。
11. 若最终包列表包含 `luci-app-openclash`，尝试下载 mihomo 内核与
    GeoIP/GeoSite 数据；这些下载失败只警告，不中断构建。
12. 25.x 且存在第三方 `.apk` 时，手动生成 `packages/packages.adb` 索引；
    索引生成失败会中断构建。
13. 在 ImageBuilder 根目录执行：

    ```text
    make image PROFILE=... PACKAGES=... FILES=... ROOTFS_PARTSIZE=...
    ```

14. 查找镜像和 manifest，写 outputs，并打印完成汇总。

日志使用分段标题和 `▸` / `✓` / `⚠` 标记，支持 `NO_COLOR`。
GitHub Actions 注解仍使用 `::error::` / `::warning::`；美化输出时不要破坏它们，
也不要把密钥或密码打印到日志。PPPoE 日志只显示是否配置，root 密码只显示是否设置。

## 5. 包列表规则

默认包以 `entrypoint.sh` 的 `DEFAULT_PACKAGES` 为准，修改时注意以下关系：

- 用 `-dnsmasq` 移除默认 `dnsmasq`，再加入 `dnsmasq-full`。
- 默认包含 LuCI 兼容层、常用内核模块、ttyd、中文语言包和
  `openssh-sftp-server`。
- 25.x 加入 `apk-openssl`、`libustream-openssl` 和包管理器中文包，
  并移除 mbedtls 相关包；24.x 只切换到 `libustream-openssl`。
- 未配置完整 PPPoE 账号密码时，加入 `-ppp -ppp-mod-pppoe` 省体积。
- `web_server=nginx` 时加入 `luci-nginx`，否则加入 `luci`。
- `packages` 中只要子串包含 `quickfile`（不区分大小写），就强制 nginx。
- 主题预设在 `entrypoint.sh` 的 `case "${THEME,,}"` 中维护。
  新增或调整主题时，要确认主题包和配套 app/语言包在两个源的
  24.10、25.12 以及目标架构目录中真实存在。
- autocore 按平台映射为 `autocore-x86` 或 `autocore-arm`，
  但只有它已经出现在导入的第三方包中时才加入。
  不要无条件加入，否则 25.x apk 会因缺包硬失败，24.x opkg 会静默缺包。
- 用户包追加在默认包之后；保序去重只去掉完全相同的包名 token，
  不会替用户解决正负包冲突或依赖冲突。

第三方包缺失、版本不对或依赖损坏时，优先去
`openwrt_helloworld` / `openwrt_package` 修复，不要在本仓库塞入
临时包文件，也不要用改默认包列表的方式掩盖源的问题。

## 6. 首启配置

`files/etc/uci-defaults/99-custom.sh` 是模板，不是可直接放入固件的成品。
`entrypoint.sh` 用 Python 替换以下占位符，缺任何一个都会让构建失败：

- `__LAN_BLOCK__`
- `__PPPOE_BLOCK__`
- `__ROOT_PW_BLOCK__`
- `__NGINX_BLOCK__`
- `__OPENWRT_VERSION__`
- `__ROOTFS_PARTSIZE__`
- `__FEED_DIR__`

新增首启选项时，至少同步修改：

1. `action.yml` 的 input 与 `INPUT_*` 映射（若需要新 input）。
2. `entrypoint.sh` 的变量读取、配置块生成和占位符替换。
3. `99-custom.sh` 模板。
4. 五份 README。
5. 必要时扩展 self-test 的 rootfs 断言。

首启脚本只在首次启动执行，但仍应保持幂等：重复执行不应重复追加
feed、破坏 UCI 配置或把已修改的系统配置改坏。当前脚本还会：

- 设置 LAN、PPPoE、root 密码哈希和 nginx（按 inputs）。
- 放开 ttyd / dropbear 的接口限制。
- 把系统标识改为 ZeroWrt，并设置 hostname。
- 探活腾讯 OpenWrt 镜像；可用时才替换官方源域名。
- 写入 helloworld 与 package 两个自定义源。
  25.x 写 `/etc/apk/repositories.d/customfeeds.list` 的
  `.../<feed-dir>/packages.adb`；24.x 写 `/etc/opkg/customfeeds.conf`
  的 `src/gz` 行。
- 只写源配置，不在首启执行 update，因为首启网络可能尚未就绪。

安全注意：root 密码只以哈希进入首启脚本；PPPoE 账号密码会进入生成的
首启脚本和固件镜像。不要把真实凭据写进仓库、日志、Issue、PR 或测试夹具。

## 7. 已知坑与不可随意删除的逻辑

### ImageBuilder `GetABISuffix` 解析 bug

25.12 ImageBuilder 的 Makefile 曾用 `awk -F=` 解析包 tags。
当 tags 同时包含 `openwrt:abiversion=<v>` 与 `openwrt:section=<s>` 时，
会拼出不存在的包名 `openwrt:section`，apk 报：

```text
unable to select packages: openwrt:section (no such package)
```

`entrypoint.sh` 解压后会把解析改成只提取 `openwrt:abiversion` 的值。
上游修复后找不到旧字符串时只警告并跳过。不要因为“看起来像临时补丁”
就删除它；删除前必须用当前 25.x self-test 证明不再需要。

### 第三方包目录位置

第三方包必须导入 ImageBuilder 根目录下的 `packages/`，也就是它的
`PACKAGE_DIR`。放到 `.imagebuilder/packages` 等兄弟目录时，
`make image` 读不到，apk/opkg 会报无法选包。

### apk 索引

25.12 ImageBuilder 内部 `mkndx` 可能静默失败，因此脚本手动执行
`apk mkndx --allow-untrusted` 生成 `packages.adb`，失败即中断。
构建期会关闭 `CONFIG_SIGNATURE_CHECK`，因为本地 `packages/` 是临时源；
固件运行期仍通过预置公钥校验两个正式软件源。不要把构建期关闭校验
误解为可以删除公钥或放宽运行期校验。

### opkg 与 apk 的失败语义不同

- 25.x apk 缺包通常硬失败，`make image` 直接报错。
- 24.x opkg 可能只打印 `Unknown package` 就继续，产出缺包固件。
  脚本在构建后会扫描日志并警告，但不会因此失败。
  因此 24.x “构建成功”不等于所有包都装上了，必须看 manifest 和警告。

### 下载与缓存

- ImageBuilder 缓存命中也必须校验；缓存损坏时会重下一次。
- 官方校验和拿不到时，脚本只检查 tarball 大于 10 MiB 并警告。
  不要把这个降级路径描述成完整校验。
- OpenClash 内核和规则数据下载失败只警告；需要强保证时应先讨论是否改变语义。

### 包名去重

去重依赖文件名提取包名：

- `.ipk` 取第一个 `_` 前的部分。
- `.apk` 去掉扩展名后截断第一个 `-<数字>` 之后的部分。

新增命名格式特殊的包时，要验证去重不会把不同包误判为同名，
也不会让两个源的同名包同时进入 `packages/`。

## 8. 修改配方

### 新增主题

1. 在两个软件源中确认 24.10、25.12、目标架构都有主题及配套包。
2. 修改 `action.yml` 的 `theme` 描述。
3. 修改 `entrypoint.sh` 的主题 `case`。
4. 同步五份 README 的主题表。
5. 至少跑 self-test；若默认 self-test 不覆盖新主题，
   用临时 workflow 或本地 ImageBuilder 构建验证 24.x 与 25.x。

### 新增架构

1. 在 `ARCH_ROWS` 增加一行：公开 arch、ImageBuilder target/subtarget、
   第三方源架构目录、平台族、ImageBuilder 主机后缀。
2. 检查 autocore、OpenClash 内核等平台分支是否需要新映射。
3. 修改 `action.yml` 描述和五份 README。
4. 用真实 profile 构建验证，不要只验证参数能被解析。

### 新增或修改 input

1. 先确认它属于公开契约变更，并写清默认值和兼容影响。
2. 同步 `action.yml`、`INPUT_*` 映射、`entrypoint.sh`。
3. 若影响首启，同步模板占位符和替换逻辑。
4. 同步五份 README 的 Inputs 表和示例。
5. 扩展 self-test 或说明额外的手动验证。

### 修改软件源或密钥

以下四处必须保持一致：

- `entrypoint.sh` 的 `FEED_REPOS` 仓库地址与固件内域名。
- `99-custom.sh` 写入的两个 feed 域名。
- `key/key-build.pub` / `key/key-build.pem`。
- 两个软件源实际发布索引所用的签名私钥。

只换公钥、不重签发布源，会让新固件验签失败；只换源域名、不改首启模板，
会让固件继续指向旧源。私钥永远不要提交到本仓库。

### 修改输出或日志

- outputs 名称和含义是契约，不要随日志美化一起改。
- 保留 `::error::` / `::warning::` 注解和失败时的可疑包名摘要。
- 不要打印 PPPoE 密码、root 密码、token 或完整环境变量。

## 9. 本地验证

仓库没有编译步骤。最低限度检查：

```bash
bash -n entrypoint.sh
sh -n files/etc/uci-defaults/99-custom.sh
```

若本机装有 ShellCheck、actionlint 或 PyYAML，再运行相应检查；
不要为了跑检查把新工具依赖写进仓库，除非任务明确要求。

不要在日常仓库目录里随手直跑 `entrypoint.sh`：它要求
`GITHUB_WORKSPACE` 与 `GITHUB_ACTION_PATH`，会删除并重建
`$GITHUB_WORKSPACE/.imagebuilder`，写 `imagebuilder-build.log`，
并访问网络下载 ImageBuilder 与第三方包。需要本地真跑时，
使用一次性 workspace，并明确设置输入环境变量。

CI 的 `.github/workflows/selftest.yml` 会在 push 到 `master`、PR 和手动触发时
真实构建 x86-64 的 24.x 与 25.x 固件，覆盖：

- `theme: argon`
- `packages: luci-app-quickfile`，从而覆盖 quickfile 强制 nginx
- 镜像、outputs、manifest 包列表
- rootfs overlay、占位符残留、build.json
- 24.x opkg 与 25.x apk 的版本差异包

改动包选择、主题、首启配置、架构或版本逻辑时，
self-test 绿灯只是底线；还要说明它没有覆盖的路径，
例如 rockchip、非默认主题、PPPoE 或特定用户包。

## 10. 故障定位

先看日志分段，再按症状定位：

| 症状 | 优先检查 |
|---|---|
| 未检测到版本 | `version` 是否为系列号或 `X.Y.Z`；`.versions.json` 与目录列表是否可达 |
| 不支持的 arch | `ARCH_ROWS` 是否有该公开 arch；别名是否被正确归一化 |
| ImageBuilder 下载校验失败 | 官方目录、tarball 名、缓存文件、`sha256sums` |
| 克隆某个源失败 | 对应仓库是否存在 `opkg` 分支；目标 `openwrt-<major.minor>/<arch>` 目录是否存在 |
| `unable to select packages` | 包名在当前版本/架构/源中是否存在；第三方包是否导入 ImageBuilder `packages/`；25.x 是否生成 `packages.adb` |
| `openwrt:section (no such package)` | `GetABISuffix` 修补是否仍生效 |
| 24.x 成功但缺包 | 搜日志中的 `Unknown package`，再查 manifest；opkg 不会因缺包自动失败 |
| 首启配置没生效 | rootfs 中 `99-custom.sh` 是否存在、占位符是否残留、脚本是否幂等、UCI commit 是否完整 |
| 固件内 feed 更新失败 | 首启写入的域名和 feed 目录、预置公钥、源索引签名是否一致 |
| outputs 为空或指向不存在文件 | `bin/targets` 下镜像命名、combined/rootfs 过滤规则、manifest 查找 |

报告问题时提供 workflow run 链接、inputs（脱敏后）、arch、version、
profile 和日志末尾的错误摘要。不要粘贴 Secrets。

## 11. 协作与提交规范

- 开始前先看工作区状态，保留与当前任务无关的未提交改动；
  不要覆盖、顺带提交或回退别人的修改。
- 一次改动只做一个主题；批量完成、本地验证后再推送，避免空提交和反复触发 CI。
- Shell 使用 4 空格缩进；注释遵循 Clean Code，只解释 Why、
  兼容性、风险和设计决策，不复述显而易见的 What。
- 保留必要的版权、许可证、安全警告和功能性注释。
- 用户可见行为变化同步五份 README；banner 语言与对应 README 一致。
- Commit subject 使用简短祈使句，可带类型前缀，例如：
  `feat: add carbon theme preset`、`fix: apk index generation on 25.12`、
  `docs: clarify rootfs_partsize default`。
- PR 说明写清改动、验证方式、self-test 未覆盖的路径和兼容影响。

发布新版本时沿用既有 Release 说明模板：
`## ✨ vX.Y 更新内容`、分类小节、`### 📌 历史版本` 列表。
创建 tag 前先核对现有 tags，不要复用或移动已发布 tag，
除非维护者明确要求；新 tag 应指向包含本次发布的最新 `master` 提交。

## 12. 完成标准

一次合格的改动至少满足：

- 没有破坏 inputs/outputs 契约，或已明确说明破坏性变更。
- `bash -n entrypoint.sh` 通过，相关 YAML/首启脚本语法无误。
- 24.x 与 25.x self-test 通过，或明确说明未运行及原因。
- 包、主题、架构、首启等受影响路径有真实构建或等价验证。
- 五份 README 与用户可见行为一致。
- 日志、镜像和仓库中没有新增明文凭据。
- 最终汇报说明改了什么、验证了什么、还有什么未验证。
