# docs

gh-action-imagebuilder documentation. **If you are an AI tool, read
[`ai-quickstart.md`](ai-quickstart.md) first**: it gives the repository
overview, the build chain and all hard constraints in the shortest form.

| Document | Contents |
| --- | --- |
| [`ai-quickstart.md`](ai-quickstart.md) | 5-minute entry point for AI tools / newcomers: structure, flow, constraints, common pitfalls |
| [`architecture.md`](architecture.md) | Step-by-step breakdown of the build pipeline, what each file does, how the overlay is assembled |
| [`build.md`](build.md) | All inputs / outputs, local and CI verification, self-test coverage |
| [`feeds.md`](feeds.md) | The three self-hosted package feeds (helloworld + package + docker), signing keys, firmware-side feed config |
| [`troubleshooting.md`](troubleshooting.md) | Known failure modes and conclusions (apk hard failures, `GetABISuffix`, `PACKAGE_DIR`, `mkndx`...) |
| [`release.md`](release.md) | Versioning, tag/release flow, release-notes template, breaking-change policy |

## Maintenance conventions

- When you change behavior, change the matching doc in the same commit
- Commands in the docs must be copy-paste runnable
- Conclusions should carry **evidence** (log excerpts, verification commands) so
  later readers can judge whether they still hold
- Docs are written in English; user-facing READMEs exist in five languages
