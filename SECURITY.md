# Security Policy

## Supported versions

Leaf is in early development. Security fixes go only into the latest release, and into `main` until the first release.

## Reporting a vulnerability

**Do not open a public issue for security problems.**

Report privately in one of these ways:

1. **GitHub private vulnerability reporting:** open the repository's **Security** tab and click **Report a vulnerability**.
2. **GitHub:** open an issue asking for a private channel, or reach the owner at https://github.com/qarge.

Please include:

- what an attacker can do, and under which conditions;
- steps to reproduce, or a proof of concept;
- the Leaf version or commit, and the macOS version.

We aim to acknowledge a report within 7 days and to agree on a fix and disclosure timeline with you. Once a fix is released, we credit reporters who want to be credited.

## Scope

We are most interested in problems that could:

- lose or corrupt notes, or leak note content to other apps, websites or processes;
- bypass the encryption of protected notes or the Touch ID unlock (planned);
- let a `leaf://` URL, a macOS Service, the Share Extension, Shortcuts, or the planned CLI or MCP server read or change notes without the user's intent;
- tamper with updates or downloaded fonts.

The screenshot-hiding option is best effort: macOS does not guarantee that every screen-capture method respects it, so that limitation is not a vulnerability.
