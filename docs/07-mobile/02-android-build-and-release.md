# Android Build & Release

**Doc ID:** MOB-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**CI implementation:** [08-devops/01-cicd-github-actions.md](../08-devops/01-cicd-github-actions.md)

---

## 1. Build types

| Type | Signed with | Distribution | `applicationId` |
| --- | --- | --- | --- |
| `debug` | Auto-generated debug key | CI artifact, local install | `app.paisa.tracker.debug` |
| `release` | Your upload keystore | GitHub Release attachment | `app.paisa.tracker` |

**`DECISION`: APK, not AAB, for v1.0.** An AAB (Android App Bundle) cannot be installed directly —
it only exists to be uploaded to Play. Since v1.0 is sideloaded (C-5), an APK is the only format
that works. The Gradle config supports `bundleRelease` for the day a Play listing happens.

---

## 2. The keystore

An Android app's identity **is** its signing key. Lose it and you cannot ship an update — every
future build is a different app to Android, and users must uninstall (losing local data) before
installing. This is unrecoverable, and it is the single highest-severity risk in the release
process.

### Generate — once, ever

```bash
keytool -genkeypair -v \
  -keystore paisa-release.jks \
  -keyalg RSA -keysize 4096 \
  -validity 10950 \
  -alias paisa \
  -storetype PKCS12
```

`-validity 10950` is 30 years. A key that expires is a key you cannot sign updates with, and 30
years comfortably outlives the project. `PKCS12` is the modern standard; the old JKS format prints
a migration warning on every use.

### Store it in three places, immediately

1. A password manager (the `.jks` file itself as an attachment, plus both passwords)
2. An encrypted offline copy (USB drive, or an encrypted disk image)
3. GitHub Secrets, base64-encoded, for CI

**Never in the repository.** `.gitignore` blocks `*.jks`, `*.keystore` and `keystore.properties`,
and CI runs `gitleaks` as a backstop (NFR-048).

### Prepare for CI

```bash
openssl base64 -A < paisa-release.jks > paisa-release.jks.base64
# -A produces a single line with no wrapping. Without it, the newlines corrupt the
# GitHub Secret and the decode in CI silently yields an invalid keystore.
pbcopy < paisa-release.jks.base64
```

### Required GitHub Secrets

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Contents of `paisa-release.jks.base64` |
| `ANDROID_KEYSTORE_PASSWORD` | Store password |
| `ANDROID_KEY_ALIAS` | `paisa` |
| `ANDROID_KEY_PASSWORD` | Key password (often the same as the store password) |

---

## 3. Signing configuration

```gradle
// android/app/build.gradle
def keystorePropertiesFile = rootProject.file("keystore.properties")
def keystoreProperties = new Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

android {
    signingConfigs {
        release {
            if (keystorePropertiesFile.exists()) {
                storeFile     file(keystoreProperties['storeFile'])
                storePassword keystoreProperties['storePassword']
                keyAlias      keystoreProperties['keyAlias']
                keyPassword   keystoreProperties['keyPassword']
            } else if (System.getenv("ANDROID_KEYSTORE_PATH")) {
                storeFile     file(System.getenv("ANDROID_KEYSTORE_PATH"))
                storePassword System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias      System.getenv("ANDROID_KEY_ALIAS")
                keyPassword   System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig signingConfigs.release
            minifyEnabled true
            shrinkResources true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'),
                          'proguard-rules.pro'
        }
    }
}
```

Two sources — a local `keystore.properties` (gitignored) and environment variables for CI — so the
same Gradle file works in both places with no conditional build logic.

```properties
# android/keystore.properties  — LOCAL ONLY, gitignored
storeFile=/Users/yoginparmar/keys/paisa-release.jks
storePassword=…
keyAlias=paisa
keyPassword=…
```

---

## 4. Versioning

Three places must agree, and CI enforces it (US-081):

| Location | Field | Source |
| --- | --- | --- |
| `frontend/package.json` | `version` | `1.0.0` |
| `backend/app/core/version.py` | `__version__` | `1.0.0` |
| `android/app/build.gradle` | `versionName` | injected from the git tag |
| `android/app/build.gradle` | `versionCode` | injected from `github.run_number` |

```gradle
def versionNameFromEnv = System.getenv("APP_VERSION_NAME") ?: "1.0.0"
def versionCodeFromEnv = (System.getenv("APP_VERSION_CODE") ?: "1").toInteger()

defaultConfig {
    versionName versionNameFromEnv
    versionCode versionCodeFromEnv
}
```

**`versionCode` must increase monotonically.** Android refuses to install an APK whose `versionCode`
is not greater than the installed one — with a generic "app not installed" message that names no
cause. `github.run_number` is monotonic by construction, which is why it is used rather than a
hand-maintained integer.

`versionName` is cosmetic (`1.0.0`), `versionCode` is the ordering (`42`). They are not the same
thing and conflating them is a common cause of a failed sideload.

---

## 5. ProGuard / R8

```proguard
# android/app/proguard-rules.pro

# Capacitor bridge classes are reached by reflection from JavaScript.
# Without these, release builds fail at runtime with "Plugin not implemented"
# while debug builds work perfectly — the worst possible failure shape.
-keep class com.getcapacitor.** { *; }
-keep @com.getcapacitor.annotation.CapacitorPlugin class * { *; }
-keep class app.paisa.tracker.** { *; }

-keepclassmembers class * {
    @com.getcapacitor.PluginMethod public *;
}

# Keep JavaScript interfaces
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

-dontwarn org.slf4j.**
```

