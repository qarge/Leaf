# ADR-0009: Distribution through GitHub Releases

**Status:** Accepted, 2026-09-16

## Context
The owner has no Apple Developer account yet, and the Mac App Store is not planned. Updates must be secure.

## Decision
- Release through **GitHub Releases** as a universal (arm64 + x86_64) app. Hardened Runtime is on from day one. No App Sandbox.
- **Until a Developer ID exists:** builds are ad-hoc signed (`CODE_SIGN_IDENTITY = -`) and not notarized, and there is no auto-update. The README explains how to clear the quarantine flag.
- **Once a Developer ID exists**, as a separate task:
  - sign with Developer ID Application;
  - notarize with `notarytool` (App Store Connect API key) and staple;
  - add **Sparkle 2** (MIT) with an EdDSA-signed appcast. We do not write our own updater.

  The owner needs to provide:
  - an Apple Developer Program membership and Team ID;
  - a Developer ID Application certificate, as `.p12` plus password stored in CI secrets;
  - an App Store Connect API key (issuer ID, key ID, `.p8`);
  - a Sparkle EdDSA private key stored as a secret;
  - a hosting location for the appcast (GitHub Pages or a release asset).
- Homebrew cask comes later (Stage 4+).

## Consequences
- Early testers have to clear quarantine manually.
- Launch at login through `SMAppService` and keychain behavior can differ for ad-hoc signed builds. Re-check both once signing lands.
