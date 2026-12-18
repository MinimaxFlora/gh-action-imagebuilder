# AGENTS.md

**If you are an AI tool or a new contributor, read [`docs/ai-quickstart.md`](docs/ai-quickstart.md) first.**
It gives the repository overview, the build chain and all hard constraints in the shortest form.
The full documentation set lives in [`docs/`](docs/README.md), structured like
[ZeroWrt's docs](https://github.com/MinimaxFlora/ZeroWrt/tree/openwrt-25.12/docs).

## Rules that apply to every change

- Inputs/outputs in `action.yml` are a public contract for downstream workflows.
  Do not rename them or change defaults silently; a breaking change needs a major
  version bump and a release note (see [`docs/release.md`](docs/release.md)).
- Third-party packages come from the three self-hosted feeds
  (`openwrt_helloworld` + `openwrt_package` + `openwrt_docker`, `opkg` branches). Fix package
  problems in those repositories, not by vendoring packages here.
- Feed domains (`opkg.tatalvpai.vip`, `package.tatalvpai.vip`, `docker.tatalvpai.vip`) and the signing
  public keys in `key/` must stay in sync; all feeds share one key pair.
- Secrets (PPPoE, root password) only ever appear as hashes or GitHub secrets.
  Never put plaintext credentials in the image, logs, issues or commits.
- Comments follow Clean Code: explain *why*, not *what*; no section-banner or
  step-list comments.
- User-visible behavior changes must update all five READMEs
  (English / 简体中文 / 繁體中文 / 日本語 / 한국어) and keep each banner's text
  in its README's language (only `gh-action-imagebuilder` and proper nouns stay).
- Do not create empty commits. Batch local changes, test, push once.
- Verify before pushing: `bash -n entrypoint.sh`, YAML parse, and let the
  self-test workflow (24.x + 25.x) go green. See [`docs/build.md`](docs/build.md).
