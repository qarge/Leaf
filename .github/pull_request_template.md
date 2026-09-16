## What does this change?

<!-- A short description, and the issue it closes, if any: "Closes #123". -->

## How was it tested?

<!-- Tests added or run, and manual checks (for example: global shortcut over a full-screen app). -->

## Checklist

- [ ] I have signed the [CLA](../CLA.md) (the bot will ask on your first pull request)
- [ ] `swift test` and `xcodebuild -scheme Leaf -destination 'platform=macOS' test` pass
- [ ] `swift format lint --strict --recursive Sources Tests App UITests` reports nothing
- [ ] New source files start with the SPDX license header (`scripts/check-headers.sh`)
- [ ] Storage changes cannot lose text, and the tests cover failure cases
- [ ] New dependencies use an allowed license and are listed in THIRD_PARTY_NOTICES.md
- [ ] `CHANGELOG.md` is updated under **Unreleased** for user-visible changes
- [ ] This is my own original work (see "Original work only" in CONTRIBUTING.md)
