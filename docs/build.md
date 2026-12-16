# Build: inputs, outputs, verification

## Inputs (public contract, see `action.yml`)

| Input | Default | Meaning |
| --- | --- | --- |
| `arch` | `x86-64` | `x86-64` / `x86-generic` / `x86-geode` / `x86-legacy` / `rockchip-armv8` |
| `version` | `25` | Series `24`/`25` (latest stable auto-detected) or exact version |
| `profile` | `generic` | ImageBuilder device profile (`make image PROFILE=...`) |
| `rootfs_partsize` | `1024` | Rootfs partition size in MB where supported |
| `lan_ip` | `192.168.1.1` | Default LAN management IP; empty disables |
| `packages` | `''` | Extra packages, space-separated |
| `web_server` | `uhttpd` | `uhttpd` or `nginx` (`quickfile` forces nginx) |
| `theme` | `argon` | Preset: argon / vantage / aurora / design / shadcn / fluent / carbon; invalid falls back to argon |
| `pppoe_account` / `pppoe_password` | `''` | Both set → WAN becomes PPPoE; pass from caller secrets |
| `root_password` | `''` | Only its SHA-512 hash is embedded |

## Outputs

`firmware_dir`, `firmware_files` (newline-separated combined images),
`main_image_path`, `main_image_sha256`, `manifest_path`.

## Local verification (before pushing)

```bash
bash -n entrypoint.sh
sh -n files/etc/uci-defaults/99-custom.sh
python3 -c "import yaml,glob; [yaml.safe_load(open(f)) for f in ['action.yml']+glob.glob('.github/workflows/*.yml')]"
```

A full local build is possible by running `entrypoint.sh` with the same
`INPUT_*` environment variables `action.yml` sets, but the authoritative
check is CI:

## CI: Self-test (`.github/workflows/selftest.yml`)

Runs on push/PR and really builds **x86-64 @ 24** and **x86-64 @ 25** with the
argon theme and `packages: luci-app-quickfile` (covers the quickfile → nginx
switch). Assertions: flashable artifacts exist, manifest contains expected
packages, rootfs overlay files are present, no `__PLACEHOLDER__` survives in
`99-custom.sh`, feed config and public key are in place.

A change is done when both matrix jobs are green. Remember 24.x opkg only
warns on missing packages — the 25.x job is the one that proves the package
list is satisfiable.

## Cleanup workflow

`.github/workflows/cleanup-runs.yml` deletes old workflow runs weekly
(Sunday 11:00 Asia/Shanghai) and on manual dispatch
(`retain_days` default 30, `keep_minimum_runs` default 10 per workflow).
It never deletes running/queued runs or itself. Unrelated to building.
