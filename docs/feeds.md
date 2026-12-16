# Package feeds and signing keys

Third-party packages come from two self-hosted feeds with identical layout,
both published from an `opkg` branch and served via GitHub Pages:

| Feed repository | Firmware-side URL |
| --- | --- |
| `MinimaxFlora/openwrt_helloworld` | `https://opkg.tatalvpai.vip` |
| `MinimaxFlora/openwrt_package` | `https://package.tatalvpai.vip` |

## Feed layout (both repositories)

```
openwrt-24.10/<arch>/   .ipk files + Packages / Packages.gz / Packages.sig
openwrt-25.12/<arch>/   .apk files + packages.adb / index.json
key-build.pub           usign public key
key-build.pem           apk public key
```

`<arch>` is one of `x86_64`, `aarch64_generic`, `aarch64_cortex-a53`.
`entrypoint.sh` maps the action's `arch` input to the feed arch and sparse-
clones only `openwrt-<major.minor>/<arch>` from each `opkg` branch.

## Signing keys

Both feeds share **one** key pair (usign Ed25519 + apk EC P-256). Public keys
live in this repo under `key/` and are pre-installed into the firmware;
private keys live only in the feed repositories' GitHub Secrets
(`OPKG_PRIVATE_KEY` / `APK_PRIVATE_KEY`). Rotating the key pair means updating
both feeds, this repo's `key/`, and re-publishing both feeds — devices with the
old public key will fail verification against newly signed indexes.

## Preferring feed packages over official ones

Imported feed packages land in the ImageBuilder `packages/` directory, which
the official ImageBuilder adds as a local repository next to the official
feeds (`repositories` / `repositories.conf`). Both apk and opkg pick the
**highest version** across all repositories, so an official package with a
higher version wins over the feed copy — e.g. on 25.12 the official
`luci-app-adguardhome` 26.x beats the package feed's 1.1.2 and drags in the
official `adguardhome` binary.

To force the feed copy, `entrypoint.sh` pins the packages listed in
`PREFER_FEED_PACKAGES` to the exact imported version (`name=version`) in the
`PACKAGES` list — the same mechanism the ImageBuilder Makefile itself uses
for `base-files`/`libc`/`kernel`. Add a package name there whenever a feed
package must shadow an official one.

## Firmware-side configuration (first boot)

`99-custom.sh` writes both feeds on first boot:

- 24.x: two `src/gz` lines (`helloworld`, `package`) in
  `/etc/opkg/customfeeds.conf`, verified with `key-build.pub`.
- 25.x: two `.../openwrt-25.12/<arch>/packages.adb` lines in
  `/etc/apk/repositories.d/customfeeds.list`, verified with `key-build.pem`.

Kernel modules (`kmod-tcp-bbr3`, in the default package list) publish as
plain unsigned files under the package feed's `kmod/` subfolder — no index,
no feed line — because they are locked to the exact kernel hash of each
series/arch SDK they were built against. The entrypoint imports both the
feed root and `kmod/` into the ImageBuilder `packages/` directory, so the
module is baked into the firmware and can also be installed directly by
file on a matching kernel.

## Adding a theme preset

1. Confirm the theme packages exist in a feed for **both** series and the
   target arch (check the `opkg` branch listing, not just the source repo —
   a package can exist in source yet produce no artifact, e.g. `autocore`).
2. Add the preset to the theme table in `entrypoint.sh` and the `theme`
   input description in `action.yml`.
3. Update all five READMEs.
4. Push once; Self-test must stay green on 24 **and** 25.
