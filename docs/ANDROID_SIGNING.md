# Android Release Signing Setup

Graphink's `android/app/build.gradle.kts` automatically signs release APKs with your permanent keystore when either `android/key.properties` (local builds) or the CI environment variables (GitHub Actions) are configured. Without them, it falls back to the debug key (which prevents in-place upgrades across different machines).

## 1. Generate a Permanent Keystore (Once)

Run this on your own trusted machine and back up `graphink-release.jks` + its passwords in your password manager (e.g. Bitwarden). **Never commit the `.jks` file or `key.properties` to Git.**

```bash
keytool -genkeypair -v \
  -keystore graphink-release.jks \
  -alias graphink \
  -keyalg RSA -keysize 2048 -validity 10000
```

## 2. Configure GitHub Actions Release Secrets

Encode the keystore to Base64:

```bash
base64 -w 0 graphink-release.jks
```

Then in GitHub → **Settings → Secrets and variables → Actions**, add these 4 repository secrets:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Output of `base64 -w 0 graphink-release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | `graphink` |
| `ANDROID_KEY_PASSWORD` | Key password |

The Release workflow decodes `ANDROID_KEYSTORE_BASE64` and passes the signing variables to Gradle automatically.

## 3. Optional Local Release Builds

Create `android/key.properties` (git-ignored):

```properties
storeFile=/absolute/path/to/graphink-release.jks
storePassword=YOUR_STORE_PASSWORD
keyAlias=graphink
keyPassword=YOUR_KEY_PASSWORD
```
