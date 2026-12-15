# Releasing Yotei

This guide walks maintainers through one-time Sparkle 2 signing setup, cutting automated GitHub Releases, updating the Homebrew Cask tap, and optional Apple Developer ID notarization.

---

## 1. One-Time Sparkle 2 EdDSA Key Setup

Yotei uses [Sparkle 2](https://sparkle-project.org/) to verify downloaded updates cryptographically with an Ed25519 (EdDSA) keypair.

1. Resolve SwiftPM dependencies once (if not already built) so Sparkle's CLI tools are available in `.build/artifacts`:
   ```bash
   swift package resolve
   ```
2. Locate Sparkle's `generate_keys` tool:
   ```bash
   GENERATE_KEYS="$(find .build/artifacts -type f -name generate_keys -perm -111 | head -n 1)"
   ```
3. Generate a new EdDSA keypair (stored in your macOS Keychain):
   ```bash
   "$GENERATE_KEYS"
   ```
   Copy the printed **public key** (`SUPublicEDKey` value).
4. Export the **private key** directly to your clipboard (avoiding terminal newline artifacts) to upload into GitHub Actions secrets:
   ```bash
   "$GENERATE_KEYS" -x /tmp/yotei_sparkle_private.key
   tr -d '[:space:]' < /tmp/yotei_sparkle_private.key | pbcopy
   # Immediately delete the temporary file after pasting it into GitHub Secrets!
   rm -P /tmp/yotei_sparkle_private.key
   ```
5. In the GitHub repository (**Settings → Secrets and variables → Actions → New repository secret**), add both secrets:
   - `SPARKLE_PUBLIC_ED_KEY` — the public key printed in step 3 (stamped into `Info.plist` as `SUPublicEDKey` during release builds).
   - `SPARKLE_PRIVATE_ED_KEY` — the private key exported in step 4 (used by `sign_update` in CI to sign the release ZIP and generate `appcast.xml`).

> [!IMPORTANT]
> Never commit the private key to the repository. Back up the private key securely (e.g., in a password manager) — if lost, existing installations will not trust future Sparkle updates signed with a different key.

---

## 2. Cutting a New Release

1. Update `CHANGELOG.md` with the new version section and release date.
2. Update the default version in `Resources/Info.plist` (`CFBundleShortVersionString`) if desired (CI also stamps `CFBundleShortVersionString` and `CFBundleVersion` automatically from the tag and `github.run_number`).
3. Commit your changes to `main` and push:
   ```bash
   git push origin main
   ```
4. Tag the release with a semantic version prefixed with `v` and push the tag:
   ```bash
   git tag v0.1.0
   git push origin v0.1.0
   ```
   *(Alternatively, trigger the **Release** workflow manually from the GitHub Actions tab using **Run workflow** and entering e.g. `0.1.0`.)*

### Verify the Published Release

Once the **Release** GitHub Actions workflow completes, open `https://github.com/AboulEinein/yotei/releases/tag/v0.1.0` and confirm all four assets are attached:

- `Yotei-<version>-arm64.dmg` — Drag-to-Applications installer disk image
- `Yotei-<version>-arm64.zip` — Sparkle 2 update archive
- `SHA256SUMS.txt` — SHA-256 checksums for both archives
- `appcast.xml` — Signed Sparkle 2 appcast feed served at `https://github.com/AboulEinein/yotei/releases/latest/download/appcast.xml`

---

## 3. Publishing to the Homebrew Cask Tap

A ready-to-use cask template lives in [`packaging/homebrew/yotei.rb`](../packaging/homebrew/yotei.rb).

1. Create a public GitHub repository named `AboulEinein/homebrew-tap` with a `Casks/` directory.
2. Copy `packaging/homebrew/yotei.rb` into `Casks/yotei.rb` in that tap repository.
3. Update `version` and replace `sha256 :no_check` with the exact SHA-256 hash of `Yotei-<version>-arm64.dmg` from `SHA256SUMS.txt` on the GitHub Release.
4. Commit and push to `AboulEinein/homebrew-tap`.

Users can then install and upgrade Yotei via Homebrew:

```bash
brew tap abouleinein/tap
brew install --cask yotei
```

Or in a single command:

```bash
brew install --cask abouleinein/tap/yotei
```

---

## 4. Optional: Future Apple Developer ID Signing & Notarization

By default, CI ad-hoc signs `Yotei.app` (`-`), which works cleanly for open-source distribution (users clear the quarantine attribute once via `xattr -cr /Applications/Yotei.app`).

If you later enroll in the Apple Developer Program and want Gatekeeper-clean, notarized releases:

1. Export your **Developer ID Application** `.p12` certificate and store it (base64-encoded), its passphrase, and App Store Connect API / notarytool credentials as GitHub Actions secrets.
2. In `.github/workflows/release.yml`, import the `.p12` into a temporary runner keychain and pass:
   ```bash
   YOTEI_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
   YOTEI_HARDENED_RUNTIME=1 \
   ./scripts/build-app.sh release
   ```
   (`scripts/build-app.sh` already supports inside-out signing with `--options runtime --timestamp` for Sparkle 2's XPC services, `Autoupdate`, `Updater.app`, `Sparkle.framework`, and `Yotei.app`.)
3. Submit the `.dmg` and `.zip` to Apple's notarization service with `xcrun notarytool submit --wait`, and run `xcrun stapler staple` on `Yotei.app` (before zipping for Sparkle) and on the final `.dmg`.
