# Releasing MarkStick

Releases are published on [GitHub Releases](https://github.com/qiangzi4733/MarkStick/releases) as a `.dmg` (for most people) and a `.zip`, with SHA-256 checksums.

## 1. Bump the version

In `project.yml`:

- `MARKETING_VERSION`: the user-facing version, e.g. `0.2.0` ([semantic versioning](https://semver.org))
- `CURRENT_PROJECT_VERSION`: the build number; increase it by 1 every release

Commit the change, e.g. `Bump version to 0.2.0`.

## 2. Build the packages

```bash
scripts/package-release.sh
```

This regenerates the Xcode project, builds a universal (Apple Silicon + Intel) Release build, and writes:

```
dist/MarkStick-<version>.dmg
dist/MarkStick-<version>.zip
dist/SHA256SUMS.txt
```

Before publishing, open the `.dmg`, drag the app to Applications, and check that it launches and that the version in **MarkStick ▸ About MarkStick** is right.

## 3. Tag the release

```bash
git tag -a v0.2.0 -m "MarkStick 0.2.0"
```

```bash
git push origin main --tags
```

## 4. Publish on GitHub

**In the browser:**

1. Open the repository ▸ **Releases** ▸ **Draft a new release**.
2. Choose the tag you just pushed (e.g. `v0.2.0`); title it `MarkStick 0.2.0`.
3. Write the release notes (what's new, fixes, known issues), and include the install note below.
4. Drag in the three files from `dist/`.
5. Tick **Set as a pre-release** for 0.x test builds if you like, then **Publish release**.

**Or with the GitHub CLI** (`brew install gh`, then `gh auth login`):

```bash
gh release create v0.2.0 dist/* --title "MarkStick 0.2.0" --notes-file notes.md
```

## Install note for release notes

Builds are ad-hoc signed, not notarized, so macOS blocks the first launch. Include this in every release:

> **First launch:** macOS will say it can't verify the developer. Open **System Settings ▸ Privacy & Security** and click **Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/MarkStick.app` in Terminal.

## Signing and notarization (later)

To remove the warning, MarkStick needs to be signed with a **Developer ID Application** certificate and notarized by Apple. This requires a paid Apple Developer Program membership. Then:

1. Set `CODE_SIGN_STYLE: Automatic`, `DEVELOPMENT_TEAM: <team id>` and `CODE_SIGN_IDENTITY: "Developer ID Application"` in `project.yml`.
2. After building, submit the `.dmg`: `xcrun notarytool submit dist/MarkStick-<version>.dmg --keychain-profile <profile> --wait`
3. Staple the ticket: `xcrun stapler staple dist/MarkStick-<version>.dmg`
