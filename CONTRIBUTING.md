# Contributing

Thanks for your interest in improving **gh-action-imagebuilder**.

## Before you start

- Search existing [issues](https://github.com/MinimaxFlora/gh-action-imagebuilder/issues)
  first — your bug or idea may already be tracked.
- For bugs, include the workflow run link, the inputs you used (`arch`, `version`,
  `profile`, `packages`, …) and the error summary at the end of the log.
  **Never paste secrets** (root password, PPPoE credentials, tokens) into issues or logs.

## Development

The action is a composite action: `action.yml` declares inputs/outputs and
`entrypoint.sh` does the work. There is no build step.

- Keep changes focused; one topic per pull request.
- Shell code: `bash -n entrypoint.sh` must pass; keep the existing style
  (4-space indent, comments only where the *why* is not obvious).
- Do not change input/output names or defaults without discussing it in an issue
  first — downstream workflows depend on them.
- Third-party packages come from the `opkg` branches of
  [openwrt_helloworld](https://github.com/MinimaxFlora/openwrt_helloworld) and
  [openwrt_package](https://github.com/MinimaxFlora/openwrt_package);
  package requests belong in those repositories, not here.

## Testing

Every push and pull request runs `.github/workflows/selftest.yml`, which builds
real firmware on both paths — 24.x (opkg) and 25.x (apk) — and asserts the
artifacts, manifest and rootfs contents. Your change must keep both jobs green.

If you touch package selection, themes or first-boot configuration, say in the
pull request how you verified it beyond the self-test.

## Commit style

Use a short imperative subject, optionally prefixed by type:

```
feat: add rockchip-armv8 profile preset
fix: apk index generation on 25.12
docs: clarify rootfs_partsize default
chore: clean up redundant comments
```

## Pull requests

- Fill in the pull request template.
- Link the related issue if there is one.
- Update all five READMEs (`README.md`, `README_zh.md`, `README_zh_TW.md`,
  `README_ja.md`, `README_ko.md`) when user-facing behavior changes.
