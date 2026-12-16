# Security Policy

## Supported versions

Only the latest release is supported with security fixes. Please always pin the
newest tag (e.g. `MinimaxFlora/gh-action-imagebuilder@v8.0`) in your workflows.

| Version | Supported |
| --- | --- |
| Latest release | ✅ |
| Older releases | ❌ |

## Reporting a vulnerability

Please **do not** open a public issue for security problems.

Use GitHub's private vulnerability reporting instead:
**Security → Report a vulnerability** on this repository. Include:

- A description of the issue and its impact
- Steps to reproduce (workflow inputs, logs with secrets redacted)
- The action version and OpenWrt series (24.x / 25.x) affected

You can expect an acknowledgement within a few days. Please give us a reasonable
window to fix the issue before disclosing it publicly.

## Security notes for users

- Pass `root_password`, `pppoe_account` and `pppoe_password` from repository
  **secrets**, never as plain text in workflow files. The root password is
  embedded in the firmware only as a SHA-512 hash.
- Firmware built with a known or empty root password should have the password
  changed on first login (`passwd`) before the device is exposed to untrusted networks.
- Third-party packages are imported from the signed `opkg` / `package` feeds and
  the firmware ships their shared signing public key; keep the feeds and this
  action up to date so signature verification stays meaningful.
