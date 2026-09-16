# ADR-0010: Licensing, dependencies and contributions

**Status:** Accepted, 2026-09-16

## Context
Leaf is source-available, not open source. The owner wants to keep the right to license Leaf commercially and to change the license later.

## Decision
- **License:** PolyForm Noncommercial 1.0.0. `LICENSE` contains the verbatim official text (from the `1.0.0` tag of `polyformproject/polyform-licenses`, word-for-word identical to the SPDX copy), preceded by `Required Notice: Copyright (c) 2026 <OWNER>`.
- **Headers:** every source file starts with `SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0` and the copyright line. `scripts/check-headers.sh` enforces this in CI.
- **Placeholders:** the owner name, the contact and the bundle ID prefix stay as placeholders until the owner provides real values. `scripts/set-owner.sh` replaces them all, and `scripts/check-headers.sh --release` fails CI on `v*` tags while any remain.
- **Dependencies:** only MIT, Apache-2.0, BSD, ISC, zlib, and SIL OFL for fonts. No copyleft of any kind. Each bundled component goes into `THIRD_PARTY_NOTICES.md` with its full license and any Apache `NOTICE`. Content under CC-BY-SA or other share-alike terms, such as the CommonMark spec tests, is not vendored.
- **Contributions:** a CLA (`CLA.md`, our own text, marked as a template to be reviewed by a lawyer) grants the owner a broad license, including the right to relicense. CLA Assistant Lite (a GitHub Action, Apache-2.0) collects signatures into the `cla-signatures` branch.
- **Code of Conduct:** our own text. Contributor Covenant is CC-BY, and we prefer original text.
- **Clean-room:** code, UI text and architecture are original. Other notepads are studied only through their public feature descriptions (see CLAUDE.md).

## Consequences
- Contributions from people who do not sign the CLA cannot be merged.
- Before any public release, the owner must replace the placeholders and should have a lawyer review the CLA.
