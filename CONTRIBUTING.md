# Contributing to Leaf

Thanks for your interest in Leaf! Please read this guide before opening an issue or a pull request.

## Licensing and the CLA

Leaf is **source-available** under the [PolyForm Noncommercial License 1.0.0](LICENSE). It is not open source. Every contributor must sign the [Contributor License Agreement](CLA.md) before a pull request can be merged. The CLA lets the owner keep maintaining Leaf and change its license later. You keep the copyright in your work.

The CLA bot asks you to sign on your first pull request. To sign, reply with the sentence the bot gives you.

### Enabling the CLA bot (maintainers)

The repository already includes the workflow [`.github/workflows/cla.yml`](.github/workflows/cla.yml). It uses the [CLA Assistant Lite](https://github.com/contributor-assistant/github-action) action (Apache-2.0). Signatures are stored in this repository, so no external service is involved. One-time setup:

1. Create the branch that stores signatures. The bot cannot push to a protected `main`, so signatures need a branch of their own:
   ```sh
   git switch --orphan cla-signatures
   git commit --allow-empty -m "chore: initialize CLA signatures"
   git push origin cla-signatures
   git switch main
   ```
2. Go to **Settings → Actions → General → Workflow permissions** and select **Read and write permissions**.
3. The built-in `GITHUB_TOKEN` is enough. A personal access token is only needed if you move the signatures to another repository, via the `remote-organization-name` and `remote-repository-name` inputs.
4. Optional: go to **Settings → Branches** and make the check from the CLA workflow required for `main`.
5. Before the first public release, fill in the owner, contact and bundle ID placeholders with `scripts/set-owner.sh "Owner Name" "contact" "bundle.id.prefix"`. CI fails on `v*` tags while placeholders remain.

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
  // Copyright (c) 2026 <OWNER>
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
