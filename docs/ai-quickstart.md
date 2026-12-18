# AI quickstart (5 minutes)

> Goal of this document: an AI or newcomer with no context can read it and then
> safely change this repository. Facts and constraints only, no vision statement.

## 1. What this is

**gh-action-imagebuilder** is a GitHub **Composite Action** that builds
customized OpenWrt firmware by downloading the official ImageBuilder tarball
from `downloads.openwrt.org`. No Docker, no full source compile.

- Series: **24.x (opkg)** and **25.x (apk)**; `version: '24'|'25'` auto-detects
  the latest stable release, an exact version like `24.10.8` is also accepted.
- Targets: x86 family (`x86-64`, `x86-generic`, `x86-geode`, `x86-legacy`) and
  `rockchip-armv8`.
- Third-party packages are imported from three self-hosted feeds
  (`MinimaxFlora/openwrt_helloworld` + `MinimaxFlora/openwrt_package`), see
  [`feeds.md`](feeds.md).

## 2. Build chain (the only correct order)

```
resolve version (.versions.json, directory listing fallback)
→ download ImageBuilder tarball + sha256 verify (cache ~/.cache/imagebuilder)
→ extract (tar --no-same-owner)
→ 25.x: patch ImageBuilder Makefile GetABISuffix parsing bug
→ write files/ overlay (build.json, 99-custom.sh, banner, signing public keys)
→ sparse-clone helloworld + package + docker opkg branches (openwrt-<major.minor>/<arch>)
  → import .ipk/.apk into packages/, dedupe by package name (helloworld wins)
→ assemble package list (defaults + series diffs + web_server + theme + user
  packages, order-preserving dedupe; quickfile forces nginx; autocore only
  when present in the imported set)
→ optional OpenClash core / GeoIP / GeoSite download
→ 25.x: manual `apk mkndx` index generation, build-time signature check off
→ make image PROFILE=... PACKAGES=... FILES=files
→ outputs: firmware_dir / firmware_files / main_image_path / sha256 / manifest
```

Details per step: [`architecture.md`](architecture.md).

## 3. Directory cheat sheet

```
action.yml                       inputs/outputs contract; maps inputs to INPUT_* env
entrypoint.sh                    ALL build logic (single bash script)
files/etc/uci-defaults/99-custom.sh  first-boot template (placeholders replaced at build time)
files/etc/banner                 login banner written into the image
key/key-build.pub                usign public key (24.x feed verification)
key/key-build.pem                apk public key (25.x feed verification)
assets/banner*.jpg               README banners, one per language
.github/workflows/selftest.yml   push/PR: real 24.x + 25.x builds with assertions
.github/workflows/cleanup-runs.yml  weekly deletion of old workflow runs
docs/                            this directory
README.md / README_zh.md / README_zh_TW.md / README_ja.md / README_ko.md
```

## 4. Hard constraints (break one and the build breaks)

### 4.1 Inputs/outputs are a public contract

Downstream workflows pin `MinimaxFlora/gh-action-imagebuilder@vX.Y` and pass
inputs by name. Renaming an input, removing one (e.g. `feed_host` in v8.0) or
changing a default is a **breaking change**: major version bump + release note.

### 4.2 `packages/` must be the ImageBuilder `PACKAGE_DIR`

Imported `.ipk`/`.apk` files only get picked up from the ImageBuilder's
`packages/` directory. Moving them elsewhere silently drops every third-party
package (24.x) or hard-fails selection (25.x).

### 4.3 25.x apk failures are hard, 24.x opkg failures are silent

A package name that does not exist for that series/arch makes apk abort with
`unable to select packages`, while opkg only warns and skips. A green 24.x
build therefore proves nothing about package availability; always check 25.x.

### 4.4 Do not remove the `GetABISuffix` patch

25.12.6 ImageBuilder parses package tags with `awk -F=`, turning
`openwrt:abiversion=<v> openwrt:section=<s>` into a bogus package name
`openwrt:section`. `entrypoint.sh` patches the Makefile after extraction to
extract only the `abiversion` value. The patch self-skips once upstream fixes
it. Evidence and log excerpt: [`troubleshooting.md`](troubleshooting.md).

### 4.5 `apk mkndx` must run manually and fail loudly

The local `packages/` index for 25.x is generated with `apk mkndx`; it can
fail silently, so the script checks its exit status and aborts the build
instead of producing an image without third-party packages.

### 4.6 First-boot script must stay idempotent

`99-custom.sh` runs once via uci-defaults, but users may re-run it. Every
change it makes (LAN IP, PPPoE, feed config, nginx, root password hash) must be
safe to apply twice, and build-time placeholders must never survive into the
image (self-test asserts this).

### 4.7 Secrets never land in plaintext

`pppoe_password` / `root_password` come from the caller's secrets. Only a
SHA-512 hash of the root password is embedded; plaintext must not appear in
the image, build log, `build.json` or outputs.

### 4.8 Feed domains and keys move together

Firmware writes both feed URLs on first boot and verifies with the public keys
in `key/`. Changing a domain or rotating the key pair requires updating
`99-custom.sh`, `key/`, both feed repositories and the READMEs in one go.

## 5. How to verify a change

```bash
bash -n entrypoint.sh
python3 -c "import yaml,glob; [yaml.safe_load(open(f)) for f in ['action.yml']+glob.glob('.github/workflows/*.yml')]"
```

Then push once and watch **Self-test**: it really builds x86-64 @ 24 and @ 25
(argon theme, `luci-app-quickfile` to cover the nginx switch) and asserts
artifacts, manifest, rootfs overlay and no leftover placeholders.

## 6. Where to fix what

| Symptom | Fix here or in a feed repo? |
| --- | --- |
| Package missing / wrong version in a feed | `openwrt_helloworld` or `openwrt_package` |
| Package exists but is not selected | here (`entrypoint.sh` package list) |
| Theme preset incomplete | here (preset table) + feed repo if the package itself is missing |
| Feed signature verification fails on device | key sync across `key/`, all feeds, firmware template |
| ImageBuilder upstream bug | patch in `entrypoint.sh` with a why-comment + troubleshooting entry |
