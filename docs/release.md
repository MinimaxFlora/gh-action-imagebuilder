# Release

## Versioning

Tags are `v<major>.<minor>` (e.g. `v8.0`). Downstream workflows pin a tag, so:

- **Major bump**: breaking change — input removed/renamed, default changed,
  feed/key change that requires new firmware.
- **Minor bump**: new input with a safe default, new theme/arch preset,
  output additions, fixes and output beautification.

> Note: tag `v8.0` already exists and points at an older commit; the v8.0
> release notes were published on it. The next release must use a **new** tag
> pointing at the then-current `master` HEAD — never move an existing tag.

## Release flow

1. Batch changes locally, test (`bash -n`, YAML, see [`build.md`](build.md)).
2. Push once (no empty commits); wait for Self-test 24 + 25 green.
3. Create the tag on the verified `master` HEAD and a GitHub Release using the
   template below, carrying the history list forward.

## Release-notes template

```markdown
## ✨ vX.Y 更新内容

### 🆕 新增：<title>
...

### 🛠️ 修复：<title>
**原因**：...
**修复**：...

### 🎨 美化：<title>
...

### 📌 历史版本

- vX.(Y-1)：<one-line summary>
- ...
```

Category markers used so far: 🆕 new, 🔄 changed, 🛠️ fixed, 🎨 beautified,
🧹 other, ♻️ refactored. Breaking changes get an explicit
`> ⚠️ **破坏性变更**：...` callout naming what downstream users must change.
