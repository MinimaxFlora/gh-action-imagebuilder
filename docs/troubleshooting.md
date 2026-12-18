# Troubleshooting

Known failure modes, root causes and conclusions. Each entry carries the
evidence so later readers can judge whether it still holds.

## 25.x: `unable to select packages: openwrt:section (no such package)`

**Cause:** 25.12.6 ImageBuilder `Makefile` `GetABISuffix` parses package tags
with `awk -F= '{print $2}'`. For `libustream-openssl` the tags are
`openwrt:abiversion=20201210 openwrt:section=libs`, so it extracts
`20201210 openwrt:section` and invents a package named `openwrt:section`.

**Fix in this repo:** after extracting the ImageBuilder, `entrypoint.sh`
patches the Makefile to extract only the `openwrt:abiversion=<v>` value. The
patch is a no-op once upstream fixes the parsing. Do not remove it without
verifying a 25.x build on the then-current ImageBuilder.

## 25.x fails, 24.x passes, same package list

Expected behavior, not a flake: apk hard-fails on any unselectable package,
opkg warns and skips. Find the missing package in the 25.x log
(`unable to select packages: <name>`), then check whether it exists in the
feeds for that series/arch. Fix the package in its feed repository or drop it
from the preset/default list here — never paper over it by removing the
self-test assertion.

## Third-party packages silently missing from the image

Check in order:

1. Imported files landed in the ImageBuilder `packages/` directory
   (`PACKAGE_DIR`); anywhere else is ignored.
2. On 25.x, `apk mkndx` actually produced the local index (it can fail
   silently; `entrypoint.sh` aborts on its failure — if you bypass that
   check, this is the symptom).
3. The sparse clone path matched the series: `openwrt-24.10/<arch>` vs
   `openwrt-25.12/<arch>`; a wrong major.minor imports nothing.
4. Dedupe did not drop it: same package name in multiple feeds keeps the
   helloworld copy.

## `autocore-x86` / `autocore-arm` not in the image

The feeds do not always produce autocore artifacts (its Makefile uses
`PKG_FLAGS:=nonshared`, so SDK builds drop it outside the feed directory).
`entrypoint.sh` therefore adds autocore only when it is present in the
imported set. Forcing it into the default list re-breaks 25.x builds.

## Feed verification fails on the device (`Packages.sig` / `packages.adb`)

The device public key and the feed signing key diverged — typically after a
key rotation where one feed was not re-published, or firmware built before
the rotation. Re-publish all feeds with the current private keys and rebuild
firmware so `key/` matches. See [`feeds.md`](feeds.md).

## Placeholder text visible in first-boot config

A `__PLACEHOLDER__` survived substitution in `99-custom.sh`, meaning
`entrypoint.sh` and the template disagree on a token name. Self-test asserts
against this; if it slips through, grep both files for the token and align
them in the same commit.
