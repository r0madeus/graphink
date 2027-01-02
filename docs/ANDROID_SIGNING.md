# Android Release Signing Setup

Locus's `android/app/build.gradle.kts` automatically signs release APKs with your permanent keystore when either `android/key.properties` (local builds) or the CI environment variables (GitHub Actions) are configured. Without them, it falls back to the debug key (which prevents in-place upgrades across different machines).

## 1. Generate a Permanent Keystore (Once)

Run this on your own trusted machine and back up `locus-release.jks` + its passwords in your password manager (e.g. Bitwarden). **Never commit the `.jks` file or `key.properties` to Git.**

```bash
keytool -genkeypair -v \
  -keystore locus-release.jks \
  -alias locus \
  -keyalg RSA -keysize 2048 -validity 10000
```

## 2. Configure GitHub Actions Release Secrets

Encode the keystore to Base64:

```bash
base64 -w 0 locus-release.jks
```

Then in GitHub → **Settings → Secrets and variables → Actions**, add these 4 repository secrets:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Output of `base64 -w 0 locus-release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | `locus` |
| `ANDROID_KEY_PASSWORD` | Key password |

The Release workflow decodes `ANDROID_KEYSTORE_BASE64` and passes the signing variables to Gradle automatically. Official tag releases **fail closed** if the signing secret is missing; a debug-signed APK is never published.

> **Legacy compatibility:** `android/app/build.gradle.kts` still accepts the old `GRAPHINK_KEYSTORE_PATH` / `GRAPHINK_KEYSTORE_PASSWORD` / `GRAPHINK_KEY_ALIAS` / `GRAPHINK_KEY_PASSWORD` environment variables as fallbacks, and an existing `graphink-release.jks` keystore can be reused by pointing `storeFile` at it (the signing certificate is unchanged by the app rename).

## 3. Optional Local Release Builds

Create `android/key.properties` (git-ignored):

```properties
storeFile=/absolute/path/to/locus-release.jks
storePassword=YOUR_STORE_PASSWORD
keyAlias=locus
keyPassword=YOUR_KEY_PASSWORD
```

## 4. Direct-APK Permissions, 16 KB Alignment & Platform Compliance

- **16 KB page-size alignment (Android 15/16+):** `rust/.cargo/config.toml` passes `-Wl,-z,max-page-size=16384` for `aarch64-linux-android`, and both `ci.yml` and `release.yml` verify the built APK with `zipalign -c -P 16 4` and `llvm-readelf -lW` (`0x4000` alignment on every `LOAD` segment of every bundled `.so`).
- **Sideload permissions (`MANAGE_EXTERNAL_STORAGE` & `REQUEST_INSTALL_PACKAGES`):** Locus is distributed as a direct-download signed APK so vaults stay plain folders on shared storage (compatible with Obsidian and external sync tools) and in-app updates can invoke the system installer after SHA-256 + Minisign verification. If Google Play distribution is pursued later, storage access must migrate to persisted SAF tree URIs and self-updating must be omitted from the Play flavor.
- **Per-app language & backup rules:** `res/xml/locales_config.xml` (`en`, `tr`) exposes Android 13+ per-app language selection; `data_extraction_rules.xml` and `backup_rules.xml` explicitly disable cloud backup and D2D transfer, matching `android:allowBackup="false"`.
- **Local network inventory (Android 17+ readiness):** On Android, the local MCP bridge is disabled; only user-initiated RSS/ICS feeds and optional local-network plugins (such as `calibre-bridge`) make outbound HTTP requests. When migrating to `targetSdk = 37`, add runtime `ACCESS_LOCAL_NETWORK` handling for LAN plugin endpoints.
