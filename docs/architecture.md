# Architecture

One Composite Action, one bash entrypoint, one first-boot template. There is
no Docker image and no compiled code in this repository.

## Files and responsibilities

| File | Responsibility |
| --- | --- |
| `action.yml` | Declares inputs/outputs; maps every input to an `INPUT_*` environment variable and runs `entrypoint.sh` |
| `entrypoint.sh` | The entire build pipeline (version resolution → download → overlay → feeds → package list → `make image` → outputs) |
| `files/etc/uci-defaults/99-custom.sh` | First-boot configuration template; `__PLACEHOLDER__` tokens are substituted by `entrypoint.sh` at build time |
| `files/etc/banner` | Login banner copied into the image |
| `key/key-build.pub` / `key/key-build.pem` | Shared feed-signing public keys (usign for 24.x, apk for 25.x), pre-installed into the image |

## Pipeline in detail

1. **Version resolution** — `version: '24'|'25'` queries
   `downloads.openwrt.org/.versions.json` for the latest stable release of the
   series, falling back to parsing the directory listing. An exact version
   (`24.10.8`) skips detection. The series decides the package format:
   24.x → `.ipk`/opkg, 25.x → `.apk`/apk.
2. **Download** — the ImageBuilder tarball for `arch` is downloaded and
   sha256-verified against the release's `sha256sums`; `~/.cache/imagebuilder`
   caches tarballs between runs.
3. **Extract + patch** — `tar --no-same-owner`; on 25.x the ImageBuilder
   `Makefile` `GetABISuffix` parsing is patched (see
   [`troubleshooting.md`](troubleshooting.md)).
4. **Overlay** — `files/` is populated: `build.json` (build metadata, no
   secrets), the substituted `99-custom.sh`, banner, and the signing public
   key for the series.
5. **Third-party packages** — sparse-clone the `opkg` branches of
   `openwrt_helloworld` and `openwrt_package`, take
   `openwrt-<major.minor>/<feed_arch>/`, import `.ipk`/`.apk` flat into the
   ImageBuilder `packages/` directory, dedupe by package name with
   helloworld taking precedence. See [`feeds.md`](feeds.md).
6. **Package list assembly** — default set + series-specific differences +
   `web_server` variant + `theme` preset + user `packages`, order-preserving
   dedupe. Rules: any package containing `quickfile` forces `nginx`;
   `autocore-x86`/`autocore-arm` are only added when present in the imported
   set (the feeds do not always produce them).
7. **OpenClash extras** — when OpenClash is selected, its core and
   GeoIP/GeoSite data are downloaded into the overlay.
8. **25.x index** — `apk mkndx` generates the local repository index for
   `packages/`; build-time signature checking is disabled because the local
   index is unsigned (device-side feed verification still uses `key/`).
9. **Build** — `make image PROFILE=<profile> PACKAGES=<list> FILES=files`
   with `ROOTFS_PARTSIZE` where supported.
10. **Outputs** — `firmware_dir`, `firmware_files` (combined images first),
    `main_image_path`, `main_image_sha256`, `manifest_path`, plus a human
    summary (version, arch, elapsed time, image list with sizes, sha256).
    Output is sectioned with `▸/✓/⚠` markers and honors `NO_COLOR`;
    `::error::`/`::warning::` annotations are kept for GitHub.

## Design decisions

- **Single script** — downstream users audit one file; splitting would need a
  release process for the pieces. Keep functions small and output helpers
  (`log_section`/`log_step`/`log_ok`/`log_warn`/`log_kv`) separate from logic.
- **Sparse clone instead of HTTP feed at build time** — the build must not
  depend on the feed sites being up, and importing files lets ImageBuilder
  resolve dependencies locally for both opkg and apk.
- **Dedupe by package name, helloworld first** — the two feeds overlap only on
  `v2ray-geoip`/`v2ray-geosite`; a deterministic winner avoids version flips
  between builds.
