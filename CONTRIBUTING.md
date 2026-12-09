# Contributing to Leaf

Thanks for your interest in Leaf! Please read this guide before opening an issue or a pull request.

## Licensing and the CLA

Leaf is **source-available** under the [PolyForm Noncommercial License 1.0.0](LICENSE). It is not open source. Every contributor must sign the [Contributor License Agreement](CLA.md) before a pull request can be merged. The CLA lets the owner keep maintaining Leaf and change its license later. You keep the copyright in your work.

The CLA bot asks you to sign on your first pull request. To sign, reply with the sentence the bot gives you.

### Enabling the CLA bot (maintainers)

The repository already includes the workflow [`.github/workflows/cla.yml`](.github/workflows/cla.yml). It uses the [CLA Assistant Lite](https://github.com/contributor-assistant/github-action) action (Apache-2.0). Signatures are stored in this repository, so no external service is involved. One-time setup:

1. Create the branch that stores signatures, with an empty list in it (done on 2026-12-09). The bot cannot push to a protected `main`, so signatures need a branch of their own. On its first run the action creates the list itself and then fails that run on purpose, even when no one has to sign; a list already there spares that failed run:
   ```sh
   git switch --orphan cla-signatures
   mkdir signatures && printf '{\n   "signedContributors": []\n}' > signatures/cla.json
   git add signatures/cla.json
   git commit -m "chore: initialize CLA signatures"
   git push origin cla-signatures
   git switch main
   ```
2. Leave **Settings → Actions → General → Workflow permissions** at **Read**. The workflow's own `permissions:` block gives its job the write access it needs, which overrides that default (GitHub's workflow syntax reference). Keep the block: a signature arrives as an `issue_comment` run, which gets no write access without it.
3. The built-in `GITHUB_TOKEN` is enough. A personal access token is only needed if you move the signatures to another repository, via the `remote-organization-name` and `remote-repository-name` inputs.
4. Optional: go to **Settings → Branches** and make the check from the CLA workflow required for `main` (a private repository on the free plan needs GitHub Pro for this).
5. The owner, contact and bundle ID were filled in with `scripts/set-owner.sh` on 2026-09-21. CI fails on `v*` tags if a placeholder comes back.

The owner, `qarge`, is on the workflow's allowlist and never signs. The workflow always runs as it is on `main`, also for pull requests opened before a change to `cla.yml`.

To re-run the check on a pull request, comment `recheck`.

## Development setup

Requirements: macOS 15+, Xcode 26+ (Swift 6.2+), [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
scripts/run.sh                                               # build and launch the app (look for the leaf icon in the menu bar)
xcodegen generate
swift test                                                   # core packages
xcodebuild -scheme Leaf -destination 'platform=macOS' test   # app and UI tests
swift format lint --strict --recursive Sources Tests App UITests
```

For how the code is organized, read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and the [decision records](docs/adr/).

## Conventions

- **Commits:** follow [Conventional Commits](https://www.conventionalcommits.org/), for example `feat(core): add recovery journal` or `fix(editor): keep caret after reload`. Keep commits small and atomic: one finished step per commit.
- **License header:** every source file starts with:
  ```swift
  // SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
  // Copyright (c) 2026 qarge
  ```
- **Formatting:** run `swift format`. CI runs `swift format lint --strict`.
- **Tests:** logic lives in the Swift packages under `Sources/` and is tested with Swift Testing. A change to storage, parsing or search needs tests, and storage changes need failure scenarios.
- **Priorities:** data safety comes first, then responsiveness, then features, then looks. A pull request that can lose user text will not be merged.
- **Decisions:** a significant architectural change needs a new ADR in `docs/adr/`.
- **Localization:** user-facing strings go into the String Catalog, in English and Russian.

## Dependencies and third-party code

- New dependencies need a strong reason: a few lines of our own code beat a new package.
- Only these licenses are allowed: **MIT, Apache-2.0, BSD, ISC, zlib**, and **SIL OFL** for fonts. **GPL, LGPL, AGPL and all other copyleft licenses are forbidden**, as is any code with an unclear license.
- Record every bundled component in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) with its full license text, including the `NOTICE` file for Apache-2.0 components.

## Original work only

All code in Leaf is written from scratch. Do not copy or closely paraphrase code, UI text, internal type names or architecture from other notepad or note-taking apps, even when their license would allow it. Reading public feature lists and documentation for ideas is fine; reading their source code for your contribution is not.

## Pull request checklist

- [ ] CLA signed
- [ ] `swift test` and the Xcode tests pass locally
- [ ] `swift format lint --strict` reports nothing
- [ ] New source files have the SPDX license header
- [ ] `CHANGELOG.md` updated under **Unreleased** for user-visible changes
- [ ] Docs and ADRs updated when behavior or architecture changes