`minifyEnabled true` reduces the APK by roughly 30%, but **the Capacitor keep-rules are mandatory**.
Reflection-reached classes are invisible to R8's reachability analysis, so it strips them — and the
resulting crash appears only in release builds, only on a device, with a message that points at a
plugin rather than at minification.

**Every release build must be smoke-tested on a device.** A debug build passing proves nothing about
R8.

---

## 6. Local release build

```bash
cd frontend
npm ci
npm run build
npx cap sync android

cd android
./gradlew clean assembleRelease

ls -lh app/build/outputs/apk/release/app-release.apk
```

### Verify the signature

```bash
$ANDROID_HOME/build-tools/35.0.0/apksigner verify --print-certs \
  app/build/outputs/apk/release/app-release.apk
```
Expected: `Verified using v2 scheme: true` and `v3 scheme: true`, and a certificate SHA-256 matching
your keystore. Record that fingerprint — it is how you confirm a future build came from the same
key.

### Install

```bash
adb install -r app/build/outputs/apk/release/app-release.apk
```
`-r` reinstalls, preserving app data. Omitting it fails if the app is already present.

---

## 7. CI release build

Full workflow in [08-devops/01-cicd-github-actions.md](../08-devops/01-cicd-github-actions.md) §4.
The signing step:

```yaml
- name: Decode keystore
  run: |
    echo "${{ secrets.ANDROID_KEYSTORE_BASE64 }}" | base64 -d > "${RUNNER_TEMP}/release.jks"

- name: Build signed release APK
  working-directory: frontend/android
  env:
    ANDROID_KEYSTORE_PATH:     ${{ runner.temp }}/release.jks
    ANDROID_KEYSTORE_PASSWORD: ${{ secrets.ANDROID_KEYSTORE_PASSWORD }}
    ANDROID_KEY_ALIAS:         ${{ secrets.ANDROID_KEY_ALIAS }}
    ANDROID_KEY_PASSWORD:      ${{ secrets.ANDROID_KEY_PASSWORD }}
    APP_VERSION_NAME:          ${{ steps.version.outputs.version }}
    APP_VERSION_CODE:          ${{ github.run_number }}
  run: ./gradlew assembleRelease --no-daemon

- name: Remove keystore
  if: always()
  run: rm -f "${RUNNER_TEMP}/release.jks"
```

The `if: always()` cleanup runs even when the build fails — otherwise a failed run could leave the
decoded keystore on the runner's disk.

**Signing in Gradle rather than with a post-build signing action.** Gradle produces a correctly
zipaligned, v2+v3-signed APK in one step. The `apksigner`-after-the-fact approach adds a step where
zipalign ordering can go wrong and produce an APK that installs on your phone but not on a clean
device.

---

## 8. Release checklist

```
Pre-release
  [ ] All milestone stories meet DoD
  [ ] CI green on main
  [ ] Version bumped in package.json + version.py, committed
  [ ] CHANGELOG.md Unreleased section moved under the new version
  [ ] Device smoke suite passed on a debug build

Release
  [ ] git tag -a v1.0.0 -m "…" && git push origin v1.0.0
  [ ] Release workflow succeeds
  [ ] Version-consistency job passed (US-081)
  [ ] APK attached to the GitHub Release
  [ ] apksigner verify → certificate matches the recorded fingerprint

Post-release
  [ ] Install on a device that has NO prior version (catches signing-identity mistakes)
  [ ] Install over the previous version (catches versionCode and data-migration mistakes)
  [ ] Log a real expense; confirm it syncs
  [ ] Confirm a reminder fires the next day
  [ ] Keep the previous APK on the Releases page as the rollback path
```

Both install tests matter, and they catch different failures. A clean install verifies the signing
identity; an upgrade install verifies `versionCode` ordering and that local data survives.

---

## 9. Distribution

**v1.0: sideload from GitHub Releases** (C-5). Open the release page on the phone, download the
APK, allow "install unknown apps" for the browser once, install.

Not doing Play Store for v1.0 because it would add: a $25 developer account, a privacy policy URL,
a data-safety declaration, content rating, store assets, and a review cycle measured in days — all
for an app with exactly one user.

If it is ever published, the changes required:

| Change | Reason |
| --- | --- |
| Build `bundleRelease` (AAB) | Play requires AAB |
| Enrol in Play App Signing | Play re-signs; your key becomes the upload key |
| Privacy policy URL | Mandatory |
| Data-safety form | Declare: all data local, nothing shared, nothing collected |
| Target the current API level | Play enforces a rolling minimum |
| Justify `SCHEDULE_EXACT_ALARM` | Or drop it entirely — already the default (notifications §2.5) |

---

## 10. Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| "App not installed" on upgrade | `versionCode` not greater, or a different signing key | Check both; a different key requires uninstall (data loss) |
| Debug works, release crashes on launch | R8 stripped Capacitor classes | Verify the keep-rules in §5 |
| "Plugin not implemented" in release only | Same as above | Same |
| `base64: invalid input` in CI | Secret wrapped across lines | Re-encode with `openssl base64 -A` |
| Gradle: "keystore was tampered with" | Wrong `storePassword` | Re-check the secret |
| APK installs but shows a blank screen | `dist/` not synced before the Gradle build | `npm run build && npx cap sync android` first |
| Signature verification shows only v1 | Old build tools | Use build-tools ≥33; confirm v2 and v3 are true |
| APK over 15 MB (NFR-009) | Minification disabled, or an unused dependency | Check `minifyEnabled`; run `npx vite-bundle-visualizer` |
